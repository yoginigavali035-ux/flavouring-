import 'package:nutraite/core/brand/brand.dart';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/constants/api_constants.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/providers/text_scale_provider.dart';
import '../../core/services/api_service.dart';
import 'member_bottom_nav.dart';
import 'member_navigation.dart';

typedef WaterDataFetcher = Future<Map<String, dynamic>?> Function();
typedef WaterAdder = Future<bool> Function(double glasses);
typedef ActivityDataFetcher = Future<Map<String, dynamic>?> Function();
typedef ActivityAdder = Future<bool> Function(String type, int value);

class WaterTrackerScreen extends StatefulWidget {
  final int initialTab;
  final WaterDataFetcher? onFetchWaterData;
  final WaterAdder? onAddWater;
  final ActivityDataFetcher? onFetchActivityData;
  final ActivityAdder? onAddActivity;
  final DateTime Function()? nowProvider;

  const WaterTrackerScreen({
    super.key,
    this.initialTab = 0,
    this.onFetchWaterData,
    this.onAddWater,
    this.onFetchActivityData,
    this.onAddActivity,
    this.nowProvider,
  });

  @override
  State<WaterTrackerScreen> createState() => _WaterTrackerScreenState();
}

class _WaterTrackerScreenState extends State<WaterTrackerScreen>
    with TickerProviderStateMixin {
  static const double _glassLiters = 0.25;

  // Clinic Theme Palette
  static const Color _forestGreen = Color(BrandHex.primary);
  static const Color _warmIvory = Color(0xFFF7F8F1);
  static const Color _darkGreenText = Color(BrandHex.ink);
  static const Color _mutedText = Color(BrandHex.inkMuted);
  static const Color _cardBorder = Color(BrandHex.tint6);
  static const Color _dividerColor = Color(BrandHex.tint9);

  static const Color _tabContainerBg = Color(BrandHex.tint1);
  static const Color _waterCardStart = Color(BrandHex.tint9);
  static const Color _waterCardEnd = Color(BrandHex.tintFresh);
  static const Color _waterCardBorder = Color(BrandHex.tintStrong);
  static const Color _quickAddBg = Color(BrandHex.tint1);
  static const Color _quickAddBorder = Color(0xFF86CFA0);
  static const Color _turquoise = Color(BrandHex.staffBright);
  static const Color _activityTileBg = Color(0xFFFEEEDB);
  static const Color _activityIconColor = Color(0xFFD97706);

  late int _activeTab;
  bool _isLoading = true;
  bool _isSavingWater = false;
  bool _isSavingActivity = false;
  double _textScaleChoice = 1.0;

  double _totalGlasses = 0.0;
  double _goalGlasses = 0.0;
  List<Map<String, dynamic>> _backendWaterHistory = [];
  int _backendSteps = 0;
  int _backendWorkoutMinutes = 0;

  List<_TimelineEntry> _entries = [];

  final TextEditingController _manualLitersController = TextEditingController();
  String? _customAmountError;

  // Animations
  late AnimationController _floatWaveCtrl;
  late AnimationController _fillCtrl;
  late AnimationController _tiltCtrl;
  late Animation<double> _fillAnim;
  late Animation<double> _tiltAnim;
  double _displayedFill = 0.0;

  bool _reduceMotionActive = false;

  DateTime _now() => widget.nowProvider?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    _activeTab = widget.initialTab.clamp(0, 1);

    _floatWaveCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3000),
    );

    _fillCtrl =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 600),
        )..addListener(() {
          if (mounted) {
            setState(() => _displayedFill = _fillAnim.value);
          }
        });
    _fillAnim = const AlwaysStoppedAnimation<double>(0.0);

    _tiltCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    );
    _tiltAnim = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 0.0,
          end: -0.065,
        ).chain(CurveTween(curve: Curves.easeOut)),
        weight: 35,
      ),
      TweenSequenceItem(
        tween: Tween<double>(
          begin: -0.065,
          end: 0.03,
        ).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 35,
      ),
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 0.03,
          end: 0.0,
        ).chain(CurveTween(curve: Curves.easeOut)),
        weight: 30,
      ),
    ]).animate(_tiltCtrl);

    _loadTextScaleChoice();
    _loadAllData();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimationState();
  }

  void _syncAnimationState() {
    final bool disableAnim = MediaQuery.disableAnimationsOf(context);
    _reduceMotionActive = disableAnim;
    final bool shouldAnimateWave = _activeTab == 0 && !disableAnim;
    if (shouldAnimateWave) {
      if (!_floatWaveCtrl.isAnimating) {
        _floatWaveCtrl.repeat();
      }
    } else {
      if (_floatWaveCtrl.isAnimating) {
        _floatWaveCtrl.stop();
      }
    }
  }

  @override
  void dispose() {
    _floatWaveCtrl.dispose();
    _fillCtrl.dispose();
    _tiltCtrl.dispose();
    _manualLitersController.dispose();
    super.dispose();
  }

  Future<void> _loadTextScaleChoice() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final val = prefs.getDouble('nutra_member_text_scale') ?? 1.0;
      if (mounted) {
        setState(() => _textScaleChoice = val);
      }
    } catch (_) {}
  }

  String _userStorageKey() {
    try {
      final user = context.read<AuthProvider>().nutraUser;
      final raw = user?['id'] ?? user?['_id'] ?? user?['email'];
      if (raw != null && raw.toString().trim().isNotEmpty) {
        return 'nutra_hydration_activity_entries_${raw.toString().trim()}';
      }
    } catch (_) {}
    return 'nutra_hydration_activity_entries_default';
  }

  Future<List<_TimelineEntry>> _readStoredEntries() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_userStorageKey());
      if (raw == null || raw.isEmpty) return [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return decoded
          .whereType<Map>()
          .map((m) => _TimelineEntry.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _writeStoredEntries(List<_TimelineEntry> entries) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode(entries.map((e) => e.toJson()).toList());
      await prefs.setString(_userStorageKey(), encoded);
    } catch (_) {}
  }

  Future<void> _loadAllData() async {
    if (mounted) {
      setState(() => _isLoading = true);
    }

    Map<String, dynamic>? waterPayload;
    Map<String, dynamic>? activityPayload;

    try {
      if (widget.onFetchWaterData != null) {
        waterPayload = await widget.onFetchWaterData!();
      } else {
        final res = await ApiService.get(ApiConstants.nutraMemberWater);
        if (res.data['success'] == true && res.data['data'] is Map) {
          waterPayload = Map<String, dynamic>.from(res.data['data'] as Map);
        }
      }
    } catch (_) {}

    try {
      if (widget.onFetchActivityData != null) {
        activityPayload = await widget.onFetchActivityData!();
      } else {
        final res = await ApiService.get(ApiConstants.nutraMemberActivity);
        if (res.data['success'] == true && res.data['data'] is Map) {
          activityPayload = Map<String, dynamic>.from(res.data['data'] as Map);
        }
      }
    } catch (_) {}

    final storedEntries = await _readStoredEntries();

    if (!mounted) return;

    if (waterPayload != null) {
      final num? rawTotalLiters = waterPayload['totalLiters'] as num?;
      final num? rawTotalGlasses = waterPayload['totalGlasses'] as num?;
      final num? rawTargetLiters = waterPayload['targetLiters'] as num?;
      final num? rawGoal = waterPayload['goal'] as num?;

      _totalGlasses = rawTotalLiters != null
          ? rawTotalLiters.toDouble() / _glassLiters
          : (rawTotalGlasses?.toDouble() ?? 0.0);

      _goalGlasses = rawTargetLiters != null
          ? rawTargetLiters.toDouble() / _glassLiters
          : (rawGoal?.toDouble() ?? 0.0);

      final hist = waterPayload['history'];
      if (hist is List) {
        _backendWaterHistory = hist
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      } else {
        _backendWaterHistory = [];
      }
    }

    if (activityPayload != null) {
      _backendSteps = (activityPayload['steps'] as num?)?.toInt() ?? 0;
      _backendWorkoutMinutes =
          (activityPayload['workoutDuration'] as num?)?.toInt() ?? 0;
    }

    _entries = _mergeTimelineEntries(storedEntries);
    _setFillImmediate(_targetFillFraction);

    setState(() => _isLoading = false);
  }

  List<_TimelineEntry> _mergeTimelineEntries(List<_TimelineEntry> local) {
    final result = List<_TimelineEntry>.from(local);
    final now = _now();
    final todayDate = DateTime(now.year, now.month, now.day);

    // Check if local entries already represent each day's backend water history
    for (final h in _backendWaterHistory) {
      final rawDate = h['date']?.toString();
      final glasses = (h['glasses'] as num?)?.toDouble() ?? 0.0;
      if (rawDate == null || glasses <= 0) continue;
      final parsed = DateTime.tryParse(rawDate)?.toLocal();
      if (parsed == null) continue;
      final day = DateTime(parsed.year, parsed.month, parsed.day);
      final localWaterLitersForDay = result
          .where(
            (e) =>
                e.kind == _EntryKind.water &&
                e.timestamp.year == day.year &&
                e.timestamp.month == day.month &&
                e.timestamp.day == day.day,
          )
          .fold<double>(0.0, (sum, e) => sum + (e.liters ?? 0.0));

      final backendLiters = glasses * _glassLiters;
      final missingLiters = backendLiters - localWaterLitersForDay;
      if (missingLiters > 0.01 && day != todayDate) {
        result.add(
          _TimelineEntry(
            id: 'hist_water_${day.toIso8601String()}',
            kind: _EntryKind.water,
            title: 'Water',
            timestamp: parsed,
            liters: missingLiters,
            hasExplicitTime: parsed.hour != 0 || parsed.minute != 0,
          ),
        );
      }
    }

    // Account for backend today activity if no local activity entries exist today
    final hasLocalWorkoutToday = result.any(
      (e) =>
          e.kind == _EntryKind.activity &&
          e.durationMinutes != null &&
          e.timestamp.year == todayDate.year &&
          e.timestamp.month == todayDate.month &&
          e.timestamp.day == todayDate.day,
    );

    if (!hasLocalWorkoutToday && _backendWorkoutMinutes > 0) {
      result.add(
        _TimelineEntry(
          id: 'today_workout_${todayDate.toIso8601String()}',
          kind: _EntryKind.activity,
          title: 'Workout',
          timestamp: now,
          durationMinutes: _backendWorkoutMinutes,
          hasExplicitTime: false,
        ),
      );
    }

    final hasLocalStepsToday = result.any(
      (e) =>
          e.kind == _EntryKind.activity &&
          e.steps != null &&
          e.timestamp.year == todayDate.year &&
          e.timestamp.month == todayDate.month &&
          e.timestamp.day == todayDate.day,
    );

    if (!hasLocalStepsToday && _backendSteps > 0) {
      result.add(
        _TimelineEntry(
          id: 'today_steps_${todayDate.toIso8601String()}',
          kind: _EntryKind.activity,
          title: 'Walking',
          timestamp: now,
          steps: _backendSteps,
          hasExplicitTime: false,
        ),
      );
    }

    result.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return result;
  }

  double get _consumedLiters => _totalGlasses * _glassLiters;
  double get _targetLiters => _goalGlasses * _glassLiters;
  bool get _hasTarget => _targetLiters > 0;
  double get _targetFillFraction =>
      _hasTarget ? (_consumedLiters / _targetLiters).clamp(0.0, 1.0) : 0.0;

  void _setFillImmediate(double target) {
    _fillCtrl.stop();
    _displayedFill = target;
    _fillAnim = AlwaysStoppedAnimation<double>(target);
  }

  void _animateFillAndTilt(double oldFill, double newFill) {
    if (_reduceMotionActive) {
      _setFillImmediate(newFill);
      return;
    }

    _fillCtrl.stop();
    _fillAnim = Tween<double>(
      begin: oldFill,
      end: newFill,
    ).chain(CurveTween(curve: Curves.easeOutCubic)).animate(_fillCtrl);
    _fillCtrl.forward(from: 0.0);

    _tiltCtrl.forward(from: 0.0);
  }

  Future<void> _addWaterLiters(double liters) async {
    if (_isSavingWater || liters <= 0) return;

    final glasses = liters / _glassLiters;
    final double oldFill = _displayedFill;

    setState(() {
      _isSavingWater = true;
      _customAmountError = null;
    });

    try {
      bool success = false;
      if (widget.onAddWater != null) {
        success = await widget.onAddWater!(glasses);
      } else {
        final res = await ApiService.post(
          ApiConstants.nutraMemberWaterAdd,
          data: {'glasses': glasses},
        );
        success = res.data['success'] == true;
      }

      if (!mounted) return;

      if (success) {
        final entry = _TimelineEntry(
          id: 'water_${_now().microsecondsSinceEpoch}',
          kind: _EntryKind.water,
          title: 'Water',
          timestamp: _now(),
          liters: liters,
          hasExplicitTime: true,
        );

        final stored = await _readStoredEntries();
        stored.insert(0, entry);
        await _writeStoredEntries(stored);

        if (!mounted) return;
        setState(() {
          _totalGlasses += glasses;
          _entries = _mergeTimelineEntries(stored);
        });

        _animateFillAndTilt(oldFill, _targetFillFraction);

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Added ${_formatVolumeLabel(liters)} of water!'),
            backgroundColor: _forestGreen,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to log water'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Failed to log water'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSavingWater = false);
      }
    }
  }

  void _handleCustomAdd() {
    if (_isSavingWater) return;
    final raw = _manualLitersController.text.trim();
    final liters = double.tryParse(raw);
    if (liters == null || !liters.isFinite || liters <= 0) {
      setState(() {
        _customAmountError = 'Enter a positive amount in litres (e.g. 0.30).';
      });
      return;
    }
    _manualLitersController.clear();
    _addWaterLiters(liters);
  }

  Future<void> _submitActivity({
    required String type,
    required int value,
    required String title,
  }) async {
    if (_isSavingActivity || value <= 0) return;

    setState(() => _isSavingActivity = true);
    try {
      bool success = false;
      if (widget.onAddActivity != null) {
        success = await widget.onAddActivity!(type, value);
      } else {
        final res = await ApiService.post(
          ApiConstants.nutraMemberActivity,
          data: {'type': type, 'value': value},
        );
        success = res.data['success'] == true;
      }

      if (!mounted) return;
      if (success) {
        final entry = _TimelineEntry(
          id: 'act_${_now().microsecondsSinceEpoch}',
          kind: _EntryKind.activity,
          title: title,
          timestamp: _now(),
          durationMinutes: type == 'workout' ? value : null,
          steps: type == 'steps' ? value : null,
          hasExplicitTime: true,
        );

        final stored = await _readStoredEntries();
        stored.insert(0, entry);
        await _writeStoredEntries(stored);

        if (!mounted) return;
        setState(() {
          if (type == 'workout') _backendWorkoutMinutes = value;
          if (type == 'steps') _backendSteps = value;
          _entries = _mergeTimelineEntries(stored);
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Logged $title!'),
            backgroundColor: _forestGreen,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to log activity'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Failed to log activity'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSavingActivity = false);
      }
    }
  }

  void _showLogActivitySheet() {
    final workoutCtrl = TextEditingController();
    final stepsCtrl = TextEditingController();
    final labelCtrl = TextEditingController(text: 'Walking');
    String selectedType = 'workout';
    String? errorText;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              padding: EdgeInsets.fromLTRB(
                20,
                20,
                20,
                24 + MediaQuery.viewInsetsOf(ctx).bottom,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Log Activity',
                            style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                              color: _darkGreenText,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.close_rounded,
                            color: _mutedText,
                          ),
                          onPressed: () => Navigator.pop(sheetCtx),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _sheetTypeChip(
                            label: 'Workout / Mins',
                            selected: selectedType == 'workout',
                            onTap: () => setSheetState(() {
                              selectedType = 'workout';
                              errorText = null;
                            }),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _sheetTypeChip(
                            label: 'Steps',
                            selected: selectedType == 'steps',
                            onTap: () => setSheetState(() {
                              selectedType = 'steps';
                              errorText = null;
                            }),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (selectedType == 'workout') ...[
                      const Text(
                        'Activity name',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: _darkGreenText,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: labelCtrl,
                        decoration: _sheetInputDecoration(
                          'e.g. Walking, Stretching',
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Duration (minutes)',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: _darkGreenText,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: workoutCtrl,
                        keyboardType: TextInputType.number,
                        decoration: _sheetInputDecoration('e.g. 20'),
                      ),
                    ] else ...[
                      const Text(
                        'Steps count',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: _darkGreenText,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: stepsCtrl,
                        keyboardType: TextInputType.number,
                        decoration: _sheetInputDecoration('e.g. 5000'),
                      ),
                    ],
                    if (errorText != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        errorText!,
                        style: const TextStyle(
                          color: Color(0xFFDC2626),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    SizedBox(
                      height: 50,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _forestGreen,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          elevation: 0,
                        ),
                        onPressed: _isSavingActivity
                            ? null
                            : () {
                                if (selectedType == 'workout') {
                                  final mins = int.tryParse(
                                    workoutCtrl.text.trim(),
                                  );
                                  if (mins == null || mins <= 0) {
                                    setSheetState(() {
                                      errorText =
                                          'Enter a positive duration in minutes.';
                                    });
                                    return;
                                  }
                                  final title = labelCtrl.text.trim().isNotEmpty
                                      ? labelCtrl.text.trim()
                                      : 'Workout';
                                  Navigator.pop(sheetCtx);
                                  _submitActivity(
                                    type: 'workout',
                                    value: mins,
                                    title: title,
                                  );
                                } else {
                                  final steps = int.tryParse(
                                    stepsCtrl.text.trim(),
                                  );
                                  if (steps == null || steps <= 0) {
                                    setSheetState(() {
                                      errorText =
                                          'Enter a positive step count.';
                                    });
                                    return;
                                  }
                                  Navigator.pop(sheetCtx);
                                  _submitActivity(
                                    type: 'steps',
                                    value: steps,
                                    title: 'Walking',
                                  );
                                }
                              },
                        child: const Text(
                          'Save Activity',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _sheetTypeChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? _forestGreen : _quickAddBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: selected ? _forestGreen : _quickAddBorder),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : _darkGreenText,
            fontWeight: FontWeight.w700,
            fontSize: 13.5,
          ),
        ),
      ),
    );
  }

  InputDecoration _sheetInputDecoration(String hint) => InputDecoration(
    hintText: hint,
    filled: true,
    fillColor: _warmIvory,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: _cardBorder),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: _cardBorder),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: _forestGreen, width: 1.5),
    ),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
  );

  // ── Formatting Helpers ──────────────────────────────────────────────────

  String _formatLiters(double liters) {
    final rounded = (liters * 1000).round() / 1000.0;
    if (rounded <= 0) return '0.0';
    if ((rounded * 10).roundToDouble() == rounded * 10) {
      return rounded.toStringAsFixed(1);
    }
    if ((rounded * 100).roundToDouble() == rounded * 100) {
      return rounded.toStringAsFixed(2);
    }
    return rounded.toStringAsFixed(2);
  }

  String _formatVolumeLabel(double liters) {
    if (liters < 1.0) {
      return '${(liters * 1000).round()} mL';
    }
    return '${_formatLiters(liters)} L';
  }

  // ── Build ───────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final bool globalActive = GlobalTextScaleScope.isActive(context);
    final phoneScale = MediaQuery.textScalerOf(context).scale(1.0);
    final effectiveScale = globalActive
        ? phoneScale
        : phoneScale * _textScaleChoice;

    return MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(effectiveScale)),
      child: Scaffold(
        backgroundColor: _warmIvory,
        drawer: const NutraMemberDrawer(currentRoute: 'Hydration'),
        bottomNavigationBar: const MemberBottomNav(activeIndex: 0),
        appBar: AppBar(
          backgroundColor: _forestGreen,
          foregroundColor: Colors.white,
          elevation: 0,
          toolbarHeight: 62,
          leading: Builder(
            builder: (ctx) => IconButton(
              icon: const Icon(
                Icons.menu_rounded,
                color: Colors.white,
                size: 26,
              ),
              tooltip: 'Menu',
              onPressed: () => Scaffold.of(ctx).openDrawer(),
            ),
          ),
          title: const Text(
            'Hydration & Activity',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 20,
              letterSpacing: -0.3,
            ),
          ),
        ),
        body: _isLoading
            ? const Center(
                child: CircularProgressIndicator(color: _forestGreen),
              )
            : RefreshIndicator(
                color: _forestGreen,
                backgroundColor: Colors.white,
                onRefresh: _loadAllData,
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 36),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildSegmentedTabs(),
                      const SizedBox(height: 16),
                      if (_activeTab == 0)
                        _buildWaterTrackerTab(effectiveScale)
                      else
                        _buildActivityLogTab(effectiveScale),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildSegmentedTabs() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: _tabContainerBg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(
            child: _tabPill(
              title: 'Water Tracker',
              selected: _activeTab == 0,
              onTap: () {
                if (_activeTab != 0) {
                  setState(() => _activeTab = 0);
                  _syncAnimationState();
                }
              },
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _tabPill(
              title: 'Activity Log',
              selected: _activeTab == 1,
              onTap: () {
                if (_activeTab != 1) {
                  setState(() => _activeTab = 1);
                  _syncAnimationState();
                }
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _tabPill({
    required String title,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(11),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            decoration: BoxDecoration(
              color: selected ? _forestGreen : Colors.transparent,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: selected ? Colors.white : _darkGreenText,
                fontWeight: FontWeight.w700,
                fontSize: 15,
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ── Tab 1: Water Tracker ────────────────────────────────────────────────

  Widget _buildWaterTrackerTab(double effectiveScale) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildTodaysWaterCard(),
        const SizedBox(height: 20),
        const Text(
          'Quick Add',
          style: TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w800,
            color: _darkGreenText,
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 12),
        _buildQuickAddGrid(effectiveScale),
        const SizedBox(height: 18),
        _buildCustomAmountCard(),
      ],
    );
  }

  Widget _buildTodaysWaterCard() {
    final consumed = _consumedLiters;
    final target = _targetLiters;
    final hasTarget = _hasTarget;
    final double rawPercent = hasTarget ? (consumed / target) * 100 : 0.0;
    final int displayPct = rawPercent.round();
    final double remaining = hasTarget ? math.max(0.0, target - consumed) : 0.0;
    final bool goalMet = hasTarget && consumed >= target;

    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [_waterCardStart, _waterCardEnd],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _waterCardBorder, width: 1.3),
        boxShadow: [
          BoxShadow(
            color: _forestGreen.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "Today's Water",
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: _darkGreenText,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${_formatLiters(consumed)} L',
                      style: const TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.w900,
                        color: _darkGreenText,
                        letterSpacing: -0.8,
                        height: 1.08,
                      ),
                    ),
                    const SizedBox(height: 6),
                    if (hasTarget) ...[
                      RichText(
                        text: TextSpan(
                          style: const TextStyle(
                            fontSize: 14,
                            color: _darkGreenText,
                          ),
                          children: [
                            const TextSpan(text: 'Daily target '),
                            TextSpan(
                              text: '${_formatLiters(target)} L',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'Set by trainer',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: _mutedText,
                        ),
                      ),
                    ] else ...[
                      const Text(
                        'Target not set',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: _mutedText,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              // Isolated animated glass container so float/wave/tilt never shift layout
              TickerMode(
                enabled: _activeTab == 0 && !_reduceMotionActive,
                child: RepaintBoundary(
                  child: SizedBox(
                    width: 96,
                    height: 118,
                    child: _AnimatedWaterGlass(
                      fillFraction: _displayedFill,
                      floatWaveListenable: _floatWaveCtrl,
                      tiltAnimation: _tiltAnim,
                      reduceMotion: _reduceMotionActive,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              height: 9,
              child: LinearProgressIndicator(
                value: _targetFillFraction,
                backgroundColor: const Color(BrandHex.tint8),
                valueColor: const AlwaysStoppedAnimation<Color>(_turquoise),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  hasTarget ? '$displayPct% of goal' : 'Target not set',
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: _darkGreenText,
                  ),
                ),
              ),
              if (hasTarget)
                Flexible(
                  child: Text(
                    goalMet
                        ? 'Goal reached!'
                        : '${_formatLiters(remaining)} L to go',
                    textAlign: TextAlign.end,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: _darkGreenText,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuickAddGrid(double effectiveScale) {
    final bool singleCol = effectiveScale >= 1.45;
    final buttons = [
      _quickAddButton(label: '+ 250 mL', liters: 0.25, iconFill: 0.28),
      _quickAddButton(label: '+ 500 mL', liters: 0.50, iconFill: 0.52),
      _quickAddButton(label: '+ 750 mL', liters: 0.75, iconFill: 0.74),
      _quickAddButton(label: '+ 1 L', liters: 1.0, iconFill: 0.92),
    ];

    if (singleCol) {
      return Column(
        children: [
          for (int i = 0; i < buttons.length; i++) ...[
            buttons[i],
            if (i < buttons.length - 1) const SizedBox(height: 10),
          ],
        ],
      );
    }

    return Column(
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: buttons[0]),
              const SizedBox(width: 12),
              Expanded(child: buttons[1]),
            ],
          ),
        ),
        const SizedBox(height: 10),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: buttons[2]),
              const SizedBox(width: 12),
              Expanded(child: buttons[3]),
            ],
          ),
        ),
      ],
    );
  }

  Widget _quickAddButton({
    required String label,
    required double liters,
    required double iconFill,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _isSavingWater ? null : () => _addWaterLiters(liters),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          constraints: const BoxConstraints(minHeight: 54),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: _quickAddBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _quickAddBorder, width: 1.2),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                width: 22,
                height: 26,
                child: CustomPaint(
                  painter: _MiniGlassIconPainter(fillFraction: iconFill),
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: _darkGreenText,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCustomAmountCard() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _cardBorder, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Custom Amount',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: _darkGreenText,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Amount in litres',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
              color: _mutedText,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: _warmIvory,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: _customAmountError != null
                    ? const Color(0xFFDC2626)
                    : const Color(0xFFB5C8B9),
                width: 1.2,
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _manualLitersController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (_) {
                      if (_customAmountError != null) {
                        setState(() => _customAmountError = null);
                      }
                    },
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: _darkGreenText,
                    ),
                    decoration: const InputDecoration(
                      hintText: 'e.g. 0.30',
                      hintStyle: TextStyle(
                        color: Color(0xFF8AA092),
                        fontWeight: FontWeight.w500,
                      ),
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 14,
                      ),
                    ),
                  ),
                ),
                Container(width: 1, height: 28, color: const Color(BrandHex.tint8)),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    'L',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: _darkGreenText,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_customAmountError != null) ...[
            const SizedBox(height: 6),
            Text(
              _customAmountError!,
              style: const TextStyle(
                color: Color(0xFFDC2626),
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton.icon(
              onPressed: _isSavingWater ? null : _handleCustomAdd,
              icon: _isSavingWater
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.add_rounded, size: 22),
              label: Text(
                _isSavingWater ? 'Saving...' : 'Add Water',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: _forestGreen,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                elevation: 0,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Tab 2: Activity Log ─────────────────────────────────────────────────

  Widget _buildActivityLogTab(double effectiveScale) {
    final grouped = _groupEntriesByDay(_entries);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (grouped.isEmpty)
          _buildEmptyActivityCard()
        else ...[
          for (int gIdx = 0; gIdx < grouped.length; gIdx++) ...[
            _buildDayGroup(grouped[gIdx]),
            if (gIdx < grouped.length - 1) const SizedBox(height: 18),
          ],
        ],
        const SizedBox(height: 20),
        SizedBox(
          width: double.infinity,
          height: 52,
          child: ElevatedButton.icon(
            onPressed: _isSavingActivity ? null : _showLogActivitySheet,
            icon: _isSavingActivity
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.add_rounded, size: 22),
            label: Text(
              _isSavingActivity ? 'Saving...' : 'Log Activity',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: _forestGreen,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              elevation: 0,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyActivityCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _cardBorder, width: 1.2),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: _quickAddBg,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Icon(
              Icons.history_toggle_off_rounded,
              color: _forestGreen,
              size: 30,
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'No hydration or activity entries yet',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: _darkGreenText,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Log water on the Water Tracker tab or tap Log Activity below to build your daily timeline.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: _mutedText, height: 1.35),
          ),
        ],
      ),
    );
  }

  List<_DayGroup> _groupEntriesByDay(List<_TimelineEntry> entries) {
    final now = _now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));

    final map = <DateTime, List<_TimelineEntry>>{};
    for (final e in entries) {
      final d = DateTime(e.timestamp.year, e.timestamp.month, e.timestamp.day);
      map.putIfAbsent(d, () => []).add(e);
    }

    final sortedDays = map.keys.toList()..sort((a, b) => b.compareTo(a));

    return sortedDays.map((day) {
      final dayEntries = map[day]!
        ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
      String heading;
      if (day == today) {
        heading = 'Today';
      } else if (day == yesterday) {
        heading = 'Yesterday';
      } else {
        heading = DateFormat('EEEE').format(day);
      }
      final dateStr = DateFormat('d MMM').format(day);
      return _DayGroup(heading: heading, dateStr: dateStr, entries: dayEntries);
    }).toList();
  }

  Widget _buildDayGroup(_DayGroup group) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  group.heading,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: _darkGreenText,
                    letterSpacing: -0.3,
                  ),
                ),
              ),
              Text(
                group.dateStr,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: _mutedText,
                ),
              ),
            ],
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _cardBorder, width: 1.2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Column(
            children: [
              for (int i = 0; i < group.entries.length; i++) ...[
                _buildEntryRow(group.entries[i]),
                if (i < group.entries.length - 1)
                  const Divider(height: 1, thickness: 1, color: _dividerColor),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildEntryRow(_TimelineEntry entry) {
    final bool isWater = entry.kind == _EntryKind.water;
    final String timeLabel = entry.hasExplicitTime
        ? DateFormat('h:mm a').format(entry.timestamp)
        : 'Daily log';

    String valueLabel;
    if (isWater) {
      valueLabel = _formatVolumeLabel(entry.liters ?? 0.0);
    } else if (entry.durationMinutes != null) {
      valueLabel = '${entry.durationMinutes} min';
    } else if (entry.steps != null) {
      valueLabel = '${NumberFormat('#,###').format(entry.steps)} steps';
    } else {
      valueLabel = 'Logged';
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: isWater ? const Color(BrandHex.tint9) : _activityTileBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              isWater
                  ? Icons.water_drop_outlined
                  : Icons.directions_run_rounded,
              color: isWater ? const Color(BrandHex.staff) : _activityIconColor,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: _darkGreenText,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  timeLabel,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: _mutedText,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            valueLabel,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: _darkGreenText,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  Animated Transparent Glass with Clip-Path Liquid & Turquoise Wave
// ─────────────────────────────────────────────────────────────────────────────

class _AnimatedWaterGlass extends StatelessWidget {
  final double fillFraction;
  final Animation<double> floatWaveListenable;
  final Animation<double> tiltAnimation;
  final bool reduceMotion;

  const _AnimatedWaterGlass({
    required this.fillFraction,
    required this.floatWaveListenable,
    required this.tiltAnimation,
    required this.reduceMotion,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Water glass level ${(fillFraction * 100).round()} percent',
      value: fillFraction.toStringAsFixed(3),
      child: AnimatedBuilder(
        animation: Listenable.merge([floatWaveListenable, tiltAnimation]),
        builder: (context, _) {
          final double phase = reduceMotion ? 0.0 : floatWaveListenable.value;
          final double floatY = reduceMotion
              ? 0.0
              : math.sin(phase * 2 * math.pi) * 2.0;
          final double tiltAngle = reduceMotion ? 0.0 : tiltAnimation.value;

          return Transform.translate(
            offset: Offset(0, floatY),
            child: Transform.rotate(
              angle: tiltAngle,
              alignment: Alignment.center,
              child: CustomPaint(
                size: const Size(96, 118),
                painter: _WaterGlassPainter(
                  fillFraction: fillFraction,
                  wavePhase: phase,
                  reduceMotion: reduceMotion,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _WaterGlassPainter extends CustomPainter {
  final double fillFraction;
  final double wavePhase;
  final bool reduceMotion;

  _WaterGlassPainter({
    required this.fillFraction,
    required this.wavePhase,
    required this.reduceMotion,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final topLeftX = w * 0.14;
    final topRightX = w * 0.86;
    final topY = h * 0.14;

    final bottomLeftX = w * 0.23;
    final bottomRightX = w * 0.77;
    final bottomY = h * 0.88;
    final baseBottomY = h * 0.93;

    // Outer glass silhouette
    final outerPath = Path()
      ..moveTo(topLeftX, topY)
      ..lineTo(bottomLeftX, bottomY)
      ..quadraticBezierTo(w * 0.50, h * 0.97, bottomRightX, bottomY)
      ..lineTo(topRightX, topY)
      ..close();

    // Inner liquid clip cavity (slightly inset from outer glass wall & above thick base)
    final innerLeftTop = topLeftX + 3.5;
    final innerRightTop = topRightX - 3.5;
    final innerLeftBottom = bottomLeftX + 3.0;
    final innerRightBottom = bottomRightX - 3.0;
    final innerTopY = topY + 4.0;
    final innerBottomY = bottomY - 4.0;

    final innerClipPath = Path()
      ..moveTo(innerLeftTop, innerTopY)
      ..lineTo(innerLeftBottom, innerBottomY)
      ..quadraticBezierTo(
        w * 0.50,
        baseBottomY - 3.0,
        innerRightBottom,
        innerBottomY,
      )
      ..lineTo(innerRightTop, innerTopY)
      ..close();

    // Subtle frosted translucent glass interior background
    final glassFillPaint = Paint()
      ..shader =
          LinearGradient(
            colors: [
              Colors.white.withValues(alpha: 0.45),
              Colors.white.withValues(alpha: 0.18),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ).createShader(
            Rect.fromLTWH(topLeftX, topY, topRightX - topLeftX, bottomY - topY),
          );
    canvas.drawPath(outerPath, glassFillPaint);

    // Draw clipped liquid when fillFraction > 0
    final clampedFill = fillFraction.clamp(0.0, 1.0);
    if (clampedFill > 0.001) {
      canvas.save();
      canvas.clipPath(innerClipPath);

      final liquidTopY =
          innerBottomY - (innerBottomY - innerTopY) * clampedFill;
      final waveAmp = reduceMotion ? 0.0 : (clampedFill >= 0.98 ? 1.8 : 3.2);

      // Back wave (lighter turquoise)
      final backWave = Path();
      backWave.moveTo(0, liquidTopY);
      for (double x = 0; x <= w; x += 2) {
        final dy =
            waveAmp *
            math.sin((x / w) * 2.2 * math.pi - wavePhase * 2 * math.pi + 1.1);
        backWave.lineTo(x, liquidTopY + dy - 1.0);
      }
      backWave.lineTo(w, h);
      backWave.lineTo(0, h);
      backWave.close();

      canvas.drawPath(
        backWave,
        Paint()..color = const Color(0xFF5EEAD4).withValues(alpha: 0.65),
      );

      // Front liquid body (rich translucent turquoise gradient)
      final frontWave = Path();
      frontWave.moveTo(0, liquidTopY);
      for (double x = 0; x <= w; x += 2) {
        final dy =
            waveAmp *
            math.sin((x / w) * 2.0 * math.pi + wavePhase * 2 * math.pi);
        frontWave.lineTo(x, liquidTopY + dy);
      }
      frontWave.lineTo(w, h);
      frontWave.lineTo(0, h);
      frontWave.close();

      final waterShader = const LinearGradient(
        colors: [Color(0xFF2DD4BF), Color(BrandHex.staff)],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      ).createShader(Rect.fromLTWH(0, liquidTopY, w, h - liquidTopY));

      canvas.drawPath(frontWave, Paint()..shader = waterShader);

      // Soft meniscus highlight on wave crest
      final crestPath = Path();
      for (double x = 0; x <= w; x += 2) {
        final dy =
            waveAmp *
            math.sin((x / w) * 2.0 * math.pi + wavePhase * 2 * math.pi);
        if (x == 0) {
          crestPath.moveTo(x, liquidTopY + dy);
        } else {
          crestPath.lineTo(x, liquidTopY + dy);
        }
      }
      canvas.drawPath(
        crestPath,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );

      canvas.restore();
    }

    // Thick clear glass bottom rim
    final baseRimPaint = Paint()
      ..color = const Color(0xFF94A3B8).withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4;
    final baseArc = Path()
      ..moveTo(bottomLeftX + 1, bottomY - 2)
      ..quadraticBezierTo(w * 0.50, h * 0.945, bottomRightX - 1, bottomY - 2);
    canvas.drawPath(baseArc, baseRimPaint);

    // Specular vertical glass highlight on left side
    final highlightPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.65)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(topLeftX + 7, topY + 12),
      Offset(bottomLeftX + 6, bottomY - 12),
      highlightPaint,
    );

    // Outer glass wall strokes
    final wallPaint = Paint()
      ..color = const Color(0xFF64748B).withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(outerPath, wallPaint);

    // Top elliptical rim
    final rimRect = Rect.fromLTRB(topLeftX, topY - 6, topRightX, topY + 6);
    canvas.drawOval(
      rimRect,
      Paint()..color = Colors.white.withValues(alpha: 0.35),
    );
    canvas.drawOval(
      rimRect,
      Paint()
        ..color = const Color(0xFF64748B).withValues(alpha: 0.65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(covariant _WaterGlassPainter oldDelegate) {
    return oldDelegate.fillFraction != fillFraction ||
        oldDelegate.wavePhase != wavePhase ||
        oldDelegate.reduceMotion != reduceMotion;
  }
}

/// Mini glass icon used inside Quick Add buttons (+250 mL, +500 mL, +750 mL, +1 L)
class _MiniGlassIconPainter extends CustomPainter {
  final double fillFraction;

  _MiniGlassIconPainter({required this.fillFraction});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final glassPath = Path()
      ..moveTo(w * 0.12, h * 0.12)
      ..lineTo(w * 0.24, h * 0.90)
      ..lineTo(w * 0.76, h * 0.90)
      ..lineTo(w * 0.88, h * 0.12)
      ..close();

    canvas.save();
    canvas.clipPath(glassPath);

    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()..color = Colors.white.withValues(alpha: 0.75),
    );

    final topY = h * 0.90 - (h * 0.72) * fillFraction.clamp(0.0, 1.0);
    canvas.drawRect(
      Rect.fromLTRB(0, topY, w, h),
      Paint()..color = const Color(BrandHex.staffBright),
    );

    canvas.restore();

    canvas.drawPath(
      glassPath,
      Paint()
        ..color = const Color(BrandHex.primary)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _MiniGlassIconPainter oldDelegate) =>
      oldDelegate.fillFraction != fillFraction;
}

// ─────────────────────────────────────────────────────────────────────────────
//  Timeline Data Models
// ─────────────────────────────────────────────────────────────────────────────

enum _EntryKind { water, activity }

class _TimelineEntry {
  final String id;
  final _EntryKind kind;
  final String title;
  final DateTime timestamp;
  final double? liters;
  final int? durationMinutes;
  final int? steps;
  final bool hasExplicitTime;

  const _TimelineEntry({
    required this.id,
    required this.kind,
    required this.title,
    required this.timestamp,
    this.liters,
    this.durationMinutes,
    this.steps,
    this.hasExplicitTime = true,
  });

  factory _TimelineEntry.fromJson(Map<String, dynamic> json) {
    return _TimelineEntry(
      id: json['id']?.toString() ?? '',
      kind: json['kind'] == 'activity' ? _EntryKind.activity : _EntryKind.water,
      title: json['title']?.toString() ?? 'Entry',
      timestamp:
          DateTime.tryParse(json['timestamp']?.toString() ?? '')?.toLocal() ??
          DateTime.now(),
      liters: (json['liters'] as num?)?.toDouble(),
      durationMinutes: (json['durationMinutes'] as num?)?.toInt(),
      steps: (json['steps'] as num?)?.toInt(),
      hasExplicitTime: json['hasExplicitTime'] != false,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'kind': kind == _EntryKind.activity ? 'activity' : 'water',
    'title': title,
    'timestamp': timestamp.toIso8601String(),
    'liters': liters,
    'durationMinutes': durationMinutes,
    'steps': steps,
    'hasExplicitTime': hasExplicitTime,
  };
}

class _DayGroup {
  final String heading;
  final String dateStr;
  final List<_TimelineEntry> entries;

  const _DayGroup({
    required this.heading,
    required this.dateStr,
    required this.entries,
  });
}
