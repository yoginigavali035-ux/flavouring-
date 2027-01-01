import 'package:dio/dio.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/services/api_service.dart';
import '../../nutra_member/membership/receipt/member_receipt_models.dart';
import '../../nutra_member/membership/receipt/member_receipt_service.dart';
import 'payment_models.dart';

class PaymentRepositoryException implements Exception {
  const PaymentRepositoryException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Repository boundary over Admin Payment Management APIs.
abstract class PaymentRepository {
  Future<List<PaymentRecord>> fetchPayments({
    String? paymentType,
    String? search,
    DateTime? startDate,
    DateTime? endDate,
  });

  Future<PaymentStats> fetchStatistics();

  Future<List<PaymentMemberOption>> fetchMembers();

  Future<void> recordPayment(RecordPaymentPayload payload);

  Future<void> deletePayment(String paymentId);

  Future<ClinicBrandingConfig> fetchClinicBranding();
}

class DefaultPaymentRepository implements PaymentRepository {
  const DefaultPaymentRepository();

  @override
  Future<List<PaymentRecord>> fetchPayments({
    String? paymentType,
    String? search,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    try {
      final params = <String, dynamic>{'limit': 500};
      if (paymentType != null &&
          paymentType.isNotEmpty &&
          paymentType != 'All') {
        params['paymentType'] = paymentType;
      }
      if (search != null && search.trim().isNotEmpty) {
        params['search'] = search.trim();
      }
      if (startDate != null) {
        params['startDate'] = DateFormat('yyyy-MM-dd').format(startDate);
      }
      if (endDate != null) {
        params['endDate'] = DateFormat('yyyy-MM-dd').format(endDate);
      }

      final res = await ApiService.get(
        ApiConstants.gymPayments,
        queryParams: params,
      );
      final body = res.data;
      if (body is Map && body['success'] == true) {
        final raw = body['data'];
        if (raw is List) {
          final parsed = raw
              .whereType<Map>()
              .map((m) => PaymentRecord.fromJson(Map<String, dynamic>.from(m)))
              .toList(growable: false);
          return dedupePaymentRecords(parsed);
        }
        return const <PaymentRecord>[];
      }
      throw PaymentRepositoryException(
        _extractMessage(body, 'Failed to load payments.'),
      );
    } on DioException catch (e) {
      throw PaymentRepositoryException(
        _extractDioMessage(e, 'Failed to load payments.'),
      );
    }
  }

  @override
  Future<PaymentStats> fetchStatistics() async {
    try {
      final res = await ApiService.get(ApiConstants.gymPaymentStatistics);
      final body = res.data;
      if (body is Map) {
        if (body['data'] is Map) {
          return PaymentStats.fromJson(
            Map<String, dynamic>.from(body['data'] as Map),
          );
        }
        if (body['stats'] is Map) {
          return PaymentStats.fromJson(
            Map<String, dynamic>.from(body['stats'] as Map),
          );
        }
        if (body['totalRevenue'] != null || body['totalTransactions'] != null) {
          return PaymentStats.fromJson(Map<String, dynamic>.from(body));
        }
      }
      return const PaymentStats();
    } catch (_) {
      return const PaymentStats();
    }
  }

  @override
  Future<List<PaymentMemberOption>> fetchMembers() async {
    try {
      final res = await ApiService.get(ApiConstants.nutraAdminMembers);
      final body = res.data;
      if (body is Map && body['data'] is List) {
        return (body['data'] as List)
            .whereType<Map>()
            .map(
              (m) => PaymentMemberOption.fromJson(Map<String, dynamic>.from(m)),
            )
            .where((m) => m.id.isNotEmpty)
            .toList(growable: false);
      }
      return const <PaymentMemberOption>[];
    } catch (_) {
      return const <PaymentMemberOption>[];
    }
  }

  @override
  Future<void> recordPayment(RecordPaymentPayload payload) async {
    try {
      final res = await ApiService.post(
        ApiConstants.gymPayments,
        data: payload.toJson(),
      );
      final body = res.data;
      if (body is Map && body['success'] == true) {
        return;
      }
      throw PaymentRepositoryException(
        _extractMessage(body, 'Failed to record payment.'),
      );
    } on DioException catch (e) {
      throw PaymentRepositoryException(
        _extractDioMessage(e, 'Failed to record payment.'),
      );
    }
  }

  @override
  Future<void> deletePayment(String paymentId) async {
    if (paymentId.trim().isEmpty) {
      throw const PaymentRepositoryException('Payment ID is missing.');
    }
    try {
      final res = await ApiService.delete(
        ApiConstants.gymPaymentDelete(paymentId.trim()),
      );
      final body = res.data;
      if (body is Map && body['success'] == true) {
        return;
      }
      throw PaymentRepositoryException(
        _extractMessage(body, 'Failed to delete payment.'),
      );
    } on DioException catch (e) {
      throw PaymentRepositoryException(
        _extractDioMessage(e, 'Failed to delete payment.'),
      );
    }
  }

  @override
  Future<ClinicBrandingConfig> fetchClinicBranding() async {
    try {
      final raw = await MemberReceiptService.fetchFreshBrandingSettings();
      return ClinicBrandingConfig.fromSources(hrSettings: raw);
    } catch (_) {
      return const ClinicBrandingConfig();
    }
  }

  String _extractMessage(dynamic body, String fallback) {
    if (body is Map && body['message'] != null) {
      final msg = body['message'].toString().trim();
      if (msg.isNotEmpty) return msg;
    }
    return fallback;
  }

  String _extractDioMessage(DioException e, String fallback) {
    final data = e.response?.data;
    if (data is Map && data['message'] != null) {
      final msg = data['message'].toString().trim();
      if (msg.isNotEmpty) return msg;
    }
    return fallback;
  }
}
