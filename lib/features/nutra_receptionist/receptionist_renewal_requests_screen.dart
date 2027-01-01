import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/constants/api_constants.dart';
import '../../core/services/api_service.dart';
import 'receptionist_navigation.dart';
import 'package:nutraite/core/extensions/string_extension.dart';
import 'package:nutraite/core/providers/auth_provider.dart';
import 'package:provider/provider.dart';

class ReceptionistRenewalRequestsScreen extends StatefulWidget {
  final Function(int)? onNavigate;
  const ReceptionistRenewalRequestsScreen({Key? key, this.onNavigate}) : super(key: key);

  @override
  State<ReceptionistRenewalRequestsScreen> createState() => _ReceptionistRenewalRequestsScreenState();
}

class _ReceptionistRenewalRequestsScreenState extends State<ReceptionistRenewalRequestsScreen> {
  List<dynamic> _requests = [];
  List<dynamic> _history = [];
  List<dynamic> _plans = [];
  bool _isLoading = true;
  String _activeTab = 'pending';
  String _searchTerm = '';
  String? _processingId;

  @override
  void initState() {
    super.initState();
    _fetchData();
  }

  Future<void> _fetchData() async {
    setState(() => _isLoading = true);
    try {
      final reqRes = await ApiService.get(ApiConstants.nutraRenewalPending);
      final planRes = await ApiService.get(ApiConstants.nutraMembershipPlans);
      final histRes = await ApiService.get(ApiConstants.nutraRenewalHistory);

      if (mounted) {
        setState(() {
          if (reqRes.data['success'] == true) _requests = reqRes.data['data'] ?? [];
          if (planRes.data['success'] == true) _plans = planRes.data['data'] ?? [];
          if (histRes.data['success'] == true) _history = histRes.data['data'] ?? [];
        });
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to load data: $e'), backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleReject(String requestId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reject Request'),
        content: const Text('Are you sure you want to reject this renewal request?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Reject', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    setState(() => _processingId = requestId);
    try {
      final res = await ApiService.post(ApiConstants.nutraRenewalReject(requestId), data: {'notes': 'Rejected by Receptionist'});
      if (res.data['success'] == true) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Request rejected'), backgroundColor: Colors.green));
        _fetchData();
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Failed to reject request'), backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() => _processingId = null);
    }
  }

  void _showApprovalModal(Map<String, dynamic> request) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _ApprovalModal(
        request: request,
        plans: _plans,
        onSuccess: () {
          Navigator.pop(ctx);
          _fetchData();
        },
      ),
    );
  }

  List<dynamic> get _filteredData {
    final list = _activeTab == 'pending' ? _requests : _history;
    if (_searchTerm.isEmpty) return list;
    return list.where((r) {
      String memberName = '';
      String membershipId = '';
      if (r['member'] is Map) {
        membershipId = r['member']['membershipId']?.toString() ?? '';
        if (r['member']['user'] is Map) {
          memberName = r['member']['user']['fullName']?.toString() ?? r['member']['user']['name']?.toString() ?? '';
        } else {
          memberName = r['member']['name']?.toString() ?? '';
        }
      }
      return memberName.toLowerCase().contains(_searchTerm.toLowerCase()) ||
          membershipId.toLowerCase().contains(_searchTerm.toLowerCase());
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    return Scaffold(
      backgroundColor: Colors.white,
      drawer: NutraReceptionistDrawer(currentRoute: 'Renewal Requests', onNavigate: widget.onNavigate),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: Color(BrandHex.staff)),
        title: const Text('Renewal Requests', style: TextStyle(color: Color(0xFF0f172a), fontWeight: FontWeight.bold)),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(BrandHex.staff)))
          : Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('RENEWAL REQUESTS', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Color(BrandHex.staff), letterSpacing: 1.0)),
                            Text('Pending Member Extensions'.t, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.grey.shade500, letterSpacing: 1.0)),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        decoration: BoxDecoration(color: Colors.grey.shade50, borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.grey.shade200)),
                        child: Column(
                          children: [
                            Text('TOTAL', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: Colors.grey.shade400, letterSpacing: 1)),
                            Text('${_requests.length}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(BrandHex.staff))),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // Tabs
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(color: Colors.grey.shade50, borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.grey.shade200)),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildTab('pending', 'Pending (${_requests.length})', Icons.pending_actions),
                        _buildTab('history', 'History (${_history.length})', Icons.history),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Search
                  TextField(
                    onChanged: (v) => setState(() => _searchTerm = v),
                    decoration: InputDecoration(
                      hintText: 'Search by member name or ID...',
                      hintStyle: TextStyle(color: Colors.grey.shade400, fontWeight: FontWeight.bold),
                      prefixIcon: Icon(Icons.search, color: Colors.grey.shade400),
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: Colors.grey.shade200)),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: Colors.grey.shade200)),
                      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Color(BrandHex.staff), width: 2)),
                    ),
                  ),
                  const SizedBox(height: 20),

                  Expanded(
                    child: _activeTab == 'pending' ? _buildPendingList() : _buildHistoryList(),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildTab(String key, String label, IconData icon) {
    final isActive = _activeTab == key;
    return GestureDetector(
      onTap: () => setState(() => _activeTab = key),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        decoration: BoxDecoration(
          color: isActive ? const Color(BrandHex.staff) : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          boxShadow: isActive ? [BoxShadow(color: const Color(BrandHex.staff).withOpacity(0.3), blurRadius: 8, offset: const Offset(0, 4))] : [],
        ),
        child: Row(
          children: [
            Icon(icon, size: 16, color: isActive ? Colors.white : Colors.grey.shade500),
            const SizedBox(width: 8),
            Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 1, color: isActive ? Colors.white : Colors.grey.shade500)),
          ],
        ),
      ),
    );
  }

  Widget _buildPendingList() {
    final list = _filteredData;
    if (list.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.schedule, size: 48, color: Colors.grey.shade300),
            const SizedBox(height: 16),
            Text('NO PENDING RENEWAL REQUESTS', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Colors.grey.shade400, letterSpacing: 2)),
          ],
        ),
      );
    }

    return ListView.builder(
      itemCount: list.length,
      itemBuilder: (ctx, i) {
        final r = list[i];
        String memberName = 'Unknown Member';
        String membershipId = '';
        if (r['member'] is Map) {
          membershipId = r['member']['membershipId']?.toString() ?? '';
          if (r['member']['user'] is Map) {
            memberName = r['member']['user']['fullName']?.toString() ?? r['member']['user']['name']?.toString() ?? 'Unknown Member';
          } else if (r['member']['name'] != null) {
            memberName = r['member']['name']?.toString() ?? 'Unknown Member';
          }
        }
        final currentPlan = r['currentPlan'] is Map ? (r['currentPlan']['name']?.toString() ?? 'N/A') : r['currentPlan']?.toString() ?? 'N/A';
        final reqPlan = r['requestedPlan'] is Map ? (r['requestedPlan']['name']?.toString() ?? 'N/A') : 'N/A';
        final reqPrice = r['requestedPlan'] is Map ? (r['requestedPlan']['price']?.toString() ?? '0') : '0';
        final isProcessing = _processingId == r['_id'];

        return Container(
          margin: const EdgeInsets.only(bottom: 16),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.grey.shade200),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(color: const Color(BrandHex.staffTint), borderRadius: BorderRadius.circular(16)),
                    child: const Icon(Icons.person, color: Color(BrandHex.staff), size: 20),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(memberName.toUpperCase(), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Color(0xFF1e293b), letterSpacing: 1)),
                        Text(membershipId, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.grey.shade500, letterSpacing: 2)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: Colors.grey.shade50, borderRadius: BorderRadius.circular(12)),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    Expanded(
                      child: Column(
                        children: [
                          Text('CURRENT', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: Colors.grey.shade400, letterSpacing: 1.5)),
                          const SizedBox(height: 4),
                          Text(currentPlan, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
                        ],
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: Icon(Icons.arrow_forward, color: Color(BrandHex.staff), size: 16),
                    ),
                    Expanded(
                      child: Column(
                        children: [
                          Text('REQUESTED', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: Colors.teal.shade400, letterSpacing: 1.5)),
                          const SizedBox(height: 4),
                          Text(reqPlan, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF1e293b))),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('PRICE', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: Colors.grey.shade400, letterSpacing: 2)),
                      const SizedBox(height: 4),
                      Text('₹$reqPrice', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Color(0xFF1e293b))),
                    ],
                  ),
                  Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.cancel, color: Colors.red),
                        onPressed: isProcessing ? null : () => _handleReject(r['_id']),
                      ),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(BrandHex.staff),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        icon: isProcessing
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                            : const Icon(Icons.check_circle, size: 16, color: Colors.white),
                        label: const Text('APPROVE', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 1.0, color: Colors.white)),
                        onPressed: isProcessing ? null : () => _showApprovalModal(r),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildHistoryList() {
    final list = _filteredData;
    if (list.isEmpty) {
      return Center(child: Text('No decision history found', style: TextStyle(color: Colors.grey.shade400, fontWeight: FontWeight.bold)));
    }

    return Container(
      decoration: BoxDecoration(border: Border.all(color: Colors.grey.shade200), borderRadius: BorderRadius.circular(20)),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: ListView.separated(
          itemCount: list.length,
          separatorBuilder: (_, __) => Divider(height: 1, color: Colors.grey.shade100),
          itemBuilder: (ctx, i) {
            final h = list[i];
            String memberName = 'Unknown Member';
            String membershipId = '';
            if (h['member'] is Map) {
              membershipId = h['member']['membershipId']?.toString() ?? '';
              if (h['member']['user'] is Map) {
                memberName = h['member']['user']['fullName']?.toString() ?? h['member']['user']['name']?.toString() ?? 'Unknown Member';
              } else if (h['member']['name'] != null) {
                memberName = h['member']['name']?.toString() ?? 'Unknown Member';
              }
            }
            final status = h['status']?.toString() ?? 'Unknown';
            final planName = h['requestedPlan'] is Map ? (h['requestedPlan']['name']?.toString() ?? 'N/A') : 'N/A';
            final date = h['updatedAt'] != null ? DateFormat('dd MMM yyyy').format(DateTime.parse(h['updatedAt'])) : 'N/A';
            final isApproved = status == 'Approved';

            return Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(memberName.toUpperCase(), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: Color(0xFF1e293b), letterSpacing: 1)),
                        Text(membershipId, style: TextStyle(fontSize: 10, color: Colors.grey.shade500, letterSpacing: 1.5)),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            const Icon(Icons.bolt, size: 14, color: Color(BrandHex.staff)),
                            const SizedBox(width: 4),
                            Text(planName.toUpperCase(), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFF475569), letterSpacing: 1)),
                          ],
                        ),
                        Text(date, style: TextStyle(fontSize: 10, color: Colors.grey.shade400, letterSpacing: 1)),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: isApproved ? const Color(BrandHex.staffTint) : Colors.red.shade50,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(isApproved ? Icons.check_circle : Icons.cancel, size: 12, color: isApproved ? const Color(BrandHex.staff) : Colors.red),
                            const SizedBox(width: 4),
                            Text(status.toUpperCase(), style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: 1.0, color: isApproved ? const Color(BrandHex.staff) : Colors.red)),
                          ],
                        ),
                      ),
                      if (isApproved)
                        TextButton(
                          onPressed: () async {
                            final memberId = h['member'] is Map ? h['member']['_id'] : h['member'];
                            if (memberId != null) {
                              final url = Uri.parse('https://acczite.in/nutra/receipt/member/$memberId');
                              try { await launchUrl(url, mode: LaunchMode.externalApplication); } catch (_) {}
                            }
                          },
                          style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2), minimumSize: Size.zero, tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                          child: const Text('VIEW RECEIPT', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Color(BrandHex.staff), letterSpacing: 1.0, decoration: TextDecoration.underline)),
                        ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _ApprovalModal extends StatefulWidget {
  final Map<String, dynamic> request;
  final List<dynamic> plans;
  final VoidCallback onSuccess;

  const _ApprovalModal({Key? key, required this.request, required this.plans, required this.onSuccess}) : super(key: key);

  @override
  State<_ApprovalModal> createState() => _ApprovalModalState();
}

class _ApprovalModalState extends State<_ApprovalModal> {
  late String _planId;
  String _discountType = 'Amount';
  double _discountValue = 0;
  double _finalAmount = 0;
  double _paidAmount = 0;
  DateTime _startDate = DateTime.now();
  DateTime _endDate = DateTime.now();
  DateTime _nextPaymentDate = DateTime.now();
  String _paymentMode = 'Cash';
  final TextEditingController _notesCtrl = TextEditingController();
  final TextEditingController _discCtrl = TextEditingController(text: '0');
  final TextEditingController _paidCtrl = TextEditingController();
  bool _isProcessing = false;

  @override
  void initState() {
    super.initState();
    final reqPlan = widget.request['requestedPlan'];
    _planId = reqPlan?['_id'] ?? reqPlan?['id'] ?? '';
    final startStr = widget.request['requestedStartDate'];
    if (startStr != null) {
      try { _startDate = DateTime.parse(startStr); } catch (_) {}
    }
    _notesCtrl.text = 'Renewal approved for ${reqPlan?['name'] ?? 'Plan'}';
    _calculateAll();
  }

  void _calculateAll() {
    final plan = widget.plans.firstWhere((p) => p['_id'] == _planId, orElse: () => null);
    if (plan == null) return;
    int duration = plan['duration'] ?? plan['customDurationDays'] ?? 30;
    _endDate = _startDate.add(Duration(days: duration));
    _nextPaymentDate = _endDate;
    double basePrice = double.tryParse(plan['price']?.toString() ?? '0') ?? 0;
    double disc = _discountType == 'Percentage' ? (basePrice * _discountValue) / 100 : _discountValue;
    _finalAmount = (basePrice - disc) > 0 ? (basePrice - disc) : 0;
    _paidAmount = _finalAmount;
    _paidCtrl.text = _paidAmount.toStringAsFixed(0);
  }

  Future<void> _submit() async {
    setState(() => _isProcessing = true);
    try {
      final payload = {
        'planId': _planId,
        'discountType': _discountType,
        'discountValue': _discountValue,
        'finalAmount': _finalAmount,
        'paidAmount': double.tryParse(_paidCtrl.text) ?? 0,
        'startDate': DateFormat('yyyy-MM-dd').format(_startDate),
        'endDate': DateFormat('yyyy-MM-dd').format(_endDate),
        'nextPaymentDate': DateFormat('yyyy-MM-dd').format(_nextPaymentDate),
        'paymentMode': _paymentMode,
        'notes': _notesCtrl.text.trim(),
      };
      final reqId = widget.request['_id'];
      final res = await ApiService.post(ApiConstants.nutraRenewalApprove(reqId), data: payload);
      if (res.data['success'] == true) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Membership renewed successfully!'), backgroundColor: Colors.green));
        widget.onSuccess();
      } else {
        throw Exception(res.data['message'] ?? 'Failed to approve');
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _selectDate(BuildContext context, DateTime current, Function(DateTime) onSelect) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      builder: (context, child) => Theme(data: Theme.of(context).copyWith(colorScheme: const ColorScheme.light(primary: Color(BrandHex.staff))), child: child!),
    );
    if (picked != null) {
      setState(() { onSelect(picked); _calculateAll(); });
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: Container(
        width: 800,
        padding: const EdgeInsets.all(32),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('MEMBERSHIP DETAILS', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(BrandHex.staff), letterSpacing: 2)),
              const SizedBox(height: 8),
              Text('Approve Renewal for ${widget.request['member']?['user']?['fullName'] ?? widget.request['member']?['user']?['name'] ?? ''}', style: const TextStyle(fontSize: 14, color: Colors.grey)),
              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(color: Colors.white, border: Border.all(color: Colors.grey.shade200), borderRadius: BorderRadius.circular(24)),
                child: Column(
                  children: [
                    DropdownButtonFormField<String>(
                      decoration: const InputDecoration(labelText: 'Select Membership Plan', border: OutlineInputBorder()),
                      value: widget.plans.map((p) => p['_id'].toString()).contains(_planId) ? _planId : null,
                      items: widget.plans.map((p) => DropdownMenuItem<String>(value: p['_id'].toString(), child: Text('${p['name']} - ₹${p['price']}'))).toList(),
                      onChanged: (v) { if (v != null) setState(() { _planId = v; _calculateAll(); }); },
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            decoration: const InputDecoration(labelText: 'Discount Type', border: OutlineInputBorder()),
                            value: _discountType,
                            items: const [
                              DropdownMenuItem(value: 'Percentage', child: Text('Percentage %')),
                              DropdownMenuItem(value: 'Amount', child: Text('Amount ₹')),
                            ],
                            onChanged: (v) { if (v != null) setState(() { _discountType = v; _calculateAll(); }); },
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: TextFormField(
                            controller: _discCtrl,
                            decoration: const InputDecoration(labelText: 'Discount Value', border: OutlineInputBorder()),
                            keyboardType: TextInputType.number,
                            onChanged: (v) { _discountValue = double.tryParse(v) ?? 0; _calculateAll(); },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: () => _selectDate(context, _startDate, (d) => _startDate = d),
                            child: InputDecorator(
                              decoration: const InputDecoration(labelText: 'Start Date *', border: OutlineInputBorder()),
                              child: Text(DateFormat('yyyy-MM-dd').format(_startDate)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: InkWell(
                            onTap: () => _selectDate(context, _endDate, (d) => _endDate = d),
                            child: InputDecorator(
                              decoration: const InputDecoration(labelText: 'End Date *', border: OutlineInputBorder()),
                              child: Text(DateFormat('yyyy-MM-dd').format(_endDate)),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            readOnly: true,
                            decoration: const InputDecoration(labelText: 'Final Amount', border: OutlineInputBorder(), filled: true, fillColor: Color(0xFFF8FAFC)),
                            controller: TextEditingController(text: _finalAmount.toStringAsFixed(0)),
                            style: const TextStyle(fontWeight: FontWeight.bold, color: Color(BrandHex.staff)),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: TextFormField(
                            controller: _paidCtrl,
                            decoration: const InputDecoration(labelText: 'Paid Amount *', border: OutlineInputBorder()),
                            keyboardType: TextInputType.number,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: () => _selectDate(context, _nextPaymentDate, (d) => _nextPaymentDate = d),
                            child: InputDecorator(
                              decoration: const InputDecoration(labelText: 'Next Payment Date', border: OutlineInputBorder()),
                              child: Text(DateFormat('yyyy-MM-dd').format(_nextPaymentDate)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            decoration: const InputDecoration(labelText: 'Payment Mode', border: OutlineInputBorder()),
                            value: _paymentMode,
                            items: const [
                              DropdownMenuItem(value: 'Cash', child: Text('Cash')),
                              DropdownMenuItem(value: 'UPI', child: Text('UPI')),
                              DropdownMenuItem(value: 'Card', child: Text('Card')),
                              DropdownMenuItem(value: 'Bank Transfer', child: Text('Bank Transfer')),
                            ],
                            onChanged: (v) { if (v != null) setState(() => _paymentMode = v); },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              TextFormField(
                controller: _notesCtrl,
                maxLines: 3,
                decoration: InputDecoration(labelText: 'Notes', border: OutlineInputBorder(borderRadius: BorderRadius.circular(16))),
              ),
              const SizedBox(height: 32),
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 20), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)), backgroundColor: Colors.grey.shade100),
                      onPressed: () => Navigator.pop(context),
                      child: Text('CANCEL', style: TextStyle(color: Colors.grey.shade600, fontWeight: FontWeight.w900, letterSpacing: 1.5)),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(BrandHex.staff), padding: const EdgeInsets.symmetric(vertical: 20), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                      onPressed: _isProcessing ? null : _submit,
                      child: _isProcessing
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                          : const Text('COMPLETE RENEWAL', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, letterSpacing: 1.5)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
