import 'package:intl/intl.dart';

import '../../../core/constants/api_constants.dart';

/// Upload rules. Images keep the app's existing 10 MB limit; videos follow
/// the backend upload middleware (MP4 / WebM / MOV, 100 MB).
const kImageExtensions = ['jpg', 'jpeg', 'png', 'webp', 'gif'];
const kVideoExtensions = ['mp4', 'mov', 'webm'];
const kMaxImageBytes = 10 * 1024 * 1024;
const kMaxVideoBytes = 100 * 1024 * 1024;

const kAdTypeFilters = {
  'all': 'All Types',
  'image': 'Images Only',
  'video': 'Videos Only',
};

String adId(Map<String, dynamic> a) => (a['_id'] ?? '').toString();
String adTitle(Map<String, dynamic> a) {
  final t = (a['title'] ?? '').toString().trim();
  return t.isEmpty ? 'Untitled Ad' : t;
}

String adDescription(Map<String, dynamic> a) =>
    (a['description'] ?? '').toString().trim();
String adType(Map<String, dynamic> a) =>
    a['type'] == 'video' ? 'video' : 'image';

/// Missing `isActive` counts as active (backend default).
bool adActive(Map<String, dynamic> a) => a['isActive'] != false;
int adCount(dynamic v) =>
    v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0;

String adFileUrl(Map<String, dynamic> a) {
  final url = (a['fileUrl'] ?? '').toString().trim();
  if (url.isEmpty || url.startsWith('http://') || url.startsWith('https://')) {
    return url;
  }
  return url.startsWith('/')
      ? '${ApiConstants.imageBaseUrl}$url'
      : '${ApiConstants.imageBaseUrl}/$url';
}

String adDate(dynamic d) {
  final p = d == null ? null : DateTime.tryParse(d.toString());
  return p == null ? '—' : DateFormat('dd MMM yyyy').format(p.toLocal());
}

String formatBytes(int bytes) {
  if (bytes >= 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  if (bytes >= 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  return '$bytes B';
}

class AdStats {
  const AdStats({
    required this.total,
    required this.active,
    required this.images,
    required this.videos,
  });
  final int total, active, images, videos;
}

AdStats adStats(List<Map<String, dynamic>> ads) => AdStats(
  total: ads.length,
  active: ads.where(adActive).length,
  images: ads.where((a) => adType(a) == 'image').length,
  videos: ads.where((a) => adType(a) == 'video').length,
);

/// Title / description search plus type filter ('all' | 'image' | 'video').
List<Map<String, dynamic>> filterAds(
  List<Map<String, dynamic>> ads, {
  String query = '',
  String type = 'all',
}) {
  final q = query.trim().toLowerCase();
  return ads.where((a) {
    if (type != 'all' && adType(a) != type) return false;
    if (q.isEmpty) return true;
    return adTitle(a).toLowerCase().contains(q) ||
        adDescription(a).toLowerCase().contains(q);
  }).toList();
}

String mediaHint(String type) => type == 'image'
    ? 'Supported formats: JPG, PNG, WebP (Max: 10 MB)'
    : 'Supported formats: MP4, MOV, WebM (Max: 100 MB)';

/// Error for a picked file, or null when it can be uploaded.
String? mediaError(String type, String fileName, int size) {
  final dot = fileName.lastIndexOf('.');
  final ext = dot < 0 ? '' : fileName.substring(dot + 1).toLowerCase();
  final allowed = type == 'image' ? kImageExtensions : kVideoExtensions;
  if (ext.isNotEmpty && !allowed.contains(ext)) {
    return type == 'image'
        ? 'Choose a JPG, PNG or WebP image'
        : 'Choose an MP4, MOV or WebM video';
  }
  final max = type == 'image' ? kMaxImageBytes : kMaxVideoBytes;
  if (size > max) {
    return 'File is too large (max ${type == 'image' ? '10' : '100'} MB)';
  }
  if (size <= 0) return 'The selected file is empty';
  return null;
}
