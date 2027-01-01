import 'package:nutraite/core/brand/brand.dart';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/constants/api_constants.dart';
import '../../core/services/api_service.dart';

/// Where an uploaded letterhead image sits on an A4 page and where its printed
/// header ends, in millimetres.
///
/// A port of `detectLetterheadSafeLayout` in the web's `NutraPlanList.jsx` and
/// `NutraMemberProgressReport.jsx`, constants and all, so the app's PDFs put
/// the content exactly where the web's do.
class LetterheadLayout {
  const LetterheadLayout({
    required this.drawX,
    required this.drawY,
    required this.drawWidth,
    required this.drawHeight,
    required this.headerBottom,
    required this.contentTop,
    required this.contentBottom,
  });

  /// The image is drawn whole ("contain") and centred on the page.
  final double drawX;
  final double drawY;
  final double drawWidth;
  final double drawHeight;

  /// Where the letterhead's own printed header ends.
  final double headerBottom;
  final double contentTop;
  final double contentBottom;
}

/// The organisation's Branding settings from `/api/hr/settings`, loaded the
/// way the web's `getNutraBranding` loads them for its PDFs.
///
/// The letterhead behaviour follows the upload alone, as on the web:
/// * a letterhead image uploaded: it is drawn behind every page;
/// * none: the page stays blank and the content is inset by
///   [letterheadTopMm] and [letterheadBottomMm], so it can be printed onto
///   paper that already carries the clinic's letterhead.
class NutraBranding {
  NutraBranding({
    this.companyName = 'Organization',
    this.brandPrimaryColor = '#0f766e',
    this.footerText = '',
    this.letterheadTopMm = 45,
    this.letterheadBottomMm = 25,
    this.mealPlanMetricsDisplay = 'both',
    this.letterheadUrl = '',
    this.letterheadImage,
    this.letterheadLayout,
    this.logoUrl = '',
    this.settings = const <String, dynamic>{},
  });

  final String companyName;
  final String brandPrimaryColor;
  final String footerText;
  final double letterheadTopMm;
  final double letterheadBottomMm;
  final String mealPlanMetricsDisplay;

  /// The uploaded letterhead, as saved in the settings.
  final String letterheadUrl;

  /// The letterhead ready for the PDF (JPEG or PNG), or null for content only.
  final Uint8List? letterheadImage;

  /// Null when the image could not be measured; the web then draws it over
  /// the whole page and uses fixed margins.
  final LetterheadLayout? letterheadLayout;
  final String logoUrl;

  /// Everything `/api/hr/settings` returned.
  final Map<String, dynamic> settings;

  bool get hasLetterhead => letterheadImage != null;

  /// The brand colour, or the web's fallback teal when it is not a 6-digit hex.
  PdfColor get primaryColor {
    final match = RegExp(r'^#?([a-f\d]{2})([a-f\d]{2})([a-f\d]{2})$', caseSensitive: false)
        .firstMatch(brandPrimaryColor);
    if (match == null) return const PdfColor.fromInt(BrandHex.staffDeep);
    int part(int i) => int.parse(match.group(i)!, radix: 16);
    return PdfColor.fromInt(0xFF000000 | (part(1) << 16) | (part(2) << 8) | part(3));
  }

  /// Reads the settings and downloads the letterhead image.
  ///
  /// Throws when a letterhead is set but cannot be downloaded or read, so the
  /// caller can use the server's PDF (which draws it) instead of printing a
  /// document without the letterhead.
  static Future<NutraBranding> load() async {
    final res = await ApiService.get(ApiConstants.hrSettings);
    final body = res.data;
    final settings = (body is Map && body['status'] == 1 && body['data'] is Map)
        ? Map<String, dynamic>.from(body['data'] as Map)
        : <String, dynamic>{};
    return fromSettings(settings);
  }

  static Future<NutraBranding> fromSettings(
    Map<String, dynamic> settings, {
    Future<Uint8List> Function(String url)? fetchImage,
  }) async {
    String text(dynamic v) => (v ?? '').toString().trim();
    String firstText(List<dynamic> values, String fallback) {
      for (final v in values) {
        if (text(v).isNotEmpty) return text(v);
      }
      return fallback;
    }

    // Number(x ?? default) || 0, as the web reads the two margins.
    double mm(dynamic value, double fallback) {
      if (value == null) return fallback;
      final parsed = value is num ? value.toDouble() : double.tryParse(text(value));
      return (parsed == null || parsed.isNaN) ? 0 : parsed;
    }

    final features = settings['nutraFeatures'];
    final letterheadUrl = text(settings['letterheadBgUrl']);

    Uint8List? image;
    LetterheadLayout? layout;
    if (letterheadUrl.isNotEmpty) {
      final prepared = await _prepareLetterhead(letterheadUrl, fetchImage ?? _download);
      image = prepared.bytes;
      layout = prepared.layout;
    }

    return NutraBranding(
      companyName: firstText([settings['organizationName'], settings['companyName']], 'Organization'),
      brandPrimaryColor: firstText([settings['brandPrimaryColor']], '#0f766e'),
      footerText: text(settings['footerText']),
      letterheadTopMm: mm(settings['letterheadTopMm'], 45),
      letterheadBottomMm: mm(settings['letterheadBottomMm'], 25),
      mealPlanMetricsDisplay:
          firstText([features is Map ? features['mealPlanMetricsDisplay'] : null], 'both'),
      letterheadUrl: letterheadUrl,
      letterheadImage: image,
      letterheadLayout: layout,
      logoUrl: text(settings['logoUrl']),
      settings: settings,
    );
  }

  /// Full address of an uploaded file, as the app shows it elsewhere.
  static String assetUrl(String url) {
    if (url.startsWith('http://') || url.startsWith('https://')) return url;
    return '${ApiConstants.imageBaseUrl}${url.startsWith('/') ? '' : '/'}$url';
  }

  static Future<Uint8List> _download(String url) => downloadAsset(url);

  /// Downloads an uploaded file (letterhead, logo, progress photo).
  static Future<Uint8List> downloadAsset(String url) async {
    final res = await ApiService.download(assetUrl(url), receiveTimeout: const Duration(seconds: 45));
    final data = res.data;
    if (data == null || data.isEmpty) throw Exception('The image is empty');
    return Uint8List.fromList(data);
  }

  /// A downloaded picture ready for a PDF, with its size in pixels, or null
  /// when it cannot be read (the web then prints "Unable to load ...").
  static Future<PdfPicture?> preparePicture(Uint8List raw, {int maxWidthPx = _maxWidthPx}) async {
    final decoded = await _decode(raw);
    if (decoded == null) return null;
    final width = decoded.width;
    final height = decoded.height;
    decoded.dispose();
    if (width <= 0 || height <= 0) return null;
    final bytes = await _forPdf(raw, width, maxWidthPx: maxWidthPx);
    final scale = width > maxWidthPx ? maxWidthPx / width : 1.0;
    return PdfPicture(bytes, (width * scale).round(), (height * scale).round());
  }

  // One letterhead per address for the whole session: a new upload gets a new
  // address, so a stale picture cannot be printed.
  static final Map<String, _PreparedLetterhead> _cache = {};

  @visibleForTesting
  static void clearCache() => _cache.clear();

  static Future<_PreparedLetterhead> _prepareLetterhead(
    String url,
    Future<Uint8List> Function(String url) fetch,
  ) async {
    final cached = _cache[url];
    if (cached != null) return cached;

    final raw = await fetch(url);
    final decoded = await _decode(raw);
    if (decoded == null) {
      throw Exception('The letterhead image could not be read');
    }
    final width = decoded.width;
    final height = decoded.height;
    decoded.dispose();

    LetterheadLayout? layout;
    try {
      layout = await detectLayout(raw, width, height);
    } catch (e) {
      debugPrint('[Letterhead] could not measure the letterhead, using fixed margins: $e');
    }

    final prepared = _PreparedLetterhead(await _forPdf(raw, width), layout);
    _cache[url] = prepared;
    return prepared;
  }

  static Future<ui.Image?> _decode(Uint8List bytes, {int? width, int? height}) async {
    try {
      final codec = await ui.instantiateImageCodec(bytes, targetWidth: width, targetHeight: height);
      final frame = await codec.getNextFrame();
      codec.dispose();
      return frame.image;
    } catch (_) {
      return null;
    }
  }

  // A full-page letterhead scanned at 300 dpi is about 2500 x 3500 pixels.
  // 200 dpi prints just as well and keeps the PDF small and quick to build.
  static const int _maxWidthPx = 1654;

  /// JPEG and PNG go into the PDF as they are; other formats (WebP and so on)
  /// and very large pictures become a PNG.
  static Future<Uint8List> _forPdf(Uint8List raw, int width, {int maxWidthPx = _maxWidthPx}) async {
    final isJpeg = raw.length > 2 && raw[0] == 0xFF && raw[1] == 0xD8;
    final isPng = raw.length > 8 && raw[0] == 0x89 && raw[1] == 0x50 && raw[2] == 0x4E && raw[3] == 0x47;
    if ((isJpeg || isPng) && width <= maxWidthPx) return raw;
    final image = await _decode(raw, width: math.min(width, maxWidthPx));
    if (image == null) return raw;
    try {
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      return png == null ? raw : png.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }

  /// The web's `detectLetterheadSafeLayout`: shrinks the picture to 420 pixels
  /// wide, finds the background colour from the corners, then looks for where
  /// the printed header stops and the printed footer starts.
  static Future<LetterheadLayout> detectLayout(
    Uint8List bytes,
    int imageWidthPx,
    int imageHeightPx, {
    double pageWidth = 210,
    double pageHeight = 297,
  }) async {
    final imageWidth = imageWidthPx > 0 ? imageWidthPx : 1;
    final imageHeight = imageHeightPx > 0 ? imageHeightPx : 1;
    final scale = math.min(pageWidth / imageWidth, pageHeight / imageHeight);
    final drawWidth = imageWidth * scale;
    final drawHeight = imageHeight * scale;
    final drawX = (pageWidth - drawWidth) / 2;
    final drawY = (pageHeight - drawHeight) / 2;

    const sampleWidth = 420;
    final sampleHeight = math.max(420, _jsRound((imageHeight / imageWidth) * sampleWidth));

    LetterheadLayout fixed() => LetterheadLayout(
          drawX: drawX,
          drawY: drawY,
          drawWidth: drawWidth,
          drawHeight: drawHeight,
          headerBottom: 110,
          contentTop: 178,
          contentBottom: pageHeight - 64,
        );

    final sample = await _decode(bytes, width: sampleWidth, height: sampleHeight);
    if (sample == null) return fixed();
    final ByteData? data;
    try {
      data = await sample.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
    } finally {
      sample.dispose();
    }
    if (data == null) return fixed();
    final pixels = data.buffer.asUint8List();

    final background = _backgroundReference(pixels, sampleWidth, sampleHeight);
    final rowDensity = _rowDensity(pixels, sampleWidth, sampleHeight, background);

    final headerSearchLimit = (sampleHeight * 0.42).floor();
    final footerSearchStart = (sampleHeight * 0.72).floor();
    const rowThreshold = 0.022;
    const quietThreshold = 0.008;

    var lastBusyHeaderRow = -1;
    for (var i = 0; i < headerSearchLimit; i++) {
      if (rowDensity[i] > rowThreshold) lastBusyHeaderRow = i;
    }

    var quietRun = 0;
    var headerBreakRow = -1;
    for (var i = (sampleHeight * 0.12).floor(); i < headerSearchLimit; i++) {
      if (rowDensity[i] < quietThreshold) {
        quietRun++;
        if (quietRun >= 14) {
          headerBreakRow = i - quietRun + 1;
          break;
        }
      } else {
        quietRun = 0;
      }
    }

    var firstBusyFooterRow = sampleHeight;
    for (var i = footerSearchStart; i < sampleHeight; i++) {
      if (rowDensity[i] > rowThreshold) {
        firstBusyFooterRow = i;
        break;
      }
    }

    final detectedHeaderRow = math.max(
      headerBreakRow > -1 ? headerBreakRow : 0,
      lastBusyHeaderRow > -1 ? lastBusyHeaderRow + 18 : 0,
    );
    final safeHeaderRow = jsClamp(
      detectedHeaderRow.toDouble(),
      _jsRound(sampleHeight * 0.22).toDouble(),
      _jsRound(sampleHeight * 0.38).toDouble(),
    );
    final safeFooterRow = jsClamp(
      (firstBusyFooterRow - 14).toDouble(),
      _jsRound(sampleHeight * 0.78).toDouble(),
      _jsRound(sampleHeight * 0.94).toDouble(),
    );

    final mappedContentTop = drawY + ((safeHeaderRow / sampleHeight) * drawHeight) + 16;
    final mappedContentBottom = drawY + ((safeFooterRow / sampleHeight) * drawHeight) - 16;
    final contentTop = jsClamp(mappedContentTop, 155, pageHeight * 0.46);
    final contentBottom = jsClamp(mappedContentBottom, pageHeight * 0.62, pageHeight - 54);

    final rawHeaderBottom = lastBusyHeaderRow > 0
        ? drawY + ((lastBusyHeaderRow / sampleHeight) * drawHeight)
        : drawY + ((safeHeaderRow / sampleHeight) * drawHeight) * 0.65;

    final tooShort = contentBottom - contentTop < 300;
    return LetterheadLayout(
      drawX: drawX,
      drawY: drawY,
      drawWidth: drawWidth,
      drawHeight: drawHeight,
      headerBottom: rawHeaderBottom,
      contentTop: tooShort ? 178 : contentTop,
      contentBottom: tooShort ? pageHeight - 64 : contentBottom,
    );
  }

  static List<double> _backgroundReference(Uint8List px, int width, int height) {
    final size = math.max(8, _jsRound(math.min(width, height) * 0.04));
    final zones = [
      [0, 0],
      [width - size, 0],
      [0, height - size],
      [width - size, height - size],
    ];
    var r = 0.0, g = 0.0, b = 0.0;
    var count = 0;
    for (final zone in zones) {
      for (var y = zone[1]; y < zone[1] + size; y++) {
        for (var x = zone[0]; x < zone[0] + size; x++) {
          final i = (y * width + x) * 4;
          r += px[i];
          g += px[i + 1];
          b += px[i + 2];
          count++;
        }
      }
    }
    return count == 0 ? [255, 255, 255] : [r / count, g / count, b / count];
  }

  static List<double> _rowDensity(Uint8List px, int width, int height, List<double> background) {
    final xStart = (width * 0.1).floor();
    final xEnd = (width * 0.9).ceil();
    final bandWidth = math.max(1, xEnd - xStart);
    final rows = List<double>.filled(height, 0);

    for (var y = 0; y < height; y++) {
      var busy = 0;
      for (var x = xStart; x < xEnd; x++) {
        final i = ((y * width) + x) * 4;
        if (px[i + 3] < 24) continue;
        final r = px[i], g = px[i + 1], b = px[i + 2];
        final distance = math.sqrt(
          math.pow(r - background[0], 2) + math.pow(g - background[1], 2) + math.pow(b - background[2], 2),
        );
        final luminance = (0.2126 * r) + (0.7152 * g) + (0.0722 * b);
        final saturation = math.max(r, math.max(g, b)) - math.min(r, math.min(g, b));
        if (distance > 32 || luminance < 220 || (distance > 18 && saturation > 18)) busy++;
      }
      rows[y] = busy / bandWidth;
    }

    return List<double>.generate(height, (index) {
      var total = 0.0;
      var count = 0;
      for (var offset = -4; offset <= 4; offset++) {
        final target = index + offset;
        if (target < 0 || target >= height) continue;
        total += rows[target];
        count++;
      }
      return count == 0 ? 0 : total / count;
    });
  }

  /// `Math.min(Math.max(value, min), max)`: unlike `num.clamp` it allows
  /// min > max, which the web's layout code relies on.
  static double jsClamp(double value, double min, double max) => math.min(math.max(value, min), max);

  static int _jsRound(num value) => (value + 0.5).floor();
}

class _PreparedLetterhead {
  const _PreparedLetterhead(this.bytes, this.layout);
  final Uint8List bytes;
  final LetterheadLayout? layout;
}

/// JPEG or PNG bytes for a PDF and the picture's size in pixels.
class PdfPicture {
  const PdfPicture(this.bytes, this.width, this.height);
  final Uint8List bytes;
  final int width;
  final int height;
}

// -----------------------------------------------------------------------------
// Values written the way the web's JavaScript writes them, so the PDFs' text
// matches the web's.

/// JS truthiness, for the web's `a || b` chains.
bool jsTruthy(dynamic v) {
  if (v == null || v == false) return false;
  if (v is num) return v != 0 && !v.isNaN;
  if (v is String) return v.isNotEmpty;
  return true;
}

/// `a || b || c`: the first truthy value, else the last.
dynamic jsOr(List<dynamic> values) {
  for (final v in values.take(values.length - 1)) {
    if (jsTruthy(v)) return v;
  }
  return values.last;
}

/// `String(v)` / a template literal: 2000.0 prints as 2000, -0 as 0, lists
/// join with ",".
String jsString(dynamic v) {
  if (v == null) return 'null';
  if (v is num) {
    if (v.isNaN) return 'NaN';
    return v == v.truncateToDouble() && v.abs() < 1e15 ? v.toInt().toString() : v.toString();
  }
  if (v is List) return v.map((e) => e == null ? '' : jsString(e)).join(',');
  return v.toString();
}

/// `new Date(v).toLocaleDateString('en-GB')`: dd/mm/yyyy in local time.
String jsDateGb(dynamic v) {
  final d = DateTime.tryParse((v ?? '').toString().trim())?.toLocal();
  if (d == null) return 'Invalid Date';
  return ddmmyyyy(d);
}

String ddmmyyyy(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

/// The PDFs' font: Helvetica, as on the web, borrowing the characters it
/// lacks (curly quotes, dashes, the rupee sign) from the app's Roboto.
Future<pw.ThemeData?> nutraPdfTheme() async {
  try {
    final data = await rootBundle.load('assets/fonts/roboto-regular.ttf');
    return pw.ThemeData.withFont(fontFallback: [pw.Font.ttf(data)]);
  } catch (e) {
    debugPrint('[NutraPdf] fallback font not loaded: $e');
    return null;
  }
}

/// Millimetres to PDF points.
double mmToPt(double mm) => mm * PdfPageFormat.mm;

/// Helvetica's ascent in the pdf package (Helvetica-Bold's is taller), used
/// to put a line of text on the same baseline as the web's jsPDF.
double helveticaAscentMm(double fontSizePt, {bool bold = false}) =>
    fontSizePt * (bold ? 0.962 : 0.931) / PdfPageFormat.mm;

/// A line of text whose baseline sits [baselineMm] below [topMm] on the page.
pw.Widget textAtBaseline(
  String text, {
  required double baselineMm,
  required pw.TextStyle style,
  double? leftMm,
  double? rightMm,
  double? widthMm,
  pw.TextAlign align = pw.TextAlign.left,
}) {
  final size = style.fontSize ?? 10;
  return pw.Positioned(
    left: leftMm == null ? null : mmToPt(leftMm),
    right: rightMm == null ? null : mmToPt(rightMm),
    top: mmToPt(baselineMm - helveticaAscentMm(size, bold: style.fontWeight == pw.FontWeight.bold)),
    child: widthMm == null
        ? pw.Text(text, style: style, textAlign: align)
        : pw.SizedBox(width: mmToPt(widthMm), child: pw.Text(text, style: style, textAlign: align)),
  );
}

/// The letterhead image drawn behind a page, as the web's `addImage` does.
pw.Widget letterheadBackground(NutraBranding branding, {double pageWidth = 210, double pageHeight = 297}) {
  final image = branding.letterheadImage;
  if (image == null) return pw.SizedBox();
  final layout = branding.letterheadLayout;
  return pw.FullPage(
    ignoreMargins: true,
    child: pw.Stack(children: [
      pw.Positioned(
        left: mmToPt(layout?.drawX ?? 0),
        top: mmToPt(layout?.drawY ?? 0),
        child: pw.Image(
          pw.MemoryImage(image),
          width: mmToPt(layout?.drawWidth ?? pageWidth),
          height: mmToPt(layout?.drawHeight ?? pageHeight),
          fit: pw.BoxFit.fill,
        ),
      ),
    ]),
  );
}
