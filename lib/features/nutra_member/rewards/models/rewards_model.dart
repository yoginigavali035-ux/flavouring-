class RewardsSummaryModel {
  final int points;
  final int coins;
  final int level;
  final int streak;
  final String tier;
  final int? rank;
  final int? nextLevelAt;
  final int pointsPerLevel;
  final bool? todayWorkoutCompleted;
  final bool? todayMealCompleted;

  RewardsSummaryModel({
    required this.points,
    required this.coins,
    required this.level,
    required this.streak,
    this.tier = 'Elite',
    this.rank,
    this.nextLevelAt,
    this.pointsPerLevel = 1000,
    this.todayWorkoutCompleted,
    this.todayMealCompleted,
  });

  int get resolvedLevelTarget {
    if (nextLevelAt != null && nextLevelAt! > 0) return nextLevelAt!;
    final perLevel = pointsPerLevel > 0 ? pointsPerLevel : 1000;
    return level * perLevel;
  }

  double get levelProgress {
    final perLevel = pointsPerLevel > 0 ? pointsPerLevel : 1000;
    final floor = (level - 1) * perLevel;
    final span = resolvedLevelTarget - floor;
    if (span <= 0) return 0.0;
    return ((points - floor) / span).clamp(0.0, 1.0);
  }

  factory RewardsSummaryModel.fromJson(Map<String, dynamic> json) {
    final rawDaily = json['dailyEngagement'];
    bool? workout;
    bool? meal;
    if (rawDaily is Map) {
      final rawDate = rawDaily['date']?.toString().trim() ?? '';
      final today = DateTime.now().toUtc().toIso8601String().split('T').first;
      if (rawDate == today) {
        workout = rawDaily['workout'] == true;
        meal = rawDaily['meal'] == true;
      }
    }

    final rawTier = json['tier']?.toString().trim();

    return RewardsSummaryModel(
      points: _parseInt(json['points'], fallback: 0),
      coins: _parseInt(json['coins'], fallback: 0),
      level: _parseInt(json['level'], fallback: 1).clamp(1, 9999),
      streak: _parseInt(json['streak'], fallback: 0),
      tier: rawTier != null && rawTier.isNotEmpty ? rawTier : 'Elite',
      rank: _parseNullableInt(json['rank'] ?? json['communityRank']),
      nextLevelAt:
          _parseNullableInt(json['nextLevelAt'] ?? json['nextLevelPoints']),
      pointsPerLevel: _parseInt(json['pointsPerLevel'], fallback: 1000),
      todayWorkoutCompleted: workout,
      todayMealCompleted: meal,
    );
  }
}

class LeaderboardItemModel {
  final int? rank;
  final String name;
  final int streak;
  final int level;
  final int points;
  final bool isCurrentUser;

  LeaderboardItemModel({
    this.rank,
    required this.name,
    required this.streak,
    required this.level,
    required this.points,
    required this.isCurrentUser,
  });

  static String sanitizeDisplayName(
    dynamic rawName, {
    dynamic firstName,
    dynamic lastName,
  }) {
    const placeholders = {
      'null',
      'undefined',
      'n/a',
      'na',
      'none',
      'nil',
      '-',
    };

    List<String> validParts(dynamic value) {
      if (value == null) return const [];
      final text = value.toString().trim();
      if (text.isEmpty) return const [];
      return text
          .split(RegExp(r'\s+'))
          .map((p) => p.trim())
          .where((p) => p.isNotEmpty && !placeholders.contains(p.toLowerCase()))
          .toList();
    }

    final combinedParts = [
      ...validParts(firstName),
      ...validParts(lastName),
    ];
    if (combinedParts.isNotEmpty) {
      return combinedParts.join(' ');
    }

    final nameParts = validParts(rawName);
    if (nameParts.isNotEmpty) {
      return nameParts.join(' ');
    }

    return 'Member';
  }

  factory LeaderboardItemModel.fromJson(Map<String, dynamic> json) {
    final userObj = json['user'] is Map ? json['user'] as Map : null;
    final cleanName = sanitizeDisplayName(
      json['name'] ?? userObj?['fullName'] ?? userObj?['name'],
      firstName: json['firstName'] ?? userObj?['firstName'],
      lastName: json['lastName'] ?? userObj?['lastName'],
    );

    return LeaderboardItemModel(
      rank: _parseNullableInt(json['rank']),
      name: cleanName,
      streak: _parseInt(json['streak'], fallback: 0),
      level: _parseInt(json['level'], fallback: 1).clamp(1, 9999),
      points: _parseInt(json['points'], fallback: 0),
      isCurrentUser: json['isCurrentUser'] == true || json['isMe'] == true,
    );
  }
}

class DailyCheckInStatusModel {
  final bool workoutCompleted;
  final bool dietCompleted;
  final bool alreadyLogged;

  DailyCheckInStatusModel({
    required this.workoutCompleted,
    required this.dietCompleted,
    required this.alreadyLogged,
  });

  factory DailyCheckInStatusModel.fromJson(Map<String, dynamic> json) {
    final workout = json['workoutCompleted'] == true || json['workout'] == true;
    final diet = json['dietCompleted'] == true || json['meal'] == true;
    final loggedAll = json['alreadyLogged'] == true || (workout && diet);

    return DailyCheckInStatusModel(
      workoutCompleted: workout,
      dietCompleted: diet,
      alreadyLogged: loggedAll,
    );
  }
}

int _parseInt(dynamic raw, {int fallback = 0}) {
  if (raw is num) return raw.round();
  return int.tryParse(raw?.toString() ?? '') ??
      double.tryParse(raw?.toString() ?? '')?.round() ??
      fallback;
}

int? _parseNullableInt(dynamic raw) {
  if (raw == null) return null;
  if (raw is num) return raw.round();
  return int.tryParse(raw.toString()) ??
      double.tryParse(raw.toString())?.round();
}
