import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'member_receipt_models.dart';

class _LetterheadInsets {
  final double topMm;
  final double bottomMm;

  const _LetterheadInsets({
    required this.topMm,
    required this.bottomMm,
  });
}

class _ReceiptFontBundle {
  final pw.Font regular;
  final pw.Font bold;
  final pw.Font italic;
  final bool supportsRupee;

  const _ReceiptFontBundle({
    required this.regular,
    required this.bold,
    required this.italic,
    required this.supportsRupee,
  });
}

/// Builds the official A4 Nutra Payment Receipt PDF matching the web
/// `memberReceiptPDF.js` template and applying the issuing clinic's
/// Branding & Theme letterhead, logo, margins, and footer configuration.
class MemberReceiptPdfBuilder {
  static _ReceiptFontBundle? _cachedFonts;

  static Future<_ReceiptFontBundle> _loadFonts() async {
    if (_cachedFonts != null) return _cachedFonts!;
    try {
      final regData = await rootBundle.load('assets/fonts/roboto-regular.ttf');
      final boldData = await rootBundle.load('assets/fonts/roboto-bold.ttf');
      final italicData = await rootBundle.load('assets/fonts/roboto-italic.ttf');
      _cachedFonts = _ReceiptFontBundle(
        regular: pw.Font.ttf(regData),
        bold: pw.Font.ttf(boldData),
        italic: pw.Font.ttf(italicData),
        supportsRupee: true,
      );
      return _cachedFonts!;
    } catch (_) {
      return _ReceiptFontBundle(
        regular: pw.Font.helvetica(),
        bold: pw.Font.helveticaBold(),
        italic: pw.Font.helveticaOblique(),
        supportsRupee: false,
      );
    }
  }

  static Future<ui.Image?> _decodeUiImage(Uint8List rawBytes) async {
    try {
      final codec = await ui
          .instantiateImageCodec(rawBytes)
          .timeout(const Duration(seconds: 3));
      final frame = await codec.getNextFrame().timeout(const Duration(seconds: 3));
      codec.dispose();
      return frame.image;
    } catch (_) {
      return null;
    }
  }

  static Future<Uint8List?> _normalizeImageForPdf(Uint8List? rawBytes) async {
    if (rawBytes == null || rawBytes.isEmpty) return null;
    final img = await _decodeUiImage(rawBytes);
    if (img == null) return null;
    try {
      // Keep standard JPEG as-is to avoid bloating file size; normalize WebP/other
      // formats (or malformed PNG chunks) to standard PNG for package:pdf.
      final isJpeg =
          rawBytes.length >= 2 && rawBytes[0] == 0xFF && rawBytes[1] == 0xD8;
      if (isJpeg) {
        return rawBytes;
      }
      final pngData = await img.toByteData(format: ui.ImageByteFormat.png);
      return pngData?.buffer.asUint8List() ?? rawBytes;
    } catch (_) {
      return null;
    } finally {
      img.dispose();
    }
  }

  /// Resolves top/bottom insets in millimeters when using a digital letterhead
  /// background, matching the web `detectLetterheadSafeLayout` approach while
  /// never violating the clinic's configured margins.
  static Future<_LetterheadInsets> _computeLetterheadInsets(
    ClinicBrandingConfig branding,
    Uint8List? letterheadBytes,
  ) async {
    final configuredTop = branding.letterheadTopMm;
    final configuredBottom = branding.letterheadBottomMm;
    if (letterheadBytes == null) {
      return _LetterheadInsets(
        topMm: configuredTop.clamp(24.0, 95.0),
        bottomMm: configuredBottom.clamp(18.0, 65.0),
      );
    }

    ui.Image? img;
    try {
      img = await _decodeUiImage(letterheadBytes);
      if (img == null) {
        return _LetterheadInsets(
          topMm: configuredTop.clamp(38.0, 95.0),
          bottomMm: configuredBottom.clamp(22.0, 65.0),
        );
      }
      final int w = img.width;
      final int h = img.height;
      final byteData = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
      img.dispose();
      img = null;

      if (byteData == null || w < 20 || h < 20) {
        return _LetterheadInsets(
          topMm: configuredTop.clamp(38.0, 95.0),
          bottomMm: configuredBottom.clamp(22.0, 65.0),
        );
      }

      const double pageW = 210.0;
      const double pageH = 297.0;
      final double scale = math.min(pageW / w, pageH / h);
      final double drawH = h * scale;
      final double drawY = (pageH - drawH) / 2.0;

      // Sample top 40% and bottom 28% vertically in coarse grid for non-white rows.
      final int stepX = math.max(1, w ~/ 120);
      final int stepY = math.max(1, h ~/ 220);
      final bytes = byteData.buffer.asUint8List();

      int lastBusyHeaderY = 0;
      final int headerLimitY = (h * 0.40).floor();
      for (int y = 0; y < headerLimitY; y += stepY) {
        int busy = 0;
        int total = 0;
        for (int x = 0; x < w; x += stepX) {
          final idx = (y * w + x) * 4;
          final a = bytes[idx + 3];
          final lum = (bytes[idx] + bytes[idx + 1] + bytes[idx + 2]) / 3.0;
          if (a > 24 && lum < 238) busy++;
          total++;
        }
        if (total > 0 && (busy / total) > 0.025) {
          lastBusyHeaderY = y;
        }
      }

      int firstBusyFooterY = h;
      final int footerStartY = (h * 0.72).floor();
      for (int y = footerStartY; y < h; y += stepY) {
        int busy = 0;
        int total = 0;
        for (int x = 0; x < w; x += stepX) {
          final idx = (y * w + x) * 4;
          final a = bytes[idx + 3];
          final lum = (bytes[idx] + bytes[idx + 1] + bytes[idx + 2]) / 3.0;
          if (a > 24 && lum < 238) busy++;
          total++;
        }
        if (total > 0 && (busy / total) > 0.025) {
          firstBusyFooterY = y;
          break;
        }
      }

      final double detectedTopMm =
          lastBusyHeaderY > 0 ? drawY + (lastBusyHeaderY / h) * drawH + 5.0 : 0.0;
      final double detectedBottomMm = firstBusyFooterY < h
          ? (pageH - (drawY + (firstBusyFooterY / h) * drawH)) + 5.0
          : 0.0;

      final double effTop =
          math.max(configuredTop, detectedTopMm).clamp(36.0, 95.0);
      final double effBottom =
          math.max(configuredBottom, detectedBottomMm).clamp(20.0, 65.0);
      return _LetterheadInsets(topMm: effTop, bottomMm: effBottom);
    } catch (_) {
      img?.dispose();
      return _LetterheadInsets(
        topMm: configuredTop.clamp(38.0, 95.0),
        bottomMm: configuredBottom.clamp(22.0, 65.0),
      );
    }
  }

  static Future<Uint8List> build(
    MemberReceiptData data, {
    ReceiptLoadedAssets assets = const ReceiptLoadedAssets(),
  }) async {
    final fonts = await _loadFonts();
    final branding = data.branding;

    final normalizedLetterhead =
        branding.letterheadMode == ReceiptLetterheadMode.digitalLetterhead
            ? await _normalizeImageForPdf(assets.letterheadBytes)
            : null;
    final normalizedLogo = await _normalizeImageForPdf(assets.logoBytes);
    final normalizedSig = await _normalizeImageForPdf(assets.signatureBytes);

    final bool hasDigitalLetterhead =
        branding.letterheadMode == ReceiptLetterheadMode.digitalLetterhead &&
        normalizedLetterhead != null;
    final bool isContentOnly =
        branding.letterheadMode == ReceiptLetterheadMode.contentOnly;

    late final pw.EdgeInsets pageMargin;
    if (hasDigitalLetterhead) {
      final insets = await _computeLetterheadInsets(
        branding,
        normalizedLetterhead,
      );
      pageMargin = pw.EdgeInsets.fromLTRB(
        14 * PdfPageFormat.mm,
        insets.topMm * PdfPageFormat.mm,
        14 * PdfPageFormat.mm,
        insets.bottomMm * PdfPageFormat.mm,
      );
    } else if (isContentOnly) {
      pageMargin = pw.EdgeInsets.fromLTRB(
        14 * PdfPageFormat.mm,
        branding.letterheadTopMm * PdfPageFormat.mm,
        14 * PdfPageFormat.mm,
        branding.letterheadBottomMm * PdfPageFormat.mm,
      );
    } else {
      // Matches web `@page { margin: 12mm; size: A4; }`
      pageMargin = const pw.EdgeInsets.all(12 * PdfPageFormat.mm);
    }

    pw.MemoryImage? letterheadImage;
    if (hasDigitalLetterhead) {
      letterheadImage = pw.MemoryImage(normalizedLetterhead);
    }

    pw.MemoryImage? logoImage;
    if (normalizedLogo != null) {
      logoImage = pw.MemoryImage(normalizedLogo);
    }

    pw.MemoryImage? sigImage;
    if (normalizedSig != null) {
      sigImage = pw.MemoryImage(normalizedSig);
    }

    final PdfColor themeColor = PdfColor.fromInt(branding.brandPrimaryColorHex);
    const PdfColor darkInk = PdfColor.fromInt(0xFF111111);
    const PdfColor bodyInk = PdfColor.fromInt(0xFF333333);
    const PdfColor borderGrey = PdfColor.fromInt(0xFFBBBBBB);
    const PdfColor headFill = PdfColor.fromInt(0xFFF0F0F0);
    const PdfColor dangerRed = PdfColor.fromInt(0xFFD62828);

    String fmtMoney(double v) =>
        '${fonts.supportsRupee ? '₹' : 'Rs. '}${v.toStringAsFixed(2)}';

    String replaceUnsupportedCurrency(String text) =>
        fonts.supportsRupee ? text : text.replaceAll('₹', 'Rs. ');

    final theme = pw.ThemeData.withFont(
      base: fonts.regular,
      bold: fonts.bold,
      italic: fonts.italic,
    );

    final doc = pw.Document(
      title: 'Payment Receipt ${data.receiptNo}',
      author: branding.companyName,
    );

    final pageTheme = pw.PageTheme(
      pageFormat: PdfPageFormat.a4,
      margin: pageMargin,
      theme: theme,
      buildBackground: letterheadImage != null
          ? (_) => pw.FullPage(
                ignoreMargins: true,
                child: pw.Image(
                  letterheadImage!,
                  fit: pw.BoxFit.contain,
                ),
              )
          : null,
    );

    final List<pw.Widget> content = [];

    // 1. Clinic Identity Block + "Payment Receipt" heading.
    // Clinic header and letterhead background are treated independently:
    // - Without an uploaded letterhead background (`standard` or `contentOnly`,
    //   or if letterhead failed to load), render the centered clinic identity
    //   block inside the printable area (respecting configured margins)
    //   immediately above "Payment Receipt".
    // - With an uploaded letterhead background, follow the web template's
    //   placement so clinic identity appears once via the letterhead.
    if (!hasDigitalLetterhead) {
      content.add(
        _buildClinicIdentityBlock(
          branding: branding,
          logoImage: logoImage,
          themeColor: themeColor,
          darkInk: darkInk,
          bodyInk: bodyInk,
        ),
      );
      content.add(pw.SizedBox(height: 8));
    }

    content.add(
      _buildPaymentReceiptHeadingBar(
        receiptNo: data.receiptNo,
        hasDigitalLetterhead: hasDigitalLetterhead,
        themeColor: themeColor,
        darkInk: darkInk,
      ),
    );

    // 2. Member details + Receipt metadata row (matches `.info-row`)
    content.add(
      pw.Container(
        padding: const pw.EdgeInsets.only(bottom: 10),
        margin: const pw.EdgeInsets.only(bottom: 10),
        decoration: const pw.BoxDecoration(
          border: pw.Border(
            bottom: pw.BorderSide(color: PdfColor.fromInt(0xFFCCCCCC), width: 0.8),
          ),
        ),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Expanded(
              flex: 5,
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    data.memberName,
                    style: pw.TextStyle(
                      fontSize: 12,
                      fontWeight: pw.FontWeight.bold,
                      color: darkInk,
                    ),
                  ),
                  pw.SizedBox(height: 3),
                  if (data.memberPhone.isNotEmpty)
                    pw.Text(
                      'Phone : ${data.memberPhone}',
                      style: const pw.TextStyle(fontSize: 9.5, color: darkInk),
                    ),
                  if (data.memberEmail.isNotEmpty) ...[
                    pw.SizedBox(height: 2),
                    pw.Text(
                      'Email : ${data.memberEmail}',
                      style: const pw.TextStyle(fontSize: 9.5, color: darkInk),
                    ),
                  ],
                  if (data.memberCode.isNotEmpty && data.memberCode != 'N/A') ...[
                    pw.SizedBox(height: 2),
                    pw.Text(
                      'Member ID : ${data.memberCode}',
                      style: const pw.TextStyle(fontSize: 9, color: bodyInk),
                    ),
                  ],
                ],
              ),
            ),
            pw.SizedBox(width: 16),
            pw.Expanded(
              flex: 5,
              child: pw.Table(
                columnWidths: const {
                  0: pw.FlexColumnWidth(1.1),
                  1: pw.FlexColumnWidth(1.1),
                },
                children: [
                  _metaRow('Receipt Number :', data.receiptNo, darkInk),
                  _metaRow('Reference No. :', data.txnNo, darkInk),
                  _metaRow('Receipt Date :', data.receiptDate, darkInk),
                  _metaRow('Payment Mode :', data.paymentMode, darkInk),
                  _metaRow(
                    'Payment Status :',
                    data.paymentStatus.toUpperCase(),
                    darkInk,
                    boldValue: true,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    // 3. Enrolled Program Details table (matches `table.plan-table`)
    content.add(
      pw.Text(
        'Enrolled Program Details',
        style: pw.TextStyle(
          fontSize: 10,
          fontWeight: pw.FontWeight.bold,
          color: darkInk,
        ),
      ),
    );
    content.add(pw.SizedBox(height: 5));
    content.add(
      pw.Table(
        border: pw.TableBorder.all(color: borderGrey, width: 0.7),
        columnWidths: const {
          0: pw.FlexColumnWidth(2.6),
          1: pw.FlexColumnWidth(1.15),
          2: pw.FlexColumnWidth(1.15),
          3: pw.FlexColumnWidth(1.15),
          4: pw.FlexColumnWidth(1.0),
          5: pw.FlexColumnWidth(1.15),
        },
        children: [
          pw.TableRow(
            decoration: const pw.BoxDecoration(color: headFill),
            children: [
              _cell('Description', bold: true, color: darkInk),
              _cell('Start Date', bold: true, color: darkInk),
              _cell('Expiry Date', bold: true, color: darkInk),
              _cell('Plan Value', bold: true, color: darkInk),
              _cell('Discount', bold: true, color: darkInk),
              _cell('Net Total', bold: true, color: darkInk),
            ],
          ),
          pw.TableRow(
            children: [
              _cell(data.planLabel, bold: true, color: darkInk),
              _cell(data.startDate, color: darkInk),
              _cell(data.endDate, color: darkInk),
              _cell(fmtMoney(data.planValue), color: darkInk),
              _cell(replaceUnsupportedCurrency(data.discountDisplay), color: darkInk),
              _cell(fmtMoney(data.netPlanValue), bold: true, color: darkInk),
            ],
          ),
        ],
      ),
    );
    content.add(pw.SizedBox(height: 12));

    // 4. Side-by-side Transaction History Summary + Totals Box
    // Keeps Net Plan Value and Amount Paid clearly separate.
    content.add(
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Expanded(
            flex: 13,
            child: pw.Container(
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: borderGrey, width: 0.7),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                children: [
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                    decoration: const pw.BoxDecoration(
                      color: PdfColor.fromInt(0xFFD0D0D0),
                      border: pw.Border(
                        bottom: pw.BorderSide(color: borderGrey, width: 0.7),
                      ),
                    ),
                    child: pw.Center(
                      child: pw.Text(
                        'Transaction History Summary',
                        style: pw.TextStyle(
                          fontSize: 9.5,
                          fontWeight: pw.FontWeight.bold,
                          color: darkInk,
                        ),
                      ),
                    ),
                  ),
                  pw.Table(
                    border: pw.TableBorder.all(color: borderGrey, width: 0.6),
                    columnWidths: const {
                      0: pw.FlexColumnWidth(1.2),
                      1: pw.FlexColumnWidth(1.1),
                      2: pw.FlexColumnWidth(1.0),
                      3: pw.FlexColumnWidth(1.25),
                    },
                    children: [
                      pw.TableRow(
                        decoration: const pw.BoxDecoration(
                          color: PdfColor.fromInt(0xFFF5F5F5),
                        ),
                        children: [
                          _cell('Date', bold: true, fontSize: 8.5, color: darkInk),
                          _cell('Type', bold: true, fontSize: 8.5, color: darkInk),
                          _cell('Method', bold: true, fontSize: 8.5, color: darkInk),
                          _cell(
                            'This Transaction',
                            bold: true,
                            fontSize: 8.5,
                            color: darkInk,
                            align: pw.TextAlign.right,
                          ),
                        ],
                      ),
                      ...data.transactions.map(
                        (tx) => pw.TableRow(
                          children: [
                            _cell(tx.date, fontSize: 8.5, color: darkInk),
                            _cell(tx.type, fontSize: 8.5, color: darkInk),
                            _cell(tx.method, fontSize: 8.5, color: darkInk),
                            _cell(
                              fmtMoney(tx.amount),
                              bold: true,
                              fontSize: 8.5,
                              color: darkInk,
                              align: pw.TextAlign.right,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  pw.Container(
                    color: const PdfColor.fromInt(0xFFFCFCFC),
                    padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                    child: pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        pw.Expanded(
                          child: pw.Text(
                            'TOTAL PAID (Current Trans.)',
                            textAlign: pw.TextAlign.right,
                            style: pw.TextStyle(
                              fontSize: 8.5,
                              fontWeight: pw.FontWeight.bold,
                              color: darkInk,
                            ),
                          ),
                        ),
                        pw.SizedBox(width: 10),
                        pw.Text(
                          fmtMoney(data.thisTransactionAmount),
                          style: pw.TextStyle(
                            fontSize: 10,
                            fontWeight: pw.FontWeight.bold,
                            color: themeColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          pw.Expanded(
            flex: 9,
            child: pw.Container(
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: darkInk, width: 1.4),
              ),
              child: pw.Table(
                border: const pw.TableBorder(
                  horizontalInside: pw.BorderSide(
                    color: PdfColor.fromInt(0xFFBBBBBB),
                    width: 0.7,
                  ),
                  verticalInside: pw.BorderSide(
                    color: PdfColor.fromInt(0xFFBBBBBB),
                    width: 0.7,
                  ),
                ),
                columnWidths: const {
                  0: pw.FlexColumnWidth(1.05),
                  1: pw.FlexColumnWidth(1.05),
                },
                children: [
                  _summaryRow(
                    'Total Plan',
                    fmtMoney(data.netPlanValue),
                    valBg: const PdfColor.fromInt(0xFFF8FAFC),
                    valColor: darkInk,
                  ),
                  if (data.gstPercent > 0) ...[
                    _summaryRow(
                      'Taxable Value',
                      fmtMoney(data.taxableValue),
                      valColor: darkInk,
                    ),
                    _summaryRow(
                      'GST (${data.gstPercent.toStringAsFixed(0)}%)',
                      fmtMoney(data.gstAmount),
                      valColor: darkInk,
                    ),
                  ],
                  _summaryRow(
                    'Total Paid',
                    fmtMoney(data.totalPaid),
                    valColor: themeColor,
                  ),
                  _summaryRow(
                    'Due Amount',
                    fmtMoney(data.dueAmount),
                    valColor: dangerRed,
                  ),
                  _summaryRow(
                    'Next Payment Date',
                    data.nextPaymentDate,
                    valColor: darkInk,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    content.add(pw.SizedBox(height: 12));

    // 5. Clinical Profile & Targets (only shown when populated)
    if (data.hasClinicalProfile) {
      content.add(
        pw.Text(
          'Clinical Profile & Targets',
          style: pw.TextStyle(
            fontSize: 10,
            fontWeight: pw.FontWeight.bold,
            color: darkInk,
          ),
        ),
      );
      content.add(pw.SizedBox(height: 5));
      content.add(
        pw.Table(
          border: pw.TableBorder.all(color: borderGrey, width: 0.7),
          columnWidths: const {
            0: pw.FlexColumnWidth(1),
            1: pw.FlexColumnWidth(1),
          },
          children: [
            pw.TableRow(
              children: [
                _clinicalCell(
                  'Body Goals:',
                  data.bodyGoals.isEmpty ? '-' : data.bodyGoals,
                  darkInk,
                ),
                _clinicalCell(
                  'Assigned Specialist:',
                  data.assignedSpecialist.isEmpty ? '-' : data.assignedSpecialist,
                  darkInk,
                ),
              ],
            ),
            pw.TableRow(
              children: [
                _clinicalCell(
                  'Clinical Conditions:',
                  data.clinicalConditions.isEmpty ? '-' : data.clinicalConditions,
                  darkInk,
                ),
                _clinicalCell(
                  'Dietary Preferences:',
                  data.dietaryPreferences.isEmpty ? '-' : data.dietaryPreferences,
                  darkInk,
                ),
              ],
            ),
          ],
        ),
      );
      content.add(pw.SizedBox(height: 12));
    }

    // 6. Amount In Words callout
    content.add(
      pw.Container(
        width: double.infinity,
        padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: pw.BoxDecoration(
          color: const PdfColor.fromInt(0xFFF1F5F9),
          border: pw.Border.all(
            color: const PdfColor.fromInt(0xFFE2E8F0),
            width: 0.8,
          ),
          borderRadius: pw.BorderRadius.circular(3),
        ),
        child: pw.Text(
          data.amountInWords,
          style: pw.TextStyle(
            fontSize: 9.5,
            fontWeight: pw.FontWeight.bold,
            color: darkInk,
          ),
        ),
      ),
    );
    content.add(pw.SizedBox(height: 12));

    // 7. Issued By / Authorized Signatory
    content.add(
      pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Text(
              'Issued By / Authorized Signatory',
              style: const pw.TextStyle(fontSize: 9.5, color: darkInk),
            ),
            if (sigImage != null) ...[
              pw.SizedBox(height: 4),
              pw.SizedBox(
                height: 36,
                child: pw.Image(sigImage, fit: pw.BoxFit.contain),
              ),
              pw.SizedBox(height: 4),
            ] else
              pw.SizedBox(height: 22),
            pw.Container(
              constraints: const pw.BoxConstraints(minWidth: 120),
              padding: const pw.EdgeInsets.only(top: 5),
              decoration: const pw.BoxDecoration(
                border: pw.Border(
                  top: pw.BorderSide(color: darkInk, width: 0.8),
                ),
              ),
              child: pw.Text(
                data.authorizedSignatory,
                textAlign: pw.TextAlign.right,
                style: pw.TextStyle(
                  fontSize: 9.5,
                  fontWeight: pw.FontWeight.bold,
                  color: darkInk,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    content.add(pw.SizedBox(height: 14));

    // 8. Terms & Guidelines
    const defaultTerms = [
      'Membership fees are non-refundable and non-transferable under any circumstances.',
      'Programs must be utilized within the validity period; no extensions allowed.',
      'Please retain this receipt for future reference and verification.',
      'The management reserves the right to modify guidelines without prior notice.',
      'Attendance must be recorded digitally at the portal for clinical tracking.',
    ];

    content.add(
      pw.Container(
        padding: const pw.EdgeInsets.only(bottom: 3),
        decoration: const pw.BoxDecoration(
          border: pw.Border(
            bottom: pw.BorderSide(
              color: PdfColor.fromInt(0xFFEEEEEE),
              width: 0.8,
            ),
          ),
        ),
        child: pw.Text(
          'Terms & Guidelines:',
          style: pw.TextStyle(
            fontSize: 10.5,
            fontWeight: pw.FontWeight.bold,
            color: darkInk,
          ),
        ),
      ),
    );
    content.add(pw.SizedBox(height: 5));

    if (data.termsAndConditions.isNotEmpty) {
      content.add(
        pw.Text(
          data.termsAndConditions,
          style: const pw.TextStyle(fontSize: 8.5, color: bodyInk, lineSpacing: 2),
        ),
      );
    } else {
      for (int i = 0; i < defaultTerms.length; i++) {
        content.add(
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 2.5, left: 4),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.SizedBox(
                  width: 14,
                  child: pw.Text(
                    '${i + 1}.',
                    style: const pw.TextStyle(fontSize: 8.8, color: bodyInk),
                  ),
                ),
                pw.Expanded(
                  child: pw.Text(
                    defaultTerms[i],
                    style: const pw.TextStyle(fontSize: 8.8, color: bodyInk),
                  ),
                ),
              ],
            ),
          ),
        );
      }
    }

    doc.addPage(
      pw.MultiPage(
        pageTheme: pageTheme,
        footer: (ctx) {
          final showFooterText =
              !isContentOnly && branding.footerText.trim().isNotEmpty;
          if (!showFooterText && ctx.pagesCount <= 1) {
            return pw.SizedBox.shrink();
          }
          return pw.Padding(
            padding: const pw.EdgeInsets.only(top: 6),
            child: pw.Row(
              mainAxisAlignment: showFooterText
                  ? pw.MainAxisAlignment.spaceBetween
                  : pw.MainAxisAlignment.end,
              children: [
                if (showFooterText)
                  pw.Expanded(
                    child: pw.Text(
                      branding.footerText.trim(),
                      textAlign: pw.TextAlign.center,
                      style: const pw.TextStyle(
                        fontSize: 8,
                        color: PdfColor.fromInt(0xFF64748B),
                      ),
                    ),
                  ),
                if (ctx.pagesCount > 1)
                  pw.Text(
                    'Page ${ctx.pageNumber} of ${ctx.pagesCount}',
                    style: const pw.TextStyle(
                      fontSize: 8,
                      color: PdfColor.fromInt(0xFF64748B),
                    ),
                  ),
              ],
            ),
          );
        },
        build: (_) => content,
      ),
    );

    return doc.save();
  }

  static pw.Widget _buildClinicIdentityBlock({
    required ClinicBrandingConfig branding,
    required pw.MemoryImage? logoImage,
    required PdfColor themeColor,
    required PdfColor darkInk,
    required PdfColor bodyInk,
  }) {
    return pw.Container(
      padding: const pw.EdgeInsets.only(bottom: 10),
      decoration: pw.BoxDecoration(
        border: pw.Border(
          bottom: pw.BorderSide(color: darkInk, width: 1.6),
        ),
      ),
      child: pw.Center(
        child: pw.Row(
          mainAxisSize: pw.MainAxisSize.min,
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            if (logoImage != null)
              pw.Container(
                width: 50,
                height: 50,
                margin: const pw.EdgeInsets.only(right: 14),
                child: pw.Image(logoImage, fit: pw.BoxFit.contain),
              )
            else
              pw.Container(
                width: 50,
                height: 50,
                margin: const pw.EdgeInsets.only(right: 14),
                decoration: pw.BoxDecoration(
                  color: themeColor,
                  shape: pw.BoxShape.circle,
                ),
                alignment: pw.Alignment.center,
                child: _buildWebFallbackLogoIcon(size: 26),
              ),
            pw.ConstrainedBox(
              constraints: const pw.BoxConstraints(maxWidth: 360),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                mainAxisSize: pw.MainAxisSize.min,
                children: [
                  pw.Text(
                    branding.companyName,
                    textAlign: pw.TextAlign.left,
                    style: pw.TextStyle(
                      fontSize: 16,
                      fontWeight: pw.FontWeight.bold,
                      color: darkInk,
                    ),
                  ),
                  if (branding.phone.isNotEmpty) ...[
                    pw.SizedBox(height: 3),
                    pw.RichText(
                      textAlign: pw.TextAlign.left,
                      text: pw.TextSpan(
                        style: pw.TextStyle(fontSize: 9.2, color: bodyInk),
                        children: [
                          pw.TextSpan(
                            text: 'Phone: ',
                            style: pw.TextStyle(
                              fontWeight: pw.FontWeight.bold,
                              color: darkInk,
                            ),
                          ),
                          pw.TextSpan(text: branding.phone),
                        ],
                      ),
                    ),
                  ],
                  if (branding.email.isNotEmpty) ...[
                    pw.SizedBox(height: 2),
                    pw.RichText(
                      textAlign: pw.TextAlign.left,
                      text: pw.TextSpan(
                        style: pw.TextStyle(fontSize: 9.2, color: bodyInk),
                        children: [
                          pw.TextSpan(
                            text: 'Email: ',
                            style: pw.TextStyle(
                              fontWeight: pw.FontWeight.bold,
                              color: darkInk,
                            ),
                          ),
                          pw.TextSpan(text: branding.email),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Draws the web receipt's stacked-layers Nutra fallback SVG paths:
  /// `M12 2L2 7l10 5 10-5-10-5z M2 12l10 5 10-5 M2 17l10 5 10-5`.
  static pw.Widget _buildWebFallbackLogoIcon({double size = 26}) {
    return pw.CustomPaint(
      size: PdfPoint(size, size),
      painter: (PdfGraphics canvas, PdfPoint box) {
        double sx(double x) => box.x * (x / 24.0);
        double sy(double y) => box.y * (1.0 - (y / 24.0));

        canvas
          ..setStrokeColor(PdfColors.white)
          ..setLineWidth(2.0 * (box.x / 24.0))
          ..setLineCap(PdfLineCap.round)
          ..setLineJoin(PdfLineJoin.round)
          ..moveTo(sx(12), sy(2))
          ..lineTo(sx(2), sy(7))
          ..lineTo(sx(12), sy(12))
          ..lineTo(sx(22), sy(7))
          ..closePath()
          ..strokePath()
          ..moveTo(sx(2), sy(12))
          ..lineTo(sx(12), sy(17))
          ..lineTo(sx(22), sy(12))
          ..strokePath()
          ..moveTo(sx(2), sy(17))
          ..lineTo(sx(12), sy(22))
          ..lineTo(sx(22), sy(17))
          ..strokePath();
      },
    );
  }

  static pw.Widget _buildPaymentReceiptHeadingBar({
    required String receiptNo,
    required bool hasDigitalLetterhead,
    required PdfColor themeColor,
    required PdfColor darkInk,
  }) {
    return pw.Container(
      padding: const pw.EdgeInsets.only(bottom: 6),
      margin: const pw.EdgeInsets.only(bottom: 8),
      decoration: pw.BoxDecoration(
        border: pw.Border(
          bottom: pw.BorderSide(
            color: hasDigitalLetterhead
                ? darkInk
                : const PdfColor.fromInt(0xFFCCCCCC),
            width: hasDigitalLetterhead ? 1.5 : 0.8,
          ),
        ),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.Text(
            'Payment Receipt',
            style: pw.TextStyle(
              fontSize: 13.5,
              fontWeight: pw.FontWeight.bold,
              color: darkInk,
            ),
          ),
          if (receiptNo.isNotEmpty)
            pw.Text(
              '#$receiptNo',
              style: pw.TextStyle(
                fontSize: 10,
                fontWeight: pw.FontWeight.bold,
                color: themeColor,
              ),
            ),
        ],
      ),
    );
  }

  static pw.TableRow _metaRow(
    String label,
    String value,
    PdfColor color, {
    bool boldValue = false,
  }) {
    return pw.TableRow(
      children: [
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 1.5, horizontal: 3),
          child: pw.Text(
            label,
            textAlign: pw.TextAlign.right,
            style: pw.TextStyle(
              fontSize: 9,
              fontWeight: pw.FontWeight.bold,
              color: color,
            ),
          ),
        ),
        pw.Padding(
          padding: const pw.EdgeInsets.only(left: 5, top: 1.5, bottom: 1.5),
          child: pw.Text(
            value,
            textAlign: pw.TextAlign.left,
            style: pw.TextStyle(
              fontSize: 9,
              fontWeight: boldValue ? pw.FontWeight.bold : pw.FontWeight.normal,
              color: color,
            ),
          ),
        ),
      ],
    );
  }

  static pw.Widget _cell(
    String text, {
    bool bold = false,
    double fontSize = 9,
    required PdfColor color,
    pw.TextAlign align = pw.TextAlign.left,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      child: pw.Text(
        text,
        textAlign: align,
        style: pw.TextStyle(
          fontSize: fontSize,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
          color: color,
        ),
      ),
    );
  }

  static pw.Widget _clinicalCell(String title, String value, PdfColor darkInk) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            title,
            style: pw.TextStyle(
              fontSize: 9,
              fontWeight: pw.FontWeight.bold,
              color: darkInk,
            ),
          ),
          pw.SizedBox(height: 2),
          pw.Text(
            value,
            style: pw.TextStyle(fontSize: 9, color: darkInk),
          ),
        ],
      ),
    );
  }

  static pw.TableRow _summaryRow(
    String label,
    String value, {
    PdfColor? valBg,
    required PdfColor valColor,
  }) {
    return pw.TableRow(
      children: [
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: pw.Text(
            label,
            style: pw.TextStyle(
              fontSize: 8.5,
              fontWeight: pw.FontWeight.bold,
              color: const PdfColor.fromInt(0xFF111111),
            ),
          ),
        ),
        pw.Container(
          color: valBg,
          padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          alignment: pw.Alignment.centerRight,
          child: pw.Text(
            value,
            textAlign: pw.TextAlign.right,
            style: pw.TextStyle(
              fontSize: 8.8,
              fontWeight: pw.FontWeight.bold,
              color: valColor,
            ),
          ),
        ),
      ],
    );
  }
}
