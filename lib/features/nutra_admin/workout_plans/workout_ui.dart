import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';

import '../../nutra_member/workouts/exercise_media.dart';

/// Nutricare admin palette (same values as the redesigned admin screens).
class WorkoutPalette {
  static const Color forestGreen = Color(BrandHex.primary);
  static const Color background = Color(0xFFF7F7F2);
  static const Color surface = Colors.white;
  static const Color sageBorder = Color(BrandHex.tint3);
  static const Color sageSoft = Color(BrandHex.tint1);
  static const Color mint = Color(BrandHex.tintFresh);
  static const Color darkText = Color(BrandHex.ink);
  static const Color mutedText = Color(BrandHex.inkSubtle);
  static const Color neutralPill = Color(0xFFEFF1EE);
  static const Color danger = Color(0xFFB42318);
  static const Color dangerSoft = Color(0xFFFDECEA);
  static const Color disabledBg = Color(0xFFE6E8E4);
  static const Color disabledText = Color(0xFF8A958E);
}

AppBar workoutAppBar({
  required String title,
  Widget? leading,
  List<Widget>? actions,
}) =>
    AppBar(
      backgroundColor: WorkoutPalette.forestGreen,
      foregroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
      leading: leading,
      title: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w700,
          fontSize: 19,
        ),
      ),
      actions: actions,
    );

InputDecoration workoutInputDecoration({
  String? hint,
  Widget? prefixIcon,
  Widget? suffixIcon,
  String? errorText,
  bool dense = false,
}) {
  OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: c, width: w),
      );
  return InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(color: WorkoutPalette.mutedText, fontSize: 14.5),
    prefixIcon: prefixIcon,
    suffixIcon: suffixIcon,
    errorText: errorText,
    filled: true,
    fillColor: WorkoutPalette.surface,
    isDense: true,
    contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: dense ? 11 : 14),
    border: border(WorkoutPalette.sageBorder),
    enabledBorder: border(WorkoutPalette.sageBorder),
    focusedBorder: border(WorkoutPalette.forestGreen, 1.6),
    errorBorder: border(WorkoutPalette.danger),
    focusedErrorBorder: border(WorkoutPalette.danger, 1.6),
  );
}

class WorkoutFieldLabel extends StatelessWidget {
  const WorkoutFieldLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: WorkoutPalette.darkText,
          ),
        ),
      );
}

class WorkoutCard extends StatelessWidget {
  const WorkoutCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color = WorkoutPalette.surface,
    this.borderColor = WorkoutPalette.sageBorder,
  });
  final Widget child;
  final EdgeInsets padding;
  final Color color;
  final Color borderColor;

  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor),
        ),
        child: child,
      );
}

class WorkoutPill extends StatelessWidget {
  const WorkoutPill(
    this.label, {
    super.key,
    this.background = WorkoutPalette.mint,
    this.foreground = WorkoutPalette.forestGreen,
  });
  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Text(
          label,
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: foreground),
        ),
      );
}

/// Labelled stat tile (Duration / Level / Total days / Exercises).
class WorkoutStatTile extends StatelessWidget {
  const WorkoutStatTile({super.key, required this.icon, required this.label, required this.value});
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => WorkoutCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Icon(icon, size: 22, color: WorkoutPalette.mutedText),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: const TextStyle(fontSize: 13, color: WorkoutPalette.mutedText)),
                  const SizedBox(height: 2),
                  // Scale a long single word down rather than breaking it.
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      value,
                      maxLines: 1,
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: WorkoutPalette.darkText,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
}

/// Exercise thumbnail / animated GIF with a neutral placeholder.
class WorkoutExerciseThumb extends StatelessWidget {
  const WorkoutExerciseThumb({super.key, required this.exercise, this.size = 56});

  /// Routine item or library exercise (`gifUrl`, else the name-based GIF).
  final Map exercise;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: WorkoutPalette.sageSoft,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: WorkoutPalette.sageBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: ExerciseMediaImage(
          url: resolveExerciseMediaUrl(exercise),
          boxSize: size,
          placeholder: const Center(
            child: Icon(Icons.fitness_center_rounded, color: WorkoutPalette.forestGreen, size: 22),
          ),
        ),
      );
}

class WorkoutStateCard extends StatelessWidget {
  const WorkoutStateCard({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.isError = false,
  });
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool isError;

  @override
  Widget build(BuildContext context) => WorkoutCard(
        padding: const EdgeInsets.fromLTRB(20, 26, 20, 22),
        child: Column(
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                color: isError ? WorkoutPalette.dangerSoft : WorkoutPalette.sageSoft,
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                size: 36,
                color: isError ? WorkoutPalette.danger : WorkoutPalette.forestGreen,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: WorkoutPalette.darkText,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14, color: WorkoutPalette.mutedText, height: 1.35),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: onAction,
                style: workoutOutlinedStyle(),
                child: Text(actionLabel!, style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
            ],
          ],
        ),
      );
}

ButtonStyle workoutFilledStyle({double minHeight = 48}) => FilledButton.styleFrom(
      backgroundColor: WorkoutPalette.forestGreen,
      foregroundColor: Colors.white,
      disabledBackgroundColor: WorkoutPalette.disabledBg,
      disabledForegroundColor: WorkoutPalette.disabledText,
      minimumSize: Size(0, minHeight),
      padding: const EdgeInsets.symmetric(horizontal: 18),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    );

ButtonStyle workoutOutlinedStyle({double minHeight = 48, Color? foreground}) =>
    OutlinedButton.styleFrom(
      foregroundColor: foreground ?? WorkoutPalette.forestGreen,
      backgroundColor: WorkoutPalette.surface,
      side: const BorderSide(color: WorkoutPalette.sageBorder),
      minimumSize: Size(0, minHeight),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    );

class WorkoutSelectOption {
  const WorkoutSelectOption(this.value, this.label);
  final String value;
  final String label;
}

/// Tappable field that opens a bottom-sheet list of typed options.
class WorkoutSelectField extends StatelessWidget {
  const WorkoutSelectField({
    super.key,
    required this.title,
    required this.value,
    required this.options,
    required this.onChanged,
    this.placeholder = 'Select',
    this.errorText,
  });
  final String title;
  final String value;
  final List<WorkoutSelectOption> options;
  final ValueChanged<String> onChanged;
  final String placeholder;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final selected = options.where((o) => o.value == value).toList();
    final label = selected.isEmpty ? placeholder : selected.first.label;
    return Semantics(
      button: true,
      label: '$title: $label',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () async {
          final picked = await showModalBottomSheet<String>(
            context: context,
            isScrollControlled: true,
            backgroundColor: WorkoutPalette.background,
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            ),
            builder: (ctx) => SafeArea(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.7),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: WorkoutPalette.darkText,
                        ),
                      ),
                    ),
                    Flexible(
                      child: ListView(
                        shrinkWrap: true,
                        children: [
                          for (final o in options)
                            ListTile(
                              title: Text(o.label),
                              trailing: o.value == value
                                  ? const Icon(Icons.check_rounded, color: WorkoutPalette.forestGreen)
                                  : null,
                              onTap: () => Navigator.of(ctx).pop(o.value),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
          if (picked != null) onChanged(picked);
        },
        child: InputDecorator(
          decoration: workoutInputDecoration(
            suffixIcon: const Icon(Icons.keyboard_arrow_down_rounded, color: WorkoutPalette.darkText),
            errorText: errorText,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: selected.isEmpty ? WorkoutPalette.mutedText : WorkoutPalette.darkText,
            ),
          ),
        ),
      ),
    );
  }
}

void showWorkoutSnack(BuildContext context, String message, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(message),
      behavior: SnackBarBehavior.floating,
      backgroundColor: error ? WorkoutPalette.danger : WorkoutPalette.forestGreen,
    ));
}

Future<bool> confirmWorkoutAction(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          style: TextButton.styleFrom(foregroundColor: WorkoutPalette.danger),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return ok == true;
}
