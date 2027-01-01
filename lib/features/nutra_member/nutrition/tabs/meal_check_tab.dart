import 'package:flutter/material.dart';
import 'package:nutraite/core/brand/brand.dart';
import 'package:image_picker/image_picker.dart';
import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:io';
import 'dart:convert';
import '../../../../core/services/api_service.dart';
import '../../../../core/constants/api_constants.dart';

/// Standalone Meal Check tab — extracted so it appears as the FIRST
/// top-level tab in NutritionScreen (before Meal Log).
class MealCheckTab extends StatefulWidget {
  const MealCheckTab({Key? key}) : super(key: key);
  @override
  State<MealCheckTab> createState() => _MealCheckTabState();
}

class _MealCheckTabState extends State<MealCheckTab> {
  bool _isLoading = true;
  List<dynamic> _plans = [];
  String _trackerDate = _todayStr();
  final Map<String, Map<String, dynamic>> _checks = {};
  // Logs fetched from API for today's date — used to restore check state
  Map<String, Map<String, dynamic>> _apiLogs = {};
  String _savingKey = '';
  String _rawApiResponse = '';

  static const _teal   = Color(BrandHex.staff);
  static const _orange = Color(0xFFf97316);

  static String _todayStr() {
    final d = DateTime.now();
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  @override
  void initState() {
    super.initState();
    _fetch();
    _loadChecksFromStorage();
  }

  /// Storage key mirrors web: meal-checks:nutra:date
  String get _storageKey => 'meal-checks:nutra:$_trackerDate';

  /// Restore check state from SharedPreferences (like web's localStorage)
  Future<void> _loadChecksFromStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        final Map<String, dynamic> decoded = jsonDecode(raw);
        if (mounted) {
          setState(() {
            _checks.clear();
            decoded.forEach((key, value) {
              if (value is Map) {
                // Restore only serializable fields (no File objects)
                _checks[key] = {
                  'status':    value['status'] ?? '',
                  'loggedAt': value['loggedAt'] ?? '',
                  'otherName': value['otherName'] ?? '',
                  'photoName': value['photoName'] ?? '',
                };
              }
            });
          });
        }
      }
    } catch (e) {
      debugPrint('[MealCheck] loadChecks error: $e');
    }
  }

  /// Persist check state to SharedPreferences (skip non-serializable File objects)
  Future<void> _saveChecksToStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final serializable = <String, dynamic>{};
      _checks.forEach((key, value) {
        serializable[key] = {
          'status':    value['status'] ?? '',
          'loggedAt': value['loggedAt'] ?? '',
          'otherName': value['otherName'] ?? '',
          'photoName': value['photoName'] ?? '',
        };
      });
      await prefs.setString(_storageKey, jsonEncode(serializable));
    } catch (e) {
      debugPrint('[MealCheck] saveChecks error: $e');
    }
  }

  Future<void> _fetch() async {
    setState(() => _isLoading = true);
    try {
      // ── Fetch plans + today's logs in parallel but catch errors independently ──
      final plansFuture = ApiService.get(ApiConstants.nutraMemberActiveMealPlans);
      final logsFuture = ApiService.get(
        ApiConstants.nutraMemberMeals,
        queryParams: {'date': _trackerDate},
      ).catchError((err) {
        debugPrint('[MealCheck] logs fetch failed: $err');
        // Return an empty successful-like response so Future.wait doesn't crash
        return Response(
            requestOptions: RequestOptions(path: ''),
            data: {'success': true, 'data': []});
      });

      final results = await Future.wait([plansFuture, logsFuture]);
      final plansRes = results[0];
      final logsRes  = results[1];

      // ── Parse plans ──────────────────────────────────────────────────────
      List<dynamic> plans = [];
      final body = plansRes.data;
      if (body is List) {
        plans = body;
      } else if (body is Map) {
        final raw = body['data'] ?? body['plans'] ?? body['mealPlans'] ?? body['result'];
        plans = raw is List ? raw : (raw != null ? [raw] : []);
      }
      debugPrint('[MealCheck] plans: ${plans.length}');

      // ── Parse today's logged meals ────────────────────────────────────────
      List<dynamic> logs = [];
      final logsBody = logsRes.data;
      if (logsBody is List) {
        logs = logsBody;
      } else if (logsBody is Map) {
        final raw = logsBody['data'] ?? logsBody['meals'] ?? logsBody['logs'] ?? logsBody['result'];
        logs = raw is List ? raw : (raw != null ? [raw] : []);
      }
      debugPrint('[MealCheck] logs for $_trackerDate: ${logs.length}');

      // ── Restore check state from API logs ─────────────────────────────────
      // Match each log entry by name (lowercased) + mealType to plan entries
      final Map<String, Map<String, dynamic>> restoredChecks = {};
      for (final log in logs) {
        final logName       = (log['name'] as String? ?? '').toLowerCase().trim();
        final logMealType   = (log['mealType'] as String? ?? '').toLowerCase().trim();
        final logStatus     = log['checkStatus'] as String? ?? 'assigned';
        final loggedAt      = log['createdAt'] ?? log['date'] ?? log['loggedAt'] ?? '';
        final logPhoto      = log['photoUrl'] ?? log['photo'] ?? '';
        final logOtherName  = log['alternativeFoodName'] as String? ?? '';
        final logPlanId     = log['planId'] as String? ?? '';

        // Build a key that matches our entry key format
        // We'll also store a name-based lookup for fuzzy matching
        final checkData = {
          'status':    logStatus,
          'loggedAt':  loggedAt.toString(),
          'otherName': logOtherName,
          'photoName': logPhoto.toString().split('/').last,
          'fromApi':   true,
        };

        // Store by planId+mealType+name for matching
        final matchKey = '$logPlanId|$logMealType|$logName';
        restoredChecks[matchKey] = checkData;
      }

      // ── Now match restored checks to plan entries ─────────────────────────
      // We'll set them after plans are loaded in the build pass
      if (mounted) {
        setState(() {
          _plans = plans;
          _apiLogs = restoredChecks;
          _rawApiResponse =
              'Plans: ${plans.length} | Logs today: ${logs.length}';
        });
      }

      // Also load any locally-stored checks (for items logged without page reload)
      await _loadChecksFromStorage();

    } catch (e) {
      debugPrint('[MealCheck] fetch error: $e');
      setState(() => _rawApiResponse = 'Error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// Returns check state for an entry — API logs take priority over local storage.
  Map<String, dynamic> _getCheck(String entryKey, String planId, String mealType, String itemName) {
    // First check local state (most recently set)
    final local = _checks[entryKey];
    if (local != null && (local['loggedAt'] as String? ?? '').isNotEmpty) return local;

    // Try API log match: planId|mealType|itemName
    final normType = _normalizeMealType(mealType, '');
    final normName = itemName.toLowerCase().trim();
    final apiKey   = '$planId|$normType|$normName';
    final apiLog   = _apiLogs[apiKey];
    if (apiLog != null) {
      // Cache in local state
      _checks[entryKey] = apiLog;
      return apiLog;
    }

    // Also try without planId
    for (final entry in _apiLogs.entries) {
      final parts = entry.key.split('|');
      if (parts.length >= 3) {
        final logType = parts[1];
        final logName = parts[2];
        if ((logType == normType || logType.contains(normType) || normType.contains(logType))
            && logName == normName) {
          _checks[entryKey] = entry.value;
          return entry.value;
        }
      }
    }

    return local ?? {};
  }


  List<_CEntry> _getEntries(dynamic plan) {
    final planId   = plan['_id'] ?? plan['id'] ?? plan['name'] ?? '';
    final planName = plan['name'] ?? 'Meal Plan';
    final List<_CEntry> result = [];

    void processBlock(List<dynamic> meals, String dayLabel) {
      for (int mi = 0; mi < meals.length; mi++) {
        final meal  = meals[mi];
        final mtype = meal['mealType'] ?? meal['type'] ?? 'Meal';
        final time  = meal['time'] ?? '';
        final items = (meal['items'] as List?) ?? [];
        for (int ii = 0; ii < items.length; ii++) {
          final item = items[ii];
          final key = '$planId|$dayLabel|$mtype|$time|$ii|${item['name'] ?? ''}';
          result.add(_CEntry(
            key: key, planId: planId, planName: planName,
            mealType: mtype, time: time,
            itemName: item['name'] ?? item['item'] ?? 'Food Item',
            quantity: item['quantity'] ?? '',
            calories: int.tryParse(item['calories']?.toString() ?? '0') ?? 0,
          ));
        }
      }
    }

    // Structure 1: plan.dailyMeals = { Mon: [...], Tue: [...] }
    final dailyMeals = plan['dailyMeals'];
    if (dailyMeals is Map && dailyMeals.isNotEmpty) {
      for (final entry in dailyMeals.entries) {
        final meals = entry.value;
        if (meals is List) processBlock(meals, entry.key.toString());
      }
      return result;
    }

    // Structure 2: plan.meals = [...]
    final flatMeals = (plan['meals'] as List?) ?? [];
    processBlock(flatMeals, 'Daily');
    return result;
  }

  Future<void> _saveMealCheck(_CEntry e, String mode, {File? photoOverride}) async {
    final check = _getCheck(e.key, e.planId, e.mealType, e.itemName);
    if (mode == 'other') {
      final name = (check['otherName'] as String? ?? '').trim();
      if (name.isEmpty) { _snack('Enter alternative food name first', Colors.red); return; }
    }
    setState(() => _savingKey = e.key);
    try {
      final mealName = mode == 'other'
          ? '${check['otherName']} (instead of ${e.itemName})'
          : e.itemName;
      final photoFile = photoOverride ?? check['photoFile'] as File?;

      if (photoFile != null) {
        // ── Multipart upload with photo ──────────────────────────────────────
        final fileName = photoFile.path.split('/').last.split('\\').last;
        final formData = FormData.fromMap({
          'mealType':    _normalizeMealType(e.mealType, e.time),
          'name':        mealName,
          'calories':    e.calories.toString(),
          'date':        _trackerDate,
          'planId':      e.planId,
          'planName':    e.planName,
          'checkStatus': mode,
          if (mode == 'other')
            'alternativeFoodName': (check['otherName'] as String? ?? '').trim(),
          'photo': await MultipartFile.fromFile(
            photoFile.path,
            filename: fileName.isNotEmpty ? fileName : 'meal_photo.jpg',
          ),
        });
        debugPrint('[MealCheck] POST multipart to ${ApiConstants.nutraMemberMealLog}');
        final res = await ApiService.postFormData(
          ApiConstants.nutraMemberMealLog,
          formData: formData,
        );
        debugPrint('[MealCheck] Response: ${res.statusCode} ${res.data}');
      } else {
        // ── JSON post (no photo) ─────────────────────────────────────────────
        debugPrint('[MealCheck] POST json to ${ApiConstants.nutraMemberMealLog}');
        await ApiService.post(ApiConstants.nutraMemberMealLog, data: {
          'mealType':    _normalizeMealType(e.mealType, e.time),
          'name':        mealName,
          'calories':    e.calories,
          'date':        _trackerDate,
          'planId':      e.planId,
          'planName':    e.planName,
          'checkStatus': mode,
        });
      }

      _upsertCheck(e.key, {'status': mode, 'loggedAt': DateTime.now().toIso8601String()});
      _snack(mode == 'assigned' ? '✅ Meal saved!' : '✅ Alternative food saved!', _teal);
    } on DioException catch (err) {
      final msg = err.response?.data?['message']
          ?? err.response?.data?['error']
          ?? err.message
          ?? 'Request failed';
      debugPrint('[MealCheck] DioError: $msg');
      _snack('Error: $msg', Colors.red);
    } catch (err) {
      debugPrint('[MealCheck] Error: $err');
      _snack('Failed to save. Check connection.', Colors.red);
    } finally {
      if (mounted) setState(() => _savingKey = '');
    }
  }

  String _normalizeMealType(String type, String time) {
    final t = type.toLowerCase().replaceAll(' ', '_');
    const allowed = ['breakfast','morning_snack','lunch','evening_snack','dinner','pre_workout','post_workout','snack'];
    if (allowed.contains(t)) return t;
    if (t.contains('breakfast')) return 'breakfast';
    if (t.contains('lunch')) return 'lunch';
    if (t.contains('dinner')) return 'dinner';
    if (t.contains('evening')) return 'evening_snack';
    return 'snack';
  }

  void _upsertCheck(String key, Map<String, dynamic> updates) {
    setState(() => _checks[key] = {...(_checks[key] ?? {}), ...updates});
    _saveChecksToStorage(); // persist like web's localStorage
  }

  void _snack(String msg, Color bg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg, style: const TextStyle(fontWeight: FontWeight.w600)),
      backgroundColor: bg,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
    ));
  }

  /// Pick photo from camera or gallery — ALWAYS auto-saves to API after pick.
  Future<void> _pickPhoto(String key, String mode, _CEntry entry) async {
    final picker = ImagePicker();

    // ── Source picker bottom sheet ─────────────────────────────────────────
    final src = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 36, height: 4, margin: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(color: const Color(0xFFe2e8f0), borderRadius: BorderRadius.circular(2))),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
            child: Row(children: [
              Icon(Icons.add_a_photo_rounded,
                  color: mode == 'other' ? _orange : _teal, size: 20),
              const SizedBox(width: 10),
              Text('Add Photo', style: TextStyle(
                  fontSize: 16, fontWeight: FontWeight.w800,
                  color: mode == 'other' ? _orange : _teal)),
            ]),
          ),
          ListTile(
            leading: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: (mode == 'other' ? _orange : _teal).withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(Icons.camera_alt_rounded,
                  color: mode == 'other' ? _orange : _teal, size: 22),
            ),
            title: const Text('Take Photo', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
            subtitle: const Text('Open camera & capture', style: TextStyle(fontSize: 11)),
            onTap: () => Navigator.pop(context, ImageSource.camera),
          ),
          ListTile(
            leading: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF6366f1).withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.photo_library_rounded, color: Color(0xFF6366f1), size: 22),
            ),
            title: const Text('Upload from Gallery', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
            subtitle: const Text('Pick an existing image', style: TextStyle(fontSize: 11)),
            onTap: () => Navigator.pop(context, ImageSource.gallery),
          ),
          const SizedBox(height: 16),
        ])),
      ),
    );
    if (src == null) return;

    // ── Pick image ─────────────────────────────────────────────────────────
    final img = await picker.pickImage(source: src, imageQuality: 80, maxWidth: 1200);
    if (img == null) return;

    final file = File(img.path);

    // Store photo in state immediately so preview shows
    _upsertCheck(key, {'photoFile': file, 'photoName': img.name});

    // ── Auto-save to API right after photo is picked ───────────────────────
    if (mode == 'assigned') {
      // Ensure status is set to 'assigned' before saving
      final currentCheck = _getCheck(key, entry.planId, entry.mealType, entry.itemName);
      if ((currentCheck['status'] ?? '') != 'assigned') {
        _upsertCheck(key, {'status': 'assigned'});
      }
      await _saveMealCheck(entry, 'assigned', photoOverride: file);

    } else if (mode == 'other') {
      final currentCheck = _getCheck(key, entry.planId, entry.mealType, entry.itemName);
      final otherName = (currentCheck['otherName'] as String? ?? '').trim();
      if (otherName.isEmpty) {
        // Name not filled yet — photo is stored, save will happen when user taps Save button
        _snack('Photo added! Enter food name then tap "Save".', _orange);
      } else {
        // Name already filled — save immediately with photo
        await _saveMealCheck(entry, 'other', photoOverride: file);
      }
    }
  }


  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(_trackerDate) ?? DateTime.now(),
      firstDate: DateTime.now().subtract(const Duration(days: 90)),
      lastDate: DateTime.now(),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(colorScheme: const ColorScheme.light(primary: _teal)),
        child: child!,
      ),
    );
    if (d != null) {
      setState(() {
        _trackerDate = '${d.year}-${d.month.toString().padLeft(2,'0')}-${d.day.toString().padLeft(2,'0')}';
        _checks.clear(); // clear current day's checks
        _apiLogs.clear();
      });
      await _loadChecksFromStorage(); // load saved checks for new date
      await _fetch(); // fetch API logs for new date
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator(color: _teal));
    return RefreshIndicator(
      onRefresh: _fetch,
      color: _teal,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildHeader(),
          const SizedBox(height: 16),
          if (_plans.isEmpty) _empty(),
          ..._plans.map((plan) {
            final entries = _getEntries(plan);
            if (entries.isEmpty) return const SizedBox.shrink();
            return _buildPlanTracker(plan, entries);
          }),
        ],
      ),
    );
  }

  Widget _buildHeader() => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: const Color(0xFFe2e8f0)),
      boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 10, offset: const Offset(0, 4))],
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('MEAL COMPLETION TRACKER',
          style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: _teal, letterSpacing: 1.2)),
      const SizedBox(height: 6),
      const Text('Mark the meal you actually had',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(BrandHex.staffDark))),
      const Text('Pick one option, then add a photo only if needed.',
          style: TextStyle(fontSize: 12, color: Color(0xFF64748b))),
      const SizedBox(height: 14),
      GestureDetector(
        onTap: _pickDate,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAF5),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFe2e8f0)),
          ),
          child: Row(children: [
            const Icon(Icons.calendar_today_rounded, size: 16, color: _teal),
            const SizedBox(width: 10),
            Text(_trackerDate,
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: Color(BrandHex.staffDark))),
            const Spacer(),
            const Icon(Icons.edit_calendar_rounded, size: 14, color: Color(0xFF94a3b8)),
          ]),
        ),
      ),
    ]),
  );

  Widget _buildPlanTracker(dynamic plan, List<_CEntry> entries) => Container(
    margin: const EdgeInsets.only(bottom: 16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: const Color(0xFFe2e8f0)),
      boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 8, offset: const Offset(0, 3))],
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.all(16),
        child: Row(children: [
          Expanded(child: Text(plan['name'] ?? 'Meal Plan',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: Color(BrandHex.staffDark)))),
          Text('${entries.length} items',
              style: const TextStyle(fontSize: 10, color: Color(0xFF94a3b8), fontWeight: FontWeight.w700)),
        ]),
      ),
      const Divider(height: 1, color: Color(0xFFF1F5F9)),
      ...entries.map((e) => _buildEntryRow(e)),
      const SizedBox(height: 8),
    ]),
  );

  Widget _buildEntryRow(_CEntry e) {
    final check      = _getCheck(e.key, e.planId, e.mealType, e.itemName);
    final isAssigned = check['status'] == 'assigned';
    final isOther    = check['status'] == 'other';
    final isSaving   = _savingKey == e.key;
    final isLogged   = (check['loggedAt'] as String? ?? '').isNotEmpty;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFAFAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isAssigned ? _teal.withOpacity(0.25)
              : isOther ? _orange.withOpacity(0.25)
              : const Color(0xFFe2e8f0),
        ),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${e.mealType.toUpperCase()}${e.time.isNotEmpty ? " · ${e.time}" : ""}',
            style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: _teal, letterSpacing: 0.6)),
        const SizedBox(height: 2),
        Text(e.itemName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: Color(BrandHex.staffDark))),
        Text('${e.quantity.isNotEmpty ? "${e.quantity} · " : ""}${e.calories} kcal',
            style: const TextStyle(fontSize: 11, color: Color(0xFF64748b))),
        const SizedBox(height: 12),

        if (isLogged && !isOther)
          _LoggedBadge()
        else ...[
          // ── ATE ASSIGNED FOOD ────────────────────────────────────────────
          _MealCheckBox(
            label: 'ATE ASSIGNED FOOD', checked: isAssigned, color: _teal,
            onChanged: (v) {
              if (v) {
                // Just mark locally — API saves when photo is uploaded
                _upsertCheck(e.key, {'status': 'assigned'});
              } else {
                _upsertCheck(e.key, {'status': '', 'photoFile': null, 'photoName': ''});
              }
            },
          ),
          if (isAssigned) ...[
            const SizedBox(height: 8),
            _PhotoButton(
              photoFile: check['photoFile'] as File?,
              photoName: check['photoName'] as String? ?? '',
              isSaving: isSaving,
              label: isSaving
                  ? 'Uploading & saving…'
                  : (check['loggedAt'] as String? ?? '').isNotEmpty
                      ? '✅ Saved with photo!'
                      : 'Upload photo to save this meal',
              color: _teal,
              onTap: () => _pickPhoto(e.key, 'assigned', e),
            ),
          ],
          const SizedBox(height: 8),

          // ── ATE ALTERNATIVE FOOD ─────────────────────────────────────────
          _MealCheckBox(
            label: 'ATE ALTERNATIVE FOOD', checked: isOther, color: _orange,
            onChanged: (v) {
              if (v) _upsertCheck(e.key, {'status': 'other', 'loggedAt': ''});
              else setState(() => _checks[e.key] = {});
            },
          ),
          if (isOther) ...[
            const SizedBox(height: 10),
            TextField(
              onChanged: (v) => _upsertCheck(e.key, {'otherName': v, 'status': 'other'}),
              decoration: InputDecoration(
                hintText: 'Alternative food name',
                filled: true, fillColor: Colors.white,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: _orange.withOpacity(0.3))),
                enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: _orange.withOpacity(0.3))),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
            ),
            const SizedBox(height: 8),
            _PhotoButton(
              photoFile: check['photoFile'] as File?,
              photoName: check['photoName'] as String? ?? '',
              isSaving: isSaving,
              label: isSaving
                  ? 'Uploading photo…'
                  : (check['otherName'] as String? ?? '').trim().isNotEmpty
                      ? 'Photo saves meal automatically'
                      : 'Enter food name above, then add photo',
              color: _orange,
              onTap: () => _pickPhoto(e.key, 'other', e),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity, height: 44,
              child: ElevatedButton(
                onPressed: (isSaving || (check['otherName'] as String? ?? '').trim().isEmpty)
                    ? null : () => _saveMealCheck(e, 'other'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _orange, elevation: 0,
                  disabledBackgroundColor: _orange.withOpacity(0.4),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                child: isSaving
                    ? const SizedBox(width: 18, height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Text('Save Alternative Food',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
              ),
            ),
          ],
        ],
      ]),
    );
  }


  Widget _empty() => Container(
    margin: const EdgeInsets.only(top: 16),
    padding: const EdgeInsets.all(24),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFe2e8f0))),
    child: Column(children: [
      const Icon(Icons.info_outline_rounded, size: 44, color: Color(0xFFcbd5e1)),
      const SizedBox(height: 12),
      const Text('No active meal plans found.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Color(BrandHex.staffDark), fontWeight: FontWeight.w700, fontSize: 14)),
      const SizedBox(height: 6),
      const Text('Make sure a meal plan is assigned and active in the system.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Color(0xFF94a3b8), fontSize: 11)),
      const SizedBox(height: 16),
      ElevatedButton.icon(
        onPressed: _fetch,
        icon: const Icon(Icons.refresh_rounded, size: 16),
        label: const Text('Retry', style: TextStyle(fontWeight: FontWeight.w700)),
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(BrandHex.staff),
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          elevation: 0,
        ),
      ),
      if (_rawApiResponse.isNotEmpty) ...[
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAF5),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFFe2e8f0)),
          ),
          child: Text(_rawApiResponse,
              style: const TextStyle(fontSize: 9, color: Color(0xFF64748b), fontFamily: 'monospace'),
              maxLines: 6, overflow: TextOverflow.ellipsis),
        ),
      ],
    ]),
  );

}

// ── Small reusable widgets ─────────────────────────────────────────────────────
class _LoggedBadge extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(10)),
    child: const Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(Icons.check_circle_rounded, size: 14, color: Color(0xFF059669)),
      SizedBox(width: 6),
      Text('Logged!', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF059669))),
    ]),
  );
}

class _MealCheckBox extends StatelessWidget {
  final String label;
  final bool checked;
  final Color color;
  final ValueChanged<bool> onChanged;
  const _MealCheckBox({required this.label, required this.checked, required this.color, required this.onChanged});

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: () => onChanged(!checked),
    child: Row(children: [
      AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: 20, height: 20,
        decoration: BoxDecoration(
          color: checked ? color : Colors.white,
          borderRadius: BorderRadius.circular(5),
          border: Border.all(color: checked ? color : const Color(0xFFcbd5e1), width: 2),
        ),
        child: checked ? const Icon(Icons.check_rounded, size: 14, color: Colors.white) : null,
      ),
      const SizedBox(width: 10),
      Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800,
          color: checked ? color : const Color(0xFF475569), letterSpacing: 0.5)),
    ]),
  );
}

class _PhotoButton extends StatelessWidget {
  final File? photoFile;
  final String photoName, label;
  final bool isSaving;
  final Color color;
  final VoidCallback onTap;
  const _PhotoButton({required this.photoFile, required this.photoName, required this.label,
      required this.isSaving, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Row(children: [
      GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: Colors.white, borderRadius: BorderRadius.circular(20),
            border: Border.all(color: color.withOpacity(0.3)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.camera_alt_rounded, size: 13, color: color),
            const SizedBox(width: 5),
            Text('Photo / Camera', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: color)),
          ]),
        ),
      ),
      if (photoName.isNotEmpty) ...[
        const SizedBox(width: 8),
        Expanded(child: Text(photoName,
            style: const TextStyle(fontSize: 10, color: Color(0xFF64748b)),
            maxLines: 1, overflow: TextOverflow.ellipsis)),
      ],
    ]),
    if (photoFile != null) ...[
      const SizedBox(height: 8),
      ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.file(photoFile!, height: 80, width: 80, fit: BoxFit.cover),
      ),
    ],
    const SizedBox(height: 4),
    Text(isSaving ? 'Saving…' : label,
        style: const TextStyle(fontSize: 9, color: Color(0xFF94a3b8), fontWeight: FontWeight.w700, letterSpacing: 0.3)),
  ]);
}

class _CEntry {
  final String key, planId, planName, mealType, time, itemName, quantity;
  final int calories;
  const _CEntry({required this.key, required this.planId, required this.planName,
      required this.mealType, required this.time, required this.itemName,
      required this.quantity, required this.calories});
}
