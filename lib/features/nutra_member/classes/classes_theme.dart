import 'package:nutraite/core/brand/brand.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'models/gym_class_model.dart';

typedef ClassesListFetcher = Future<List<dynamic>> Function();
typedef MyClassesFetcher = Future<List<dynamic>> Function();
typedef ClassBooker = Future<Map<String, dynamic>?> Function(String classId);

/// Shared clinic theme tokens, custom dropdown, thumbnail, and detail modal
/// for the Nutricare Clinic Classes module.
class ClassesTheme {
  static const Color forestGreen = Color(BrandHex.primary);
  static const Color warmIvory = Color(0xFFF8F8F2);
  static const Color warmWhite = Color(0xFFFCFDF9);
  static const Color darkGreenText = Color(BrandHex.ink);
  static const Color mutedText = Color(BrandHex.inkMuted);
  static const Color paleSage = Color(BrandHex.tint1);
  static const Color tabTrackBg = Color(BrandHex.tint1);
  static const Color sageBorder = Color(BrandHex.tint8);
  static const Color cardBorder = Color(BrandHex.tint6);
  static const Color mintSelectedFill = Color(BrandHex.tintFresh);
  static const Color limeBg = Color(BrandHex.tintFresh);
  static const Color limeAccent = Color(0xFF65A30D);
  static const Color tealBg = Color(BrandHex.tint5);
  static const Color amberBg = Color(0xFFFEF3C7);
  static const Color peachBg = Color(0xFFFED7AA);
  static const Color coralBg = Color(0xFFFEE2E2);
  static const Color coralText = Color(0xFFB91C1C);

  static Color difficultyBg(String difficulty) {
    switch (difficulty.toLowerCase().trim()) {
      case 'low':
      case 'beginner':
        return limeBg;
      case 'high':
      case 'advanced':
        return coralBg;
      default:
        return peachBg;
    }
  }

  static Color difficultyText(String difficulty) {
    switch (difficulty.toLowerCase().trim()) {
      case 'low':
      case 'beginner':
        return forestGreen;
      case 'high':
      case 'advanced':
        return coralText;
      default:
        return const Color(0xFF9A3412);
    }
  }

  static Color difficultyStripe(String difficulty, {bool isBooked = false}) {
    if (isBooked) return limeAccent;
    switch (difficulty.toLowerCase().trim()) {
      case 'low':
      case 'beginner':
        return limeAccent;
      case 'high':
      case 'advanced':
        return const Color(0xFFE8604C);
      default:
        return const Color(0xFFF59E0B);
    }
  }
}

/// Square rounded class thumbnail with image support and crisp fallback icon.
class ClassThumbnail extends StatelessWidget {
  final GymClass gymClass;
  final double size;
  final double radius;

  const ClassThumbnail({
    super.key,
    required this.gymClass,
    this.size = 72,
    this.radius = 12,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Container(
        width: size,
        height: size,
        color: ClassesTheme.paleSage,
        child: gymClass.imageUrl.isNotEmpty
            ? Image.network(
                gymClass.imageUrl,
                width: size,
                height: size,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => _fallback(),
              )
            : _fallback(),
      ),
    );
  }

  Widget _fallback() {
    final lower = gymClass.className.toLowerCase();
    IconData icon = Icons.fitness_center_rounded;
    if (lower.contains('yoga') || lower.contains('pilates')) {
      icon = Icons.self_improvement_rounded;
    } else if (lower.contains('cardio') || lower.contains('run')) {
      icon = Icons.directions_run_rounded;
    } else if (lower.contains('spin') || lower.contains('cycl')) {
      icon = Icons.directions_bike_rounded;
    } else if (lower.contains('dance') || lower.contains('zumba')) {
      icon = Icons.music_note_rounded;
    } else if (lower.contains('box')) {
      icon = Icons.sports_mma_rounded;
    }
    return Center(
      child: Icon(
        icon,
        color: ClassesTheme.forestGreen,
        size: size * 0.48,
      ),
    );
  }
}

/// Decorative calendar illustration for empty schedule days.
class EmptyScheduleCalendarIllustration extends StatelessWidget {
  final double size;
  const EmptyScheduleCalendarIllustration({super.key, this.size = 64});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: ClassesTheme.paleSage.withValues(alpha: 0.7),
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Icon(
        Icons.calendar_month_rounded,
        size: size * 0.56,
        color: ClassesTheme.forestGreen,
      ),
    );
  }
}

/// Clinic-themed dropdown matching the warm-white surface, pale-sage border,
/// forest-green chevron, pale-mint selected item with checkmark, and keyboard focus.
class ClinicClassDropdown extends StatefulWidget {
  final String semanticLabel;
  final String value;
  final List<String> options;
  final ValueChanged<String> onChanged;

  const ClinicClassDropdown({
    super.key,
    required this.semanticLabel,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  @override
  State<ClinicClassDropdown> createState() => _ClinicClassDropdownState();
}

class _ClinicClassDropdownState extends State<ClinicClassDropdown> {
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
      _ClinicClassDropdownRoute(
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
            borderRadius: BorderRadius.circular(12),
            child: InputDecorator(
              isFocused: showFocusOutline,
              decoration: InputDecoration(
                filled: true,
                fillColor: ClassesTheme.warmWhite,
                hoverColor: Colors.transparent,
                focusColor: Colors.transparent,
                isDense: true,
                constraints: const BoxConstraints(minHeight: 48),
                contentPadding: const EdgeInsets.fromLTRB(12, 13, 10, 13),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(
                    color: ClassesTheme.sageBorder,
                    width: 1.2,
                  ),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(
                    color: ClassesTheme.sageBorder,
                    width: 1.2,
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(
                    color: ClassesTheme.forestGreen,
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
                        color: ClassesTheme.darkGreenText,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    _isMenuOpen
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: ClassesTheme.forestGreen,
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

class _ClinicClassDropdownRoute extends PopupRoute<String> {
  final Rect triggerRect;
  final MediaQueryData mediaQuery;
  final List<String> options;
  final String? selectedValue;
  final String semanticLabel;

  _ClinicClassDropdownRoute({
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
        delegate: _DropdownLayoutDelegate(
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
                    math.min(mediaQuery.size.width - 24, 300),
                  ),
                  maxHeight: maxMenuHeight,
                ),
                decoration: BoxDecoration(
                  color: ClassesTheme.warmWhite,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: ClassesTheme.sageBorder,
                    width: 1.3,
                  ),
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
                    color: ClassesTheme.warmWhite,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(6),
                      child: IntrinsicWidth(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (int i = 0; i < options.length; i++)
                              _DropdownOptionRow(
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

class _DropdownLayoutDelegate extends SingleChildLayoutDelegate {
  final Rect triggerRect;
  final EdgeInsets safePadding;
  final double screenWidth;
  final double screenHeight;

  _DropdownLayoutDelegate({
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
  bool shouldRelayout(_DropdownLayoutDelegate oldDelegate) {
    return triggerRect != oldDelegate.triggerRect ||
        safePadding != oldDelegate.safePadding ||
        screenWidth != oldDelegate.screenWidth ||
        screenHeight != oldDelegate.screenHeight;
  }
}

class _DropdownOptionRow extends StatefulWidget {
  final String label;
  final bool isSelected;
  final bool autofocus;
  final VoidCallback onSelect;

  const _DropdownOptionRow({
    required this.label,
    required this.isSelected,
    required this.autofocus,
    required this.onSelect,
  });

  @override
  State<_DropdownOptionRow> createState() => _DropdownOptionRowState();
}

class _DropdownOptionRowState extends State<_DropdownOptionRow> {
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
                  ? ClassesTheme.mintSelectedFill
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              border: showKeyboardRing
                  ? Border.all(color: ClassesTheme.forestGreen, width: 1.6)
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
                      color: ClassesTheme.darkGreenText,
                    ),
                  ),
                ),
                if (widget.isSelected) ...[
                  const SizedBox(width: 8),
                  const Icon(
                    Icons.check_rounded,
                    size: 18,
                    color: ClassesTheme.forestGreen,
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

/// Clinic-themed class details sheet showing description, schedule, trainer,
/// difficulty, capacity, and booking / booked state.
class ClassDetailsSheet extends StatelessWidget {
  final GymClass gymClass;
  final DateTime referenceNow;
  final bool isBooked;
  final bool isBooking;
  final VoidCallback? onBook;

  const ClassDetailsSheet({
    super.key,
    required this.gymClass,
    required this.referenceNow,
    required this.isBooked,
    required this.isBooking,
    this.onBook,
  });

  static Future<void> show(
    BuildContext context, {
    required GymClass gymClass,
    required DateTime referenceNow,
    required bool isBooked,
    required bool isBooking,
    VoidCallback? onBook,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => ClassDetailsSheet(
        gymClass: gymClass,
        referenceNow: referenceNow,
        isBooked: isBooked,
        isBooking: isBooking,
        onBook: onBook,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dateLabel = gymClass.formatDateLabelFrom(referenceNow);

    return Container(
      decoration: const BoxDecoration(
        color: ClassesTheme.warmIvory,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        MediaQuery.of(context).padding.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: ClassesTheme.sageBorder,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClassThumbnail(gymClass: gymClass, size: 68, radius: 14),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        gymClass.className,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: ClassesTheme.darkGreenText,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'With ${gymClass.trainerName}',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: ClassesTheme.mutedText,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: ClassesTheme.difficultyBg(gymClass.difficulty),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          gymClass.difficulty,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color:
                                ClassesTheme.difficultyText(gymClass.difficulty),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(
                    Icons.close_rounded,
                    color: ClassesTheme.mutedText,
                  ),
                  tooltip: 'Close',
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: ClassesTheme.paleSage,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: ClassesTheme.sageBorder),
              ),
              child: Wrap(
                spacing: 16,
                runSpacing: 10,
                children: [
                  _infoItem(Icons.calendar_today_outlined, 'Date', dateLabel),
                  _infoItem(
                    Icons.access_time_rounded,
                    'Time',
                    '${gymClass.startTime} – ${gymClass.endTime}',
                  ),
                  _infoItem(
                    Icons.location_on_outlined,
                    'Location',
                    gymClass.location,
                  ),
                  _infoItem(
                    Icons.people_outline_rounded,
                    'Spots',
                    '${gymClass.enrolledMembersCount}/${gymClass.totalCapacity}',
                  ),
                ],
              ),
            ),
            if (gymClass.description.isNotEmpty) ...[
              const SizedBox(height: 16),
              const Text(
                'About this class',
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: ClassesTheme.darkGreenText,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                gymClass.description,
                style: const TextStyle(
                  fontSize: 14,
                  color: ClassesTheme.mutedText,
                  height: 1.45,
                ),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _metaTile('Focus', gymClass.focusArea),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _metaTile('Equipment', gymClass.equipment),
                ),
              ],
            ),
            const SizedBox(height: 18),
            if (isBooked)
              Container(
                height: 50,
                decoration: BoxDecoration(
                  color: ClassesTheme.mintSelectedFill,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: ClassesTheme.forestGreen),
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.check_circle_rounded,
                      color: ClassesTheme.forestGreen,
                      size: 20,
                    ),
                    SizedBox(width: 8),
                    Text(
                      'Booked',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: ClassesTheme.forestGreen,
                      ),
                    ),
                  ],
                ),
              )
            else
              SizedBox(
                height: 50,
                child: ElevatedButton(
                  onPressed: (gymClass.isFull || isBooking || onBook == null)
                      ? null
                      : () {
                          Navigator.pop(context);
                          onBook!();
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: ClassesTheme.forestGreen,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor:
                        ClassesTheme.sageBorder.withValues(alpha: 0.7),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(
                    isBooking
                        ? 'Booking...'
                        : (gymClass.isFull ? 'Class Full' : 'Book class'),
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _infoItem(IconData icon, String label, String val) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: ClassesTheme.forestGreen),
          const SizedBox(width: 6),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11,
                  color: ClassesTheme.mutedText,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                val,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: ClassesTheme.darkGreenText,
                ),
              ),
            ],
          ),
        ],
      );

  Widget _metaTile(String label, String val) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: ClassesTheme.warmWhite,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: ClassesTheme.cardBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: ClassesTheme.mutedText,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              val,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: ClassesTheme.darkGreenText,
              ),
            ),
          ],
        ),
      );
}
