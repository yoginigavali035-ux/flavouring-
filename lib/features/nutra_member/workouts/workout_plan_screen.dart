import 'package:nutraite/core/brand/brand.dart';
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/api_constants.dart';
import '../../../core/providers/auth_provider.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/org_features_service.dart';
import '../member_bottom_nav.dart';
import '../member_navigation.dart';
import 'exercise_media.dart';

typedef ActiveWorkoutFetcher = Future<Map<String, dynamic>?> Function();
typedef WorkoutDetailsFetcher = Future<Map<String, dynamic>?> Function(
  String workoutId,
);
typedef ExercisePageFetcher = Future<Map<String, dynamic>?> Function(
  int page,
  int limit,
);
typedef CompletedWorkoutsFetcher = Future<List<dynamic>> Function();
typedef LogWorkoutSaver = Future<Map<String, dynamic>?> Function(
  Map<String, dynamic> payload,
  int durationMinutes,
);

class WorkoutPlanScreen extends StatefulWidget {
  final int initialTab;
  final ActiveWorkoutFetcher? onFetchActiveProgram;
  final WorkoutDetailsFetcher? onFetchWorkoutDetails;
  final ExercisePageFetcher? onFetchExercisesPage;
  final CompletedWorkoutsFetcher? onFetchCompletedWorkouts;
  final LogWorkoutSaver? onSaveCompletedWorkout;
  final bool? exerciseLibraryEnabledOverride;
  final String? memberIdOverride;
  final Future<OrgFeatureAccess> Function({String? memberId})? onFetchAccess;

  const WorkoutPlanScreen({
    super.key,
    this.initialTab = 0,
    this.onFetchActiveProgram,
    this.onFetchWorkoutDetails,
    this.onFetchExercisesPage,
    this.onFetchCompletedWorkouts,
    this.onSaveCompletedWorkout,
    this.exerciseLibraryEnabledOverride,
    this.memberIdOverride,
    this.onFetchAccess,
  });

  @override
  State<WorkoutPlanScreen> createState() => _WorkoutPlanScreenState();
}

class _WorkoutPlanScreenState extends State<WorkoutPlanScreen> {
  // Clinic Theme Palette
  static const Color _forestGreen = Color(BrandHex.primary);
  static const Color _warmIvory = Color(0xFFF8F8F2);
  static const Color _warmWhite = Color(0xFFFCFDF9);
  static const Color _darkGreenText = Color(BrandHex.ink);
  static const Color _mutedText = Color(BrandHex.inkMuted);
  static const Color _paleMint = Color(BrandHex.tint1);
  static const Color _chipMint = Color(BrandHex.tintFresh);
  static const Color _sageBorder = Color(BrandHex.tintStrong);
  static const Color _cardBorder = Color(BrandHex.tint6);

  static const List<String> _tabTitles = [
    'My Plan',
    'Assigned',
    'Library',
    'History',
  ];

  static const List<String> _daysOfWeek = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  late int _activeTab;
  bool _isLoading = true;
  bool? _featureEnabled;

  // Trainer plan & assigned exercises
  Map<String, dynamic>? _program;
  Map<String, dynamic>? _workoutPlan;
  bool _isScheduleOpen = false;
  List<Map<String, dynamic>> _assignedExercises = [];
  String _selectedAssignedDay = 'All';
  List<String> _assignedDays = ['All'];
  final TextEditingController _assignedSearchCtrl = TextEditingController();
  final ScrollController _assignedScrollCtrl = ScrollController();
  String _assignedSearchQuery = '';

  // Library catalogue & filters
  final TextEditingController _searchCtrl = TextEditingController();
  final ScrollController _libraryScrollCtrl = ScrollController();
  List<Map<String, dynamic>> _exercises = [];
  List<Map<String, dynamic>> _filteredExercises = [];
  String _searchQuery = '';
  String _bodyPartFilter = 'all';
  String _equipmentFilter = 'all';
  List<String> _bodyParts = [];
  List<String> _equipmentTypes = [];

  // Logging & History
  List<dynamic> _workouts = [];
  Map<String, Map<String, dynamic>> _todayLogs = {};

  // Active plan session timer
  final Map<String, Map<String, dynamic>> _timers = {};
  Timer? _ticker;
  int _dumbbellAnimationSeed = 0;

  @override
  void initState() {
    super.initState();
    _featureEnabled = widget.exerciseLibraryEnabledOverride;
    final requestedTab = widget.initialTab.clamp(0, 3);
    _activeTab =
        (_featureEnabled == false && requestedTab == 2) ? 0 : requestedTab;
    _loadAllData();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      bool changed = false;
      for (final entry in _timers.values) {
        if (entry['status'] == 'running') {
          entry['elapsed'] = ((entry['elapsed'] as int?) ?? 0) + 1;
          changed = true;
        }
      }
      if (changed && mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _assignedSearchCtrl.dispose();
    _assignedScrollCtrl.dispose();
    _searchCtrl.dispose();
    _libraryScrollCtrl.dispose();
    super.dispose();
  }

  // ── Data Loading ──────────────────────────────────────────────────────────

  Future<void> _loadAllData() async {
    if (!mounted) return;
    setState(() => _isLoading = true);

    try {
      String resolvedMemberId = (widget.memberIdOverride ?? '').trim();
      if (resolvedMemberId.isEmpty) {
        try {
          final authUser = context.read<AuthProvider>().nutraUser;
          resolvedMemberId = (authUser?['memberId'] ??
                  authUser?['_id'] ??
                  authUser?['id'] ??
                  '')
              .toString()
              .trim();
        } catch (_) {}
      }

      bool libEnabled = widget.exerciseLibraryEnabledOverride ?? true;
      if (widget.exerciseLibraryEnabledOverride == null) {
        if (widget.onFetchAccess != null) {
          final access = await widget.onFetchAccess!(
            memberId: resolvedMemberId.isNotEmpty ? resolvedMemberId : null,
          );
          libEnabled = access.canMemberViewExerciseLibrary(
            resolvedMemberId.isNotEmpty ? resolvedMemberId : null,
          );
        } else {
          final features = await OrgFeaturesService.getFeatures(
            forceRefresh: true,
            memberId: resolvedMemberId.isNotEmpty ? resolvedMemberId : null,
          );
          libEnabled = features['exerciseLibrary'] ?? false;
        }
      }
      _featureEnabled = libEnabled;
      if (!libEnabled && _activeTab == 2) {
        _activeTab = 0;
      }

      await Future.wait([
        _loadProgramAndAssigned(),
        if (libEnabled) _loadFullExerciseCatalogue() else Future<void>.value(),
        _loadCompletedWorkouts(),
      ]);
    } catch (e) {
      debugPrint('[Workouts] loadAllData error: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _loadProgramAndAssigned() async {
    try {
      Map<String, dynamic>? programData;
      if (widget.onFetchActiveProgram != null) {
        programData = await widget.onFetchActiveProgram!();
      } else {
        final res = await ApiService.get(ApiConstants.nutraActiveWorkout);
        if (res.data is Map &&
            res.data['success'] == true &&
            res.data['data'] is Map) {
          programData = Map<String, dynamic>.from(res.data['data'] as Map);
        }
      }

      if (programData == null) {
        if (mounted) {
          setState(() {
            _program = null;
            _workoutPlan = null;
            _assignedExercises = [];
            _assignedDays = ['All'];
            _selectedAssignedDay = 'All';
          });
        }
        return;
      }

      Map<String, dynamic>? planDetails;
      final workoutId = (programData['template']?['_id'] ??
              programData['workout']?['_id'] ??
              programData['_id'])
          ?.toString();

      if (workoutId != null && workoutId.isNotEmpty) {
        if (widget.onFetchWorkoutDetails != null) {
          planDetails = await widget.onFetchWorkoutDetails!(workoutId);
        } else {
          final wRes =
              await ApiService.get(ApiConstants.nutraWorkoutDetails(workoutId));
          if (wRes.data is Map &&
              wRes.data['success'] == true &&
              wRes.data['data'] is Map) {
            planDetails = Map<String, dynamic>.from(wRes.data['data'] as Map);
          }
        }
      }

      // Extract assigned exercises from planDetails.routines or programData.routines
      final dynamic rawRoutines =
          planDetails?['routines'] ?? programData['routines'];
      final List<Map<String, dynamic>> assigned = [];
      final Set<String> days = {};

      if (rawRoutines is Map) {
        for (final entry in rawRoutines.entries) {
          final day = entry.key.toString();
          final exList = entry.value is List ? entry.value as List : const [];
          if (exList.isNotEmpty) {
            days.add(day);
            for (final ex in exList) {
              if (ex is Map) {
                assigned.add({
                  ...Map<String, dynamic>.from(ex),
                  '_day': day,
                });
              }
            }
          }
        }
      }

      if (mounted) {
        setState(() {
          _program = programData;
          _workoutPlan = planDetails;
          _assignedExercises = assigned;
          _assignedDays = ['All', ...days];
          if (!_assignedDays.contains(_selectedAssignedDay)) {
            _selectedAssignedDay = 'All';
          }
        });
      }
    } catch (e) {
      debugPrint('[Workouts] loadProgramAndAssigned error: $e');
    }
  }

  Future<void> _loadFullExerciseCatalogue() async {
    try {
      const int pageLimit = 200;
      int page = 1;
      int? total;
      final List<Map<String, dynamic>> collected = [];
      final Set<String> seenKeys = {};

      while (true) {
        Map<String, dynamic>? body;
        if (widget.onFetchExercisesPage != null) {
          body = await widget.onFetchExercisesPage!(page, pageLimit);
        } else {
          final res = await ApiService.get(
            ApiConstants.gymExercises,
            queryParams: {'page': page, 'limit': pageLimit},
          );
          if (res.data is Map) {
            body = Map<String, dynamic>.from(res.data as Map);
          } else if (res.data is List) {
            body = {
              'success': true,
              'data': res.data,
              'total': (res.data as List).length,
            };
          }
        }

        if (body == null) break;
        final rawList = body['data'] ?? body['exercises'] ?? body['results'];
        final List<dynamic> items = rawList is List ? rawList : const [];
        if (body['total'] is num) {
          total = (body['total'] as num).toInt();
        }

        int added = 0;
        for (final item in items) {
          if (item is! Map) continue;
          final map = Map<String, dynamic>.from(item);
          final id = (map['_id'] ?? map['id'] ?? '').toString().trim();
          final nameKey = (map['name'] ?? '').toString().toLowerCase().trim();
          final dedupKey = id.isNotEmpty ? 'id:$id' : 'name:$nameKey';
          if (dedupKey != 'name:' && seenKeys.add(dedupKey)) {
            collected.add(map);
            added++;
          }
        }

        final int targetTotal = total ?? items.length;
        if (items.isEmpty ||
            collected.length >= targetTotal ||
            added == 0 ||
            (items.length < pageLimit && total == null)) {
          break;
        }
        page++;
        if (page > 25) break;
      }

      final Set<String> bpSet = {};
      final Set<String> eqSet = {};

      for (final ex in collected) {
        final bp = (ex['bodyPart'] ?? '').toString().trim();
        if (bp.isNotEmpty) bpSet.add(bp);
        final eq = (ex['equipment'] ?? '').toString().trim();
        if (eq.isNotEmpty) eqSet.add(eq);
      }

      if (mounted) {
        setState(() {
          _exercises = collected;
          _bodyParts = bpSet.toList()..sort();
          _equipmentTypes = eqSet.toList()..sort();
          if (_bodyPartFilter != 'all' && !_bodyParts.contains(_bodyPartFilter)) {
            _bodyPartFilter = 'all';
          }
          if (_equipmentFilter != 'all' &&
              !_equipmentTypes.contains(_equipmentFilter)) {
            _equipmentFilter = 'all';
          }
        });
        _applyFilters();
      }
    } catch (e) {
      debugPrint('[Workouts] loadFullExerciseCatalogue error: $e');
    }
  }

  Future<void> _loadCompletedWorkouts() async {
    try {
      List<dynamic> workouts = [];
      if (widget.onFetchCompletedWorkouts != null) {
        workouts = await widget.onFetchCompletedWorkouts!();
      } else {
        final res = await ApiService.get(ApiConstants.nutraCompletedWorkouts);
        if (res.data is Map && res.data['data'] is List) {
          workouts = List<dynamic>.from(res.data['data'] as List);
        }
      }

      if (mounted) {
        setState(() {
          _workouts = workouts;
          _rebuildTodayLogs();
        });
      }
    } catch (e) {
      debugPrint('[Workouts] loadCompletedWorkouts error: $e');
    }
  }

  void _rebuildTodayLogs() {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final logs = <String, Map<String, dynamic>>{};

    for (final w in _workouts) {
      if (w is! Map) continue;
      final completedAt = w['completedAt'] ?? w['createdAt'];
      if (completedAt == null) continue;
      final dt = DateTime.tryParse(completedAt.toString())?.toLocal();
      if (dt == null) continue;
      if (DateTime(dt.year, dt.month, dt.day) != todayStart) continue;

      final exList = w['exercises'] is List ? w['exercises'] as List : const [];
      for (final ex in exList) {
        if (ex is! Map) continue;
        final key = (ex['name'] ?? '').toString().toLowerCase().trim();
        if (key.isEmpty) continue;
        logs.putIfAbsent(
          key,
          () => {
            'duration': ex['duration'] ?? ((w['duration'] ?? 0) as num) * 60,
            'sets': ex['sets'] ?? w['setsCompleted'] ?? 0,
            'reps': ex['reps'] ?? 0,
          },
        );
      }
    }
    _todayLogs = logs;
  }

  void _applyFilters() {
    final q = _searchQuery.toLowerCase().trim();
    setState(() {
      _filteredExercises = _exercises.where((ex) {
        final name = (ex['name'] ?? '').toString().toLowerCase();
        final target = (ex['target'] ?? '').toString().toLowerCase();
        final bodyPart = (ex['bodyPart'] ?? '').toString();
        final equipment = (ex['equipment'] ?? '').toString();

        final matchesSearch = q.isEmpty ||
            name.contains(q) ||
            target.contains(q) ||
            bodyPart.toLowerCase().contains(q);

        final matchesBP = _bodyPartFilter == 'all' ||
            bodyPart.toLowerCase() == _bodyPartFilter.toLowerCase();
        final matchesEq = _equipmentFilter == 'all' ||
            equipment.toLowerCase() == _equipmentFilter.toLowerCase();

        return matchesSearch && matchesBP && matchesEq;
      }).toList();
    });
  }

  void _clearLibraryFilters() {
    _searchCtrl.clear();
    setState(() {
      _searchQuery = '';
      _bodyPartFilter = 'all';
      _equipmentFilter = 'all';
    });
    _applyFilters();
  }

  List<Map<String, dynamic>> _filterAssignedExercises() {
    final q = _assignedSearchQuery.toLowerCase().trim();
    return _assignedExercises.where((ex) {
      final matchesDay = _selectedAssignedDay == 'All' ||
          ex['_day']?.toString() == _selectedAssignedDay;
      if (!matchesDay) return false;
      if (q.isEmpty) return true;
      final rawBodyPart = (ex['bodyPart'] ?? '').toString();
      final rawEquipment = (ex['equipment'] ?? '').toString();
      final searchableFields = <String>[
        (ex['name'] ?? ex['exerciseName'] ?? '').toString(),
        (ex['target'] ?? ex['muscleGroup'] ?? '').toString(),
        rawBodyPart,
        _fmtLabel(rawBodyPart),
        rawEquipment,
        _fmtLabel(rawEquipment),
        (ex['notes'] ?? '').toString(),
        (ex['_day'] ?? '').toString(),
      ];
      return searchableFields.any((f) => f.toLowerCase().contains(q));
    }).toList();
  }

  void _resetAssignedScroll() {
    if (_assignedScrollCtrl.hasClients) {
      _assignedScrollCtrl.jumpTo(0);
    }
  }

  void _clearAssignedFilters() {
    _resetAssignedScroll();
    _assignedSearchCtrl.clear();
    setState(() {
      _assignedSearchQuery = '';
      _selectedAssignedDay = 'All';
    });
  }

  void _switchTab(int index) {
    if (index == 2 && _featureEnabled != true) return;
    if (_activeTab == index) return;
    setState(() {
      _activeTab = index;
      if (index == 0) {
        _dumbbellAnimationSeed++;
      }
    });
  }

  // ── Formatting & Helpers ──────────────────────────────────────────────────

  /// Same media the web shows for this exercise (see exercise_media.dart).
  String _getExerciseImage(dynamic exercise) {
    if (exercise is! Map) return '';
    return resolveExerciseMediaUrl(exercise);
  }

  Map<String, dynamic>? _getTodayLog(String exerciseName) {
    final key = exerciseName.toLowerCase().trim();
    return _todayLogs[key];
  }

  String _fmtLabel(String? v) {
    final s = (v ?? '').trim();
    if (s.isEmpty) return '';
    return s
        .split(' ')
        .map((w) => w.isEmpty ? '' : '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }

  // ── Logging Workflow ──────────────────────────────────────────────────────

  Future<Map<String, dynamic>?> _submitWorkoutPayload(
    Map<String, dynamic> payload,
    int durationMinutes,
  ) async {
    if (widget.onSaveCompletedWorkout != null) {
      return widget.onSaveCompletedWorkout!(payload, durationMinutes);
    }
    final res = await ApiService.post(
      ApiConstants.nutraCompletedWorkouts,
      data: payload,
    );
    try {
      await ApiService.post(
        ApiConstants.nutraMemberActivity,
        data: {'type': 'workout', 'value': durationMinutes},
      );
    } catch (_) {}

    if (res.data is Map) {
      final map = Map<String, dynamic>.from(res.data as Map);
      if (map['success'] == false) return null;
      final inner = map['data'];
      if (inner is Map) return Map<String, dynamic>.from(inner);
      return payload;
    }
    return payload;
  }

  void _openLogModal(Map<String, dynamic> ex) {
    final name = (ex['name'] ?? ex['exerciseName'] ?? 'Exercise').toString();
    final existing = _getTodayLog(name);

    final durationCtrl = TextEditingController(
      text: existing != null && ((existing['duration'] as num?)?.toInt() ?? 0) > 0
          ? (((existing['duration'] as num).toInt()) / 60).ceil().toString()
          : (ex['duration']?.toString() ?? ''),
    );
    final setsCtrl = TextEditingController(
      text: existing != null && ((existing['sets'] as num?)?.toInt() ?? 0) > 0
          ? existing['sets'].toString()
          : (ex['defaultSets']?.toString() ?? ex['sets']?.toString() ?? ''),
    );
    final repsCtrl = TextEditingController(
      text: existing != null && ((existing['reps'] as num?)?.toInt() ?? 0) > 0
          ? existing['reps'].toString()
          : (ex['defaultReps']?.toString() ?? ex['reps']?.toString() ?? ''),
    );
    final notesCtrl = TextEditingController();

    String? durationErr;
    String? setsErr;
    String? repsErr;
    String? saveError;
    bool submitting = false;

    final imgUrl = _getExerciseImage(ex);
    final bodyPart = _fmtLabel(ex['bodyPart']?.toString());
    final equipment = _fmtLabel(ex['equipment']?.toString());

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _warmWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setModalState) {
          Future<void> handleSave() async {
            if (submitting) return;
            final duration = int.tryParse(durationCtrl.text.trim()) ?? 0;
            final sets = int.tryParse(setsCtrl.text.trim()) ?? 0;
            final reps = int.tryParse(repsCtrl.text.trim()) ?? 0;

            String? dErr;
            String? sErr;
            String? rErr;
            if (duration <= 0) dErr = 'Enter duration (> 0 min)';
            if (sets <= 0) sErr = 'Enter sets (> 0)';
            if (reps <= 0) rErr = 'Enter reps (> 0)';

            if (dErr != null || sErr != null || rErr != null) {
              setModalState(() {
                durationErr = dErr;
                setsErr = sErr;
                repsErr = rErr;
                saveError = null;
              });
              return;
            }

            setModalState(() {
              submitting = true;
              durationErr = null;
              setsErr = null;
              repsErr = null;
              saveError = null;
            });

            final nowIso = DateTime.now().toIso8601String();
            final payload = <String, dynamic>{
              'workoutName': 'Exercise Library',
              'duration': duration,
              'exercisesCompleted': 1,
              'setsCompleted': sets,
              'completedAt': nowIso,
              'exercises': [
                {
                  'name': name,
                  'bodyPart': ex['bodyPart'],
                  'equipment': ex['equipment'],
                  'gifUrl': ex['gifUrl'] ?? ex['imageUrl'],
                  'completed': true,
                  'duration': duration * 60,
                  'sets': sets,
                  'reps': reps,
                  'totalSets': sets,
                }
              ],
              'notes': notesCtrl.text.trim().isNotEmpty
                  ? notesCtrl.text.trim()
                  : 'Logged from exercise library: $name',
            };

            try {
              final savedEntry = await _submitWorkoutPayload(payload, duration);
              if (savedEntry == null) {
                if (sheetCtx.mounted) {
                  setModalState(() {
                    submitting = false;
                    saveError = 'Could not save workout. Please try again.';
                  });
                }
                return;
              }

              final normalizedEntry = <String, dynamic>{
                ...payload,
                ...savedEntry,
                'completedAt': savedEntry['completedAt'] ??
                    savedEntry['createdAt'] ??
                    nowIso,
                'exercises': savedEntry['exercises'] ?? payload['exercises'],
              };

              if (mounted) {
                setState(() {
                  _workouts = [normalizedEntry, ..._workouts];
                  _rebuildTodayLogs();
                });
              }

              if (sheetCtx.mounted) {
                Navigator.of(sheetCtx).pop();
              }
              if (mounted) {
                _showLoggedConfirmation();
              }
            } catch (_) {
              if (sheetCtx.mounted) {
                setModalState(() {
                  submitting = false;
                  saveError = 'Save failed. Check your connection and retry.';
                });
              }
            }
          }

          return SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                20,
                10,
                20,
                MediaQuery.of(sheetCtx).viewInsets.bottom + 20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: _sageBorder,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Log exercise',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: _darkGreenText,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: submitting
                            ? null
                            : () => Navigator.of(sheetCtx).pop(),
                        icon: const Icon(Icons.close_rounded,
                            color: _darkGreenText),
                        tooltip: 'Close',
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      _exerciseThumbnail(imgUrl, size: 54),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: _darkGreenText,
                              ),
                            ),
                            if (bodyPart.isNotEmpty || equipment.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: [
                                    if (bodyPart.isNotEmpty)
                                      _pillChip(
                                        bodyPart,
                                        _chipMint,
                                        _forestGreen,
                                      ),
                                    if (equipment.isNotEmpty)
                                      _pillChip(
                                        equipment,
                                        const Color(0xFFEEEFEA),
                                        _mutedText,
                                      ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: _cardBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Log This Exercise',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: _darkGreenText,
                          ),
                        ),
                        const SizedBox(height: 3),
                        const Text(
                          'Enter duration, sets and reps for today.',
                          style: TextStyle(fontSize: 12, color: _mutedText),
                        ),
                        const SizedBox(height: 12),
                        _logNumberField(
                          label: 'Duration (min)',
                          hint: 'e.g. 15',
                          controller: durationCtrl,
                          errorText: durationErr,
                          onChanged: () {
                            if (durationErr != null) {
                              setModalState(() => durationErr = null);
                            }
                          },
                        ),
                        const SizedBox(height: 10),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: _logNumberField(
                                label: 'Sets',
                                hint: 'e.g. 3',
                                controller: setsCtrl,
                                errorText: setsErr,
                                onChanged: () {
                                  if (setsErr != null) {
                                    setModalState(() => setsErr = null);
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _logNumberField(
                                label: 'Reps',
                                hint: 'e.g. 12',
                                controller: repsCtrl,
                                errorText: repsErr,
                                onChanged: () {
                                  if (repsErr != null) {
                                    setModalState(() => repsErr = null);
                                  }
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Optional notes',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: _darkGreenText,
                          ),
                        ),
                        const SizedBox(height: 5),
                        TextField(
                          controller: notesCtrl,
                          maxLines: 2,
                          style: const TextStyle(
                            fontSize: 13.5,
                            color: _darkGreenText,
                          ),
                          decoration: InputDecoration(
                            hintText: 'How did it feel?',
                            hintStyle: const TextStyle(
                              fontSize: 13,
                              color: Color(0xFF7D9184),
                            ),
                            filled: true,
                            fillColor: _warmWhite,
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 11,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: _sageBorder),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: _sageBorder),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                color: _forestGreen,
                                width: 1.8,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (saveError != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEE2E2),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFFCA5A5)),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.error_outline_rounded,
                            color: Color(0xFFB91C1C),
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              saveError!,
                              style: const TextStyle(
                                color: Color(0xFF991B1B),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: submitting
                              ? null
                              : () => Navigator.of(sheetCtx).pop(),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _darkGreenText,
                            backgroundColor: Colors.white,
                            minimumSize: const Size(0, 48),
                            side: const BorderSide(color: _sageBorder),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: const Text(
                            'Cancel',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: ElevatedButton.icon(
                          onPressed: submitting ? null : handleSave,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _forestGreen,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(0, 48),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            elevation: 0,
                          ),
                          icon: submitting
                              ? const SizedBox(
                                  width: 17,
                                  height: 17,
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.check_circle_outline_rounded,
                                  size: 18),
                          label: Text(
                            submitting
                                ? 'Saving...'
                                : (saveError != null ? 'Retry' : 'Save log'),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _logNumberField({
    required String label,
    required String hint,
    required TextEditingController controller,
    required String? errorText,
    required VoidCallback onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: _darkGreenText,
          ),
        ),
        const SizedBox(height: 5),
        TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          onChanged: (_) => onChanged(),
          style: const TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w600,
            color: _darkGreenText,
          ),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(
              fontSize: 13.5,
              color: Color(0xFF7D9184),
            ),
            filled: true,
            fillColor: _warmWhite,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 12,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: _sageBorder),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: errorText != null
                    ? const Color(0xFFDC2626)
                    : _sageBorder,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: _forestGreen, width: 1.8),
            ),
          ),
        ),
        if (errorText != null) ...[
          const SizedBox(height: 4),
          Text(
            errorText,
            style: const TextStyle(
              color: Color(0xFFDC2626),
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ],
    );
  }

  void _showLoggedConfirmation() {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: _forestGreen,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          duration: const Duration(seconds: 3),
          content: const Row(
            children: [
              Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Exercise logged',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
          action: SnackBarAction(
            label: 'History',
            textColor: const Color(0xFF86EFAC),
            onPressed: () {
              if (mounted) _switchTab(3);
            },
          ),
        ),
      );
  }

  // ── Exercise Details Modal ────────────────────────────────────────────────

  void _openDetailsModal(Map<String, dynamic> ex) {
    final name = (ex['name'] ?? ex['exerciseName'] ?? 'Exercise').toString();
    final imgUrl = _getExerciseImage(ex);
    final bodyPart = _fmtLabel(ex['bodyPart']?.toString());
    final equipment = _fmtLabel(ex['equipment']?.toString());
    final todayLog = _getTodayLog(name);

    final List<String> steps = [];
    final rawInst = ex['instructions'];
    if (rawInst is List) {
      for (final s in rawInst) {
        final t = s.toString().trim();
        if (t.isNotEmpty) steps.add(t);
      }
    }
    if (steps.isEmpty) {
      final desc = (ex['description'] ?? '').toString().trim();
      if (desc.isNotEmpty) {
        steps.addAll(
          desc
              .split(RegExp(r'\r?\n|\.\s+'))
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty),
        );
      }
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _warmWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) => DraggableScrollableSheet(
        initialChildSize: 0.78,
        minChildSize: 0.5,
        maxChildSize: 0.92,
        expand: false,
        builder: (_, scrollCtrl) => SafeArea(
          top: false,
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: _sageBorder,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 12, 8),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Exercise details',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: _darkGreenText,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(sheetCtx).pop(),
                      icon: const Icon(
                        Icons.close_rounded,
                        color: _darkGreenText,
                      ),
                      tooltip: 'Close',
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  controller: scrollCtrl,
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _exerciseThumbnail(imgUrl, size: 78),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: _darkGreenText,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  if (bodyPart.isNotEmpty)
                                    _pillChip(
                                      bodyPart,
                                      _chipMint,
                                      _forestGreen,
                                    ),
                                  if (equipment.isNotEmpty)
                                    _pillChip(
                                      equipment,
                                      const Color(0xFFEEEFEA),
                                      _mutedText,
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: todayLog != null ? _paleMint : Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: todayLog != null ? _forestGreen : _cardBorder,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            "Today's status",
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: _mutedText,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Icon(
                                todayLog != null
                                    ? Icons.check_circle_rounded
                                    : Icons.radio_button_unchecked_rounded,
                                size: 17,
                                color: todayLog != null
                                    ? _forestGreen
                                    : _mutedText,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  todayLog != null
                                      ? 'Logged today (${_formatLogSummary(todayLog)})'
                                      : 'Not logged today',
                                  style: const TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w800,
                                    color: _darkGreenText,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if ((ex['target'] ?? '').toString().trim().isNotEmpty ||
                        ex['defaultSets'] != null ||
                        ex['sets'] != null) ...[
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if ((ex['target'] ?? '').toString().trim().isNotEmpty)
                            _specChip(
                              'Target muscle',
                              _fmtLabel(ex['target']?.toString()),
                            ),
                          if (ex['defaultSets'] != null || ex['sets'] != null)
                            _specChip(
                              'Sets',
                              (ex['defaultSets'] ?? ex['sets']).toString(),
                            ),
                          if (ex['defaultReps'] != null || ex['reps'] != null)
                            _specChip(
                              'Reps',
                              (ex['defaultReps'] ?? ex['reps']).toString(),
                            ),
                        ],
                      ),
                    ],
                    if (steps.isNotEmpty) ...[
                      const SizedBox(height: 18),
                      const Text(
                        'Instructions',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: _darkGreenText,
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (int i = 0; i < steps.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${i + 1}.',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: _forestGreen,
                                  fontSize: 13.5,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  steps[i],
                                  style: const TextStyle(
                                    color: _darkGreenText,
                                    fontSize: 13.5,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.of(sheetCtx).pop();
                      _openLogModal(ex);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _forestGreen,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      elevation: 0,
                    ),
                    child: const Text(
                      'Log exercise',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _specChip(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: _mutedText,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: _darkGreenText,
            ),
          ),
        ],
      ),
    );
  }

  // ── Filter Bottom Sheet Picker (Equipment & Body Part) ────────────────────

  Future<void> _openFilterSheet({
    required String title,
    required String allLabel,
    required List<String> options,
    required String selected,
    required ValueChanged<String> onSelected,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: _warmWhite,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) => SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetCtx).height * 0.65,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: _sageBorder,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: _darkGreenText,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(sheetCtx).pop(),
                      icon: const Icon(
                        Icons.close_rounded,
                        color: _darkGreenText,
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: _cardBorder),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  children: [
                    _filterOptionTile(
                      label: allLabel,
                      isSelected: selected == 'all',
                      onTap: () {
                        onSelected('all');
                        Navigator.of(sheetCtx).pop();
                      },
                    ),
                    for (final opt in options)
                      _filterOptionTile(
                        label: _fmtLabel(opt),
                        isSelected: selected.toLowerCase() == opt.toLowerCase(),
                        onTap: () {
                          onSelected(opt);
                          Navigator.of(sheetCtx).pop();
                        },
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _filterOptionTile({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? _chipMint : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
                    color: _darkGreenText,
                  ),
                ),
              ),
              if (isSelected)
                const Icon(Icons.check_rounded, color: _forestGreen, size: 20),
            ],
          ),
        ),
      ),
    );
  }

  // ── Main Build ────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    final bool disableMotion = MediaQuery.of(context).disableAnimations;

    return Scaffold(
      backgroundColor: _warmIvory,
      drawer: const NutraMemberDrawer(currentRoute: 'Workouts'),
      bottomNavigationBar: const MemberBottomNav(activeIndex: 1),
      appBar: AppBar(
        backgroundColor: _forestGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        toolbarHeight: 60,
        leading: Builder(
          builder: (ctx) => IconButton(
            icon: const Icon(Icons.menu_rounded, color: Colors.white, size: 26),
            tooltip: 'Menu',
            onPressed: () => Scaffold.of(ctx).openDrawer(),
          ),
        ),
        title: const Text(
          'My Workout Plan',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 20,
            letterSpacing: -0.3,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
            tooltip: 'Refresh',
            onPressed: _loadAllData,
          ),
        ],
      ),
      body: Column(
        children: [
          _buildSegmentedTabs(),
          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(color: _forestGreen),
                  )
                : AnimatedSwitcher(
                    duration: disableMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 180),
                    switchInCurve: Curves.easeOut,
                    switchOutCurve: Curves.easeIn,
                    child: KeyedSubtree(
                      key: ValueKey<int>(_activeTab),
                      child: _buildActiveTabBody(disableMotion),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildSegmentedTabs() {
    final visibleTabs = <int>[
      0,
      1,
      if (_featureEnabled == true) 2,
      3,
    ];
    return Container(
      color: _warmIvory,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: const Color(0xFFEAEEE5),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: visibleTabs.map((i) {
            final selected = _activeTab == i;
            return Expanded(
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => _switchTab(i),
                  borderRadius: BorderRadius.circular(11),
                  child: AnimatedContainer(
                    duration: MediaQuery.of(context).disableAnimations
                        ? Duration.zero
                        : const Duration(milliseconds: 160),
                    constraints: const BoxConstraints(minHeight: 40),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                    decoration: BoxDecoration(
                      color: selected ? _forestGreen : Colors.transparent,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    alignment: Alignment.center,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        _tabTitles[i],
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight:
                              selected ? FontWeight.w800 : FontWeight.w700,
                          color: selected ? Colors.white : _darkGreenText,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildActiveTabBody(bool disableMotion) {
    switch (_activeTab) {
      case 0:
        return _buildMyPlanTab(disableMotion);
      case 1:
        return _buildAssignedTab();
      case 2:
        if (_featureEnabled != true) {
          return _buildMyPlanTab(disableMotion);
        }
        return _buildLibraryTab();
      case 3:
      default:
        return _buildHistoryTab();
    }
  }

  // ── Tab 0: My Plan ────────────────────────────────────────────────────────

  Widget _buildMyPlanTab(bool disableMotion) {
    return RefreshIndicator(
      onRefresh: _loadAllData,
      color: _forestGreen,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          if (_program == null)
            _buildNoActivePlanCard(disableMotion)
          else if (!_isScheduleOpen)
            _buildAssignedProgramSummaryCard()
          else
            _buildWeeklySchedule(),
          if (_program == null && _featureEnabled == true) ...[
            const SizedBox(height: 22),
            const Text(
              'From the library',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: _darkGreenText,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 12),
            _buildFromLibraryPreview(),
          ],
        ],
      ),
    );
  }

  Widget _buildNoActivePlanCard(bool disableMotion) {
    return Container(
      decoration: BoxDecoration(
        color: _paleMint,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _sageBorder, width: 1.2),
      ),
      padding: const EdgeInsets.fromLTRB(18, 18, 14, 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'No active plan',
                  style: TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    color: _darkGreenText,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  "Your trainer's plan will appear here.",
                  style: TextStyle(
                    fontSize: 14,
                    color: _mutedText,
                    height: 1.35,
                  ),
                ),
                if (_featureEnabled == true) ...[
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: () => _switchTab(2),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _forestGreen,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 46),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 11,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      elevation: 0,
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            'Browse exercises',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14.5,
                            ),
                          ),
                        ),
                        SizedBox(width: 8),
                        Icon(Icons.arrow_forward_rounded, size: 18),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 88,
            height: 88,
            child: ClipRect(
              child: _TiltingDumbbell(
                key: ValueKey<int>(_dumbbellAnimationSeed),
                reducedMotion: disableMotion,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFromLibraryPreview() {
    final preview = _exercises.take(3).toList();
    if (preview.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: _warmWhite,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: _sageBorder),
        ),
        child: const Text(
          'Exercises from the clinic catalogue will appear here.',
          style: TextStyle(color: _mutedText, fontSize: 14),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: _warmWhite,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _sageBorder),
      ),
      child: Column(
        children: [
          for (int i = 0; i < preview.length; i++) ...[
            Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.vertical(
                  top: i == 0 ? const Radius.circular(17) : Radius.zero,
                  bottom: i == preview.length - 1
                      ? const Radius.circular(17)
                      : Radius.zero,
                ),
                onTap: () => _openDetailsModal(preview[i]),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      _exerciseThumbnail(_getExerciseImage(preview[i]),
                          size: 56),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              (preview[i]['name'] ?? 'Exercise').toString(),
                              style: const TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w800,
                                color: _darkGreenText,
                              ),
                            ),
                            if ((preview[i]['bodyPart'] ?? '')
                                .toString()
                                .trim()
                                .isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Text(
                                _fmtLabel(preview[i]['bodyPart']?.toString()),
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: _mutedText,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: _forestGreen,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (i < preview.length - 1)
              const Divider(height: 1, color: _cardBorder),
          ],
        ],
      ),
    );
  }

  Widget _buildAssignedProgramSummaryCard() {
    final activeDays = (_program!['activeDays'] as List?)?.length ?? 0;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: _warmWhite,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _sageBorder, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: _chipMint,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Text(
              'Active Trainer Plan',
              style: TextStyle(
                color: _forestGreen,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            (_program!['name'] ?? 'My Workout Plan').toString(),
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: _darkGreenText,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${_program!['goal'] ?? 'Training Plan'} • ${_program!['level'] ?? 'Member'} Level',
            style: const TextStyle(
              color: _mutedText,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _planStatBox('$activeDays', 'Days / Week'),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _planStatBox(
                  (_program!['totalDays'] ?? 30).toString(),
                  'Total Days',
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton.icon(
              onPressed: () => setState(() => _isScheduleOpen = true),
              style: ElevatedButton.styleFrom(
                backgroundColor: _forestGreen,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                elevation: 0,
              ),
              icon: const Icon(Icons.calendar_view_week_rounded, size: 19),
              label: const Text(
                'Open Weekly Schedule',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _planStatBox(String value, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
      decoration: BoxDecoration(
        color: _paleMint,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _sageBorder),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: _forestGreen,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: _mutedText,
            ),
          ),
        ],
      ),
    );
  }

  List<dynamic> _getDayRoutine(String dayName) {
    if (_workoutPlan == null || _workoutPlan!['routines'] == null) {
      final raw = _program?['routines'];
      if (raw is! Map) return const [];
      return _lookupDayInRoutines(raw, dayName);
    }
    final routines = _workoutPlan!['routines'];
    if (routines is! Map) return const [];
    return _lookupDayInRoutines(routines, dayName);
  }

  List<dynamic> _lookupDayInRoutines(Map routines, String dayName) {
    final shortDay = dayName.substring(0, 3);
    final shortDayLower = shortDay.toLowerCase();
    final dayIndexStr = (_daysOfWeek.indexOf(dayName) + 1).toString();
    final routine = routines['master'] ??
        routines[shortDay] ??
        routines[shortDayLower] ??
        routines[dayIndexStr] ??
        routines[dayName] ??
        routines[dayName.toLowerCase()] ??
        const [];
    return routine is List ? routine : const [];
  }

  bool _isDayActive(String dayName) {
    if (_program == null || _program!['activeDays'] == null) return false;
    final activeDays = _program!['activeDays'] as List;
    final shortDay = dayName.substring(0, 3).toLowerCase();
    return activeDays.any((d) {
      final dStr = (d is String ? d : (d['label'] ?? d['name'] ?? ''))
          .toString()
          .toLowerCase();
      return dStr.startsWith(shortDay);
    });
  }

  Widget _buildWeeklySchedule() {
    final adjustedToday = DateTime.now().weekday - 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            TextButton.icon(
              onPressed: () => setState(() => _isScheduleOpen = false),
              icon: const Icon(Icons.arrow_back_rounded, size: 18),
              label: const Text('Back to summary'),
              style: TextButton.styleFrom(
                foregroundColor: _forestGreen,
                textStyle: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            const Spacer(),
            Flexible(
              child: Text(
                (_program!['name'] ?? 'Schedule').toString(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: _darkGreenText,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        for (int index = 0; index < _daysOfWeek.length; index++)
          _buildDayCard(
            _daysOfWeek[index],
            _getDayRoutine(_daysOfWeek[index]),
            _isDayActive(_daysOfWeek[index]),
            adjustedToday == index,
            index,
          ),
        if (_program!['notes'] != null &&
            _program!['notes'].toString().trim().isNotEmpty) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: _paleMint,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _sageBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Coach notes',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: _forestGreen,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _program!['notes'].toString(),
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: _darkGreenText,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildDayCard(
    String day,
    List<dynamic> routine,
    bool active,
    bool isToday,
    int dayIdx,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _warmWhite,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isToday ? _forestGreen : _sageBorder,
          width: isToday ? 1.5 : 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: active ? _forestGreen : const Color(0xFFEAEEE5),
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: Text(
                  day.substring(0, 1),
                  style: TextStyle(
                    color: active ? Colors.white : _mutedText,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          day,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: _darkGreenText,
                          ),
                        ),
                        if (isToday) ...[
                          const SizedBox(width: 8),
                          _pillChip('TODAY', _forestGreen, Colors.white),
                        ],
                      ],
                    ),
                    Text(
                      active
                          ? '${routine.length} exercises scheduled'
                          : 'Rest & Recovery',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: _mutedText,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (active && routine.isNotEmpty) ...[
            const SizedBox(height: 12),
            for (int exIdx = 0; exIdx < routine.length; exIdx++)
              _buildPlanExerciseItem(
                Map<String, dynamic>.from(
                  routine[exIdx] is Map ? routine[exIdx] as Map : {},
                ),
                '$dayIdx-$exIdx',
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildPlanExerciseItem(Map<String, dynamic> ex, String timerKey) {
    final name = (ex['name'] ?? ex['exerciseName'] ?? 'Exercise').toString();
    final timer = _timers[timerKey];
    final isRunning = timer?['status'] == 'running';
    final isStopped = timer?['status'] == 'stopped';
    final isLogged = timer?['logged'] == true || _getTodayLog(name) != null;
    final elapsed = (timer?['elapsed'] as int?) ?? 0;

    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _exerciseThumbnail(_getExerciseImage(ex), size: 52),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: _darkGreenText,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${ex['sets'] ?? 3} Sets × ${ex['reps'] ?? '10-12'} Reps',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: _forestGreen,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => _openDetailsModal(ex),
                icon: const Icon(
                  Icons.info_outline_rounded,
                  color: _forestGreen,
                  size: 20,
                ),
                tooltip: 'View details',
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${elapsed ~/ 60}m ${(elapsed % 60).toString().padLeft(2, '0')}s',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: isRunning ? _forestGreen : _mutedText,
                  ),
                ),
              ),
              if (isLogged)
                _pillChip('Logged today', _chipMint, _forestGreen)
              else if (isRunning)
                OutlinedButton.icon(
                  onPressed: () => setState(() {
                    _timers[timerKey]?['status'] = 'stopped';
                  }),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFB91C1C),
                    side: const BorderSide(color: Color(0xFFFCA5A5)),
                    minimumSize: const Size(0, 38),
                  ),
                  icon: const Icon(Icons.stop_rounded, size: 16),
                  label: const Text('Stop'),
                )
              else if (isStopped)
                ElevatedButton.icon(
                  onPressed: () => _logPlanExercise(timerKey, ex, elapsed),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _forestGreen,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 38),
                    elevation: 0,
                  ),
                  icon: const Icon(Icons.check_rounded, size: 16),
                  label: const Text('Save log'),
                )
              else
                OutlinedButton.icon(
                  onPressed: () => _startPlanTimer(timerKey),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _forestGreen,
                    side: const BorderSide(color: _sageBorder),
                    minimumSize: const Size(0, 38),
                  ),
                  icon: const Icon(Icons.play_arrow_rounded, size: 16),
                  label: const Text('Start'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  void _startPlanTimer(String key) {
    setState(() {
      for (final v in _timers.values) {
        if (v['status'] == 'running') v['status'] = 'paused';
      }
      _timers.putIfAbsent(
        key,
        () => {'status': 'running', 'elapsed': 0, 'logged': false},
      );
      _timers[key]!['status'] = 'running';
    });
  }

  Future<void> _logPlanExercise(
    String timerKey,
    Map<String, dynamic> ex,
    int elapsedSeconds,
  ) async {
    final name = (ex['name'] ?? ex['exerciseName'] ?? 'Exercise').toString();
    final mins = math.max(1, (elapsedSeconds / 60).ceil());
    final payload = {
      'workoutName': _program?['name'] ?? 'My Workout Plan',
      'programId': _program?['programId'] ?? _program?['_id'],
      'duration': mins,
      'exercisesCompleted': 1,
      'setsCompleted': int.tryParse((ex['sets'] ?? 3).toString()) ?? 3,
      'completedAt': DateTime.now().toIso8601String(),
      'exercises': [
        {
          'name': name,
          'completed': true,
          'duration': elapsedSeconds > 0 ? elapsedSeconds : 60,
          'sets': int.tryParse((ex['sets'] ?? 3).toString()) ?? 3,
          'reps': int.tryParse((ex['reps'] ?? 10).toString()) ?? 10,
        }
      ],
      'notes': 'Completed $name in ${elapsedSeconds ~/ 60}m ${elapsedSeconds % 60}s.',
    };
    try {
      final res = await _submitWorkoutPayload(payload, mins);
      if (res != null && mounted) {
        setState(() {
          _timers[timerKey]?['logged'] = true;
          _workouts = [
            {...payload, ...res, 'completedAt': DateTime.now().toIso8601String()},
            ..._workouts,
          ];
          _rebuildTodayLogs();
        });
        _showLoggedConfirmation();
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not log exercise. Please try again.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // ── Tab 1: Assigned ───────────────────────────────────────────────────────

  Widget _buildAssignedTab() {
    if (_assignedExercises.isEmpty) {
      return RefreshIndicator(
        onRefresh: _loadAllData,
        color: _forestGreen,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            const Text(
              'Assigned exercises',
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w800,
                color: _darkGreenText,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 12),
            _buildEmptyMintCard(
              icon: Icons.playlist_add_check_rounded,
              title: 'No exercises assigned yet',
              subtitle:
                  'Exercises from your trainer will appear here when assigned.',
              buttonLabel: _featureEnabled == true ? 'Browse exercises' : null,
              onPressed: _featureEnabled == true ? () => _switchTab(2) : null,
            ),
          ],
        ),
      );
    }

    final filtered = _filterAssignedExercises();
    final bool hasActiveFilter = _assignedSearchQuery.trim().isNotEmpty ||
        _selectedAssignedDay != 'All';
    final String countText = hasActiveFilter
        ? '${filtered.length} of ${_assignedExercises.length} exercises'
        : '${_assignedExercises.length} ${_assignedExercises.length == 1 ? 'exercise' : 'exercises'}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildFilterSectionHeader(
                title: 'Assigned exercises',
                countText: countText,
                hasActiveFilter: hasActiveFilter,
                onClearFilters: _clearAssignedFilters,
              ),
              const SizedBox(height: 10),
              _buildSearchField(
                fieldKey: const Key('assigned_exercise_search_field'),
                controller: _assignedSearchCtrl,
                query: _assignedSearchQuery,
                hintText: 'Search assigned exercises',
                onChanged: (v) {
                  _resetAssignedScroll();
                  setState(() => _assignedSearchQuery = v);
                },
                onClear: () {
                  _resetAssignedScroll();
                  _assignedSearchCtrl.clear();
                  setState(() => _assignedSearchQuery = '');
                },
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: _assignedDays.map((day) {
                    final active = _selectedAssignedDay == day;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(day),
                        selected: active,
                        onSelected: (_) {
                          _resetAssignedScroll();
                          setState(() => _selectedAssignedDay = day);
                        },
                        selectedColor: _forestGreen,
                        backgroundColor: Colors.white,
                        side: BorderSide(
                          color: active ? _forestGreen : _sageBorder,
                        ),
                        labelStyle: TextStyle(
                          color: active ? Colors.white : _darkGreenText,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _loadAllData,
            color: _forestGreen,
            child: filtered.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                    children: [
                      _buildEmptyMintCard(
                        icon: Icons.search_off_rounded,
                        title: 'No assigned exercises match',
                        subtitle:
                            'Try another search term or clear active filters.',
                        buttonLabel: 'Clear filters',
                        onPressed: _clearAssignedFilters,
                      ),
                    ],
                  )
                : ListView.builder(
                    key: const ValueKey<String>('workout_assigned_list'),
                    controller: _assignedScrollCtrl,
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    itemCount: filtered.length,
                    itemBuilder: (context, index) {
                      final ex = filtered[index];
                      return _buildExerciseCard(
                        ex,
                        assignedDay: ex['_day']?.toString(),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }

  /// Shared header with title, item count, and optional clear-filters action.
  Widget _buildFilterSectionHeader({
    required String title,
    required String countText,
    required bool hasActiveFilter,
    required VoidCallback onClearFilters,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.w800,
            color: _darkGreenText,
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 2),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 2,
          children: [
            Text(
              countText,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: _mutedText,
              ),
            ),
            if (hasActiveFilter)
              TextButton(
                onPressed: onClearFilters,
                style: TextButton.styleFrom(
                  foregroundColor: _forestGreen,
                  minimumSize: const Size(0, 32),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                ),
                child: const Text(
                  'Clear filters',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  /// Shared rounded search bar used across Assigned and Library tabs.
  Widget _buildSearchField({
    required TextEditingController controller,
    required String query,
    required String hintText,
    required ValueChanged<String> onChanged,
    required VoidCallback onClear,
    Key? fieldKey,
  }) {
    return TextField(
      key: fieldKey,
      controller: controller,
      textInputAction: TextInputAction.search,
      onChanged: onChanged,
      style: const TextStyle(
        fontSize: 14.5,
        color: _darkGreenText,
        fontWeight: FontWeight.w500,
      ),
      decoration: InputDecoration(
        hintText: hintText,
        hintStyle: const TextStyle(
          color: Color(0xFF7D9184),
          fontSize: 14.5,
        ),
        prefixIcon: const Icon(
          Icons.search_rounded,
          color: _mutedText,
        ),
        suffixIcon: query.isNotEmpty
            ? IconButton(
                icon: const Icon(
                  Icons.close_rounded,
                  color: _mutedText,
                  size: 19,
                ),
                tooltip: 'Clear search',
                onPressed: onClear,
              )
            : null,
        filled: true,
        fillColor: _warmWhite,
        isDense: true,
        constraints: const BoxConstraints(minHeight: 46),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: _sageBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: _sageBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(
            color: _forestGreen,
            width: 1.8,
          ),
        ),
      ),
    );
  }

  // ── Tab 2: Library ────────────────────────────────────────────────────────

  Widget _buildLibraryTab() {
    if (_featureEnabled != true) {
      return const SizedBox.shrink();
    }

    final bool hasActiveFilter = _searchQuery.isNotEmpty ||
        _bodyPartFilter != 'all' ||
        _equipmentFilter != 'all';
    final String countText = hasActiveFilter
        ? '${_filteredExercises.length} of ${_exercises.length} exercises'
        : '${_exercises.length} exercises';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildFilterSectionHeader(
                title: 'Exercise library',
                countText: countText,
                hasActiveFilter: hasActiveFilter,
                onClearFilters: _clearLibraryFilters,
              ),
              const SizedBox(height: 10),
              _buildSearchField(
                controller: _searchCtrl,
                query: _searchQuery,
                hintText: 'Search exercises',
                onChanged: (v) {
                  _searchQuery = v;
                  _applyFilters();
                },
                onClear: () {
                  _searchCtrl.clear();
                  _searchQuery = '';
                  _applyFilters();
                },
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _libraryFilterPill(
                      label: _bodyPartFilter == 'all'
                          ? 'Body part'
                          : _fmtLabel(_bodyPartFilter),
                      active: _bodyPartFilter != 'all',
                      onTap: () => _openFilterSheet(
                        title: 'Body part',
                        allLabel: 'All body parts',
                        options: _bodyParts,
                        selected: _bodyPartFilter,
                        onSelected: (v) {
                          setState(() => _bodyPartFilter = v);
                          _applyFilters();
                        },
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _libraryFilterPill(
                      label: _equipmentFilter == 'all'
                          ? 'Equipment'
                          : _fmtLabel(_equipmentFilter),
                      active: _equipmentFilter != 'all',
                      onTap: () => _openFilterSheet(
                        title: 'Equipment',
                        allLabel: 'All equipment',
                        options: _equipmentTypes,
                        selected: _equipmentFilter,
                        onSelected: (v) {
                          setState(() => _equipmentFilter = v);
                          _applyFilters();
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _loadAllData,
            color: _forestGreen,
            child: _filteredExercises.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                    children: [
                      _buildEmptyMintCard(
                        icon: Icons.filter_list_off_rounded,
                        title: hasActiveFilter
                            ? 'No exercises match your filters'
                            : 'No exercises available',
                        subtitle: hasActiveFilter
                            ? 'Try another search term or clear active filters.'
                            : 'The exercise catalogue is currently empty.',
                        buttonLabel: hasActiveFilter ? 'Clear filters' : null,
                        onPressed:
                            hasActiveFilter ? _clearLibraryFilters : null,
                      ),
                    ],
                  )
                : ListView.builder(
                    key: const PageStorageKey<String>('workout_library_list'),
                    controller: _libraryScrollCtrl,
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    itemCount: _filteredExercises.length,
                    itemBuilder: (context, index) =>
                        _buildExerciseCard(_filteredExercises[index]),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _libraryFilterPill({
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          constraints: const BoxConstraints(minHeight: 46),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: active ? _chipMint : _warmWhite,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: active ? _forestGreen : _sageBorder,
              width: active ? 1.4 : 1.1,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                    color: _darkGreenText,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              const Icon(
                Icons.keyboard_arrow_down_rounded,
                color: _forestGreen,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildExerciseCard(
    Map<String, dynamic> ex, {
    String? assignedDay,
  }) {
    final name = (ex['name'] ?? ex['exerciseName'] ?? 'Exercise').toString();
    final bodyPart = _fmtLabel(ex['bodyPart']?.toString());
    final equipment = _fmtLabel(ex['equipment']?.toString());
    final todayLog = _getTodayLog(name);
    final isLogged = todayLog != null;
    final imgUrl = _getExerciseImage(ex);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _warmWhite,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isLogged ? _forestGreen : _sageBorder,
          width: isLogged ? 1.4 : 1.1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _exerciseThumbnail(imgUrl, size: 64),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: _darkGreenText,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        if (assignedDay != null && assignedDay.isNotEmpty)
                          _pillChip(assignedDay, _paleMint, _forestGreen),
                        if (bodyPart.isNotEmpty)
                          _pillChip(bodyPart, _chipMint, _forestGreen),
                        if (equipment.isNotEmpty)
                          _pillChip(
                            equipment,
                            const Color(0xFFEEEFEA),
                            _mutedText,
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(
                          isLogged
                              ? Icons.check_circle_rounded
                              : Icons.radio_button_unchecked_rounded,
                          size: 15,
                          color: isLogged ? _forestGreen : _mutedText,
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            isLogged
                                ? 'Logged today • ${_formatLogSummary(todayLog)}'
                                : 'Not logged today',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight:
                                  isLogged ? FontWeight.w700 : FontWeight.w500,
                              color: isLogged ? _forestGreen : _mutedText,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final double scale = MediaQuery.textScalerOf(context).scale(1.0);
              final bool stackButtons = (constraints.maxWidth / scale) < 220;

              final viewDetailsBtn = OutlinedButton(
                onPressed: () => _openDetailsModal(ex),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _darkGreenText,
                  backgroundColor: Colors.white,
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 10,
                  ),
                  side: const BorderSide(color: _sageBorder),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  'View details',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                ),
              );

              final logExerciseBtn = ElevatedButton(
                onPressed: () => _openLogModal(ex),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _forestGreen,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 10,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
                ),
                child: const Text(
                  'Log exercise',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                ),
              );

              if (stackButtons) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    viewDetailsBtn,
                    const SizedBox(height: 8),
                    logExerciseBtn,
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: viewDetailsBtn),
                  const SizedBox(width: 10),
                  Expanded(child: logExerciseBtn),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  String _formatLogSummary(Map<String, dynamic> log) {
    final parts = <String>[];
    final durSec = (log['duration'] as num?)?.toInt() ?? 0;
    if (durSec > 0) parts.add('${(durSec / 60).ceil()} min');
    final sets = (log['sets'] as num?)?.toInt() ?? 0;
    if (sets > 0) parts.add('$sets sets');
    final reps = (log['reps'] as num?)?.toInt() ?? 0;
    if (reps > 0) parts.add('$reps reps');
    return parts.isNotEmpty ? parts.join(' · ') : 'Completed';
  }

  // ── Tab 3: History ────────────────────────────────────────────────────────

  Widget _buildHistoryTab() {
    final grouped = <String, List<Map<String, dynamic>>>{};
    for (final session in _workouts) {
      if (session is! Map) continue;
      final map = Map<String, dynamic>.from(session);
      final rawDate = map['completedAt'] ?? map['createdAt'];
      final dt = rawDate != null
          ? DateTime.tryParse(rawDate.toString())?.toLocal()
          : null;
      if (dt == null) continue;
      final key = DateFormat('yyyy-MM-dd').format(dt);
      grouped.putIfAbsent(key, () => []).add(map);
    }

    final sortedKeys = grouped.keys.toList()..sort((a, b) => b.compareTo(a));

    return RefreshIndicator(
      onRefresh: _loadAllData,
      color: _forestGreen,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          const Text(
            'Workout history',
            style: TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w800,
              color: _darkGreenText,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 12),
          if (sortedKeys.isEmpty)
            _buildEmptyMintCard(
              icon: Icons.history_rounded,
              title: 'No workouts logged',
              subtitle: _featureEnabled == true
                  ? 'Log an exercise from the library to see it here.'
                  : 'Completed workouts will appear here once logged.',
              buttonLabel:
                  _featureEnabled == true ? 'Browse exercises' : null,
              onPressed:
                  _featureEnabled == true ? () => _switchTab(2) : null,
            )
          else
            for (final dateKey in sortedKeys)
              _buildHistoryDateGroup(dateKey, grouped[dateKey]!),
        ],
      ),
    );
  }

  String _formatDateHeader(String dateKey) {
    final dt = DateTime.tryParse(dateKey);
    if (dt == null) return dateKey;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final target = DateTime(dt.year, dt.month, dt.day);
    if (target == today) return 'Today';
    if (target == yesterday) return 'Yesterday';
    return DateFormat('d MMM, yyyy').format(dt);
  }

  Widget _buildHistoryDateGroup(
    String dateKey,
    List<Map<String, dynamic>> entries,
  ) {
    final label = _formatDateHeader(dateKey);
    final countLabel =
        entries.length == 1 ? '1 entry' : '${entries.length} entries';

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: _darkGreenText,
                  ),
                ),
              ),
              Text(
                countLabel,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: _mutedText,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: _warmWhite,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _sageBorder),
            ),
            child: Column(
              children: [
                for (int i = 0; i < entries.length; i++) ...[
                  _buildHistoryEntryRow(entries[i]),
                  if (i < entries.length - 1)
                    const Divider(height: 1, color: _cardBorder),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryEntryRow(Map<String, dynamic> session) {
    final rawDate = session['completedAt'] ?? session['createdAt'];
    final dt = rawDate != null
        ? DateTime.tryParse(rawDate.toString())?.toLocal()
        : null;
    final timeLabel = dt != null
        ? DateFormat('h:mm a').format(dt).toLowerCase()
        : '';

    final exList = session['exercises'] is List
        ? (session['exercises'] as List).whereType<Map>().toList()
        : const <Map>[];
    final firstEx = exList.isNotEmpty
        ? Map<String, dynamic>.from(exList.first)
        : <String, dynamic>{};

    final title = (firstEx['name'] ?? session['workoutName'] ?? 'Workout')
        .toString();
    final imgUrl = _getExerciseImage(firstEx);

    final parts = <String>[];
    final bp = _fmtLabel(firstEx['bodyPart']?.toString());
    if (bp.isNotEmpty) parts.add(bp);
    final dur = (session['duration'] as num?)?.toInt() ?? 0;
    if (dur > 0) parts.add('$dur min');
    final sets = (firstEx['sets'] as num?)?.toInt() ?? 0;
    final reps = (firstEx['reps'] as num?)?.toInt() ?? 0;
    if (sets > 0 && reps > 0) {
      parts.add('$sets×$reps');
    } else if (sets > 0) {
      parts.add('$sets sets');
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          _exerciseThumbnail(imgUrl, size: 52),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: _darkGreenText,
                  ),
                ),
                if (parts.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    parts.join(' • '),
                    style: const TextStyle(
                      fontSize: 13,
                      color: _mutedText,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (timeLabel.isNotEmpty) ...[
            const SizedBox(width: 8),
            Text(
              timeLabel,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: _mutedText,
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ── Shared Visual Widgets ─────────────────────────────────────────────────

  Widget _buildEmptyMintCard({
    required IconData icon,
    required String title,
    required String subtitle,
    String? buttonLabel,
    VoidCallback? onPressed,
  }) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: _paleMint,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _sageBorder, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _sageBorder),
            ),
            child: Icon(icon, color: _forestGreen, size: 22),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: _darkGreenText,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: const TextStyle(
              fontSize: 14,
              color: _mutedText,
              height: 1.35,
            ),
          ),
          if (buttonLabel != null && onPressed != null) ...[
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: onPressed,
              style: ElevatedButton.styleFrom(
                backgroundColor: _forestGreen,
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 46),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 11,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                elevation: 0,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      buttonLabel,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14.5,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(Icons.arrow_forward_rounded, size: 18),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _exerciseThumbnail(String imgUrl, {double size = 60}) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: _paleMint,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _cardBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: ExerciseMediaImage(
        url: imgUrl,
        boxSize: size,
        placeholder: const Center(
          child: Icon(
            Icons.fitness_center_rounded,
            color: _forestGreen,
            size: 24,
          ),
        ),
      ),
    );
  }

  Widget _pillChip(String label, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }
}

// ── Animated Contained Dumbbell Illustration ────────────────────────────────

class _TiltingDumbbell extends StatefulWidget {
  final bool reducedMotion;

  const _TiltingDumbbell({
    super.key,
    required this.reducedMotion,
  });

  @override
  State<_TiltingDumbbell> createState() => _TiltingDumbbellState();
}

class _TiltingDumbbellState extends State<_TiltingDumbbell>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _angle;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    );
    _angle = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.0, end: -0.14)
            .chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 35,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: -0.14, end: 0.09)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 35,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.09, end: 0.0)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 30,
      ),
    ]).animate(_ctrl);

    if (!widget.reducedMotion) {
      _ctrl.forward();
    }
  }

  @override
  void didUpdateWidget(covariant _TiltingDumbbell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.reducedMotion && _ctrl.isAnimating) {
      _ctrl.stop();
      _ctrl.value = 0;
    } else if (!widget.reducedMotion &&
        oldWidget.reducedMotion &&
        !_ctrl.isCompleted) {
      _ctrl.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _angle,
      builder: (_, child) => Transform.rotate(
        angle: widget.reducedMotion ? 0.0 : _angle.value,
        child: child,
      ),
      child: Transform.rotate(
        angle: -0.45,
        child: CustomPaint(
          size: const Size(82, 82),
          painter: _DumbbellPainter(),
        ),
      ),
    );
  }
}

class _DumbbellPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;

    // Metallic handle bar
    final barPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFD6DCE2), Color(0xFF94A3B8)],
      ).createShader(Rect.fromCenter(center: Offset(cx, cy), width: 46, height: 10));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx, cy), width: 46, height: 10),
        const Radius.circular(5),
      ),
      barPaint,
    );

    void drawPlate(double xCenter, double w, double h, List<Color> colors) {
      final rect = Rect.fromCenter(center: Offset(xCenter, cy), width: w, height: h);
      final paint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ).createShader(rect);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(w * 0.42)),
        paint,
      );
    }

    // Inner amber/lime plates + outer vivid green weights
    drawPlate(cx - 17, 10, 34, const [Color(0xFFFACC15), Color(0xFF84CC16)]);
    drawPlate(cx - 25, 11, 44, const [Color(0xFF4ADE80), Color(BrandHex.primary)]);

    drawPlate(cx + 17, 10, 34, const [Color(0xFFFACC15), Color(0xFF84CC16)]);
    drawPlate(cx + 25, 11, 44, const [Color(0xFF4ADE80), Color(BrandHex.primary)]);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
