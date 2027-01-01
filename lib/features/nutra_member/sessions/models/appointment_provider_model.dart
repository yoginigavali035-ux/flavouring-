class AppointmentProviderModel {
  final String id;
  final String name;
  final String type;

  AppointmentProviderModel({
    required this.id,
    required this.name,
    required this.type,
  });

  factory AppointmentProviderModel.fromJson(Map<String, dynamic> json) {
    return AppointmentProviderModel(
      id: (json['_id'] ?? json['id'] ?? '').toString(),
      name:
          (json['name'] ??
                  json['providerName'] ??
                  json['fullName'] ??
                  'Specialist')
              .toString()
              .trim(),
      type: (json['type'] ?? json['role'] ?? 'Trainer').toString().trim(),
    );
  }
}
