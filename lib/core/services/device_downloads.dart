import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:open_file/open_file.dart';
import 'package:path_provider/path_provider.dart';

import 'device_downloads_stub.dart'
    if (dart.library.html) 'device_downloads_web.dart';

/// Where a downloaded file ended up.
class SavedDownload {
  const SavedDownload({
    required this.fileName,
    required this.location,
    required this.openTarget,
    this.mimeType = 'application/pdf',
  });

  final String fileName;

  /// Human readable folder, e.g. "Downloads" or "browser downloads".
  final String location;

  /// content:// URI (Android 10+) or file path, used by [DeviceDownloads.open].
  final String openTarget;

  /// MIME type used when opening the saved file on Android.
  final String mimeType;
}

/// Saves files straight to the device's Downloads folder (or browser download on Web).
///
/// Android 10+ writes through MediaStore (no permission needed); Android 8–9
/// asks once for storage permission and writes to the Downloads directory.
/// Desktop platforms save into the app's documents folder.
class DeviceDownloads {
  DeviceDownloads._();

  static const MethodChannel _channel = MethodChannel(
    'com.acczite.nutraite/downloads',
  );

  /// Test hook: replaces the platform save.
  @visibleForTesting
  static Future<SavedDownload> Function(
    Uint8List bytes,
    String fileName,
    String mimeType,
  )? debugSaveOverride;

  /// Makes a readable, filesystem-safe file name: "Plan Name - Member.pdf".
  static String safeFileName(String base, {String extension = 'pdf'}) {
    final cleaned = base
        .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]+'), '-')
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'-{2,}'), '-')
        .trim();
    final trimmed = cleaned.length > 80
        ? cleaned.substring(0, 80).trim()
        : cleaned;
    return '${trimmed.isEmpty ? 'download' : trimmed}.$extension';
  }

  static Future<SavedDownload> save(
    Uint8List bytes,
    String fileName, {
    String mimeType = 'application/pdf',
  }) async {
    final override = debugSaveOverride;
    if (override != null) return override(bytes, fileName, mimeType);

    if (kIsWeb) {
      await triggerWebBrowserDownload(bytes, fileName, mimeType);
      return SavedDownload(
        fileName: fileName,
        location: 'browser downloads',
        openTarget: '',
        mimeType: mimeType,
      );
    }

    if (Platform.isAndroid) {
      final result = await _channel.invokeMapMethod<String, dynamic>(
        'saveToDownloads',
        {
          'bytes': bytes,
          'fileName': fileName,
          'mimeType': mimeType,
        },
      );
      return SavedDownload(
        fileName: (result?['fileName'] ?? fileName).toString(),
        location: 'Downloads',
        openTarget: (result?['uri'] ?? '').toString(),
        mimeType: mimeType,
      );
    }

    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/$fileName');
    await file.writeAsBytes(bytes, flush: true);
    return SavedDownload(
      fileName: fileName,
      location: 'app documents',
      openTarget: file.path,
      mimeType: mimeType,
    );
  }

  /// Opens a saved file in the user's viewer (only when they ask to).
  static Future<void> open(SavedDownload saved) async {
    if (saved.openTarget.isEmpty) return;
    if (!kIsWeb &&
        Platform.isAndroid &&
        saved.openTarget.startsWith('content://')) {
      await _channel.invokeMethod<void>('openDownload', {
        'uri': saved.openTarget,
        'mimeType': saved.mimeType,
      });
      return;
    }
    await OpenFile.open(saved.openTarget);
  }
}
