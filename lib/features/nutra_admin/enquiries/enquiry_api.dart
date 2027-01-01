import 'package:dio/dio.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/services/api_service.dart';
import 'enquiry_logic.dart';

/// One page from `GET /api/gym/inquiry` plus the server's total for the query.
class EnquiryPage {
  const EnquiryPage(this.items, this.total);
  final List<Map<String, dynamic>> items;
  final int total;
}

/// Full result of a list load.
class EnquiryListResult {
  const EnquiryListResult(this.items, {required this.serverTotal, this.truncated = false});
  final List<Map<String, dynamic>> items;

  /// Records the server matched before client filtering.
  final int serverTotal;

  /// True when the safety cap stopped paging early.
  final bool truncated;
}

/// Readable message from an API error.
String enquiryErrorMessage(Object e, {String fallback = 'Something went wrong'}) {
  if (e is DioException) {
    if (const {
      DioExceptionType.connectionTimeout,
      DioExceptionType.sendTimeout,
      DioExceptionType.receiveTimeout,
      DioExceptionType.connectionError,
    }.contains(e.type)) {
      return 'Network error. Check your connection and try again.';
    }
    final d = e.response?.data;
    if (d is Map && (d['message'] ?? d['error']) != null) return (d['message'] ?? d['error']).toString();
  }
  if (e is EnquiryApiException) return e.message;
  return fallback;
}

class EnquiryApiException implements Exception {
  const EnquiryApiException(this.message);
  final String message;
  @override
  String toString() => message;
}

List<Map<String, dynamic>> _maps(dynamic v) =>
    v is List ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : <Map<String, dynamic>>[];

Map<String, dynamic> _body(Response r) {
  final d = r.data;
  if (d is! Map) throw const EnquiryApiException('Unexpected server response');
  final m = Map<String, dynamic>.from(d);
  if (m['success'] == false) throw EnquiryApiException((m['message'] ?? 'Request failed').toString());
  return m;
}

/// Enquiry endpoints. Tests subclass and override the network methods.
class EnquiryApi {
  const EnquiryApi();

  static const pageSize = 100;

  /// Upper bound on pages per load (100 × 50 = 5,000 records).
  static const maxPages = 50;

  Future<EnquiryPage> fetchPage(Map<String, dynamic> query) async {
    final m = _body(await ApiService.get(ApiConstants.gymInquiries, queryParams: query));
    final items = _maps(m['data']);
    final total = num.tryParse('${m['total']}')?.toInt() ?? items.length;
    return EnquiryPage(items, total);
  }

  /// Loads every page for the filter. The old `limit=100` request silently
  /// dropped anything past the first 100 records, so the list and its
  /// "found" count disagreed with the website's totals.
  Future<EnquiryListResult> fetchAll({
    required String filter,
    String search = '',
    String startDate = '',
    String endDate = '',
    String staff = '',
  }) async {
    final all = <Map<String, dynamic>>[];
    var total = 0;
    var truncated = false;
    for (var page = 0; ; page++) {
      if (page >= maxPages) {
        truncated = true;
        break;
      }
      final p = await fetchPage(
        enquiryQuery(
          filter: filter,
          search: search,
          startDate: startDate,
          endDate: endDate,
          staff: staff,
          skip: page * pageSize,
          limit: pageSize,
        ),
      );
      total = p.total;
      all.addAll(p.items);
      if (p.items.length < pageSize || all.length >= total) break;
    }
    return EnquiryListResult(
      applyEnquiryFilter(dedupeEnquiries(all), filter),
      serverTotal: total,
      truncated: truncated,
    );
  }

  Future<Map<String, dynamic>?> fetchStats() async {
    final d = _body(await ApiService.get(ApiConstants.gymInquiryStats))['data'];
    return d is Map ? Map<String, dynamic>.from(d) : null;
  }

  Future<List<Map<String, dynamic>>> fetchPlans() async => _maps(
    _body(await ApiService.get(ApiConstants.nutraMembershipPlans))['data'],
  ).where((p) => p['isActive'] != false).toList();

  Future<List<Map<String, dynamic>>> fetchTrainers() async =>
      _maps(_body(await ApiService.get(ApiConstants.nutraTrainers))['data']);

  Future<List<Map<String, dynamic>>> fetchGoals() async =>
      _maps(_body(await ApiService.get(ApiConstants.nutraPlanGoals))['data']);

  /// Returns the server message.
  Future<String> convert(String id, Map<String, dynamic> payload) async {
    final m = _body(await ApiService.post(ApiConstants.convertGymInquiry(id), data: payload));
    if (m['code'] == 'NUTRA_ALREADY_CONVERTED') {
      throw EnquiryApiException((m['message'] ?? 'Enquiry already converted').toString());
    }
    return (m['message'] ?? 'Enquiry converted to member successfully').toString();
  }

  /// Returns the server message.
  Future<String> scheduleAppointment(String id, Map<String, dynamic> payload) async {
    final m = _body(await ApiService.put(ApiConstants.gymInquiryScheduleAppointment(id), data: payload));
    return (m['message'] ?? 'Appointment scheduled successfully').toString();
  }
}
