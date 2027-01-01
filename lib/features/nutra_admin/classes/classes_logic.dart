import 'package:flutter/material.dart';

/// Class types offered in the Class Name dropdown (unchanged from before).
const List<String> kClassOptions = [
  'Yoga',
  'Zumba',
  'CrossFit',
  'Pilates',
  'Boxing',
  'HIIT',
  'Spinning',
  'Dance',
  'Strength Training',
  'Cardio',
];

const List<String> kWeekDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const String kDaily = 'Daily';

/// Parses "6:00 AM", "06:00 pm" or "18:30".
TimeOfDay? parseClassTime(String? raw) {
  final s = (raw ?? '').trim().toUpperCase();
  if (s.isEmpty) return null;
  final m = RegExp(r'^(\d{1,2}):(\d{2})\s*(AM|PM)?$').firstMatch(s);
  if (m == null) return null;
  var h = int.parse(m.group(1)!);
  final min = int.parse(m.group(2)!);
  final p = m.group(3);
  if (min > 59) return null;
  if (p != null) {
    if (h < 1 || h > 12) return null;
    if (p == 'AM' && h == 12) h = 0;
    if (p == 'PM' && h != 12) h += 12;
  } else if (h > 23) {
    return null;
  }
  return TimeOfDay(hour: h, minute: min);
}

/// Backend format, e.g. "6:00 AM".
String formatClassTime(TimeOfDay t) {
  final h = t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod;
  final m = t.minute.toString().padLeft(2, '0');
  return '$h:$m ${t.period == DayPeriod.am ? 'AM' : 'PM'}';
}

/// Minutes from [start] to [end]; null when end is not after start.
int? durationMinutes(TimeOfDay? start, TimeOfDay? end) {
  if (start == null || end == null) return null;
  final d = (end.hour * 60 + end.minute) - (start.hour * 60 + start.minute);
  return d > 0 ? d : null;
}

/// Toggles a day chip. "Daily" is exclusive; picking all seven days
/// collapses to "Daily".
List<String> toggleDay(List<String> current, String day) {
  if (day == kDaily) {
    return current.contains(kDaily) ? <String>[] : <String>[kDaily];
  }
  final out = current.where((d) => d != kDaily).toList();
  out.contains(day) ? out.remove(day) : out.add(day);
  if (out.length == kWeekDays.length) return <String>[kDaily];
  out.sort((a, b) => kWeekDays.indexOf(a).compareTo(kWeekDays.indexOf(b)));
  return out;
}

/// Field errors for the class form (empty map = valid).
Map<String, String> validateClassForm({
  required String className,
  required String trainerName,
  required String startTime,
  required String endTime,
  required String duration,
  required List<String> days,
  required String capacity,
  int enrolled = 0,
}) {
  final e = <String, String>{};
  if (className.trim().isEmpty) e['className'] = 'Select a class';
  if (trainerName.trim().isEmpty) e['trainer'] = 'Select a trainer';
  final s = parseClassTime(startTime);
  final en = parseClassTime(endTime);
  if (s == null) e['start'] = 'Pick a start time';
  if (en == null) e['end'] = 'Pick an end time';
  if (s != null && en != null && durationMinutes(s, en) == null) {
    e['end'] = 'End time must be after start time';
  }
  final d = int.tryParse(duration.trim());
  if (d == null || d < 1 || d > 600) e['duration'] = 'Enter 1–600 minutes';
  if (days.isEmpty) e['days'] = 'Select at least one day';
  final c = int.tryParse(capacity.trim());
  if (c == null || c < 1) {
    e['capacity'] = 'Enter a capacity of at least 1';
  } else if (c > 1000) {
    e['capacity'] = 'Capacity looks too large';
  } else if (c < enrolled) {
    e['capacity'] = '$enrolled members are already enrolled';
  }
  return e;
}

String daysLabel(List<String> days) =>
    days.contains(kDaily) ? 'Daily' : (days.isEmpty ? '—' : days.join(', '));

List<String> classDays(Map c) =>
    ((c['schedule'] is Map ? c['schedule']['days'] : null) as List? ?? const [])
        .map((e) => e.toString())
        .toList();

int asInt(dynamic v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
