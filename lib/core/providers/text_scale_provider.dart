import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Supported application-wide reading size multipliers.
class AppTextScalePresets {
  static const double normal = 1.0;
  static const double large = 1.15;
  static const double larger = 1.30;
}

/// Centralized application-wide text scaling state backed by [SharedPreferences].
class TextScaleController extends ChangeNotifier {
  static const String globalPrefKey = 'nutra_app_text_scale';
  static const String adminPrefKey = 'nutra_admin_text_scale';
  static const String memberPrefKey = 'nutra_member_text_scale';

  double _scale;
  bool _loaded = false;

  TextScaleController({
    SharedPreferences? initialPrefs,
    double initialScale = AppTextScalePresets.normal,
  }) : _scale = _clamp(initialScale) {
    if (initialPrefs != null) {
      _scale = _readFromPrefs(initialPrefs);
      _loaded = true;
    }
  }

  double get scale => _scale;
  bool get isLoaded => _loaded;

  static double _clamp(double value) => value.clamp(0.85, 1.45).toDouble();

  static double _readFromPrefs(SharedPreferences prefs) {
    final raw =
        prefs.getDouble(globalPrefKey) ??
        prefs.getDouble(adminPrefKey) ??
        prefs.getDouble(memberPrefKey) ??
        AppTextScalePresets.normal;
    return _clamp(raw);
  }

  /// Loads the persisted text scale preference if any exists.
  Future<void> load([SharedPreferences? initialPrefs]) async {
    try {
      final prefs =
          initialPrefs ??
          await SharedPreferences.getInstance().timeout(
            const Duration(seconds: 8),
          );
      final resolved = _readFromPrefs(prefs);
      _loaded = true;
      if ((resolved - _scale).abs() > 0.001) {
        _scale = resolved;
        notifyListeners();
      }
    } catch (_) {
      _loaded = true;
    }
  }

  /// Updates the active text scale immediately and persists it across restarts
  /// and logout/login transitions.
  Future<void> setScale(double scale, {String? legacyPrefKey}) async {
    final next = _clamp(scale);
    if ((next - _scale).abs() > 0.001) {
      _scale = next;
      notifyListeners();
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(globalPrefKey, next);
      await prefs.setDouble(adminPrefKey, next);
      await prefs.setDouble(memberPrefKey, next);
      if (legacyPrefKey != null &&
          legacyPrefKey != globalPrefKey &&
          legacyPrefKey != adminPrefKey &&
          legacyPrefKey != memberPrefKey) {
        await prefs.setDouble(legacyPrefKey, next);
      }
    } catch (_) {}
  }
}

/// Marks a widget subtree as already scaled by the global [MaterialApp.builder]
/// [MediaQuery] so individual screens do not double-scale text.
class GlobalTextScaleScope extends InheritedWidget {
  final double scale;

  const GlobalTextScaleScope({
    super.key,
    required this.scale,
    required super.child,
  });

  static GlobalTextScaleScope? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<GlobalTextScaleScope>();
  }

  /// Returns `true` when an ancestor [GlobalTextScaleScope] is already applying
  /// the selected app text scale above this [context].
  static bool isActive(BuildContext context) {
    return context.getInheritedWidgetOfExactType<GlobalTextScaleScope>() !=
        null;
  }

  /// Safely reads [TextScaleController] when provided in the widget tree, or
  /// returns `null` when a screen is mounted in an isolated test harness.
  static TextScaleController? maybeController(BuildContext context) {
    try {
      return Provider.of<TextScaleController>(context, listen: false);
    } catch (_) {
      return null;
    }
  }

  @override
  bool updateShouldNotify(GlobalTextScaleScope oldWidget) {
    return (oldWidget.scale - scale).abs() > 0.001;
  }
}
