import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../../core/constants/api_constants.dart';

class GymClass {
  final String id;
  final String className;
  final String trainerName;
  final String description;
  final int totalCapacity;
  final int enrolledMembersCount;
  final List<String> scheduleDays;
  final String startTime;
  final String endTime;
  final int duration;
  final String location;
  final String difficulty;
  final String focusArea;
  final String equipment;
  final double rating;
  final int reviews;
  final String imageUrl;
  final DateTime? specificDate;

  GymClass({
    required this.id,
    required this.className,
    required this.trainerName,
    required this.description,
    required this.totalCapacity,
    required this.enrolledMembersCount,
    required this.scheduleDays,
    required this.startTime,
    required this.endTime,
    required this.duration,
    required this.location,
    required this.difficulty,
    required this.focusArea,
    required this.equipment,
    required this.rating,
    required this.reviews,
    this.imageUrl = '',
    this.specificDate,
  });

  static String _resolveUrl(dynamic raw) {
    if (raw == null) return '';
    final str = raw.toString().trim();
    if (str.isEmpty || str.toLowerCase() == 'null') return '';
    if (str.startsWith('http://') ||
        str.startsWith('https://') ||
        str.startsWith('data:')) {
      return str;
    }
    final base = ApiConstants.imageBaseUrl.replaceAll(RegExp(r'/+$'), '');
    final cleaned = str.replaceAll(RegExp(r'^/+'), '');
    return '$base/$cleaned';
  }

  factory GymClass.fromJson(Map<String, dynamic> json) {
    final sched = json['schedule'] is Map
        ? Map<String, dynamic>.from(json['schedule'] as Map)
        : <String, dynamic>{};

    // Extract days
    List<String> rawDays = [];
    if (sched['days'] is List) {
      rawDays = (sched['days'] as List).map((e) => e.toString().trim()).toList();
    } else if (sched['days'] is String && sched['days'].toString().trim().isNotEmpty) {
      rawDays = [sched['days'].toString().trim()];
    } else if (json['days'] is List) {
      rawDays = (json['days'] as List).map((e) => e.toString().trim()).toList();
    }

    int enrolledCount = 0;
    if (json['enrolledMembers'] is List) {
      enrolledCount = (json['enrolledMembers'] as List).length;
    } else if (json['enrolledMembers'] != null) {
      enrolledCount = int.tryParse(json['enrolledMembers'].toString()) ?? 0;
    } else if (json['membersList'] is List) {
      enrolledCount = (json['membersList'] as List).length;
    }

    DateTime? specDate;
    final rawDate = json['date'] ?? json['sessionDate'] ?? sched['date'];
    if (rawDate != null && rawDate.toString().trim().isNotEmpty) {
      specDate = DateTime.tryParse(rawDate.toString().trim())?.toLocal();
    }

    final resolvedImg = _resolveUrl(
      json['imageUrl'] ??
          json['photoUrl'] ??
          json['image'] ??
          json['photo'] ??
          json['thumbnail'],
    );

    return GymClass(
      id: json['_id']?.toString() ?? json['id']?.toString() ?? '',
      className: json['className']?.toString() ??
          json['name']?.toString() ??
          'Fitness Class',
      trainerName: json['trainerName']?.toString() ??
          json['trainer']?.toString() ??
          'Expert Trainer',
      description: json['description']?.toString() ??
          'A comprehensive fitness session designed for all levels.',
      totalCapacity: int.tryParse(json['totalCapacity']?.toString() ?? '20') ?? 20,
      enrolledMembersCount: enrolledCount,
      scheduleDays: rawDays,
      startTime: sched['startTime']?.toString() ??
          json['startTime']?.toString() ??
          '08:00 AM',
      endTime: sched['endTime']?.toString() ??
          json['endTime']?.toString() ??
          '09:00 AM',
      duration: int.tryParse(sched['duration']?.toString() ?? '60') ?? 60,
      location: json['location']?.toString() ?? 'Main Studio',
      difficulty: json['difficulty']?.toString() ?? 'Medium',
      focusArea: json['focusArea']?.toString() ?? 'Full Body',
      equipment: json['equipment']?.toString() ?? 'Yoga Mat / Standard',
      rating: double.tryParse(json['rating']?.toString() ?? '4.8') ?? 4.8,
      reviews: int.tryParse(json['reviews']?.toString() ?? '12') ?? 12,
      imageUrl: resolvedImg,
      specificDate: specDate,
    );
  }

  GymClass copyWith({
    int? enrolledMembersCount,
  }) {
    return GymClass(
      id: id,
      className: className,
      trainerName: trainerName,
      description: description,
      totalCapacity: totalCapacity,
      enrolledMembersCount: enrolledMembersCount ?? this.enrolledMembersCount,
      scheduleDays: scheduleDays,
      startTime: startTime,
      endTime: endTime,
      duration: duration,
      location: location,
      difficulty: difficulty,
      focusArea: focusArea,
      equipment: equipment,
      rating: rating,
      reviews: reviews,
      imageUrl: imageUrl,
      specificDate: specificDate,
    );
  }

  bool get isFull => enrolledMembersCount >= totalCapacity;

  String get iconEmoji {
    switch (className) {
      case 'Yoga':
        return '🧘';
      case 'Zumba':
        return '💃';
      case 'CrossFit':
        return '🏋️';
      case 'Pilates':
        return '🧖';
      case 'Boxing':
        return '🥊';
      case 'HIIT':
        return '⚡';
      case 'Spinning':
        return '🚴';
      case 'Dance':
        return '🎭';
      case 'Strength Training':
        return '💪';
      case 'Cardio':
        return '🏃';
      default:
        return '🎓';
    }
  }

  List<Color> get gradientColors {
    switch (className) {
      case 'Yoga':
        return const [Color(0xFF8B5CF6), Color(0xFFEC4899)];
      case 'Zumba':
        return const [Color(0xFFEC4899), Color(0xFFF43F5E)];
      case 'CrossFit':
        return const [Color(0xFFF97316), Color(0xFFEF4444)];
      case 'Pilates':
        return const [Color(0xFF10B981), Color(BrandHex.staffBright)];
      case 'Boxing':
        return const [Color(0xFFDC2626), Color(0xFFEA580C)];
      case 'HIIT':
        return const [Color(0xFFF97316), Color(0xFFEF4444)];
      case 'Spinning':
        return const [Color(0xFFEAB308), Color(0xFFF97316)];
      case 'Dance':
        return const [Color(0xFFEC4899), Color(0xFFF43F5E)];
      case 'Strength Training':
        return const [Color(0xFF3B82F6), Color(0xFF06B6D4)];
      case 'Cardio':
        return const [Color(0xFF6366F1), Color(0xFF3B82F6)];
      default:
        return const [Color(BrandHex.primary), Color(0xFF166534)];
    }
  }

  static const Map<String, String> _shortToLongDay = {
    'Mon': 'Monday',
    'Tue': 'Tuesday',
    'Wed': 'Wednesday',
    'Thu': 'Thursday',
    'Fri': 'Friday',
    'Sat': 'Saturday',
    'Sun': 'Sunday',
  };

  static const Map<String, int> _dayIndex = {
    'Sun': 0,
    'Mon': 1,
    'Tue': 2,
    'Wed': 3,
    'Thu': 4,
    'Fri': 5,
    'Sat': 6,
    'Sunday': 0,
    'Monday': 1,
    'Tuesday': 2,
    'Wednesday': 3,
    'Thursday': 4,
    'Friday': 5,
    'Saturday': 6,
  };

  static const Map<String, int> _isoDayIndex = {
    'Mon': 1,
    'Tue': 2,
    'Wed': 3,
    'Thu': 4,
    'Fri': 5,
    'Sat': 6,
    'Sun': 7,
    'Monday': 1,
    'Tuesday': 2,
    'Wednesday': 3,
    'Thursday': 4,
    'Friday': 5,
    'Saturday': 6,
    'Sunday': 7,
  };

  bool isScheduledForDay(String fullDayName) {
    final target = fullDayName.toLowerCase().trim();
    for (final d in scheduleDays) {
      final cleaned = d.toLowerCase().trim();
      if (cleaned == 'daily' || cleaned == 'all' || cleaned == 'every day') {
        return true;
      }
      final expanded = (_shortToLongDay[d] ?? d).toLowerCase().trim();
      if (expanded == target || target.startsWith(cleaned)) {
        return true;
      }
    }
    if (specificDate != null) {
      final specName = DateFormat('EEEE').format(specificDate!).toLowerCase();
      return specName == target;
    }
    return false;
  }

  bool isScheduledOnDate(DateTime date) {
    if (specificDate != null) {
      return specificDate!.year == date.year &&
          specificDate!.month == date.month &&
          specificDate!.day == date.day;
    }
    final dayName = DateFormat('EEEE').format(date);
    return isScheduledForDay(dayName);
  }

  List<int> get dayIndices {
    if (scheduleDays.any((d) => d.toLowerCase() == 'daily')) {
      return [0, 1, 2, 3, 4, 5, 6];
    }
    final List<int> indices = [];
    for (final d in scheduleDays) {
      if (_dayIndex.containsKey(d)) {
        indices.add(_dayIndex[d]!);
      } else if (_shortToLongDay.containsKey(d)) {
        final longDay = _shortToLongDay[d]!;
        if (_dayIndex.containsKey(longDay)) {
          indices.add(_dayIndex[longDay]!);
        }
      }
    }
    return indices;
  }

  List<int> get isoDayIndices {
    if (scheduleDays.any((d) => d.toLowerCase() == 'daily')) {
      return [1, 2, 3, 4, 5, 6, 7];
    }
    final List<int> indices = [];
    for (final d in scheduleDays) {
      final key = d.trim();
      if (_isoDayIndex.containsKey(key)) {
        indices.add(_isoDayIndex[key]!);
      } else {
        for (final entry in _isoDayIndex.entries) {
          if (entry.key.toLowerCase() == key.toLowerCase()) {
            indices.add(entry.value);
            break;
          }
        }
      }
    }
    return indices;
  }

  bool isScheduledTodayFrom(DateTime now) => isScheduledOnDate(now);

  bool isUpcomingThisWeekFrom(DateTime now) {
    if (isScheduledTodayFrom(now)) return false;
    if (specificDate != null) {
      final todayStart = DateTime(now.year, now.month, now.day);
      final specStart =
          DateTime(specificDate!.year, specificDate!.month, specificDate!.day);
      return specStart.isAfter(todayStart);
    }
    final int isoToday = now.weekday; // 1=Mon .. 7=Sun
    return isoDayIndices.any((i) => i > isoToday);
  }

  bool isPastThisWeekFrom(DateTime now) {
    if (isScheduledTodayFrom(now) || isUpcomingThisWeekFrom(now)) return false;
    if (specificDate != null) {
      final todayStart = DateTime(now.year, now.month, now.day);
      final specStart =
          DateTime(specificDate!.year, specificDate!.month, specificDate!.day);
      return specStart.isBefore(todayStart);
    }
    final int isoToday = now.weekday;
    return isoDayIndices.any((i) => i < isoToday);
  }

  bool isScheduledToday() => isScheduledTodayFrom(DateTime.now());
  bool isUpcomingThisWeek() => isUpcomingThisWeekFrom(DateTime.now());
  bool isPastThisWeek() => isPastThisWeekFrom(DateTime.now());

  /// Returns the soonest occurrence on or after [fromDate] (within 14 days).
  DateTime? nextOccurrenceFrom(DateTime fromDate, {bool includeToday = true}) {
    final start = DateTime(fromDate.year, fromDate.month, fromDate.day);
    if (specificDate != null) {
      final spec =
          DateTime(specificDate!.year, specificDate!.month, specificDate!.day);
      if (includeToday ? !spec.isBefore(start) : spec.isAfter(start)) {
        return spec;
      }
      return null;
    }
    final int startOffset = includeToday ? 0 : 1;
    for (int offset = startOffset; offset <= 14; offset++) {
      final candidate = start.add(Duration(days: offset));
      if (isScheduledOnDate(candidate)) return candidate;
    }
    return null;
  }

  String formatDateLabelFrom(DateTime now) {
    final next = nextOccurrenceFrom(now, includeToday: true);
    if (next != null) {
      return DateFormat('EEE, d MMM').format(next);
    }
    return daysFormatted;
  }

  String get daysFormatted {
    if (scheduleDays.any((d) => d.toLowerCase() == 'daily')) return 'Daily';
    if (scheduleDays.isEmpty && specificDate != null) {
      return DateFormat('EEE, d MMM').format(specificDate!);
    }
    return scheduleDays.map((d) => _shortToLongDay[d] ?? d).join(', ');
  }
}
