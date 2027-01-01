import 'package:intl/intl.dart';

enum CalendarKind { session, appointment }

/// Colour bucket for dots, bars and pills.
enum CalendarCategory { session, appointment, completed, cancelled }

/// One scheduled item from `/admin/sessions` or `/provider/appointments`.
/// Both endpoints return the same shape (id, title, type, trainer, member,
/// startTime, endTime, status, notes).
class CalendarEvent {
  const CalendarEvent({
    required this.id,
    required this.kind,
    required this.title,
    required this.start,
    this.end,
    this.member = '',
    this.trainer = '',
    this.status = '',
    this.notes = '',
    this.type = '',
  });

  final String id;
  final CalendarKind kind;
  final String title;
  final DateTime start;
  final DateTime? end;
  final String member, trainer, status, notes, type;

  bool get isSession => kind == CalendarKind.session;

  /// Member names, split from the backend's comma-joined string.
  List<String> get members => member
      .split(',')
      .map((m) => m.trim())
      .where((m) => m.isNotEmpty && m != 'Global')
      .toList();

  /// Parses an API record. Returns null when it has no start time yet
  /// (e.g. an appointment request that has not been scheduled).
  static CalendarEvent? fromJson(Map<String, dynamic> j, CalendarKind kind) {
    final start = _parse(j['startTime'] ?? j['scheduledAt'] ?? j['date']);
    if (start == null) return null;
    final title = (j['title'] ?? '').toString().trim();
    return CalendarEvent(
      id: (j['id'] ?? j['_id'] ?? '').toString(),
      kind: kind,
      title: title.isEmpty
          ? (kind == CalendarKind.session ? 'Session' : 'Appointment')
          : title,
      start: start,
      end: _parse(j['endTime']),
      member: (j['member'] ?? '').toString().trim(),
      trainer: (j['trainer'] ?? '').toString().trim(),
      status: (j['status'] ?? '').toString().trim().toUpperCase(),
      notes: (j['notes'] ?? '').toString().trim(),
      type: (j['type'] ?? '').toString().trim(),
    );
  }

  static DateTime? _parse(dynamic v) {
    if (v == null) return null;
    final d = DateTime.tryParse(v.toString().trim());
    return d?.toLocal();
  }
}

const _cancelled = {'CANCELLED', 'REJECTED', 'NO_SHOW', 'EXPIRED'};
const _pending = {'REQUESTED', 'PENDING', 'REQUEST_SENT'};

/// Same rule as the Sessions tab: past end time → completed, unless it was
/// cancelled / no-show.
String effectiveStatus(CalendarEvent e, DateTime now) {
  if (_cancelled.contains(e.status)) return e.status;
  if (e.status == 'COMPLETED') return 'COMPLETED';
  final end = e.end ?? e.start;
  if (end.isBefore(now)) return 'COMPLETED';
  return e.status;
}

CalendarCategory categoryOf(CalendarEvent e, DateTime now) {
  final s = effectiveStatus(e, now);
  if (_cancelled.contains(s)) return CalendarCategory.cancelled;
  if (s == 'COMPLETED') return CalendarCategory.completed;
  return e.isSession ? CalendarCategory.session : CalendarCategory.appointment;
}

/// Short, human status label.
String statusLabel(CalendarEvent e, DateTime now) {
  final s = effectiveStatus(e, now);
  if (s == 'COMPLETED') return 'Completed';
  if (s == 'NO_SHOW') return 'No-show';
  if (s == 'REJECTED') return 'Rejected';
  if (s == 'EXPIRED') return 'Expired';
  if (_cancelled.contains(s)) return 'Cancelled';
  if (_pending.contains(s)) return 'Pending';
  if (s == 'ACTIVE' && !e.start.isAfter(now.add(const Duration(minutes: 15)))) {
    return 'Live';
  }
  return 'Upcoming';
}

DateTime dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);
bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Sunday that starts the week containing [d].
DateTime weekStart(DateTime d) {
  final day = dayOnly(d);
  return day.subtract(Duration(days: day.weekday % 7));
}

List<DateTime> weekDays(DateTime d) {
  final s = weekStart(d);
  return [for (var i = 0; i < 7; i++) DateTime(s.year, s.month, s.day + i)];
}

/// Full weeks (Sun–Sat) covering [month]; 4–6 rows.
List<DateTime> monthGrid(DateTime month) {
  final first = DateTime(month.year, month.month, 1);
  final last = DateTime(month.year, month.month + 1, 0);
  final start = weekStart(first);
  final end = weekStart(last).add(const Duration(days: 6));
  final days = <DateTime>[];
  for (
    var d = start;
    !d.isAfter(end);
    d = DateTime(d.year, d.month, d.day + 1)
  ) {
    days.add(d);
  }
  return days;
}

/// Events starting on [day], earliest first.
List<CalendarEvent> eventsOn(List<CalendarEvent> events, DateTime day) =>
    events.where((e) => sameDay(e.start, day)).toList()
      ..sort((a, b) => a.start.compareTo(b.start));

/// Merges both feeds, dropping duplicates by kind + id.
List<CalendarEvent> mergeEvents(
  List<CalendarEvent> sessions,
  List<CalendarEvent> appointments,
) {
  final seen = <String>{};
  final out = <CalendarEvent>[];
  for (final e in [...sessions, ...appointments]) {
    final key = e.id.isEmpty ? '${e.kind}-${e.start}-${e.title}' : e.id;
    if (seen.add(key)) out.add(e);
  }
  out.sort((a, b) => a.start.compareTo(b.start));
  return out;
}

String timeRange(CalendarEvent e) {
  final f = DateFormat('hh:mm a');
  final end = e.end;
  return end == null
      ? f.format(e.start)
      : '${f.format(e.start)} – ${f.format(end)}';
}

enum CalendarView { month, week, day }

/// Header title for the current period.
String periodTitle(CalendarView view, DateTime focus) {
  switch (view) {
    case CalendarView.month:
      return DateFormat('MMMM yyyy').format(focus);
    case CalendarView.week:
      final days = weekDays(focus);
      final a = days.first, b = days.last;
      if (a.year != b.year) {
        return '${DateFormat('d MMM yyyy').format(a)} – ${DateFormat('d MMM yyyy').format(b)}';
      }
      return '${DateFormat('d MMM').format(a)} – ${DateFormat('d MMM yyyy').format(b)}';
    case CalendarView.day:
      return DateFormat('EEE, d MMM yyyy').format(focus);
  }
}

/// Moves [focus] one period back (-1) or forward (+1). Month steps keep the
/// day when possible (31 Jan → 28 Feb).
DateTime shiftPeriod(CalendarView view, DateTime focus, int dir) {
  switch (view) {
    case CalendarView.month:
      final target = DateTime(focus.year, focus.month + dir, 1);
      final lastDay = DateTime(target.year, target.month + 1, 0).day;
      return DateTime(target.year, target.month, focus.day.clamp(1, lastDay));
    case CalendarView.week:
      return DateTime(focus.year, focus.month, focus.day + 7 * dir);
    case CalendarView.day:
      return DateTime(focus.year, focus.month, focus.day + dir);
  }
}
