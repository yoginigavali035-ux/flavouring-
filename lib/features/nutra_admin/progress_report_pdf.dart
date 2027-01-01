import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/constants/api_constants.dart';
import '../../core/services/api_service.dart';
import '../../core/services/device_downloads.dart';
import 'jspdf_helvetica_metrics.dart';
import 'nutra_letterhead.dart';

/// What [ProgressReportPdf.download] saved.
class ProgressReportDownload {
  const ProgressReportDownload(this.saved, {this.letterheadFailed = false});
  final SavedDownload saved;

  /// The letterhead image could not be downloaded, so the report was printed
  /// with the coloured band instead, as the web does.
  final bool letterheadFailed;
}

/// The member's "Health Progress Report" PDF, built on the phone exactly as
/// the web builds it (`handleDownloadPDF` in `NutraMemberProgressReport.jsx`,
/// jsPDF + jspdf-autotable): same sections, tables, page breaks and letterhead.
///
/// * Letterhead image uploaded in Branding: drawn behind every page.
/// * None: a band in the brand colour with the logo, name, address and
///   contact details, as on the web (this report ignores the Branding top
///   and bottom space, like the web's).
///
/// The one difference: the web prints "Page N" and "Page N of M" on top of
/// each other; the app prints "Page N of M" once.
class ProgressReportPdf {
  static const double _pageW = 210;
  static const double _pageH = 297;
  static const double _contentX = 16;
  static const double _contentW = _pageW - (_contentX * 2);

  static const _measFields = [
    ['waist', 'Waist'],
    ['hip', 'Hip'],
    ['chest', 'Chest'],
    ['neck', 'Neck'],
    ['thigh', 'Thigh'],
    ['calf', 'Calf'],
    ['muac', 'MUAC'],
  ];

  /// `/nutra/{admin|trainer}/members/:id/progress-report` → `{member, history, summary}`.
  static Future<Map<String, dynamic>> fetchReport(String memberId, {bool isTrainer = false}) async {
    final res = await ApiService.get(isTrainer
        ? ApiConstants.nutraTrainerMemberProgressReport(memberId)
        : ApiConstants.nutraMemberProgressReport(memberId));
    final body = res.data;
    if (body is Map && body['success'] == true && body['data'] is Map) {
      return Map<String, dynamic>.from(body['data'] as Map);
    }
    final message = body is Map ? body['message']?.toString() : null;
    throw Exception(message == null || message.isEmpty ? 'Could not load the progress report' : message);
  }

  /// The Branding settings. As on the web, a letterhead that cannot be
  /// downloaded is left out and the report gets the coloured band.
  static Future<(NutraBranding, bool)> loadBranding() async {
    var settings = <String, dynamic>{};
    try {
      final res = await ApiService.get(ApiConstants.hrSettings);
      final body = res.data;
      if (body is Map && body['status'] == 1 && body['data'] is Map) {
        settings = Map<String, dynamic>.from(body['data'] as Map);
      }
    } catch (e) {
      debugPrint('[ProgressReportPdf] branding not loaded: $e');
    }
    try {
      return (await NutraBranding.fromSettings(settings), false);
    } catch (e) {
      debugPrint('[ProgressReportPdf] letterhead not loaded, printing without it: $e');
      final hadLetterhead = jsTruthy(settings['letterheadBgUrl']);
      return (await NutraBranding.fromSettings({...settings, 'letterheadBgUrl': ''}), hadLetterhead);
    }
  }

  /// `Progress_Member_Name_yyyy-mm-dd.pdf`, the date in UTC as the web's
  /// `toISOString()` gives it.
  static String fileNameFor(dynamic memberName, {DateTime? now}) {
    final d = (now ?? DateTime.now()).toUtc();
    final date = '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    final name = jsString(memberName).replaceAll(RegExp(r'\s+'), '_');
    return DeviceDownloads.safeFileName('Progress_${name}_$date');
  }

  /// Fetches the report, builds the PDF and saves it to the device.
  static Future<ProgressReportDownload> download(String memberId, {bool isTrainer = false}) async {
    final data = await fetchReport(memberId, isTrainer: isTrainer);
    final history = data['history'];
    if (history is! List || history.isEmpty) {
      throw Exception('No progress entries recorded yet, so there is nothing to export.');
    }
    final (branding, letterheadFailed) = await loadBranding();
    final bytes = await build(data, branding: branding);
    final member = data['member'] is Map ? data['member'] as Map : const {};
    final saved = await DeviceDownloads.save(bytes, fileNameFor(member['name']));
    return ProgressReportDownload(saved, letterheadFailed: letterheadFailed);
  }

  /// Builds the PDF from the `/progress-report` data. [fetchImage] downloads
  /// the logo and the progress photos (tests pass their own).
  static Future<Uint8List> build(
    Map data, {
    required NutraBranding branding,
    Future<Uint8List> Function(String url)? fetchImage,
    DateTime? now,
  }) async {
    final history = data['history'] is List
        ? (data['history'] as List).map((e) => e is Map ? e : const {}).toList()
        : const <Map>[];
    if (history.isEmpty) {
      throw Exception('No progress entries recorded yet, so there is nothing to export.');
    }
    final fetch = fetchImage ?? NutraBranding.downloadAsset;

    Future<PdfPicture?> picture(dynamic url) async {
      if (!jsTruthy(url)) return null;
      try {
        return await NutraBranding.preparePicture(await fetch(url.toString()), maxWidthPx: 1200);
      } catch (e) {
        debugPrint('[ProgressReportPdf] picture not loaded ($url): $e');
        return null;
      }
    }

    final settings = branding.settings;
    final logo = !branding.hasLetterhead ? await picture(settings['logoUrl']) : null;
    final photos = <String, PdfPicture?>{};
    for (final entry in history) {
      for (final key in const ['beforePhotoUrl', 'afterPhotoUrl']) {
        final url = entry[key];
        if (jsTruthy(url) && !photos.containsKey(url.toString())) {
          photos[url.toString()] = await picture(url);
        }
      }
    }

    final writer = _ReportWriter(
      data: data,
      history: history,
      settings: settings,
      branding: branding,
      logo: logo,
      photos: photos,
      now: now ?? DateTime.now(),
    );
    writer.write();
    return writer.save(await nutraPdfTheme());
  }
}

// -----------------------------------------------------------------------------
// A small jsPDF: pages of text, shapes and pictures in millimetres, top-down.

const double _sf = 72 / 25.4; // jsPDF's scale factor for millimetres
const double _lineHeightFactor = 1.15;

enum _Align { left, center, right }

class _Style {
  const _Style(this.size, this.color, {this.bold = false});
  final double size;
  final PdfColor color;
  final bool bold;
}

class _TextOp {
  const _TextOp(this.text, this.x, this.y, this.style, this.align);
  final String text;
  final double x;
  final double y;
  final _Style style;
  final _Align align;
}

class _ImageOp {
  const _ImageOp(this.bytes, this.x, this.y, this.w, this.h);
  final Uint8List bytes;
  final double x;
  final double y;
  final double w;
  final double h;
}

abstract class _ShapeOp {
  /// [k] is points per mm, [pageH] the page height in points.
  void paint(PdfGraphics g, double k, double pageH);
}

class _RectOp implements _ShapeOp {
  const _RectOp(this.x, this.y, this.w, this.h, {this.fill, this.stroke, this.lineWidth = 0});
  final double x, y, w, h;
  final PdfColor? fill;
  final PdfColor? stroke;
  final double lineWidth;

  @override
  void paint(PdfGraphics g, double k, double pageH) {
    void path() => g.drawRect(x * k, pageH - (y + h) * k, w * k, h * k);
    if (fill != null) {
      g.setFillColor(fill);
      path();
      g.fillPath();
    }
    if (stroke != null && lineWidth > 0) {
      g
        ..setStrokeColor(stroke)
        ..setLineWidth(lineWidth * k);
      path();
      g.strokePath();
    }
  }
}

class _LineOp implements _ShapeOp {
  const _LineOp(this.x1, this.y1, this.x2, this.y2, this.color, this.width);
  final double x1, y1, x2, y2;
  final PdfColor color;
  final double width;

  @override
  void paint(PdfGraphics g, double k, double pageH) {
    g
      ..setStrokeColor(color)
      ..setLineWidth(width * k)
      ..moveTo(x1 * k, pageH - y1 * k)
      ..lineTo(x2 * k, pageH - y2 * k)
      ..strokePath();
  }
}

class _RoundRectOp implements _ShapeOp {
  const _RoundRectOp(this.x, this.y, this.w, this.h, this.r, this.color, this.width);
  final double x, y, w, h, r;
  final PdfColor color;
  final double width;

  @override
  void paint(PdfGraphics g, double k, double pageH) {
    g
      ..setStrokeColor(color)
      ..setLineWidth(width * k)
      ..drawRRect(x * k, pageH - (y + h) * k, w * k, h * k, r * k, r * k)
      ..strokePath();
  }
}

class _Page {
  _ImageOp? background;
  final shapes = <_ShapeOp>[];
  final images = <_ImageOp>[];
  final texts = <_TextOp>[];

  /// Something besides the letterhead, footer and page number is on it.
  bool hasContent = false;
}

/// Helvetica's character widths, measured exactly as jsPDF measures them
/// (its rounded widths and kerning), so lines wrap where the web's do.
class _Metrics {
  const _Metrics._();
  static const _Metrics instance = _Metrics._();

  /// Widths in em of each UTF-16 unit, as jsPDF's `getCharWidthsArray`.
  List<double> charWidths(String s, bool bold, {bool kerning = true}) {
    final widths = bold ? jsPdfHelveticaBoldWidths : jsPdfHelveticaRegularWidths;
    final kerns = bold ? jsPdfHelveticaBoldKerning : jsPdfHelveticaRegularKerning;
    final fallback = bold ? jsPdfHelveticaBoldDefaultWidth : jsPdfHelveticaRegularDefaultWidth;
    var prior = 0;
    final out = <double>[];
    for (final code in s.codeUnits) {
      final width = widths[code];
      final pairs = kerning ? kerns[code] : null;
      final kern = pairs == null ? null : pairs[prior];
      out.add(((width == null || width == 0) ? fallback : width) / 100 + (kern == null ? 0 : kern / -100));
      prior = code;
    }
    return out;
  }

  /// `doc.getTextWidth(s)` in mm.
  ///
  /// jsPDF leaves kerning out when it centres or right-aligns text.
  double width(String s, double size, bool bold, {bool kerning = true}) =>
      charWidths(s, bold, kerning: kerning).fold<double>(0, (a, b) => a + b) * size / _sf;

  /// jsPDF's `splitTextToSize`: word wrap to [maxLenMm], splitting words
  /// that are longer than a line.
  List<String> split(List<String> paragraphs, double maxLenMm, double size, bool bold) {
    final maxLen = _sf * maxLenMm / size;
    final space = charWidths(' ', bold).first;
    final out = <String>[];
    for (final text in paragraphs) {
      var line = <String?>[];
      final lines = <List<String?>>[line];
      var lineLength = 0.0;
      var separator = 0.0;
      for (final word in text.split(' ')) {
        final widths = charWidths(word, bold);
        var wordLength = widths.fold<double>(0, (a, b) => a + b);
        if (lineLength + separator + wordLength > maxLen) {
          if (wordLength > maxLen) {
            final parts = _splitLongWord(word, widths, maxLen - (lineLength + separator), maxLen);
            line.add(parts.removeAt(0));
            line = [parts.isEmpty ? null : parts.removeLast()];
            while (parts.isNotEmpty) {
              lines.add([parts.removeAt(0)]);
            }
            final kept = line.first?.length ?? 0;
            wordLength = widths.sublist(word.length - kept).fold<double>(0, (a, b) => a + b);
          } else {
            line = [word];
          }
          lines.add(line);
          lineLength = wordLength;
          separator = space;
        } else {
          line.add(word);
          lineLength += separator + wordLength;
          separator = space;
        }
      }
      out.addAll(lines.map((l) => l.map((w) => w ?? '').join(' ')));
    }
    return out;
  }

  static List<String> _splitLongWord(String word, List<double> widths, double firstLineMax, double max) {
    final answer = <String>[];
    var i = 0;
    var working = 0.0;
    while (i != word.length && working + widths[i] < firstLineMax) {
      working += widths[i];
      i++;
    }
    answer.add(word.substring(0, i));
    var start = i;
    working = 0;
    while (i != word.length) {
      if (working + widths[i] > max) {
        answer.add(word.substring(start, i));
        working = 0;
        start = i;
      }
      working += widths[i];
      i++;
    }
    if (start != i) answer.add(word.substring(start, i));
    return answer;
  }
}

// -----------------------------------------------------------------------------
// A port of the parts of jspdf-autotable the report uses ('grid' theme,
// auto column widths, 'linebreak' overflow, page breaks).

class _CellStyle {
  const _CellStyle({
    required this.size,
    required this.padTop,
    required this.padRight,
    required this.padBottom,
    required this.padLeft,
    required this.text,
    required this.line,
    required this.lineWidth,
    this.fill,
    this.bold = false,
  });

  final double size;
  final double padTop, padRight, padBottom, padLeft;
  final PdfColor text;
  final PdfColor line;
  final double lineWidth;
  final PdfColor? fill;
  final bool bold;

  double get padH => padLeft + padRight;
  double get padV => padTop + padBottom;
  double get lineHeight => size / _sf * _lineHeightFactor;

  _CellStyle copyWith({
    double? size,
    double? padTop,
    double? padRight,
    double? padBottom,
    double? padLeft,
    PdfColor? text,
    PdfColor? line,
    double? lineWidth,
    PdfColor? fill,
    bool? bold,
  }) =>
      _CellStyle(
        size: size ?? this.size,
        padTop: padTop ?? this.padTop,
        padRight: padRight ?? this.padRight,
        padBottom: padBottom ?? this.padBottom,
        padLeft: padLeft ?? this.padLeft,
        text: text ?? this.text,
        line: line ?? this.line,
        lineWidth: lineWidth ?? this.lineWidth,
        fill: fill ?? this.fill,
        bold: bold ?? this.bold,
      );
}

class _Cell {
  _Cell(this.lines, this.style);
  List<String> lines;
  final _CellStyle style;
  double contentWidth = 0;
  double minReadableWidth = 0;
  double minWidth = 0;
  double wrappedWidth = 0;
}

class _Row {
  _Row(this.cells);
  final List<_Cell> cells;
  double height = 0;
}

class _Column {
  double wrappedWidth = 0;
  double minWidth = 0;
  double minReadableWidth = 0;
  double width = 0;
}

// -----------------------------------------------------------------------------

class _ReportWriter {
  _ReportWriter({
    required this.data,
    required this.history,
    required this.settings,
    required this.branding,
    required this.logo,
    required this.photos,
    required this.now,
  });

  final Map data;
  final List<Map> history;
  final Map<String, dynamic> settings;
  final NutraBranding branding;
  final PdfPicture? logo;
  final Map<String, PdfPicture?> photos;
  final DateTime now;

  static const _ink = PdfColor.fromInt(0xFF0F172A); // 15,23,42
  static const _slate500 = PdfColor.fromInt(0xFF64748B); // 100,116,139
  static const _slate400 = PdfColor.fromInt(0xFF94A3B8); // 148,163,184
  static const _slate700 = PdfColor.fromInt(0xFF334155); // 51,65,85
  static const _slate200 = PdfColor.fromInt(0xFFE2E8F0); // 226,232,240
  static const _tableLine = PdfColor.fromInt(0xFFDBEAFE); // 219,234,254
  static const _softHead = PdfColor.fromInt(0xFFF8FAFC); // 248,250,252
  static const _darkHead = PdfColor.fromInt(0xFF161C24); // 22,28,36

  final _metrics = _Metrics.instance;
  final _pages = <_Page>[];
  late _Page _page;

  late final bool _hasLetterhead = branding.hasLetterhead;
  late final PdfColor _brand = _hexToRgb(jsOr([settings['brandPrimaryColor'], '#0d9488']));
  late final String _orgName = jsString(jsOr([settings['companyName'], settings['organizationName'], settings['name'], 'Health Centre']));
  late final String _orgAddress = jsString(jsOr([settings['registeredAddress'], settings['corporateAddress'], settings['address'], '']));
  late final String _orgPhone = jsString(jsOr([settings['contactPhone'], settings['phone'], '']));
  late final String _orgEmail = jsString(jsOr([settings['contactEmail'], settings['email'], '']));
  late final String _footerText = jsString(jsOr([
    settings['footerText'],
    [_orgName, _orgPhone, _orgEmail].where((s) => s.isNotEmpty).join('  |  '),
    'Confidential',
  ]));

  // Where the content goes, with the web's sums.
  late final double _contentTop = () {
    if (!_hasLetterhead) return 26.0;
    final layout = branding.letterheadLayout;
    final headerGapTop = layout != null && layout.headerBottom != 0 ? layout.headerBottom + 12 : null;
    return math.max(40.0, math.min(52.0, math.max(headerGapTop ?? 44, layout?.contentTop ?? 178)));
  }();
  late final double _contentBottom = () {
    if (!_hasLetterhead) return 284.0;
    final layout = branding.letterheadLayout;
    return math.min(_pageH - 14, math.max(_pageH - 32, (layout?.contentBottom ?? _pageH - 64) + 4));
  }();

  // autotable's margins.
  static const double _marginX = ProgressReportPdf._contentX + 2;
  late final double _marginTop = _contentTop + 8;
  late final double _marginBottom = _pageH - _contentBottom + 8;

  late final _CellStyle _common = const _CellStyle(
    size: 8,
    padTop: 2.2,
    padRight: 2.4,
    padBottom: 2.2,
    padLeft: 2.4,
    text: _ink,
    line: _tableLine,
    lineWidth: 0.1,
  );

  static const double _pageW = ProgressReportPdf._pageW;
  static const double _pageH = ProgressReportPdf._pageH;
  static const double _contentX = ProgressReportPdf._contentX;
  static const double _contentW = ProgressReportPdf._contentW;

  // ---------------------------------------------------------------------------
  // Values as the web writes them.

  static String _n(dynamic v, [String unit = '']) => v != null ? '${jsString(v)}$unit' : '-';
  static String _chg(dynamic v) => v != null ? '${(v is num && v > 0) ? '+' : ''}${jsString(v)}' : '-';
  static String _dir(dynamic v, bool lowerIsBetter) {
    if (v == null) return '-';
    if (v is num && v == 0) return 'No change';
    final n = v is num ? v : num.tryParse(v.toString()) ?? double.nan;
    return (lowerIsBetter ? n < 0 : n > 0) ? 'Improved' : 'Worsened';
  }

  /// `Number(v)` for the arithmetic the web does on the values.
  static num _num(dynamic v) {
    if (v == null) return 0;
    if (v is num) return v;
    if (v is bool) return v ? 1 : 0;
    final t = v.toString().trim();
    return t.isEmpty ? 0 : (num.tryParse(t) ?? double.nan);
  }

  /// `+(x).toFixed(1)`.
  static num _fixed1(num x) => x.isNaN ? double.nan : double.parse(x.toStringAsFixed(1));

  static String _date(dynamic v) => jsDateGb(v);

  /// The web's `hexToRgb`: 3- or 6-digit hex, read the way `parseInt(x, 16)` does.
  static PdfColor _hexToRgb(dynamic hex) {
    final clean = jsString(jsOr([hex, ''])).replaceFirst('#', '');
    final normalized = clean.length == 3 ? clean.split('').map((c) => '$c$c').join() : clean;
    final source = normalized.isEmpty ? '0d9488' : normalized;
    final match = RegExp(r'^\s*([+-]?)(?:0[xX])?([0-9a-fA-F]+)').firstMatch(source);
    var value = 0;
    if (match != null) {
      final digits = match.group(2)!;
      value = int.parse(digits.length > 15 ? digits.substring(digits.length - 8) : digits, radix: 16);
      if (match.group(1) == '-') value = -value;
    }
    final i32 = value.toSigned(32);
    return PdfColor.fromInt(0xFF000000 | (((i32 >> 16) & 255) << 16) | (((i32 >> 8) & 255) << 8) | (i32 & 255));
  }

  // ---------------------------------------------------------------------------
  // Drawing.

  void _text(String text, double x, double y, _Style style, {_Align align = _Align.left}) {
    _page.texts.add(_TextOp(text, x, y, style, align));
  }

  void _mark() => _page.hasContent = true;

  /// `pdf.addPage()` with the web's page shell drawn on the new page.
  void _addPage() {
    _page = _Page();
    _pages.add(_page);
    _drawPageShell();
  }

  void _drawPageShell() {
    final image = branding.letterheadImage;
    if (_hasLetterhead && image != null) {
      final layout = branding.letterheadLayout;
      _page.background = _ImageOp(
        image,
        layout?.drawX ?? 0,
        layout?.drawY ?? 0,
        layout?.drawWidth ?? _pageW,
        layout?.drawHeight ?? _pageH,
      );
    } else {
      _page.shapes.add(_RectOp(0, 0, _pageW, 34, fill: _brand));
      if (logo != null) _page.images.add(_ImageOp(logo!.bytes, _contentX, 6, 28, 20));
      _text(_orgName, _contentX + 32, 14, const _Style(14, PdfColors.white, bold: true));
      if (_orgAddress.isNotEmpty) {
        _text(_orgAddress.length > 64 ? _orgAddress.substring(0, 64) : _orgAddress, _contentX + 32, 20,
            const _Style(8, PdfColors.white));
      }
      final contact = [_orgPhone, _orgEmail].where((s) => s.isNotEmpty).join('  |  ');
      if (contact.isNotEmpty) _text(contact, _contentX + 32, 25.5, const _Style(8, PdfColors.white));
    }

    // The footer, wrapped to the page width less 36 mm and centred.
    const footerStyle = _Style(7.5, _slate500);
    final lines = _metrics.split(_footerText.split(RegExp(r'\r?\n')), _pageW - 36, footerStyle.size, false);
    for (var i = 0; i < lines.length; i++) {
      _text(lines[i], _pageW / 2, _pageH - 7 + i * footerStyle.size / _sf * _lineHeightFactor, footerStyle,
          align: _Align.center);
    }
  }

  double _ensureSectionSpace(double y, double minHeight) {
    if (y + minHeight <= _contentBottom) return y;
    _addPage();
    return _contentTop + 10;
  }

  double _addSection(String title, double startY) {
    var y = startY;
    if (y > _contentBottom - 16) {
      _addPage();
      y = _contentTop + 10;
    }
    const style = _Style(10.2, _ink, bold: true);
    _text(title, _contentX + 2, y, style);
    final titleWidth = _metrics.width(title, style.size, true);
    _page.shapes.add(_LineOp(
      _contentX + 2,
      y + 1.5,
      _contentX + 2 + math.min(titleWidth + 8, _contentW - 12),
      y + 1.5,
      _brand,
      0.25,
    ));
    _mark();
    return y + 4.5;
  }

  // ---------------------------------------------------------------------------
  // autotable.

  double _autoTable({
    required double startY,
    required List<String> head,
    required List<List<String>> body,
    required _CellStyle style,
    required _CellStyle headStyle,
    Map<int, _CellStyle> columnStyles = const {},
    bool pageBreakAvoid = false,
    bool rowPageBreakAvoid = false,
  }) {
    List<String> lines(String s) => s.split(RegExp(r'\r\n|\r|\n'));
    final headRow = _Row([for (final h in head) _Cell(lines(h), headStyle)]);
    final rows = [
      for (final r in body) _Row([for (var c = 0; c < r.length; c++) _Cell(lines(r[c]), columnStyles[c] ?? style)]),
    ];
    final all = [headRow, ...rows];
    final columns = List.generate(head.length, (_) => _Column());

    // Column widths ('auto').
    double widest(List<String> parts, _CellStyle s) =>
        parts.fold<double>(0, (a, p) => math.max(a, _metrics.width(p, s.size, s.bold)));
    for (final row in all) {
      for (var c = 0; c < columns.length; c++) {
        final cell = row.cells[c];
        final s = cell.style;
        cell.contentWidth = widest(cell.lines, s) + s.padH;
        cell.minReadableWidth = widest(cell.lines.join(' ').split(RegExp(r'[^\S ]+')), s) + s.padH;
        cell.minWidth = 10 / _sf;
        cell.wrappedWidth = math.max(cell.contentWidth, cell.minWidth);
        final column = columns[c];
        column.wrappedWidth = math.max(column.wrappedWidth, cell.wrappedWidth);
        column.minWidth = math.max(column.minWidth, cell.minWidth);
        column.minReadableWidth = math.max(column.minReadableWidth, cell.minReadableWidth);
      }
    }
    var initial = 0.0;
    for (final column in columns) {
      column.width = column.wrappedWidth;
      initial += column.width;
    }
    var resize = (_pageW - 2 * _marginX) - initial;
    if (resize != 0) {
      resize = _resizeColumns(columns, resize, (c) => math.max(c.minReadableWidth, c.minWidth));
    }
    if (resize != 0) {
      _resizeColumns(columns, resize, (c) => c.minWidth);
    }

    // Wrap the text and size the rows.
    for (final row in all) {
      for (var c = 0; c < columns.length; c++) {
        final cell = row.cells[c];
        final s = cell.style;
        cell.lines = _metrics.split(cell.lines, columns[c].width - s.padH + 1 / _sf, s.size, s.bold);
        row.height = math.max(row.height, cell.lines.length * s.lineHeight + s.padV);
      }
    }

    // Draw.
    var minTableBottom = startY + _marginBottom + headRow.height;
    if (pageBreakAvoid) minTableBottom += rows.fold<double>(0, (a, r) => a + r.height);
    var y = startY;
    if (minTableBottom > _pageH) {
      _addPage();
      y = _marginTop;
    }
    y = _printRow(headRow, columns, y);

    double newTablePage() {
      _addPage();
      return _printRow(headRow, columns, _marginTop);
    }

    double printFullRow(_Row row, double y) {
      final remaining = _pageH - y - _marginBottom;
      if (row.height <= remaining) return _printRow(row, columns, y);
      if (_shouldPrintOnCurrentPage(row, remaining, headRow.height, rowPageBreakAvoid)) {
        final remainder = _modifyRowToFit(row, remaining);
        _printRow(row, columns, y);
        return printFullRow(remainder, newTablePage());
      }
      return printFullRow(row, newTablePage());
    }

    for (final row in rows) {
      y = printFullRow(row, y);
    }
    return y;
  }

  static double _resizeColumns(List<_Column> columns, double resizeWidth, double Function(_Column) minWidthOf) {
    final initialResize = resizeWidth;
    final sumWrapped = columns.fold<double>(0, (a, c) => a + c.wrappedWidth);
    for (final column in columns) {
      final suggested = column.width + initialResize * (column.wrappedWidth / sumWrapped);
      final minWidth = minWidthOf(column);
      final newWidth = suggested < minWidth ? minWidth : suggested;
      resizeWidth -= newWidth - column.width;
      column.width = newWidth;
    }
    resizeWidth = (resizeWidth * 1e10 + 0.5).floorToDouble() / 1e10; // Math.round
    if (resizeWidth != 0) {
      final resizable = columns.where((c) => resizeWidth < 0 ? c.width > minWidthOf(c) : true).toList();
      if (resizable.isNotEmpty) resizeWidth = _resizeColumns(resizable, resizeWidth, minWidthOf);
    }
    return resizeWidth;
  }

  bool _shouldPrintOnCurrentPage(_Row row, double remaining, double headHeight, bool rowPageBreakAvoid) {
    final maxRowHeight = _pageH - (_marginTop + _marginBottom) - headHeight;
    final minRowHeight = row.cells.fold<double>(0, (a, c) => math.max(a, c.style.padV + c.style.lineHeight));
    if (minRowHeight > maxRowHeight) return true;
    if (!(minRowHeight < remaining)) return false;
    if (row.height > maxRowHeight) return true;
    if (rowPageBreakAvoid) return false;
    return true;
  }

  /// Splits a row across pages: the lines that fit stay, the rest move on.
  _Row _modifyRowToFit(_Row row, double remaining) {
    final rest = <_Cell>[];
    row.height = 0;
    var restHeight = 0.0;
    for (final cell in row.cells) {
      final s = cell.style;
      final fit = math.max(0, ((remaining - s.padV) / s.lineHeight).floor());
      final moved = cell.lines.length > fit ? cell.lines.sublist(fit) : <String>[];
      if (cell.lines.length > fit) cell.lines = cell.lines.sublist(0, fit);
      var height = cell.lines.length * s.lineHeight + s.padV;
      if (height >= remaining) height = remaining;
      row.height = math.max(row.height, height);
      rest.add(_Cell(moved, s));
      restHeight = math.max(restHeight, moved.length * s.lineHeight + s.padV);
    }
    return _Row(rest)..height = restHeight;
  }

  double _printRow(_Row row, List<_Column> columns, double y) {
    var x = _marginX;
    for (var c = 0; c < columns.length; c++) {
      final cell = row.cells[c];
      final s = cell.style;
      final width = columns[c].width;
      final hasLine = s.lineWidth > 0;
      if (s.fill != null || hasLine) {
        _page.shapes.add(_RectOp(x, y, width, row.height,
            fill: s.fill, stroke: hasLine ? s.line : null, lineWidth: s.lineWidth));
      }
      // autotable's 'middle' alignment, then jsPDF's baseline.
      final fontMm = s.size / _sf;
      final lineCount = cell.lines.isEmpty ? 1 : cell.lines.length;
      final textY = y + s.padTop + (row.height - s.padV) / 2 + fontMm * (2 - _lineHeightFactor) - lineCount / 2 * s.lineHeight;
      final textStyle = _Style(s.size, s.text, bold: s.bold);
      for (var i = 0; i < cell.lines.length; i++) {
        if (cell.lines[i].isNotEmpty) _text(cell.lines[i], x + s.padLeft, textY + i * s.lineHeight, textStyle);
      }
      x += width;
    }
    _mark();
    return y + row.height;
  }

  // ---------------------------------------------------------------------------
  // The report.

  void write() {
    final member = data['member'] is Map ? data['member'] as Map : const {};
    final summary = data['summary'] is Map ? data['summary'] as Map : null;
    final first = history.first;
    final latest = history.last;
    final multiEntry = history.length > 1;
    String or(dynamic v, String fallback) => jsTruthy(v) ? jsString(v) : fallback;
    String date(dynamic v) => jsTruthy(v) ? _date(v) : '-';
    Map measurements(Map entry) => entry['measurements'] is Map ? entry['measurements'] as Map : const {};

    final softHead = _common.copyWith(fill: _softHead, text: _brand, bold: true, line: _tableLine, lineWidth: 0.15);
    final darkHead = _common.copyWith(fill: _darkHead, text: PdfColors.white, bold: true, line: _darkHead, lineWidth: 0.15);
    final statusColumn = {4: _common.copyWith(text: _brand, bold: true)};

    _addPage();
    _mark();

    var y = _contentTop + 8;
    const titleCenterX = _contentX + (_contentW / 2);
    _text('HEALTH PROGRESS REPORT', titleCenterX, y, _Style(_hasLetterhead ? 14 : 17, _ink, bold: true),
        align: _Align.center);
    y += 4.8;
    _text('Member: ${jsString(member['name'])}  |  Generated on ${ddmmyyyy(now)}', titleCenterX, y,
        const _Style(8.2, _slate500),
        align: _Align.center);
    y += 3.5;
    _page.shapes.add(_LineOp(_contentX + 32, y, _pageW - _contentX - 32, y, _brand, 0.35));
    y += 5;

    // 1. Member Details
    y = _addSection('1. Member Details', y);
    y = _autoTable(
      startY: y,
      style: _common,
      headStyle: softHead,
      pageBreakAvoid: true,
      rowPageBreakAvoid: true,
      head: const ['Field', 'Value', 'Field', 'Value'],
      body: [
        ['Name', or(member['name'], '-'), 'Email', or(member['email'], '-')],
        ['Phone', or(member['phone'], '-'), 'Age', _n(member['age'], ' yrs')],
        ['Gender', or(member['gender'], '-'), 'Date of Birth', date(member['dateOfBirth'])],
        ['Height', _n(member['height'], ' cm'), 'Current Weight', _n(member['weight'], ' kg')],
        ['Fitness Goal', or(member['fitnessGoals'], '-'), 'Trainer', or(member['trainerName'], '-')],
        ['Plan', or(member['membershipPlan'], '-'), 'Plan Start', date(member['startDate'])],
        ['Plan End', date(member['endDate']), 'Medical Conditions', or(member['medicalConditions'], 'None')],
      ],
    );
    y += 5;

    // 2. Progress Summary
    y = _ensureSectionSpace(y, 60);
    y = _addSection('2. Progress Summary', y);
    String change(String key) => multiEntry ? _chg(summary?[key]) : '-';
    String status(String key, bool lowerIsBetter) => multiEntry ? _dir(summary?[key], lowerIsBetter) : 'Baseline';
    final duration = summary?['durationDays'];
    y = _autoTable(
      startY: y,
      style: _common,
      headStyle: darkHead,
      columnStyles: statusColumn,
      pageBreakAvoid: true,
      rowPageBreakAvoid: true,
      head: const ['Parameter', 'Start Value', 'Current Value', 'Change', 'Status'],
      body: [
        ['Weight', _n(first['weight'], ' kg'), _n(latest['weight'], ' kg'), change('weightChange'), status('weightChange', true)],
        ['Body Fat %', _n(first['bodyFatPercent'], '%'), _n(latest['bodyFatPercent'], '%'), change('bodyFatChange'), status('bodyFatChange', true)],
        ['Muscle Mass', _n(first['muscleMass'], ' kg'), _n(latest['muscleMass'], ' kg'), change('muscleMassChange'), status('muscleMassChange', false)],
        ['BMR', _n(first['bmr'], ' kcal'), _n(latest['bmr'], ' kcal'), '-', '-'],
        ['Body Water %', _n(first['bodyWaterPercent'], '%'), _n(latest['bodyWaterPercent'], '%'), '-', '-'],
        ['Bone Mass', _n(first['boneMass'], ' kg'), _n(latest['boneMass'], ' kg'), '-', '-'],
        ['Metabolic Age', _n(first['metabolicAge'], ' yrs'), _n(latest['metabolicAge'], ' yrs'), '-', '-'],
        ['Visceral Fat', _n(first['visceralFat']), _n(latest['visceralFat']), '-', '-'],
        ['Duration Tracked', multiEntry ? '${duration == null ? 'undefined' : jsString(duration)} days' : 'Single entry', '', '', ''],
      ],
    );
    y += 5;

    // 3. Weight Progress
    y = _ensureSectionSpace(y, 52);
    y = _addSection('3. Weight Progress', y);
    y = _autoTable(
      startY: y,
      style: _common.copyWith(padTop: 2.4, padRight: 2.4, padBottom: 2.4, padLeft: 2.4),
      headStyle: darkHead.copyWith(padTop: 2.4, padRight: 2.4, padBottom: 2.4, padLeft: 2.4),
      head: const ['Date', 'Weight (kg)', 'Height (cm)', 'BMI', 'BMR (kcal)', 'Change from Prev'],
      body: [
        for (var i = 0; i < history.length; i++)
          () {
            final entry = history[i];
            final prev = i > 0 ? history[i - 1]['weight'] : null;
            final diff = entry['weight'] != null && prev != null
                ? _chg(_fixed1(_num(entry['weight']) - _num(prev)))
                : (i == 0 ? 'Baseline' : '-');
            final bmi = jsTruthy(entry['weight']) && jsTruthy(entry['height'])
                ? (_num(entry['weight']) / math.pow(_num(entry['height']) / 100, 2)).toStringAsFixed(1)
                : '-';
            return [_date(entry['recordedAt']), _n(entry['weight'], ' kg'), _n(entry['height'], ' cm'), bmi, _n(entry['bmr']), diff];
          }(),
      ],
    );
    y += 5;

    // 4. Fat Loss Progress
    y = _ensureSectionSpace(y, 70);
    y = _addSection('4. Fat Loss Progress', y);
    String step(Map entry, Map? prev, String key, int index) =>
        entry[key] != null && prev?[key] != null
            ? _chg(_fixed1(_num(entry[key]) - _num(prev![key])))
            : (index == 0 ? 'Baseline' : '-');
    y = _autoTable(
      startY: y,
      style: _common,
      headStyle: darkHead,
      pageBreakAvoid: true,
      head: const ['Date', 'Body Fat %', 'Fat Change', 'Muscle Mass (kg)', 'Muscle Change', 'Visceral Fat'],
      body: [
        for (var i = 0; i < history.length; i++)
          [
            _date(history[i]['recordedAt']),
            _n(history[i]['bodyFatPercent'], '%'),
            step(history[i], i > 0 ? history[i - 1] : null, 'bodyFatPercent', i),
            _n(history[i]['muscleMass'], ' kg'),
            step(history[i], i > 0 ? history[i - 1] : null, 'muscleMass', i),
            _n(history[i]['visceralFat']),
          ],
      ],
    );
    y += 5;

    // 5. Inch Loss Tracking
    y = _ensureSectionSpace(y, 75);
    y = _addSection('5. Inch Loss Tracking (cm)', y);
    y = _autoTable(
      startY: y,
      style: _common,
      headStyle: darkHead,
      columnStyles: statusColumn,
      pageBreakAvoid: true,
      head: const ['Measurement', 'Start (cm)', 'Current (cm)', 'Total Change', 'Status'],
      body: [
        for (final field in ProgressReportPdf._measFields)
          () {
            final start = measurements(first)[field[0]];
            final current = measurements(latest)[field[0]];
            final diff = start != null && current != null ? _fixed1(_num(current) - _num(start)) : null;
            return [
              field[1],
              start != null ? '${jsString(start)} cm' : '-',
              current != null ? '${jsString(current)} cm' : '-',
              diff != null ? '${_chg(diff)} cm' : '-',
              diff != null ? (diff < 0 ? 'Reduced' : diff > 0 ? 'Increased' : 'No change') : '-',
            ];
          }(),
      ],
    );
    y += 5;

    // 6. Complete Body Composition Log
    y = _ensureSectionSpace(y, 54);
    y = _addSection('6. Complete Body Composition Log', y);
    final small = _common.copyWith(size: 7, padTop: 1.9, padRight: 2, padBottom: 1.9, padLeft: 2);
    final finalY = _autoTable(
      startY: y,
      style: small,
      headStyle: darkHead.copyWith(size: 7, padTop: 1.9, padRight: 2, padBottom: 1.9, padLeft: 2),
      head: const ['Date', 'Weight', 'Body Fat%', 'Muscle', 'Visceral', 'Body Water%', 'Bone Mass', 'Met. Age', 'BMR',
        'Waist', 'Hip', 'Chest', 'Neck', 'Thigh', 'Calf', 'MUAC'],
      body: [
        for (final entry in history)
          [
            _date(entry['recordedAt']),
            _n(entry['weight'], ' kg'),
            _n(entry['bodyFatPercent'], '%'),
            _n(entry['muscleMass'], ' kg'),
            _n(entry['visceralFat']),
            _n(entry['bodyWaterPercent'], '%'),
            _n(entry['boneMass'], ' kg'),
            _n(entry['metabolicAge'], ' yrs'),
            _n(entry['bmr']),
            for (final key in const ['waist', 'hip', 'chest', 'neck', 'thigh', 'calf', 'muac']) _n(measurements(entry)[key]),
          ],
      ],
    );

    // 7. Member Uploaded Progress Photos
    final withPhotos = history.where((e) => jsTruthy(e['beforePhotoUrl']) || jsTruthy(e['afterPhotoUrl'])).toList();
    if (withPhotos.isNotEmpty) {
      y = finalY + 5;
      y = _ensureSectionSpace(y, 85);
      y = _addSection('7. Member Uploaded Progress Photos', y);
      const columnGap = 8.0;
      const photoWidth = (_contentW - 16 - columnGap) / 2;
      const photoHeight = 56.0;
      const blockHeight = 74.0;

      for (final entry in withPhotos) {
        y = _ensureSectionSpace(y, blockHeight);
        _text('Date: ${_date(entry['recordedAt'])}', _contentX + 2, y, const _Style(8.5, _slate700, bold: true));
        _mark();
        y += 4;
        const beforeX = _contentX + 2;
        const afterX = beforeX + photoWidth + columnGap;
        final imageY = y + 4;

        void slot(String label, dynamic url, double x) {
          _text(label, x, y, const _Style(7.5, _slate500, bold: true));
          _page.shapes.add(_RoundRectOp(x, imageY, photoWidth, photoHeight, 3, _slate200, 0.2));
          final note = !jsTruthy(url)
              ? 'No ${label.toLowerCase()} photo'
              : photos[url.toString()] == null
                  ? 'Unable to load ${label.toLowerCase()} photo'
                  : null;
          if (note != null) {
            _text(note, x + photoWidth / 2, imageY + photoHeight / 2, const _Style(8, _slate400), align: _Align.center);
            return;
          }
          final picture = photos[url.toString()]!;
          final scale = math.min(photoWidth / picture.width, photoHeight / picture.height);
          final w = picture.width * scale;
          final h = picture.height * scale;
          _page.images.add(_ImageOp(picture.bytes, x + (photoWidth - w) / 2, imageY + (photoHeight - h) / 2, w, h));
        }

        slot('Before', entry['beforePhotoUrl'], beforeX);
        slot('After', entry['afterPhotoUrl'], afterX);
        _mark();
        y += blockHeight;
      }
    }

    // Drop pages left with only the letterhead, then number the rest.
    while (_pages.length > 1 && !_pages.last.hasContent) {
      _pages.removeLast();
    }
    for (var i = 0; i < _pages.length; i++) {
      _pages[i].texts.add(_TextOp('Page ${i + 1} of ${_pages.length}', _pageW - _contentX, _contentTop - 3,
          const _Style(7, _slate400), _Align.right));
    }
  }

  // ---------------------------------------------------------------------------
  // Output.

  Future<Uint8List> save(pw.ThemeData? theme) {
    final doc = pw.Document(theme: theme);
    final format = PdfPageFormat.a4.copyWith(marginLeft: 0, marginRight: 0, marginTop: 0, marginBottom: 0);
    for (final page in _pages) {
      doc.addPage(pw.Page(
        pageTheme: pw.PageTheme(pageFormat: format, theme: theme),
        build: (_) => _pageWidget(page, format),
      ));
    }
    return doc.save();
  }

  pw.Widget _pageWidget(_Page page, PdfPageFormat format) {
    pw.Widget image(_ImageOp op) => pw.Positioned(
          left: mmToPt(op.x),
          top: mmToPt(op.y),
          child: pw.Image(pw.MemoryImage(op.bytes),
              width: mmToPt(op.w), height: mmToPt(op.h), fit: pw.BoxFit.fill),
        );

    pw.Widget text(_TextOp op) {
      final style = pw.TextStyle(
        fontSize: op.style.size,
        color: op.style.color,
        fontWeight: op.style.bold ? pw.FontWeight.bold : pw.FontWeight.normal,
      );
      final top = mmToPt(op.y - helveticaAscentMm(op.style.size, bold: op.style.bold));
      // jsPDF moves centred and right-aligned text left by its own measure of
      // the width, so the same is done here.
      final width = _metrics.width(op.text, op.style.size, op.style.bold, kerning: false);
      final left = switch (op.align) {
        _Align.left => op.x,
        _Align.center => op.x - width / 2,
        _Align.right => op.x - width,
      };
      return pw.Positioned(left: mmToPt(left), top: top, child: pw.Text(op.text, style: style));
    }

    return pw.SizedBox(
      width: format.width,
      height: format.height,
      child: pw.Stack(overflow: pw.Overflow.visible, children: [
        if (page.background != null) image(page.background!),
        pw.Positioned.fill(
          child: pw.CustomPaint(
            size: PdfPoint(format.width, format.height),
            painter: (canvas, size) {
              for (final shape in page.shapes) {
                shape.paint(canvas, PdfPageFormat.mm, size.y);
              }
            },
          ),
        ),
        ...page.images.map(image),
        ...page.texts.map(text),
      ]),
    );
  }
}
