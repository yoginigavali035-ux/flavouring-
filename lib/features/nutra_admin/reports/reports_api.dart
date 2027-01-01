import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/device_downloads.dart';

/// Time window for analytics requests. Either a rolling [months] window or an
/// explicit [start]..[end] range; both null means "all time".
class ReportRange {
  const ReportRange.months(int this.months) : start = null, end = null;
  const ReportRange.custom(DateTime this.start, DateTime this.end)
    : months = null;
  const ReportRange.allTime() : months = null, start = null, end = null;

  final int? months;
  final DateTime? start;
  final DateTime? end;

  bool get isCustom => start != null && end != null;
  bool get isAllTime => months == null && !isCustom;

  Map<String, dynamic> toQuery() {
    final f = DateFormat('yyyy-MM-dd');
    if (isCustom) {
      return {'startDate': f.format(start!), 'endDate': f.format(end!)};
    }
    if (months != null) return {'months': months};
    return {'months': 'all'};
  }

  @override
  bool operator ==(Object other) =>
      other is ReportRange &&
      other.months == months &&
      other.start == start &&
      other.end == end;

  @override
  int get hashCode => Object.hash(months, start, end);
}

/// A PDF picked from the device, ready to upload.
class PickedPdf {
  const PickedPdf({
    required this.name,
    required this.size,
    this.path,
    this.bytes,
  });
  final String name;
  final int size;
  final String? path;
  final Uint8List? bytes;
}

/// Readable error for UI: server message when present, else a generic one.
String reportErrorMessage(Object e) {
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

Map<String, dynamic> _asMap(dynamic v) => v is Map<String, dynamic>
    ? v
    : (v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{});

List<Map<String, dynamic>> _asMapList(dynamic v) => v is List
    ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
    : <Map<String, dynamic>>[];

void _ensureOk(Response res) {
  final d = res.data;
  if (d is Map && d['success'] == false) {
    throw FormatException((d['message'] ?? 'Request failed').toString());
  }
}

/// Data access for the Reports module. Every call hits an existing backend
/// endpoint; tests subclass this and override the methods.
class ReportsApi {
  const ReportsApi();

  /// `/admin/analytics/dashboard` → plan distribution, revenue, status.
  Future<Map<String, dynamic>> fetchDashboard(ReportRange range) async {
    final res = await ApiService.get(
      ApiConstants.nutraAnalyticsDashboard,
      queryParams: range.toQuery(),
    );
    _ensureOk(res);
    final raw = res.data;
    return _asMap(raw is Map ? (raw['data'] ?? raw) : null);
  }

  /// `/admin/analytics/revenue` → `{data: trend[], breakdown: {payments: []}}`.
  Future<Map<String, dynamic>> fetchRevenue(ReportRange range) async {
    final res = await ApiService.get(
      ApiConstants.nutraAnalyticsRevenue,
      queryParams: range.toQuery(),
    );
    _ensureOk(res);
    return _asMap(res.data);
  }

  /// `/admin/analytics/monthly-report?month=YYYY-MM`.
  Future<Map<String, dynamic>> fetchMonthly(DateTime month) async {
    final res = await ApiService.get(
      ApiConstants.nutraAnalyticsMonthlyReport,
      queryParams: {'month': DateFormat('yyyy-MM').format(month)},
    );
    _ensureOk(res);
    final raw = res.data;
    return _asMap(raw is Map ? (raw['data'] ?? raw) : null);
  }

  /// `/admin/members` (includes `bodyCompositionReports`).
  Future<List<Map<String, dynamic>>> fetchMembers() async {
    final res = await ApiService.get(ApiConstants.nutraAdminMembers);
    _ensureOk(res);
    final raw = res.data;
    return _asMapList(raw is Map ? (raw['data'] ?? raw['members']) : raw);
  }

  /// Body-composition history, oldest first.
  Future<List<Map<String, dynamic>>> fetchBodyHistory(String memberId) async {
    final res = await ApiService.get(
      ApiConstants.nutraAdminMemberBodyComposition(memberId),
    );
    _ensureOk(res);
    final raw = res.data;
    return _asMapList(raw is Map ? raw['data'] : raw);
  }

  /// Creates (no [compositionId]) or updates a numeric log. [fields] holds
  /// top-level metrics, [measurements] the circumference values (cm).
  Future<void> saveBodyLog(
    String memberId, {
    String? compositionId,
    required DateTime recordedAt,
    required Map<String, num> fields,
    required Map<String, num> measurements,
    String? beforePhotoPath,
    String? afterPhotoPath,
  }) async {
    final form = FormData.fromMap({
      'recordedAt': DateFormat('yyyy-MM-dd').format(recordedAt),
      for (final e in fields.entries) e.key: e.value.toString(),
      'measurements': jsonEncode(measurements),
      if (beforePhotoPath != null)
        'beforePhoto': await MultipartFile.fromFile(beforePhotoPath),
      if (afterPhotoPath != null)
        'afterPhoto': await MultipartFile.fromFile(afterPhotoPath),
    });
    final base = ApiConstants.nutraAdminMemberBodyComposition(memberId);
    final res = compositionId == null
        ? await ApiService.postFormData(base, formData: form)
        : await ApiService.putFormData('$base/$compositionId', formData: form);
    _ensureOk(res);
  }

  Future<void> deleteBodyLog(String memberId, String compositionId) async {
    final res = await ApiService.delete(
      '${ApiConstants.nutraAdminMemberBodyComposition(memberId)}/$compositionId',
    );
    _ensureOk(res);
  }

  /// Uploads a PDF report; returns the member's updated report list.
  Future<List<Map<String, dynamic>>> uploadPdfReport(
    String memberId, {
    required String reportName,
    required PickedPdf file,
    DateTime? uploadedAt,
    void Function(double progress)? onProgress,
  }) async {
    if (memberId.trim().isEmpty) {
      throw const FormatException('Please select a member before uploading.');
    }
    if (file.bytes != null && file.bytes!.isEmpty) {
      throw const FormatException('Selected PDF file is empty.');
    }
    if ((file.bytes == null || file.bytes!.isEmpty) &&
        (file.path == null || file.path!.trim().isEmpty)) {
      throw const FormatException('Could not read the selected PDF file.');
    }

    final multipart = file.bytes != null
        ? MultipartFile.fromBytes(
            file.bytes!,
            filename: file.name,
            contentType: DioMediaType('application', 'pdf'),
          )
        : await MultipartFile.fromFile(
            file.path!,
            filename: file.name,
            contentType: DioMediaType('application', 'pdf'),
          );
    final res = await ApiService.postFormData(
      '/api/nutra/admin/members/$memberId/body-composition-report',
      formData: FormData.fromMap({
        'reportName': reportName,
        if (uploadedAt != null)
          'uploadedAt': DateFormat('yyyy-MM-dd').format(uploadedAt),
        'pdf': multipart,
      }),
      onSendProgress: (sent, total) {
        if (total > 0) onProgress?.call(sent / total);
      },
    );
    _ensureOk(res);
    final raw = res.data;
    return _asMapList(raw is Map ? raw['data'] : null);
  }

  /// Deletes a PDF report; returns the member's updated report list.
  Future<List<Map<String, dynamic>>> deletePdfReport(
    String memberId,
    String reportId,
  ) async {
    final res = await ApiService.delete(
      '/api/nutra/admin/members/$memberId/body-composition-report/$reportId',
    );
    _ensureOk(res);
    final raw = res.data;
    return _asMapList(raw is Map ? raw['data'] : null);
  }

  /// `/admin/members/:id/progress-report` → `{member, history, summary}`.
  Future<Map<String, dynamic>> fetchProgress(String memberId) async {
    final res = await ApiService.get(
      ApiConstants.nutraMemberProgressReport(memberId),
    );
    _ensureOk(res);
    final raw = res.data;
    return _asMap(raw is Map ? (raw['data'] ?? raw) : null);
  }

  // ── Device helpers (overridable in tests) ────────────────────────────────

  Future<PickedPdf?> pickPdf() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
    );
    if (files.isEmpty) return null;
    final f = files.single;
    Uint8List? bytes;
    int size = await f.xFile.length();
    if (kIsWeb || f.path == null || f.path!.trim().isEmpty) {
      bytes = await f.xFile.readAsBytes();
      if (size <= 0) size = bytes.length;
    }
    return PickedPdf(
      name: f.name,
      size: size,
      path: f.path,
      bytes: bytes,
    );
  }

  Future<String?> pickPhoto() async {
    final x = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 80,
      maxWidth: 1600,
    );
    return x?.path;
  }

  static String resolveFileUrl(String raw) {
    final t = raw.trim();
    if (t.isEmpty || t.startsWith('http://') || t.startsWith('https://')) {
      return t;
    }
    final base = ApiConstants.imageBaseUrl.replaceAll(RegExp(r'/+$'), '');
    return '$base/${t.replaceAll(RegExp(r'^/+'), '')}';
  }

  Future<void> openPdf(String url) async {
    final ok = await launchUrl(
      Uri.parse(resolveFileUrl(url)),
      mode: LaunchMode.externalApplication,
    );
    if (!ok) throw const FormatException('No app available to open this PDF');
  }

  /// Fetches raw bytes for a PDF URL using the authenticated [ApiService] client.
  Future<Uint8List> fetchPdfBytes(String url) async {
    final res = await ApiService.download(resolveFileUrl(url));
    final bytes = Uint8List.fromList(res.data ?? const <int>[]);
    if (bytes.isEmpty) {
      throw const FormatException('The file is empty or unavailable');
    }
    return bytes;
  }

  /// Saves the PDF straight to the device's Downloads folder.
  Future<SavedDownload> downloadPdf(String url, String fileName) async {
    final bytes = await fetchPdfBytes(url);
    return DeviceDownloads.save(bytes, DeviceDownloads.safeFileName(fileName));
  }

  /// Saves generated bytes (e.g. the monthly Excel export) to the device.
  Future<SavedDownload> saveFile(
    List<int> bytes,
    String fileName, {
    required String mimeType,
  }) => DeviceDownloads.save(
    Uint8List.fromList(bytes),
    fileName,
    mimeType: mimeType,
  );
}
