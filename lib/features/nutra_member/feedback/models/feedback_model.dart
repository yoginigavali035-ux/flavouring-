class FeedbackModel {
  final String id;
  final String type;
  final String category;
  final String subject;
  final String description;
  final String status;
  final String createdAt;
  final String? adminNotes;
  final String? trainerName;

  FeedbackModel({
    required this.id,
    required this.type,
    required this.category,
    required this.subject,
    required this.description,
    required this.status,
    required this.createdAt,
    this.adminNotes,
    this.trainerName,
  });

  factory FeedbackModel.fromJson(Map<String, dynamic> json) {
    String? tName;
    final rawTrainer = json['trainerId'];
    if (rawTrainer is Map) {
      final rawUser = rawTrainer['user'];
      if (rawUser is Map) {
        tName = rawUser['fullName']?.toString() ?? rawUser['name']?.toString();
      } else {
        tName = rawTrainer['fullName']?.toString() ??
            rawTrainer['name']?.toString();
      }
    }

    final rawAdminNotes = json['adminNotes']?.toString().trim();

    return FeedbackModel(
      id: json['_id']?.toString() ?? json['id']?.toString() ?? '',
      type: json['type']?.toString() ?? 'Feedback',
      category: json['category']?.toString() ?? 'General',
      subject: json['subject']?.toString() ?? 'Support Request',
      description: json['description']?.toString() ?? '',
      status: json['status']?.toString() ?? 'Pending',
      createdAt: json['createdAt']?.toString() ?? '',
      adminNotes:
          rawAdminNotes != null && rawAdminNotes.isNotEmpty ? rawAdminNotes : null,
      trainerName: tName != null && tName.trim().isNotEmpty ? tName.trim() : null,
    );
  }
}

class TrainerDropdownModel {
  final String id;
  final String name;

  TrainerDropdownModel({required this.id, required this.name});

  factory TrainerDropdownModel.fromJson(Map<String, dynamic> json) {
    var tid = json['_id']?.toString() ?? json['id']?.toString() ?? '';
    var tname = json['fullName']?.toString() ?? json['name']?.toString() ?? '';
    final rawUser = json['user'];
    if (rawUser is Map) {
      tid = rawUser['_id']?.toString() ?? tid;
      tname = rawUser['fullName']?.toString() ??
          rawUser['name']?.toString() ??
          tname;
    }
    return TrainerDropdownModel(id: tid.trim(), name: tname.trim());
  }
}
