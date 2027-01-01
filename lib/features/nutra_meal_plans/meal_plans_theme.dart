import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';

/// Shared Nutricare Clinic palette and typography helpers for the Meal Plans module.
class MealPlansTheme {
  MealPlansTheme._();

  static const Color forestGreen = Color(BrandHex.primarySoft); // primary dark green
  static const Color forestMid = Color(0xFF0A5C36);
  static const Color warmOffWhite = Color(0xFFF6F5EC); // background
  static const Color cardWhite = Color(0xFFFFFFFF);
  static const Color sageBorder = Color(BrandHex.tint6); // border
  static const Color paleSage = Color(BrandHex.tint9); // light green background
  static const Color activeTabFill = Color(BrandHex.tint2);
  static const Color badgeSage = Color(BrandHex.tint9);
  static const Color darkText = Color(BrandHex.ink);
  static const Color mutedText = Color(0xFF718078); // secondary text
  static const Color softGray = Color(0xFF718078);
  static const Color teal = Color(BrandHex.staffMid); // secondary green
  static const Color freshGreen = Color(0xFF83C83F);

  static const Color plannedBg = Color(BrandHex.tint10);
  static const Color plannedFg = Color(BrandHex.primarySoft);
  static const Color otherBg = Color(0xFFFFF3E0);
  static const Color otherFg = Color(0xFFB45309);

  static const Color kcalBg = Color(0xFFFCE8D5);
  static const Color kcalFg = Color(0xFFB45309);
  static const Color proteinBg = Color(BrandHex.tint1);
  static const Color proteinFg = Color(0xFF166534);
  static const Color carbsBg = Color(0xFFFEF3C7);
  static const Color carbsFg = Color(0xFF92400E);
  static const Color fatBg = Color(0xFFFDE8E8);
  static const Color fatFg = Color(0xFF991B1B);

  static const Color danger = Color(0xFFE53935); // delete / error
  static const Color dangerBg = Color(0xFFFEE2E2);

  static BoxDecoration cardDecoration({Color? borderColor, double radius = 16}) {
    return BoxDecoration(
      color: cardWhite,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: borderColor ?? sageBorder),
      boxShadow: [
        BoxShadow(
          color: forestGreen.withValues(alpha: 0.03),
          blurRadius: 10,
          offset: const Offset(0, 3),
        ),
      ],
    );
  }

  static InputDecoration inputDecoration({
    String? hintText,
    Widget? prefixIcon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: const TextStyle(fontSize: 13.5, color: softGray),
      prefixIcon: prefixIcon,
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: cardWhite,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: sageBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: sageBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: forestGreen, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: danger),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: danger, width: 1.5),
      ),
    );
  }

  static Widget labeledField({
    required String label,
    required Widget child,
    String? helperText,
    Widget? trailingAction,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: darkText,
                ),
              ),
            ),
            ?trailingAction,
          ],
        ),
        const SizedBox(height: 6),
        child,
        if (helperText != null && helperText.trim().isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            helperText,
            style: const TextStyle(fontSize: 11, color: mutedText),
          ),
        ],
      ],
    );
  }
}
