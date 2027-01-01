import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';

/// Nutricare Clinic Recipe Maker palette and reusable styling helpers.
class RecipeTheme {
  RecipeTheme._();

  static const Color darkGreen = Color(BrandHex.primarySoft);
  static const Color primaryGreen = Color(BrandHex.staffMid);
  static const Color freshGreen = Color(0xFF83C83F);
  static const Color background = Color(0xFFF6F5EC);
  static const Color cardBackground = Color(0xFFFFFFFF);
  static const Color lightGreen = Color(BrandHex.tint9);
  static const Color border = Color(BrandHex.tint6);
  static const Color primaryText = Color(BrandHex.ink);
  static const Color secondaryText = Color(0xFF718078);
  static const Color orange = Color(0xFFF59E0B);
  static const Color orangeDark = Color(0xFFB45309);
  static const Color orangeBg = Color(0xFFFFF3E0);
  static const Color red = Color(0xFFE53935);
  static const Color redBg = Color(0xFFFDECEC);
  static const Color carbsBg = Color(BrandHex.tint9);
  static const Color fatBg = Color(0xFFF3E8FF);
  static const Color fatFg = Color(0xFF7E22CE);
  static const Color amberCardBg = Color(0xFFFFF8E1);

  static BoxDecoration cardDecoration({
    Color color = cardBackground,
    Color borderColor = border,
    double radius = 16,
  }) {
    return BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: borderColor),
      boxShadow: [
        BoxShadow(
          color: darkGreen.withValues(alpha: 0.04),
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
    EdgeInsetsGeometry? contentPadding,
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: const TextStyle(color: secondaryText, fontSize: 13.5),
      prefixIcon: prefixIcon,
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: Colors.white,
      isDense: true,
      contentPadding:
          contentPadding ??
          const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: darkGreen, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: red),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: red, width: 1.5),
      ),
    );
  }
}
