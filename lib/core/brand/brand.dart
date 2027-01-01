import 'dart:ui' show Color;

/// The organization this build of the app belongs to.
///
/// Every value is fixed at build time from `brands/<id>/brand.json`, which
/// `dart run tool/brand.dart` turns into dart-defines. Screens never name an
/// organization themselves; they read it from here.
///
/// The fallbacks only matter for tests and the analyzer: an Android build
/// without a brand is refused by `android/app/build.gradle.kts`.
abstract final class Brand {
  static const String id = String.fromEnvironment(
    'BRAND_ID',
    defaultValue: 'nutraite',
  );
  static const String applicationId = String.fromEnvironment(
    'BRAND_APPLICATION_ID',
    defaultValue: 'com.acczite.nutraite',
  );

  /// Shown in headers, menus, messages and documents.
  static const String appName = String.fromEnvironment(
    'BRAND_APP_NAME',
    defaultValue: 'Nutraite',
  );

  /// Start of exported file names, such as `Nutraite_Payments_...`.
  static const String shortName = String.fromEnvironment(
    'BRAND_SHORT_NAME',
    defaultValue: 'Nutraite',
  );

  /// Organizations whose accounts may sign in, as lower-case names or ids
  /// separated by `|` (`*name*` for part of a name). Empty lets every one in.
  static const String _organizations = String.fromEnvironment(
    'BRAND_ORGANIZATIONS',
  );

  static const String privacyPolicyUrl = String.fromEnvironment(
    'BRAND_PRIVACY_URL',
    defaultValue: 'https://acczite.in/privacy-policy',
  );
  static const String accountDeletionUrl = String.fromEnvironment(
    'BRAND_DELETION_URL',
    defaultValue: 'https://acczite.in/account-deletion',
  );
  static const String supportEmail = String.fromEnvironment(
    'BRAND_SUPPORT_EMAIL',
    defaultValue: 'support@bizunite.in',
  );

  /// Symbol logo for headers, menus and documents.
  static const String logoAsset = 'brands/$id/assets/logo.png';

  /// Logo with the name written out, for the login screen.
  static const String fullLogoAsset = 'brands/$id/assets/logo_full.png';

  /// Round splash badge.
  static const String splashAsset = 'brands/$id/assets/splash.png';
  static const String loginBackgroundAsset = String.fromEnvironment(
    'BRAND_LOGIN_BACKGROUND',
    defaultValue: 'assets/images/bg.png',
  );

  /// Primary colour as `#RRGGBB`, for spreadsheets.
  static const String primaryCss = String.fromEnvironment(
    'BRAND_PRIMARY_CSS',
    defaultValue: '#014024',
  );

  /// Whether an account from the login lookup belongs to this app.
  static bool allowsAccount(Map<dynamic, dynamic> account) =>
      accountMatches(account, _organizations);

  static bool accountMatches(
    Map<dynamic, dynamic> account,
    String organizations,
  ) {
    if (organizations.isEmpty) return true;
    final allowed = organizations.split('|');
    final org = account['organization'];
    return [
      account['organizationName'],
      account['organizationId'],
      account['orgId'],
      account['organizationAssigned'],
      if (org is Map) ...[org['name'], org['_id'], org['id']] else org,
    ].any((v) => v != null && allowed.any((rule) => _matches('$v', rule)));
  }

  /// `*name*` matches part of the value, anything else all of it. Capitals,
  /// spaces, hyphens and underscores do not count.
  static bool _matches(String value, String rule) {
    final v = _plain(value), r = _plain(rule);
    if (r.length > 2 && r.startsWith('*') && r.endsWith('*')) {
      return v.contains(r.substring(1, r.length - 1));
    }
    return v == r;
  }

  static String _plain(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'[\s_-]'), '');
}

/// Brand colours as ARGB numbers, so `const Color(BrandHex.primary)` stays a
/// constant. `brand.json` sets primary, accent and staff; the tool works out
/// the matching shades. The fallbacks are the original Nutricare palette,
/// which is also what the shades are worked out from.
abstract final class BrandHex {
  // Admin and member screens.
  static const primary = int.fromEnvironment('BRAND_C_PRIMARY', defaultValue: 0xFF014024);
  static const primarySoft = int.fromEnvironment('BRAND_C_PRIMARY_SOFT', defaultValue: 0xFF06442F);
  static const primaryMid = int.fromEnvironment('BRAND_C_PRIMARY_MID', defaultValue: 0xFF2E7D4F);
  static const primaryMuted = int.fromEnvironment('BRAND_C_PRIMARY_MUTED', defaultValue: 0xFF7CA982);
  static const ink = int.fromEnvironment('BRAND_C_INK', defaultValue: 0xFF102C20);
  static const inkMuted = int.fromEnvironment('BRAND_C_INK_MUTED', defaultValue: 0xFF4B6356);
  static const inkSubtle = int.fromEnvironment('BRAND_C_INK_SUBTLE', defaultValue: 0xFF56685E);
  static const tint1 = int.fromEnvironment('BRAND_C_TINT1', defaultValue: 0xFFE3EFE4);
  static const tint2 = int.fromEnvironment('BRAND_C_TINT2', defaultValue: 0xFFCCE4D4);
  static const tint3 = int.fromEnvironment('BRAND_C_TINT3', defaultValue: 0xFFD5E1D7);
  static const tint4 = int.fromEnvironment('BRAND_C_TINT4', defaultValue: 0xFFE8F0E0);
  static const tint5 = int.fromEnvironment('BRAND_C_TINT5', defaultValue: 0xFFE7EFE8);
  static const tint6 = int.fromEnvironment('BRAND_C_TINT6', defaultValue: 0xFFD5E3D7);
  static const tint7 = int.fromEnvironment('BRAND_C_TINT7', defaultValue: 0xFFD5DFD7);
  static const tint8 = int.fromEnvironment('BRAND_C_TINT8', defaultValue: 0xFFC8DFCA);
  static const tint9 = int.fromEnvironment('BRAND_C_TINT9', defaultValue: 0xFFEAF4EA);
  static const tint10 = int.fromEnvironment('BRAND_C_TINT10', defaultValue: 0xFFDCEEE0);
  static const tintPale = int.fromEnvironment('BRAND_C_TINT_PALE', defaultValue: 0xFFF3FAF4);
  static const tintLeaf = int.fromEnvironment('BRAND_C_TINT_LEAF', defaultValue: 0xFFEDF6E4);
  static const tintFresh = int.fromEnvironment('BRAND_C_TINT_FRESH', defaultValue: 0xFFDCF3E0);
  static const tintStrong = int.fromEnvironment('BRAND_C_TINT_STRONG', defaultValue: 0xFFBFE0C2);

  // Highlights.
  static const accent = int.fromEnvironment('BRAND_C_ACCENT', defaultValue: 0xFF76BE44);
  static const accentDeep = int.fromEnvironment('BRAND_C_ACCENT_DEEP', defaultValue: 0xFF5C8230);

  // Trainer and reception screens.
  static const staff = int.fromEnvironment('BRAND_C_STAFF', defaultValue: 0xFF0D9488);
  static const staffDark = int.fromEnvironment('BRAND_C_STAFF_DARK', defaultValue: 0xFF065F52);
  static const staffDeep = int.fromEnvironment('BRAND_C_STAFF_DEEP', defaultValue: 0xFF0F766E);
  static const staffBright = int.fromEnvironment('BRAND_C_STAFF_BRIGHT', defaultValue: 0xFF14B8A6);
  static const staffMid = int.fromEnvironment('BRAND_C_STAFF_MID', defaultValue: 0xFF009688);
  static const staffTint = int.fromEnvironment('BRAND_C_STAFF_TINT', defaultValue: 0xFFF0FDFA);
  static const staffTintStrong = int.fromEnvironment('BRAND_C_STAFF_TINT_STRONG', defaultValue: 0xFFCCFBF1);
  static const staffTintSoft = int.fromEnvironment('BRAND_C_STAFF_TINT_SOFT', defaultValue: 0xFFDDF3EF);

  // Splash screen, centre to edge.
  static const splashCenter = int.fromEnvironment('BRAND_C_SPLASH_CENTER', defaultValue: 0xFF4A7020);
  static const splashMid = int.fromEnvironment('BRAND_C_SPLASH_MID', defaultValue: 0xFF2E4615);
  static const splashEdge = int.fromEnvironment('BRAND_C_SPLASH_EDGE', defaultValue: 0xFF1E2D10);
}

/// The main brand colours as [Color]s.
abstract final class BrandColors {
  static const Color primary = Color(BrandHex.primary);
  static const Color accent = Color(BrandHex.accent);
  static const Color staff = Color(BrandHex.staff);
}
