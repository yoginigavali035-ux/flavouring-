import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/constants/api_constants.dart';
import '../../core/services/api_service.dart';
import 'admin_navigation.dart';
import 'package:nutraite/core/extensions/string_extension.dart';
import 'package:nutraite/core/providers/auth_provider.dart';
import 'package:provider/provider.dart';

const Color _kPrimary = Color(0xFF667eea);
const Color _kSecondary = Color(0xFF764ba2);
const Color _kBorder = Color(0xFFf1f5f9);
const Color _kBg = Color(0xFFf8fafc);

class AdminReportsScreen extends StatefulWidget {
  const AdminReportsScreen({Key? key}) : super(key: key);

  @override
  State<AdminReportsScreen> createState() => _AdminReportsScreenState();
}

class _AdminReportsScreenState extends State<AdminReportsScreen> with SingleTickerProviderStateMixin {
  late TabController _tab;

  // Analytics dashboard
  Map<String, dynamic> _dashboard = {};
  bool _loadingDashboard = true;

  // Revenue
  List<dynamic> _revenuePayments = [];
  bool _loadingRevenue = true;
  int _selectedMonths = 1;

  // Monthly report
  Map<String, dynamic> _monthlyReport = {};
  bool _loadingMonthly = true;
  DateTime _selectedMonth = DateTime.now();

  // Trainer performance
  List<dynamic> _trainerStats = [];
  Map<String, dynamic> _trainerTotals = {};
  bool _loadingTrainers = true;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 4, vsync: this);
    _fetchDashboard();
    _fetchRevenue();
    _fetchMonthlyReport();
    _fetchTrainerPerformance();
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  Future<void> _fetchDashboard() async {
    setState(() => _loadingDashboard = true);
    try {
      final res = await ApiService.get(ApiConstants.nutraAnalyticsDashboard);
      final data = res.data['data'] ?? res.data;
      if (mounted) setState(() => _dashboard = (data is Map) ? Map<String, dynamic>.from(data) : {});
    } catch (e) {
      debugPrint('Error fetching dashboard: $e');
    } finally {
      if (mounted) setState(() => _loadingDashboard = false);
    }
  }

  Future<void> _fetchRevenue() async {
    setState(() => _loadingRevenue = true);
    try {
      final res = await ApiService.get(ApiConstants.nutraAnalyticsRevenue, queryParams: {'months': _selectedMonths});
      final data = res.data['data'] ?? res.data;
      final breakdown = (data is Map) ? (data['breakdown'] ?? {}) : {};
      if (mounted) setState(() => _revenuePayments = (breakdown['payments'] is List) ? List.from(breakdown['payments']) : []);
    } catch (e) {
      debugPrint('Error fetching revenue: $e');
    } finally {
      if (mounted) setState(() => _loadingRevenue = false);
    }
  }

  Future<void> _fetchMonthlyReport() async {
    setState(() => _loadingMonthly = true);
    try {
      final monthStr = DateFormat('yyyy-MM').format(_selectedMonth);
      final res = await ApiService.get(ApiConstants.nutraAnalyticsMonthlyReport, queryParams: {'month': monthStr});
      final data = res.data['data'] ?? res.data;
      if (mounted) setState(() => _monthlyReport = (data is Map) ? Map<String, dynamic>.from(data) : {});
    } catch (e) {
      debugPrint('Error fetching monthly report: $e');
    } finally {
      if (mounted) setState(() => _loadingMonthly = false);
    }
  }

  Future<void> _fetchTrainerPerformance() async {
    setState(() => _loadingTrainers = true);
    try {
      final res = await ApiService.get(ApiConstants.nutraTrainerPerformance);
      final data = res.data['data'] ?? res.data;
      if (data is Map) {
        if (mounted) setState(() {
          _trainerStats = (data['trainerStats'] is List) ? List.from(data['trainerStats']) : [];
          _trainerTotals = (data['totals'] is Map) ? Map<String, dynamic>.from(data['totals']) : {};
        });
      }
    } catch (e) {
      debugPrint('Error fetching trainer performance: $e');
    } finally {
      if (mounted) setState(() => _loadingTrainers = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    return Scaffold(
      backgroundColor: _kBg,
      appBar: AppBar(
        title: const Text('Reports & Analytics', style: TextStyle(color: Color(0xFF0f172a), fontWeight: FontWeight.bold)),
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: _kPrimary),
        bottom: TabBar(
          controller: _tab,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          labelColor: _kPrimary,
          unselectedLabelColor: Colors.grey,
          indicatorColor: _kPrimary,
          labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: 0.5),
          tabs: const [
            Tab(text: 'ANALYTICS'),
            Tab(text: 'REVENUE'),
            Tab(text: 'MONTHLY'),
            Tab(text: 'TRAINERS'),
          ],
        ),
      ),
      drawer: const NutraAdminDrawer(currentRoute: 'Reports'),
      body: TabBarView(
        controller: _tab,
        children: [
          _buildAnalyticsTab(),
          _buildRevenueTab(),
          _buildMonthlyTab(),
          _buildTrainerTab(),
        ],
      ),
    );
  }

  // ── ANALYTICS TAB ──
  Widget _buildAnalyticsTab() {
    if (_loadingDashboard) return const Center(child: CircularProgressIndicator(color: _kPrimary));
    final totalMembers = _dashboard['totalMembers'] ?? 0;
    final distribution = (_dashboard['membershipDistribution'] is List) ? List.from(_dashboard['membershipDistribution']) : [];
    final revenue = (_dashboard['membershipRevenue'] is List) ? List.from(_dashboard['membershipRevenue']) : [];
    final planDistribution = (_dashboard['yearlyPlanDistribution'] is List) ? List.from(_dashboard['yearlyPlanDistribution']) : [];

    double totalRev = 0;
    for (final r in revenue) {
      totalRev += _toDouble(r['totalRevenue'] ?? r['amount'] ?? 0);
    }

    return RefreshIndicator(
      color: _kPrimary,
      onRefresh: _fetchDashboard,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(child: _statCard('Total Members', '$totalMembers', Icons.people_outline, _kPrimary)),
              const SizedBox(width: 12),
              Expanded(child: _statCard('Total Revenue', '₹${_formatNum(totalRev)}', Icons.account_balance_wallet_outlined, Colors.green)),
            ]),
            const SizedBox(height: 20),
            if (distribution.isNotEmpty)
              _sectionCard(
                title: 'Membership Distribution',
                children: distribution.map<Widget>((d) => _distributionRow(d['membership'] ?? d['plan'] ?? 'Plan', d['count'] ?? 0, totalMembers)).toList(),
              ),
            if (planDistribution.isNotEmpty) ...[
              const SizedBox(height: 16),
              _sectionCard(
                title: 'Plan Distribution (Year)',
                children: planDistribution.map<Widget>((d) => _distributionRow(d['plan'] ?? d['name'] ?? 'Plan', d['count'] ?? 0, totalMembers)).toList(),
              ),
            ],
            if (revenue.isNotEmpty) ...[
              const SizedBox(height: 16),
              _sectionCard(
                title: 'Revenue by Plan',
                children: revenue.map<Widget>((r) => _revenueDistRow(r['membership'] ?? r['plan'] ?? 'Plan', r['totalRevenue'] ?? r['amount'] ?? 0, totalRev)).toList(),
              ),
            ],
            if (distribution.isEmpty && planDistribution.isEmpty && revenue.isEmpty) ...[
              const SizedBox(height: 60),
              _emptyState(Icons.bar_chart_outlined, 'No analytics data available yet.'),
            ],
          ],
        ),
      ),
    );
  }

  // ── Shared building blocks (matches Enquiries section design) ──

  /// Stat card with an icon badge — mirrors the Enquiries stats grid style.
  Widget _statCard(String label, String value, IconData icon, Color color) {
    final isMobile = MediaQuery.of(context).size.width < 600;
    return Container(
      padding: EdgeInsets.all(isMobile ? 12 : 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _kBorder),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 10, offset: const Offset(0, 4)),
        ],
      ),
      child: isMobile
          ? Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(10)),
                  child: Icon(icon, color: color, size: 18),
                ),
                const SizedBox(height: 10),
                Text(
                  label.toUpperCase(),
                  style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Colors.grey, letterSpacing: 0.5),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Color(0xFF1e293b)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            )
          : Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(12)),
                  child: Icon(icon, color: color, size: 24),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        label.toUpperCase(),
                        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.grey, letterSpacing: 0.5),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        value,
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Color(0xFF1e293b)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  /// White rounded section container with a title — mirrors the Enquiries chart cards.
  Widget _sectionCard({required String title, required List<Widget> children}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: _kBorder)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title.toUpperCase(), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF1e293b), letterSpacing: 1)),
          const SizedBox(height: 16),
          ...children,
        ],
      ),
    );
  }

  Widget _sectionTitle(String title) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(title.toUpperCase(), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF1e293b), letterSpacing: 1)),
  );

  Widget _distributionRow(String label, dynamic count, dynamic total) {
    final pct = (total is num && total > 0) ? (_toDouble(count) / _toDouble(total)) : 0.0;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: _kBg, borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF1e293b)))),
          Text('$count members'.t, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: _kPrimary)),
        ]),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: pct.clamp(0.0, 1.0),
            backgroundColor: Colors.grey.shade200,
            color: _kPrimary,
            minHeight: 6,
          ),
        ),
        const SizedBox(height: 4),
        Text('${(pct * 100).toStringAsFixed(1)}% of total', style: TextStyle(fontSize: 10, color: Colors.grey.shade500, fontWeight: FontWeight.w600)),
      ]),
    );
  }

  Widget _revenueDistRow(String label, dynamic amount, double total) {
    final pct = total > 0 ? (_toDouble(amount) / total) : 0.0;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: _kBg, borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF1e293b)))),
          Text('₹${_formatNum(_toDouble(amount))}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.green)),
        ]),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: pct.clamp(0.0, 1.0),
            backgroundColor: Colors.grey.shade200,
            color: Colors.green,
            minHeight: 6,
          ),
        ),
        const SizedBox(height: 4),
        Text('${(pct * 100).toStringAsFixed(1)}% of revenue', style: TextStyle(fontSize: 10, color: Colors.grey.shade500, fontWeight: FontWeight.w600)),
      ]),
    );
  }

  // ── REVENUE TAB ──
  Widget _buildRevenueTab() {
    double totalCollected = 0;
    double totalDue = 0;
    for (final p in _revenuePayments) {
      totalCollected += _toDouble(p['amount'] ?? 0);
      totalDue += _toDouble(p['dueAmount'] ?? 0);
    }

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          decoration: const BoxDecoration(color: Colors.white, border: Border(bottom: BorderSide(color: _kBorder))),
          child: Row(
            children: [
              Expanded(child: Text('Filter:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.grey.shade600))),
              ...[1, 3, 6, 12].map((m) => Padding(
                padding: const EdgeInsets.only(left: 8),
                child: GestureDetector(
                  onTap: () { setState(() { _selectedMonths = m; }); _fetchRevenue(); },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: _selectedMonths == m ? _kPrimary : _kBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: _selectedMonths == m ? _kPrimary : _kBorder),
                    ),
                    child: Text('${m}M', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: _selectedMonths == m ? Colors.white : Colors.grey.shade700)),
                  ),
                ),
              )),
            ],
          ),
        ),
        if (!_loadingRevenue) Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          child: Row(children: [
            Expanded(child: _statCard('Collected', '₹${_formatNum(totalCollected)}', Icons.trending_up, Colors.green)),
            const SizedBox(width: 10),
            Expanded(child: _statCard('Due', '₹${_formatNum(totalDue)}', Icons.error_outline, Colors.red)),
            const SizedBox(width: 10),
            Expanded(child: _statCard('Payments', '${_revenuePayments.length}', Icons.receipt_long_outlined, _kPrimary)),
          ]),
        ),
        const SizedBox(height: 12),
        if (_loadingRevenue)
          const Expanded(child: Center(child: CircularProgressIndicator(color: _kPrimary)))
        else if (_revenuePayments.isEmpty)
          Expanded(child: _emptyState(Icons.receipt_long_outlined, 'No revenue data for this period.'))
        else
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              itemCount: _revenuePayments.length,
              itemBuilder: (ctx, i) => _paymentCard(_revenuePayments[i]),
            ),
          ),
      ],
    );
  }

  Widget _paymentCard(dynamic p) {
    final date = p['date'] != null ? DateFormat('dd MMM yyyy').format(DateTime.tryParse(p['date'].toString()) ?? DateTime.now()) : 'N/A';
    final amount = _toDouble(p['amount'] ?? 0);
    final due = _toDouble(p['dueAmount'] ?? 0);
    final isRenewal = (p['type'] ?? '').toString().toLowerCase() == 'renewal';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _kBorder),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 10, offset: const Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(p['memberName'] ?? 'Unknown', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFF1e293b)))),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: isRenewal ? Colors.purple.shade50 : Colors.blue.shade50, borderRadius: BorderRadius.circular(8)),
                child: Text(isRenewal ? 'RENEWAL' : 'NEW', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: isRenewal ? Colors.purple : Colors.blue, letterSpacing: 0.6)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(children: [
            Icon(Icons.phone_outlined, size: 12, color: Colors.grey.shade400),
            const SizedBox(width: 4),
            Text(p['mobile'] ?? p['phone'] ?? 'N/A', style: TextStyle(fontSize: 11, color: Colors.grey.shade500, fontWeight: FontWeight.w600)),
            const SizedBox(width: 12),
            Icon(Icons.restaurant_menu_outlined, size: 12, color: Colors.grey.shade400),
            const SizedBox(width: 4),
            Expanded(child: Text(p['plan'] ?? 'No Plan', style: TextStyle(fontSize: 11, color: Colors.grey.shade500, fontWeight: FontWeight.w600), overflow: TextOverflow.ellipsis)),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            _payCell('Collected', '₹${_formatNum(amount)}', Colors.green),
            const SizedBox(width: 10),
            if (due > 0) _payCell('Due', '₹${_formatNum(due)}', Colors.red),
            if (due > 0) const SizedBox(width: 10),
            _payCell('Mode', p['paymentMode'] ?? 'N/A', _kPrimary),
            const Spacer(),
            Text(date, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.grey.shade400)),
          ]),
          if (p['nextPaymentDate'] != null) ...[
            const SizedBox(height: 6),
            Row(children: [
              Icon(Icons.event_outlined, size: 12, color: Colors.grey.shade400),
              const SizedBox(width: 4),
              Text('Next: ${DateFormat('dd MMM yyyy').format(DateTime.tryParse(p['nextPaymentDate'].toString()) ?? DateTime.now())}', style: TextStyle(fontSize: 11, color: Colors.grey.shade400, fontWeight: FontWeight.w600)),
            ]),
          ],
        ],
      ),
    );
  }

  Widget _payCell(String label, String value, Color color) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label.toUpperCase(), style: TextStyle(fontSize: 8, fontWeight: FontWeight.w700, color: Colors.grey.shade400, letterSpacing: 0.5)),
      const SizedBox(height: 1),
      Text(value, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: color)),
    ]);
  }

  // ── MONTHLY TAB ──
  Widget _buildMonthlyTab() {
    final summary = (_monthlyReport['summary'] is Map) ? _monthlyReport['summary'] as Map : {};
    final popularPlans = (_monthlyReport['popularPlans'] is List) ? List.from(_monthlyReport['popularPlans']) : [];
    final newMembers = (_monthlyReport['newMembers'] is List) ? List.from(_monthlyReport['newMembers']) : [];
    final renewals = (_monthlyReport['renewals'] is List) ? List.from(_monthlyReport['renewals']) : [];

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
          decoration: const BoxDecoration(color: Colors.white, border: Border(bottom: BorderSide(color: _kBorder))),
          child: Row(
            children: [
              Expanded(
                child: Text(DateFormat('MMMM yyyy').format(_selectedMonth), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Color(0xFF1e293b))),
              ),
              IconButton(
                icon: const Icon(Icons.arrow_back_ios, size: 18, color: _kPrimary),
                onPressed: () { setState(() => _selectedMonth = DateTime(_selectedMonth.year, _selectedMonth.month - 1)); _fetchMonthlyReport(); },
                constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
              ),
              IconButton(
                icon: const Icon(Icons.arrow_forward_ios, size: 18, color: _kPrimary),
                onPressed: _selectedMonth.year == DateTime.now().year && _selectedMonth.month == DateTime.now().month
                    ? null
                    : () { setState(() => _selectedMonth = DateTime(_selectedMonth.year, _selectedMonth.month + 1)); _fetchMonthlyReport(); },
                constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
              ),
              TextButton(
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _selectedMonth,
                    firstDate: DateTime(2020),
                    lastDate: DateTime.now(),
                    initialDatePickerMode: DatePickerMode.year,
                  );
                  if (picked != null) { setState(() => _selectedMonth = picked); _fetchMonthlyReport(); }
                },
                child: const Text('Pick Month', style: TextStyle(color: _kPrimary, fontWeight: FontWeight.w700, fontSize: 12)),
              ),
            ],
          ),
        ),
        if (_loadingMonthly)
          const Expanded(child: Center(child: CircularProgressIndicator(color: _kPrimary)))
        else
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Expanded(child: _statCard('New Revenue', '₹${_formatNum(_toDouble(summary['newRevenue'] ?? 0))}', Icons.fiber_new_outlined, Colors.green)),
                    const SizedBox(width: 10),
                    Expanded(child: _statCard('Renewal Revenue', '₹${_formatNum(_toDouble(summary['renewalRevenue'] ?? 0))}', Icons.autorenew_outlined, Colors.blue)),
                  ]),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(child: _statCard('New Members', '${summary['newRegistrationsCount'] ?? 0}', Icons.person_add_outlined, _kPrimary)),
                    const SizedBox(width: 10),
                    Expanded(child: _statCard('Renewals', '${summary['renewalCount'] ?? 0}', Icons.refresh_outlined, Colors.orange)),
                  ]),
                  if (popularPlans.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    _sectionCard(
                      title: 'Popular Plans',
                      children: popularPlans.asMap().entries.map<Widget>((e) => _rankedRow(e.key + 1, e.value['name'] ?? 'Plan', '${e.value['count'] ?? 0} members', _kPrimary)).toList(),
                    ),
                  ],
                  if (newMembers.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    _sectionCard(
                      title: 'New Members (${newMembers.length})',
                      children: newMembers.map<Widget>((m) => _memberListTile(m)).toList(),
                    ),
                  ],
                  if (renewals.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    _sectionCard(
                      title: 'Renewals (${renewals.length})',
                      children: renewals.map<Widget>((m) => _memberListTile(m)).toList(),
                    ),
                  ],
                  if (popularPlans.isEmpty && newMembers.isEmpty && renewals.isEmpty) ...[
                    const SizedBox(height: 60),
                    _emptyState(Icons.calendar_month_outlined, 'No activity recorded for this month.'),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _rankedRow(int rank, String name, String sub, Color color) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(color: _kBg, borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        Container(
          width: 28, height: 28,
          decoration: BoxDecoration(color: rank <= 3 ? color.withOpacity(0.15) : Colors.grey.shade200, borderRadius: BorderRadius.circular(8)),
          alignment: Alignment.center,
          child: Text('$rank', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: rank <= 3 ? color : Colors.grey.shade500)),
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF1e293b)))),
        Text(sub, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: color)),
      ]),
    );
  }

  Widget _memberListTile(dynamic m) {
    final name = m['name'] ?? m['fullName'] ?? m['memberName'] ?? 'Unknown';
    final phone = m['mobile'] ?? m['phone'] ?? '';
    final plan = m['planName'] ?? m['membership'] ?? '';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(color: _kBg, borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        CircleAvatar(radius: 16, backgroundColor: _kPrimary.withOpacity(0.1), child: Text(name.isNotEmpty ? name[0].toUpperCase() : 'U', style: const TextStyle(color: _kPrimary, fontWeight: FontWeight.bold, fontSize: 12))),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
            if (phone.isNotEmpty || plan.isNotEmpty)
              Text(plan.isNotEmpty ? '$plan · $phone' : phone, style: TextStyle(fontSize: 11, color: Colors.grey.shade500, fontWeight: FontWeight.w600), overflow: TextOverflow.ellipsis),
          ]),
        ),
      ]),
    );
  }

  // ── TRAINER PERFORMANCE TAB ──
  Widget _buildTrainerTab() {
    if (_loadingTrainers) return const Center(child: CircularProgressIndicator(color: _kPrimary));
    if (_trainerStats.isEmpty) return _emptyState(Icons.person_outlined, 'No trainer performance data available.');

    final totalFeedback = _toDouble(_trainerTotals['feedback'] ?? 0);
    final totalComplaints = _toDouble(_trainerTotals['complaints'] ?? 0);
    final totalRatio = _toDouble(_trainerTotals['ratio'] ?? _trainerTotals['performanceRatio'] ?? 0);

    return RefreshIndicator(
      color: _kPrimary,
      onRefresh: _fetchTrainerPerformance,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Row(children: [
            Expanded(child: _statCard('Total Feedback', '${totalFeedback.toInt()}', Icons.thumb_up_alt_outlined, Colors.green)),
            const SizedBox(width: 10),
            Expanded(child: _statCard('Total Complaints', '${totalComplaints.toInt()}', Icons.report_gmailerrorred_outlined, Colors.red)),
            const SizedBox(width: 10),
            Expanded(child: _statCard('Avg Ratio', '${totalRatio.toStringAsFixed(1)}%', Icons.auto_graph, _kPrimary)),
          ]),
          const SizedBox(height: 20),
          _sectionTitle('Trainer Breakdown'),
          ..._trainerStats.map((t) => _trainerCard(t)),
        ],
      ),
    );
  }

  Widget _trainerCard(dynamic t) {
    final name = t['name'] ?? t['trainerName'] ?? 'Unknown';
    final membersAssigned = t['membersAssigned'] ?? 0;
    final feedback = _toDouble(t['feedback'] ?? 0);
    final complaints = _toDouble(t['complaints'] ?? 0);
    final ratio = _toDouble(t['performanceRatio'] ?? t['ratio'] ?? 0);
    final ratioColor = ratio >= 75 ? Colors.green : (ratio >= 50 ? Colors.orange : Colors.red);

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _kBorder),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 10, offset: const Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            CircleAvatar(
              radius: 22,
              backgroundColor: _kPrimary.withOpacity(0.1),
              child: Text(name.isNotEmpty ? name[0].toUpperCase() : 'T', style: const TextStyle(color: _kPrimary, fontWeight: FontWeight.bold, fontSize: 16)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Color(0xFF1e293b))),
                Text('$membersAssigned members assigned'.t, style: TextStyle(fontSize: 12, color: Colors.grey.shade500, fontWeight: FontWeight.w600)),
              ]),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(color: ratioColor.withOpacity(0.1), borderRadius: BorderRadius.circular(12)),
              child: Text('${ratio.toStringAsFixed(1)}%', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: ratioColor)),
            ),
          ]),
          const SizedBox(height: 14),
          Row(children: [
            _trainerStat('Feedback', '${feedback.toInt()}', Colors.green),
            _trainerStat('Complaints', '${complaints.toInt()}', Colors.red),
            _trainerStat('Performance', '${ratio.toStringAsFixed(1)}%', ratioColor),
          ]),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: (ratio / 100).clamp(0.0, 1.0),
              backgroundColor: Colors.grey.shade200,
              color: ratioColor,
              minHeight: 6,
            ),
          ),
        ],
      ),
    );
  }

  Widget _trainerStat(String label, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(children: [
          Text(value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: color)),
          Text(label.toUpperCase(), style: TextStyle(fontSize: 8, fontWeight: FontWeight.w700, color: Colors.grey.shade400, letterSpacing: 0.4)),
        ]),
      ),
    );
  }

  Widget _emptyState(IconData icon, String text) {
    return Center(
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(icon, size: 48, color: Colors.grey.shade300),
        const SizedBox(height: 12),
        Text(text, style: TextStyle(color: Colors.grey.shade400, fontWeight: FontWeight.w700)),
      ]),
    );
  }

  double _toDouble(dynamic v) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v) ?? 0.0;
    return 0.0;
  }

  String _formatNum(double v) {
    if (v >= 100000) return '${(v / 100000).toStringAsFixed(1)}L';
    if (v >= 1000) return '${(v / 1000).toStringAsFixed(1)}K';
    return v.toStringAsFixed(0);
  }
}
