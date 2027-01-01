import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import 'reports_api.dart';
import 'reports_calc.dart';
import 'reports_ui.dart';

/// Plan Report: enrolment KPIs, plan distribution doughnut, revenue by plan
/// and a plan breakdown. Tapping a plan lists its members.
class PlanReportTab extends StatefulWidget {
  const PlanReportTab({super.key, required this.api, this.now});
  final ReportsApi api;

  /// Clock override for deterministic expiry calculations in tests.
  final DateTime Function()? now;

  @override
  State<PlanReportTab> createState() => PlanReportTabState();
}

class PlanReportTabState extends State<PlanReportTab>
    with AutomaticKeepAliveClientMixin {
  Loadable<Map<String, dynamic>> _state = const Loadable.idle();
  ReportRange _range = const ReportRange.allTime();
  int? _selectedPlan;
  int _request = 0;

  /// `/admin/members`, used to show real names/phones and open profiles.
  /// Optional: lists still work from the dashboard data if this fails.
  List<Map<String, dynamic>>? _directory;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> _loadDirectory() async {
    try {
      final list = await widget.api.fetchMembers();
      if (mounted) setState(() => _directory = list);
    } catch (_) {
      // Non-fatal: rows fall back to dashboard names without profile links.
    }
  }

  Future<void> refresh() async {
    final id = ++_request;
    setState(() => _state = Loadable.loading(_state.data));
    _loadDirectory();
    try {
      final data = await widget.api.fetchDashboard(_range);
      if (!mounted || id != _request) return;
      setState(() {
        _state = Loadable.ready(data);
        _selectedPlan = null;
      });
    } catch (e) {
      if (!mounted || id != _request) return;
      setState(() => _state = Loadable.failed(reportErrorMessage(e)));
    }
  }

  void _setRange(ReportRange r) {
    if (r == _range) return;
    setState(() => _range = r);
    refresh();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final data = _state.data;
    final header = <Widget>[
      ChoiceStrip<int>(
        keyPrefix: 'plan_period',
        options: const [
          (0, 'All time', null),
          (1, '1M', null),
          (3, '3M', null),
          (6, '6M', null),
          (12, '1 Year', null),
        ],
        selected: _range.months ?? 0,
        onSelected: (m) => _setRange(
          m == 0 ? const ReportRange.allTime() : ReportRange.months(m),
        ),
      ),
      const SizedBox(height: 14),
      if (_state.loading && data != null)
        const Padding(
          padding: EdgeInsets.only(bottom: 10),
          child: LinearProgressIndicator(
            color: RC.green,
            backgroundColor: RC.greenSoft,
            minHeight: 3,
          ),
        ),
    ];

    if (data == null) {
      return ReorderableReportBody(
        layoutKey: 'plan',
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

    final refNow = (widget.now ?? DateTime.now)();
    final slices = mergePlanSlices(data);
    final status = statusSplit(data, now: refNow);
    // Web Plan Report rule: paid amount of members enrolled in the period.
    final totalRevenue = planRevenueTotal(data);
    final enrolled = slices.fold<int>(0, (s, p) => s + p.count);
    final totalMembers = data['totalMembers'] != null
        ? toNum(data['totalMembers']).toInt()
        : enrolled;
    final top = topPlanOf(data);
    final trend = planYearTrend(
      data,
      planOrder: [for (final s in slices) s.plan],
    );
    final breakdown = breakdownSlices(data, slices);

    return ReorderableReportBody(
      layoutKey: 'plan',
      onRefresh: refresh,
      header: [
        ...header,
        if (_state.error != null)
          ReportError(message: _state.error!, onRetry: refresh),
        const SectionTitle('Membership Insights', icon: Icons.groups_rounded),
        KpiGrid(
          children: [
            KpiTile(
              key: const ValueKey('kpi_enrolled'),
              icon: Icons.group_rounded,
              color: RC.green,
              value: '$totalMembers',
              label: 'Total Enrolled',
              onTap: () => _showMemberList(
                title: 'Enrolled members',
                members: _enrolled(data),
              ),
            ),
            KpiTile(
              key: const ValueKey('kpi_revenue'),
              icon: Icons.currency_rupee_rounded,
              color: RC.teal,
              value: formatInr(totalRevenue),
              label: 'Total Revenue',
              onTap: () => _showRevenueDetails(data, slices, totalRevenue),
            ),
            KpiTile(
              key: const ValueKey('kpi_top_plan'),
              icon: Icons.emoji_events_rounded,
              color: RC.orange,
              value: top?.plan ?? 'N/A',
              wrapValue: true,
              fullWidth: true,
              label: top == null
                  ? 'Top Plan'
                  : 'Top Plan · ${top.count} ${top.count == 1 ? 'member' : 'members'}',
              onTap: top == null ? null : () => _showMembers(top.plan),
            ),
            KpiTile(
              key: const ValueKey('kpi_active'),
              icon: Icons.sync_rounded,
              color: RC.blue,
              value: '${status.activePctRounded}%',
              valueColor: RC.blue,
              label:
                  'Active · ${status.active} ${status.active == 1 ? 'member' : 'members'}',
              onTap: () => _showMemberList(
                title: 'Active members',
                members: _allMembers(data),
                initialFilter: 'active',
                subtitle: _statusSubtitle(data, true),
              ),
            ),
            KpiTile(
              key: const ValueKey('kpi_inactive'),
              icon: Icons.person_off_outlined,
              color: RC.orange,
              value: '${status.inactivePctRounded}%',
              valueColor: RC.orange,
              label:
                  'Inactive · ${status.inactive} ${status.inactive == 1 ? 'member' : 'members'}',
              onTap: () => _showMemberList(
                title: 'Inactive members',
                members: _allMembers(data),
                initialFilter: 'inactive',
                subtitle: _statusSubtitle(data, false),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
      ],
      cards: slices.isEmpty
          ? const []
          : [
              ReportCardSpec(
                'distribution',
                (ctx, handle) => _distributionCard(slices, enrolled, handle),
              ),
              ReportCardSpec(
                'revenue_by_plan',
                (ctx, handle) => _revenueByPlanCard(slices, handle),
              ),
              ReportCardSpec(
                'historical_trend',
                (ctx, handle) => _trendCard(trend, slices, handle),
              ),
              ReportCardSpec(
                'breakdown',
                (ctx, handle) =>
                    _breakdownCard(data, breakdown, slices, enrolled, handle),
              ),
            ],
      footer: [
        if (slices.isEmpty)
          const ReportEmpty(
            icon: Icons.card_membership_outlined,
            message: 'No members are enrolled on a plan for this period yet.',
          ),
      ],
    );
  }

  Widget _distributionCard(
    List<PlanSlice> slices,
    int enrolled,
    Widget handle,
  ) {
    final sel = _selectedPlan;
    return ReportCard(
      title: 'Plan Distribution',
      icon: Icons.donut_large_rounded,
      dragHandle: handle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DonutChart(
            key: const ValueKey('plan_donut'),
            labels: [for (final s in slices) s.plan],
            values: [for (final s in slices) s.count],
            centerTitle: sel == null ? '$enrolled' : '${slices[sel].count}',
            centerSubtitle: sel == null
                ? 'TOTAL'
                : slices[sel].plan.toUpperCase(),
            selected: sel,
            onSelect: (i) => setState(() => _selectedPlan = i),
            legendValue: (i) {
              final pct = enrolled == 0 ? 0 : slices[i].count / enrolled * 100;
              return '${slices[i].count} · ${pct.toStringAsFixed(0)}%';
            },
          ),
          if (sel != null) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              key: const ValueKey('plan_view_members'),
              onPressed: () => _showMembers(slices[sel].plan),
              style: OutlinedButton.styleFrom(
                foregroundColor: RC.greenDark,
                side: const BorderSide(color: RC.border),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: const Icon(Icons.people_alt_outlined, size: 18),
              label: Text(
                'View ${slices[sel].count} members on ${slices[sel].plan}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _revenueByPlanCard(List<PlanSlice> slices, Widget handle) {
    final byRevenue = [...slices]
      ..sort((a, b) => b.revenue.compareTo(a.revenue));
    final max = byRevenue.isEmpty ? 0 : byRevenue.first.revenue;
    return ReportCard(
      title: 'Revenue by Plan',
      icon: Icons.bar_chart_rounded,
      iconColor: RC.teal,
      dragHandle: handle,
      child: byRevenue.every((s) => s.revenue <= 0)
          ? const ReportEmpty(
              message: 'No collected payments recorded against plans yet.',
            )
          : Column(
              children: [
                TrendBarChart(
                  key: const ValueKey('plan_revenue_chart'),
                  points: [
                    for (final s in byRevenue)
                      TrendPoint(_short(s.plan), s.revenue),
                  ],
                  color: RC.teal,
                  tooltipLabel: (p, i) =>
                      '${byRevenue[i].plan}\n${formatInr(byRevenue[i].revenue)} · ${byRevenue[i].count} members',
                  height: 190,
                  onBarTap: (i) => _showMembers(byRevenue[i].plan),
                ),
                const SizedBox(height: 8),
                for (var i = 0; i < byRevenue.length; i++)
                  LabeledBar(
                    label: byRevenue[i].plan,
                    value: formatInr(byRevenue[i].revenue),
                    fraction: max <= 0 ? 0 : byRevenue[i].revenue / max,
                    color: RC.chartAt(slices.indexOf(byRevenue[i])),
                    onTap: () => _showMembers(byRevenue[i].plan),
                  ),
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text(
                    'Amount collected from members on each plan.',
                    style: TextStyle(fontSize: 11.5, color: RC.muted),
                  ),
                ),
              ],
            ),
    );
  }

  /// Colour of [plan], shared by the distribution, trend and breakdown.
  Color _planColor(List<PlanSlice> enrolledSlices, String plan, int fallback) {
    final i = enrolledSlices.indexWhere((s) => s.plan == plan);
    return RC.chartAt(i >= 0 ? i : fallback);
  }

  Widget _trendCard(
    PlanYearTrend trend,
    List<PlanSlice> slices,
    Widget handle,
  ) {
    return ReportCard(
      key: const ValueKey('plan_historical_trend'),
      title: 'Historical Trend',
      icon: Icons.calendar_month_rounded,
      iconColor: RC.teal,
      dragHandle: handle,
      trailing: trend.isEmpty
          ? null
          : Pill(
              trend.years.length == 1
                  ? '${trend.years.first}'
                  : '${trend.years.first}–${trend.years.last}',
              color: RC.teal,
            ),
      child: trend.isEmpty
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Text(
                'No enrolment history for this period yet.',
                key: ValueKey('plan_trend_empty'),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, color: RC.muted),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'New enrolments per plan, by year joined.',
                  style: TextStyle(fontSize: 12, color: RC.muted),
                ),
                const SizedBox(height: 12),
                _PlanTrendChart(
                  trend: trend,
                  colorOf: (plan, i) => _planColor(slices, plan, i),
                ),
                const SizedBox(height: 12),
                Wrap(
                  key: const ValueKey('plan_trend_legend'),
                  spacing: 14,
                  runSpacing: 8,
                  children: [
                    for (var i = 0; i < trend.plans.length; i++)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: _planColor(slices, trend.plans[i], i),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              trend.plans[i],
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: RC.text,
                              ),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ],
            ),
    );
  }

  Widget _breakdownCard(
    Map<String, dynamic> data,
    List<PlanSlice> rows,
    List<PlanSlice> slices,
    int enrolled,
    Widget handle,
  ) {
    return ReportCard(
      title: 'Market Breakdown',
      icon: Icons.view_list_rounded,
      iconColor: RC.blue,
      dragHandle: handle,
      trailing: Pill(
        '${rows.length} ${rows.length == 1 ? 'plan' : 'plans'}',
        color: RC.blue,
      ),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                color: RC.bg,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  key: ValueKey('plan_row_$i'),
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => _showMembers(rows[i].plan),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 8, 12),
                    child: Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: _planColor(
                              slices,
                              rows[i].plan,
                              i,
                            ).withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Icon(
                            Icons.card_membership_rounded,
                            color: _planColor(slices, rows[i].plan, i),
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: LabeledBar(
                            label: rows[i].plan,
                            value: formatInr(rows[i].revenue),
                            subtitle:
                                '${rows[i].count} ${rows[i].count == 1 ? 'member' : 'members'} · ${(enrolled == 0 ? 0 : rows[i].count / enrolled * 100).toStringAsFixed(1)}%',
                            fraction: enrolled == 0
                                ? 0
                                : rows[i].count / enrolled,
                            color: _planColor(slices, rows[i].plan, i),
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: RC.muted,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  String _short(String s) => s.length <= 10 ? s : '${s.substring(0, 9)}…';

  void _showMembers(String plan) {
    final data = _state.data;
    if (data == null) return;
    _showMemberList(
      title: plan,
      subtitle: null,
      members: membersOnPlan(data, plan),
    );
  }

  List<Map<String, dynamic>> _allMembers(Map<String, dynamic> data) => [
    for (final m in (data['memberDetailedList'] as List? ?? const []))
      if (m is Map) Map<String, dynamic>.from(m),
  ];

  /// Members with a plan (the backend's "Total Enrolled" definition).
  List<Map<String, dynamic>> _enrolled(Map<String, dynamic> data) => [
    for (final m in _allMembers(data))
      if (!{
        '',
        'n/a',
        'null',
      }.contains((m['plan'] ?? '').toString().trim().toLowerCase()))
        m,
  ];

  String _statusSubtitle(Map<String, dynamic> data, bool active) {
    final all = _allMembers(data);
    final n = all.where((m) => _isActive(m) == active).length;
    final period = _range.months == null ? 'all time' : 'selected period';
    return '$n ${active ? 'active' : 'inactive'} of ${all.length} members · $period';
  }

  bool _isActive(Map m) =>
      isMemberMembershipActive(m, now: (widget.now ?? DateTime.now)());

  String _clean(dynamic v) {
    final s = (v ?? '').toString().trim();
    return s.isEmpty || s == 'N/A' ? '' : s;
  }

  void _showMemberList({
    required String title,
    required List<Map<String, dynamic>> members,
    String? subtitle,
    String initialFilter = 'all',
  }) {
    final dir = _directory;
    final rows = [
      for (final m in members)
        () {
          final match = matchDirectoryMember(dir, m);
          final dashName = _clean(m['name']);
          return <String, dynamic>{
            ...m,
            'name': (dashName.isEmpty || dashName == 'Member') && match != null
                ? (match['name'] ?? match['fullName'] ?? 'Member')
                : (dashName.isEmpty ? 'Member' : dashName),
            'mobile': _clean(m['mobile']).isNotEmpty
                ? m['mobile']
                : (match?['phone'] ?? ''),
            '_memberId': match == null ? '' : reportMemberId(match),
          };
        }(),
    ];
    final nav = ReportsNav.of(context);
    showReportListSheet<Map<String, dynamic>>(
      context,
      ReportListSheet<Map<String, dynamic>>(
        title: title,
        subtitle:
            subtitle ??
            '${members.length} ${members.length == 1 ? 'member' : 'members'} · ${_range.months == null ? 'all time' : 'joined in the selected period'}',
        keyPrefix: 'plan_members',
        items: rows,
        searchHint: 'Search member, email or phone',
        emptyMessage: 'No members in this period.',
        initialFilter: initialFilter,
        filters: [
          ('all', 'All', (_) => true),
          ('active', 'Active', _isActive),
          ('inactive', 'Inactive', (m) => !_isActive(m)),
        ],
        matches: (m, q) => [
          m['name'],
          m['email'],
          m['mobile'],
          m['plan'],
        ].any((v) => (v ?? '').toString().toLowerCase().contains(q)),
        itemBuilder: (ctx, m) {
          final status = memberStatusLabel(
            m,
            now: (widget.now ?? DateTime.now)(),
          );
          final due = toNum(m['amount']) - toNum(m['paid']);
          final id = (m['_memberId'] ?? '').toString();
          return ReportMemberRow(
            name: (m['name'] ?? 'Member').toString(),
            lines: [
              [
                _clean(m['mobile']),
                _clean(m['email']),
              ].where((v) => v.isNotEmpty).join(' · '),
              '${_clean(m['plan']).isEmpty ? 'No plan' : m['plan']} · joined ${fmtDate(m['enrolledAt'])}',
              if (due > 0) 'Due ${formatInr(due)}',
            ],
            amount: formatInr(toNum(m['paid'])),
            badge: status.isEmpty ? '—' : status,
            badgeColor: _isActive(m) ? RC.green : RC.orange,
            onTap: id.isEmpty || nav == null
                ? null
                : () {
                    Navigator.of(ctx).pop();
                    nav.openMemberProfile(id);
                  },
          );
        },
      ),
    );
  }

  void _showRevenueDetails(
    Map<String, dynamic> data,
    List<PlanSlice> slices,
    num total,
  ) {
    final payers = [
      for (final m in _allMembers(data))
        if (toNum(m['paid']) > 0) m,
    ]..sort((a, b) => toNum(b['paid']).compareTo(toNum(a['paid'])));
    final byPlan = [...slices]..sort((a, b) => b.revenue.compareTo(a.revenue));
    final nav = ReportsNav.of(context);
    showReportListSheet<Map<String, dynamic>>(
      context,
      ReportListSheet<Map<String, dynamic>>(
        title: 'Revenue details',
        subtitle:
            'Total collected ${formatInr(total)} · ${payers.length} paying ${payers.length == 1 ? 'member' : 'members'}',
        keyPrefix: 'plan_revenue',
        items: payers,
        searchHint: 'Search member or plan',
        emptyMessage: 'No payments recorded in this period.',
        summary: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                'Amount paid by members who enrolled in this period (same as the web Plan Report).'
                '${toNum(data['totalRevenue']) != total ? ' All payments received in the period, including renewals and installments: ${formatInr(toNum(data['totalRevenue']))} — see the Revenue tab.' : ''}',
                key: const ValueKey('plan_revenue_note'),
                style: const TextStyle(
                  fontSize: 12,
                  color: RC.muted,
                  height: 1.4,
                ),
              ),
            ),
            for (var i = 0; i < byPlan.length && i < 6; i++)
              if (byPlan[i].revenue > 0)
                LabeledBar(
                  label: byPlan[i].plan,
                  value: formatInr(byPlan[i].revenue),
                  fraction: byPlan.first.revenue <= 0
                      ? 0
                      : byPlan[i].revenue / byPlan.first.revenue,
                  color: RC.chartAt(slices.indexOf(byPlan[i])),
                ),
            if (nav != null)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  key: const ValueKey('plan_open_revenue_tab'),
                  onPressed: () {
                    Navigator.of(context).pop();
                    nav.openTab(1);
                  },
                  icon: const Icon(Icons.receipt_long_rounded, size: 18),
                  label: const Text('Open all transactions'),
                ),
              ),
          ],
        ),
        matches: (m, q) => [
          m['name'],
          m['plan'],
          m['email'],
        ].any((v) => (v ?? '').toString().toLowerCase().contains(q)),
        itemBuilder: (ctx, m) => ReportMemberRow(
          name: _clean(m['name']).isEmpty ? 'Member' : m['name'].toString(),
          lines: [
            '${m['plan'] ?? ''} · ${_clean(m['paymentMode']).isEmpty ? '—' : m['paymentMode']}',
            'Plan ${formatInr(toNum(m['amount']))}',
          ],
          amount: formatInr(toNum(m['paid'])),
        ),
      ),
    );
  }
}

/// Grouped bars: one group per year, one bar per plan. Scrolls sideways when
/// there are many years/plans; tap or long-press a bar for the exact count.
class _PlanTrendChart extends StatelessWidget {
  const _PlanTrendChart({required this.trend, required this.colorOf});
  final PlanYearTrend trend;
  final Color Function(String plan, int index) colorOf;

  @override
  Widget build(BuildContext context) {
    final plans = trend.plans;
    final maxV = trend.maxCount;
    final step = maxV <= 4 ? 1.0 : (maxV / 4).ceilToDouble();
    final top = math.max(step * 4, maxV.toDouble() + step * 0.5);
    const barW = 12.0;
    final groupW = plans.length * (barW + 3) + 18;
    return LayoutBuilder(
      builder: (context, c) {
        final width = math.max(c.maxWidth, trend.years.length * groupW + 40);
        final chart = SizedBox(
          key: const ValueKey('plan_trend_chart'),
          width: width,
          height: 220,
          child: BarChart(
            BarChartData(
              maxY: top,
              minY: 0,
              alignment: BarChartAlignment.spaceAround,
              gridData: FlGridData(
                drawVerticalLine: false,
                horizontalInterval: step,
                getDrawingHorizontalLine: (_) =>
                    const FlLine(color: RC.border, strokeWidth: 1),
              ),
              borderData: FlBorderData(show: false),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                rightTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 30,
                    interval: step,
                    getTitlesWidget: (v, _) => Text(
                      v.toInt().toString(),
                      style: const TextStyle(fontSize: 10, color: RC.muted),
                    ),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 26,
                    getTitlesWidget: (v, _) {
                      final i = v.toInt();
                      if (i < 0 || i >= trend.years.length)
                        return const SizedBox();
                      return Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          '${trend.years[i]}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: RC.text,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              barTouchData: BarTouchData(
                touchTooltipData: BarTouchTooltipData(
                  getTooltipColor: (_) => RC.text,
                  fitInsideHorizontally: true,
                  fitInsideVertically: true,
                  getTooltipItem: (group, gi, rod, ri) {
                    final year = trend.years[group.x];
                    final plan = plans[ri];
                    final n = trend.count(year, plan);
                    return BarTooltipItem(
                      '$plan\n$year · $n ${n == 1 ? 'member' : 'members'}',
                      const TextStyle(
                        color: Colors.white,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    );
                  },
                ),
              ),
              barGroups: [
                for (var y = 0; y < trend.years.length; y++)
                  BarChartGroupData(
                    x: y,
                    barsSpace: 3,
                    barRods: [
                      for (var p = 0; p < plans.length; p++)
                        BarChartRodData(
                          toY: trend.count(trend.years[y], plans[p]).toDouble(),
                          color: colorOf(plans[p], p),
                          width: barW,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(3),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        );
        return width > c.maxWidth
            ? SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: chart,
              )
            : chart;
      },
    );
  }
}
