import 'package:nutraite/core/brand/brand.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/api_constants.dart';

typedef HealthDataFetcher = Future<Map<String, dynamic>?> Function();
typedef HealthMetricsSaver = Future<Map<String, dynamic>?> Function(
  Map<String, dynamic> payload,
);
typedef BodyCompositionFetcher = Future<List<dynamic>> Function();
typedef BodyCompositionSaver = Future<Map<String, dynamic>?> Function(
  Map<String, dynamic> payload, {
  String? compositionId,
});
typedef BodyCompositionReportsFetcher = Future<List<dynamic>> Function();
typedef BodyCompositionReportOpener = Future<void> Function(String resolvedUrl);

class BmiCategorySpec {
  final String label;
  final String guideLabel;
  final String rangeLabel;
  final double? minInclusive;
  final double? maxExclusive;

  const BmiCategorySpec({
    required this.label,
    required this.guideLabel,
    required this.rangeLabel,
    this.minInclusive,
    this.maxExclusive,
  });
}

class HealthMetricsResult {
  final double bmi;
  final String bmiString;
  final int bmr;
  final String category;
  final double heightCm;

  const HealthMetricsResult({
    required this.bmi,
    required this.bmiString,
    required this.bmr,
    required this.category,
    required this.heightCm,
  });
}

/// Shared clinic palette, category classification, BMI/BMR math, and UI components
/// for the Nutricare Clinic member My Health module.
class HealthTheme {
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
  static const Color errorBg = Color(0xFFFEE2E2);
  static const Color errorBorder = Color(0xFFFCA5A5);
  static const Color errorText = Color(0xFFB91C1C);

  static final NumberFormat _intFormatter = NumberFormat('#,##0', 'en_US');

  static String formatBmr(int bmr) => _intFormatter.format(bmr);

  static String resolveMediaUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed.toLowerCase() == 'null') return '';
    if (trimmed.startsWith('http://') ||
        trimmed.startsWith('https://') ||
        trimmed.startsWith('data:')) {
      return trimmed;
    }
    final base = ApiConstants.imageBaseUrl.replaceAll(RegExp(r'/+$'), '');
    final cleaned = trimmed.replaceAll(RegExp(r'^/+'), '');
    return '$base/$cleaned';
  }

  static String formatHistoryDate(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed.toLowerCase() == 'null') {
      return 'Not recorded';
    }
    final match = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})').firstMatch(trimmed);
    if (match != null) {
      final y = int.tryParse(match.group(1)!);
      final m = int.tryParse(match.group(2)!);
      final d = int.tryParse(match.group(3)!);
      if (y != null && m != null && d != null) {
        return DateFormat('dd MMM yyyy').format(DateTime(y, m, d));
      }
    }
    final parsed = DateTime.tryParse(trimmed);
    if (parsed != null) {
      return DateFormat('dd MMM yyyy').format(parsed);
    }
    return trimmed;
  }

  static String formatShortAxisDate(String raw) {
    final trimmed = raw.trim();
    final match = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})').firstMatch(trimmed);
    if (match != null) {
      final y = int.tryParse(match.group(1)!);
      final m = int.tryParse(match.group(2)!);
      final d = int.tryParse(match.group(3)!);
      if (y != null && m != null && d != null) {
        return DateFormat('dd MMM').format(DateTime(y, m, d));
      }
    }
    final parsed = DateTime.tryParse(trimmed);
    if (parsed != null) {
      return DateFormat('dd MMM').format(parsed);
    }
    return trimmed;
  }

  static Color categoryBg(String cat) {
    switch (cat.trim().toLowerCase()) {
      case 'underweight':
        return const Color(0xFFDBEAFE);
      case 'normal':
      case 'normal weight':
        return mintSelectedFill;
      case 'overweight':
        return const Color(0xFFFDE68A);
      case 'obese':
        return errorBg;
      default:
        return paleSage;
    }
  }

  static Color categoryFg(String cat) {
    switch (cat.trim().toLowerCase()) {
      case 'underweight':
        return const Color(0xFF1E40AF);
      case 'normal':
      case 'normal weight':
        return forestGreen;
      case 'overweight':
        return const Color(0xFF78350F);
      case 'obese':
        return errorText;
      default:
        return mutedText;
    }
  }

  static Color categoryDot(String cat) {
    switch (cat.trim().toLowerCase()) {
      case 'underweight':
        return const Color(0xFF2563EB);
      case 'normal':
      case 'normal weight':
        return const Color(0xFF15803D);
      case 'overweight':
        return const Color(0xFFD97706);
      case 'obese':
        return const Color(0xFFDC2626);
      default:
        return mutedText;
    }
  }
}

/// Shared adult BMI classification and BMR / height-conversion calculations.
class HealthCalculator {
  static const List<BmiCategorySpec> bmiCategories = [
    BmiCategorySpec(
      label: 'Underweight',
      guideLabel: 'Underweight',
      rangeLabel: '< 18.5',
      maxExclusive: 18.5,
    ),
    BmiCategorySpec(
      label: 'Normal',
      guideLabel: 'Normal Weight',
      rangeLabel: '18.5 – 24.9',
      minInclusive: 18.5,
      maxExclusive: 25.0,
    ),
    BmiCategorySpec(
      label: 'Overweight',
      guideLabel: 'Overweight',
      rangeLabel: '25.0 – 29.9',
      minInclusive: 25.0,
      maxExclusive: 30.0,
    ),
    BmiCategorySpec(
      label: 'Obese',
      guideLabel: 'Obese',
      rangeLabel: '30.0 +',
      minInclusive: 30.0,
    ),
  ];

  static const String screeningNote =
      'BMI is a professional screening tool. Your Trainer and Nutra Coach will use this to fine-tune your fitness plan.';

  static String classifyBmi(double bmiVal) {
    for (final spec in bmiCategories) {
      final minOk = spec.minInclusive == null || bmiVal >= spec.minInclusive!;
      final maxOk = spec.maxExclusive == null || bmiVal < spec.maxExclusive!;
      if (minOk && maxOk) return spec.label;
    }
    return 'Obese';
  }

  static double? parseHeightToCm(String raw, String unit) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    if (unit == 'cm') {
      return double.tryParse(trimmed);
    } else if (unit == 'inch') {
      final inches = double.tryParse(trimmed);
      if (inches == null) return null;
      return inches * 2.54;
    } else if (unit == 'ft') {
      final parts = trimmed.split('.');
      final feet = int.tryParse(parts.isNotEmpty ? parts[0] : '');
      if (feet == null) return null;
      final inches = parts.length > 1 && parts[1].isNotEmpty
          ? (int.tryParse(parts[1]) ?? 0)
          : 0;
      return (feet * 30.48) + (inches * 2.54);
    }
    return null;
  }

  static String formatHeightForUnit(double heightCm, String unit) {
    if (unit == 'cm') {
      return heightCm.toStringAsFixed(1);
    } else if (unit == 'inch') {
      return (heightCm / 2.54).toStringAsFixed(1);
    } else if (unit == 'ft') {
      int totalInches = (heightCm / 2.54).round();
      final int feet = totalInches ~/ 12;
      final int inches = totalInches % 12;
      return '$feet.$inches';
    }
    return heightCm.toStringAsFixed(1);
  }

  static HealthMetricsResult? compute({
    required double? weightKg,
    required int? ageYears,
    required double? heightCm,
    required String gender,
  }) {
    if (weightKg == null ||
        ageYears == null ||
        heightCm == null ||
        weightKg <= 0 ||
        ageYears <= 0 ||
        heightCm < 50) {
      return null;
    }

    final hMeters = heightCm / 100.0;
    final bmiRaw = weightKg / (hMeters * hMeters);
    final bmiString = bmiRaw.toStringAsFixed(1);
    final bmiRounded = double.tryParse(bmiString) ?? bmiRaw;

    final double bmrRaw = gender.toLowerCase() == 'male'
        ? (10 * weightKg) + (6.25 * heightCm) - (5 * ageYears) + 5
        : (10 * weightKg) + (6.25 * heightCm) - (5 * ageYears) - 161;

    return HealthMetricsResult(
      bmi: bmiRounded,
      bmiString: bmiString,
      bmr: bmrRaw.round(),
      category: classifyBmi(bmiRaw),
      heightCm: heightCm,
    );
  }
}

/// Weighing scale illustration with subtle botanical leaf accent for Saved measurements.
class HealthScaleIllustration extends StatelessWidget {
  final double size;
  const HealthScaleIllustration({super.key, this.size = 78});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _ScalePainter()),
    );
  }
}

class _ScalePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final bodyRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.08, h * 0.1, w * 0.84, h * 0.8),
      Radius.circular(w * 0.18),
    );

    canvas.drawRRect(
      bodyRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFA9CE9F), Color(0xFF8AB980)],
        ).createShader(bodyRect.outerRect),
    );
    canvas.drawRRect(
      bodyRect,
      Paint()
        ..color = const Color(0xFF6B9E62)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );

    // Top dial window.
    final dialPath = Path()
      ..moveTo(w * 0.30, h * 0.24)
      ..quadraticBezierTo(w * 0.50, h * 0.17, w * 0.70, h * 0.24)
      ..lineTo(w * 0.65, h * 0.37)
      ..quadraticBezierTo(w * 0.50, h * 0.33, w * 0.35, h * 0.37)
      ..close();
    canvas.drawPath(dialPath, Paint()..color = HealthTheme.warmWhite);
    canvas.drawPath(
      dialPath,
      Paint()
        ..color = const Color(0xFF6B9E62)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    canvas.drawLine(
      Offset(w * 0.50, h * 0.34),
      Offset(w * 0.54, h * 0.23),
      Paint()
        ..color = HealthTheme.forestGreen
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round,
    );

    // Leaf emblem on lower scale face.
    final leaf = Path()
      ..moveTo(w * 0.34, h * 0.72)
      ..quadraticBezierTo(w * 0.48, h * 0.48, w * 0.66, h * 0.54)
      ..quadraticBezierTo(w * 0.58, h * 0.76, w * 0.34, h * 0.72)
      ..close();
    canvas.drawPath(
      leaf,
      Paint()..color = HealthTheme.forestGreen.withValues(alpha: 0.22),
    );
    canvas.drawPath(
      leaf,
      Paint()
        ..color = HealthTheme.forestGreen.withValues(alpha: 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Decorative leaf accent matching the Weight trend card.
class HealthLeafAccent extends StatelessWidget {
  const HealthLeafAccent({super.key});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(44, 34),
      painter: _HealthLeafPainter(),
    );
  }
}

class _HealthLeafPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final fillPaint = Paint()
      ..color = const Color(BrandHex.primaryMuted).withValues(alpha: 0.22);
    final strokePaint = Paint()
      ..color = const Color(BrandHex.primaryMuted).withValues(alpha: 0.75)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;

    final p1 = Path()
      ..moveTo(size.width * 0.12, size.height * 0.75)
      ..quadraticBezierTo(
        size.width * 0.45,
        size.height * 0.10,
        size.width * 0.90,
        size.height * 0.22,
      )
      ..quadraticBezierTo(
        size.width * 0.65,
        size.height * 0.85,
        size.width * 0.12,
        size.height * 0.75,
      )
      ..close();
    canvas.drawPath(p1, fillPaint);
    canvas.drawPath(p1, strokePaint);
    canvas.drawLine(
      Offset(size.width * 0.12, size.height * 0.75),
      Offset(size.width * 0.78, size.height * 0.30),
      strokePaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Clinic-themed height unit selector with warm-white field, pale-sage menu,
/// forest-green chevron, and mint highlight.
class ClinicHealthUnitDropdown extends StatefulWidget {
  final String value;
  final ValueChanged<String> onChanged;

  const ClinicHealthUnitDropdown({
    super.key,
    required this.value,
    required this.onChanged,
  });

  static const List<MapEntry<String, String>> options = [
    MapEntry('cm', 'cm'),
    MapEntry('ft', 'ft.in'),
    MapEntry('inch', 'inch'),
  ];

  @override
  State<ClinicHealthUnitDropdown> createState() =>
      _ClinicHealthUnitDropdownState();
}

class _ClinicHealthUnitDropdownState extends State<ClinicHealthUnitDropdown> {
  final GlobalKey _triggerKey = GlobalKey();
  final FocusNode _focusNode = FocusNode();
  bool _isFocused = false;
  bool _isOpen = false;

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  String _labelFor(String v) {
    for (final e in ClinicHealthUnitDropdown.options) {
      if (e.key == v) return e.value;
    }
    return v;
  }

  Future<void> _openMenu() async {
    if (_isOpen) return;
    final ctx = _triggerKey.currentContext;
    if (ctx == null) return;
    final triggerBox = ctx.findRenderObject() as RenderBox?;
    final overlayBox =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (triggerBox == null || overlayBox == null || !triggerBox.hasSize) return;

    final Offset topLeft = triggerBox.localToGlobal(
      Offset.zero,
      ancestor: overlayBox,
    );
    final Rect triggerRect = topLeft & triggerBox.size;
    final MediaQueryData mediaQuery = MediaQuery.of(context);

    setState(() => _isOpen = true);
    final String? picked = await Navigator.of(context).push<String>(
      _UnitMenuRoute(
        triggerRect: triggerRect,
        mediaQuery: mediaQuery,
        selected: widget.value,
      ),
    );
    if (!mounted) return;
    setState(() => _isOpen = false);
    if (picked != null && picked != widget.value) {
      widget.onChanged(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final borderColor = _isFocused || _isOpen
        ? HealthTheme.forestGreen
        : HealthTheme.sageBorder;

    return Semantics(
      button: true,
      label: 'Height unit',
      value: _labelFor(widget.value),
      child: Focus(
        focusNode: _focusNode,
        onFocusChange: (f) => setState(() => _isFocused = f),
        onKeyEvent: (_, event) {
          if (event is KeyDownEvent &&
              (event.logicalKey == LogicalKeyboardKey.enter ||
                  event.logicalKey == LogicalKeyboardKey.space)) {
            _openMenu();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: InkWell(
          key: _triggerKey,
          onTap: () {
            _focusNode.requestFocus();
            _openMenu();
          },
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(
              color: HealthTheme.warmWhite,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: borderColor,
                width: _isFocused || _isOpen ? 1.8 : 1.2,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _labelFor(widget.value),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: HealthTheme.darkGreenText,
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  _isOpen
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  color: HealthTheme.forestGreen,
                  size: 20,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _UnitMenuRoute extends PopupRoute<String> {
  final Rect triggerRect;
  final MediaQueryData mediaQuery;
  final String selected;

  _UnitMenuRoute({
    required this.triggerRect,
    required this.mediaQuery,
    required this.selected,
  });

  @override
  Color? get barrierColor => Colors.transparent;

  @override
  bool get barrierDismissible => true;

  @override
  String? get barrierLabel => 'Close height unit menu';

  @override
  Duration get transitionDuration => const Duration(milliseconds: 140);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return MediaQuery(
      data: mediaQuery,
      child: Stack(
        children: [
          Positioned(
            left: math.min(
              triggerRect.left,
              mediaQuery.size.width - math.max(triggerRect.width, 120) - 12,
            ),
            top: math.min(
              triggerRect.bottom + 6,
              mediaQuery.size.height - 170,
            ),
            width: math.max(triggerRect.width, 120),
            child: Material(
              color: Colors.transparent,
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: HealthTheme.warmWhite,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: HealthTheme.sageBorder, width: 1.3),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.12),
                      blurRadius: 14,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final opt in ClinicHealthUnitDropdown.options)
                      InkWell(
                        onTap: () => Navigator.of(context).pop(opt.key),
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: opt.key == selected
                                ? HealthTheme.mintSelectedFill
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  opt.value,
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: opt.key == selected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: HealthTheme.darkGreenText,
                                  ),
                                ),
                              ),
                              if (opt.key == selected)
                                const Icon(
                                  Icons.check_rounded,
                                  size: 17,
                                  color: HealthTheme.forestGreen,
                                ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
