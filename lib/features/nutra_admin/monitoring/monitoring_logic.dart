import 'package:intl/intl.dart';

/// Data mapping for Workout & Activity Monitoring, ported from the web
/// `NutraAdminMonitoring.jsx` so the app shows exactly what the web shows.
///
/// Endpoints (unchanged backend):
///   * `GET /api/nutra/admin/activity-monitoring` -> member list
///     (`memberId`, `name`, `email`, today's `steps` / `workoutMinutes` / ...)
///   * `GET /api/nutra/admin/member-monitoring/:memberId` -> `{ member,
///     summary, workoutHistory[], activityTimeline[] }` for one member.

/// Member id used for the detail request (web `getMemberKey`).
String monitoringMemberKey(Map? m) {
  if (m == null) return '';
  return (m['memberId'] ?? m['_id'] ?? m['id'] ?? '').toString().trim();
}

String monitoringMemberName(Map? m) {
  if (m == null) return 'Member';
  final raw = (m['name'] ?? m['fullName'] ?? '').toString().trim();
  return raw.isEmpty ? 'Member' : raw;
}

String monitoringMemberEmail(Map? m) => (m?['email'] ?? '').toString().trim();

/// JS `Number(x || 0)`: accepts ints, doubles and numeric strings.
num monitoringNumber(dynamic v) {
  if (v is num) return v.isFinite ? v : 0;
  final parsed = num.tryParse((v ?? '').toString().trim());
  return (parsed == null || !parsed.isFinite) ? 0 : parsed;
}

String _plain(num n) =>
    n == n.roundToDouble() ? n.round().toString() : n.toString();

/// Web `formatDate`: `dd/MM/yyyy` in local time, `N/A` when missing.
String formatMonitoringDate(dynamic value) {
  final s = (value ?? '').toString().trim();
  if (s.isEmpty) return 'N/A';
  final parsed = DateTime.tryParse(s);
  if (parsed == null) return 'N/A';
  return DateFormat('dd/MM/yyyy').format(parsed.toLocal());
}

/// Web `formatExerciseDuration`: exercise seconds as `Xm YYs`, otherwise the
/// session's minutes as `N mins`.
String formatExerciseDuration(dynamic seconds, dynamic fallbackMinutes) {
  final total = monitoringNumber(seconds).floor();
  if (total > 0) {
    return '${total ~/ 60}m ${(total % 60).toString().padLeft(2, '0')}s';
  }
  return '${_plain(monitoringNumber(fallbackMinutes))} mins';
}

/// One logged exercise row (Date / Exercise / Duration / Sets / Reps).
class LoggedExercise {
  const LoggedExercise({
    required this.id,
    required this.name,
    required this.duration,
    required this.sets,
    required this.reps,
    required this.date,
  });
  final String id;
  final String name;
  final String duration;
  final int sets;
  final int reps;
  final dynamic date;
}

/// Flattens `workoutHistory[].exercises[]` like the web.
List<LoggedExercise> loggedExercises(Map? monitoring) {
  final history = monitoring?['workoutHistory'];
  if (history is! List) return const [];
  final out = <LoggedExercise>[];
  for (final session in history) {
    if (session is! Map) continue;
    final exercises = session['exercises'];
    if (exercises is! List) continue;
    for (var i = 0; i < exercises.length; i++) {
      final ex = exercises[i];
      if (ex is! Map) continue;
      final name = (ex['name'] ?? '').toString().trim();
      out.add(
        LoggedExercise(
          id: '${session['_id'] ?? session['id'] ?? ''}-$i',
          name: name.isEmpty ? 'Exercise' : name,
          duration: formatExerciseDuration(ex['duration'], session['duration']),
          sets: monitoringNumber(ex['sets']).round(),
          reps: monitoringNumber(ex['reps']).round(),
          date: session['completedAt'] ?? session['createdAt'],
        ),
      );
    }
  }
  return out;
}

/// One daily activity entry.
class ActivityEntry {
  const ActivityEntry({
    required this.id,
    required this.date,
    required this.steps,
    required this.workoutMinutes,
    required this.caloriesBurned,
    required this.dietAdherence,
  });
  final String id;
  final dynamic date;
  final num steps;
  final num workoutMinutes;
  final num caloriesBurned;
  final String dietAdherence;

  String get stepsLabel => NumberFormat.decimalPattern('en_US').format(steps);
  String get workoutLabel => '${_plain(workoutMinutes)} mins';
  String get caloriesLabel => '${_plain(caloriesBurned)} kcal';
}

List<ActivityEntry> activityEntries(Map? monitoring) {
  final raw = monitoring?['activityTimeline'];
  if (raw is! List) return const [];
  final out = <ActivityEntry>[];
  for (var i = 0; i < raw.length; i++) {
    final e = raw[i];
    if (e is! Map) continue;
    final diet = (e['dietAdherence'] ?? '').toString().trim();
    out.add(
      ActivityEntry(
        id: (e['id'] ?? e['_id'] ?? '$i').toString(),
        date: e['date'],
        steps: monitoringNumber(e['steps']),
        workoutMinutes: monitoringNumber(e['workoutMinutes']),
        caloriesBurned: monitoringNumber(e['caloriesBurned']),
        dietAdherence: diet.isEmpty ? 'GOOD' : diet.toUpperCase(),
      ),
    );
  }
  return out;
}

/// True when a detail response belongs to [memberId] (or carries no id).
bool monitoringBelongsTo(Map? monitoring, String memberId) {
  final m = monitoring?['member'];
  if (m is! Map) return true;
  final id = (m['id'] ?? m['_id'] ?? m['memberId'] ?? '').toString().trim();
  return id.isEmpty || id == memberId;
}
