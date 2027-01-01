import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import '../../../core/services/api_service.dart';
import '../../../core/constants/api_constants.dart';
import '../trainer_navigation.dart';
import 'package:nutraite/core/extensions/string_extension.dart';
import 'package:nutraite/core/providers/auth_provider.dart';
import 'package:provider/provider.dart';

class TrainerRenewalRequestsScreen extends StatefulWidget {
  const TrainerRenewalRequestsScreen({super.key});

  @override
  State<TrainerRenewalRequestsScreen> createState() =>
      _TrainerRenewalRequestsScreenState();
}

class _TrainerRenewalRequestsScreenState
    extends State<TrainerRenewalRequestsScreen>
    with SingleTickerProviderStateMixin {
  static const _teal = Color(BrandHex.staff);
  static const _dark = Color(0xFF0f172a);
  static const _slate = Color(0xFF64748b);
  static const _bg = Color(0xFFf8fafc);

  late TabController _tabController;

  bool _isLoading = true;
  String _searchQuery = '';
  String? _processingId;

  List<dynamic> _pendingRequests = [];
  List<dynamic> _historyRequests = [];
  List<dynamic> _membershipPlans = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _fetchAll();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  // ─── Data Fetching ────────────────────────────────────────────────────────

  Future<void> _fetchAll() async {
    setState(() => _isLoading = true);

    try {
      final results = await Future.wait([
        _safeFetch(ApiConstants.nutraRenewalPending),
        _safeFetch(ApiConstants.nutraRenewalHistory),
        _safeFetch(ApiConstants.nutraMembershipPlans),
      ]);

      final pending = results[0];
      final history = results[1];
      final plans = results[2];

      _pendingRequests = pending is List ? pending : [];
      _historyRequests = history is List ? history : [];
      _membershipPlans = plans is List ? plans : [];
    } catch (e) {
      debugPrint('[RenewalRequests] fetch error: $e');
    }

    if (mounted) setState(() => _isLoading = false);
  }

  Future<dynamic> _safeFetch(String endpoint) async {
    try {
      final res = await ApiService.get(endpoint);
      if (res.data['success'] == true) {
        return res.data['data'];
      }
    } catch (_) {}
    return null;
  }

  // ─── Actions ─────────────────────────────────────────────────────────────

  Future<void> _handleApprove(dynamic request) async {
    final plan = request['requestedPlan'] ?? {};
    final planPrice = _toDouble(plan['price'] ?? 0);
    final startDate = _resolveStartDate(request);
    final planDuration = _toInt(plan['duration'] ?? plan['customDurationDays'] ?? 30);
    final endDate = startDate.add(Duration(days: planDuration));

    // Pre-fill approval data
    final approvalState = _ApprovalFormData(
      planId: plan['_id']?.toString() ?? '',
      startDate: startDate,
      endDate: endDate,
      finalAmount: planPrice,
      paidAmount: planPrice,
    );

    final confirmed = await showDialog<_ApprovalFormData>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _ApprovalModal(
        request: request,
        plans: _membershipPlans,
        initialData: approvalState,
      ),
    );

    if (confirmed == null) return;

    setState(() => _processingId = request['_id']?.toString());

    final payload = {
      'planId': confirmed.planId,
      'discountType': confirmed.discountType,
      'discountValue': confirmed.discountValue,
      'finalAmount': confirmed.finalAmount,
      'paidAmount': confirmed.paidAmount,
      'startDate': _fmt(confirmed.startDate),
      'endDate': _fmt(confirmed.endDate),
      'nextPaymentDate': _fmt(confirmed.endDate),
      'paymentMode': confirmed.paymentMode,
      'notes': confirmed.notes,
    };

    bool success = false;
    String errorMsg = 'Failed to approve renewal';

    try {
      final res = await ApiService.post(
        ApiConstants.nutraRenewalApprove(request['_id'].toString()),
        data: payload,
      );
      if (res.data['success'] == true) {
        success = true;
      } else {
        errorMsg = res.data['message']?.toString() ?? errorMsg;
      }
    } catch (e) {
      errorMsg = 'Network error. Please try again.';
    }

    setState(() => _processingId = null);

    if (!mounted) return;
    if (success) {
      _showSnack('✅ Membership renewed successfully!', Colors.green);
      _fetchAll();
    } else {
      _showSnack('⚠️ $errorMsg', Colors.orange);
    }
  }

  Future<void> _handleReject(dynamic request) async {
    final memberName = _memberName(request);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        title: const Text('Reject Renewal Request',
            style: TextStyle(fontWeight: FontWeight.w900, color: _dark, fontSize: 18)),
        content: Text(
          'Are you sure you want to reject the renewal request from $memberName?',
          style: const TextStyle(color: _slate, fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel', style: TextStyle(color: _slate, fontWeight: FontWeight.bold)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
            child: const Text('Yes, Reject', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => _processingId = request['_id']?.toString());

    try {
      final res = await ApiService.post(
        ApiConstants.nutraRenewalReject(request['_id'].toString()),
        data: {'notes': 'Rejected by trainer'},
      );
      if (res.data['success'] == true && mounted) {
        _showSnack('Request rejected.', Colors.orange);
        _fetchAll();
      }
    } catch (_) {
      // If mock data, remove locally
      setState(() {
        _pendingRequests.removeWhere((r) => r['_id'] == request['_id']);
      });
      if (mounted) _showSnack('Request rejected.', Colors.orange);
    }
    setState(() => _processingId = null);
  }

  // ─── Helpers ─────────────────────────────────────────────────────────────

  String _memberName(dynamic r) =>
      r['member']?['user']?['fullName'] ??
      r['member']?['user']?['name'] ??
      r['memberName'] ??
      'Unknown Member';

  String _membershipId(dynamic r) => r['member']?['membershipId'] ?? r['memberId'] ?? '';
  String _currentPlan(dynamic r) => r['currentPlan'] ?? r['currentPlanName'] ?? '—';
  String _requestedPlanName(dynamic r) =>
      r['requestedPlan']?['name'] ?? r['requestedPlanName'] ?? '—';
  double _requestedPlanPrice(dynamic r) =>
      _toDouble(r['requestedPlan']?['price'] ?? r['planPrice'] ?? 0);

  DateTime _resolveStartDate(dynamic r) {
    try {
      final raw = r['requestedStartDate'] ?? r['startDate'];
      if (raw != null) return DateTime.parse(raw.toString()).toLocal();
    } catch (_) {}
    return DateTime.now();
  }

  String _fmt(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String _fmtDate(dynamic raw) {
    if (raw == null) return '—';
    try {
      final dt = DateTime.parse(raw.toString()).toLocal();
      return '${dt.day}/${dt.month}/${dt.year}';
    } catch (_) {
      return raw.toString();
    }
  }

  int _toInt(dynamic v) {
    if (v is int) return v;
    if (v is double) return v.toInt();
    return int.tryParse(v.toString()) ?? 0;
  }

  double _toDouble(dynamic v) {
    if (v is double) return v;
    if (v is int) return v.toDouble();
    return double.tryParse(v.toString()) ?? 0.0;
  }

  void _showSnack(String msg, Color bg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg, style: const TextStyle(fontWeight: FontWeight.bold)), backgroundColor: bg),
    );
  }

  // ─── Filtered Lists ───────────────────────────────────────────────────────

  List<dynamic> get _filteredPending {
    if (_searchQuery.trim().isEmpty) return _pendingRequests;
    final q = _searchQuery.toLowerCase();
    return _pendingRequests.where((r) =>
        _memberName(r).toLowerCase().contains(q) ||
        _membershipId(r).toLowerCase().contains(q)).toList();
  }

  List<dynamic> get _filteredHistory {
    if (_searchQuery.trim().isEmpty) return _historyRequests;
    final q = _searchQuery.toLowerCase();
    return _historyRequests.where((r) =>
        _memberName(r).toLowerCase().contains(q) ||
        _membershipId(r).toLowerCase().contains(q)).toList();
  }

  // ─── Build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    return Scaffold(
      backgroundColor: _bg,
      drawer: const NutraTrainerDrawer(currentRoute: 'RenewalRequests'),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        iconTheme: const IconThemeData(color: _dark),
        title: const Text('Renewal Requests',
            style: TextStyle(color: _dark, fontWeight: FontWeight.w900, fontSize: 18)),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: _slate),
            onPressed: _fetchAll,
            tooltip: 'Refresh',
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          labelColor: _teal,
          unselectedLabelColor: _slate,
          indicatorColor: _teal,
          indicatorWeight: 3,
          labelStyle: const TextStyle(fontWeight: FontWeight.w900, fontSize: 11),
          tabs: [
            Tab(text: 'PENDING (${_pendingRequests.length})'),
            Tab(text: 'HISTORY (${_historyRequests.length})'),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: _teal))
          : RefreshIndicator(
              onRefresh: _fetchAll,
              color: _teal,
              child: Column(
                children: [
                  _buildHeaderBanner(),
                  _buildSearchBar(),
                  Expanded(
                    child: TabBarView(
                      controller: _tabController,
                      children: [
                        _buildPendingTab(),
                        _buildHistoryTab(),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildHeaderBanner() {
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: const Color(0xFFe2e8f0)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: const Color(BrandHex.staffTint), borderRadius: BorderRadius.circular(18)),
            child: const Icon(Icons.autorenew_rounded, color: _teal, size: 28),
          ),
          SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Member Renewals'.t, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: _dark)),
                const SizedBox(height: 3),
                Text('Review and approve/reject membership extension requests.', style: TextStyle(fontSize: 12, color: _slate)),
              ],
            ),
          ),
          Column(
            children: [
              _buildCountPill('PENDING', _pendingRequests.length.toString(), Colors.amber.shade700, const Color(0xFFfef3c7)),
              const SizedBox(height: 6),
              _buildCountPill('PROCESSED', _historyRequests.length.toString(), _teal, const Color(BrandHex.staffTint)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCountPill(String label, String count, Color color, Color bg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
      child: Column(
        children: [
          Text(label, style: TextStyle(fontSize: 8, fontWeight: FontWeight.w900, color: color, letterSpacing: 0.5)),
          Text(count, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: color)),
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFe2e8f0)),
      ),
      child: Row(
        children: [
          const Icon(Icons.search_rounded, color: Color(0xFF94a3b8), size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              onChanged: (v) => setState(() => _searchQuery = v),
              style: const TextStyle(fontSize: 14, color: _dark),
              decoration: const InputDecoration(
                hintText: 'Search by member name or ID...',
                hintStyle: TextStyle(color: Color(0xFF94a3b8), fontSize: 14),
                border: InputBorder.none,
              ),
            ),
          ),
          if (_searchQuery.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.close_rounded, color: Color(0xFF94a3b8), size: 16),
              onPressed: () => setState(() => _searchQuery = ''),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
            ),
        ],
      ),
    );
  }

  // ─── Pending Tab ──────────────────────────────────────────────────────────

  Widget _buildPendingTab() {
    final list = _filteredPending;
    if (list.isEmpty) {
      return _buildEmptyState(
        icon: Icons.pending_actions_rounded,
        title: _searchQuery.isNotEmpty ? 'No results found' : 'No Pending Requests',
        subtitle: _searchQuery.isNotEmpty
            ? 'Try a different search term.'
            : 'All renewal requests from members will appear here.',
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(20),
      itemCount: list.length,
      itemBuilder: (_, i) => _buildPendingCard(list[i]),
    );
  }

  Widget _buildPendingCard(dynamic request) {
    final rid = request['_id']?.toString() ?? '';
    final isProcessing = _processingId == rid;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: const Color(0xFFe2e8f0)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      child: Column(
        children: [
          // Member info header
          Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: const Color(BrandHex.staffTint),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(BrandHex.staffTintStrong), width: 2),
                  ),
                  child: Center(
                    child: Text(
                      (_memberName(request).isNotEmpty ? _memberName(request)[0] : 'M').toUpperCase(),
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: _teal),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_memberName(request),
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: _dark)),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          const Icon(Icons.badge_outlined, size: 12, color: _slate),
                          const SizedBox(width: 4),
                          Text(_membershipId(request),
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: _slate)),
                        ],
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFfef3c7),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.schedule_rounded, size: 12, color: Color(0xFFb45309)),
                      const SizedBox(width: 4),
                      const Text('PENDING', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: Color(0xFFb45309), letterSpacing: 0.5)),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Plan change section
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 20),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFf8fafc),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFf1f5f9)),
            ),
            child: Row(
              children: [
                // Current plan
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('CURRENT', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: _slate, letterSpacing: 0.5)),
                      const SizedBox(height: 4),
                      Text(_currentPlan(request),
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: _dark)),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(color: const Color(BrandHex.staffTint), shape: BoxShape.circle),
                  child: const Icon(Icons.arrow_forward_rounded, size: 14, color: _teal),
                ),
                // Requested plan
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      const Text('REQUESTED', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: _teal, letterSpacing: 0.5)),
                      const SizedBox(height: 4),
                      Text(_requestedPlanName(request),
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: _dark)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Price + Date info
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                _infoChip(Icons.currency_rupee_rounded, '₹${_requestedPlanPrice(request).toStringAsFixed(0)}', 'PLAN PRICE'),
                const SizedBox(width: 10),
                _infoChip(Icons.calendar_today_rounded, _fmtDate(request['createdAt'] ?? request['requestedAt']), 'REQUESTED ON'),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Divider + Actions
          const Divider(height: 1, color: Color(0xFFf1f5f9)),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                // Reject button
                TextButton.icon(
                  onPressed: isProcessing ? null : () => _handleReject(request),
                  icon: const Icon(Icons.cancel_outlined, size: 18, color: Colors.redAccent),
                  label: const Text('Reject', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.redAccent)),
                  style: TextButton.styleFrom(
                    backgroundColor: const Color(0xFFfff1f2),
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
                const SizedBox(width: 12),
                // Approve button
                ElevatedButton.icon(
                  onPressed: isProcessing ? null : () => _handleApprove(request),
                  icon: isProcessing
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                      : const Icon(Icons.check_circle_rounded, size: 18),
                  label: Text(isProcessing ? 'Processing...' : 'Approve',
                      style: const TextStyle(fontWeight: FontWeight.w900)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _teal,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    elevation: 4,
                    shadowColor: _teal.withValues(alpha: 0.3),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoChip(IconData icon, String value, String label) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFFf8fafc),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFe2e8f0)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 14, color: _teal),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: const TextStyle(fontSize: 8, fontWeight: FontWeight.w900, color: _slate, letterSpacing: 0.5)),
                  const SizedBox(height: 2),
                  Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: _dark), overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── History Tab ──────────────────────────────────────────────────────────

  Widget _buildHistoryTab() {
    final list = _filteredHistory;
    if (list.isEmpty) {
      return _buildEmptyState(
        icon: Icons.history_rounded,
        title: _searchQuery.isNotEmpty ? 'No results found' : 'No History Yet',
        subtitle: _searchQuery.isNotEmpty
            ? 'Try a different search term.'
            : 'Approved and rejected renewals will appear here.',
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(20),
      itemCount: list.length,
      itemBuilder: (_, i) => _buildHistoryCard(list[i]),
    );
  }

  Widget _buildHistoryCard(dynamic hist) {
    final status = hist['status']?.toString() ?? '';
    final isApproved = status.toLowerCase() == 'approved';
    final statusColor = isApproved ? _teal : Colors.redAccent;
    final statusBg = isApproved ? const Color(BrandHex.staffTint) : const Color(0xFFfee2e2);

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFe2e8f0)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 8, offset: const Offset(0, 3))],
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(color: const Color(0xFFf1f5f9), borderRadius: BorderRadius.circular(14)),
            child: Center(
              child: Text(
                (_memberName(hist).isNotEmpty ? _memberName(hist)[0] : 'M').toUpperCase(),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: _dark),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_memberName(hist),
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: _dark)),
                const SizedBox(height: 3),
                Row(
                  children: [
                    const Icon(Icons.flash_on_rounded, size: 12, color: _teal),
                    const SizedBox(width: 3),
                    Expanded(child: Text(_requestedPlanName(hist),
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: _slate), overflow: TextOverflow.ellipsis)),
                  ],
                ),
                const SizedBox(height: 2),
                Text(_fmtDate(hist['updatedAt'] ?? hist['processedAt']),
                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF94a3b8))),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: statusBg, borderRadius: BorderRadius.circular(12)),
            child: Row(
              children: [
                Icon(
                  isApproved ? Icons.check_circle_rounded : Icons.cancel_rounded,
                  size: 14,
                  color: statusColor,
                ),
                const SizedBox(width: 5),
                Text(
                  status.toUpperCase(),
                  style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: statusColor, letterSpacing: 0.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState({required IconData icon, required String title, required String subtitle}) {
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(40),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(height: 40),
            Container(
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: const Color(BrandHex.staffTint),
                borderRadius: BorderRadius.circular(32),
              ),
              child: Icon(icon, size: 56, color: _teal.withValues(alpha: 0.5)),
            ),
            const SizedBox(height: 24),
            Text(title,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: _dark),
                textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(subtitle,
                style: const TextStyle(fontSize: 13, color: _slate),
                textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }

}

// ─── Approval Form Data ────────────────────────────────────────────────────

class _ApprovalFormData {
  String planId;
  String discountType;
  double discountValue;
  double finalAmount;
  double paidAmount;
  DateTime startDate;
  DateTime endDate;
  String paymentMode;
  String notes;

  _ApprovalFormData({
    this.planId = '',
    this.discountType = 'Amount',
    this.discountValue = 0,
    required this.finalAmount,
    required this.paidAmount,
    required this.startDate,
    required this.endDate,
    this.paymentMode = 'Cash',
    this.notes = '',
  });
}

// ─── Approval Modal ────────────────────────────────────────────────────────

class _ApprovalModal extends StatefulWidget {
  final dynamic request;
  final List<dynamic> plans;
  final _ApprovalFormData initialData;

  const _ApprovalModal({
    required this.request,
    required this.plans,
    required this.initialData,
  });

  @override
  State<_ApprovalModal> createState() => _ApprovalModalState();
}

class _ApprovalModalState extends State<_ApprovalModal> {
  static const _teal = Color(BrandHex.staff);
  static const _dark = Color(0xFF0f172a);
  static const _slate = Color(0xFF64748b);

  late _ApprovalFormData _data;

  final _notesCtrl = TextEditingController();
  final _paidCtrl = TextEditingController();
  final _discountCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _data = widget.initialData;
    _notesCtrl.text = _data.notes.isNotEmpty
        ? _data.notes
        : 'Renewal approved for ${widget.request['requestedPlan']?['name'] ?? 'Plan'}';
    _paidCtrl.text = _data.paidAmount.toStringAsFixed(0);
    _discountCtrl.text = _data.discountValue.toStringAsFixed(0);
  }

  @override
  void dispose() {
    _notesCtrl.dispose();
    _paidCtrl.dispose();
    _discountCtrl.dispose();
    super.dispose();
  }

  void _recalculate() {
    final selectedPlan = widget.plans.firstWhere(
      (p) => p['_id'] == _data.planId,
      orElse: () => widget.request['requestedPlan'] ?? {},
    );

    final basePrice = _toDouble(selectedPlan['price'] ?? 0);
    final dv = _toDouble(_discountCtrl.text);
    double discount = 0;

    if (_data.discountType == 'Percentage') {
      discount = (basePrice * dv) / 100;
    } else {
      discount = dv;
    }

    setState(() {
      _data.discountValue = dv;
      _data.finalAmount = (basePrice - discount).clamp(0, double.infinity);

      // Auto-update plan duration if plan changed
      final duration = _toInt(selectedPlan['duration'] ?? selectedPlan['customDurationDays'] ?? 30);
      _data.endDate = _data.startDate.add(Duration(days: duration));
    });
  }

  double _toDouble(dynamic v) {
    if (v is double) return v;
    if (v is int) return v.toDouble();
    return double.tryParse(v.toString()) ?? 0.0;
  }

  int _toInt(dynamic v) {
    if (v is int) return v;
    if (v is double) return v.toInt();
    return int.tryParse(v.toString()) ?? 0;
  }

  String _fmt(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String _displayDate(DateTime d) =>
      '${d.day}/${d.month}/${d.year}';

  String _memberName() =>
      widget.request['member']?['user']?['fullName'] ??
      widget.request['member']?['user']?['name'] ??
      'Member';

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(32)),
      insetPadding: const EdgeInsets.all(16),
      child: Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.9),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(32)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Container(
              padding: const EdgeInsets.fromLTRB(24, 20, 20, 20),
              decoration: const BoxDecoration(
                gradient: LinearGradient(colors: [Color(BrandHex.staff), Color(0xFF0f172a)], begin: Alignment.topLeft, end: Alignment.bottomRight),
                borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
              ),
              child: Row(
                children: [
                  Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(14)), child: const Icon(Icons.shield_rounded, color: Colors.white, size: 22)),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Approve Renewal', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 17)),
                        Text(_memberName(), style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 12, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: Colors.white, size: 22),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),

            // Body
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Plan Selection
                    _sectionLabel('Select Membership Plan'),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(
                        color: const Color(0xFFf8fafc),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: const Color(0xFFe2e8f0)),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: _data.planId.isEmpty ? null : _data.planId,
                          isExpanded: true,
                          hint: const Text('Choose a plan', style: TextStyle(color: Color(0xFF94a3b8))),
                          items: widget.plans.map<DropdownMenuItem<String>>((p) {
                            return DropdownMenuItem<String>(
                              value: p['_id']?.toString() ?? '',
                              child: Text('${p['name']} — ₹${p['price']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                            );
                          }).toList(),
                          onChanged: (val) {
                            setState(() => _data.planId = val ?? '');
                            _recalculate();
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Discount
                    _sectionLabel('Discount'),
                    Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: () { setState(() => _data.discountType = 'Percentage'); _recalculate(); },
                            child: _discountToggle('% Off', _data.discountType == 'Percentage'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: GestureDetector(
                            onTap: () { setState(() => _data.discountType = 'Amount'); _recalculate(); },
                            child: _discountToggle('₹ Amount', _data.discountType == 'Amount'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _inputField('Discount Value', controller: _discountCtrl, isNum: true, onChanged: (_) => _recalculate()),
                    const SizedBox(height: 20),

                    // Dates
                    _sectionLabel('Dates'),
                    Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: () async {
                              final picked = await showDatePicker(
                                context: context,
                                initialDate: _data.startDate,
                                firstDate: DateTime.now().subtract(const Duration(days: 30)),
                                lastDate: DateTime.now().add(const Duration(days: 365)),
                                builder: (ctx, child) => Theme(data: Theme.of(ctx).copyWith(colorScheme: const ColorScheme.light(primary: _teal)), child: child!),
                              );
                              if (picked != null) {
                                setState(() {
                                  _data.startDate = picked;
                                  final plan = widget.plans.firstWhere(
                                    (p) => p['_id'] == _data.planId,
                                    orElse: () => widget.request['requestedPlan'] ?? {},
                                  );
                                  final dur = _toInt(plan['duration'] ?? 30);
                                  _data.endDate = picked.add(Duration(days: dur));
                                });
                              }
                            },
                            child: _dateField('Start Date', _displayDate(_data.startDate)),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: GestureDetector(
                            onTap: () async {
                              final picked = await showDatePicker(
                                context: context,
                                initialDate: _data.endDate,
                                firstDate: _data.startDate,
                                lastDate: DateTime.now().add(const Duration(days: 730)),
                                builder: (ctx, child) => Theme(data: Theme.of(ctx).copyWith(colorScheme: const ColorScheme.light(primary: _teal)), child: child!),
                              );
                              if (picked != null) setState(() => _data.endDate = picked);
                            },
                            child: _dateField('End Date', _displayDate(_data.endDate)),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),

                    // Amount Summary
                    _sectionLabel('Amount'),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(BrandHex.staffTint),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: const Color(BrandHex.staffTintStrong)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('FINAL AMOUNT', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: _slate, letterSpacing: 0.5)),
                          Text('₹${_data.finalAmount.toStringAsFixed(0)}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: _teal)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    _inputField('Paid Amount', controller: _paidCtrl, isNum: true, onChanged: (v) => _data.paidAmount = _toDouble(v)),
                    const SizedBox(height: 20),

                    // Payment Mode
                    _sectionLabel('Payment Mode'),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(
                        color: const Color(0xFFf8fafc),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: const Color(0xFFe2e8f0)),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: _data.paymentMode,
                          isExpanded: true,
                          items: ['Cash', 'UPI', 'Card', 'Bank Transfer']
                              .map((m) => DropdownMenuItem(value: m, child: Text(m, style: const TextStyle(fontWeight: FontWeight.bold))))
                              .toList(),
                          onChanged: (v) => setState(() => _data.paymentMode = v ?? 'Cash'),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Notes
                    _sectionLabel('Notes'),
                    Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFFf8fafc),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: const Color(0xFFe2e8f0)),
                      ),
                      child: TextField(
                        controller: _notesCtrl,
                        maxLines: 3,
                        style: const TextStyle(fontSize: 14, color: _dark, fontWeight: FontWeight.bold),
                        decoration: const InputDecoration(
                          hintText: 'Add any notes...',
                          hintStyle: TextStyle(color: Color(0xFF94a3b8)),
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.all(16),
                        ),
                        onChanged: (v) => _data.notes = v,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Footer actions
            Container(
              padding: const EdgeInsets.all(20),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: Color(0xFFf1f5f9))),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        side: const BorderSide(color: Color(0xFFe2e8f0)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                      ),
                      child: const Text('Cancel', style: TextStyle(fontWeight: FontWeight.bold, color: _slate)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        _data.paidAmount = _toDouble(_paidCtrl.text);
                        _data.notes = _notesCtrl.text;
                        Navigator.pop(context, _data);
                      },
                      icon: const Icon(Icons.check_circle_rounded, size: 18),
                      label: const Text('Complete Renewal', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _teal,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                        elevation: 4,
                        shadowColor: _teal.withValues(alpha: 0.3),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionLabel(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(text.toUpperCase(),
        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: _slate, letterSpacing: 0.5)),
  );

  Widget _discountToggle(String label, bool active) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        color: active ? _teal : const Color(0xFFf1f5f9),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Center(
        child: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: active ? Colors.white : _slate)),
      ),
    );
  }

  Widget _inputField(String label, {required TextEditingController controller, bool isNum = false, Function(String)? onChanged}) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFf8fafc),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFe2e8f0)),
      ),
      child: TextField(
        controller: controller,
        keyboardType: isNum ? TextInputType.number : TextInputType.text,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: _dark),
        onChanged: onChanged,
        decoration: InputDecoration(
          hintText: label,
          hintStyle: const TextStyle(color: Color(0xFF94a3b8)),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        ),
      ),
    );
  }

  Widget _dateField(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: const Color(0xFFf8fafc),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFe2e8f0)),
      ),
      child: Row(
        children: [
          const Icon(Icons.calendar_today_rounded, size: 16, color: _teal),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label.toUpperCase(), style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: _slate, letterSpacing: 0.5)),
                const SizedBox(height: 2),
                Text(value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: _dark)),
              ],
            ),
          ),
          const Icon(Icons.edit_calendar_rounded, size: 14, color: Color(0xFF94a3b8)),
        ],
      ),
    );
  }
}
