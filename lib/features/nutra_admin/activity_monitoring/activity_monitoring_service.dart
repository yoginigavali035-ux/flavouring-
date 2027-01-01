import 'package:dio/dio.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/services/api_service.dart';
import 'activity_monitoring_models.dart';

class ActivityMonitoringException implements Exception {
  const ActivityMonitoringException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Repository boundary over Admin Activity Log and Water Intakes endpoints.
abstract class ActivityMonitoringRepository {
  Future<List<ActivityMemberRecord>> fetchActivityMonitoring();

  Future<List<WaterMemberRecord>> fetchWaterMonitoring();

  Future<void> updateWaterTarget({
    required String memberId,
    required int targetGlasses,
  });
}

class DefaultActivityMonitoringRepository implements ActivityMonitoringRepository {
  const DefaultActivityMonitoringRepository();

  @override
  Future<List<ActivityMemberRecord>> fetchActivityMonitoring() async {
    try {
      final res = await ApiService.get(ApiConstants.nutraAdminActivityMonitoring);
      final body = res.data;
      if (body is Map && body['success'] == true) {
        final raw = body['data'];
        if (raw is List) {
          return raw
              .whereType<Map>()
              .map((m) => ActivityMemberRecord.fromJson(Map<String, dynamic>.from(m)))
              .toList(growable: false);
        }
        return const <ActivityMemberRecord>[];
      }
      throw ActivityMonitoringException(
        _extractMessage(body, 'Failed to load activity data.'),
      );
    } on DioException catch (e) {
      throw ActivityMonitoringException(
        _extractDioMessage(e, 'Failed to load activity data.'),
      );
    }
  }

  @override
  Future<List<WaterMemberRecord>> fetchWaterMonitoring() async {
    try {
      final res = await ApiService.get(ApiConstants.nutraAdminWaterMonitoring);
      final body = res.data;
      if (body is Map && body['success'] == true) {
        final raw = body['data'];
        if (raw is List) {
          return raw
              .whereType<Map>()
              .map((m) => WaterMemberRecord.fromJson(Map<String, dynamic>.from(m)))
              .toList(growable: false);
        }
        return const <WaterMemberRecord>[];
      }
      throw ActivityMonitoringException(
        _extractMessage(body, 'Failed to load water data.'),
      );
    } on DioException catch (e) {
      throw ActivityMonitoringException(
        _extractDioMessage(e, 'Failed to load water data.'),
      );
    }
  }

  @override
  Future<void> updateWaterTarget({
    required String memberId,
    required int targetGlasses,
  }) async {
    if (memberId.trim().isEmpty) {
      throw const ActivityMonitoringException('Member ID is missing.');
    }
    try {
      final res = await ApiService.patch(
        ApiConstants.nutraAdminWaterTarget,
        data: <String, dynamic>{
          'memberId': memberId.trim(),
          'targetGlasses': targetGlasses,
        },
      );
      final body = res.data;
      if (body is Map && body['success'] == true) {
        return;
      }
      throw ActivityMonitoringException(
        _extractMessage(body, 'Failed to update water target.'),
      );
    } on DioException catch (e) {
      throw ActivityMonitoringException(
        _extractDioMessage(e, 'Failed to update water target.'),
      );
    }
  }

  String _extractMessage(dynamic body, String fallback) {
    if (body is Map && body['message'] is String) {
      final msg = (body['message'] as String).trim();
      if (msg.isNotEmpty) return msg;
    }
    return fallback;
  }

  String _extractDioMessage(DioException e, String fallback) {
    final data = e.response?.data;
    if (data is Map && data['message'] is String) {
      final msg = (data['message'] as String).trim();
      if (msg.isNotEmpty) return msg;
    }
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout) {
      return 'Connection timed out. Please try again.';
    }
    if (e.type == DioExceptionType.connectionError) {
      return 'No internet connection. Please check your network.';
    }
    return '$fallback (${e.message ?? 'network error'})';
  }
}
