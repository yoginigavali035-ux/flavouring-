import 'package:flutter/material.dart';

import '../ui/admin_ui.dart';
import 'monitoring_logic.dart';

/// Loads one member's monitoring payload (`member`, `summary`,
/// `workoutHistory`, `activityTimeline`); throws on failure.
typedef MemberMonitoringLoader =
    Future<Map<String, dynamic>> Function(String memberId);

/// Selected member's Logged Workouts and Daily Activity
/// (web `NutraAdminMonitoring` detail panel), opened from the Monitoring list.
class MonitoringMemberDetailScreen extends StatefulWidget {
  const MonitoringMemberDetailScreen({
    super.key,
    required this.member,
    required this.load,
    this.initialRequest,
  });

  /// The list row that was tapped (`memberId`, `name`, `email`).
  final Map<String, dynamic> member;
  final MemberMonitoringLoader load;

  /// A request already started by the list screen, reused to avoid a refetch.
  final Future<Map<String, dynamic>>? initialRequest;

  @override
  State<MonitoringMemberDetailScreen> createState() =>
      _MonitoringMemberDetailScreenState();
}

class _MonitoringMemberDetailScreenState
    extends State<MonitoringMemberDetailScreen> {
  static const Color _green = AdminTokens.olive;
  static const Color _soft = AdminTokens.oliveSoft;
  static const Color _border = AdminTokens.border;
  static const Color _bg = AdminTokens.background;
  static const Color _ink = AdminTokens.text;
  static const Color _sub = AdminTokens.sub;
  static const Color _blue = Color(0xFF1D5FA8);
  static const Color _red = Color(0xFFB42318);
  static const Color _orange = Color(0xFFB45309);
  static const Color _orangeSoft = Color(0xFFFDF1E1);

  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;
  int _tab = 0; // 0 = Logged Workouts, 1 = Daily Activity
  int _request = 0;

  String get _memberId => monitoringMemberKey(widget.member);

  @override
  void initState() {
    super.initState();
    _load(widget.initialRequest);
  }

  Future<void> _load([Future<Map<String, dynamic>>? pending]) async {
    final id = _memberId;
    final req = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    if (id.isEmpty) {
      setState(() {
        _loading = false;
        _error = 'This member has no ID, so their records cannot be loaded.';
      });
      return;
    }
    try {
      final data = await (pending ?? widget.load(id));
      if (!mounted || req != _request) return;
      if (!monitoringBelongsTo(data, id)) {
        throw StateError('Received records for a different member.');
      }
      setState(() {
        _data = data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || req != _request) return;
      setState(() {
        _loading = false;
        _error = _message(e);
      });
    }
  }

  String _message(Object e) {
    final text = e
        .toString()
        .replaceFirst(RegExp(r'^(Exception|Bad state|StateError): '), '')
        .trim();
    if (text.isEmpty || text.length > 160 || text.contains('DioException')) {
      return 'Failed to load member monitoring details.';
    }
    return text;
  }

  @override
  Widget build(BuildContext context) {
    final member = _data?['member'] is Map
        ? Map<String, dynamic>.from(_data!['member'] as Map)
        : widget.member;
    final name = monitoringMemberName(member) == 'Member'
        ? monitoringMemberName(widget.member)
        : monitoringMemberName(member);
    final emailFromData = monitoringMemberEmail(member);
    final email = emailFromData.isNotEmpty
        ? emailFromData
        : monitoringMemberEmail(widget.member);

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: AdminTokens.headerStart,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Monitoring',
          style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            key: const ValueKey('monitoring_detail_refresh'),
            tooltip: 'Refresh member monitoring',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loading ? null : () => _load(),
          ),
        ],
      ),
      body: RefreshIndicator(
        color: _green,
        onRefresh: () => _load(),
        child: ListView(
          key: const ValueKey('monitoring_detail_list'),
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            _memberHeader(name, email),
            const SizedBox(height: 16),
            _tabs(),
            const SizedBox(height: 16),
            if (_loading)
              const Padding(
                key: ValueKey('monitoring_detail_loading'),
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: CircularProgressIndicator(color: _green)),
              )
            else if (_error != null)
              _errorCard(_error!)
            else if (_tab == 0)
              _workoutsSection(loggedExercises(_data))
            else
              _activitySection(activityEntries(_data)),
          ],
        ),
      ),
    );
  }

  Widget _memberHeader(String name, String email) => Row(
    key: const ValueKey('monitoring_detail_member'),
    children: [
      CircleAvatar(
        radius: 28,
        backgroundColor: _soft,
        child: Text(
          name.characters.first.toUpperCase(),
          style: const TextStyle(
            color: _green,
            fontWeight: FontWeight.w800,
            fontSize: 22,
          ),
        ),
      ),
      const SizedBox(width: 14),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              name,
              key: const ValueKey('monitoring_detail_name'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: _ink,
              ),
            ),
            if (email.isNotEmpty)
              Text(
                email,
                key: const ValueKey('monitoring_detail_email'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, color: _sub),
              ),
          ],
        ),
      ),
    ],
  );

  Widget _tabs() => Row(
    children: [
      Expanded(
        child: _tabButton(0, 'Logged Workouts', Icons.fitness_center_rounded),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: _tabButton(1, 'Daily Activity', Icons.monitor_heart_outlined),
      ),
    ],
  );

  Widget _tabButton(int index, String label, IconData icon) {
    final selected = _tab == index;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? _green : Colors.white,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          key: ValueKey('monitoring_tab_$index'),
          borderRadius: BorderRadius.circular(12),
          onTap: () => setState(() => _tab = index),
          child: Container(
            constraints: const BoxConstraints(minHeight: 46),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: selected ? _green : _border),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 17, color: selected ? Colors.white : _green),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: selected ? Colors.white : _ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _sectionCard({
    required Key key,
    required IconData icon,
    required String title,
    required String badge,
    required Key badgeKey,
    required List<Widget> children,
  }) => Container(
    key: key,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(AdminTokens.radius),
      border: Border.all(color: _border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: _green, size: 20),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: _ink,
                    ),
                  ),
                ),
              ],
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF2F5),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                badge,
                key: badgeKey,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: _sub,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ...children,
      ],
    ),
  );

  Widget _workoutsSection(List<LoggedExercise> items) => _sectionCard(
    key: const ValueKey('monitoring_workouts_section'),
    icon: Icons.fitness_center_rounded,
    title: 'Logged Workout Exercises',
    badge:
        '${items.length} ${items.length == 1 ? 'Exercise' : 'Exercises'} Recorded',
    badgeKey: const ValueKey('monitoring_workouts_count'),
    children: items.isEmpty
        ? [
            _empty(
              const ValueKey('monitoring_workouts_empty'),
              Icons.fitness_center_outlined,
              'No workout logs found for this member.',
            ),
          ]
        : [for (final e in items) _workoutCard(e)],
  );

  Widget _workoutCard(LoggedExercise e) => Container(
    key: ValueKey('monitoring_workout_${e.id}'),
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: _border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _dateRow(e.date),
        const SizedBox(height: 6),
        Wrap(
          spacing: 10,
          runSpacing: 4,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              e.name,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: _ink,
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.schedule_rounded, size: 17, color: _green),
                const SizedBox(width: 5),
                Text(
                  e.duration,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: _green,
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            _chip(
              Icons.layers_rounded,
              e.sets > 0 ? '${e.sets} sets' : '- sets',
              _green,
              _soft,
            ),
            _chip(
              Icons.autorenew_rounded,
              e.reps > 0 ? '${e.reps} reps' : '- reps',
              _orange,
              _orangeSoft,
            ),
          ],
        ),
      ],
    ),
  );

  Widget _chip(IconData icon, String label, Color fg, Color bg) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: fg),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: fg,
          ),
        ),
      ],
    ),
  );

  Widget _dateRow(dynamic date) => Row(
    children: [
      const Icon(Icons.calendar_today_outlined, size: 15, color: _sub),
      const SizedBox(width: 6),
      Flexible(
        child: Text(
          formatMonitoringDate(date),
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: _sub,
          ),
        ),
      ),
    ],
  );

  Widget _activitySection(List<ActivityEntry> items) => _sectionCard(
    key: const ValueKey('monitoring_activity_section'),
    icon: Icons.monitor_heart_outlined,
    title: 'Daily Activity Timeline',
    badge:
        '${items.length} ${items.length == 1 ? 'Entry' : 'Entries'} Recorded',
    badgeKey: const ValueKey('monitoring_activity_count'),
    children: items.isEmpty
        ? [
            _empty(
              const ValueKey('monitoring_activity_empty'),
              Icons.directions_run_outlined,
              'No daily activity entries found.',
            ),
          ]
        : [for (final e in items) _activityCard(e)],
  );

  Widget _activityCard(ActivityEntry e) {
    final metrics = <Widget>[
      _metric(
        Icons.directions_walk_rounded,
        _green,
        e.stepsLabel,
        'Steps',
        null,
      ),
      _metric(Icons.schedule_rounded, _blue, e.workoutLabel, 'Workout', null),
      _metric(
        Icons.local_fire_department_outlined,
        _red,
        e.caloriesLabel,
        'Calories',
        null,
      ),
      _metric(Icons.restaurant_rounded, _green, e.dietAdherence, 'Diet', _soft),
    ];
    return Container(
      key: ValueKey('monitoring_activity_${e.id}'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _dateRow(e.date),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, c) {
              // Four across when there is room; 2 x 2 on narrow screens or
              // with large text, so values are never clipped.
              final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
              final perRow = c.maxWidth / 4 >= 72 * scale ? 4 : 2;
              final rows = <Widget>[];
              for (var i = 0; i < metrics.length; i += perRow) {
                rows.add(
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final m in metrics.sublist(i, i + perRow))
                          Expanded(child: m),
                      ],
                    ),
                  ),
                );
              }
              return ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  color: const Color(0xFFF4F6F3),
                  child: Column(children: rows),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _metric(
    IconData icon,
    Color color,
    String value,
    String label,
    Color? bg,
  ) => Container(
    color: bg,
    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(height: 4),
        Text(
          value,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w800,
            color: color == _green || color == _blue ? _ink : color,
          ),
        ),
        Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12, color: _sub),
        ),
      ],
    ),
  );

  Widget _empty(Key key, IconData icon, String message) => Container(
    key: key,
    width: double.infinity,
    padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
    decoration: BoxDecoration(
      color: _bg,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: _border),
    ),
    child: Column(
      children: [
        Icon(icon, size: 34, color: _sub),
        const SizedBox(height: 8),
        Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: _sub,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );

  Widget _errorCard(String message) => Container(
    key: const ValueKey('monitoring_detail_error'),
    width: double.infinity,
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: AdminTokens.errorSoft,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: const Color(0xFFF3C7C2)),
    ),
    child: Column(
      children: [
        const Icon(
          Icons.error_outline_rounded,
          color: AdminTokens.error,
          size: 30,
        ),
        const SizedBox(height: 8),
        Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: AdminTokens.error,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          key: const ValueKey('monitoring_detail_retry'),
          onPressed: () => _load(),
          style: FilledButton.styleFrom(backgroundColor: _green),
          icon: const Icon(Icons.refresh_rounded, size: 18),
          label: const Text('Retry'),
        ),
      ],
    ),
  );
}
