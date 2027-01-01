// Domain models and summary calculations for Admin Activity Log & Water Intakes.

const double kWaterGlassLiters = 0.25;

class ActivityMemberRecord {
  const ActivityMemberRecord({
    required this.memberId,
    required this.name,
    required this.email,
    required this.phone,
    required this.steps,
    required this.workoutMinutes,
    required this.caloriesBurned,
    this.profileImage,
    this.lastUpdate,
  });

  final String memberId;
  final String name;
  final String email;
  final String phone;
  final int steps;
  final int workoutMinutes;
  final int caloriesBurned;
  final String? profileImage;
  final DateTime? lastUpdate;

  String get initial => name.trim().isNotEmpty ? name.trim()[0].toUpperCase() : 'M';

  bool get hasActivityToday =>
      steps > 0 || workoutMinutes > 0 || caloriesBurned > 0;

  bool matchesQuery(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return name.toLowerCase().contains(q) ||
        email.toLowerCase().contains(q) ||
        phone.toLowerCase().contains(q);
  }

  factory ActivityMemberRecord.fromJson(Map<String, dynamic> json) {
    final rawName = (json['name'] ?? json['fullName'] ?? 'Member').toString().trim();
    final rawImage = (json['profilePicture'] ?? json['avatar'] ?? json['image'] ?? '')
        .toString()
        .trim();
    return ActivityMemberRecord(
      memberId: (json['memberId'] ?? json['_id'] ?? json['id'] ?? '').toString().trim(),
      name: rawName.isEmpty ? 'Member' : rawName,
      email: (json['email'] ?? '').toString().trim(),
      phone: (json['phone'] ?? json['phoneNumber'] ?? json['mobileNumber'] ?? '')
          .toString()
          .trim(),
      steps: _toInt(json['steps']),
      workoutMinutes: _toInt(json['workoutMinutes']),
      caloriesBurned: _toInt(json['caloriesBurned']),
      profileImage: rawImage.isEmpty ? null : rawImage,
      lastUpdate: _parseDate(json['lastUpdate']),
    );
  }
}

class ActivityTodaySummary {
  const ActivityTodaySummary({
    required this.totalSteps,
    required this.totalWorkoutMinutes,
    required this.totalCaloriesBurned,
  });

  final int totalSteps;
  final int totalWorkoutMinutes;
  final int totalCaloriesBurned;
}

class WaterMemberRecord {
  const WaterMemberRecord({
    required this.memberId,
    required this.name,
    required this.email,
    required this.phone,
    required this.todayGlasses,
    required this.targetGlasses,
    required this.weekGlasses,
    required this.progressPercent,
    this.profileImage,
    this.lastUpdate,
  });

  final String memberId;
  final String name;
  final String email;
  final String phone;
  final double todayGlasses;
  final double targetGlasses;
  final double weekGlasses;
  final int progressPercent;
  final String? profileImage;
  final DateTime? lastUpdate;

  String get initial => name.trim().isNotEmpty ? name.trim()[0].toUpperCase() : 'M';

  double get todayLiters => todayGlasses * kWaterGlassLiters;
  double get targetLiters => targetGlasses * kWaterGlassLiters;
  double get weekLiters => weekGlasses * kWaterGlassLiters;

  bool get reachedTarget => progressPercent >= 100;

  bool matchesQuery(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return name.toLowerCase().contains(q) ||
        email.toLowerCase().contains(q) ||
        phone.toLowerCase().contains(q);
  }

  factory WaterMemberRecord.fromJson(Map<String, dynamic> json) {
    final rawName = (json['name'] ?? json['fullName'] ?? 'Member').toString().trim();
    final rawImage = (json['profilePicture'] ?? json['avatar'] ?? json['image'] ?? '')
        .toString()
        .trim();
    final todayG = _toDouble(json['todayGlasses']);
    final targetG = _toDouble(json['targetGlasses'], fallback: 8);
    final resolvedTarget = targetG > 0 ? targetG : 8.0;

    final int computedProgress = resolvedTarget > 0
        ? ((todayG / resolvedTarget) * 100).round().clamp(0, 100)
        : 0;
    final int progress = json['progress'] != null
        ? _toInt(json['progress']).clamp(0, 100)
        : computedProgress;

    return WaterMemberRecord(
      memberId: (json['memberId'] ?? json['_id'] ?? json['id'] ?? '').toString().trim(),
      name: rawName.isEmpty ? 'Member' : rawName,
      email: (json['email'] ?? '').toString().trim(),
      phone: (json['phone'] ?? json['phoneNumber'] ?? json['mobileNumber'] ?? '')
          .toString()
          .trim(),
      todayGlasses: todayG,
      targetGlasses: resolvedTarget,
      weekGlasses: _toDouble(json['weekGlasses']),
      progressPercent: progress,
      profileImage: rawImage.isEmpty ? null : rawImage,
      lastUpdate: _parseDate(json['lastUpdate']),
    );
  }
}

class WaterTodaySummary {
  const WaterTodaySummary({
    required this.totalIntakeLiters,
    required this.totalTargetLiters,
    required this.averageProgressPercent,
  });

  final double totalIntakeLiters;
  final double totalTargetLiters;
  final int averageProgressPercent;
}

ActivityTodaySummary calculateActivitySummary(List<ActivityMemberRecord> members) {
  var steps = 0;
  var workout = 0;
  var calories = 0;
  for (final m in members) {
    steps += m.steps;
    workout += m.workoutMinutes;
    calories += m.caloriesBurned;
  }
  return ActivityTodaySummary(
    totalSteps: steps,
    totalWorkoutMinutes: workout,
    totalCaloriesBurned: calories,
  );
}

WaterTodaySummary calculateWaterSummary(List<WaterMemberRecord> members) {
  if (members.isEmpty) {
    return const WaterTodaySummary(
      totalIntakeLiters: 0,
      totalTargetLiters: 0,
      averageProgressPercent: 0,
    );
  }
  double intake = 0;
  double target = 0;
  int progressSum = 0;
  for (final m in members) {
    intake += m.todayLiters;
    target += m.targetLiters;
    progressSum += m.progressPercent;
  }
  return WaterTodaySummary(
    totalIntakeLiters: intake,
    totalTargetLiters: target,
    averageProgressPercent: (progressSum / members.length).round().clamp(0, 100),
  );
}

String formatCommaNumber(num value) {
  return value
      .toStringAsFixed(0)
      .replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => '${m[1]},');
}

String formatActivityTimestamp(DateTime? dt) {
  if (dt == null) return 'No update yet';
  final local = dt.toLocal();
  final h = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final m = local.minute.toString().padLeft(2, '0');
  final p = local.hour >= 12 ? 'PM' : 'AM';
  return 'Updated $h:$m $p';
}

String formatWaterDate(DateTime? dt) {
  if (dt == null) return '--';
  final local = dt.toLocal();
  return '${local.day.toString().padLeft(2, '0')}/${local.month.toString().padLeft(2, '0')}/${local.year}';
}

String? validateWaterTargetLiters(String raw) {
  final liters = double.tryParse(raw.trim());
  if (liters == null || liters < 0.1) {
    return 'Target must be at least 0.1 L';
  }
  return null;
}

int litersToTargetGlasses(double liters) {
  return (liters / kWaterGlassLiters).round().clamp(1, 999);
}

int _toInt(dynamic value) {
  if (value is int) return value;
  if (value is double) return value.round();
  if (value is String) return num.tryParse(value.trim())?.round() ?? 0;
  return 0;
}

double _toDouble(dynamic value, {double fallback = 0}) {
  if (value is double) return value;
  if (value is int) return value.toDouble();
  if (value is String) return double.tryParse(value.trim()) ?? fallback;
  return fallback;
}

DateTime? _parseDate(dynamic value) {
  if (value == null) return null;
  return DateTime.tryParse(value.toString());
}
