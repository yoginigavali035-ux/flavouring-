import 'package:nutraite/core/brand/brand.dart';
import 'package:nutraite/core/providers/auth_provider.dart';
import 'package:nutraite/core/services/device_downloads.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../nutra_member/membership/receipt/member_receipt_models.dart';
import 'admin_bottom_nav.dart';
import 'admin_navigation.dart';
import 'payments/payment_modals.dart';
import 'payments/payment_models.dart';
import 'payments/payment_service.dart';
import 'payments/payment_widgets.dart';
import 'ui/admin_ui.dart';

class AdminPaymentsScreen extends StatefulWidget {
  const AdminPaymentsScreen({
    super.key,
    this.repository,
    this.allowDelete = true,
  });

  final PaymentRepository? repository;
  final bool allowDelete;

  @override
  State<AdminPaymentsScreen> createState() => _AdminPaymentsScreenState();
}

class _AdminPaymentsScreenState extends State<AdminPaymentsScreen> {
  late final PaymentRepository _repository;
  final TextEditingController _searchCtrl = TextEditingController();

  bool _loadingPayments = true;
  bool _loadingStats = true;
  bool _exportingExcel = false;
  String? _loadError;
  int _paymentsFetchSeq = 0;

  List<PaymentRecord> _payments = const <PaymentRecord>[];
  List<PaymentMemberOption> _members = const <PaymentMemberOption>[];
  PaymentStats _stats = const PaymentStats();
  ClinicBrandingConfig _branding = const ClinicBrandingConfig();

  // Active filters
  String _searchQuery = '';
  String _statusFilter = 'All Status';
  String _typeFilter = 'All';
  PaymentDateFilter _dateFilter = const PaymentDateFilter.none();
  PaymentSummarySelection _summarySelection = PaymentSummarySelection.none;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? const DefaultPaymentRepository();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refreshAll());
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _refreshAll() async {
    await Future.wait<void>([
      _fetchPayments(),
      _fetchStats(),
      _fetchMembers(),
      _fetchBranding(),
    ]);
  }

  Future<void> _fetchPayments() async {
    if (!mounted) return;
    final int seq = ++_paymentsFetchSeq;
    setState(() {
      _loadingPayments = true;
      _loadError = null;
    });
    try {
      final list = await _repository.fetchPayments(
        paymentType: _typeFilter == 'All' ? null : _typeFilter,
        search: _searchQuery.trim().isEmpty ? null : _searchQuery.trim(),
        startDate: _dateFilter.effectiveStartDate,
        endDate: _dateFilter.effectiveEndDate,
      );
      if (!mounted || seq != _paymentsFetchSeq) return;
      final deduped = dedupePaymentRecords(list);
      setState(() {
        _payments = deduped;
        if (!_hasActiveFilters &&
            !_loadingStats &&
            _stats.totalTransactions == 0 &&
            deduped.isNotEmpty) {
          _stats = computePaymentStats(deduped);
        }
      });
    } catch (e) {
      if (!mounted || seq != _paymentsFetchSeq) return;
      setState(() => _loadError = e.toString());
      _showSnack('Failed to load payments', error: true);
    } finally {
      if (mounted && seq == _paymentsFetchSeq) {
        setState(() => _loadingPayments = false);
      }
    }
  }

  Future<void> _fetchStats() async {
    if (!mounted) return;
    setState(() => _loadingStats = true);
    try {
      final stats = await _repository.fetchStatistics();
      if (!mounted) return;
      final resolved =
          (stats.totalTransactions == 0 &&
              !_hasActiveFilters &&
              _payments.isNotEmpty)
          ? computePaymentStats(_payments)
          : stats;
      setState(() => _stats = resolved);
    } finally {
      if (mounted) setState(() => _loadingStats = false);
    }
  }

  Future<void> _fetchMembers() async {
    final members = await _repository.fetchMembers();
    if (!mounted) return;
    setState(() => _members = members);
  }

  Future<void> _fetchBranding() async {
    final branding = await _repository.fetchClinicBranding();
    if (!mounted) return;
    setState(() => _branding = branding);
  }

  List<PaymentRecord> get _filteredPayments {
    return _payments
        .where((p) {
          if (!p.matchesSearch(_searchQuery)) return false;
          if (!p.matchesStatusFilter(_statusFilter)) return false;
          if (!p.matchesTypeFilter(_typeFilter)) return false;
          if (!_dateFilter.matches(p.paymentDate)) return false;
          return true;
        })
        .toList(growable: false);
  }

  bool get _hasActiveFilters =>
      _searchQuery.trim().isNotEmpty ||
      _statusFilter != 'All Status' ||
      _typeFilter != 'All' ||
      _dateFilter.isActive;

  void _clearAllFilters() {
    _searchCtrl.clear();
    setState(() {
      _searchQuery = '';
      _statusFilter = 'All Status';
      _typeFilter = 'All';
      _dateFilter = const PaymentDateFilter.none();
      _summarySelection = PaymentSummarySelection.none;
    });
    _fetchPayments();
  }

  void _handleSummaryCardTap(PaymentSummarySelection tapped) {
    final now = DateTime.now();
    switch (tapped) {
      case PaymentSummarySelection.totalRevenue:
        final toggledOff =
            _summarySelection == PaymentSummarySelection.totalRevenue;
        setState(() {
          _summarySelection = toggledOff
              ? PaymentSummarySelection.none
              : PaymentSummarySelection.totalRevenue;
          _statusFilter = toggledOff ? 'All Status' : 'Paid';
          _dateFilter = const PaymentDateFilter.none();
        });
        _fetchPayments();
      case PaymentSummarySelection.thisMonth:
        final toggledOff =
            _summarySelection == PaymentSummarySelection.thisMonth;
        setState(() {
          _summarySelection = toggledOff
              ? PaymentSummarySelection.none
              : PaymentSummarySelection.thisMonth;
          _statusFilter = 'All Status';
          _dateFilter = toggledOff
              ? const PaymentDateFilter.none()
              : PaymentDateFilter(
                  mode: PaymentDateFilterMode.month,
                  monthYear: now.year,
                  month: now.month,
                );
        });
        _fetchPayments();
      case PaymentSummarySelection.totalTransactions:
        _searchCtrl.clear();
        setState(() {
          _searchQuery = '';
          _statusFilter = 'All Status';
          _typeFilter = 'All';
          _dateFilter = const PaymentDateFilter.none();
          _summarySelection = PaymentSummarySelection.totalTransactions;
        });
        _fetchPayments();
      case PaymentSummarySelection.none:
        break;
    }
  }

  Future<void> _openDateModal(PaymentDateFilterMode initialMode) async {
    final isDesktop = MediaQuery.sizeOf(context).width >= 700;
    final selected = await showResponsivePaymentModal<PaymentDateFilter>(
      context: context,
      desktopMaxWidth: 440,
      builder: (_) => DateFilterModal(
        initialMode: initialMode,
        currentFilter: _dateFilter,
        isDesktop: isDesktop,
      ),
    );
    if (selected != null && mounted) {
      setState(() {
        _dateFilter = selected;
        _summarySelection = PaymentSummarySelection.none;
      });
      _fetchPayments();
    }
  }

  Future<void> _openRecordPaymentModal() async {
    if (_members.isEmpty) {
      await _fetchMembers();
    }
    if (!mounted) return;
    final isDesktop = MediaQuery.sizeOf(context).width >= 700;
    final created = await showResponsivePaymentModal<bool>(
      context: context,
      desktopMaxWidth: 520,
      builder: (_) => RecordPaymentModal(
        members: _members,
        isDesktop: isDesktop,
        onSubmit: (payload) => _repository.recordPayment(payload),
      ),
    );
    if (created == true && mounted) {
      _showSnack('Payment recorded successfully');
      await Future.wait([_fetchPayments(), _fetchStats()]);
    }
  }

  void _openViewReceiptModal(PaymentRecord payment) {
    final isDesktop = MediaQuery.sizeOf(context).width >= 700;
    showResponsivePaymentModal<void>(
      context: context,
      desktopMaxWidth: 620,
      builder: (modalCtx) => PaymentReceiptModal(
        payment: payment,
        branding: _branding,
        isDesktop: isDesktop,
        onPrintReceipt: () {
          Navigator.of(modalCtx).pop();
          _openPrintReceipt(payment);
        },
      ),
    );
  }

  void _openPrintReceipt(PaymentRecord payment) {
    final auth = context.read<AuthProvider>();
    final userName =
        (auth.nutraUser?['name'] ?? auth.nutraUser?['fullName'] ?? 'Admin')
            .toString()
            .trim();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PrintReceiptScreen(
          payment: payment,
          branding: _branding,
          collectedBy: userName.isNotEmpty ? userName : 'Admin',
        ),
      ),
    );
  }

  Future<void> _confirmAndDeletePayment(PaymentRecord payment) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Row(
          children: [
            Icon(Icons.delete_outline_rounded, color: PaymentTheme.red),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Delete Payment',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: PaymentTheme.primaryText,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          'Delete the ${formatInr(payment.amount)} payment for ${payment.memberName}?\n\nThis will adjust paid and due balances and cannot be undone.',
          style: const TextStyle(
            fontSize: 13.5,
            color: PaymentTheme.secondaryText,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text(
              'Cancel',
              style: TextStyle(
                color: PaymentTheme.secondaryText,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          ElevatedButton(
            key: const ValueKey('confirm_delete_payment_btn'),
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: PaymentTheme.red,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text(
              'Delete',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    try {
      await _repository.deletePayment(payment.id);
      if (!mounted) return;
      setState(() {
        _payments = _payments.where((p) => p.id != payment.id).toList();
      });
      _showSnack('Payment deleted successfully');
      _fetchStats();
    } catch (e) {
      _showSnack('Failed to delete payment: $e', error: true);
    }
  }

  Future<void> _handleExportExcel() async {
    if (_exportingExcel) return;
    final list = _filteredPayments;
    if (list.isEmpty) {
      _showSnack('No payments available to export', error: true);
      return;
    }

    setState(() => _exportingExcel = true);
    try {
      final bytes = buildPaymentsExcelBytes(list);
      if (bytes == null) {
        _showSnack('Unable to generate Excel workbook', error: true);
        return;
      }
      final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
      final fileName = DeviceDownloads.safeFileName(
        '${Brand.shortName}_Payments_$stamp',
        extension: 'xlsx',
      );
      final saved = await DeviceDownloads.save(
        bytes,
        fileName,
        mimeType:
            'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Exported ${list.length} payments to ${saved.fileName}',
          ),
          backgroundColor: PaymentTheme.forestDark,
          action: SnackBarAction(
            label: 'Open',
            textColor: PaymentTheme.freshGreen,
            onPressed: () => DeviceDownloads.open(saved),
          ),
        ),
      );
    } catch (e) {
      _showSnack('Excel export failed: $e', error: true);
    } finally {
      if (mounted) setState(() => _exportingExcel = false);
    }
  }

  void _showSnack(String message, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: error ? PaymentTheme.red : PaymentTheme.teal,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final role = (auth.currentRole ?? auth.nutraUser?['role'] ?? '')
        .toString()
        .toLowerCase();
    final canDelete = widget.allowDelete && role != 'nutrareceptionist';

    final screenWidth = MediaQuery.sizeOf(context).width;
    final isDesktop = screenWidth >= 840;
    final displayed = _filteredPayments;

    return Scaffold(
      backgroundColor: PaymentTheme.background,
      extendBody: false,
      drawer: const NutraAdminDrawer(currentRoute: 'Payments'),
      bottomNavigationBar: isDesktop
          ? null
          : const AdminBottomNav(activeIndex: 3),
      appBar: AdminHeader(
        title: 'Payment Management',
        refreshKey: const ValueKey('payments_refresh_btn'),
        onRefresh: _refreshAll,
      ),
      body: RefreshIndicator(
        color: PaymentTheme.teal,
        onRefresh: _refreshAll,
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: isDesktop ? 1160 : double.infinity,
            ),
            child: ListView(
              key: const PageStorageKey<String>('admin_payments_list'),
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(
                isDesktop ? 24 : 16,
                16,
                isDesktop ? 24 : 16,
                isDesktop ? 32 : 96,
              ),
              children: [
                PaymentHeroCard(
                  isDesktop: isDesktop,
                  exporting: _exportingExcel,
                  onRecordPayment: _openRecordPaymentModal,
                  onExportExcel: _handleExportExcel,
                ),
                const SizedBox(height: 14),
                PaymentSummarySection(
                  stats: _stats,
                  loading: _loadingStats,
                  selection: _summarySelection,
                  onCardTap: _handleSummaryCardTap,
                ),
                const SizedBox(height: 14),
                _buildFiltersCard(isDesktop: isDesktop),
                if (_hasActiveFilters && !_loadingPayments) ...[
                  const SizedBox(height: 10),
                  _buildFilteredSummaryBar(displayed),
                ],
                const SizedBox(height: 14),
                if (_loadingPayments && _payments.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 48),
                    child: Center(
                      child: CircularProgressIndicator(
                        color: PaymentTheme.teal,
                      ),
                    ),
                  )
                else if (_loadError != null && _payments.isEmpty)
                  PaymentEmptyState(
                    icon: Icons.cloud_off_rounded,
                    iconColor: PaymentTheme.red,
                    title: 'Could Not Load Payments',
                    subtitle: _loadError!,
                    actionLabel: 'Retry',
                    onAction: _fetchPayments,
                  )
                else if (displayed.isEmpty)
                  PaymentEmptyState(
                    title: _hasActiveFilters
                        ? 'No matching payments found'
                        : 'No payments recorded yet',
                    subtitle: _hasActiveFilters
                        ? 'Try adjusting or clearing your active filters.'
                        : 'Tap Record Payment above to add a member transaction.',
                    actionLabel: _hasActiveFilters ? 'Clear Filters' : null,
                    onAction: _hasActiveFilters ? _clearAllFilters : null,
                  )
                else if (isDesktop)
                  DesktopPaymentTable(
                    payments: displayed,
                    allowDelete: canDelete,
                    onView: _openViewReceiptModal,
                    onPrint: _openPrintReceipt,
                    onDelete: canDelete ? _confirmAndDeletePayment : null,
                  )
                else
                  Column(
                    children: [
                      for (var i = 0; i < displayed.length; i++) ...[
                        PaymentTransactionCard(
                          payment: displayed[i],
                          allowDelete: canDelete,
                          onView: () => _openViewReceiptModal(displayed[i]),
                          onPrint: () => _openPrintReceipt(displayed[i]),
                          onDelete: canDelete
                              ? () => _confirmAndDeletePayment(displayed[i])
                              : null,
                        ),
                        if (i < displayed.length - 1)
                          const SizedBox(height: 10),
                      ],
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFilteredSummaryBar(List<PaymentRecord> displayed) {
    final bool pendingOnly = _statusFilter == 'Pending';
    final double filteredTotal = displayed.fold<double>(
      0.0,
      (sum, p) => pendingOnly
          ? sum + p.amount
          : (p.isCollectedRevenue ? sum + p.amount : sum),
    );
    final int count = displayed.length;
    final String countLabel =
        'Showing $count ${count == 1 ? 'payment' : 'payments'}';
    final String amountLabel =
        '${pendingOnly ? 'Pending' : 'Total'}: ${formatInr(filteredTotal)}';

    return Container(
      key: const ValueKey('filtered_payments_summary_bar'),
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
      decoration: BoxDecoration(
        color: PaymentTheme.paleMint,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: PaymentTheme.teal.withValues(alpha: 0.22)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.summarize_outlined,
            size: 16,
            color: PaymentTheme.teal,
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              countLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: PaymentTheme.primaryText,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            amountLabel,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: PaymentTheme.teal,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFiltersCard({required bool isDesktop}) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: PaymentTheme.cardDecoration(radius: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.filter_alt_outlined,
                size: 18,
                color: PaymentTheme.teal,
              ),
              const SizedBox(width: 6),
              const Text(
                'Filters',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: PaymentTheme.primaryText,
                ),
              ),
              const Spacer(),
              if (_hasActiveFilters)
                GestureDetector(
                  key: const ValueKey('clear_all_filters_btn'),
                  onTap: _clearAllFilters,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: PaymentTheme.paleSage,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Text(
                      'Reset',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: PaymentTheme.forestDark,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 11),
          if (isDesktop)
            Row(
              children: [
                Expanded(flex: 4, child: _buildSearchField()),
                const SizedBox(width: 10),
                Expanded(flex: 2, child: _buildStatusDropdown()),
                const SizedBox(width: 10),
                Expanded(flex: 2, child: _buildTypeDropdown()),
              ],
            )
          else ...[
            _buildSearchField(),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: _buildStatusDropdown()),
                const SizedBox(width: 10),
                Expanded(child: _buildTypeDropdown()),
              ],
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _dateChip(
                  key: const ValueKey('filter_by_date_chip'),
                  icon: Icons.today_outlined,
                  label: _dateFilter.dateChipLabel,
                  active: _dateFilter.mode == PaymentDateFilterMode.dateRange,
                  onTap: () => _openDateModal(PaymentDateFilterMode.dateRange),
                  onClear: () {
                    setState(
                      () => _dateFilter = const PaymentDateFilter.none(),
                    );
                    _fetchPayments();
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _dateChip(
                  key: const ValueKey('filter_by_month_chip'),
                  icon: Icons.calendar_view_month_outlined,
                  label: _dateFilter.monthChipLabel,
                  active: _dateFilter.mode == PaymentDateFilterMode.month,
                  onTap: () => _openDateModal(PaymentDateFilterMode.month),
                  onClear: () {
                    setState(() {
                      _dateFilter = const PaymentDateFilter.none();
                      _summarySelection = PaymentSummarySelection.none;
                    });
                    _fetchPayments();
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _dateChip(
                  key: const ValueKey('filter_by_year_chip'),
                  icon: Icons.event_note_outlined,
                  label: _dateFilter.yearChipLabel,
                  active: _dateFilter.mode == PaymentDateFilterMode.year,
                  onTap: () => _openDateModal(PaymentDateFilterMode.year),
                  onClear: () {
                    setState(
                      () => _dateFilter = const PaymentDateFilter.none(),
                    );
                    _fetchPayments();
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSearchField() {
    return TextField(
      key: const ValueKey('payments_search_input'),
      controller: _searchCtrl,
      onChanged: (value) {
        setState(() => _searchQuery = value);
        _fetchPayments();
      },
      style: const TextStyle(fontSize: 13.5, color: PaymentTheme.primaryText),
      decoration: InputDecoration(
        hintText: 'Search member name or phone...',
        hintStyle: const TextStyle(
          color: PaymentTheme.secondaryText,
          fontSize: 12.5,
        ),
        prefixIcon: const Icon(
          Icons.search_rounded,
          size: 19,
          color: PaymentTheme.secondaryText,
        ),
        suffixIcon: _searchQuery.isNotEmpty
            ? IconButton(
                key: const ValueKey('clear_payments_search_btn'),
                icon: const Icon(Icons.close_rounded, size: 18),
                onPressed: () {
                  _searchCtrl.clear();
                  setState(() => _searchQuery = '');
                  _fetchPayments();
                },
              )
            : null,
        filled: true,
        fillColor: PaymentTheme.background,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 11,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: const BorderSide(color: PaymentTheme.cardBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: const BorderSide(color: PaymentTheme.cardBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: const BorderSide(color: PaymentTheme.teal, width: 1.5),
        ),
      ),
    );
  }

  Widget _buildStatusDropdown() {
    return _filterDropdown(
      key: const ValueKey('payments_status_dropdown'),
      value: _statusFilter,
      items: kPaymentStatusFilterOptions,
      onChanged: (val) {
        if (val == null) return;
        setState(() {
          _statusFilter = val;
          _summarySelection = PaymentSummarySelection.none;
        });
      },
    );
  }

  Widget _buildTypeDropdown() {
    return _filterDropdown(
      key: const ValueKey('payments_type_dropdown'),
      value: _typeFilter,
      items: kPaymentTypeFilterOptions,
      displayLabel: (v) => v == 'All' ? 'All Type' : v,
      onChanged: (val) {
        if (val == null) return;
        setState(() => _typeFilter = val);
        _fetchPayments();
      },
    );
  }

  Widget _filterDropdown({
    required Key key,
    required String value,
    required List<String> items,
    String Function(String)? displayLabel,
    required ValueChanged<String?> onChanged,
  }) {
    return AdminSelectField<String>(
      key: key,
      value: value,
      dense: true,
      fill: PaymentTheme.background,
      options: [
        for (final item in items)
          AdminOption(item, displayLabel != null ? displayLabel(item) : item),
      ],
      onChanged: onChanged,
    );
  }

  Widget _dateChip({
    required Key key,
    required IconData icon,
    required String label,
    required bool active,
    required VoidCallback onTap,
    required VoidCallback onClear,
  }) {
    return Material(
      color: active ? PaymentTheme.paleMint : PaymentTheme.background,
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        key: key,
        onTap: onTap,
        borderRadius: BorderRadius.circular(11),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: active ? PaymentTheme.teal : PaymentTheme.cardBorder,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 14,
                color: active ? PaymentTheme.teal : PaymentTheme.primaryText,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: active
                        ? PaymentTheme.teal
                        : PaymentTheme.primaryText,
                  ),
                ),
              ),
              if (active)
                GestureDetector(
                  onTap: onClear,
                  child: const Icon(
                    Icons.close_rounded,
                    size: 14,
                    color: PaymentTheme.teal,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
