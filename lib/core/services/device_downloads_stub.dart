import 'dart:typed_data';

/// Non-web stub for browser file downloads.
Future<void> triggerWebBrowserDownload(
  Uint8List bytes,
  String fileName,
  String mimeType,
) async {
  throw UnsupportedError('Web browser download is only supported on Web.');
}
