import 'package:dio/dio.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/services/api_service.dart';

/// Readable error for the UI: the server's message when it sent one
/// (e.g. "A plan with this name already exists…"), else a generic one.
String planErrorMessage(Object e, {String fallback = 'Something went wrong. Please retry.'}) {
  if (e is DioException) {
    final data = e.response?.data;
    if (data is Map && data['message'] != null) return data['message'].toString();
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.connectionError) {
      return 'Could not reach the server. Check your connection and retry.';
    }
  }
  if (e is FormatException) return e.message;
  return fallback;
}

void _ensureOk(Response res) {
  final d = res.data;
  if (d is Map && d['success'] == false) {
    throw FormatException((d['message'] ?? 'Request failed').toString());
  }
}

/// Membership plan endpoints (`/api/nutra/admin/membership-plans`).
/// Tests subclass this and override the methods.
class MembershipPlansApi {
  const MembershipPlansApi();

  Future<List<Map<String, dynamic>>> fetchPlans() async {
    final res = await ApiService.get(ApiConstants.nutraMembershipPlans);
    _ensureOk(res);
    final raw = res.data;
    final list = raw is Map ? raw['data'] : raw;
    return list is List
        ? list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
        : <Map<String, dynamic>>[];
  }

  Future<void> createPlan(Map<String, dynamic> payload) async {
    _ensureOk(await ApiService.post(ApiConstants.nutraMembershipPlans, data: payload));
  }

  Future<void> updatePlan(String id, Map<String, dynamic> payload) async {
    _ensureOk(await ApiService.put(ApiConstants.nutraMembershipPlanUpdate(id), data: payload));
  }

  Future<void> togglePlan(String id) async {
    _ensureOk(await ApiService.patch(ApiConstants.nutraMembershipPlanToggle(id)));
  }

  Future<void> deletePlan(String id) async {
    _ensureOk(await ApiService.delete(ApiConstants.nutraMembershipPlanDelete(id)));
  }
}
