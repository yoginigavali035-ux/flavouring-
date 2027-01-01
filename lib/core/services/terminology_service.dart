import '../constants/api_constants.dart';
import 'api_service.dart';

class TerminologyService {
  static Map<String, String>? _cache;

  static Future<Map<String, String>> getTerminology() async {
    if (_cache != null) return _cache!;
    try {
      final res = await ApiService.get(ApiConstants.hrSettings);
      if (res.data?['status'] == 1 && res.data?['data'] != null) {
        final terminologyMap = res.data?['data']['terminology'];
        if (terminologyMap is Map) {
          _cache = Map<String, String>.from(
            terminologyMap.map((key, value) => MapEntry(key.toString(), value.toString())),
          );
          _postProcess();
          return _cache!;
        }
      }
    } catch (_) {}
    _cache = {};
    return _cache!;
  }

  static Map<String, String> getTerminologySync() {
    return _cache ?? {};
  }

  /// Directly set the cache (used after admin saves from settings screen).
  /// Triggers post-processing (plurals + nav aliases) before storing.
  static void setCache(Map<String, String> map) {
    _cache = Map<String, String>.from(map);
    _postProcess();
  }

  static void clearCache() => _cache = null;

  static void _postProcess() {
    if (_cache == null) return;
    final derived = Map<String, String>.from(_cache!);

    String pluralize(String val) {
      if (val.isEmpty) return val;
      final lower = val.toLowerCase();
      if (lower.endsWith('y') && !RegExp(r'[aeiou]y$').hasMatch(lower)) {
        return '${val.substring(0, val.length - 1)}ies';
      }
      if (RegExp(r'(s|x|z|ch|sh)$', caseSensitive: false).hasMatch(lower)) {
        return '${val}es';
      }
      return '${val}s';
    }

    // Auto-derive plurals when only singular is set
    if (!derived.containsKey('members') && derived.containsKey('member')) {
      derived['members'] = pluralize(derived['member']!);
    }
    if (!derived.containsKey('Members') && derived.containsKey('Member')) {
      derived['Members'] = pluralize(derived['Member']!);
    }
    if (!derived.containsKey('employees') && derived.containsKey('employee')) {
      derived['employees'] = pluralize(derived['employee']!);
    }
    if (!derived.containsKey('dealers') && derived.containsKey('dealer')) {
      derived['dealers'] = pluralize(derived['dealer']!);
    }
    if (!derived.containsKey('suppliers') && derived.containsKey('supplier')) {
      derived['suppliers'] = pluralize(derived['supplier']!);
    }

    // nav_dashboard key → also expose as 'dashboard' so 'Dashboard'.t works
    if (derived.containsKey('nav_dashboard') && !derived.containsKey('dashboard')) {
      derived['dashboard'] = derived['nav_dashboard']!;
    }

    _cache = derived;
  }
}
