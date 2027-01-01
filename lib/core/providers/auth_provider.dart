import 'package:nutraite/core/brand/brand.dart';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:dio/dio.dart';
import '../services/api_service.dart';
import '../constants/api_constants.dart';
import '../services/org_features_service.dart';
import '../services/terminology_service.dart';

class AuthProvider extends ChangeNotifier {
  static const String _terminologyCacheKey = 'nutra_terminology';

  Map<String, dynamic>? _nutraUser;
  String? _nutraToken;
  bool _isLoading = true;
  bool _isInitialized = false;
  String? _initError;
  String? _currentRole;
  Map<String, String> _terminology = {};
  int _avatarVersion = 0;

  Map<String, dynamic>? get nutraUser => _nutraUser;
  String? get nutraToken => _nutraToken;
  bool get isLoading => _isLoading;
  bool get isInitialized => _isInitialized;
  String? get initError => _initError;
  String? get currentRole => _currentRole;
  Map<String, String> get terminology => _terminology;
  int get avatarVersion => _avatarVersion;

  /// Runs at the start of [logout], while the session can still be used.
  Future<void> Function()? beforeSignOut;

  /// Called after admin saves new terminology from settings screen.
  /// Updates the static cache AND notifies all widget listeners immediately.
  void updateTerminology(Map<String, String> map) {
    TerminologyService.setCache(map);
    _terminology = TerminologyService.getTerminologySync();
    notifyListeners();
    unawaited(_persistTerminology(map));
  }

  /// Syncs updated member profile fields (including photo) into the cached session
  /// so the member sidebar and other avatar surfaces update immediately.
  Future<void> updateMemberProfileCache(
    Map<String, dynamic> profileData, {
    bool bumpAvatarVersion = false,
  }) async {
    final merged = <String, dynamic>{...?_nutraUser};
    for (final key in const [
      'name',
      'fullName',
      'email',
      'phone',
      'mobileNumber',
      'profilePicture',
      'profilePhoto',
      'avatar',
      'image',
      'photo',
    ]) {
      if (profileData.containsKey(key)) {
        merged[key] = profileData[key];
      }
    }
    _nutraUser = merged;
    if (bumpAvatarVersion) {
      _avatarVersion++;
    }
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('nutra_user', jsonEncode(_nutraUser));
    } catch (_) {}
  }

  AuthProvider({SharedPreferences? initialPrefs}) {
    _initAuth(initialPrefs);
  }

  Future<void> retryInit() async {
    _initError = null;
    _isLoading = true;
    notifyListeners();
    await _initAuth();
  }

  Future<void> _initAuth([SharedPreferences? initialPrefs]) async {
    final Stopwatch sw = Stopwatch()..start();
    try {
      final prefs = initialPrefs ??
          await SharedPreferences.getInstance().timeout(
            const Duration(seconds: 8),
          );
      _nutraToken = prefs.getString('nutra_token');
      _currentRole = prefs.getString('nutra_role');
      final savedUserStr = prefs.getString('nutra_user');
      final savedTermStr = prefs.getString(_terminologyCacheKey);

      ApiService.setToken(_nutraToken);

      if (savedTermStr != null && savedTermStr.isNotEmpty) {
        try {
          final decoded = Map<String, dynamic>.from(jsonDecode(savedTermStr));
          TerminologyService.setCache(
            decoded.map((k, v) => MapEntry(k, v.toString())),
          );
          _terminology = TerminologyService.getTerminologySync();
        } catch (_) {}
      }

      if (_nutraToken != null && _currentRole != null) {
        if (savedUserStr != null) {
          try {
            _nutraUser = Map<String, dynamic>.from(jsonDecode(savedUserStr));
          } catch (_) {}
        }

        // Validate session and refresh terminology in the background without blocking startup.
        unawaited(_validateSession(prefs));
        if (_nutraUser != null) {
          unawaited(_refreshTerminologyInBackground(prefs));
        }
      }

      _initError = null;
      _isLoading = false;
      _isInitialized = true;
      debugPrint(
        '[Startup] auth_init_ms=${sw.elapsedMilliseconds} '
        'signedIn=${_nutraToken != null && _nutraUser != null} '
        'role=$_currentRole',
      );
      notifyListeners();
    } catch (e) {
      debugPrint('[Startup] Session initialization failed: $e');
      _initError = 'Could not complete startup check. Please retry.';
      _isLoading = false;
      _isInitialized = false;
      notifyListeners();
    }
  }

  Future<void> _refreshTerminologyInBackground(SharedPreferences prefs) async {
    try {
      final map = await TerminologyService.getTerminology();
      if (map.isNotEmpty) {
        _terminology = TerminologyService.getTerminologySync();
        await _persistTerminology(map, prefs: prefs);
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> _persistTerminology(
    Map<String, String> map, {
    SharedPreferences? prefs,
  }) async {
    try {
      final p = prefs ?? await SharedPreferences.getInstance();
      await p.setString(_terminologyCacheKey, jsonEncode(map));
    } catch (_) {}
  }

  Future<void> _validateSession(SharedPreferences prefs) async {
    if (_nutraToken == null || _currentRole == null) return;
    try {
      final res = await ApiService.get(ApiConstants.me(_currentRole!));
      if (res.data['success'] == true && res.data['user'] != null) {
        _nutraUser = Map<String, dynamic>.from(res.data['user']);
        _nutraUser!['nutraRole'] = _currentRole;
        await prefs.setString('nutra_user', jsonEncode(_nutraUser));
        notifyListeners();
      }
      // Don't logout on non-success responses — me endpoint format may differ per role
    } catch (e) {
      if (e is DioException) {
        // Only logout on explicit auth rejection
        if (e.response?.statusCode == 401 || e.response?.statusCode == 403) {
          await logout();
        }
      }
    }
  }


  Future<Map<String, dynamic>> lookup(String identifier) async {
    try {
      final res = await ApiService.post(ApiConstants.lookup, data: {'identifier': identifier});
      final List accounts = res.data['accounts'] ?? res.data['data'] ?? [];
      
      // Filter for nutra roles only
      final nutraAccounts = accounts.where((acc) {
        final auth = acc['authorityName'] ?? acc['authority'] ?? acc['user']?['authority'] ?? '';
        final authStr = auth is String ? auth : (auth['name'] ?? '');
        // Normalize: lowercase + remove spaces/hyphens so "Nutra Receptionist" → "nutrareceptionist"
        final normalized = authStr.toString().toLowerCase().replaceAll(' ', '').replaceAll('-', '').replaceAll('_', '');
        return normalized.contains('nutraadmin') ||
               normalized.contains('nutramember') ||
               normalized.contains('nutratrainer') ||
               normalized.contains('nutrareceptionist');
      }).toList();

      nutraAccounts.removeWhere((acc) => acc is! Map || !Brand.allowsAccount(acc));

      if (nutraAccounts.isEmpty) {
        return {'success': false, 'error': 'No ${Brand.appName} account found for these credentials.'};
      }

      return {'success': true, 'accounts': nutraAccounts};
    } on DioException catch (e) {
      return {'success': false, 'error': e.response?.data['message'] ?? 'Lookup failed'};
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  Future<Map<String, dynamic>> login(String password, {String? identifier, String? accountId, String? authorityName}) async {
    _isLoading = true;
    notifyListeners();
    try {
      final data = {
        'password': password,
        'accountId': ?accountId,
        'identifier': ?identifier,
      };

      final res = await ApiService.post(ApiConstants.signin, data: data);
      
      _nutraUser = res.data['user'];
      _nutraToken = res.data['token'];
      OrgFeaturesService.clearCache();
      
      // Determine role from authorityName or user object
      final auth = _nutraUser!['authority'] ?? _nutraUser!['authorityName'] ?? _nutraUser!['role'] ?? authorityName ?? '';
      final authStr = auth is String ? auth : (auth['name'] ?? '');
      _currentRole = authStr.toString().toLowerCase().replaceAll(' ', '').replaceAll('-', '').replaceAll('_', '');
      _nutraUser!['nutraRole'] = _currentRole;

      ApiService.setToken(_nutraToken);
      
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('nutra_token', _nutraToken!);
      await prefs.setString('nutra_role', _currentRole!);
      await prefs.setString('nutra_user', jsonEncode(_nutraUser));

      unawaited(_refreshTerminologyInBackground(prefs));

      _isLoading = false;
      notifyListeners();
      return {'success': true};
    } on DioException catch (e) {
      _isLoading = false;
      notifyListeners();
      return {'success': false, 'error': e.response?.data['message'] ?? 'Login failed'};
    } catch (e) {
      _isLoading = false;
      notifyListeners();
      return {'success': false, 'error': e.toString()};
    }
  }

  Future<Map<String, dynamic>> forgotPassword(String identifier) async {
    try {
      await ApiService.post(ApiConstants.forgotPassword, data: {'identifier': identifier});
      return {'success': true, 'message': 'Password reset link sent!'};
    } on DioException catch (e) {
      return {'success': false, 'error': e.response?.data['message'] ?? 'Failed to send reset link'};
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  Future<void> logout() async {
    await beforeSignOut?.call();
    try {
      await ApiService.post(ApiConstants.logout);
    } catch (e) {
      // Ignore logout error
    }
    _nutraUser = null;
    _nutraToken = null;
    _currentRole = null;
    OrgFeaturesService.clearCache();
    ApiService.setToken(null);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('nutra_token');
    await prefs.remove('nutra_role');
    await prefs.remove('nutra_user');
    notifyListeners();
  }
}
