class DailyUpdateModel {
  final String id;
  final String date;
  final double weight;
  final String energyLevel;
  final String workoutCompleted;
  final String dietAdherence;
  final String notes;

  DailyUpdateModel({
    required this.id,
    required this.date,
    required this.weight,
    required this.energyLevel,
    required this.workoutCompleted,
    required this.dietAdherence,
    required this.notes,
  });

  factory DailyUpdateModel.fromJson(Map<String, dynamic> json) {
    return DailyUpdateModel(
      id: json['_id']?.toString() ?? json['id']?.toString() ?? '',
      date: json['date']?.toString() ?? json['createdAt']?.toString() ?? 'Today',
      weight: (json['weight'] as num?)?.toDouble() ?? 0.0,
      energyLevel: json['mood']?.toString() ?? json['energyLevel']?.toString() ?? 'Great',
      workoutCompleted: json['workoutCompleted']?.toString() ?? 'Yes',
      dietAdherence: json['dietAdherence']?.toString() ?? '100%',
      notes: json['notes']?.toString() ?? '',
    );
  }
}
