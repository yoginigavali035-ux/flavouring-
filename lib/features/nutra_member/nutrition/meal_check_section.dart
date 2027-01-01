import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/constants/api_constants.dart';
import '../../../core/services/api_service.dart';
import 'nutrition_theme.dart';

/// Displays the date-scoped "Meal Check" workflow inside Nutrition -> Meals,
/// matching `/nutramember/meal-plans` behavior with the Nutricare Clinic theme.
class MealCheckSection extends StatefulWidget {
  final DateTime selectedDate;
  final ValueChanged<DateTime> onDateChanged;
  final List<dynamic> activePlans;
  final List<dynamic> dayLogs;
  final bool loading;
  final bool loadingDateLogs;
  final String? errorMessage;
  final VoidCallback onRetry;
  final String userId;
  final MealLogSaver? onSaveMeal;
  final MealImagePicker? onPickImage;
  final VoidCallback? onMealSaved;

  const MealCheckSection({
    super.key,
    required this.selectedDate,
    required this.onDateChanged,
    required this.activePlans,
    required this.dayLogs,
    required this.loading,
    required this.loadingDateLogs,
    this.errorMessage,
    required this.onRetry,
    required this.userId,
    this.onSaveMeal,
    this.onPickImage,
    this.onMealSaved,
  });

  @override
  State<MealCheckSection> createState() => _MealCheckSectionState();
}

class _MealCheckSectionState extends State<MealCheckSection> {
  final ImagePicker _picker = ImagePicker();

  /// Check state keyed by dateKey (`YYYY-MM-DD`) then entryKey / groupKey.
  final Map<String, Map<String, _FoodCheckState>> _checksByDate = {};
  final Map<String, _MealGroupPhotoState> _groupPhotosByKey = {};
  final Set<String> _expandedGroupKeys = {};
  final Set<String> _savingEntryKeys = {};
  final Set<String> _savingGroupKeys = {};
  final Map<String, TextEditingController> _altNameControllers = {};

  String get _dateKey => NutritionTheme.toDateKey(widget.selectedDate);

  String _storageKeyFor(String dateKey) {
    final uid = widget.userId.trim().isEmpty ? 'guest' : widget.userId.trim();
    return 'nutra_meal_checks_${uid}_$dateKey';
  }

  Map<String, _FoodCheckState> get _currentDateChecks =>
      _checksByDate.putIfAbsent(_dateKey, () => {});

  @override
  void initState() {
    super.initState();
    _hydrateDateState();
  }

  @override
  void didUpdateWidget(covariant MealCheckSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldDateKey = NutritionTheme.toDateKey(oldWidget.selectedDate);
    if (oldDateKey != _dateKey ||
        oldWidget.dayLogs != widget.dayLogs ||
        oldWidget.activePlans != widget.activePlans ||
        oldWidget.userId != widget.userId) {
      _hydrateDateState();
    }
  }

  @override
  void dispose() {
    for (final ctrl in _altNameControllers.values) {
      ctrl.dispose();
    }
    super.dispose();
  }

  TextEditingController _controllerFor(String entryKey, String initialText) {
    final scopedKey = '$_dateKey::$entryKey';
    final existing = _altNameControllers[scopedKey];
    if (existing != null) {
      if (existing.text != initialText &&
          !(_currentDateChecks[entryKey]?.editingOther ?? false)) {
        existing.text = initialText;
      }
      return existing;
    }
    final created = TextEditingController(text: initialText);
    _altNameControllers[scopedKey] = created;
    return created;
  }

  Future<void> _hydrateDateState() async {
    final dateKey = _dateKey;
    final groups = _buildAllGroups();
    final map = _checksByDate.putIfAbsent(dateKey, () => {});

    // 1. Load saved local cache for this exact date (preserves confirmed checks across restarts).
    try {
      final prefs = await SharedPreferences.getInstance();
      final rawJson = prefs.getString(_storageKeyFor(dateKey));
      if (rawJson != null && rawJson.isNotEmpty) {
        final decoded = jsonDecode(rawJson);
        if (decoded is Map) {
          for (final entry in decoded.entries) {
            final key = entry.key.toString();
            final val = entry.value;
            if (val is! Map) continue;
            final cached = Map<String, dynamic>.from(val);
            if (key.startsWith('group::')) {
              final gKey = key.substring('group::'.length);
              _groupPhotosByKey.putIfAbsent(
                '$dateKey::$gKey',
                () => _MealGroupPhotoState(
                  photoName: (cached['photoName'] ?? '').toString(),
                  photoUrl: (cached['photoUrl'] ?? '').toString(),
                ),
              );
              continue;
            }
            // Only hydrate confirmed saved records from disk; keep live unsaved retries untouched.
            final isSaved = cached['saved'] == true;
            if (!isSaved) continue;
            final existing = map[key];
            if (existing != null && (!existing.saved || existing.editingOther)) {
              continue;
            }
            map[key] = _FoodCheckState(
              status: (cached['status'] ?? '').toString(),
              saved: true,
              otherFoodName: (cached['otherFoodName'] ?? '').toString(),
              assignedPhotoName:
                  (cached['assignedPhotoName'] ?? '').toString(),
              otherPhotoName: (cached['otherPhotoName'] ?? '').toString(),
              photoUrl: (cached['photoUrl'] ?? '').toString(),
            );
          }
        }
      }
    } catch (_) {}

    // 2. Apply server logs for `dateKey` on top of persisted state.
    final allEntries = groups.expand((g) => g.items).toList();
    for (final rawLog in widget.dayLogs) {
      if (rawLog is! Map) continue;
      final log = Map<String, dynamic>.from(rawLog);
      final rawDate = (log['date'] ?? log['createdAt'] ?? '').toString();
      if (rawDate.isNotEmpty && !rawDate.split('T').first.startsWith(dateKey)) {
        continue;
      }

      final matched = _matchLogToEntry(log, allEntries);
      if (matched == null) continue;

      final current = map[matched.key];
      // Do not overwrite an in-progress unsaved edit/retry on screen.
      if (current != null &&
          (!current.saved &&
              (current.editingOther ||
                  current.error != null ||
                  current.otherPhotoFile != null ||
                  current.assignedPhotoFile != null))) {
        continue;
      }

      final checkStatus =
          (log['checkStatus'] ?? 'assigned').toString().toLowerCase();
      final isOther = checkStatus == 'other';
      final photoUrl = NutritionTheme.extractImageUrl(log);
      final photoName = (log['alternativeFoodPhotoName'] ??
              log['photoName'] ??
              (photoUrl.isNotEmpty ? 'Uploaded photo' : ''))
          .toString();
      final altName = isOther ? _extractAlternativeName(log, matched.name) : '';

      map[matched.key] = _FoodCheckState(
        status: isOther ? 'other' : 'assigned',
        saved: true,
        otherFoodName: altName,
        assignedPhotoName: !isOther ? photoName : '',
        otherPhotoName: isOther ? photoName : '',
        photoUrl: photoUrl,
      );

      final ctrlKey = '$dateKey::${matched.key}';
      if (_altNameControllers.containsKey(ctrlKey) && isOther) {
        _altNameControllers[ctrlKey]!.text = altName;
      }
    }

    if (mounted) {
      setState(() {});
    }
  }

  String _extractAlternativeName(Map<String, dynamic> log, String assignedName) {
    final explicit = (log['alternativeFoodName'] ?? '').toString().trim();
    if (explicit.isNotEmpty) return explicit;
    final rawName = (log['name'] ?? '').toString().trim();
    final suffix = ' (instead of $assignedName)';
    if (rawName.toLowerCase().endsWith(suffix.toLowerCase())) {
      return rawName.substring(0, rawName.length - suffix.length).trim();
    }
    return rawName;
  }

  _MealEntry? _matchLogToEntry(
    Map<String, dynamic> log,
    List<_MealEntry> entries,
  ) {
    final explicitKey = (log['entryKey'] ?? '').toString().trim();
    if (explicitKey.isNotEmpty) {
      for (final e in entries) {
        if (e.key == explicitKey) return e;
      }
    }

    final logPlanId = (log['planId'] ?? log['mealPlanId'] ?? '').toString().trim();
    final logMealType =
        NutritionTheme.normalizeMealType((log['mealType'] ?? '').toString());
    final logName = (log['name'] ?? '').toString().trim().toLowerCase();
    final logStatus =
        (log['checkStatus'] ?? 'assigned').toString().trim().toLowerCase();

    for (final entry in entries) {
      final planOk =
          entry.planId.isEmpty || logPlanId.isEmpty || entry.planId == logPlanId;
      if (!planOk) continue;
      if (NutritionTheme.normalizeMealType(entry.mealType) != logMealType) {
        continue;
      }
      final itemLower = entry.name.toLowerCase().trim();
      if (logStatus == 'other') {
        if (logName.contains('(instead of $itemLower)')) return entry;
      } else {
        if (logName == itemLower) return entry;
      }
    }
    return null;
  }

  Future<void> _persistDateChecks(String dateKey) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final map = _checksByDate[dateKey] ?? const {};
      final serialized = <String, dynamic>{};

      for (final entry in map.entries) {
        if (!entry.value.saved) continue;
        serialized[entry.key] = {
          'status': entry.value.status,
          'saved': true,
          'otherFoodName': entry.value.otherFoodName,
          'assignedPhotoName': entry.value.assignedPhotoName,
          'otherPhotoName': entry.value.otherPhotoName,
          'photoUrl': entry.value.photoUrl,
        };
      }

      for (final entry in _groupPhotosByKey.entries) {
        final prefix = '$dateKey::';
        if (entry.key.startsWith(prefix)) {
          final gKey = entry.key.substring(prefix.length);
          serialized['group::$gKey'] = {
            'photoName': entry.value.photoName,
            'photoUrl': entry.value.photoUrl,
          };
        }
      }

      await prefs.setString(_storageKeyFor(dateKey), jsonEncode(serialized));
    } catch (_) {}
  }

  // ── Plan & Meal Schedule Parsing ──────────────────────────────────────────

  List<_PlanTracker> _buildPlanTrackers() {
    final List<_PlanTracker> out = [];
    final weekdayFull = DateFormat('EEEE').format(widget.selectedDate).toLowerCase();
    final weekdayShort = DateFormat('EEE').format(widget.selectedDate).toLowerCase();

    for (final rawPlan in widget.activePlans) {
      if (rawPlan is! Map) continue;
      final plan = Map<String, dynamic>.from(rawPlan);
      final planId = (plan['_id'] ?? plan['id'] ?? plan['name'] ?? '').toString().trim();
      final planName = (plan['name'] ?? 'Meal Plan').toString().trim();
      final bool sameForAll = plan['sameMealsForAllDays'] != false;
      final dynamic dailyMeals = plan['dailyMeals'];

      final List<_DaySchedule> daySchedules = [];

      if (!sameForAll && dailyMeals is Map && dailyMeals.isNotEmpty) {
        MapEntry<dynamic, dynamic>? matchedEntry;
        for (final entry in dailyMeals.entries) {
          final k = entry.key.toString().trim().toLowerCase();
          if (k == weekdayFull ||
              k == weekdayShort ||
              k.startsWith(weekdayShort) ||
              weekdayFull.startsWith(k)) {
            if (entry.value is List && (entry.value as List).isNotEmpty) {
              matchedEntry = entry;
            }
            break;
          }
        }

        if (matchedEntry != null) {
          daySchedules.add(
            _DaySchedule(
              dayLabel: _formatDayLabel(matchedEntry.key.toString()),
              groups: _buildGroupsForMeals(
                planId: planId,
                planName: planName,
                dayLabel: matchedEntry.key.toString(),
                rawMeals: List<dynamic>.from(matchedEntry.value as List),
              ),
            ),
          );
        } else {
          for (final entry in dailyMeals.entries) {
            if (entry.value is List && (entry.value as List).isNotEmpty) {
              daySchedules.add(
                _DaySchedule(
                  dayLabel: _formatDayLabel(entry.key.toString()),
                  groups: _buildGroupsForMeals(
                    planId: planId,
                    planName: planName,
                    dayLabel: entry.key.toString(),
                    rawMeals: List<dynamic>.from(entry.value as List),
                  ),
                ),
              );
            }
          }
        }
      }

      if (daySchedules.isEmpty && plan['meals'] is List) {
        final groups = _buildGroupsForMeals(
          planId: planId,
          planName: planName,
          dayLabel: 'Daily',
          rawMeals: List<dynamic>.from(plan['meals'] as List),
        );
        if (groups.isNotEmpty) {
          daySchedules.add(_DaySchedule(dayLabel: 'Daily', groups: groups));
        }
      }

      if (daySchedules.isEmpty) continue;
      final totalGroups =
          daySchedules.fold<int>(0, (s, d) => s + d.groups.length);
      final totalItems = daySchedules.fold<int>(
        0,
        (s, d) =>
            s + d.groups.fold<int>(0, (gs, g) => gs + g.items.length),
      );
      out.add(
        _PlanTracker(
          planId: planId,
          planName: planName,
          scheduleCount: totalGroups,
          itemCount: totalItems,
          daySchedules: daySchedules,
        ),
      );
    }
    return out;
  }

  List<_MealGroup> _buildAllGroups() {
    return _buildPlanTrackers()
        .expand((p) => p.daySchedules)
        .expand((d) => d.groups)
        .toList();
  }

  String _formatDayLabel(String raw) {
    final clean = raw.trim();
    const map = {
      'mon': 'Monday',
      'tue': 'Tuesday',
      'wed': 'Wednesday',
      'thu': 'Thursday',
      'fri': 'Friday',
      'sat': 'Saturday',
      'sun': 'Sunday',
    };
    return map[clean.toLowerCase()] ?? clean;
  }

  List<_MealGroup> _buildGroupsForMeals({
    required String planId,
    required String planName,
    required String dayLabel,
    required List<dynamic> rawMeals,
  }) {
    final List<Map<String, dynamic>> sorted = rawMeals
        .whereType<Map>()
        .map((m) => Map<String, dynamic>.from(m))
        .toList()
      ..sort((a, b) => _timeMinutes((a['time'] ?? '').toString())
          .compareTo(_timeMinutes((b['time'] ?? '').toString())));

    final List<_MealGroup> groups = [];
    for (int mi = 0; mi < sorted.length; mi++) {
      final meal = sorted[mi];
      final mealType = (meal['mealType'] ?? meal['type'] ?? 'Meal').toString();
      final time = (meal['time'] ?? '').toString().trim();
      final rawItems = (meal['items'] as List?) ?? const [];

      final String groupKey =
          '$planId|$dayLabel|${NutritionTheme.normalizeMealType(mealType)}|$time|$mi';

      final List<_MealEntry> items = [];
      for (int ii = 0; ii < rawItems.length; ii++) {
        final rawItem = rawItems[ii];
        if (rawItem is! Map) continue;
        final item = Map<String, dynamic>.from(rawItem);
        final name =
            (item['name'] ?? item['item'] ?? item['title'] ?? 'Food Item')
                .toString()
                .trim();
        final resolvedName = name.isEmpty ? 'Food Item' : name;
        items.add(
          _MealEntry(
            key: '$groupKey|$ii|$resolvedName',
            planId: planId,
            planName: planName,
            mealType: mealType,
            time: time,
            name: resolvedName,
            quantity: (item['quantity'] ?? '').toString().trim(),
            calories: NutritionTheme.toInt(item['calories']),
            protein: NutritionTheme.toInt(item['protein']),
            carbs: NutritionTheme.toInt(item['carbs']),
            fat: NutritionTheme.toInt(item['fat'] ?? item['fats']),
            link: (item['link'] ?? '').toString().trim(),
          ),
        );
      }

      if (items.isEmpty) {
        final fallbackName =
            (meal['name'] ?? meal['title'] ?? '').toString().trim();
        if (fallbackName.isNotEmpty) {
          items.add(
            _MealEntry(
              key: '$groupKey|0|$fallbackName',
              planId: planId,
              planName: planName,
              mealType: mealType,
              time: time,
              name: fallbackName,
              quantity: (meal['quantity'] ?? '').toString().trim(),
              calories: NutritionTheme.toInt(meal['calories']),
              protein: NutritionTheme.toInt(meal['protein']),
              carbs: NutritionTheme.toInt(meal['carbs']),
              fat: NutritionTheme.toInt(meal['fat'] ?? meal['fats']),
              link: (meal['link'] ?? '').toString().trim(),
            ),
          );
        }
      }

      if (items.isEmpty) continue;

      final totalCalories =
          items.fold<int>(0, (sum, item) => sum + item.calories);

      groups.add(
        _MealGroup(
          groupKey: groupKey,
          planId: planId,
          planName: planName,
          dayLabel: dayLabel,
          mealType: mealType,
          time: time,
          items: items,
          totalCalories: totalCalories,
        ),
      );
    }
    return groups;
  }

  int _timeMinutes(String raw) {
    final text = raw.trim().toUpperCase();
    final match = RegExp(r'(\d{1,2})(?::(\d{2}))?\s*(AM|PM)?').firstMatch(text);
    if (match == null) return 9999;
    int h = int.tryParse(match.group(1) ?? '') ?? 0;
    final int m = int.tryParse(match.group(2) ?? '0') ?? 0;
    final period = match.group(3);
    if (period == 'PM' && h < 12) h += 12;
    if (period == 'AM' && h == 12) h = 0;
    return h * 60 + m;
  }

  // ── Saving & Photos ───────────────────────────────────────────────────────

  Future<Map<String, dynamic>?> _defaultSaveMeal(
    Map<String, dynamic> payload, {
    XFile? photo,
  }) async {
    if (photo != null) {
      final bytes = await photo.readAsBytes();
      final filename = photo.name.isNotEmpty ? photo.name : 'meal_check.jpg';
      final formMap = <String, dynamic>{};
      payload.forEach((k, v) {
        if (v != null && v.toString().isNotEmpty) {
          formMap[k] = v;
        }
      });
      formMap['photo'] = MultipartFile.fromBytes(bytes, filename: filename);
      final res = await ApiService.postFormData(
        ApiConstants.nutraMemberMealLog,
        formData: FormData.fromMap(formMap),
      );
      if (res.data is Map && res.data['success'] == false) return null;
      final data = res.data is Map ? res.data['data'] : null;
      if (data is Map) return Map<String, dynamic>.from(data);
      return payload;
    }

    final res = await ApiService.post(
      ApiConstants.nutraMemberMealLog,
      data: payload,
    );
    if (res.data is Map && res.data['success'] == false) return null;
    final data = res.data is Map ? res.data['data'] : null;
    if (data is Map) return Map<String, dynamic>.from(data);
    return payload;
  }

  Future<Map<String, dynamic>?> _submitMealLog(
    Map<String, dynamic> payload, {
    XFile? photo,
  }) {
    if (widget.onSaveMeal != null) {
      return widget.onSaveMeal!(payload, photo: photo);
    }
    return _defaultSaveMeal(payload, photo: photo);
  }

  Future<XFile?> _defaultPickImage(ImageSource source) {
    return _picker.pickImage(
      source: source,
      maxWidth: 1600,
      imageQuality: 85,
    );
  }

  Future<XFile?> _showPhotoSourceSheet({String title = 'Add Photo'}) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => Container(
        decoration: const BoxDecoration(
          color: NutritionTheme.warmIvory,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: NutritionTheme.sageBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  const Icon(
                    Icons.add_a_photo_rounded,
                    color: NutritionTheme.forestGreen,
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: NutritionTheme.darkGreenText,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () =>
                          Navigator.pop(sheetCtx, ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_outlined, size: 18),
                      label: const Text('Gallery'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: NutritionTheme.forestGreen,
                        side: const BorderSide(color: NutritionTheme.forestGreen),
                        minimumSize: const Size(0, 48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () =>
                          Navigator.pop(sheetCtx, ImageSource.camera),
                      icon: const Icon(Icons.camera_alt_outlined, size: 18),
                      label: const Text('Camera'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: NutritionTheme.forestGreen,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        minimumSize: const Size(0, 48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (source == null || !mounted) return null;
    try {
      return widget.onPickImage != null
          ? await widget.onPickImage!(source)
          : await _defaultPickImage(source);
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic> _assignedPayload(_MealEntry entry, String dateKey) {
    return <String, dynamic>{
      'mealType': NutritionTheme.normalizeMealType(entry.mealType),
      'name': entry.name,
      'calories': entry.calories,
      'protein': entry.protein,
      'carbs': entry.carbs,
      'fat': entry.fat,
      'date': dateKey,
      if (entry.time.isNotEmpty) 'time': entry.time,
      if (entry.planId.isNotEmpty) 'planId': entry.planId,
      if (entry.planName.isNotEmpty) 'planName': entry.planName,
      'checkStatus': 'assigned',
      'alternativeFoodName': '',
      if (entry.link.isNotEmpty) 'referenceLink': entry.link,
    };
  }

  Future<void> _autosaveAssigned(
    _MealEntry entry, {
    XFile? photoOverride,
    Uint8List? photoBytesOverride,
    bool forceSave = false,
  }) async {
    final dateKey = _dateKey;
    final map = _checksByDate.putIfAbsent(dateKey, () => {});
    final prev = map[entry.key] ?? const _FoodCheckState();

    if (_savingEntryKeys.contains(entry.key)) return;
    if (!forceSave &&
        photoOverride == null &&
        prev.status == 'assigned' &&
        prev.saved) {
      return;
    }

    final photoFile = photoOverride ?? prev.assignedPhotoFile;
    final photoBytes = photoBytesOverride ?? prev.assignedPhotoBytes;
    final photoName = photoOverride != null
        ? (photoOverride.name.isNotEmpty ? photoOverride.name : 'food_photo.jpg')
        : prev.assignedPhotoName;

    setState(() {
      _savingEntryKeys.add(entry.key);
      map[entry.key] = _FoodCheckState(
        status: 'assigned',
        saved: false,
        editingOther: false,
        assignedPhotoFile: photoFile,
        assignedPhotoBytes: photoBytes,
        assignedPhotoName: photoName,
        photoUrl: photoOverride != null ? '' : prev.photoUrl,
        error: null,
      );
    });

    final payload = _assignedPayload(entry, dateKey);
    try {
      final saved = await _submitMealLog(payload, photo: photoFile);
      if (!mounted) return;
      final targetMap = _checksByDate.putIfAbsent(dateKey, () => {});
      if (saved != null) {
        final serverPhotoUrl = NutritionTheme.extractImageUrl(saved);
        targetMap[entry.key] = targetMap[entry.key]!.copyWith(
          status: 'assigned',
          saved: true,
          editingOther: false,
          photoUrl: serverPhotoUrl.isNotEmpty
              ? serverPhotoUrl
              : targetMap[entry.key]!.photoUrl,
          clearError: true,
        );
        await _persistDateChecks(dateKey);
        widget.onMealSaved?.call();
      } else {
        targetMap[entry.key] = targetMap[entry.key]!.copyWith(
          saved: false,
          error: 'Could not save. Tap retry.',
        );
      }
    } catch (_) {
      if (!mounted) return;
      final targetMap = _checksByDate.putIfAbsent(dateKey, () => {});
      targetMap[entry.key] = (targetMap[entry.key] ?? const _FoodCheckState())
          .copyWith(
        saved: false,
        error: 'Could not save. Tap retry.',
      );
    } finally {
      if (mounted) {
        setState(() {
          _savingEntryKeys.remove(entry.key);
        });
      }
    }
  }

  void _selectAlternativeMode(_MealEntry entry) {
    final map = _checksByDate.putIfAbsent(_dateKey, () => {});
    final prev = map[entry.key] ?? const _FoodCheckState();
    setState(() {
      map[entry.key] = prev.copyWith(
        status: 'other',
        editingOther: true,
        saved: false,
        clearAssignedPhoto: true,
        assignedPhotoName: '',
        clearError: true,
      );
    });
  }

  void _clearAlternativeEntry(_MealEntry entry) {
    final map = _checksByDate.putIfAbsent(_dateKey, () => {});
    final ctrlKey = '$_dateKey::${entry.key}';
    _altNameControllers[ctrlKey]?.clear();
    setState(() {
      map[entry.key] = const _FoodCheckState();
    });
    _persistDateChecks(_dateKey);
  }

  Future<void> _saveAlternative(_MealEntry entry) async {
    final dateKey = _dateKey;
    if (_savingEntryKeys.contains(entry.key)) return;

    final map = _checksByDate.putIfAbsent(dateKey, () => {});
    final state = map[entry.key] ?? const _FoodCheckState();
    final ctrlText =
        _altNameControllers['$dateKey::${entry.key}']?.text ?? state.otherFoodName;
    final altName = ctrlText.trim();

    if (altName.isEmpty) {
      setState(() {
        map[entry.key] = state.copyWith(
          status: 'other',
          editingOther: true,
          otherFoodName: altName,
          saved: false,
          error: 'Enter the other food name before saving.',
        );
      });
      return;
    }

    final photoFile = state.otherPhotoFile;
    if (photoFile == null && state.photoUrl.isEmpty) {
      setState(() {
        map[entry.key] = state.copyWith(
          status: 'other',
          editingOther: true,
          otherFoodName: altName,
          saved: false,
          error: 'Alternative food needs a photo. Please upload or capture one.',
        );
      });
      return;
    }

    setState(() {
      _savingEntryKeys.add(entry.key);
      map[entry.key] = state.copyWith(
        status: 'other',
        editingOther: true,
        otherFoodName: altName,
        saved: false,
        clearError: true,
      );
    });

    final payload = <String, dynamic>{
      'mealType': NutritionTheme.normalizeMealType(entry.mealType),
      'name': '$altName (instead of ${entry.name})',
      'calories': entry.calories,
      'protein': entry.protein,
      'carbs': entry.carbs,
      'fat': entry.fat,
      'date': dateKey,
      if (entry.time.isNotEmpty) 'time': entry.time,
      if (entry.planId.isNotEmpty) 'planId': entry.planId,
      if (entry.planName.isNotEmpty) 'planName': entry.planName,
      'checkStatus': 'other',
      'alternativeFoodName': altName,
      if (entry.link.isNotEmpty) 'referenceLink': entry.link,
    };

    try {
      final saved = await _submitMealLog(payload, photo: photoFile);
      if (!mounted) return;
      final targetMap = _checksByDate.putIfAbsent(dateKey, () => {});
      final latest = targetMap[entry.key] ?? state;
      if (saved != null) {
        final serverPhotoUrl = NutritionTheme.extractImageUrl(saved);
        targetMap[entry.key] = latest.copyWith(
          status: 'other',
          otherFoodName: altName,
          saved: true,
          editingOther: false,
          photoUrl:
              serverPhotoUrl.isNotEmpty ? serverPhotoUrl : latest.photoUrl,
          clearError: true,
        );
        await _persistDateChecks(dateKey);
        widget.onMealSaved?.call();
      } else {
        targetMap[entry.key] = latest.copyWith(
          status: 'other',
          otherFoodName: altName,
          editingOther: true,
          saved: false,
          error: 'Failed to save meal check. Tap Save alternative to retry.',
        );
      }
    } catch (_) {
      if (!mounted) return;
      final targetMap = _checksByDate.putIfAbsent(dateKey, () => {});
      final latest = targetMap[entry.key] ?? state;
      targetMap[entry.key] = latest.copyWith(
        status: 'other',
        otherFoodName: altName,
        editingOther: true,
        saved: false,
        error: 'Failed to save meal check. Tap Save alternative to retry.',
      );
    } finally {
      if (mounted) {
        setState(() {
          _savingEntryKeys.remove(entry.key);
        });
      }
    }
  }

  Future<void> _pickFoodPhoto(_MealEntry entry) async {
    final file = await _showPhotoSourceSheet(title: 'Add food photo');
    if (file == null || !mounted) return;

    Uint8List? bytes;
    try {
      bytes = await file.readAsBytes();
    } catch (_) {}

    final dateKey = _dateKey;
    final map = _checksByDate.putIfAbsent(dateKey, () => {});
    final prev = map[entry.key] ?? const _FoodCheckState();
    final photoName =
        file.name.isNotEmpty ? file.name : 'food_photo_${DateTime.now().millisecondsSinceEpoch}.jpg';

    if (prev.status == 'other') {
      setState(() {
        map[entry.key] = prev.copyWith(
          status: 'other',
          editingOther: true,
          otherPhotoFile: file,
          otherPhotoBytes: bytes,
          otherPhotoName: photoName,
          clearError: true,
        );
      });
      return;
    }

    await _autosaveAssigned(
      entry,
      photoOverride: file,
      photoBytesOverride: bytes,
      forceSave: true,
    );
  }

  Future<void> _pickMealGroupPhoto(_MealGroup group) async {
    final file = await _showPhotoSourceSheet(title: 'Meal photo');
    if (file == null || !mounted) return;

    Uint8List? bytes;
    try {
      bytes = await file.readAsBytes();
    } catch (_) {}

    final dateKey = _dateKey;
    final photoName =
        file.name.isNotEmpty ? file.name : 'meal_photo_${DateTime.now().millisecondsSinceEpoch}.jpg';

    setState(() {
      _groupPhotosByKey['$dateKey::${group.groupKey}'] = _MealGroupPhotoState(
        photoFile: file,
        photoBytes: bytes,
        photoName: photoName,
      );
    });

    await _markAllEaten(group, photoOverride: file, bytesOverride: bytes);
  }

  Future<void> _markAllEaten(
    _MealGroup group, {
    XFile? photoOverride,
    Uint8List? bytesOverride,
  }) async {
    final dateKey = _dateKey;
    if (_savingGroupKeys.contains(group.groupKey)) return;

    final map = _checksByDate.putIfAbsent(dateKey, () => {});
    final allAlreadyAssigned = group.items.every((item) {
      final st = map[item.key];
      return st != null && st.status == 'assigned' && st.saved;
    });

    // Prevent duplicate entries on repeated taps when all items are already saved as assigned
    // and no new meal photo is being uploaded.
    if (allAlreadyAssigned && photoOverride == null) return;

    final groupPhotoState = _groupPhotosByKey['$dateKey::${group.groupKey}'];
    final photoToSend = photoOverride ?? groupPhotoState?.photoFile;
    final bytesToSend = bytesOverride ?? groupPhotoState?.photoBytes;
    final photoName = photoOverride?.name.isNotEmpty == true
        ? photoOverride!.name
        : (groupPhotoState?.photoName ?? '');

    setState(() {
      _savingGroupKeys.add(group.groupKey);
    });

    bool anyFailed = false;
    bool anySaved = false;

    for (final entry in group.items) {
      final current = map[entry.key];
      final alreadyAssignedSaved =
          current != null && current.status == 'assigned' && current.saved;
      // Do not create duplicate entries for already-assigned items unless attaching a new meal photo.
      if (alreadyAssignedSaved && photoOverride == null) {
        continue;
      }

      // Matches web `saveMealGroup`: switches any item (including previous `'other'`) to `'assigned'`.
      if (mounted) {
        setState(() {
          _altNameControllers['$dateKey::${entry.key}']?.clear();
          map[entry.key] = _FoodCheckState(
            status: 'assigned',
            saved: false,
            editingOther: false,
            assignedPhotoFile: photoToSend,
            assignedPhotoBytes: bytesToSend,
            assignedPhotoName: photoName,
          );
        });
      }

      try {
        final saved = await _submitMealLog(
          _assignedPayload(entry, dateKey),
          photo: photoToSend,
        );
        if (!mounted) return;
        if (saved != null) {
          anySaved = true;
          final serverUrl = NutritionTheme.extractImageUrl(saved);
          map[entry.key] = map[entry.key]!.copyWith(
            status: 'assigned',
            saved: true,
            editingOther: false,
            photoUrl: serverUrl.isNotEmpty ? serverUrl : map[entry.key]!.photoUrl,
            clearError: true,
          );
        } else {
          anyFailed = true;
          map[entry.key] = map[entry.key]!.copyWith(
            saved: false,
            error: 'Could not save. Tap retry.',
          );
        }
      } catch (_) {
        anyFailed = true;
        if (mounted) {
          map[entry.key] = (map[entry.key] ?? const _FoodCheckState()).copyWith(
            saved: false,
            error: 'Could not save. Tap retry.',
          );
        }
      }
    }

    if (anySaved) {
      await _persistDateChecks(dateKey);
      widget.onMealSaved?.call();
    }

    if (mounted) {
      setState(() {
        _savingGroupKeys.remove(group.groupKey);
      });
      if (anyFailed) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Some items could not be saved. You can retry them.'),
            backgroundColor: NutritionTheme.errorText,
          ),
        );
      }
    }
  }

  Future<void> _openDatePicker() async {
    final picked = await NutritionTheme.pickClinicDate(
      context,
      initialDate: widget.selectedDate,
    );
    if (picked != null && mounted) {
      widget.onDateChanged(picked);
    }
  }

  // ── UI Build ──────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final trackers = _buildPlanTrackers();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Mark the meal you actually had',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            color: NutritionTheme.darkGreenText,
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 10),
        _buildDateSelector(),
        if (widget.loadingDateLogs) ...[
          const SizedBox(height: 8),
          const LinearProgressIndicator(
            minHeight: 2,
            color: NutritionTheme.forestGreen,
            backgroundColor: NutritionTheme.paleSage,
          ),
        ],
        const SizedBox(height: 16),
        if (widget.loading && widget.activePlans.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: Center(
              child: CircularProgressIndicator(
                color: NutritionTheme.forestGreen,
              ),
            ),
          )
        else if (widget.errorMessage != null && widget.activePlans.isEmpty)
          _buildErrorCard()
        else if (trackers.isEmpty)
          _buildEmptyStateCard()
        else
          ...trackers.map(_buildPlanSection),
      ],
    );
  }

  Widget _buildDateSelector() {
    final formatted = DateFormat('dd MMM yyyy').format(widget.selectedDate);
    return Material(
      color: NutritionTheme.warmWhite,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: _openDatePicker,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: NutritionTheme.sageBorder),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.calendar_today_outlined,
                size: 19,
                color: NutritionTheme.mutedText,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  formatted,
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: NutritionTheme.darkGreenText,
                  ),
                ),
              ),
              const Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 22,
                color: NutritionTheme.darkGreenText,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyStateCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: NutritionTheme.paleMintCard,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: NutritionTheme.sageBorder),
      ),
      child: const Row(
        children: [
          Icon(
            Icons.restaurant_menu_rounded,
            color: NutritionTheme.forestGreen,
            size: 32,
          ),
          SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'No assigned meal plan for Meal Check',
                  style: TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: NutritionTheme.darkGreenText,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Once a meal plan is assigned to you, scheduled meals will appear here for daily check-in.',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                    color: NutritionTheme.mutedText,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: NutritionTheme.warmWhite,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: NutritionTheme.cardBorder),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 34,
            color: NutritionTheme.errorText,
          ),
          const SizedBox(height: 8),
          Text(
            widget.errorMessage ?? 'Could not load meal plans.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
              color: NutritionTheme.darkGreenText,
            ),
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: widget.onRetry,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Retry'),
            style: ElevatedButton.styleFrom(
              backgroundColor: NutritionTheme.forestGreen,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlanSection(_PlanTracker plan) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: NutritionTheme.paleSage,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.restaurant_rounded,
                  color: NutritionTheme.forestGreen,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      plan.planName,
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: NutritionTheme.darkGreenText,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${plan.scheduleCount} meal schedule${plan.scheduleCount == 1 ? '' : 's'} • ${plan.itemCount} food item${plan.itemCount == 1 ? '' : 's'}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: NutritionTheme.mutedText,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...plan.daySchedules.map((day) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      day.dayLabel,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: NutritionTheme.mutedText,
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Divider(
                        color: NutritionTheme.sageBorder,
                        thickness: 1,
                        height: 1,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ...day.groups.map(_buildMealGroupCard),
              ],
            );
          }),
        ],
      ),
    );
  }

  IconData _mealIconFor(String mealType) {
    final norm = NutritionTheme.normalizeMealType(mealType);
    switch (norm) {
      case 'breakfast':
        return Icons.wb_twilight_rounded;
      case 'lunch':
        return Icons.room_service_outlined;
      case 'morning_snack':
      case 'evening_snack':
      case 'snack':
        return Icons.local_cafe_outlined;
      case 'dinner':
        return Icons.nights_stay_outlined;
      case 'pre_workout':
      case 'post_workout':
        return Icons.fitness_center_rounded;
      default:
        return Icons.restaurant_rounded;
    }
  }

  Widget _buildMealGroupCard(_MealGroup group) {
    final bool expanded = _expandedGroupKeys.contains(group.groupKey);
    final bool isSavingGroup = _savingGroupKeys.contains(group.groupKey);
    final dateChecks = _currentDateChecks;
    final bool allAssignedSaved = group.items.every((item) {
      final st = dateChecks[item.key];
      return st != null && st.status == 'assigned' && st.saved;
    });
    final groupPhoto = _groupPhotosByKey['$_dateKey::${group.groupKey}'];

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: NutritionTheme.warmWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: expanded
              ? NutritionTheme.sageBorder
              : NutritionTheme.cardBorder,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () {
              setState(() {
                if (expanded) {
                  _expandedGroupKeys.remove(group.groupKey);
                } else {
                  _expandedGroupKeys.add(group.groupKey);
                }
              });
            },
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: NutritionTheme.paleSage,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(
                      _mealIconFor(group.mealType),
                      color: NutritionTheme.forestGreen,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          NutritionTheme.formatMealTypeLabel(group.mealType),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: NutritionTheme.darkGreenText,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${group.items.length} item${group.items.length == 1 ? '' : 's'} • ${group.totalCalories} kcal',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: NutritionTheme.mutedText,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (group.time.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Text(
                      group.time,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: NutritionTheme.darkGreenText,
                      ),
                    ),
                  ],
                  const SizedBox(width: 4),
                  Icon(
                    expanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.chevron_right_rounded,
                    color: NutritionTheme.darkGreenText,
                    size: 22,
                  ),
                ],
              ),
            ),
          ),
          if (expanded) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: isSavingGroup
                              ? null
                              : () => _pickMealGroupPhoto(group),
                          icon: const Icon(Icons.camera_alt_outlined, size: 17),
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              groupPhoto != null &&
                                      groupPhoto.photoName.isNotEmpty
                                  ? 'Meal photo (${groupPhoto.photoName})'
                                  : 'Meal photo',
                              maxLines: 1,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: NutritionTheme.darkGreenText,
                            backgroundColor: NutritionTheme.warmWhite,
                            side: const BorderSide(
                              color: NutritionTheme.sageBorder,
                            ),
                            minimumSize: const Size(0, 42),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(11),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: isSavingGroup
                              ? null
                              : () => _markAllEaten(group),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: allAssignedSaved
                                ? NutritionTheme.paleSage
                                : NutritionTheme.forestGreen,
                            foregroundColor: allAssignedSaved
                                ? NutritionTheme.forestGreen
                                : Colors.white,
                            elevation: 0,
                            minimumSize: const Size(0, 42),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(11),
                              side: allAssignedSaved
                                  ? const BorderSide(
                                      color: NutritionTheme.sageBorder,
                                    )
                                  : BorderSide.none,
                            ),
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              isSavingGroup
                                  ? 'Saving...'
                                  : allAssignedSaved
                                      ? 'All eaten (${group.items.length})'
                                      : 'Mark all eaten (${group.items.length})',
                              maxLines: 1,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (groupPhoto != null &&
                      (groupPhoto.photoBytes != null ||
                          groupPhoto.photoUrl.isNotEmpty)) ...[
                    const SizedBox(height: 8),
                    _photoThumbnailRow(
                      bytes: groupPhoto.photoBytes,
                      url: groupPhoto.photoUrl,
                      label: groupPhoto.photoName,
                      size: 34,
                    ),
                  ],
                  const SizedBox(height: 10),
                  ...group.items.map(_buildFoodItemCard),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFoodItemCard(_MealEntry entry) {
    final state =
        _currentDateChecks[entry.key] ?? const _FoodCheckState();
    final bool isAssigned = state.status == 'assigned';
    final bool isOther = state.status == 'other';
    final bool isSaving = _savingEntryKeys.contains(entry.key);
    final altCtrl = _controllerFor(entry.key, state.otherFoodName);

    final String? attachedPhotoName = isOther
        ? (state.otherPhotoName.isNotEmpty ? state.otherPhotoName : null)
        : (state.assignedPhotoName.isNotEmpty
            ? state.assignedPhotoName
            : null);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: NutritionTheme.warmIvory,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: state.error != null
              ? NutritionTheme.errorBorder
              : NutritionTheme.cardBorder,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            entry.name,
            style: const TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w800,
              color: NutritionTheme.darkGreenText,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            '${entry.quantity.isNotEmpty ? '${entry.quantity} • ' : ''}${entry.calories} kcal',
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: NutritionTheme.mutedText,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _choiceButton(
                  label: 'Ate assigned food',
                  selected: isAssigned,
                  onTap: isSaving
                      ? null
                      : () => _autosaveAssigned(
                            entry,
                            forceSave: !state.saved,
                          ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _choiceButton(
                  label: 'Ate alternative food',
                  selected: isOther,
                  accentAmber: true,
                  onTap: isSaving
                      ? null
                      : () => _selectAlternativeMode(entry),
                ),
              ),
            ],
          ),
          if (isOther) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: NutritionTheme.warmWhite,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: NutritionTheme.sageBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Text(
                          'Alternative food details',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: NutritionTheme.darkGreenText,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      TextButton(
                        onPressed:
                            isSaving ? null : () => _clearAlternativeEntry(entry),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text(
                          'Clear',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: NutritionTheme.mutedText,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: altCtrl,
                    enabled: !isSaving,
                    onChanged: (val) {
                      final map = _checksByDate.putIfAbsent(_dateKey, () => {});
                      map[entry.key] = (map[entry.key] ?? state).copyWith(
                        status: 'other',
                        editingOther: true,
                        otherFoodName: val,
                        saved: false,
                        clearError: true,
                      );
                    },
                    decoration: InputDecoration(
                      hintText: 'Alternative food name',
                      isDense: true,
                      filled: true,
                      fillColor: NutritionTheme.warmIvory,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide:
                            const BorderSide(color: NutritionTheme.sageBorder),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide:
                            const BorderSide(color: NutritionTheme.sageBorder),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(
                          color: NutritionTheme.forestGreen,
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
                  if (state.otherPhotoBytes != null ||
                      state.photoUrl.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    _photoThumbnailRow(
                      bytes: state.otherPhotoBytes,
                      url: state.photoUrl,
                      label: state.otherPhotoName.isNotEmpty
                          ? state.otherPhotoName
                          : 'Attached photo',
                      size: 40,
                    ),
                  ],
                  const SizedBox(height: 8),
                  ElevatedButton(
                    onPressed:
                        isSaving ? null : () => _saveAlternative(entry),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: NutritionTheme.forestGreen,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      minimumSize: const Size(0, 42),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text(
                      isSaving ? 'Saving...' : 'Save alternative',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (isAssigned &&
              (state.assignedPhotoBytes != null || state.photoUrl.isNotEmpty)) ...[
            const SizedBox(height: 8),
            _photoThumbnailRow(
              bytes: state.assignedPhotoBytes,
              url: state.photoUrl,
              label: state.assignedPhotoName.isNotEmpty
                  ? state.assignedPhotoName
                  : 'Saved meal photo',
              size: 36,
            ),
          ],
          if (state.error != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: NutritionTheme.errorBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: NutritionTheme.errorBorder),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    size: 16,
                    color: NutritionTheme.errorText,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      state.error!,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: NutritionTheme.errorText,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: isSaving
                        ? null
                        : () {
                            if (isOther) {
                              _saveAlternative(entry);
                            } else {
                              _autosaveAssigned(entry, forceSave: true);
                            }
                          },
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text(
                      'Retry',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: NutritionTheme.errorText,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: isSaving ? null : () => _pickFoodPhoto(entry),
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.add_a_photo_outlined,
                          size: 18,
                          color: NutritionTheme.darkGreenText,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            attachedPhotoName ?? 'Add food photo',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: NutritionTheme.darkGreenText,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (isSaving) ...[
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: NutritionTheme.forestGreen,
                  ),
                ),
                const SizedBox(width: 6),
                const Text(
                  'Saving...',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: NutritionTheme.mutedText,
                  ),
                ),
              ] else if (state.saved) ...[
                const Icon(
                  Icons.check_rounded,
                  size: 17,
                  color: NutritionTheme.forestGreen,
                ),
                const SizedBox(width: 4),
                const Text(
                  'Saved',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: NutritionTheme.forestGreen,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _photoThumbnailRow({
    Uint8List? bytes,
    String? url,
    required String label,
    double size = 36,
  }) {
    final fallbackIcon = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: NutritionTheme.paleSage,
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Icon(
        Icons.photo_outlined,
        color: NutritionTheme.forestGreen,
        size: 18,
      ),
    );
    return Row(
      children: [
        if (bytes != null)
          SizedBox(
            width: size,
            height: size,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.memory(
                bytes,
                width: size,
                height: size,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => fallbackIcon,
              ),
            ),
          )
        else if (url != null && url.isNotEmpty)
          SizedBox(
            width: size,
            height: size,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.network(
                url,
                width: size,
                height: size,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => fallbackIcon,
              ),
            ),
          ),
        if (bytes != null || (url != null && url.isNotEmpty))
          const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: NutritionTheme.mutedText,
            ),
          ),
        ),
      ],
    );
  }

  Widget _choiceButton({
    required String label,
    required bool selected,
    bool accentAmber = false,
    VoidCallback? onTap,
  }) {
    final bgColor = selected
        ? (accentAmber ? const Color(0xFFFEF3C7) : NutritionTheme.paleSage)
        : NutritionTheme.warmWhite;
    final borderColor = selected
        ? (accentAmber ? const Color(0xFFF59E0B) : NutritionTheme.forestGreen)
        : NutritionTheme.sageBorder;
    final checkColor =
        accentAmber ? const Color(0xFFB45309) : NutritionTheme.forestGreen;

    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(11),
        child: Container(
          constraints: const BoxConstraints(minHeight: 46),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: borderColor,
              width: selected ? 1.4 : 1.0,
            ),
          ),
          child: Row(
            children: [
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                size: 19,
                color: selected ? checkColor : NutritionTheme.mutedText,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  label,
                  maxLines: 2,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    color: NutritionTheme.darkGreenText,
                    height: 1.15,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlanTracker {
  final String planId;
  final String planName;
  final int scheduleCount;
  final int itemCount;
  final List<_DaySchedule> daySchedules;

  const _PlanTracker({
    required this.planId,
    required this.planName,
    required this.scheduleCount,
    required this.itemCount,
    required this.daySchedules,
  });
}

class _DaySchedule {
  final String dayLabel;
  final List<_MealGroup> groups;

  const _DaySchedule({
    required this.dayLabel,
    required this.groups,
  });
}

class _MealGroup {
  final String groupKey;
  final String planId;
  final String planName;
  final String dayLabel;
  final String mealType;
  final String time;
  final List<_MealEntry> items;
  final int totalCalories;

  const _MealGroup({
    required this.groupKey,
    required this.planId,
    required this.planName,
    required this.dayLabel,
    required this.mealType,
    required this.time,
    required this.items,
    required this.totalCalories,
  });
}

class _MealEntry {
  final String key;
  final String planId;
  final String planName;
  final String mealType;
  final String time;
  final String name;
  final String quantity;
  final int calories;
  final int protein;
  final int carbs;
  final int fat;
  final String link;

  const _MealEntry({
    required this.key,
    required this.planId,
    required this.planName,
    required this.mealType,
    required this.time,
    required this.name,
    required this.quantity,
    required this.calories,
    required this.protein,
    required this.carbs,
    required this.fat,
    required this.link,
  });
}

class _FoodCheckState {
  final String status; // '', 'assigned', 'other'
  final bool saved;
  final bool editingOther;
  final String otherFoodName;
  final XFile? assignedPhotoFile;
  final Uint8List? assignedPhotoBytes;
  final String assignedPhotoName;
  final XFile? otherPhotoFile;
  final Uint8List? otherPhotoBytes;
  final String otherPhotoName;
  final String photoUrl;
  final String? error;

  const _FoodCheckState({
    this.status = '',
    this.saved = false,
    this.editingOther = false,
    this.otherFoodName = '',
    this.assignedPhotoFile,
    this.assignedPhotoBytes,
    this.assignedPhotoName = '',
    this.otherPhotoFile,
    this.otherPhotoBytes,
    this.otherPhotoName = '',
    this.photoUrl = '',
    this.error,
  });

  _FoodCheckState copyWith({
    String? status,
    bool? saved,
    bool? editingOther,
    String? otherFoodName,
    XFile? assignedPhotoFile,
    Uint8List? assignedPhotoBytes,
    bool clearAssignedPhoto = false,
    String? assignedPhotoName,
    XFile? otherPhotoFile,
    Uint8List? otherPhotoBytes,
    bool clearOtherPhoto = false,
    String? otherPhotoName,
    String? photoUrl,
    String? error,
    bool clearError = false,
  }) {
    return _FoodCheckState(
      status: status ?? this.status,
      saved: saved ?? this.saved,
      editingOther: editingOther ?? this.editingOther,
      otherFoodName: otherFoodName ?? this.otherFoodName,
      assignedPhotoFile: clearAssignedPhoto
          ? null
          : (assignedPhotoFile ?? this.assignedPhotoFile),
      assignedPhotoBytes: clearAssignedPhoto
          ? null
          : (assignedPhotoBytes ?? this.assignedPhotoBytes),
      assignedPhotoName: assignedPhotoName ?? this.assignedPhotoName,
      otherPhotoFile:
          clearOtherPhoto ? null : (otherPhotoFile ?? this.otherPhotoFile),
      otherPhotoBytes:
          clearOtherPhoto ? null : (otherPhotoBytes ?? this.otherPhotoBytes),
      otherPhotoName: otherPhotoName ?? this.otherPhotoName,
      photoUrl: photoUrl ?? this.photoUrl,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class _MealGroupPhotoState {
  final XFile? photoFile;
  final Uint8List? photoBytes;
  final String photoName;
  final String photoUrl;

  const _MealGroupPhotoState({
    this.photoFile,
    this.photoBytes,
    this.photoName = '',
    this.photoUrl = '',
  });
}
