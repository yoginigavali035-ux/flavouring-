double? _tryParseDouble(dynamic raw) {
  if (raw == null) return null;
  if (raw is num) return raw.toDouble();
  final trimmed = raw.toString().trim();
  if (trimmed.isEmpty || trimmed.toLowerCase() == 'null') return null;
  return double.tryParse(trimmed);
}

int? _tryParseInt(dynamic raw) {
  if (raw == null) return null;
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  final trimmed = raw.toString().trim();
  if (trimmed.isEmpty || trimmed.toLowerCase() == 'null') return null;
  return int.tryParse(trimmed) ?? double.tryParse(trimmed)?.round();
}

class WeightHistoryItem {
  final String date;
  final double weight;

  WeightHistoryItem({required this.date, required this.weight});

  DateTime? get parsedDate {
    final trimmed = date.trim();
    if (trimmed.isEmpty || trimmed.toLowerCase() == 'null') return null;
    final match = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})').firstMatch(trimmed);
    if (match != null) {
      final y = int.tryParse(match.group(1)!);
      final m = int.tryParse(match.group(2)!);
      final d = int.tryParse(match.group(3)!);
      if (y != null && m != null && d != null) {
        return DateTime.tryParse(trimmed) ?? DateTime(y, m, d);
      }
    }
    return DateTime.tryParse(trimmed);
  }

  factory WeightHistoryItem.fromJson(Map<String, dynamic> json) {
    return WeightHistoryItem(
      date: (json['date'] ?? json['createdAt'] ?? json['recordedAt'] ?? '')
          .toString(),
      weight: _tryParseDouble(json['weight']) ?? 0.0,
    );
  }
}

class HealthDataModel {
  final double? bmi;
  final int? bmr;
  final String category;
  final double? weight;
  final double? height;
  final int? age;
  final String gender;
  final List<WeightHistoryItem> weightHistory;

  HealthDataModel({
    this.bmi,
    this.bmr,
    required this.category,
    this.weight,
    this.height,
    this.age,
    required this.gender,
    required this.weightHistory,
  });

  factory HealthDataModel.fromJson(Map<String, dynamic> json) {
    final rawHist =
        json['weightHistory'] is List ? json['weightHistory'] as List : [];
    final rawGender = json['gender']?.toString().trim() ?? '';
    return HealthDataModel(
      bmi: _tryParseDouble(json['bmi']),
      bmr: _tryParseInt(json['bmr']),
      category: json['category']?.toString() ?? '',
      weight: _tryParseDouble(json['weight']),
      height: _tryParseDouble(json['height']),
      age: _tryParseInt(json['age']),
      gender: rawGender.isNotEmpty ? rawGender.toLowerCase() : 'male',
      weightHistory: rawHist
          .whereType<Map>()
          .map((e) => WeightHistoryItem.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }

  factory HealthDataModel.empty() {
    return HealthDataModel(
      category: '',
      gender: 'male',
      weightHistory: [],
    );
  }
}
