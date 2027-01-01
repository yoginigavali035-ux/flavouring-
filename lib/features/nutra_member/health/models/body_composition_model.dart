import 'package:intl/intl.dart';

import '../health_theme.dart';

class BodyCompMetricSpec {
  final String key;
  final String label;
  final String unit;
  final String hint;
  final bool isMeasurement;

  const BodyCompMetricSpec({
    required this.key,
    required this.label,
    required this.unit,
    this.hint = '--',
    this.isMeasurement = false,
  });
}

/// Core composition fields matching web `NutraHealthDashboard.jsx`.
const List<BodyCompMetricSpec> kBodyCompCoreFields = [
  BodyCompMetricSpec(key: 'weight', label: 'Weight', unit: 'kg', hint: 'e.g. 72'),
  BodyCompMetricSpec(key: 'height', label: 'Height', unit: 'cm', hint: 'e.g. 165'),
  BodyCompMetricSpec(key: 'bodyFatPercent', label: 'Body Fat %', unit: '%'),
  BodyCompMetricSpec(key: 'muscleMass', label: 'Muscle Mass', unit: 'kg'),
  BodyCompMetricSpec(key: 'visceralFat', label: 'Visceral Fat', unit: 'level'),
  BodyCompMetricSpec(key: 'bodyWaterPercent', label: 'Body Water %', unit: '%'),
  BodyCompMetricSpec(key: 'boneMass', label: 'Bone Mass', unit: 'kg'),
  BodyCompMetricSpec(key: 'metabolicAge', label: 'Metabolic Age', unit: 'yrs'),
  BodyCompMetricSpec(key: 'bmr', label: 'BMR', unit: 'kcal'),
];

/// Circumference measurements (cm) matching web `MEASUREMENT_FIELDS`.
const List<BodyCompMetricSpec> kBodyMeasurementFields = [
  BodyCompMetricSpec(key: 'waist', label: 'Waist', unit: 'cm', hint: 'cm', isMeasurement: true),
  BodyCompMetricSpec(key: 'hip', label: 'Hip', unit: 'cm', hint: 'cm', isMeasurement: true),
  BodyCompMetricSpec(key: 'chest', label: 'Chest', unit: 'cm', hint: 'cm', isMeasurement: true),
  BodyCompMetricSpec(key: 'neck', label: 'Neck', unit: 'cm', hint: 'cm', isMeasurement: true),
  BodyCompMetricSpec(key: 'thigh', label: 'Thigh', unit: 'cm', hint: 'cm', isMeasurement: true),
  BodyCompMetricSpec(key: 'calf', label: 'Calf', unit: 'cm', hint: 'cm', isMeasurement: true),
  BodyCompMetricSpec(
    key: 'muac',
    label: 'MUAC (Mid Upper Arm)',
    unit: 'cm',
    hint: 'cm',
    isMeasurement: true,
  ),
];

double? _tryParseDouble(dynamic raw) {
  if (raw == null) return null;
  if (raw is num) return raw.isFinite ? raw.toDouble() : null;
  final s = raw.toString().trim();
  if (s.isEmpty || s.toLowerCase() == 'null') return null;
  return double.tryParse(s);
}

DateTime? _parseDate(dynamic raw) {
  if (raw == null) return null;
  if (raw is DateTime) return raw;
  final s = raw.toString().trim();
  if (s.isEmpty || s.toLowerCase() == 'null') return null;
  return DateTime.tryParse(s);
}

class BodyMeasurements {
  final double? waist;
  final double? hip;
  final double? chest;
  final double? neck;
  final double? thigh;
  final double? calf;
  final double? muac;

  const BodyMeasurements({
    this.waist,
    this.hip,
    this.chest,
    this.neck,
    this.thigh,
    this.calf,
    this.muac,
  });

  factory BodyMeasurements.fromJson(dynamic raw) {
    if (raw is! Map) return const BodyMeasurements();
    final map = Map<String, dynamic>.from(raw);
    return BodyMeasurements(
      waist: _tryParseDouble(map['waist']),
      hip: _tryParseDouble(map['hip']),
      chest: _tryParseDouble(map['chest']),
      neck: _tryParseDouble(map['neck']),
      thigh: _tryParseDouble(map['thigh']),
      calf: _tryParseDouble(map['calf']),
      muac: _tryParseDouble(map['muac']),
    );
  }

  double? byKey(String key) {
    switch (key) {
      case 'waist':
        return waist;
      case 'hip':
        return hip;
      case 'chest':
        return chest;
      case 'neck':
        return neck;
      case 'thigh':
        return thigh;
      case 'calf':
        return calf;
      case 'muac':
        return muac;
      default:
        return null;
    }
  }
}

class BodyCompositionEntry {
  final String id;
  final DateTime? recordedAt;
  final String rawRecordedAt;
  final double? weight;
  final double? height;
  final double? bodyFatPercent;
  final double? muscleMass;
  final double? visceralFat;
  final double? bodyWaterPercent;
  final double? boneMass;
  final double? metabolicAge;
  final double? bmr;
  final BodyMeasurements measurements;
  final String beforePhotoUrl;
  final String afterPhotoUrl;
  final String recordedBy;

  const BodyCompositionEntry({
    required this.id,
    required this.recordedAt,
    required this.rawRecordedAt,
    this.weight,
    this.height,
    this.bodyFatPercent,
    this.muscleMass,
    this.visceralFat,
    this.bodyWaterPercent,
    this.boneMass,
    this.metabolicAge,
    this.bmr,
    this.measurements = const BodyMeasurements(),
    this.beforePhotoUrl = '',
    this.afterPhotoUrl = '',
    this.recordedBy = 'member',
  });

  factory BodyCompositionEntry.fromJson(Map<String, dynamic> json) {
    final rawDate = (json['recordedAt'] ?? json['createdAt'] ?? json['date'] ?? '')
        .toString();
    return BodyCompositionEntry(
      id: (json['_id'] ?? json['id'] ?? '').toString(),
      recordedAt: _parseDate(rawDate),
      rawRecordedAt: rawDate,
      weight: _tryParseDouble(json['weight']),
      height: _tryParseDouble(json['height']),
      bodyFatPercent: _tryParseDouble(json['bodyFatPercent'] ?? json['bodyFat']),
      muscleMass: _tryParseDouble(json['muscleMass'] ?? json['muscle']),
      visceralFat: _tryParseDouble(json['visceralFat']),
      bodyWaterPercent: _tryParseDouble(json['bodyWaterPercent'] ?? json['bodyWater']),
      boneMass: _tryParseDouble(json['boneMass']),
      metabolicAge: _tryParseDouble(json['metabolicAge']),
      bmr: _tryParseDouble(json['bmr']),
      measurements: BodyMeasurements.fromJson(json['measurements']),
      beforePhotoUrl: HealthTheme.resolveMediaUrl(
        (json['beforePhotoUrl'] ?? '').toString(),
      ),
      afterPhotoUrl: HealthTheme.resolveMediaUrl(
        (json['afterPhotoUrl'] ?? '').toString(),
      ),
      recordedBy: (json['recordedBy'] ?? 'member').toString().trim(),
    );
  }

  /// Calendar date string (`yyyy-MM-dd`) in local time used for From/To filtering.
  String get localDateKey {
    final dt = recordedAt;
    if (dt != null) {
      final local = dt.isUtc ? dt.toLocal() : dt;
      return DateFormat('yyyy-MM-dd').format(local);
    }
    final match = RegExp(r'^(\d{4}-\d{2}-\d{2})').firstMatch(rawRecordedAt.trim());
    return match?.group(1) ?? '';
  }

  String get displayDate {
    final dt = recordedAt;
    if (dt != null) {
      final local = dt.isUtc ? dt.toLocal() : dt;
      return DateFormat('dd MMM yyyy').format(local);
    }
    return HealthTheme.formatHistoryDate(rawRecordedAt);
  }

  double? valueForKey(String key) {
    switch (key) {
      case 'weight':
        return weight;
      case 'height':
        return height;
      case 'bodyFatPercent':
        return bodyFatPercent;
      case 'muscleMass':
        return muscleMass;
      case 'visceralFat':
        return visceralFat;
      case 'bodyWaterPercent':
        return bodyWaterPercent;
      case 'boneMass':
        return boneMass;
      case 'metabolicAge':
        return metabolicAge;
      case 'bmr':
        return bmr;
      default:
        return measurements.byKey(key);
    }
  }
}

class BodyCompositionTrendPoint {
  final String label;
  final BodyCompositionEntry entry;

  const BodyCompositionTrendPoint({
    required this.label,
    required this.entry,
  });
}

List<BodyCompositionTrendPoint> buildBodyCompositionTrends(
  List<BodyCompositionEntry> history,
) {
  if (history.isEmpty) return const [];
  final sorted = [...history]..sort((a, b) {
      final da = a.recordedAt;
      final db = b.recordedAt;
      if (da == null && db == null) return 0;
      if (da == null) return -1;
      if (db == null) return 1;
      return da.compareTo(db);
    });
  return [
    for (int i = 0; i < sorted.length; i++)
      BodyCompositionTrendPoint(
        label: 'Entry ${i + 1}',
        entry: sorted[i],
      ),
  ];
}

class BodyCompositionReportItem {
  final String id;
  final String name;
  final String pdfUrl;
  final DateTime? uploadedAt;
  final String rawUploadedAt;

  const BodyCompositionReportItem({
    required this.id,
    required this.name,
    required this.pdfUrl,
    this.uploadedAt,
    this.rawUploadedAt = '',
  });

  factory BodyCompositionReportItem.fromJson(Map<String, dynamic> json) {
    final rawName = (json['name'] ?? json['reportName'] ?? '').toString().trim();
    final rawDate = (json['uploadedAt'] ?? json['createdAt'] ?? '').toString();
    return BodyCompositionReportItem(
      id: (json['_id'] ?? json['id'] ?? '').toString(),
      name: rawName.isEmpty ? 'Body Composition Report' : rawName,
      pdfUrl: HealthTheme.resolveMediaUrl((json['pdfUrl'] ?? '').toString()),
      uploadedAt: _parseDate(rawDate),
      rawUploadedAt: rawDate,
    );
  }

  String get displayUploadedDate {
    final dt = uploadedAt;
    if (dt != null) {
      final local = dt.isUtc ? dt.toLocal() : dt;
      return DateFormat('dd MMM yyyy').format(local);
    }
    return HealthTheme.formatHistoryDate(rawUploadedAt);
  }
}
