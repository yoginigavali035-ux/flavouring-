import 'package:flutter/material.dart';

import '../../nutra_meal_plans/widgets/meal_ui_controls.dart';
import '../admin_members_screen.dart';
import 'body_log_form_screen.dart' show memberIdOf, memberNameOf;
import 'reports_api.dart';
import 'reports_calc.dart';
import 'reports_ui.dart';

/// Progress & Health: member-specific health summary, metric trend graph,
/// change since first log and the member's recorded goal.
class ProgressReportTab extends StatefulWidget {
  const ProgressReportTab({super.key, required this.api});
  final ReportsApi api;

  @override
  State<ProgressReportTab> createState() => ProgressReportTabState();
}

class ProgressReportTabState extends State<ProgressReportTab>
    with AutomaticKeepAliveClientMixin {
  Loadable<List<Map<String, dynamic>>> _members = const Loadable.idle();
  String? _memberId;
  Loadable<Map<String, dynamic>> _progress = const Loadable.idle();
  String _metric = kTrendMetrics.first.key;
  int _request = 0;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _loadMembers();
  }

  Future<void> _loadMembers() async {
    setState(() => _members = Loadable.loading(_members.data));
    try {
      final list = await widget.api.fetchMembers();
      if (!mounted) return;
      setState(() => _members = Loadable.ready(list));
    } catch (e) {
      if (!mounted) return;
      setState(
        () => _members = Loadable.failed(reportErrorMessage(e), _members.data),
      );
    }
  }

  Future<void> _loadProgress() async {
    final id = _memberId;
    if (id == null) return;
    final req = ++_request;
    setState(() => _progress = Loadable.loading(_progress.data));
    try {
      final data = await widget.api.fetchProgress(id);
      if (!mounted || req != _request) return;
      setState(() => _progress = Loadable.ready(data));
    } catch (e) {
      if (!mounted || req != _request) return;
      setState(() => _progress = Loadable.failed(reportErrorMessage(e)));
    }
  }

  /// Called by the screen's refresh button and after logs change elsewhere.
  Future<void> refresh() async {
    if (_members.data == null) await _loadMembers();
    await _loadProgress();
  }

  Future<void> _pickMember() async {
    final members = _members.data ?? const [];
    final picked = await showMealSelectSheet(
      context,
      title: 'Select member',
      selected: _memberId ?? '',
      searchable: true,
      options: [
        for (final m in members)
          MealSelectOption(
            memberIdOf(m),
            memberNameOf(m),
            subtitle: (m['email'] ?? '').toString(),
          ),
      ],
    );
    if (picked == null || picked == _memberId) return;
    setState(() {
      _memberId = picked;
      _progress = const Loadable.idle();
    });
    _loadProgress();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final members = _members.data;
    final selected =
        members?.where((m) => memberIdOf(m) == _memberId).toList() ?? const [];
    final selector = Material(
      color: RC.card,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        key: const ValueKey('progress_member_select'),
        borderRadius: BorderRadius.circular(18),
        onTap: members == null ? null : _pickMember,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: RC.border),
            boxShadow: RC.shadow,
          ),
          child: Row(
            children: [
              const Icon(Icons.person_outline_rounded, color: RC.greenDark),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  selected.isEmpty
                      ? (members == null
                            ? 'Loading members…'
                            : 'Search & select a member')
                      : memberNameOf(selected.first),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15.5,
                    color: selected.isEmpty ? RC.muted : RC.text,
                  ),
                ),
              ),
              const Icon(Icons.keyboard_arrow_down_rounded, color: RC.text),
            ],
          ),
        ),
      ),
    );

    final header = <Widget>[
      selector,
      const SizedBox(height: 14),
      if (_members.error != null)
        ReportError(message: _members.error!, onRetry: _loadMembers),
    ];

    if (_memberId == null) {
      return ReorderableReportBody(
        layoutKey: 'progress',
        onRefresh: refresh,
        header: [
          ...header,
          if (_members.error == null)
            const ReportEmpty(
              icon: Icons.monitor_heart_outlined,
              message:
                  'Select a member to see their health summary and progress trends.',
            ),
        ],
      );
    }

    final data = _progress.data;
    if (data == null) {
      return ReorderableReportBody(
        layoutKey: 'progress',
        onRefresh: refresh,
        header: [
          ...header,
          if (_progress.error != null)
            ReportError(message: _progress.error!, onRetry: _loadProgress)
          else
            const ReportLoading(label: 'Loading progress…'),
        ],
      );
    }

    final history = (data['history'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final member = data['member'] is Map
        ? Map<String, dynamic>.from(data['member'] as Map)
        : <String, dynamic>{};
    final latest = latestValues(history);
    final goal = (member['fitnessGoals'] ?? '').toString().trim();
    final summary = data['summary'] is Map
        ? Map<String, dynamic>.from(data['summary'] as Map)
        : null;

    return ReorderableReportBody(
      layoutKey: 'progress',
      onRefresh: refresh,
      header: [
        ...header,
        if (_progress.loading)
          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: LinearProgressIndicator(
              color: RC.green,
              backgroundColor: RC.greenSoft,
              minHeight: 3,
            ),
          ),
        if (_progress.error != null)
          ReportError(message: _progress.error!, onRetry: _loadProgress),
        _memberInfo(member, history),
        const SizedBox(height: 14),
      ],
      cards: history.isEmpty
          ? const []
          : [
              ReportCardSpec(
                'summary',
                (ctx, handle) => _summaryCard(latest, handle),
              ),
              ReportCardSpec(
                'trend',
                (ctx, handle) => _trendCard(history, handle),
              ),
              if (summary != null)
                ReportCardSpec(
                  'changes',
                  (ctx, handle) => _changesCard(summary, handle),
                ),
            ],
      footer: [
        if (history.isEmpty)
          ReportEmpty(
            icon: Icons.query_stats_rounded,
            message:
                'No body composition data recorded for this member yet. '
                'Add a log from Body Comp → Numeric Logs, or update their '
                'details in the Patient Profile.',
            action: ElevatedButton.icon(
              key: const ValueKey('progress_empty_configure_profile'),
              onPressed: _openProfile,
              style: RC.primaryButton(compact: true),
              icon: const Icon(Icons.manage_accounts_rounded, size: 18),
              label: const Text('Configure Member Profile'),
            ),
          ),
        if (goal.isNotEmpty)
          Container(
            key: const ValueKey('progress_goal'),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: RC.greenSoft,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: RC.green.withValues(alpha: 0.25)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.track_changes_rounded,
                  color: RC.greenDark,
                  size: 26,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Goal: $goal',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                      color: RC.greenDark,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _memberInfo(
    Map<String, dynamic> m,
    List<Map<String, dynamic>> history,
  ) {
    final bits = <String>[
      if ((m['membershipPlan'] ?? '').toString().isNotEmpty)
        m['membershipPlan'].toString(),
      if (m['age'] != null && toNum(m['age']) > 0)
        '${toNum(m['age']).toInt()} yrs',
      if ((m['gender'] ?? '').toString().isNotEmpty) m['gender'].toString(),
      if ((m['trainerName'] ?? '').toString().isNotEmpty)
        'Trainer: ${m['trainerName']}',
    ];
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: RC.header,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  (m['name'] ?? '?').toString().trim().isEmpty
                      ? '?'
                      : m['name'].toString().trim()[0].toUpperCase(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 19,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      (m['name'] ?? 'Member').toString(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                    if (bits.isNotEmpty)
                      Text(
                        bits.join(' · '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12.5,
                        ),
                      ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${history.length} ${history.length == 1 ? 'log' : 'logs'}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            key: const ValueKey('progress_configure_profile'),
            onPressed: _openProfile,
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: BorderSide(color: Colors.white.withValues(alpha: 0.6)),
              padding: const EdgeInsets.symmetric(vertical: 11),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: const Icon(Icons.manage_accounts_rounded, size: 19),
            label: const Text(
              'Configure Member Profile',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  /// Opens the selected member's existing Patient Profile.
  void _openProfile() {
    final id = _memberId;
    if (id == null || id.isEmpty) return;
    final nav = ReportsNav.of(context);
    if (nav != null) {
      nav.openMemberProfile(id);
    } else {
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => AdminMembersScreen(openMemberId: id)),
      );
    }
  }

  Widget _summaryCard(Map<String, double> latest, Widget handle) {
    const tiles = [
      ('weight', 'Weight', 'kg', Icons.monitor_weight_outlined, RC.green),
      ('bodyFatPercent', 'Body Fat', '%', Icons.water_drop_outlined, RC.orange),
      (
        'muscleMass',
        'Muscle Mass',
        'kg',
        Icons.fitness_center_rounded,
        RC.green,
      ),
      ('bodyWaterPercent', 'Body Water', '%', Icons.opacity_rounded, RC.blue),
      ('visceralFat', 'Visceral Fat', '', Icons.layers_outlined, RC.orange),
      ('bmr', 'BMR', 'kcal', Icons.local_fire_department_outlined, RC.red),
      ('boneMass', 'Bone Mass', 'kg', Icons.accessibility_new_rounded, RC.teal),
      ('metabolicAge', 'Metabolic Age', 'yrs', Icons.cake_outlined, RC.blue),
    ];
    final present = [
      for (final t in tiles)
        if (latest[t.$1] != null) t,
    ];
    return ReportCard(
      title: 'Health Summary',
      icon: Icons.favorite_rounded,
      dragHandle: handle,
      trailing: const Pill('Latest', color: RC.green),
      child: present.isEmpty
          ? const ReportEmpty(
              message: 'Logs exist but no core metrics were recorded.',
            )
          : KpiGrid(
              children: [
                for (final t in present)
                  KpiTile(
                    key: ValueKey('health_${t.$1}'),
                    icon: t.$4,
                    color: t.$5,
                    value:
                        '${formatMetric(latest[t.$1])}${t.$3.isEmpty ? '' : ' ${t.$3}'}',
                    label: t.$2,
                  ),
              ],
            ),
    );
  }

  Widget _trendCard(List<Map<String, dynamic>> history, Widget handle) {
    final metric = kTrendMetrics.firstWhere((m) => m.key == _metric);
    final points = metricTrend(history, metric.key);
    final colors = {
      'weight': RC.green,
      'bodyFatPercent': RC.orange,
      'muscleMass': RC.teal,
      'bodyWaterPercent': RC.blue,
    };
    return ReportCard(
      title: 'Body Composition Trend',
      icon: Icons.trending_up_rounded,
      dragHandle: handle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ChoiceStrip<String>(
            keyPrefix: 'trend_metric',
            options: [for (final m in kTrendMetrics) (m.key, m.label, null)],
            selected: _metric,
            onSelected: (k) => setState(() => _metric = k),
          ),
          const SizedBox(height: 14),
          if (points.isEmpty)
            ReportEmpty(
              message: 'No ${metric.label.toLowerCase()} values recorded yet.',
            )
          else if (points.length == 1)
            ReportEmpty(
              message:
                  'Only one ${metric.label.toLowerCase()} reading (${formatMetric(points.first.value)} ${metric.unit} on ${points.first.label}). Add another log to see a trend.',
            )
          else
            MetricLineChart(
              key: ValueKey('trend_chart_${metric.key}'),
              points: points,
              unit: metric.unit,
              color: colors[metric.key] ?? RC.green,
            ),
        ],
      ),
    );
  }

  Widget _changesCard(Map<String, dynamic> s, Widget handle) {
    const rows = [
      ('weightChange', 'Weight', 'kg'),
      ('bodyFatChange', 'Body fat', '%'),
      ('muscleMassChange', 'Muscle mass', 'kg'),
      ('waistChange', 'Waist', 'cm'),
      ('hipChange', 'Hip', 'cm'),
      ('chestChange', 'Chest', 'cm'),
      ('thighChange', 'Thigh', 'cm'),
      ('calfChange', 'Calf', 'cm'),
      ('muacChange', 'MUAC', 'cm'),
    ];
    final present = [
      for (final r in rows)
        if (toDoubleOrNull(s[r.$1]) != null) r,
    ];
    return ReportCard(
      title: 'Change Since First Log',
      icon: Icons.compare_arrows_rounded,
      iconColor: RC.blue,
      dragHandle: handle,
      trailing: s['durationDays'] != null
          ? Pill('${toNum(s['durationDays']).toInt()} days', color: RC.blue)
          : null,
      child: present.isEmpty
          ? const ReportEmpty(message: 'Not enough comparable readings yet.')
          : Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final r in present)
                  Builder(
                    builder: (_) {
                      final v = toDoubleOrNull(s[r.$1])!;
                      // Neutral styling: whether a change is good depends on the
                      // member's goal, which we don't infer.
                      final icon = v > 0
                          ? Icons.arrow_upward_rounded
                          : (v < 0
                                ? Icons.arrow_downward_rounded
                                : Icons.remove_rounded);
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: RC.bg,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(icon, size: 16, color: RC.blue),
                            const SizedBox(width: 6),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${v > 0 ? '+' : ''}${formatMetric(v)} ${r.$3}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: RC.text,
                                  ),
                                ),
                                Text(
                                  r.$2,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: RC.muted,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
              ],
            ),
    );
  }
}
