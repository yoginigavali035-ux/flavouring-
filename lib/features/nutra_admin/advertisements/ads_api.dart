import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/services/api_service.dart';

/// A file chosen from the device, ready to upload.
class PickedAdMedia {
  const PickedAdMedia({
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

/// Readable error: the server's message when present, else [fallback].
String adErrorMessage(
  Object e, {
  String fallback = 'Something went wrong. Please retry.',
}) {
  if (e is DioException) {
    final data = e.response?.data;
    if (data is Map && data['message'] != null) {
      return data['message'].toString();
    }
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.sendTimeout ||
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

/// `/api/gym/advertisements` — the same endpoints the screen always used.
/// Tests subclass this and override the methods.
class AdsApi {
  const AdsApi();

  Future<List<Map<String, dynamic>>> fetchAds() async {
    final res = await ApiService.get(ApiConstants.gymAdvertisements);
    _ensureOk(res);
    final raw = res.data;
    final list = raw is Map ? raw['data'] : raw;
    return list is List
        ? list
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
        : <Map<String, dynamic>>[];
  }

  /// Multipart upload: `title`, `description`, `type`, `file`.
  Future<void> createAd({
    required String title,
    required String description,
    required String type,
    required PickedAdMedia media,
    void Function(double progress)? onProgress,
  }) async {
    final file = media.bytes != null
        ? MultipartFile.fromBytes(media.bytes!, filename: media.name)
        : await MultipartFile.fromFile(media.path!, filename: media.name);
    final res = await ApiService.postFormData(
      ApiConstants.gymAdvertisements,
      formData: FormData.fromMap({
        'title': title,
        'description': description,
        'type': type,
        'file': file,
      }),
      onSendProgress: (sent, total) {
        if (total > 0) onProgress?.call(sent / total);
      },
    );
    _ensureOk(res);
  }

  /// Backend accepts `title`, `description`, `isActive`, `displayEndDate`.
  Future<void> updateAd(String id, Map<String, dynamic> data) async {
    _ensureOk(
      await ApiService.put(ApiConstants.gymAdvertisementUpdate(id), data: data),
    );
  }

  Future<void> toggleAd(String id) async {
    _ensureOk(await ApiService.patch(ApiConstants.gymAdvertisementToggle(id)));
  }

  Future<void> deleteAd(String id) async {
    _ensureOk(await ApiService.delete(ApiConstants.gymAdvertisementDelete(id)));
  }

  // ── Device helpers (overridable in tests) ────────────────────────────────

  Future<PickedAdMedia?> pickMedia(String type) async {
    final picker = ImagePicker();
    final file = type == 'image'
        ? await picker.pickImage(source: ImageSource.gallery, imageQuality: 85)
        : await picker.pickVideo(source: ImageSource.gallery);
    if (file == null) return null;
    final size = await file.length();
    return PickedAdMedia(
      name: file.name,
      size: size,
      path: kIsWeb ? null : file.path,
      bytes: kIsWeb ? await file.readAsBytes() : null,
    );
  }

  Future<void> openUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      throw const FormatException('No app available to open this file');
    }
  }
}
