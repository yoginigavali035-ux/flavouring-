String _extractSessionTrainer(dynamic rawTrainer, dynamic rawFallback) {
  if (rawTrainer is Map) {
    final n =
        rawTrainer['name'] ??
        rawTrainer['fullName'] ??
        rawTrainer['trainerName'];
    if (n != null && n.toString().trim().isNotEmpty) return n.toString().trim();
  }
  final t = rawTrainer?.toString().trim() ?? '';
  if (t.isNotEmpty && t.toLowerCase() != 'null') return t;
  final fb = rawFallback?.toString().trim() ?? '';
  if (fb.isNotEmpty && fb.toLowerCase() != 'null') return fb;
  return 'Assigned Trainer';
}

class SessionModel {
  final String id;
  final String title;
  final String trainer;
  final String startTime;
  final String endTime;
  final String timeString;
  final String type;
  final String meetingLink;
  final String status;
  final String? endedAt;

  SessionModel({
    required this.id,
    required this.title,
    required this.trainer,
    required this.startTime,
    required this.endTime,
    required this.timeString,
    required this.type,
    required this.meetingLink,
    required this.status,
    this.endedAt,
  });

  factory SessionModel.fromJson(Map<String, dynamic> json) {
    return SessionModel(
      id: json['_id']?.toString() ?? json['id']?.toString() ?? '',
      title:
          json['title']?.toString() ??
          json['sessionTitle']?.toString() ??
          'Nutrition Coaching Session',
      trainer: _extractSessionTrainer(json['trainer'], json['trainerName']),
      startTime:
          json['startTime']?.toString() ?? json['date']?.toString() ?? '',
      endTime: json['endTime']?.toString() ?? '',
      timeString:
          json['timeString']?.toString() ?? json['time']?.toString() ?? '',
      type: json['type']?.toString() ?? 'Video Coaching',
      meetingLink:
          json['meetingUrl']?.toString() ??
          json['meetingLink']?.toString() ??
          json['link']?.toString() ??
          '',
      status: json['status']?.toString() ?? 'Scheduled',
      endedAt: json['endedAt']?.toString(),
    );
  }
}
