import '../../../core/constants/api_constants.dart';
import '../../../core/services/api_service.dart';
import 'calendar_logic.dart';

/// Result of loading both feeds. A feed that failed is reported in [errors]
/// while the other still shows.
class CalendarLoad {
  const CalendarLoad({
    required this.events,
    this.unscheduled = 0,
    this.errors = const [],
  });
  final List<CalendarEvent> events;

  /// Appointment requests that have no date yet (not placeable).
  final int unscheduled;
  final List<String> errors;
}

/// Reads the same endpoints as the Sessions and Appointments tabs.
/// Tests subclass this and override [fetchSessions] / [fetchAppointments].
class CalendarApi {
  const CalendarApi();

  Future<List<Map<String, dynamic>>> fetchSessions() async =>
      _list((await ApiService.get(ApiConstants.nutraAdminSessions)).data);

  Future<List<Map<String, dynamic>>> fetchAppointments() async => _list(
    (await ApiService.get(ApiConstants.nutraProviderAppointments)).data,
  );

  static List<Map<String, dynamic>> _list(dynamic raw) {
    if (raw is Map && raw['success'] == false) {
      throw FormatException((raw['message'] ?? 'Request failed').toString());
    }
    final list = raw is Map ? raw['data'] : raw;
    return list is List
        ? list
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
        : <Map<String, dynamic>>[];
  }

  Future<CalendarLoad> load() async {
    final errors = <String>[];
    Future<List<Map<String, dynamic>>> safe(
      Future<List<Map<String, dynamic>>> f,
      String what,
    ) async {
      try {
        return await f;
      } catch (_) {
        errors.add(what);
        return const [];
      }
    }

    final r = await Future.wait([
      safe(fetchSessions(), 'sessions'),
      safe(fetchAppointments(), 'appointments'),
    ]);
    final sessions = r[0]
        .map((j) => CalendarEvent.fromJson(j, CalendarKind.session))
        .whereType<CalendarEvent>()
        .toList();
    final appts = r[1]
        .map((j) => CalendarEvent.fromJson(j, CalendarKind.appointment))
        .toList();
    return CalendarLoad(
      events: mergeEvents(sessions, appts.whereType<CalendarEvent>().toList()),
      // Only open requests: rejected / expired ones without a date are history.
      unscheduled: [
        for (var i = 0; i < appts.length; i++)
          if (appts[i] == null &&
              const {
                'REQUESTED',
                'PENDING',
                'REQUEST_SENT',
              }.contains((r[1][i]['status'] ?? '').toString().toUpperCase()))
            i,
      ].length,
      errors: errors,
    );
  }
}
