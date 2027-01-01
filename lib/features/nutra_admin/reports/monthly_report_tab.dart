import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/services/device_downloads.dart';
import 'body_log_form_screen.dart' show memberIdOf;
import 'reports_api.dart';
import 'reports_calc.dart';
import 'reports_export.dart';
import 'reports_ui.dart';

/// Monthly Reports (same layout as the web page): month navigation + Excel
/// export, New Registrations / Active Renewals / Monthly Revenue, 6-month
/// trend, new vs renewals, plan-wise sales table, New Signups and Renewals.
class MonthlyReportTab extends StatefulWidget {
  const MonthlyReportTab({super.key, required this.api, this.now});
  final ReportsApi api;

  /// Clock override for tests.
  final DateTime Function()? now;

  @override
  State<MonthlyReportTab> createState() => MonthlyReportTabState();
}

class MonthlyReportTabState extends State<MonthlyReportTab>
    with AutomaticKeepAliveClientMixin {
  static const int trendMonths = 6;

  late DateTime _month;
  final Map<String, Map<String, dynamic>> _cache = {};
  final Map<String, String> _errors = {};
  final Set<String> _loading = {};
  bool _exporting = false;

  /// `/admin/members`, to open profiles from member rows (optional).
  List<Map<String, dynamic>>? _directory;

  @override
  bool get wantKeepAlive => true;

  DateTime get _now => (widget.now ?? DateTime.now)();
  DateTime get _latest => monthOnly(_now);
  static final DateTime _earliest = DateTime(2020);

  String _k(DateTime m) => DateFormat('yyyy-MM').format(m);

  @override
  void initState() {
    super.initState();
    _month = _latest;
    _load();
    _loadDirectory();
  }

  Future<void> _loadDirectory() async {
    try {
      final list = await widget.api.fetchMembers();
      if (mounted) setState(() => _directory = list);
    } catch (_) {
      // Optional: rows just won't link to profiles.
    }
  }

  /// Fetches the selected month and the trend months not yet cached.
  Future<void> _load({bool force = false}) async {
    final months = trailingMonths(
      _month,
      trendMonths,
    ).where((m) => !m.isBefore(_earliest)).toList();
    final todo = months
        .where(
          (m) =>
              force ||
              (!_cache.containsKey(_k(m)) && !_loading.contains(_k(m))),
        )
        .toList();
    if (todo.isEmpty) {
      setState(() {});
      return;
    }
    setState(() {
      for (final m in todo) {
        _loading.add(_k(m));
        _errors.remove(_k(m));
      }
    });
    await Future.wait(
      todo.map((m) async {
        final key = _k(m);
        try {
          final data = await widget.api.fetchMonthly(m);
          if (!mounted) return;
          setState(() => _cache[key] = data);
        } catch (e) {
          if (!mounted) return;
          setState(() => _errors[key] = reportErrorMessage(e));
        } finally {
          if (mounted) setState(() => _loading.remove(key));
        }
      }),
    );
  }

  Future<void> refresh() {
    _loadDirectory();
    return _load(force: true);
  }

  Future<void> _export([Map<String, dynamic>? cachedData]) async {
    if (_exporting) return;
    setState(() => _exporting = true);
    final selectedMonth = _month;
    final key = _k(selectedMonth);
    final label = DateFormat('MMMM yyyy').format(selectedMonth);
    try {
      final monthlyData =
          cachedData ?? _cache[key] ?? await widget.api.fetchMonthly(selectedMonth);
      if (mounted && !_cache.containsKey(key)) {
        setState(() => _cache[key] = monthlyData);
      }

      List<Map<String, dynamic>> members = const [];
      try {
        members = await widget.api.fetchMembers();
        if (mounted) {
          setState(() => _directory = members);
        }
      } catch (_) {
        members = _directory ?? const <Map<String, dynamic>>[];
      }

      final histories = <String, List<Map<String, dynamic>>>{};
      final ids = [
        for (final m in members)
          if (memberIdOf(m).isNotEmpty) memberIdOf(m),
      ];
      const batchSize = 4;
      for (var i = 0; i < ids.length; i += batchSize) {
        final chunk = ids.sublist(
          i,
          (i + batchSize).clamp(0, ids.length),
        );
        await Future.wait(
          chunk.map((id) async {
            try {
              histories[id] = await widget.api.fetchBodyHistory(id);
            } catch (_) {
              // Skip unavailable member logs without failing export.
            }
          }),
        );
      }

      final bytes = encodeWorkbook(
        buildMonthlyExportSheets(
          monthlyData,
          month: selectedMonth,
          members: members,
          bodyHistories: histories,
        ),
      );
      final saved = await widget.api.saveFile(
        bytes,
        brandedMonthlyExportFileName(selectedMonth),
        mimeType: kXlsxMime,
      );
      if (!mounted) return;
      showReportSnack(
        context,
        '$label report exported to ${saved.location}: ${saved.fileName}',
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
          'Excel export failed: ${reportErrorMessage(e)}',
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _go(DateTime m) {
    final target = monthOnly(m);
    if (target.isAfter(_latest) || target.isBefore(_earliest)) return;
    setState(() => _month = target);
    _load();
  }

  Future<void> _pick() async {
    final picked = await showMonthPickerSheet(
      context,
      initial: _month,
      first: _earliest,
      last: _latest,
    );
    if (picked != null) _go(picked);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final key = _k(_month);
    final data = _cache[key];
    final err = _errors[key];
    final loading = _loading.contains(key);
    final canNext = _month.isBefore(_latest);
    final canPrev = _month.isAfter(_earliest);

    final selector = Container(
      decoration: BoxDecoration(
        color: RC.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: RC.border),
        boxShadow: RC.shadow,
      ),
      child: Row(
        children: [
          IconButton(
            key: const ValueKey('month_prev'),
            tooltip: 'Previous month',
            onPressed: canPrev
                ? () => _go(DateTime(_month.year, _month.month - 1))
                : null,
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          Expanded(
            child: InkWell(
              key: const ValueKey('month_picker'),
              borderRadius: BorderRadius.circular(12),
              onTap: _pick,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: RC.greenSoft,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: const Icon(
                        Icons.calendar_month_rounded,
                        size: 18,
                        color: RC.greenDark,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        DateFormat('MMMM yyyy').format(_month),
                        key: const ValueKey('month_label'),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: RC.text,
                        ),
                      ),
                    ),
                    const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: RC.muted,
                    ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            key: const ValueKey('month_next'),
            tooltip: 'Next month',
            onPressed: canNext
                ? () => _go(DateTime(_month.year, _month.month + 1))
                : null,
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
    );

    final exportButton = Align(
      alignment: Alignment.centerRight,
      child: ElevatedButton.icon(
        key: const ValueKey('monthly_export'),
        onPressed: _exporting ? null : () => _export(data),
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
        label: Text(_exporting ? 'Exporting…' : 'Export Excel'),
      ),
    );
    final header = <Widget>[
      selector,
      const SizedBox(height: 10),
      exportButton,
      const SizedBox(height: 14),
    ];
    if (data == null) {
      return ReorderableReportBody(
        layoutKey: 'monthly',
        onRefresh: refresh,
        header: [
          ...header,
          if (err != null && !loading)
            ReportError(message: err, onRetry: refresh)
          else
            const ReportLoading(),
        ],
      );
    }

    final s = monthlySummary(data);
    final months = trailingMonths(
      _month,
      trendMonths,
    ).where((m) => !m.isBefore(_earliest)).toList();
    final trend = <TrendPoint>[];
    var missing = 0;
    for (final m in months) {
      final d = _cache[_k(m)];
      if (d == null) {
        missing++;
        continue;
      }
      trend.add(
        TrendPoint(
          DateFormat('MMM yy').format(m),
          monthlySummary(d).revenue,
          date: m,
        ),
      );
    }
    final popular = (data['popularPlans'] as List? ?? const [])
        .whereType<Map>()
        .toList();
    final hasAny = s.total > 0 || s.revenue > 0;

    return ReorderableReportBody(
      layoutKey: 'monthly',
      onRefresh: refresh,
      header: [
        ...header,
        if (loading)
          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: LinearProgressIndicator(
              color: RC.green,
              backgroundColor: RC.greenSoft,
              minHeight: 3,
            ),
          ),
        if (err != null) ReportError(message: err, onRetry: refresh),
        KpiGrid(
          children: [
            KpiTile(
              key: const ValueKey('kpi_new_members'),
              icon: Icons.person_add_alt_1_rounded,
              color: RC.green,
              value: '${s.newMembers}',
              label: 'New Registrations',
              onTap: () => _showNewSignups(data),
            ),
            KpiTile(
              key: const ValueKey('kpi_renewals'),
              icon: Icons.autorenew_rounded,
              color: RC.blue,
              value: '${s.renewals}',
              label: 'Active Renewals',
              onTap: () => _showRenewals(data),
            ),
          ],
        ),
        const SizedBox(height: 10),
        KpiTile(
          key: const ValueKey('kpi_monthly_revenue'),
          icon: Icons.currency_rupee_rounded,
          color: RC.teal,
          value: formatInr(s.revenue),
          label:
              'Monthly Revenue · new ${formatInr(s.newRevenue)} + renewals ${formatInr(s.renewalRevenue)}',
          onTap: () => _showRevenue(data, s),
        ),
        const SizedBox(height: 16),
      ],
      cards: [
        ReportCardSpec(
          'trend',
          (ctx, handle) => ReportCard(
            title: 'Monthly Trend',
            icon: Icons.trending_up_rounded,
            dragHandle: handle,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (trend.every((p) => p.value <= 0))
                  const ReportEmpty(
                    message: 'No revenue recorded in these months.',
                  )
                else
                  TrendBarChart(
                    key: const ValueKey('monthly_trend_chart'),
                    points: trend,
                    highlightIndex: trend.indexWhere((p) => p.date == _month),
                    tooltipLabel: (p, i) =>
                        '${p.label}\n${formatInr(p.value)}${p.date == _month ? '' : '\nTap to view this month'}',
                    onBarTap: (i) {
                      final d = trend[i].date;
                      if (d != null && d != _month) _go(d);
                    },
                  ),
                if (missing > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      _loading.isNotEmpty
                          ? 'Loading $missing more month${missing == 1 ? '' : 's'}…'
                          : '$missing month${missing == 1 ? '' : 's'} could not be loaded. Pull down to retry.',
                      style: const TextStyle(fontSize: 11.5, color: RC.muted),
                    ),
                  ),
              ],
            ),
          ),
        ),
        ReportCardSpec(
          'new_vs_renewals',
          (ctx, handle) => ReportCard(
            title: 'New vs Renewals',
            icon: Icons.stacked_bar_chart_rounded,
            iconColor: RC.blue,
            dragHandle: handle,
            child: s.total == 0
                ? const ReportEmpty(
                    message: 'No new members or renewals this month.',
                  )
                : _splitView(s),
          ),
        ),
        ReportCardSpec(
          'plan_sales',
          (ctx, handle) => ReportCard(
            title: 'Plan-wise Sales Breakdown',
            icon: Icons.table_chart_outlined,
            iconColor: RC.orange,
            dragHandle: handle,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Total revenue (new + renewals): ${formatInr(s.revenue)}',
                  key: const ValueKey('sales_total'),
                  style: const TextStyle(
                    color: RC.greenDark,
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                  ),
                ),
                const SizedBox(height: 10),
                if (popular.isEmpty)
                  const ReportEmpty(
                    message: 'No plan sales found for this month.',
                  )
                else
                  _salesTable(popular),
              ],
            ),
          ),
        ),
      ],
      footer: [
        if (!hasAny)
          ReportEmpty(
            message:
                'No registrations, renewals or revenue in ${DateFormat('MMMM yyyy').format(_month)}.',
          ),
        ..._memberLists(data),
      ],
    );
  }

  Widget _splitView(MonthlySummary s) {
    final newFlex = (s.newPct * 10).round();
    final renFlex = (s.renewalPct * 10).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 18,
          runSpacing: 6,
          children: [
            _legendDot(RC.lime, 'New Members (${s.newMembers})'),
            _legendDot(RC.blue, 'Renewals (${s.renewals})'),
          ],
        ),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            height: 34,
            child: Row(
              children: [
                if (newFlex > 0)
                  Expanded(
                    flex: newFlex,
                    child: Container(
                      color: RC.lime,
                      alignment: Alignment.center,
                      child: Text(
                        '${s.newPct.toStringAsFixed(0)}%',
                        key: const ValueKey('split_new_pct'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                if (renFlex > 0)
                  Expanded(
                    flex: renFlex,
                    child: Container(
                      color: RC.blue,
                      alignment: Alignment.center,
                      child: Text(
                        '${s.renewalPct.toStringAsFixed(0)}%',
                        key: const ValueKey('split_renewal_pct'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _miniStat(
                'New revenue',
                formatInr(s.newRevenue),
                RC.green,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _miniStat(
                'Renewal revenue',
                formatInr(s.renewalRevenue),
                RC.blue,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _legendDot(Color c, String text) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(color: c, shape: BoxShape.circle),
      ),
      const SizedBox(width: 6),
      Flexible(
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: RC.text,
          ),
        ),
      ),
    ],
  );

  Widget _miniStat(String label, String value, Color c) => Container(
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: c.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: TextStyle(fontWeight: FontWeight.w800, color: c, fontSize: 15),
        ),
        Text(label, style: const TextStyle(fontSize: 11.5, color: RC.muted)),
      ],
    ),
  );

  // ── Plan-wise sales table ────────────────────────────────────────────────

  Widget _salesTable(List<Map> popular) {
    TextStyle head() => const TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w800,
      color: RC.muted,
    );
    Widget cell(
      String t, {
      bool bold = false,
      Color? color,
      TextAlign? align,
    }) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 11),
      child: Text(
        t,
        textAlign: align,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 13,
          fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
          color: color ?? RC.text,
        ),
      ),
    );
    return LayoutBuilder(
      builder: (context, c) {
        final width = c.maxWidth < 520 ? 520.0 : c.maxWidth;
        final table = SizedBox(
          width: width,
          child: Column(
            children: [
              Container(
                decoration: BoxDecoration(
                  color: RC.greenSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text('Plan', style: head()),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(
                          'Sales',
                          style: head(),
                          textAlign: TextAlign.right,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 3,
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(
                          'Revenue',
                          style: head(),
                          textAlign: TextAlign.right,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 5,
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text('Members', style: head()),
                      ),
                    ),
                  ],
                ),
              ),
              for (var i = 0; i < popular.length; i++)
                InkWell(
                  key: ValueKey('sales_row_$i'),
                  onTap: () => _showPlanBuyers(popular[i]),
                  hoverColor: RC.greenSoft.withValues(alpha: 0.5),
                  child: Container(
                    decoration: const BoxDecoration(
                      border: Border(bottom: BorderSide(color: RC.border)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: cell(
                            (popular[i]['name'] ?? 'Plan').toString(),
                            bold: true,
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: cell(
                            '${toNum(popular[i]['count']).toInt()}',
                            align: TextAlign.right,
                          ),
                        ),
                        Expanded(
                          flex: 3,
                          child: cell(
                            formatInr(toNum(popular[i]['revenue'])),
                            bold: true,
                            color: RC.greenDark,
                            align: TextAlign.right,
                          ),
                        ),
                        Expanded(flex: 5, child: cell(_buyerNames(popular[i]))),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
        if (width <= c.maxWidth) return table;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: table,
        );
      },
    );
  }

  String _buyerNames(Map plan) {
    final names = [
      for (final d in (plan['details'] as List? ?? const []).whereType<Map>())
        (d['name'] ?? 'Member').toString(),
    ];
    return names.isEmpty ? 'No members' : names.join(', ');
  }

  // ── Drill-downs ──────────────────────────────────────────────────────────

  List<Map<String, dynamic>> _newRows(Map<String, dynamic> data) => [
    for (final m in (data['newMembers'] as List? ?? const []).whereType<Map>())
      Map<String, dynamic>.from(m),
  ];

  List<Map<String, dynamic>> _renewalRows(Map<String, dynamic> data) => [
    for (final r in (data['renewals'] as List? ?? const []).whereType<Map>())
      for (final d in (r['details'] as List? ?? const []).whereType<Map>())
        {...Map<String, dynamic>.from(d), 'plan': r['planName']},
  ];

  String _clean(dynamic v) {
    final s = (v ?? '').toString().trim();
    return s.isEmpty || s == 'N/A' ? '' : s;
  }

  bool _match(Map<String, dynamic> m, String q) => [
    m['name'],
    m['email'],
    m['mobile'],
    m['plan'],
  ].any((v) => (v ?? '').toString().toLowerCase().contains(q));

  Widget _memberRow(
    BuildContext ctx,
    Map<String, dynamic> m, {
    bool renewal = false,
    bool inSheet = false,
  }) {
    final match = matchDirectoryMember(_directory, m);
    final nav = ReportsNav.of(context);
    final id = match == null ? '' : reportMemberId(match);
    return ReportMemberRow(
      name: _clean(m['name']).isEmpty ? 'Member' : m['name'].toString(),
      lines: [
        '${_clean(m['plan']).isEmpty ? 'Unknown plan' : m['plan']} · ${fmtDate(m['date'])}',
        [
          _clean(m['mobile']),
          _clean(m['email']),
        ].where((e) => e.isNotEmpty).join(' · '),
      ],
      amount: formatInr(toNum(m['amount'])),
      badge: renewal ? 'Renewal' : 'New',
      badgeColor: renewal ? RC.blue : RC.green,
      onTap: id.isEmpty || nav == null
          ? null
          : () {
              if (inSheet) Navigator.of(ctx).pop();
              nav.openMemberProfile(id);
            },
    );
  }

  String get _monthLabel => DateFormat('MMMM yyyy').format(_month);

  void _showNewSignups(Map<String, dynamic> data) {
    final rows = _newRows(data);
    showReportListSheet<Map<String, dynamic>>(
      context,
      ReportListSheet<Map<String, dynamic>>(
        title: 'New registrations',
        subtitle:
            '${rows.length} ${rows.length == 1 ? 'member' : 'members'} joined in $_monthLabel',
        keyPrefix: 'monthly_new',
        items: rows,
        searchHint: 'Search name, phone, email or plan',
        emptyMessage: 'No signups in $_monthLabel.',
        matches: _match,
        itemBuilder: (ctx, m) => _memberRow(ctx, m, inSheet: true),
      ),
    );
  }

  void _showRenewals(Map<String, dynamic> data) {
    final rows = _renewalRows(data);
    showReportListSheet<Map<String, dynamic>>(
      context,
      ReportListSheet<Map<String, dynamic>>(
        title: 'Renewals',
        subtitle:
            '${rows.length} ${rows.length == 1 ? 'renewal' : 'renewals'} in $_monthLabel',
        keyPrefix: 'monthly_renewals',
        items: rows,
        searchHint: 'Search name or plan',
        emptyMessage: 'No renewals in $_monthLabel.',
        matches: _match,
        itemBuilder: (ctx, m) =>
            _memberRow(ctx, m, renewal: true, inSheet: true),
      ),
    );
  }

  void _showRevenue(Map<String, dynamic> data, MonthlySummary s) {
    final rows = [
      for (final m in _newRows(data)) {...m, '_type': 'new'},
      for (final m in _renewalRows(data)) {...m, '_type': 'renewal'},
    ]..sort((a, b) => toNum(b['amount']).compareTo(toNum(a['amount'])));
    showReportListSheet<Map<String, dynamic>>(
      context,
      ReportListSheet<Map<String, dynamic>>(
        title: 'Monthly revenue · $_monthLabel',
        subtitle:
            '${formatInr(s.revenue)} from ${rows.length} ${rows.length == 1 ? 'payment' : 'payments'}',
        keyPrefix: 'monthly_revenue',
        items: rows,
        searchHint: 'Search name or plan',
        emptyMessage: 'No revenue recorded in $_monthLabel.',
        filters: [
          ('all', 'All', (_) => true),
          ('new', 'New', (m) => m['_type'] == 'new'),
          ('renewal', 'Renewals', (m) => m['_type'] == 'renewal'),
        ],
        summary: Row(
          children: [
            Expanded(
              child: _miniStat(
                'New revenue',
                formatInr(s.newRevenue),
                RC.green,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _miniStat(
                'Renewal revenue',
                formatInr(s.renewalRevenue),
                RC.blue,
              ),
            ),
          ],
        ),
        matches: _match,
        itemBuilder: (ctx, m) =>
            _memberRow(ctx, m, renewal: m['_type'] == 'renewal', inSheet: true),
      ),
    );
  }

  void _showPlanBuyers(Map plan) {
    final name = (plan['name'] ?? 'Plan').toString();
    final rows = [
      for (final d in (plan['details'] as List? ?? const []).whereType<Map>())
        {...Map<String, dynamic>.from(d), 'plan': name},
    ];
    showReportListSheet<Map<String, dynamic>>(
      context,
      ReportListSheet<Map<String, dynamic>>(
        title: name,
        subtitle:
            '${toNum(plan['count']).toInt()} sold · ${formatInr(toNum(plan['revenue']))} in $_monthLabel',
        keyPrefix: 'monthly_plan',
        items: rows,
        searchHint: 'Search member',
        emptyMessage: 'No member details for this plan.',
        matches: _match,
        itemBuilder: (ctx, m) => _memberRow(ctx, m, inSheet: true),
      ),
    );
  }

  // ── New Signups / Renewals sections ──────────────────────────────────────

  static const int _preview = 5;

  List<Widget> _memberLists(Map<String, dynamic> data) {
    final newRows = _newRows(data);
    final renewalRows = _renewalRows(data);
    Widget section({
      required String title,
      required String keyName,
      required IconData icon,
      required Color color,
      required List<Map<String, dynamic>> rows,
      required String countLabel,
      required String empty,
      required VoidCallback onViewAll,
      bool renewal = false,
    }) {
      return Container(
        key: ValueKey('monthly_section_$keyName'),
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
          color: RC.card,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: RC.border),
          boxShadow: RC.shadow,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, color: color, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: RC.text,
                    ),
                  ),
                ),
                Pill(countLabel, color: color),
              ],
            ),
            const SizedBox(height: 10),
            if (rows.isEmpty)
              ReportEmpty(message: empty)
            else ...[
              for (final m in rows.take(_preview))
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _memberRow(context, m, renewal: renewal),
                ),
              if (rows.length > _preview)
                TextButton.icon(
                  key: ValueKey('monthly_view_all_$keyName'),
                  onPressed: onViewAll,
                  icon: const Icon(Icons.open_in_full_rounded, size: 17),
                  label: Text('View all ${rows.length}'),
                ),
            ],
          ],
        ),
      );
    }

    return [
      section(
        title: 'New Signups',
        keyName: 'new',
        icon: Icons.person_add_alt_1_rounded,
        color: RC.green,
        rows: newRows,
        countLabel:
            '${newRows.length} ${newRows.length == 1 ? 'member' : 'members'}',
        empty: 'No signups in this month.',
        onViewAll: () => _showNewSignups(data),
      ),
      section(
        title: 'Renewals',
        keyName: 'renewals',
        icon: Icons.autorenew_rounded,
        color: RC.blue,
        rows: renewalRows,
        countLabel:
            '${renewalRows.length} ${renewalRows.length == 1 ? 'renewal' : 'renewals'}',
        empty: 'No renewals in this month.',
        onViewAll: () => _showRenewals(data),
        renewal: true,
      ),
    ];
  }
}
