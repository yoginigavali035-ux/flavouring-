import 'package:dio/dio.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/services/api_service.dart';

/// Readable message for a failed classes request.
String classesErrorMessage(Object e) {
  if (e is DioException) {
    final data = e.response?.data;
    if (data is Map && data['message'] != null) {
      return data['message'].toString();
    }
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.connectionError) {
      return 'Could not reach the server. Check your connection and retry.';
    }
    final code = e.response?.statusCode;
    if (code != null) return 'Request failed ($code). Please retry.';
  }
  if (e is FormatException) return e.message;
  return 'Something went wrong. Please retry.';
}

void _ensureOk(Response res) {
  final d = res.data;
  if (d is Map && d['success'] == false) {
    throw FormatException((d['message'] ?? 'Request failed').toString());
  }
}

List<Map<String, dynamic>> _list(dynamic raw) {
  final v = raw is Map ? raw['data'] : raw;
  return v is List
      ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
      : <Map<String, dynamic>>[];
}

Map<String, dynamic> _map(dynamic raw) {
  final v = raw is Map ? (raw['data'] ?? raw) : null;
  return v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
}

/// Data access for Classes. Every call uses the existing `/api/gym/classes`
/// and `/api/nutra/admin` endpoints; tests subclass this.
class ClassesApi {
  const ClassesApi();

  Future<List<Map<String, dynamic>>> fetchClasses() async {
    final res = await ApiService.get(ApiConstants.gymClasses);
    _ensureOk(res);
    return _list(res.data);
  }

  /// `/nutra/admin/trainers` → `[{id, name, ...}]`.
  Future<List<Map<String, dynamic>>> fetchTrainers() async {
    final res = await ApiService.get(ApiConstants.nutraTrainers);
    _ensureOk(res);
    return _list(res.data);
  }

  /// `/nutra/admin/members` (for enrolling members).
  Future<List<Map<String, dynamic>>> fetchMembers() async {
    final res = await ApiService.get(ApiConstants.nutraAdminMembers);
    _ensureOk(res);
    return _list(res.data);
  }

  Future<Map<String, dynamic>> createClass(Map<String, dynamic> payload) async {
    final res = await ApiService.post(ApiConstants.gymClasses, data: payload);
    _ensureOk(res);
    return _map(res.data);
  }

  Future<Map<String, dynamic>> updateClass(
    String id,
    Map<String, dynamic> payload,
  ) async {
    final res = await ApiService.put(
      ApiConstants.gymClassUpdate(id),
      data: payload,
    );
    _ensureOk(res);
    return _map(res.data);
  }

  Future<void> deleteClass(String id) async {
    final res = await ApiService.delete(ApiConstants.gymClassDelete(id));
    _ensureOk(res);
  }

  Future<void> enrollMember(
    String classId, {
    required String memberId,
    required String memberName,
  }) async {
    final res = await ApiService.post(
      ApiConstants.gymClassEnroll(classId),
      data: {'memberId': memberId, 'memberName': memberName},
    );
    _ensureOk(res);
  }
}
