import 'package:nutraite/core/brand/brand.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

typedef StoreProductsFetcher = Future<List<dynamic>> Function();
typedef StoreCartFetcher = Future<Map<String, dynamic>?> Function();
typedef StoreCartAdder = Future<Map<String, dynamic>?> Function(
  String productId,
  int quantity,
);
typedef StoreCartUpdater = Future<Map<String, dynamic>?> Function(
  String productId,
  int quantity,
);
typedef StoreCartRemover = Future<Map<String, dynamic>?> Function(
  String productId,
);
typedef StoreOrdersFetcher = Future<List<dynamic>> Function();
typedef StoreOrderSummaryFetcher = Future<Map<String, dynamic>?> Function();
typedef StoreOrderPlacer = Future<Map<String, dynamic>?> Function(
  Map<String, dynamic> payload,
);
typedef StoreOrderCanceller = Future<Map<String, dynamic>?> Function(
  String orderId,
);

/// Shared clinic theme tokens, custom dropdown, product thumbnail, and
/// empty-state illustrations for the Nutricare Clinic member Store.
class StoreTheme {
  static const Color forestGreen = Color(BrandHex.primary);
  static const Color warmIvory = Color(0xFFF7F7F2);
  static const Color warmWhite = Color(0xFFFCFDF9);
  static const Color darkGreenText = Color(BrandHex.ink);
  static const Color mutedText = Color(BrandHex.inkMuted);
  static const Color paleSage = Color(BrandHex.tint1);
  static const Color sageSummaryBg = Color(BrandHex.tint9);
  static const Color sageBorder = Color(BrandHex.tint8);
  static const Color cardBorder = Color(BrandHex.tint6);
  static const Color mintSelectedFill = Color(BrandHex.tintFresh);
  static const Color limeAccent = Color(0xFF84CC16);
  static const Color deliveredBadgeBg = Color(BrandHex.tint2);
  static const Color deliveredBadgeText = Color(0xFF0A5C2B);
  static const Color errorBg = Color(0xFFFEE2E2);
  static const Color errorBorder = Color(0xFFFCA5A5);
  static const Color errorText = Color(0xFFB91C1C);

  static String formatOrderStatusLabel(String raw) {
    final cleaned = raw.trim().replaceAll('_', ' ');
    if (cleaned.isEmpty) return 'Placed';
    switch (cleaned.toLowerCase()) {
      case 'order shipped':
      case 'shipped':
        return 'Shipped';
      case 'order confirm':
      case 'order confirmed':
      case 'confirm':
      case 'confirmed':
        return 'Confirmed';
      case 'placed':
        return 'Placed';
      case 'delivered':
        return 'Delivered';
      case 'completed':
        return 'Completed';
      case 'cancelled':
        return 'Cancelled';
      case 'rejected':
        return 'Rejected';
      case 'processing':
        return 'Processing';
      case 'approved':
        return 'Approved';
      default:
        return cleaned[0].toUpperCase() + cleaned.substring(1).toLowerCase();
    }
  }

  static Color statusPillBg(String status) {
    switch (formatOrderStatusLabel(status).toLowerCase()) {
      case 'delivered':
      case 'completed':
        return deliveredBadgeBg;
      case 'cancelled':
      case 'rejected':
        return errorBg;
      case 'shipped':
      case 'confirmed':
      case 'approved':
        return mintSelectedFill;
      case 'processing':
      case 'placed':
      default:
        return paleSage;
    }
  }

  static Color statusPillFg(String status) {
    switch (formatOrderStatusLabel(status).toLowerCase()) {
      case 'delivered':
      case 'completed':
        return deliveredBadgeText;
      case 'cancelled':
      case 'rejected':
        return errorText;
      case 'shipped':
      case 'confirmed':
      case 'approved':
        return forestGreen;
      case 'processing':
      case 'placed':
      default:
        return darkGreenText;
    }
  }
}

/// Square rounded product image with clinic-themed fallback icon.
class StoreProductImage extends StatelessWidget {
  final String? imageUrl;
  final double size;
  final double radius;

  const StoreProductImage({
    super.key,
    required this.imageUrl,
    this.size = 82,
    this.radius = 12,
  });

  @override
  Widget build(BuildContext context) {
    final clean = imageUrl?.trim() ?? '';
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Container(
        width: size,
        height: size,
        color: StoreTheme.paleSage.withValues(alpha: 0.7),
        child: clean.isNotEmpty
            ? Image.network(
                clean,
                width: size,
                height: size,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => _fallback(),
              )
            : _fallback(),
      ),
    );
  }

  Widget _fallback() => Center(
        child: Icon(
          Icons.shopping_bag_outlined,
          color: StoreTheme.forestGreen,
          size: size * 0.44,
        ),
      );
}

/// Clean clinic illustrations matching the empty states for Products, Cart, Orders.
class StoreEmptyIllustration extends StatelessWidget {
  final IconData icon;
  final double size;

  const StoreEmptyIllustration({
    super.key,
    required this.icon,
    this.size = 112,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: StoreTheme.paleSage.withValues(alpha: 0.85),
        shape: BoxShape.circle,
        border: Border.all(
          color: StoreTheme.sageBorder,
          width: 1.5,
        ),
      ),
      child: Icon(
        icon,
        size: size * 0.48,
        color: StoreTheme.forestGreen,
      ),
    );
  }
}

/// Small parcel box illustration matching the Orders empty state.
class StoreParcelEmptyIllustration extends StatelessWidget {
  final double size;

  const StoreParcelEmptyIllustration({super.key, this.size = 92});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _ParcelEmptyPainter()),
    );
  }
}

class _ParcelEmptyPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final darkStroke = Paint()
      ..color = StoreTheme.forestGreen
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Accent burst rays above the parcel.
    canvas.drawLine(
      Offset(w * 0.56, h * 0.14),
      Offset(w * 0.52, h * 0.24),
      darkStroke,
    );
    canvas.drawLine(
      Offset(w * 0.68, h * 0.17),
      Offset(w * 0.61, h * 0.25),
      darkStroke,
    );
    canvas.drawLine(
      Offset(w * 0.78, h * 0.27),
      Offset(w * 0.68, h * 0.30),
      darkStroke,
    );

    // Top face of parcel.
    final topFace = Path()
      ..moveTo(w * 0.22, h * 0.42)
      ..lineTo(w * 0.50, h * 0.30)
      ..lineTo(w * 0.78, h * 0.42)
      ..lineTo(w * 0.50, h * 0.54)
      ..close();
    canvas.drawPath(topFace, Paint()..color = const Color(BrandHex.tint10));
    canvas.drawPath(topFace, darkStroke);

    // Left front face.
    final leftFace = Path()
      ..moveTo(w * 0.22, h * 0.42)
      ..lineTo(w * 0.50, h * 0.54)
      ..lineTo(w * 0.50, h * 0.84)
      ..lineTo(w * 0.22, h * 0.72)
      ..close();
    canvas.drawPath(leftFace, Paint()..color = const Color(BrandHex.tintStrong));
    canvas.drawPath(leftFace, darkStroke);

    // Right side face (warm beige/ivory contrast like the mockup parcel).
    final rightFace = Path()
      ..moveTo(w * 0.50, h * 0.54)
      ..lineTo(w * 0.78, h * 0.42)
      ..lineTo(w * 0.78, h * 0.72)
      ..lineTo(w * 0.50, h * 0.84)
      ..close();
    canvas.drawPath(rightFace, Paint()..color = const Color(0xFFF3EBDD));
    canvas.drawPath(rightFace, darkStroke);

    // Diagonal parcel tape strip.
    final tape = Path()
      ..moveTo(w * 0.32, h * 0.377)
      ..lineTo(w * 0.40, h * 0.343)
      ..lineTo(w * 0.68, h * 0.463)
      ..lineTo(w * 0.68, h * 0.56)
      ..lineTo(w * 0.60, h * 0.595)
      ..lineTo(w * 0.60, h * 0.497)
      ..close();
    canvas.drawPath(tape, Paint()..color = const Color(0xFF459E56));
    canvas.drawPath(tape, darkStroke);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Clinic-themed dropdown with warm-white surface, pale-sage border,
/// forest-green chevron, pale-mint selected row + checkmark, and keyboard focus.
class ClinicStoreDropdown extends StatefulWidget {
  final String semanticLabel;
  final String value;
  final List<String> options;
  final ValueChanged<String> onChanged;

  const ClinicStoreDropdown({
    super.key,
    required this.semanticLabel,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  @override
  State<ClinicStoreDropdown> createState() => _ClinicStoreDropdownState();
}

class _ClinicStoreDropdownState extends State<ClinicStoreDropdown> {
  final GlobalKey _triggerKey = GlobalKey();
  final FocusNode _focusNode = FocusNode();
  bool _isFocused = false;
  bool _isMenuOpen = false;

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _openMenu() async {
    if (_isMenuOpen) return;
    final triggerCtx = _triggerKey.currentContext;
    if (triggerCtx == null) return;
    final triggerBox = triggerCtx.findRenderObject() as RenderBox?;
    final overlayBox =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (triggerBox == null || overlayBox == null || !triggerBox.hasSize) return;

    final Offset topLeft = triggerBox.localToGlobal(
      Offset.zero,
      ancestor: overlayBox,
    );
    final Rect triggerRect = topLeft & triggerBox.size;
    final MediaQueryData mediaQuery = MediaQuery.of(context);
    final String? current =
        widget.options.contains(widget.value) ? widget.value : null;

    setState(() => _isMenuOpen = true);
    final String? picked = await Navigator.of(context).push<String>(
      _StoreDropdownRoute(
        triggerRect: triggerRect,
        mediaQuery: mediaQuery,
        options: widget.options,
        selectedValue: current,
        semanticLabel: widget.semanticLabel,
      ),
    );

    if (!mounted) return;
    setState(() => _isMenuOpen = false);
    if (picked != null && picked != widget.value) {
      widget.onChanged(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final String current = widget.options.contains(widget.value)
        ? widget.value
        : (widget.options.isNotEmpty ? widget.options.first : '');
    final bool showFocusOutline = _isFocused || _isMenuOpen;

    return Semantics(
      button: true,
      label: widget.semanticLabel,
      value: current,
      child: Focus(
        focusNode: _focusNode,
        onFocusChange: (focused) => setState(() => _isFocused = focused),
        onKeyEvent: (node, event) {
          if (event is KeyDownEvent &&
              (event.logicalKey == LogicalKeyboardKey.enter ||
                  event.logicalKey == LogicalKeyboardKey.space ||
                  event.logicalKey == LogicalKeyboardKey.arrowDown)) {
            _openMenu();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: _triggerKey,
            onTap: _openMenu,
            canRequestFocus: false,
            borderRadius: BorderRadius.circular(14),
            child: InputDecorator(
              isFocused: showFocusOutline,
              decoration: InputDecoration(
                filled: true,
                fillColor: StoreTheme.warmWhite,
                hoverColor: Colors.transparent,
                focusColor: Colors.transparent,
                isDense: true,
                constraints: const BoxConstraints(minHeight: 48),
                contentPadding: const EdgeInsets.fromLTRB(14, 13, 12, 13),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(
                    color: StoreTheme.sageBorder,
                    width: 1.2,
                  ),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(
                    color: StoreTheme.sageBorder,
                    width: 1.2,
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(
                    color: StoreTheme.forestGreen,
                    width: 2.0,
                  ),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      current,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14.5,
                        height: 1.3,
                        fontWeight: FontWeight.w600,
                        color: StoreTheme.darkGreenText,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    _isMenuOpen
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: StoreTheme.forestGreen,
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

class _StoreDropdownRoute extends PopupRoute<String> {
  final Rect triggerRect;
  final MediaQueryData mediaQuery;
  final List<String> options;
  final String? selectedValue;
  final String semanticLabel;

  _StoreDropdownRoute({
    required this.triggerRect,
    required this.mediaQuery,
    required this.options,
    required this.selectedValue,
    required this.semanticLabel,
  });

  @override
  Color? get barrierColor => Colors.transparent;

  @override
  bool get barrierDismissible => true;

  @override
  String? get barrierLabel => 'Close $semanticLabel menu';

  @override
  Duration get transitionDuration => const Duration(milliseconds: 140);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final EdgeInsets safePadding = mediaQuery.padding;
    final double availableBelow =
        mediaQuery.size.height - safePadding.bottom - triggerRect.bottom - 12;
    final double availableAbove = triggerRect.top - safePadding.top - 12;
    final double maxMenuHeight = math
        .min(300.0, math.max(132.0, math.max(availableBelow, availableAbove)));

    return MediaQuery(
      data: mediaQuery,
      child: CustomSingleChildLayout(
        delegate: _StoreDropdownLayoutDelegate(
          triggerRect: triggerRect,
          safePadding: safePadding,
          screenWidth: mediaQuery.size.width,
          screenHeight: mediaQuery.size.height,
        ),
        child: FadeTransition(
          opacity: CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          ),
          child: Semantics(
            label: '$semanticLabel options',
            explicitChildNodes: true,
            child: FocusScope(
              autofocus: true,
              child: Container(
                constraints: BoxConstraints(
                  minWidth: triggerRect.width,
                  maxWidth: math.max(
                    triggerRect.width,
                    math.min(mediaQuery.size.width - 24, 320),
                  ),
                  maxHeight: maxMenuHeight,
                ),
                decoration: BoxDecoration(
                  color: StoreTheme.warmWhite,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: StoreTheme.sageBorder, width: 1.3),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x1C014024),
                      blurRadius: 14,
                      offset: Offset(0, 6),
                    ),
                    BoxShadow(
                      color: Color(0x0D000000),
                      blurRadius: 4,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(13),
                  child: Material(
                    color: StoreTheme.warmWhite,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(6),
                      child: IntrinsicWidth(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (int i = 0; i < options.length; i++)
                              _StoreDropdownOptionRow(
                                label: options[i],
                                isSelected: options[i] == selectedValue,
                                autofocus: options[i] == selectedValue ||
                                    (selectedValue == null && i == 0),
                                onSelect: () =>
                                    Navigator.of(context).pop(options[i]),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StoreDropdownLayoutDelegate extends SingleChildLayoutDelegate {
  final Rect triggerRect;
  final EdgeInsets safePadding;
  final double screenWidth;
  final double screenHeight;

  _StoreDropdownLayoutDelegate({
    required this.triggerRect,
    required this.safePadding,
    required this.screenWidth,
    required this.screenHeight,
  });

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final double maxW = math.max(
      triggerRect.width,
      math.min(screenWidth - 24, 320),
    );
    final double maxH = math.max(
      120.0,
      screenHeight - safePadding.top - safePadding.bottom - 24,
    );
    return BoxConstraints(
      minWidth: triggerRect.width,
      maxWidth: maxW,
      maxHeight: maxH,
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    const double gap = 6.0;
    const double edgeMargin = 12.0;

    double x = triggerRect.left;
    if (x + childSize.width > size.width - edgeMargin) {
      x = triggerRect.right - childSize.width;
    }
    x = x.clamp(
      edgeMargin,
      math.max(edgeMargin, size.width - edgeMargin - childSize.width),
    );

    final double belowTop = triggerRect.bottom + gap;
    final double aboveTop = triggerRect.top - gap - childSize.height;
    final double minTop = safePadding.top + edgeMargin;
    final double maxBottom = size.height - safePadding.bottom - edgeMargin;

    double y = belowTop;
    if (belowTop + childSize.height > maxBottom && aboveTop >= minTop) {
      y = aboveTop;
    } else if (belowTop + childSize.height > maxBottom) {
      y = math.max(minTop, maxBottom - childSize.height);
    }

    return Offset(x, y);
  }

  @override
  bool shouldRelayout(_StoreDropdownLayoutDelegate oldDelegate) {
    return triggerRect != oldDelegate.triggerRect ||
        safePadding != oldDelegate.safePadding ||
        screenWidth != oldDelegate.screenWidth ||
        screenHeight != oldDelegate.screenHeight;
  }
}

class _StoreDropdownOptionRow extends StatefulWidget {
  final String label;
  final bool isSelected;
  final bool autofocus;
  final VoidCallback onSelect;

  const _StoreDropdownOptionRow({
    required this.label,
    required this.isSelected,
    required this.autofocus,
    required this.onSelect,
  });

  @override
  State<_StoreDropdownOptionRow> createState() =>
      _StoreDropdownOptionRowState();
}

class _StoreDropdownOptionRowState extends State<_StoreDropdownOptionRow> {
  bool _isFocused = false;
  late FocusHighlightMode _highlightMode;

  @override
  void initState() {
    super.initState();
    _highlightMode = FocusManager.instance.highlightMode;
    FocusManager.instance.addHighlightModeListener(_handleHighlightModeChange);
  }

  @override
  void dispose() {
    FocusManager.instance
        .removeHighlightModeListener(_handleHighlightModeChange);
    super.dispose();
  }

  void _handleHighlightModeChange(FocusHighlightMode mode) {
    if (mounted && mode != _highlightMode) {
      setState(() => _highlightMode = mode);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool showKeyboardRing =
        _isFocused && _highlightMode == FocusHighlightMode.traditional;

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
            FocusScope.of(context).nextFocus(),
        const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
            FocusScope.of(context).previousFocus(),
      },
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          autofocus: widget.autofocus,
          onTap: widget.onSelect,
          onFocusChange: (focused) => setState(() => _isFocused = focused),
          borderRadius: BorderRadius.circular(10),
          hoverColor: const Color(0x0D014024),
          focusColor: Colors.transparent,
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            decoration: BoxDecoration(
              color: widget.isSelected
                  ? StoreTheme.mintSelectedFill
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              border: showKeyboardRing
                  ? Border.all(color: StoreTheme.forestGreen, width: 1.6)
                  : null,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.label,
                    softWrap: true,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight:
                          widget.isSelected ? FontWeight.w700 : FontWeight.w500,
                      color: StoreTheme.darkGreenText,
                    ),
                  ),
                ),
                if (widget.isSelected) ...[
                  const SizedBox(width: 8),
                  const Icon(
                    Icons.check_rounded,
                    size: 18,
                    color: StoreTheme.forestGreen,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
