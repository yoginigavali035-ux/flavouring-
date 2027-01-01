import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';

class NutraColors {
  NutraColors._();

  // ── Brand palette ──────────────────────────────────────────────────────────
  static const primary      = Color(BrandHex.accentDeep); // brand green
  static const primaryLight = Color(0xFFF0F6E4); // very light green bg
  static const primaryDark  = Color(0xFF3a5020); // dark green
  static const primaryDeep  = Color(0xFF2d4018); // deepest green (text/headers)

  // ── Gradient stops ─────────────────────────────────────────────────────────
  static const gradientTop    = Color(0xFF3a5020);
  static const gradientBottom = Color(BrandHex.accentDeep);

  // ── Neutral ────────────────────────────────────────────────────────────────
  static const dark    = Color(0xFF2d4018); // primary text
  static const gray    = Color(0xFF64748b); // secondary text
  static const muted   = Color(0xFFa0aec0); // disabled / placeholder
  static const border  = Color(0xFFe2e8f0); // card borders
  static const bgPage  = Color(BrandHex.accentDeep); // scaffold background
  static const bgCard  = Colors.white;      // card background
  static const bgLight = Color(0xFFF8FAF5); // light page background

  // ── Status ─────────────────────────────────────────────────────────────────
  static const success = Color(0xFF22c55e);
  static const warning = Color(0xFFf59e0b);
  static const danger  = Color(0xFFe11d48);
  static const info    = Color(0xFF0ea5e9);

  // ── Functional accents (charts, categories) ────────────────────────────────
  static const purple = Color(0xFF7c3aed);
  static const indigo = Color(0xFF6366f1);
  static const orange = Color(0xFFf97316);
  static const blue   = Color(0xFF0ea5e9);
  static const red    = Color(0xFFef4444);
  static const amber  = Color(0xFFf59e0b);
  static const teal   = Color(0xFF059669);

  // ── Gradient helper ────────────────────────────────────────────────────────
  static const headerGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [gradientTop, gradientBottom],
  );
}
