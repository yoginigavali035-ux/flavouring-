import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import 'models/nutra_membership_model.dart';

typedef MembershipProfileFetcher = Future<Map<String, dynamic>?> Function();
typedef MembershipPlansFetcher = Future<List<dynamic>> Function();
typedef MembershipRenewalRequester = Future<Map<String, dynamic>?> Function(
  String planId,
  String startDate,
);
typedef MembershipPaymentSubmitter = Future<Map<String, dynamic>?> Function(
  Map<String, dynamic> payload,
);
typedef MembershipAttendanceFetcher = Future<Map<String, dynamic>?> Function(
  int year,
  int month,
);
typedef ReceiptPayloadFetcher = Future<Map<String, dynamic>?> Function(
  String paymentId,
  String memberId,
);
typedef ClinicBrandingFetcher = Future<Map<String, dynamic>?> Function();
typedef ReceiptAssetFetcher = Future<Uint8List?> Function(String url);
typedef ReceiptPdfRasterizer = Future<List<Uint8List>> Function(
  Uint8List pdfBytes,
);
typedef ReceiptPdfDownloader = Future<bool> Function(
  Uint8List pdfBytes,
  String filename,
);
typedef ReceiptPdfPrinter = Future<bool> Function(
  Uint8List pdfBytes,
  String filename,
);

enum MembershipStatusKind { active, expired, pending, unconfirmed }

class MembershipStatusResolution {
  final MembershipStatusKind kind;
  final String label;
  final int? daysRemaining;
  final int? totalDays;
  final double? progress;

  const MembershipStatusResolution({
    required this.kind,
    required this.label,
    this.daysRemaining,
    this.totalDays,
    this.progress,
  });

  bool get isActive => kind == MembershipStatusKind.active;
  bool get isExpired => kind == MembershipStatusKind.expired;
  bool get isUnconfirmed => kind == MembershipStatusKind.unconfirmed;
  bool get canShowDaysRemaining => daysRemaining != null;
  bool get canShowProgress =>
      daysRemaining != null && progress != null && totalDays != null && totalDays! > 0;
}

/// Shared clinic theme tokens, formatters, status resolver, and clinic widgets
/// for the Nutricare Clinic member Membership module.
class MembershipTheme {
  static const Color forestGreen = Color(BrandHex.primary);
  static const Color warmIvory = Color(0xFFF7F7F2);
  static const Color warmWhite = Color(0xFFFCFDF9);
  static const Color darkGreenText = Color(BrandHex.ink);
  static const Color mutedText = Color(BrandHex.inkMuted);
  static const Color heroMintBg = Color(BrandHex.tint9);
  static const Color paleSage = Color(BrandHex.tint1);
  static const Color sageBorder = Color(BrandHex.tint8);
  static const Color cardBorder = Color(BrandHex.tint6);
  static const Color mintSelectedFill = Color(BrandHex.tintFresh);
  static const Color limeAccent = Color(0xFF84CC16);
  static const Color amberBg = Color(0xFFFDE68A);
  static const Color amberBorder = Color(0xFFF59E0B);
  static const Color amberText = Color(0xFF78350F);
  static const Color errorBg = Color(0xFFFEE2E2);
  static const Color errorBorder = Color(0xFFFCA5A5);
  static const Color errorText = Color(0xFFB91C1C);

  static final NumberFormat _inrFormatter = NumberFormat('#,##,##0.##', 'en_IN');

  /// Formats a rupee value cleanly with Indian digit grouping, or 'Not recorded' when null.
  static String formatAmount(double? value, {String fallback = 'Not recorded'}) {
    if (value == null) return fallback;
    final clean = (value - value.round()).abs() < 0.005 ? value.round() : value;
    return '₹${_inrFormatter.format(clean)}';
  }

  /// Formats an ISO/date string for display, returning 'Not recorded' when blank/invalid.
  static String formatDate(String? dateStr) {
    final trimmed = dateStr?.trim() ?? '';
    if (trimmed.isEmpty || trimmed.toLowerCase() == 'null') {
      return 'Not recorded';
    }
    final parsed = DateTime.tryParse(trimmed);
    if (parsed != null) {
      return DateFormat('dd MMM yyyy').format(parsed);
    }
    return trimmed.split('T').first;
  }

  /// Parses an optional ISO/date string cleanly, returning null when unparseable.
  static DateTime? parseDate(String? dateStr) {
    final trimmed = dateStr?.trim() ?? '';
    if (trimmed.isEmpty || trimmed.toLowerCase() == 'null') return null;
    return DateTime.tryParse(trimmed);
  }

  /// Converts a billingCycle into a human-readable unit suffix for switch review.
  static String formatBillingTerm(String billingCycle, int customDays) {
    final normalized = billingCycle.trim().toLowerCase();
    switch (normalized) {
      case 'monthly':
      case 'month':
        return 'per month';
      case 'quarterly':
      case 'quarter':
        return 'per quarter';
      case 'half-yearly':
      case 'half_yearly':
      case 'half yearly':
      case 'semi-annual':
      case 'semiannual':
        return 'per 6 months';
      case 'yearly':
      case 'annual':
      case 'year':
        return 'per year';
      case 'weekly':
      case 'week':
        return 'per week';
      default:
        if (customDays > 0) return 'per $customDays days';
        return normalized.isNotEmpty ? normalized : 'per term';
    }
  }

  /// Resolves membership status and date-backed remaining days / progress once.
  static MembershipStatusResolution resolveStatus(
    NutraMemberProfileModel member, {
    DateTime? now,
  }) {
    final current = now ?? DateTime.now();
    final today = DateTime(current.year, current.month, current.day);

    final start = parseDate(member.startDate);
    final expiry = parseDate(member.expiryDate);
    final startDay = start != null ? DateTime(start.year, start.month, start.day) : null;
    final expiryDay = expiry != null ? DateTime(expiry.year, expiry.month, expiry.day) : null;

    final signals = <String>[
      if (member.rawStatus != null && member.rawStatus!.trim().isNotEmpty)
        member.rawStatus!.trim().toLowerCase(),
      if (member.rawMembershipStatus != null &&
          member.rawMembershipStatus!.trim().isNotEmpty)
        member.rawMembershipStatus!.trim().toLowerCase(),
    ];

    final bool saysActive =
        signals.any((s) => s == 'active') || member.rawIsActive == true;
    final bool saysExpired = signals.any(
          (s) => s == 'expired' || s == 'inactive' || s == 'ended',
        ) ||
        member.rawIsActive == false ||
        member.rawIsExpired == true;
    final String otherStatus = signals.firstWhere(
      (s) =>
          s != 'active' &&
          s != 'expired' &&
          s != 'inactive' &&
          s != 'ended' &&
          s.isNotEmpty,
      orElse: () => '',
    );

    final bool hasConflictInText = saysActive && saysExpired;
    final bool hasDatesConflict =
        (saysActive && expiryDay != null && expiryDay.isBefore(today)) ||
            (saysExpired && expiryDay != null && !expiryDay.isBefore(today));

    MembershipStatusKind kind;
    String label;

    if (otherStatus.isNotEmpty && !saysActive && !saysExpired) {
      kind = MembershipStatusKind.pending;
      label = otherStatus[0].toUpperCase() + otherStatus.substring(1);
    } else if (hasConflictInText || hasDatesConflict) {
      if (expiryDay != null) {
        if (expiryDay.isBefore(today)) {
          kind = MembershipStatusKind.expired;
          label = 'Expired';
        } else {
          kind = MembershipStatusKind.active;
          label = 'Active';
        }
      } else {
        kind = MembershipStatusKind.unconfirmed;
        label = 'Status unconfirmed';
      }
    } else if (saysExpired) {
      kind = MembershipStatusKind.expired;
      label = 'Expired';
    } else if (saysActive) {
      if (expiryDay != null && expiryDay.isBefore(today)) {
        kind = MembershipStatusKind.expired;
        label = 'Expired';
      } else {
        kind = MembershipStatusKind.active;
        label = 'Active';
      }
    } else if (expiryDay != null) {
      if (expiryDay.isBefore(today)) {
        kind = MembershipStatusKind.expired;
        label = 'Expired';
      } else {
        kind = MembershipStatusKind.active;
        label = 'Active';
      }
    } else {
      kind = MembershipStatusKind.unconfirmed;
      label = 'Status unconfirmed';
    }

    int? daysRemaining;
    int? totalDays;
    double? progress;

    if (expiryDay != null &&
        kind != MembershipStatusKind.unconfirmed &&
        !expiryDay.isBefore(today)) {
      daysRemaining = expiryDay.difference(today).inDays;
      if (startDay != null && expiryDay.isAfter(startDay)) {
        totalDays = expiryDay.difference(startDay).inDays;
        if (totalDays > 0) {
          progress = (daysRemaining / totalDays).clamp(0.0, 1.0);
        }
      }
    }

    return MembershipStatusResolution(
      kind: kind,
      label: label,
      daysRemaining: daysRemaining,
      totalDays: totalDays,
      progress: progress,
    );
  }

  static Color badgeBg(MembershipStatusKind kind) {
    switch (kind) {
      case MembershipStatusKind.active:
        return mintSelectedFill;
      case MembershipStatusKind.expired:
        return errorBg;
      case MembershipStatusKind.pending:
      case MembershipStatusKind.unconfirmed:
        return amberBg;
    }
  }

  static Color badgeBorder(MembershipStatusKind kind) {
    switch (kind) {
      case MembershipStatusKind.active:
        return sageBorder;
      case MembershipStatusKind.expired:
        return errorBorder;
      case MembershipStatusKind.pending:
      case MembershipStatusKind.unconfirmed:
        return amberBorder.withValues(alpha: 0.45);
    }
  }

  static Color badgeText(MembershipStatusKind kind) {
    switch (kind) {
      case MembershipStatusKind.active:
        return forestGreen;
      case MembershipStatusKind.expired:
        return errorText;
      case MembershipStatusKind.pending:
      case MembershipStatusKind.unconfirmed:
        return amberText;
    }
  }

  /// Clinic-themed ThemeData override for modal date pickers and dialogs.
  static ThemeData pickerTheme(BuildContext context) {
    return Theme.of(context).copyWith(
      colorScheme: const ColorScheme.light(
        primary: forestGreen,
        onPrimary: Colors.white,
        surface: warmWhite,
        onSurface: darkGreenText,
      ),
      dialogTheme: const DialogThemeData(backgroundColor: warmWhite),
    );
  }
}

/// Decorative top-right botanical leaf artwork matching the clinic hero cards.
class MembershipLeafAccent extends StatelessWidget {
  final Color color;
  const MembershipLeafAccent({
    super.key,
    this.color = const Color(BrandHex.primaryMuted),
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(64, 52),
      painter: _LeafAccentPainter(color),
    );
  }
}

class _LeafAccentPainter extends CustomPainter {
  final Color color;
  _LeafAccentPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final fillPaint = Paint()
      ..color = color.withValues(alpha: 0.22)
      ..style = PaintingStyle.fill;
    final strokePaint = Paint()
      ..color = color.withValues(alpha: 0.7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final mainLeaf = Path()
      ..moveTo(size.width * 0.22, size.height * 0.62)
      ..quadraticBezierTo(
        size.width * 0.48,
        size.height * 0.14,
        size.width * 0.88,
        size.height * 0.16,
      )
      ..quadraticBezierTo(
        size.width * 0.72,
        size.height * 0.72,
        size.width * 0.22,
        size.height * 0.62,
      )
      ..close();
    canvas.drawPath(mainLeaf, fillPaint);
    canvas.drawPath(mainLeaf, strokePaint);
    canvas.drawLine(
      Offset(size.width * 0.22, size.height * 0.62),
      Offset(size.width * 0.78, size.height * 0.24),
      strokePaint,
    );

    final smallLeaf = Path()
      ..moveTo(size.width * 0.36, size.height * 0.74)
      ..quadraticBezierTo(
        size.width * 0.62,
        size.height * 0.56,
        size.width * 0.92,
        size.height * 0.70,
      )
      ..quadraticBezierTo(
        size.width * 0.66,
        size.height * 0.92,
        size.width * 0.36,
        size.height * 0.74,
      )
      ..close();
    canvas.drawPath(smallLeaf, fillPaint);
    canvas.drawPath(smallLeaf, strokePaint);
  }

  @override
  bool shouldRepaint(covariant _LeafAccentPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Empty-state calendar + leaf illustration matching the Attendance mockup.
class MembershipCalendarEmptyIllustration extends StatelessWidget {
  final double size;
  const MembershipCalendarEmptyIllustration({super.key, this.size = 96});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _CalendarEmptyPainter()),
    );
  }
}

class _CalendarEmptyPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    canvas.drawCircle(
      Offset(w * 0.5, h * 0.5),
      w * 0.44,
      Paint()..color = MembershipTheme.paleSage.withValues(alpha: 0.75),
    );

    final bodyRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.22, h * 0.25, w * 0.56, h * 0.52),
      const Radius.circular(10),
    );
    canvas.drawRRect(bodyRect, Paint()..color = MembershipTheme.warmWhite);
    canvas.drawRRect(
      bodyRect,
      Paint()
        ..color = MembershipTheme.sageBorder
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );

    final headerRect = RRect.fromRectAndCorners(
      Rect.fromLTWH(w * 0.22, h * 0.25, w * 0.56, h * 0.14),
      topLeft: const Radius.circular(10),
      topRight: const Radius.circular(10),
    );
    canvas.drawRRect(
      headerRect,
      Paint()..color = MembershipTheme.sageBorder.withValues(alpha: 0.9),
    );

    final gridPaint = Paint()..color = MembershipTheme.paleSage;
    for (int r = 0; r < 2; r++) {
      for (int c = 0; c < 3; c++) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              w * (0.29 + c * 0.15),
              h * (0.45 + r * 0.13),
              w * 0.10,
              h * 0.08,
            ),
            const Radius.circular(3),
          ),
          gridPaint,
        );
      }
    }

    // Small leaf badge at bottom right of calendar.
    final leafPath = Path()
      ..moveTo(w * 0.62, h * 0.79)
      ..quadraticBezierTo(w * 0.74, h * 0.58, w * 0.86, h * 0.63)
      ..quadraticBezierTo(w * 0.80, h * 0.83, w * 0.62, h * 0.79)
      ..close();
    canvas.drawPath(leafPath, Paint()..color = const Color(0xFF4D9459));
    canvas.drawLine(
      Offset(w * 0.62, h * 0.79),
      Offset(w * 0.82, h * 0.66),
      Paint()
        ..color = MembershipTheme.warmWhite
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Clinic-themed selector for months matching the warm-white / sage-border field
/// and pale-mint popup style with forest-green checkmarks.
class ClinicMembershipDropdown<T> extends StatefulWidget {
  final T value;
  final List<T> items;
  final String Function(T item) labelBuilder;
  final ValueChanged<T> onChanged;
  final IconData leadingIcon;
  final String semanticLabel;

  const ClinicMembershipDropdown({
    super.key,
    required this.value,
    required this.items,
    required this.labelBuilder,
    required this.onChanged,
    this.leadingIcon = Icons.calendar_today_outlined,
    required this.semanticLabel,
  });

  @override
  State<ClinicMembershipDropdown<T>> createState() =>
      _ClinicMembershipDropdownState<T>();
}

class _ClinicMembershipDropdownState<T>
    extends State<ClinicMembershipDropdown<T>> {
  final LayerLink _layerLink = LayerLink();
  final FocusNode _focusNode = FocusNode();
  OverlayEntry? _overlayEntry;
  bool _isOpen = false;
  bool _isFocused = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_handleFocusChange);
  }

  void _handleFocusChange() {
    if (mounted && _isFocused != _focusNode.hasFocus) {
      setState(() => _isFocused = _focusNode.hasFocus);
    }
  }

  @override
  void dispose() {
    _removeOverlay(notify: false);
    _focusNode.removeListener(_handleFocusChange);
    _focusNode.dispose();
    super.dispose();
  }

  void _toggleMenu() {
    if (_isOpen) {
      _removeOverlay();
    } else {
      _openOverlay();
    }
  }

  void _openOverlay() {
    final renderBox = context.findRenderObject() as RenderBox?;
    final overlayBox =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (renderBox == null || overlayBox == null) return;

    final fieldWidth = renderBox.size.width;
    final fieldOffset = renderBox.localToGlobal(Offset.zero, ancestor: overlayBox);
    final spaceBelow =
        overlayBox.size.height - (fieldOffset.dy + renderBox.size.height + 12);
    final maxMenuHeight = spaceBelow.clamp(160.0, 290.0);

    _overlayEntry = OverlayEntry(
      builder: (overlayContext) {
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _removeOverlay,
                child: const SizedBox.expand(),
              ),
            ),
            CompositedTransformFollower(
              link: _layerLink,
              showWhenUnlinked: false,
              targetAnchor: Alignment.bottomLeft,
              followerAnchor: Alignment.topLeft,
              offset: const Offset(0, 6),
              child: Material(
                color: Colors.transparent,
                child: Container(
                  width: fieldWidth,
                  constraints: BoxConstraints(maxHeight: maxMenuHeight),
                  decoration: BoxDecoration(
                    color: MembershipTheme.warmWhite,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: MembershipTheme.sageBorder,
                      width: 1.4,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.12),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(13),
                    child: ListView.builder(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      shrinkWrap: true,
                      itemCount: widget.items.length,
                      itemBuilder: (_, idx) {
                        final item = widget.items[idx];
                        final selected = item == widget.value;
                        return InkWell(
                          onTap: () {
                            _removeOverlay();
                            widget.onChanged(item);
                          },
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 11,
                            ),
                            color: selected
                                ? MembershipTheme.mintSelectedFill
                                : Colors.transparent,
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    widget.labelBuilder(item),
                                    style: TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: selected
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: MembershipTheme.darkGreenText,
                                    ),
                                  ),
                                ),
                                if (selected) ...[
                                  const SizedBox(width: 8),
                                  const Icon(
                                    Icons.check_rounded,
                                    size: 18,
                                    color: MembershipTheme.forestGreen,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );

    Overlay.of(context).insert(_overlayEntry!);
    setState(() => _isOpen = true);
  }

  void _removeOverlay({bool notify = true}) {
    _overlayEntry?.remove();
    _overlayEntry = null;
    if (notify && mounted) {
      setState(() => _isOpen = false);
    } else {
      _isOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final borderColor = _isFocused || _isOpen
        ? MembershipTheme.forestGreen
        : MembershipTheme.sageBorder;

    return Semantics(
      button: true,
      label: widget.semanticLabel,
      value: widget.labelBuilder(widget.value),
      child: CompositedTransformTarget(
        link: _layerLink,
        child: Focus(
          focusNode: _focusNode,
          onKeyEvent: (_, event) {
            if (event is KeyDownEvent &&
                (event.logicalKey == LogicalKeyboardKey.enter ||
                    event.logicalKey == LogicalKeyboardKey.space)) {
              _toggleMenu();
              return KeyEventResult.handled;
            }
            if (event is KeyDownEvent &&
                event.logicalKey == LogicalKeyboardKey.escape &&
                _isOpen) {
              _removeOverlay();
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: InkWell(
            onTap: () {
              _focusNode.requestFocus();
              _toggleMenu();
            },
            borderRadius: BorderRadius.circular(14),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              decoration: BoxDecoration(
                color: MembershipTheme.warmWhite,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: borderColor,
                  width: _isFocused || _isOpen ? 1.8 : 1.2,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    widget.leadingIcon,
                    size: 20,
                    color: MembershipTheme.forestGreen,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.labelBuilder(widget.value),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: MembershipTheme.darkGreenText,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    _isOpen
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: MembershipTheme.forestGreen,
                    size: 22,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
