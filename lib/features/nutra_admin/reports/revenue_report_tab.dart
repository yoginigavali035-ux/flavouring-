import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/services/device_downloads.dart';
import 'reports_api.dart';
import 'reports_calc.dart';
import 'reports_export.dart';
import 'reports_ui.dart';

/// Revenue: period/custom range, KPIs, trend + payment-mode graphs and the
/// installments history (search, day filter, paging, details).
class RevenueReportTab extends StatefulWidget {
  const RevenueReportTab({super.key, required this.api});
  final ReportsApi api;

  @override
  State<RevenueReportTab> createState() => RevenueReportTabState();
}

class RevenueReportTabState extends State<RevenueReportTab>
    with AutomaticKeepAliveClientMixin {
  static const int pageSize = 20;

  Loadable<Map<String, dynamic>> _state = const Loadable.idle();
  ReportRange _range = const ReportRange.months(1);
  final _searchCtrl = TextEditingController();
  String _query = '';
  DateTime? _day;
  int _visible = pageSize;
  int _request = 0;
  bool _exporting = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> refresh() async {
    final id = ++_request;
    setState(() => _state = Loadable.loading(_state.data));
    try {
      final data = await widget.api.fetchRevenue(_range);
      if (!mounted || id != _request) return;
      setState(() {
        _state = Loadable.ready(data);
        _visible = pageSize;
      });
    } catch (e) {
      if (!mounted || id != _request) return;
      setState(() => _state = Loadable.failed(reportErrorMessage(e)));
    }
  }

  void _setRange(ReportRange r) {
    if (r == _range) return;
    setState(() {
      _range = r;
      _day = null;
    });
    refresh();
  }

  Future<void> _pickCustomRange() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final picked = await showReportDateRangeDialog(
      context,
      first: DateTime(2020),
      last: today,
      initial: _range.isCustom
          ? DateTimeRange(start: _range.start!, end: _range.end!)
          : DateTimeRange(start: DateTime(now.year, now.month, 1), end: today),
    );
    if (picked == null || !mounted) return; // Cancel keeps the current view.
    _setRange(ReportRange.custom(picked.start, picked.end));
    showReportSnack(context, 'Showing revenue for ${_fmtRange(picked)}');
  }

  static String _fmtRange(DateTimeRange r) {
    final f = DateFormat('d MMM yyyy');
    return '${f.format(r.start)} – ${f.format(r.end)}';
  }

  Future<void> _pickDay() async {
    final now = DateTime.now();
    final last = _range.end ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: _day ?? (last.isAfter(now) ? now : last),
      firstDate: _range.start ?? DateTime(2020),
      lastDate: last.isAfter(now) ? now : last,
      helpText: 'Show payments on',
      builder: (ctx, child) => Theme(
        data: Theme.of(
          ctx,
        ).copyWith(colorScheme: const ColorScheme.light(primary: RC.greenDark)),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() {
        _day = picked;
        _visible = pageSize;
      });
    }
  }

  List<Map<String, dynamic>> get _payments {
    final b = _state.data?['breakdown'];
    final list = b is Map ? b['payments'] : null;
    return list is List
        ? list
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
        : const [];
  }

  String get _rangeLabel {
    if (_range.isCustom) {
      return _fmtRange(DateTimeRange(start: _range.start!, end: _range.end!));
    }
    final m = _range.months ?? 0;
    return m == 12
        ? 'last 12 months'
        : 'last $m ${m == 1 ? 'month' : 'months'}';
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final period = _range.isCustom ? -1 : (_range.months ?? 1);
    final header = <Widget>[
      ChoiceStrip<int>(
        keyPrefix: 'revenue_period',
        options: const [
          (1, '1M', null),
          (3, '3M', null),
          (6, '6M', null),
          (12, '1 Year', null),
          (-1, 'Custom', Icons.date_range_rounded),
        ],
        selected: period,
        onSelected: (m) =>
            m == -1 ? _pickCustomRange() : _setRange(ReportRange.months(m)),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 12),
        child: _range.isCustom
            ? Container(
                key: const ValueKey('revenue_range_label'),
                padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
                decoration: BoxDecoration(
                  color: RC.greenSoft,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: RC.green.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.date_range_rounded,
                      size: 18,
                      color: RC.greenDark,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _fmtRange(
                          DateTimeRange(start: _range.start!, end: _range.end!),
                        ),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: RC.greenDark,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    IconButton(
                      key: const ValueKey('revenue_range_edit'),
                      tooltip: 'Change dates',
                      visualDensity: VisualDensity.compact,
                      onPressed: _pickCustomRange,
                      icon: const Icon(
                        Icons.edit_calendar_rounded,
                        size: 19,
                        color: RC.greenDark,
                      ),
                    ),
                    IconButton(
                      key: const ValueKey('revenue_range_clear'),
                      tooltip: 'Clear custom range',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _setRange(const ReportRange.months(1)),
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 19,
                        color: RC.muted,
                      ),
                    ),
                  ],
                ),
              )
            : Row(
                children: [
                  Expanded(
                    child: Text(
                      'Showing $_rangeLabel',
                      key: const ValueKey('revenue_range_label'),
                      style: const TextStyle(
                        color: RC.muted,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
      ),
      if (_state.data != null) ...[
        Align(
          alignment: Alignment.centerRight,
          child: ElevatedButton.icon(
            key: const ValueKey('revenue_export'),
            onPressed: _exporting ? null : () => _showExportOptions(_payments),
            style: RC.primaryButton(compact: true),
            icon: _exporting
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.download_rounded, size: 18),
            label: Text(_exporting ? 'Exporting…' : 'Export Report'),
          ),
        ),
        const SizedBox(height: 10),
      ],
      if (_state.loading && _state.hasData)
        const Padding(
          padding: EdgeInsets.only(bottom: 10),
          child: LinearProgressIndicator(
            color: RC.green,
            backgroundColor: RC.greenSoft,
            minHeight: 3,
          ),
        ),
    ];

    final data = _state.data;
    if (data == null) {
      return ReorderableReportBody(
        layoutKey: 'revenue',
        onRefresh: refresh,
        header: [
          ...header,
          if (_state.error != null)
            ReportError(message: _state.error!, onRetry: refresh)
          else
            const ReportLoading(),
        ],
      );
    }

    final payments = _payments;
    final summary = revenueSummary(payments);
    final trend = revenueTrend(
      data['data'] is List ? data['data'] as List : const [],
    );
    final modes = paymentModeTotals(payments);
    final filtered = filterPayments(payments, query: _query, day: _day);
    final shown = filtered.take(_visible).toList();

    return ReorderableReportBody(
      layoutKey: 'revenue',
      onRefresh: refresh,
      header: [
        ...header,
        if (_state.error != null)
          ReportError(message: _state.error!, onRetry: refresh),
        KpiGrid(
          children: [
            KpiTile(
              key: const ValueKey('kpi_gross'),
              icon: Icons.currency_rupee_rounded,
              color: RC.green,
              value: formatInr(summary.gross),
              label: 'Gross Revenue',
              onTap: () => _showTransactions(
                'Revenue transactions',
                payments,
                'Gross ${formatInr(summary.gross)} · $_rangeLabel',
              ),
            ),
            KpiTile(
              key: const ValueKey('kpi_net'),
              icon: Icons.account_balance_rounded,
              color: RC.teal,
              value: formatInr(summary.estimatedNet),
              label: 'Net Profit (est. 85%)',
              onTap: () => _showNetDetails(summary),
            ),
            KpiTile(
              key: const ValueKey('kpi_due'),
              icon: Icons.account_balance_wallet_outlined,
              color: RC.orange,
              value: formatInr(summary.due),
              valueColor: summary.due > 0 ? RC.red : RC.text,
              label: 'Arrears / Due',
              onTap: () => _showDues(payments, summary),
            ),
            KpiTile(
              key: const ValueKey('kpi_transactions'),
              icon: Icons.receipt_long_rounded,
              color: RC.blue,
              value: '${summary.count}',
              valueColor: RC.blue,
              label: 'Transactions',
              onTap: () => _showTransactions(
                'All transactions',
                payments,
                '${_countLabel(payments.length)} · $_rangeLabel',
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
      ],
      cards: [
        ReportCardSpec(
          'trend',
          (ctx, handle) => ReportCard(
            title: 'Revenue Trend',
            icon: Icons.show_chart_rounded,
            dragHandle: handle,
            child: trend.every((p) => p.value <= 0)
                ? const ReportEmpty(
                    message: 'No payments collected in this period.',
                  )
                : TrendBarChart(
                    key: const ValueKey('revenue_trend_chart'),
                    points: trend,
                    highlightIndex: trend.length - 1,
                    showTopLabels: trend.length <= 6,
                    onBarTap: (i) => _openTrendPoint(trend[i], payments),
                  ),
          ),
        ),
        ReportCardSpec(
          'modes',
          (ctx, handle) => ReportCard(
            title: 'Payment Modes',
            icon: Icons.payments_outlined,
            iconColor: RC.blue,
            dragHandle: handle,
            child: modes.isEmpty
                ? const ReportEmpty(message: 'No payments to split by mode.')
                : Column(
                    children: [
                      for (final m in modes)
                        LabeledBar(
                          label: m.key,
                          value: formatInr(m.value),
                          subtitle:
                              '${_countLabel(payments.where((p) => (p['paymentMode'] ?? 'Other').toString().trim() == m.key).length)} · ${(summary.gross == 0 ? 0 : m.value / summary.gross * 100).toStringAsFixed(0)}%',
                          fraction: summary.gross == 0
                              ? 0
                              : m.value / summary.gross,
                          color: paymentModeColor(m.key),
                          onTap: () {
                            _searchCtrl.text = m.key;
                            setState(() {
                              _query = m.key;
                              _visible = pageSize;
                            });
                          },
                        ),
                    ],
                  ),
          ),
        ),
      ],
      footer: [
        SectionTitle(
          'Installments History',
          trailing: Pill(
            '${filtered.length} of ${payments.length}',
            color: RC.green,
          ),
        ),
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('revenue_search'),
                controller: _searchCtrl,
                onChanged: (v) => setState(() {
                  _query = v;
                  _visible = pageSize;
                }),
                decoration: RC.input(
                  'Search member, phone or mode…',
                  icon: Icons.search_rounded,
                  suffix: _query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.close_rounded, size: 20),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _query = '');
                          },
                        ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Material(
              color: _day == null ? RC.card : RC.greenDark,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                key: const ValueKey('revenue_day_filter'),
                borderRadius: BorderRadius.circular(14),
                onTap: _pickDay,
                child: Container(
                  height: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: _day == null ? RC.border : RC.greenDark,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.event_rounded,
                        size: 19,
                        color: _day == null ? RC.muted : Colors.white,
                      ),
                      if (_day != null) ...[
                        const SizedBox(width: 6),
                        Text(
                          DateFormat('d MMM').format(_day!),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            if (_day != null)
              IconButton(
                key: const ValueKey('revenue_day_clear'),
                tooltip: 'Clear date',
                onPressed: () => setState(() => _day = null),
                icon: const Icon(Icons.close_rounded, color: RC.muted),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (payments.isEmpty)
          const ReportEmpty(
            message: 'No transactions in this period.',
            icon: Icons.receipt_long_outlined,
          )
        else if (filtered.isEmpty)
          ReportEmpty(
            message: 'No transactions match your search or date.',
            icon: Icons.search_off_rounded,
            action: TextButton(
              key: const ValueKey('revenue_clear_filters'),
              onPressed: () {
                _searchCtrl.clear();
                setState(() {
                  _query = '';
                  _day = null;
                });
              },
              child: const Text('Clear filters'),
            ),
          )
        else ...[
          for (var i = 0; i < shown.length; i++) _paymentTile(shown[i], i),
          if (filtered.length > shown.length)
            Center(
              child: TextButton.icon(
                key: const ValueKey('revenue_load_more'),
                onPressed: () => setState(() => _visible += pageSize),
                icon: const Icon(Icons.expand_more_rounded),
                label: Text(
                  'Show more (${filtered.length - shown.length} remaining)',
                ),
              ),
            ),
        ],
      ],
    );
  }

  Widget _paymentTile(Map<String, dynamic> p, int i) {
    final name = (p['memberName'] ?? 'Member').toString();
    final mode = (p['paymentMode'] ?? '—').toString();
    final due = toNum(p['dueAmount']);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: RC.card,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          key: ValueKey('payment_tile_$i'),
          borderRadius: BorderRadius.circular(16),
          onTap: () => _showPayment(p),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: RC.border),
            ),
            child: Row(
              children: [
                Avatar(name, size: 42),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: RC.text,
                          fontSize: 14.5,
                        ),
                      ),
                      Text(
                        '${fmtDate(p['date'])} · ${p['plan'] ?? ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: RC.muted, fontSize: 12.5),
                      ),
                      if (due > 0)
                        Text(
                          'Due ${formatInr(due)}${parseDate(p['nextPaymentDate']) != null ? ' · next ${fmtDate(p['nextPaymentDate'], pattern: 'd MMM')}' : ''}',
                          style: const TextStyle(
                            color: RC.red,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      formatInr(toNum(p['amount'])),
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: RC.text,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Pill(mode, color: paymentModeColor(mode)),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showPayment(Map<String, dynamic> p) {
    final rows = <(String, String)>[
      ('Member', (p['memberName'] ?? '—').toString()),
      ('Phone', _clean(p['mobile'])),
      ('Email', _clean(p['email'])),
      ('Plan', (p['plan'] ?? '—').toString()),
      ('Type', (p['type'] ?? '—').toString()),
      ('Payment date', fmtDate(p['date'], pattern: 'd MMM yyyy, h:mm a')),
      ('Payment mode', (p['paymentMode'] ?? '—').toString()),
      ('Amount paid', formatInr(toNum(p['amount']))),
      ('Plan amount', formatInr(toNum(p['planAmount']))),
      if (toNum(p['discount']) > 0)
        ('Discount', toNum(p['discount']).toString()),
      ('Paid so far', formatInr(toNum(p['paidSoFar']))),
      ('Outstanding', formatInr(toNum(p['dueAmount']))),
      ('Next due date', fmtDate(p['nextPaymentDate'])),
    ];
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: RC.bg,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Transaction details',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: RC.text,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                decoration: BoxDecoration(
                  color: RC.card,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: RC.border),
                ),
                child: Column(
                  children: [
                    for (var i = 0; i < rows.length; i++)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        decoration: BoxDecoration(
                          border: i == rows.length - 1
                              ? null
                              : const Border(
                                  bottom: BorderSide(color: RC.border),
                                ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 112,
                              child: Text(
                                rows[i].$1,
                                style: const TextStyle(
                                  color: RC.muted,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                rows[i].$2,
                                textAlign: TextAlign.right,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                  color:
                                      rows[i].$1 == 'Outstanding' &&
                                          toNum(p['dueAmount']) > 0
                                      ? RC.red
                                      : RC.text,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  bool _matchPayment(Map<String, dynamic> p, String q) => [
    p['memberName'],
    p['mobile'],
    p['email'],
    p['plan'],
    p['paymentMode'],
  ].any((v) => (v ?? '').toString().toLowerCase().contains(q));

  Widget _paymentRow(BuildContext ctx, Map<String, dynamic> p) {
    final due = toNum(p['dueAmount']);
    final mode = (p['paymentMode'] ?? '—').toString();
    return ReportMemberRow(
      name: (p['memberName'] ?? 'Member').toString(),
      lines: [
        '${fmtDate(p['date'])} · ${p['plan'] ?? ''}',
        if (due > 0) 'Due ${formatInr(due)}',
      ],
      amount: formatInr(toNum(p['amount'])),
      badge: mode,
      badgeColor: paymentModeColor(mode),
      onTap: () => _showPayment(p),
    );
  }

  void _showTransactions(
    String title,
    List<Map<String, dynamic>> list,
    String subtitle,
  ) {
    showReportListSheet<Map<String, dynamic>>(
      context,
      ReportListSheet<Map<String, dynamic>>(
        title: title,
        subtitle: subtitle,
        keyPrefix: 'revenue_tx',
        items: list,
        searchHint: 'Search member, phone, plan or mode',
        emptyMessage: 'No transactions in this period.',
        matches: _matchPayment,
        itemBuilder: _paymentRow,
      ),
    );
  }

  void _showDues(List<Map<String, dynamic>> payments, RevenueSummary s) {
    final rows = outstandingByMember(payments);
    showReportListSheet<Map<String, dynamic>>(
      context,
      ReportListSheet<Map<String, dynamic>>(
        title: 'Arrears / Due',
        subtitle:
            '${formatInr(s.due)} outstanding across ${rows.length} ${rows.length == 1 ? 'member' : 'members'} (latest payment of each member in $_rangeLabel)',
        keyPrefix: 'revenue_dues',
        items: rows,
        searchHint: 'Search member, phone or plan',
        emptyMessage: 'No outstanding balances in this period.',
        matches: _matchPayment,
        itemBuilder: (ctx, p) => ReportMemberRow(
          name: (p['memberName'] ?? 'Member').toString(),
          lines: [
            (p['plan'] ?? '').toString(),
            parseDate(p['nextPaymentDate']) == null
                ? 'Last paid ${fmtDate(p['date'])}'
                : 'Next due ${fmtDate(p['nextPaymentDate'])}',
          ],
          amount: formatInr(toNum(p['dueAmount'])),
          amountColor: RC.red,
          onTap: () => _showPayment(p),
        ),
      ),
    );
  }

  void _showNetDetails(RevenueSummary s) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: RC.bg,
      constraints: const BoxConstraints(maxWidth: 760),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Net profit (estimate)',
                key: ValueKey('revenue_net_sheet'),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: RC.text,
                ),
              ),
              const SizedBox(height: 12),
              ReportDetailRows([
                ('Period', _rangeLabel),
                ('Gross revenue', formatInr(s.gross)),
                ('Estimated costs (15%)', formatInr(s.gross - s.estimatedNet)),
                ('Net profit (est. 85%)', formatInr(s.estimatedNet)),
              ]),
              const SizedBox(height: 10),
              const Text(
                'Expenses are not recorded in the system, so net profit uses '
                'the same 85% estimate as the web dashboard.',
                style: TextStyle(color: RC.muted, fontSize: 12.5),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showExportOptions(List<Map<String, dynamic>> payments) async {
    if (_exporting) return;
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: RC.bg,
      constraints: const BoxConstraints(maxWidth: 520),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Export Revenue Report',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: RC.text,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Includes ${payments.length} ${payments.length == 1 ? 'transaction' : 'transactions'} ($_rangeLabel)',
                style: const TextStyle(color: RC.muted, fontSize: 12.5),
              ),
              const SizedBox(height: 14),
              ListTile(
                key: const ValueKey('revenue_export_excel'),
                tileColor: RC.card,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(color: RC.border),
                ),
                leading: const Icon(Icons.table_chart_outlined, color: RC.greenDark),
                title: const Text(
                  'Export Excel (.xlsx)',
                  style: TextStyle(fontWeight: FontWeight.w800, color: RC.text),
                ),
                subtitle: const Text(
                  'Nutra Finance Ledger workbook',
                  style: TextStyle(fontSize: 12, color: RC.muted),
                ),
                onTap: () => Navigator.of(ctx).pop('excel'),
              ),
              const SizedBox(height: 10),
              ListTile(
                key: const ValueKey('revenue_export_pdf'),
                tileColor: RC.card,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(color: RC.border),
                ),
                leading: const Icon(Icons.picture_as_pdf_outlined, color: RC.red),
                title: const Text(
                  'Export PDF (.pdf)',
                  style: TextStyle(fontWeight: FontWeight.w800, color: RC.text),
                ),
                subtitle: const Text(
                  'Printable A4 revenue ledger report',
                  style: TextStyle(fontSize: 12, color: RC.muted),
                ),
                onTap: () => Navigator.of(ctx).pop('pdf'),
              ),
            ],
          ),
        ),
      ),
    );

    if (!mounted || choice == null) return;
    setState(() => _exporting = true);
    final now = DateTime.now();
    try {
      final List<int> bytes;
      final String fileName;
      final String mimeType;
      if (choice == 'pdf') {
        bytes = await buildRevenuePdfBytes(payments, rangeLabel: _rangeLabel);
        fileName = revenueExportFileName(now, extension: 'pdf');
        mimeType = kPdfMime;
      } else {
        bytes = encodeWorkbook(
          buildRevenueExportSheets(payments, rangeLabel: _rangeLabel),
        );
        fileName = revenueExportFileName(now, extension: 'xlsx');
        mimeType = kXlsxMime;
      }
      final saved = await widget.api.saveFile(
        bytes,
        fileName,
        mimeType: mimeType,
      );
      if (!mounted) return;
      showReportSnack(
        context,
        'Revenue report exported to ${saved.location}: ${saved.fileName}',
        action: saved.openTarget.isEmpty
            ? null
            : SnackBarAction(
                label: 'Open',
                textColor: Colors.white,
                onPressed: () => DeviceDownloads.open(saved),
              ),
      );
    } catch (e) {
      if (mounted) {
        showReportSnack(
          context,
          'Revenue export failed: ${reportErrorMessage(e)}',
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  /// Daily bar → filter the history to that day; monthly bar → that month.
  void _openTrendPoint(TrendPoint p, List<Map<String, dynamic>> payments) {
    final d = p.date;
    if (d == null) return;
    final daily = p.daily;
    final rows = payments.where((x) {
      final pd = parseDate(x['date']);
      if (pd == null) return false;
      return daily
          ? DateUtils.isSameDay(pd, d)
          : pd.year == d.year && pd.month == d.month;
    }).toList();
    _showTransactions(
      daily
          ? 'Payments on ${DateFormat('d MMM yyyy').format(d)}'
          : 'Payments in ${DateFormat('MMMM yyyy').format(d)}',
      rows,
      '${_countLabel(rows.length)} · ${formatInr(rows.fold<num>(0, (s, x) => s + toNum(x['amount'])))}',
    );
  }

  String _countLabel(int n) => '$n ${n == 1 ? 'payment' : 'payments'}';

  String _clean(dynamic v) {
    final s = (v ?? '').toString().trim();
    return s.isEmpty || s == 'N/A' ? '—' : s;
  }
}
