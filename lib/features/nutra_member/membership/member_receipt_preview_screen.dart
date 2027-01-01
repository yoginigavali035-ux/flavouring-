import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';

import 'membership_theme.dart';
import 'models/nutra_membership_model.dart';
import 'receipt/member_receipt_models.dart';
import 'receipt/member_receipt_service.dart';

/// Full-screen, scrollable, zoomable official receipt preview opened when a
/// member taps a payment in transaction history.
///
/// Renders, downloads, and prints the exact same PDF bytes (`_prepared.pdfBytes`).
class MemberReceiptPreviewScreen extends StatefulWidget {
  final PaymentHistoryItem payment;
  final NutraMemberProfileModel memberProfile;
  final ReceiptPayloadFetcher? onFetchReceipt;
  final ClinicBrandingFetcher? onFetchBrandingSettings;
  final ReceiptAssetFetcher? onFetchAssetBytes;
  final ReceiptPdfRasterizer? onRasterizePdf;
  final ReceiptPdfDownloader? onDownloadPdf;
  final ReceiptPdfPrinter? onPrintPdf;

  /// When true (e.g. opened from Admin Renewal Requests), shows a single-line
  /// forest-green "Payment receipt" header and a prominent green
  /// "Print receipt" button anchored below the document.
  final bool showBottomPrintBar;

  const MemberReceiptPreviewScreen({
    super.key,
    required this.payment,
    required this.memberProfile,
    this.onFetchReceipt,
    this.onFetchBrandingSettings,
    this.onFetchAssetBytes,
    this.onRasterizePdf,
    this.onDownloadPdf,
    this.onPrintPdf,
    this.showBottomPrintBar = false,
  });

  @override
  State<MemberReceiptPreviewScreen> createState() =>
      _MemberReceiptPreviewScreenState();
}

class _MemberReceiptPreviewScreenState
    extends State<MemberReceiptPreviewScreen> {
  final TransformationController _transformCtrl = TransformationController();
  double _currentScale = 1.0;

  bool _loading = true;
  bool _exporting = false;
  String? _error;

  PreparedMemberReceipt? _prepared;
  List<Uint8List> _pagePngs = const [];
  bool _rasterFallbackMode = false;

  @override
  void initState() {
    super.initState();
    _transformCtrl.addListener(_handleTransformChanged);
    _loadReceipt();
  }

  @override
  void dispose() {
    _transformCtrl.removeListener(_handleTransformChanged);
    _transformCtrl.dispose();
    super.dispose();
  }

  void _handleTransformChanged() {
    final nextScale = _transformCtrl.value.getMaxScaleOnAxis();
    if ((nextScale - _currentScale).abs() > 0.01) {
      if (mounted) {
        setState(() => _currentScale = nextScale);
      }
    }
  }

  Future<void> _loadReceipt() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
      _rasterFallbackMode = false;
      _pagePngs = const [];
    });

    try {
      final prepared = await MemberReceiptService.loadAndBuild(
        payment: widget.payment,
        memberProfile: widget.memberProfile,
        onFetchReceipt: widget.onFetchReceipt,
        onFetchBrandingSettings: widget.onFetchBrandingSettings,
        onFetchAssetBytes: widget.onFetchAssetBytes,
      );

      List<Uint8List> pages = const [];
      bool fallbackMode = false;

      if (widget.onRasterizePdf != null) {
        pages = await widget.onRasterizePdf!(prepared.pdfBytes);
      } else {
        try {
          final printInfo = await Printing.info().timeout(
            const Duration(seconds: 3),
            onTimeout: () => PrintingInfo.unavailable,
          );
          if (!printInfo.canRaster) {
            fallbackMode = true;
          } else {
            final rendered = <Uint8List>[];
            await for (final page in Printing.raster(
              prepared.pdfBytes,
              dpi: 150,
            ).timeout(const Duration(seconds: 8))) {
              rendered.add(await page.toPng());
            }
            pages = rendered;
            if (pages.isEmpty) {
              fallbackMode = true;
            }
          }
        } catch (_) {
          fallbackMode = true;
        }
      }

      if (!mounted) return;
      setState(() {
        _prepared = prepared;
        _pagePngs = pages;
        _rasterFallbackMode = fallbackMode;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Unable to load payment receipt. Please try again.';
      });
    }
  }

  Future<void> _handleDownloadPdf() async {
    final prepared = _prepared;
    if (prepared == null || _exporting) return;

    setState(() => _exporting = true);
    try {
      final filename = prepared.data.sanitizedFileName;
      final saved = await MemberReceiptService.downloadReceiptPdf(
        prepared.pdfBytes,
        filename,
        onDownloadPdf: widget.onDownloadPdf,
      );
      if (!mounted) return;
      if (saved) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text('Saved $filename'),
              backgroundColor: MembershipTheme.forestGreen,
              behavior: SnackBarBehavior.floating,
            ),
          );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not save receipt PDF.'),
          backgroundColor: MembershipTheme.errorText,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _handlePrintPdf() async {
    final prepared = _prepared;
    if (prepared == null || _exporting) return;

    setState(() => _exporting = true);
    try {
      await MemberReceiptService.printReceiptPdf(
        prepared.pdfBytes,
        prepared.data.sanitizedFileName,
        onPrintPdf: widget.onPrintPdf,
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open print dialog.'),
          backgroundColor: MembershipTheme.errorText,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _resetZoom() {
    _transformCtrl.value = Matrix4.identity();
  }

  @override
  Widget build(BuildContext context) {
    final bool ready = !_loading && _error == null && _prepared != null;
    final receiptNo = _prepared?.data.receiptNo ?? '';

    return Scaffold(
      backgroundColor: widget.showBottomPrintBar
          ? const Color(BrandHex.tint5)
          : const Color(0xFFE7EAE4),
      appBar: AppBar(
        backgroundColor: MembershipTheme.forestGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(),
        ),
        titleSpacing: 4,
        title: const Text(
          'Payment receipt',
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 18.5,
          ),
        ),
        actions: widget.showBottomPrintBar
            ? [
                IconButton(
                  tooltip: 'Download PDF',
                  onPressed: ready && !_exporting ? _handleDownloadPdf : null,
                  icon: const Icon(Icons.download_rounded, color: Colors.white),
                ),
              ]
            : null,
        bottom: widget.showBottomPrintBar
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(48),
                child: Container(
                  color: MembershipTheme.forestGreen,
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          receiptNo.isNotEmpty
                              ? '#$receiptNo'
                              : (widget.payment.id.isNotEmpty
                                  ? 'Official receipt'
                                  : 'Receipt'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _headerActionButton(
                        icon: Icons.download_rounded,
                        label: 'Download PDF',
                        enabled: ready && !_exporting,
                        onTap: _handleDownloadPdf,
                      ),
                      const SizedBox(width: 8),
                      _headerActionButton(
                        icon: Icons.print_rounded,
                        label: 'Print',
                        enabled: ready && !_exporting,
                        onTap: _handlePrintPdf,
                        filled: true,
                      ),
                    ],
                  ),
                ),
              ),
      ),
      body: _buildBody(),
      bottomNavigationBar: widget.showBottomPrintBar
          ? SafeArea(
              top: false,
              child: Container(
                color: const Color(0xFFF7F7F2),
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                child: SizedBox(
                  height: 48,
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    key: const ValueKey<String>('print_receipt_button'),
                    onPressed: ready && !_exporting ? _handlePrintPdf : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: MembershipTheme.forestGreen,
                      disabledBackgroundColor:
                          MembershipTheme.forestGreen.withValues(alpha: 0.45),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: const Icon(Icons.print_outlined, size: 20),
                    label: const Text(
                      'Print receipt',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            )
          : null,
      floatingActionButton: _currentScale > 1.05
          ? FloatingActionButton.extended(
              onPressed: _resetZoom,
              backgroundColor: MembershipTheme.forestGreen,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.zoom_out_map_rounded, size: 18),
              label: const Text('Reset zoom'),
            )
          : null,
    );
  }

  Widget _headerActionButton({
    required IconData icon,
    required String label,
    required bool enabled,
    required VoidCallback onTap,
    bool filled = false,
  }) {
    final bgColor = filled
        ? Colors.white
        : Colors.white.withValues(alpha: 0.14);
    final fgColor = filled ? MembershipTheme.forestGreen : Colors.white;

    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: Material(
        color: enabled ? bgColor : bgColor.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 17, color: fgColor),
                const SizedBox(width: 5),
                Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: fgColor,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: MembershipTheme.forestGreen),
            SizedBox(height: 12),
            Text(
              'Preparing official receipt...',
              style: TextStyle(
                color: MembershipTheme.darkGreenText,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );
    }

    if (_error != null || _prepared == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: MembershipTheme.warmWhite,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: MembershipTheme.errorBorder),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.receipt_long_outlined,
                  size: 42,
                  color: MembershipTheme.errorText,
                ),
                const SizedBox(height: 10),
                Text(
                  _error ?? 'Receipt unavailable.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: MembershipTheme.darkGreenText,
                  ),
                ),
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  onPressed: _loadReceipt,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: MembershipTheme.forestGreen,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final bool isZoomed = _currentScale > 1.01;
    final prepared = _prepared!;

    return InteractiveViewer(
      transformationController: _transformCtrl,
      minScale: 1.0,
      maxScale: 4.0,
      panEnabled: isZoomed,
      scaleEnabled: true,
      child: SingleChildScrollView(
        physics: isZoomed
            ? const NeverScrollableScrollPhysics()
            : const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 16, 12, 28),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: _rasterFallbackMode
                ? _buildFallbackReceiptSheet(prepared)
                : Column(
                    children: [
                      for (int i = 0; i < _pagePngs.length; i++) ...[
                        if (i > 0) const SizedBox(height: 16),
                        _a4PageCard(
                          child: AspectRatio(
                            aspectRatio: 210 / 297,
                            child: Image.memory(
                              _pagePngs[i],
                              fit: BoxFit.contain,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _a4PageCard({required Widget child}) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(4),
        boxShadow: const [
          BoxShadow(
            color: Color(0x26000000),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }

  /// Headless fallback preview used only when platform PDF rasterization is
  /// unavailable (e.g. VM widget tests without an injected rasterizer).
  Widget _buildFallbackReceiptSheet(PreparedMemberReceipt prepared) {
    final data = prepared.data;
    final branding = data.branding;
    final isContentOnly =
        branding.letterheadMode == ReceiptLetterheadMode.contentOnly;
    final hasLetterhead =
        branding.letterheadMode == ReceiptLetterheadMode.digitalLetterhead &&
        prepared.assets.letterheadBytes != null;

    final topPad = hasLetterhead
        ? branding.letterheadTopMm
        : (isContentOnly ? branding.letterheadTopMm : 16.0);
    final bottomPad = hasLetterhead
        ? branding.letterheadBottomMm
        : (isContentOnly ? branding.letterheadBottomMm : 16.0);

    return _a4PageCard(
      child: Stack(
        children: [
          if (hasLetterhead)
            Positioned.fill(
              child: Image.memory(
                prepared.assets.letterheadBytes!,
                fit: BoxFit.contain,
              ),
            ),
          Padding(
            padding: EdgeInsets.fromLTRB(16, topPad, 16, bottomPad),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!hasLetterhead) ...[
                  Container(
                    padding: const EdgeInsets.only(bottom: 10),
                    margin: const EdgeInsets.only(bottom: 8),
                    decoration: const BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: Color(0xFF111111), width: 1.5),
                      ),
                    ),
                    child: Center(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          if (prepared.assets.logoBytes != null)
                            Image.memory(
                              prepared.assets.logoBytes!,
                              width: 48,
                              height: 48,
                              fit: BoxFit.contain,
                            )
                          else
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: Color(branding.brandPrimaryColorHex),
                                shape: BoxShape.circle,
                              ),
                              alignment: Alignment.center,
                              child: const Icon(
                                Icons.layers_outlined,
                                color: Colors.white,
                                size: 26,
                              ),
                            ),
                          const SizedBox(width: 14),
                          Flexible(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  branding.companyName,
                                  textAlign: TextAlign.left,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF111111),
                                  ),
                                ),
                                if (branding.phone.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    'Phone: ${branding.phone}',
                                    textAlign: TextAlign.left,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: Color(0xFF333333),
                                    ),
                                  ),
                                ],
                                if (branding.email.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    'Email: ${branding.email}',
                                    textAlign: TextAlign.left,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: Color(0xFF333333),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                Container(
                  padding: const EdgeInsets.only(bottom: 6),
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: hasLetterhead
                            ? const Color(0xFF111111)
                            : const Color(0xFFCCCCCC),
                        width: hasLetterhead ? 1.5 : 0.8,
                      ),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Text(
                          'Payment Receipt',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF111111),
                          ),
                        ),
                      ),
                      if (data.receiptNo.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            '#${data.receiptNo}',
                            textAlign: TextAlign.right,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Color(branding.brandPrimaryColorHex),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 5,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            data.memberName,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12.5,
                            ),
                          ),
                          if (data.memberPhone.isNotEmpty)
                            Text(
                              'Phone : ${data.memberPhone}',
                              style: const TextStyle(fontSize: 11.5),
                            ),
                          if (data.memberEmail.isNotEmpty)
                            Text(
                              'Email : ${data.memberEmail}',
                              style: const TextStyle(fontSize: 11.5),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 6,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            'Receipt Number : ${data.receiptNo}',
                            textAlign: TextAlign.right,
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          Text(
                            'Reference No. : ${data.txnNo}',
                            textAlign: TextAlign.right,
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          Text(
                            'Receipt Date : ${data.receiptDate}',
                            textAlign: TextAlign.right,
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          Text(
                            'Payment Mode : ${data.paymentMode}',
                            textAlign: TextAlign.right,
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          Text(
                            'Payment Status : ${data.paymentStatus}',
                            textAlign: TextAlign.right,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Text(
                  'Enrolled Program Details',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 11.5,
                    color: Color(0xFF111111),
                  ),
                ),
                const SizedBox(height: 4),
                _fallbackEnrolledProgramTable(data),
                const SizedBox(height: 10),
                _fallbackTransactionAndTotalsRow(data),
                if (data.hasClinicalProfile) ...[
                  const SizedBox(height: 10),
                  const Text(
                    'Clinical Profile & Targets',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 11.5,
                      color: Color(0xFF111111),
                    ),
                  ),
                  const SizedBox(height: 4),
                  _fallbackClinicalTable(data),
                ],
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    border: Border.all(
                      color: const Color(0xFFE2E8F0),
                      width: 0.8,
                    ),
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: Text(
                    data.amountInWords,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 10.5,
                      color: Color(0xFF111111),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      const Text(
                        'Issued By / Authorized Signatory',
                        style: TextStyle(fontSize: 10.5, color: Color(0xFF111111)),
                      ),
                      if (prepared.assets.signatureBytes != null) ...[
                        const SizedBox(height: 4),
                        SizedBox(
                          height: 32,
                          child: Image.memory(
                            prepared.assets.signatureBytes!,
                            fit: BoxFit.contain,
                          ),
                        ),
                      ] else
                        const SizedBox(height: 18),
                      Container(
                        constraints: const BoxConstraints(minWidth: 110),
                        padding: const EdgeInsets.only(top: 4),
                        decoration: const BoxDecoration(
                          border: Border(
                            top: BorderSide(color: Color(0xFF111111), width: 0.8),
                          ),
                        ),
                        child: Text(
                          data.authorizedSignatory,
                          textAlign: TextAlign.right,
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF111111),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Terms & Guidelines:',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 11,
                    color: Color(0xFF111111),
                  ),
                ),
                const SizedBox(height: 4),
                if (data.termsAndConditions.isNotEmpty)
                  Text(
                    data.termsAndConditions,
                    style: const TextStyle(fontSize: 9.5, color: Color(0xFF333333)),
                  )
                else
                  ...const [
                    '1. Membership fees are non-refundable and non-transferable under any circumstances.',
                    '2. Programs must be utilized within the validity period; no extensions allowed.',
                    '3. Please retain this receipt for future reference and verification.',
                    '4. The management reserves the right to modify guidelines without prior notice.',
                    '5. Attendance must be recorded digitally at the portal for clinical tracking.',
                  ].map(
                    (line) => Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Text(
                        line,
                        style: const TextStyle(
                          fontSize: 9.5,
                          color: Color(0xFF333333),
                        ),
                      ),
                    ),
                  ),
                if (!isContentOnly && branding.footerText.trim().isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    branding.footerText.trim(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 10, color: Colors.black54),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _fallbackCell(
    String text, {
    bool bold = false,
    Color color = const Color(0xFF111111),
    TextAlign align = TextAlign.left,
    Color? bgColor,
    double fontSize = 9.5,
  }) {
    return Container(
      color: bgColor,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: Text(
        text,
        textAlign: align,
        softWrap: true,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
          color: color,
        ),
      ),
    );
  }

  Widget _fallbackEnrolledProgramTable(MemberReceiptData data) {
    return Table(
      border: TableBorder.all(color: const Color(0xFFBBBBBB), width: 0.7),
      columnWidths: const {
        0: FlexColumnWidth(2.4),
        1: FlexColumnWidth(1.2),
        2: FlexColumnWidth(1.2),
        3: FlexColumnWidth(1.15),
        4: FlexColumnWidth(1.0),
        5: FlexColumnWidth(1.15),
      },
      children: [
        TableRow(
          decoration: const BoxDecoration(color: Color(0xFFF0F0F0)),
          children: [
            _fallbackCell('Description', bold: true),
            _fallbackCell('Start Date', bold: true),
            _fallbackCell('Expiry Date', bold: true),
            _fallbackCell('Plan Value', bold: true),
            _fallbackCell('Discount', bold: true),
            _fallbackCell('Net Total', bold: true),
          ],
        ),
        TableRow(
          children: [
            _fallbackCell(data.planLabel, bold: true),
            _fallbackCell(data.startDate),
            _fallbackCell(data.endDate),
            _fallbackCell('₹${data.planValue.toStringAsFixed(2)}'),
            _fallbackCell(data.discountDisplay),
            _fallbackCell('₹${data.netPlanValue.toStringAsFixed(2)}', bold: true),
          ],
        ),
      ],
    );
  }

  Widget _fallbackTransactionAndTotalsRow(MemberReceiptData data) {
    final accent = Color(data.branding.brandPrimaryColorHex);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 13,
          child: Container(
            decoration: BoxDecoration(
              border: Border.all(color: const Color(0xFFBBBBBB), width: 0.7),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  color: const Color(0xFFD0D0D0),
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: const Text(
                    'Transaction History Summary',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF111111),
                    ),
                  ),
                ),
                Table(
                  border: TableBorder.all(
                    color: const Color(0xFFBBBBBB),
                    width: 0.6,
                  ),
                  children: [
                    TableRow(
                      decoration: const BoxDecoration(color: Color(0xFFF5F5F5)),
                      children: [
                        _fallbackCell('Date', bold: true, fontSize: 9),
                        _fallbackCell('Type', bold: true, fontSize: 9),
                        _fallbackCell('Method', bold: true, fontSize: 9),
                        _fallbackCell(
                          'This Transaction',
                          bold: true,
                          fontSize: 9,
                          align: TextAlign.right,
                        ),
                      ],
                    ),
                    ...data.transactions.map(
                      (tx) => TableRow(
                        children: [
                          _fallbackCell(tx.date, fontSize: 9),
                          _fallbackCell(tx.type, fontSize: 9),
                          _fallbackCell(tx.method, fontSize: 9),
                          _fallbackCell(
                            '₹${tx.amount.toStringAsFixed(2)}',
                            bold: true,
                            fontSize: 9,
                            align: TextAlign.right,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Text(
                          'TOTAL PAID (Current Trans.)',
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '₹${data.thisTransactionAmount.toStringAsFixed(2)}',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: accent,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          flex: 9,
          child: Container(
            decoration: BoxDecoration(
              border: Border.all(color: const Color(0xFF111111), width: 1.2),
            ),
            child: Table(
              border: const TableBorder(
                horizontalInside: BorderSide(
                  color: Color(0xFFBBBBBB),
                  width: 0.7,
                ),
                verticalInside: BorderSide(
                  color: Color(0xFFBBBBBB),
                  width: 0.7,
                ),
              ),
              children: [
                TableRow(
                  children: [
                    _fallbackCell('Total Plan', bold: true, fontSize: 9),
                    _fallbackCell(
                      '₹${data.netPlanValue.toStringAsFixed(2)}',
                      bold: true,
                      fontSize: 9,
                      align: TextAlign.right,
                      bgColor: const Color(0xFFF8FAFC),
                    ),
                  ],
                ),
                TableRow(
                  children: [
                    _fallbackCell('Total Paid', bold: true, fontSize: 9),
                    _fallbackCell(
                      '₹${data.totalPaid.toStringAsFixed(2)}',
                      bold: true,
                      fontSize: 9,
                      color: accent,
                      align: TextAlign.right,
                    ),
                  ],
                ),
                TableRow(
                  children: [
                    _fallbackCell('Due Amount', bold: true, fontSize: 9),
                    _fallbackCell(
                      '₹${data.dueAmount.toStringAsFixed(2)}',
                      bold: true,
                      fontSize: 9,
                      color: const Color(0xFFD62828),
                      align: TextAlign.right,
                    ),
                  ],
                ),
                TableRow(
                  children: [
                    _fallbackCell(
                      'Next Payment Date',
                      bold: true,
                      fontSize: 9,
                    ),
                    _fallbackCell(
                      data.nextPaymentDate,
                      bold: true,
                      fontSize: 9,
                      align: TextAlign.right,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _fallbackClinicalTable(MemberReceiptData data) {
    return Table(
      border: TableBorder.all(color: const Color(0xFFBBBBBB), width: 0.7),
      children: [
        TableRow(
          children: [
            _fallbackCell(
              'Body Goals:\n${data.bodyGoals.isEmpty ? '-' : data.bodyGoals}',
              fontSize: 9.5,
            ),
            _fallbackCell(
              'Assigned Specialist:\n${data.assignedSpecialist.isEmpty ? '-' : data.assignedSpecialist}',
              fontSize: 9.5,
            ),
          ],
        ),
        TableRow(
          children: [
            _fallbackCell(
              'Clinical Conditions:\n${data.clinicalConditions.isEmpty ? '-' : data.clinicalConditions}',
              fontSize: 9.5,
            ),
            _fallbackCell(
              'Dietary Preferences:\n${data.dietaryPreferences.isEmpty ? '-' : data.dietaryPreferences}',
              fontSize: 9.5,
            ),
          ],
        ),
      ],
    );
  }
}
