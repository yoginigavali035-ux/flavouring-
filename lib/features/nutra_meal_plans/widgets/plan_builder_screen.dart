import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/services/api_service.dart';
import '../meal_plans_helpers.dart';
import '../meal_plans_theme.dart';
import 'meal_ui_controls.dart';

typedef PlanGoalsFetcher = Future<List<String>> Function();
typedef PlanGoalCreator = Future<String> Function(String name);
typedef PlanSaver =
    Future<void> Function({
      String? editId,
      required Map<String, dynamic> payload,
      File? attachedFile,
    });

class _MealItemDraft {
  final TextEditingController nameCtrl;
  final TextEditingController qtyCtrl;
  final TextEditingController calCtrl;
  final TextEditingController proCtrl;
  final TextEditingController carbsCtrl;
  final TextEditingController fatsCtrl;
  final TextEditingController notesCtrl;
  final TextEditingController linkCtrl;
  String? foodId;
  double baseCalories;
  double baseProtein;
  double baseCarbs;
  double baseFats;
  final List<_MealItemDraft> alternatives;

  _MealItemDraft({
    required this.nameCtrl,
    required this.qtyCtrl,
    required this.calCtrl,
    required this.proCtrl,
    required this.carbsCtrl,
    required this.fatsCtrl,
    required this.notesCtrl,
    required this.linkCtrl,
    this.foodId,
    this.baseCalories = 0,
    this.baseProtein = 0,
    this.baseCarbs = 0,
    this.baseFats = 0,
    List<_MealItemDraft>? alternatives,
  }) : alternatives = alternatives ?? [];

  factory _MealItemDraft.empty() => _MealItemDraft(
    nameCtrl: TextEditingController(),
    qtyCtrl: TextEditingController(),
    calCtrl: TextEditingController(),
    proCtrl: TextEditingController(),
    carbsCtrl: TextEditingController(),
    fatsCtrl: TextEditingController(),
    notesCtrl: TextEditingController(),
    linkCtrl: TextEditingController(),
  );

  factory _MealItemDraft.fromJson(Map<String, dynamic> json) {
    final alts = (json['alternatives'] is List)
        ? (json['alternatives'] as List)
              .whereType<Map>()
              .map((a) => _MealItemDraft.fromJson(Map<String, dynamic>.from(a)))
              .toList()
        : <_MealItemDraft>[];
    final cal = parseMealNum(json['calories']);
    final pro = resolveItemMacro(json, 'protein');
    final carbs = resolveItemMacro(json, 'carbs');
    final fats = resolveItemMacro(json, 'fats');
    final qty =
        double.tryParse((json['quantity'] ?? '').toString().trim()) ?? 1;
    final div = qty > 0 ? qty : 1;

    return _MealItemDraft(
      nameCtrl: TextEditingController(text: (json['name'] ?? '').toString()),
      qtyCtrl: TextEditingController(text: (json['quantity'] ?? '').toString()),
      calCtrl: TextEditingController(
        text: json['calories'] != null ? formatNutritionNum(cal) : '',
      ),
      proCtrl: TextEditingController(
        text: pro > 0 ? formatNutritionNum(pro) : '',
      ),
      carbsCtrl: TextEditingController(
        text: carbs > 0 ? formatNutritionNum(carbs) : '',
      ),
      fatsCtrl: TextEditingController(
        text: fats > 0 ? formatNutritionNum(fats) : '',
      ),
      notesCtrl: TextEditingController(text: (json['notes'] ?? '').toString()),
      linkCtrl: TextEditingController(text: (json['link'] ?? '').toString()),
      foodId: json['foodId']?.toString(),
      baseCalories: parseMealNum(json['baseCalories']) > 0
          ? parseMealNum(json['baseCalories'])
          : (cal / div),
      baseProtein: parseMealNum(json['baseProtein']) > 0
          ? parseMealNum(json['baseProtein'])
          : (pro / div),
      baseCarbs: parseMealNum(json['baseCarbs']) > 0
          ? parseMealNum(json['baseCarbs'])
          : (carbs / div),
      baseFats: parseMealNum(json['baseFats']) > 0
          ? parseMealNum(json['baseFats'])
          : (fats / div),
      alternatives: alts,
    );
  }

  void selectFood(Map<String, dynamic> food) {
    final cal = parseMealNum(food['calories']);
    final macros = food['macros'] is Map
        ? food['macros'] as Map
        : const <dynamic, dynamic>{};
    final pro = parseMealNum(macros['protein'] ?? food['protein']);
    final carbs = parseMealNum(macros['carbs'] ?? food['carbs']);
    final fats = parseMealNum(macros['fats'] ?? food['fats']);
    foodId = (food['_id'] ?? food['id'])?.toString();
    baseCalories = cal;
    baseProtein = pro;
    baseCarbs = carbs;
    baseFats = fats;
    nameCtrl.text = (food['name'] ?? '').toString();
    qtyCtrl.text = '1';
    calCtrl.text = formatNutritionNum(cal);
    proCtrl.text = formatNutritionNum(pro);
    carbsCtrl.text = formatNutritionNum(carbs);
    fatsCtrl.text = formatNutritionNum(fats);
  }

  void scaleForQuantity(String rawQty) {
    final q = double.tryParse(rawQty.trim());
    if (q == null || q < 0) return;
    if (baseCalories <= 0 &&
        baseProtein <= 0 &&
        baseCarbs <= 0 &&
        baseFats <= 0) {
      return;
    }
    if (baseCalories > 0) calCtrl.text = (baseCalories * q).round().toString();
    if (baseProtein > 0) {
      proCtrl.text = formatNutritionNum(baseProtein * q);
    }
    if (baseCarbs > 0) {
      carbsCtrl.text = formatNutritionNum(baseCarbs * q);
    }
    if (baseFats > 0) fatsCtrl.text = formatNutritionNum(baseFats * q);
  }

  _MealItemDraft copy() => _MealItemDraft.fromJson(toJson());

  Map<String, dynamic> toJson() => {
    'name': nameCtrl.text.trim(),
    'foodId': foodId ?? '',
    'quantity': qtyCtrl.text.trim(),
    'calories': num.tryParse(calCtrl.text.trim()) ?? 0,
    'protein': num.tryParse(proCtrl.text.trim()) ?? 0,
    'carbs': num.tryParse(carbsCtrl.text.trim()) ?? 0,
    'fats': num.tryParse(fatsCtrl.text.trim()) ?? 0,
    'notes': notesCtrl.text.trim(),
    'link': linkCtrl.text.trim(),
    'alternatives': alternatives
        .map((a) => a.toJson())
        .where((a) => (a['name'] as String).isNotEmpty)
        .toList(),
  };

  void dispose() {
    nameCtrl.dispose();
    qtyCtrl.dispose();
    calCtrl.dispose();
    proCtrl.dispose();
    carbsCtrl.dispose();
    fatsCtrl.dispose();
    notesCtrl.dispose();
    linkCtrl.dispose();
    for (final alt in alternatives) {
      alt.dispose();
    }
  }
}

class _MealSectionDraft {
  final String keyId;
  String mealType;
  final TextEditingController timeCtrl;
  final List<_MealItemDraft> items;

  _MealSectionDraft({
    required this.keyId,
    required this.mealType,
    required this.timeCtrl,
    required this.items,
  });

  factory _MealSectionDraft.create({
    String mealType = 'BREAKFAST',
    String time = '08:00',
  }) => _MealSectionDraft(
    keyId: '${DateTime.now().microsecondsSinceEpoch}_$mealType',
    mealType: mealType,
    timeCtrl: TextEditingController(text: time),
    items: [_MealItemDraft.empty()],
  );

  factory _MealSectionDraft.fromJson(Map<String, dynamic> json) {
    final items = (json['items'] is List && (json['items'] as List).isNotEmpty)
        ? (json['items'] as List)
              .whereType<Map>()
              .map((i) => _MealItemDraft.fromJson(Map<String, dynamic>.from(i)))
              .toList()
        : [_MealItemDraft.empty()];
    return _MealSectionDraft(
      keyId:
          '${DateTime.now().microsecondsSinceEpoch}_${json['mealType'] ?? 'MEAL'}',
      mealType: (json['mealType'] ?? 'BREAKFAST').toString(),
      timeCtrl: TextEditingController(
        text: (json['time'] ?? '08:00').toString(),
      ),
      items: items,
    );
  }

  _MealSectionDraft copy() => _MealSectionDraft(
    keyId: '${DateTime.now().microsecondsSinceEpoch}_copy',
    mealType: mealType,
    timeCtrl: TextEditingController(text: timeCtrl.text),
    items: items.map((i) => i.copy()).toList(),
  );

  Map<String, dynamic> toJson() => {
    'mealType': mealType,
    'time': timeCtrl.text.trim(),
    'items': items
        .map((i) => i.toJson())
        .where((i) => (i['name'] as String).isNotEmpty)
        .toList(),
  };

  void dispose() {
    timeCtrl.dispose();
    for (final it in items) {
      it.dispose();
    }
  }
}

/// Responsive two-step Meal Plan Create/Edit flow matching the web's Targets
/// (Step 1) and Meals (Step 2) wizard without dialog clipping or overflows.
class PlanBuilderScreen extends StatefulWidget {
  final bool isTrainer;
  final Map<String, dynamic>? initialPlan;
  final bool isDuplicate;
  final List<dynamic> foodLibrary;
  final Map<String, dynamic>? copiedMealBlock;
  final void Function(Map<String, dynamic> copiedMealBlock)? onCopyMealBlock;
  final PlanGoalsFetcher? onFetchGoals;
  final PlanGoalCreator? onCreateGoal;
  final PlanSaver? onSavePlan;

  const PlanBuilderScreen({
    super.key,
    required this.isTrainer,
    this.initialPlan,
    this.isDuplicate = false,
    this.foodLibrary = const [],
    this.copiedMealBlock,
    this.onCopyMealBlock,
    this.onFetchGoals,
    this.onCreateGoal,
    this.onSavePlan,
  });

  @override
  State<PlanBuilderScreen> createState() => _PlanBuilderScreenState();
}

class _PlanBuilderScreenState extends State<PlanBuilderScreen> {
  static const int _maxAttachmentBytes = 15 * 1024 * 1024;
  final _step1FormKey = GlobalKey<FormState>();

  int _step = 1; // 1 = Targets, 2 = Meals
  bool _saving = false;
  String? _step1Error;

  late final TextEditingController _nameCtrl;
  late final TextEditingController _proteinCtrl;
  late final TextEditingController _caloriesCtrl;
  late final TextEditingController _waterCtrl;
  late final TextEditingController _totalDaysCtrl;
  late final TextEditingController _carbsCtrl;
  late final TextEditingController _fatsCtrl;
  late final TextEditingController _instructionsCtrl;
  late final TextEditingController _restrictionsCtrl;
  late final TextEditingController _supplementsCtrl;
  final TextEditingController _newGoalCtrl = TextEditingController();

  final List<String> _goals = [
    'weight_loss',
    'weight_gain',
    'muscle_building',
    'general_health',
  ];
  String _selectedGoal = 'weight_loss';
  bool _addingGoal = false;
  bool _savingGoal = false;

  late Set<String> _activeDays;
  bool _sameMealsForAllDays = true;
  String _activeDayTab = 'Mon';

  File? _attachedFile;
  String? _attachedFileName;
  int? _attachedFileBytes;
  String? _existingAttachmentUrl;

  late List<_MealSectionDraft> _sharedMeals;
  final Map<String, List<_MealSectionDraft>> _dailyMeals = {};
  Map<String, dynamic>? _localCopiedMealBlock;

  String? _activeAutocompleteKey;
  final Set<Object> _openItemDetails = <Object>{};
  List<dynamic> _foodSuggestions = [];

  bool get _isEdit => widget.initialPlan != null && !widget.isDuplicate;

  @override
  void initState() {
    super.initState();
    final d = widget.initialPlan;
    _localCopiedMealBlock = widget.copiedMealBlock;

    final rawName = (d?['name'] ?? '').toString().trim();
    _nameCtrl = TextEditingController(
      text: widget.isDuplicate && rawName.isNotEmpty
          ? '$rawName - Copied'
          : rawName,
    );
    _proteinCtrl = TextEditingController(
      text: _numOrEmpty(d?['targetProtein'] ?? d?['targets']?['protein']),
    );
    _caloriesCtrl = TextEditingController(
      text: _numOrEmpty(
        d?['targetCalories'] ?? d?['targets']?['calories'],
        fallback: '2000',
      ),
    );
    _waterCtrl = TextEditingController(
      text: _numOrEmpty(
        d?['targetWater'] ?? d?['targets']?['waterGoal'],
        fallback: '3',
      ),
    );
    _totalDaysCtrl = TextEditingController(
      text: _numOrEmpty(
        d?['durationNumberOfDays'] ?? d?['durationNumberOfWeeks'],
        fallback: '28',
      ),
    );
    _carbsCtrl = TextEditingController(
      text: _numOrEmpty(d?['targetCarbs'] ?? d?['targets']?['carbs']),
    );
    _fatsCtrl = TextEditingController(
      text: _numOrEmpty(d?['targetFats'] ?? d?['targets']?['fats']),
    );
    _instructionsCtrl = TextEditingController(
      text: (d?['description'] ?? '').toString(),
    );
    _restrictionsCtrl = TextEditingController(
      text: _joinListOrString(d?['dietaryRestrictions']),
    );
    _supplementsCtrl = TextEditingController(
      text: _joinListOrString(d?['supplements']),
    );

    final initialGoal = (d?['goal'] ?? 'weight_loss').toString().trim();
    if (initialGoal.isNotEmpty) {
      if (!_goals.contains(initialGoal)) _goals.add(initialGoal);
      _selectedGoal = initialGoal;
    }

    _activeDays = (d?['activeDays'] is List)
        ? (d!['activeDays'] as List)
              .map((e) => e.toString().trim())
              .where((e) => e.isNotEmpty)
              .toSet()
        : {'Mon', 'Tue', 'Wed', 'Thu', 'Fri'};

    _sameMealsForAllDays = d?['sameMealsForAllDays'] != false;
    _existingAttachmentUrl = d?['attachedFile']?.toString().trim();
    if (_existingAttachmentUrl != null && _existingAttachmentUrl!.isEmpty) {
      _existingAttachmentUrl = null;
    }

    final rawMeals = d?['meals'] is List && (d!['meals'] as List).isNotEmpty
        ? sortMealBlocksByTime(d['meals'] as List)
        : [
            {'mealType': 'BREAKFAST', 'time': '08:00', 'items': []},
            {'mealType': 'LUNCH', 'time': '13:00', 'items': []},
            {'mealType': 'DINNER', 'time': '20:00', 'items': []},
          ];
    _sharedMeals = rawMeals.map(_MealSectionDraft.fromJson).toList();

    if (d?['dailyMeals'] is Map) {
      final dm = d!['dailyMeals'] as Map;
      dm.forEach((day, list) {
        if (list is List) {
          _dailyMeals[day.toString()] = sortMealBlocksByTime(
            list,
          ).map(_MealSectionDraft.fromJson).toList();
        }
      });
    }

    if (_activeDays.isNotEmpty) {
      _activeDayTab = kMealPlanWeekDays.firstWhere(
        (day) => _activeDays.contains(day),
        orElse: () => _activeDays.first,
      );
    }

    _loadGoals();
  }

  String _numOrEmpty(dynamic raw, {String fallback = ''}) {
    if (raw == null) return fallback;
    final n = num.tryParse(raw.toString().trim());
    if (n == null || n == 0) return fallback;
    return formatNutritionNum(n);
  }

  String _joinListOrString(dynamic raw) {
    if (raw is List) {
      return raw
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .join(', ');
    }
    return (raw ?? '').toString().trim();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _proteinCtrl.dispose();
    _caloriesCtrl.dispose();
    _waterCtrl.dispose();
    _totalDaysCtrl.dispose();
    _carbsCtrl.dispose();
    _fatsCtrl.dispose();
    _instructionsCtrl.dispose();
    _restrictionsCtrl.dispose();
    _supplementsCtrl.dispose();
    _newGoalCtrl.dispose();
    for (final m in _sharedMeals) {
      m.dispose();
    }
    for (final list in _dailyMeals.values) {
      for (final m in list) {
        m.dispose();
      }
    }
    super.dispose();
  }

  Future<void> _loadGoals() async {
    try {
      final List<String> custom;
      if (widget.onFetchGoals != null) {
        custom = await widget.onFetchGoals!();
      } else {
        final endpoint = widget.isTrainer
            ? ApiConstants.nutraPlanGoalsTrainer
            : ApiConstants.nutraPlanGoalsAdmin;
        final res = await ApiService.get(endpoint);
        final list = res.data is Map && res.data['data'] is List
            ? res.data['data'] as List
            : const [];
        custom = list
            .map(
              (g) =>
                  (g is Map ? g['name'] : g)
                      ?.toString()
                      .trim()
                      .toLowerCase()
                      .replaceAll(RegExp(r'\s+'), '_') ??
                  '',
            )
            .where((g) => g.isNotEmpty)
            .toList();
      }
      if (!mounted) return;
      setState(() {
        for (final g in custom) {
          if (!_goals.contains(g)) _goals.add(g);
        }
      });
    } catch (_) {}
  }

  Future<void> _createGoal() async {
    final name = _newGoalCtrl.text.trim();
    if (name.isEmpty || _savingGoal) return;
    setState(() => _savingGoal = true);
    try {
      final String createdSlug;
      if (widget.onCreateGoal != null) {
        createdSlug = await widget.onCreateGoal!(name);
      } else {
        final endpoint = widget.isTrainer
            ? ApiConstants.nutraPlanGoalsTrainer
            : ApiConstants.nutraPlanGoalsAdmin;
        final res = await ApiService.post(endpoint, data: {'name': name});
        final returnedName = res.data is Map && res.data['data'] is Map
            ? (res.data['data']['name'] ?? name).toString()
            : name;
        createdSlug = returnedName.trim().toLowerCase().replaceAll(
          RegExp(r'\s+'),
          '_',
        );
      }
      if (!mounted) return;
      setState(() {
        if (!_goals.contains(createdSlug)) _goals.add(createdSlug);
        _selectedGoal = createdSlug;
        _newGoalCtrl.clear();
        _addingGoal = false;
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Goal "$name" added')));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not add goal: $e'),
            backgroundColor: MealPlansTheme.danger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _savingGoal = false);
    }
  }

  Future<void> _pickAttachment() async {
    final pickedFiles = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const [
        'pdf',
        'xlsx',
        'xls',
        'png',
        'jpg',
        'jpeg',
        'webp',
      ],
    );
    if (pickedFiles.isEmpty) return;
    final picked = pickedFiles.first;
    final path = picked.path;
    if (path == null || path.isEmpty) return;
    final fileSize = await picked.xFile.length();
    if (fileSize > _maxAttachmentBytes) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Attachment must be 15 MB or smaller.'),
            backgroundColor: MealPlansTheme.danger,
          ),
        );
      }
      return;
    }
    setState(() {
      _attachedFile = File(path);
      _attachedFileName = picked.name;
      _attachedFileBytes = fileSize;
      _existingAttachmentUrl = null;
    });
  }

  List<_MealSectionDraft> get _currentMeals {
    if (_sameMealsForAllDays) return _sharedMeals;
    return _dailyMeals[_activeDayTab] ?? [];
  }

  void _toggleDay(String day) {
    setState(() {
      if (_activeDays.contains(day)) {
        _activeDays.remove(day);
        if (_activeDayTab == day && _activeDays.isNotEmpty) {
          _activeDayTab = kMealPlanWeekDays.firstWhere(
            (d) => _activeDays.contains(d),
            orElse: () => _activeDays.first,
          );
        }
      } else {
        _activeDays.add(day);
        if (!_dailyMeals.containsKey(day)) {
          _dailyMeals[day] = _sharedMeals.map((m) => m.copy()).toList();
        }
        _activeDayTab = day;
      }
    });
  }

  void _toggleSameMeals(bool val) {
    setState(() {
      _sameMealsForAllDays = val;
      if (!val) {
        for (final day in _activeDays) {
          _dailyMeals.putIfAbsent(
            day,
            () => _sharedMeals.map((m) => m.copy()).toList(),
          );
        }
        if (_activeDays.isNotEmpty) {
          _activeDayTab = kMealPlanWeekDays.firstWhere(
            (d) => _activeDays.contains(d),
            orElse: () => _activeDays.first,
          );
        }
      }
    });
  }

  void _goToStep2() {
    setState(() => _step1Error = null);
    if (!(_step1FormKey.currentState?.validate() ?? false)) return;
    if (!_sameMealsForAllDays &&
        _activeDays.isEmpty &&
        _attachedFile == null &&
        _existingAttachmentUrl == null) {
      setState(() {
        _step1Error =
            'Select at least one active weekday when configuring meals per day.';
      });
      return;
    }
    setState(() {
      if (!_sameMealsForAllDays && _activeDays.isNotEmpty) {
        for (final day in _activeDays) {
          _dailyMeals.putIfAbsent(
            day,
            () => _sharedMeals.map((m) => m.copy()).toList(),
          );
        }
        if (!_activeDays.contains(_activeDayTab)) {
          _activeDayTab = kMealPlanWeekDays.firstWhere(
            (d) => _activeDays.contains(d),
            orElse: () => _activeDays.first,
          );
        }
      }
      _step = 2;
    });
  }

  List<Map<String, dynamic>> _serializeMeals(List<_MealSectionDraft> drafts) {
    final cleaned = drafts
        .map((m) => m.toJson())
        .where((m) => (m['items'] as List).isNotEmpty)
        .toList();
    return sortMealBlocksByTime(cleaned);
  }

  Future<void> _savePlan() async {
    if (_saving) return;
    if (_nameCtrl.text.trim().isEmpty) {
      setState(() => _step = 1);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Plan name is required'),
          backgroundColor: MealPlansTheme.danger,
        ),
      );
      return;
    }

    final cleanedShared = _serializeMeals(_sharedMeals);
    final cleanedDaily = <String, List<Map<String, dynamic>>>{};
    if (!_sameMealsForAllDays) {
      for (final day in _activeDays) {
        final list = _serializeMeals(_dailyMeals[day] ?? const []);
        if (list.isNotEmpty) cleanedDaily[day] = list;
      }
    }

    final hasGuideFile =
        _attachedFile != null || _existingAttachmentUrl != null;
    if (!hasGuideFile && cleanedShared.isEmpty && cleanedDaily.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Add at least one food item to a meal, or attach a guide file in Step 1.',
          ),
          backgroundColor: MealPlansTheme.danger,
        ),
      );
      return;
    }

    final representative = _sameMealsForAllDays
        ? cleanedShared
        : (cleanedDaily[_activeDayTab] ??
              (cleanedDaily.values.isNotEmpty
                  ? cleanedDaily.values.first
                  : const []));
    final calculated = calcMealsMacroTotals(
      representative,
      foodLibrary: widget.foodLibrary,
    );

    final orderedActiveDays = kMealPlanWeekDays
        .where((d) => _activeDays.contains(d))
        .toList();

    final restrictionsList = _restrictionsCtrl.text
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final supplementsList = _supplementsCtrl.text
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    final editId = _isEdit
        ? (widget.initialPlan?['id'] ?? widget.initialPlan?['_id'])?.toString()
        : null;

    final payload = <String, dynamic>{
      'name': _nameCtrl.text.trim(),
      'goal': _selectedGoal,
      'durationDaysPerWeek': orderedActiveDays.length,
      'durationNumberOfDays': int.tryParse(_totalDaysCtrl.text.trim()) ?? 28,
      'activeDays': orderedActiveDays,
      'targetCalories': _caloriesCtrl.text.trim().isNotEmpty
          ? (num.tryParse(_caloriesCtrl.text.trim()) ?? 0)
          : 0,
      'targetProtein': _proteinCtrl.text.trim().isNotEmpty
          ? (num.tryParse(_proteinCtrl.text.trim()) ?? 0)
          : calculated.protein,
      'targetCarbs': _carbsCtrl.text.trim().isNotEmpty
          ? (num.tryParse(_carbsCtrl.text.trim()) ?? 0)
          : calculated.carbs,
      'targetFats': _fatsCtrl.text.trim().isNotEmpty
          ? (num.tryParse(_fatsCtrl.text.trim()) ?? 0)
          : calculated.fats,
      'targetWater': num.tryParse(_waterCtrl.text.trim()) ?? 3,
      'description': _instructionsCtrl.text.trim(),
      'dietaryRestrictions': restrictionsList,
      'supplements': supplementsList,
      'sameMealsForAllDays': _sameMealsForAllDays,
      'meals': cleanedShared,
      'dailyMeals': cleanedDaily,
      if (_existingAttachmentUrl != null && _attachedFile == null)
        'attachedFile': _existingAttachmentUrl,
    };

    setState(() => _saving = true);
    try {
      if (widget.onSavePlan != null) {
        await widget.onSavePlan!(
          editId: editId,
          payload: payload,
          attachedFile: _attachedFile,
        );
      } else if (_isEdit && editId != null && editId.isNotEmpty) {
        final res = await ApiService.put(
          '${ApiConstants.nutraMealPlansAdmin}/$editId',
          data: payload,
        );
        if (res.data is Map && res.data['success'] != true) {
          throw Exception(res.data['message'] ?? 'Update failed');
        }
      } else if (_attachedFile != null) {
        final formData = FormData();
        payload.forEach((key, val) {
          if (val is List || val is Map) {
            formData.fields.add(MapEntry(key, jsonEncode(val)));
          } else if (val != null) {
            formData.fields.add(MapEntry(key, val.toString()));
          }
        });
        formData.files.add(
          MapEntry(
            'attachedFile',
            await MultipartFile.fromFile(
              _attachedFile!.path,
              filename: _attachedFileName ?? 'guide',
            ),
          ),
        );
        final res = await ApiService.postFormData(
          ApiConstants.nutraMealPlansAdmin,
          formData: formData,
        );
        if (res.data is Map && res.data['success'] != true) {
          throw Exception(res.data['message'] ?? 'Create failed');
        }
      } else {
        final res = await ApiService.post(
          ApiConstants.nutraMealPlansAdmin,
          data: payload,
        );
        if (res.data is Map && res.data['success'] != true) {
          throw Exception(res.data['message'] ?? 'Create failed');
        }
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_isEdit ? 'Meal plan updated' : 'Meal plan created'),
          backgroundColor: MealPlansTheme.forestGreen,
        ),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to save plan: $e'),
            backgroundColor: MealPlansTheme.danger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _copyMeal(_MealSectionDraft meal) {
    final snapshot = {'items': meal.toJson()['items']};
    setState(() => _localCopiedMealBlock = snapshot);
    widget.onCopyMealBlock?.call(snapshot);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Meal block copied')));
  }

  void _pasteMeal(_MealSectionDraft target) {
    final copied = _localCopiedMealBlock;
    if (copied == null) return;
    final rawItems = copied['items'] is List
        ? copied['items'] as List
        : const [];
    setState(() {
      for (final old in target.items) {
        old.dispose();
      }
      target.items
        ..clear()
        ..addAll(
          rawItems.whereType<Map>().map(
            (it) => _MealItemDraft.fromJson(Map<String, dynamic>.from(it)),
          ),
        );
      if (target.items.isEmpty) target.items.add(_MealItemDraft.empty());
    });
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Meal contents pasted')));
  }

  void _onFoodSearch(String query, String key) {
    setState(() {
      _activeAutocompleteKey = key;
      final q = query.trim().toLowerCase();
      if (q.length >= 2) {
        _foodSuggestions = widget.foodLibrary
            .whereType<Map>()
            .where(
              (f) => (f['name'] ?? '').toString().toLowerCase().contains(q),
            )
            .take(5)
            .toList();
      } else {
        _foodSuggestions = [];
      }
    });
  }

  Future<void> _pickTime(_MealSectionDraft meal) async {
    final parts = meal.timeCtrl.text.split(':');
    final initial = TimeOfDay(
      hour: (parts.isNotEmpty ? int.tryParse(parts[0]) : null) ?? 8,
      minute: (parts.length > 1 ? int.tryParse(parts[1]) : null) ?? 0,
    );
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked == null || !mounted) return;
    final hh = picked.hour.toString().padLeft(2, '0');
    final mm = picked.minute.toString().padLeft(2, '0');
    setState(() => meal.timeCtrl.text = '$hh:$mm');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: MealPlansTheme.warmOffWhite,
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        backgroundColor: MealPlansTheme.forestGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(
          _isEdit ? 'Edit Meal Plan' : 'Create Meal Plan',
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Container(
            width: double.infinity,
            color: MealPlansTheme.warmOffWhite,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Expanded(child: _stepChip(1, 'Plan configuration')),
                const SizedBox(width: 8),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: MealPlansTheme.mutedText,
                ),
                const SizedBox(width: 8),
                Expanded(child: _stepChip(2, 'Meals configuration')),
              ],
            ),
          ),
        ),
      ),
      body: GestureDetector(
        onTap: () {
          if (_activeAutocompleteKey != null) {
            setState(() {
              _activeAutocompleteKey = null;
              _foodSuggestions = [];
            });
          }
        },
        child: _step == 1 ? _buildStep1Targets() : _buildStep2Meals(),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: const BoxDecoration(
            color: MealPlansTheme.cardWhite,
            border: Border(top: BorderSide(color: MealPlansTheme.sageBorder)),
          ),
          child: Row(
            children: [
              if (_step == 2) ...[
                OutlinedButton.icon(
                  onPressed: _saving ? null : () => setState(() => _step = 1),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: MealPlansTheme.forestGreen,
                    side: const BorderSide(color: MealPlansTheme.sageBorder),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 13,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.arrow_back_rounded, size: 17),
                  label: const Text('Plan'),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: ElevatedButton(
                  onPressed: _saving
                      ? null
                      : (_step == 1 ? _goToStep2 : _savePlan),
                  key: const ValueKey('builder_primary_button'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: MealPlansTheme.forestGreen,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    side: BorderSide.none,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _saving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          _step == 1 ? 'Configure meals' : 'Save plan',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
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

  Widget _stepChip(int numStep, String label) {
    final active = _step == numStep;
    final done = _step > numStep;
    return InkWell(
      onTap: () {
        if (numStep == 1) {
          setState(() => _step = 1);
        } else {
          _goToStep2();
        }
      },
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: active
              ? MealPlansTheme.forestGreen
              : (done ? MealPlansTheme.paleSage : MealPlansTheme.cardWhite),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: active || done
                ? MealPlansTheme.forestGreen
                : MealPlansTheme.sageBorder,
          ),
        ),
        child: Center(
          // Scales down on narrow phones instead of overflowing.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '$numStep. $label',
              maxLines: 1,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: active ? Colors.white : MealPlansTheme.forestGreen,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _cardTitle(String title, IconData icon) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: MealPlansTheme.paleSage,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(icon, size: 18, color: MealPlansTheme.forestGreen),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: MealPlansTheme.darkText,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _numField(
    TextEditingController c,
    String hint, {
    bool decimal = true,
  }) => TextFormField(
    controller: c,
    keyboardType: decimal
        ? const TextInputType.numberWithOptions(decimal: true)
        : TextInputType.number,
    decoration: MealPlansTheme.inputDecoration(hintText: hint),
  );

  Widget _dayChip(String day) {
    final on = _activeDays.contains(day);
    return Material(
      color: on ? MealPlansTheme.forestGreen : MealPlansTheme.cardWhite,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(11),
        side: BorderSide(
          color: on ? MealPlansTheme.forestGreen : MealPlansTheme.sageBorder,
        ),
      ),
      child: InkWell(
        key: ValueKey('builder_day_$day'),
        borderRadius: BorderRadius.circular(11),
        onTap: () => _toggleDay(day),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 46, minHeight: 40),
          child: Align(
            widthFactor: 1,
            heightFactor: 1,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text(
                day,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: on ? Colors.white : MealPlansTheme.darkText,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStep1Targets() {
    final goalOptions = [
      for (final g in _goals) MealSelectOption(g, humanizeMealPlanGoal(g)),
    ];
    return Form(
      key: _step1FormKey,
      child: ListView(
        key: const ValueKey('builder_step1'),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          if (_step1Error != null)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: MealPlansTheme.dangerBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                _step1Error!,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: MealPlansTheme.danger,
                ),
              ),
            ),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: MealPlansTheme.cardDecoration(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _cardTitle('Plan configuration', Icons.tune_rounded),
                MealPlansTheme.labeledField(
                  label: 'Plan name *',
                  child: TextFormField(
                    key: const ValueKey('builder_name_field'),
                    controller: _nameCtrl,
                    textCapitalization: TextCapitalization.words,
                    decoration: MealPlansTheme.inputDecoration(
                      hintText: 'e.g. Veg High Protein - Female (v3)',
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Plan name is required'
                        : null,
                  ),
                ),
                const SizedBox(height: 14),
                MealPlansTheme.labeledField(
                  label: 'Primary goal',
                  trailingAction: TextButton.icon(
                    key: const ValueKey('builder_add_goal'),
                    onPressed: () => setState(() => _addingGoal = !_addingGoal),
                    icon: Icon(
                      _addingGoal ? Icons.close : Icons.add_rounded,
                      size: 16,
                    ),
                    label: Text(_addingGoal ? 'Cancel' : 'Add new goal'),
                    style: TextButton.styleFrom(
                      foregroundColor: MealPlansTheme.forestGreen,
                      padding: EdgeInsets.zero,
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                  child: _addingGoal
                      ? Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _newGoalCtrl,
                                autofocus: true,
                                decoration: MealPlansTheme.inputDecoration(
                                  hintText: 'e.g. PCOS Balance',
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            ElevatedButton(
                              onPressed: _savingGoal ? null : _createGoal,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: MealPlansTheme.forestGreen,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 13,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: Text(_savingGoal ? '...' : 'Save'),
                            ),
                          ],
                        )
                      : MealSelectField(
                          key: const ValueKey('builder_goal_select'),
                          title: 'Primary goal',
                          icon: Icons.flag_outlined,
                          value: _goals.contains(_selectedGoal)
                              ? _selectedGoal
                              : _goals.first,
                          options: goalOptions,
                          searchable: goalOptions.length > 8,
                          onChanged: (v) => setState(() => _selectedGoal = v),
                        ),
                ),
                const SizedBox(height: 14),
                _responsivePair(
                  left: MealPlansTheme.labeledField(
                    label: 'Daily protein (g)',
                    child: _numField(_proteinCtrl, 'e.g. 135'),
                  ),
                  right: MealPlansTheme.labeledField(
                    label: 'Plan duration (days)',
                    child: _numField(_totalDaysCtrl, 'e.g. 28', decimal: false),
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: MealPlansTheme.paleSage.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: MealPlansTheme.sageBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Active days',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: MealPlansTheme.forestGreen,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 7,
                        runSpacing: 7,
                        children: kMealPlanWeekDays.map(_dayChip).toList(),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Number of days: ${_activeDays.length} per week',
                        key: const ValueKey('builder_day_count'),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: MealPlansTheme.mutedText,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Material(
                  color: MealPlansTheme.cardWhite,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: const BorderSide(color: MealPlansTheme.sageBorder),
                  ),
                  child: SwitchListTile(
                    key: const ValueKey('builder_same_meals_switch'),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 2,
                    ),
                    activeThumbColor: Colors.white,
                    activeTrackColor: MealPlansTheme.forestGreen,
                    title: const Text(
                      'Set same meals for all selected days',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: MealPlansTheme.darkText,
                      ),
                    ),
                    subtitle: const Text(
                      'Turn off to configure different meals per day.',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: MealPlansTheme.mutedText,
                      ),
                    ),
                    value: _sameMealsForAllDays,
                    onChanged: _toggleSameMeals,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: MealPlansTheme.cardDecoration(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _cardTitle(
                  'Nutritional targets',
                  Icons.local_fire_department_outlined,
                ),
                _responsivePair(
                  left: MealPlansTheme.labeledField(
                    label: 'Daily calories (kcal)',
                    child: _numField(_caloriesCtrl, 'e.g. 2000'),
                  ),
                  right: MealPlansTheme.labeledField(
                    label: 'Water (L)',
                    child: _numField(_waterCtrl, 'e.g. 3'),
                  ),
                ),
                const SizedBox(height: 12),
                _responsivePair(
                  left: MealPlansTheme.labeledField(
                    label: 'Carbs (g)',
                    child: _numField(_carbsCtrl, 'Optional'),
                  ),
                  right: MealPlansTheme.labeledField(
                    label: 'Fats (g)',
                    child: _numField(_fatsCtrl, 'Optional'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: MealPlansTheme.cardDecoration(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _cardTitle('Guide & notes', Icons.description_outlined),
                MealPlansTheme.labeledField(
                  label: 'Attach guide file (PDF, Excel or image · max 15 MB)',
                  child: OutlinedButton.icon(
                    key: const ValueKey('builder_attach_button'),
                    onPressed: _pickAttachment,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: MealPlansTheme.forestGreen,
                      side: const BorderSide(color: MealPlansTheme.sageBorder),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      alignment: Alignment.centerLeft,
                    ),
                    icon: const Icon(Icons.upload_file_outlined),
                    label: Text(
                      _attachedFileName ??
                          (_existingAttachmentUrl != null
                              ? 'Attached: ${_existingAttachmentUrl!.split('/').last}'
                              : 'Choose PDF, Excel or image'),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  helperText: _attachedFileBytes != null
                      ? '${(_attachedFileBytes! / (1024 * 1024)).toStringAsFixed(2)} MB ready to upload'
                      : null,
                ),
                if (_attachedFile != null || _existingAttachmentUrl != null)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => setState(() {
                        _attachedFile = null;
                        _attachedFileName = null;
                        _attachedFileBytes = null;
                        _existingAttachmentUrl = null;
                      }),
                      child: const Text(
                        'Remove attachment',
                        style: TextStyle(color: MealPlansTheme.danger),
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                MealPlansTheme.labeledField(
                  label: 'Instructions / description',
                  child: TextFormField(
                    controller: _instructionsCtrl,
                    minLines: 2,
                    maxLines: 5,
                    decoration: MealPlansTheme.inputDecoration(
                      hintText: 'Meal timing notes, cooking guidance…',
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _responsivePair(
                  left: MealPlansTheme.labeledField(
                    label: 'Dietary restrictions',
                    child: TextFormField(
                      controller: _restrictionsCtrl,
                      decoration: MealPlansTheme.inputDecoration(
                        hintText: 'Comma-separated',
                      ),
                    ),
                  ),
                  right: MealPlansTheme.labeledField(
                    label: 'Supplements',
                    child: TextFormField(
                      controller: _supplementsCtrl,
                      decoration: MealPlansTheme.inputDecoration(
                        hintText: 'Comma-separated',
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStep2Meals() {
    final activeOrderedDays = kMealPlanWeekDays
        .where((d) => _activeDays.contains(d))
        .toList();
    final meals = _currentMeals;
    final serialized = meals.map((m) => m.toJson()).toList();
    final plannedCal = calcPlannedItemCalories(serialized);
    final totals = calcMealsMacroTotals(
      serialized,
      foodLibrary: widget.foodLibrary,
    );

    return Column(
      children: [
        // Sticky compact live macro bar so totals remain visible while editing meals
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
          decoration: const BoxDecoration(
            color: MealPlansTheme.cardWhite,
            border: Border(
              bottom: BorderSide(color: MealPlansTheme.sageBorder),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _nameCtrl.text.trim().isEmpty
                    ? 'Untitled Plan'
                    : _nameCtrl.text.trim(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: MealPlansTheme.darkText,
                ),
              ),
              const SizedBox(height: 6),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _totalPill(
                      'Planned: ${formatNutritionNum(plannedCal)} kcal',
                      MealPlansTheme.kcalBg,
                      MealPlansTheme.kcalFg,
                    ),
                    if (_caloriesCtrl.text.trim().isNotEmpty) ...[
                      const SizedBox(width: 6),
                      _totalPill(
                        'Target: ${_caloriesCtrl.text.trim()} kcal',
                        MealPlansTheme.badgeSage,
                        MealPlansTheme.darkText,
                      ),
                    ],
                    const SizedBox(width: 6),
                    _totalPill(
                      'Calc Protein: ${formatNutritionNum(totals.protein)} g',
                      MealPlansTheme.proteinBg,
                      MealPlansTheme.proteinFg,
                    ),
                    if (_proteinCtrl.text.trim().isNotEmpty) ...[
                      const SizedBox(width: 6),
                      _totalPill(
                        'Target Protein: ${_proteinCtrl.text.trim()} g',
                        MealPlansTheme.paleSage,
                        MealPlansTheme.forestGreen,
                      ),
                    ],
                    const SizedBox(width: 6),
                    _totalPill(
                      'Carbs: ${formatNutritionNum(totals.carbs)} g',
                      MealPlansTheme.carbsBg,
                      MealPlansTheme.carbsFg,
                    ),
                    const SizedBox(width: 6),
                    _totalPill(
                      'Fat: ${formatNutritionNum(totals.fats)} g',
                      MealPlansTheme.fatBg,
                      MealPlansTheme.fatFg,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            children: [
              if (!_sameMealsForAllDays && activeOrderedDays.isNotEmpty) ...[
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: activeOrderedDays.map((day) {
                      final selected = _activeDayTab == day;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          key: ValueKey('builder_meal_day_$day'),
                          label: Text(day),
                          selected: selected,
                          showCheckmark: false,
                          selectedColor: MealPlansTheme.forestGreen,
                          backgroundColor: MealPlansTheme.cardWhite,
                          side: BorderSide(
                            color: selected
                                ? MealPlansTheme.forestGreen
                                : MealPlansTheme.sageBorder,
                          ),
                          labelStyle: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: selected
                                ? Colors.white
                                : MealPlansTheme.darkText,
                          ),
                          onSelected: (_) =>
                              setState(() => _activeDayTab = day),
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              for (var mIdx = 0; mIdx < meals.length; mIdx++)
                _buildMealSectionCard(meals, mIdx),
              OutlinedButton.icon(
                onPressed: () {
                  setState(() {
                    meals.add(
                      _MealSectionDraft.create(
                        mealType: 'SNACK',
                        time: '16:00',
                      ),
                    );
                  });
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: MealPlansTheme.forestGreen,
                  side: const BorderSide(color: MealPlansTheme.forestGreen),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.add_rounded),
                label: const Text(
                  'Add meal section',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMealSectionCard(List<_MealSectionDraft> meals, int mIdx) {
    final meal = meals[mIdx];
    final typeOptions = [
      for (final t in [
        ...kDefaultMealTypes,
        if (!kDefaultMealTypes.contains(meal.mealType)) meal.mealType,
      ])
        MealSelectOption(t, mealTypeLabel(t)),
    ];
    final json = meal.toJson();
    final items = (json['items'] as List).whereType<Map>().toList();
    double sum(String k) =>
        items.fold<double>(0, (t, i) => t + parseMealNum(i[k]));
    final summary =
        '${items.length} item${items.length == 1 ? '' : 's'} · ${formatNutritionNum(sum('calories'))} kcal · ${formatNutritionNum(sum('protein'))} g protein';

    Widget action(
      IconData icon,
      String tip,
      VoidCallback onTap, {
      Color? color,
      Key? key,
    }) => IconButton(
      key: key,
      tooltip: tip,
      visualDensity: VisualDensity.compact,
      onPressed: onTap,
      icon: Icon(icon, size: 19, color: color ?? MealPlansTheme.forestGreen),
    );

    return Container(
      key: ValueKey(meal.keyId),
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
      decoration: MealPlansTheme.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: MealSelectField(
                  key: ValueKey('meal_type_${meal.keyId}'),
                  title: 'Meal type',
                  icon: Icons.restaurant_rounded,
                  dense: true,
                  value: meal.mealType,
                  options: typeOptions,
                  customHint: 'e.g. Midnight Snack',
                  onChanged: (v) => setState(() => meal.mealType = v),
                ),
              ),
              const SizedBox(width: 8),
              Material(
                color: MealPlansTheme.paleSage,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  key: ValueKey('meal_time_${meal.keyId}'),
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => _pickTime(meal),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 42),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.schedule_rounded,
                            size: 17,
                            color: MealPlansTheme.forestGreen,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            meal.timeCtrl.text.trim().isEmpty
                                ? 'Time'
                                : meal.timeCtrl.text.trim(),
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: MealPlansTheme.forestGreen,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  summary,
                  maxLines: 2,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: MealPlansTheme.mutedText,
                  ),
                ),
              ),
              action(Icons.copy_rounded, 'Copy meal', () => _copyMeal(meal)),
              if (_localCopiedMealBlock != null)
                action(
                  Icons.content_paste_rounded,
                  'Paste meal',
                  () => _pasteMeal(meal),
                ),
              action(
                Icons.control_point_duplicate_rounded,
                'Duplicate meal section',
                () {
                  setState(() => meals.insert(mIdx + 1, meal.copy()));
                },
                key: ValueKey('meal_duplicate_${meal.keyId}'),
              ),
              if (meals.length > 1)
                action(Icons.delete_outline_rounded, 'Remove meal section', () {
                  setState(() {
                    meals[mIdx].dispose();
                    meals.removeAt(mIdx);
                  });
                }, color: MealPlansTheme.danger),
            ],
          ),
          const Divider(height: 14, color: MealPlansTheme.sageBorder),
          for (var iIdx = 0; iIdx < meal.items.length; iIdx++)
            _buildFoodItemEditor(meal, mIdx, iIdx),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: ValueKey('meal_add_food_${meal.keyId}'),
              onPressed: () =>
                  setState(() => meal.items.add(_MealItemDraft.empty())),
              icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
              label: const Text(
                'Add food item',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              style: TextButton.styleFrom(
                foregroundColor: MealPlansTheme.forestGreen,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// "1 bowl" etc. from the linked food library item, if any.
  String _servingLabel(_MealItemDraft item) {
    final name = item.nameCtrl.text.trim().toLowerCase();
    for (final f in widget.foodLibrary.whereType<Map>()) {
      final id = (f['_id'] ?? f['id'])?.toString();
      final matches =
          (item.foodId != null &&
              item.foodId!.isNotEmpty &&
              id == item.foodId) ||
          (name.isNotEmpty &&
              (f['name'] ?? '').toString().trim().toLowerCase() == name);
      if (matches) {
        final food = Map<String, dynamic>.from(f);
        final explicit = (food['servingSize'] ?? '').toString().trim();
        if (explicit.isNotEmpty) return explicit;
        final sv = resolveInitialFoodServing(food);
        return formatFoodQuantity(sv.quantity, sv.unit);
      }
    }
    return 'serving';
  }

  Widget _miniField(
    TextEditingController c,
    String label, {
    Key? key,
    ValueChanged<String>? onChanged,
    bool numeric = true,
    String? hint,
  }) => TextFormField(
    key: key,
    controller: c,
    keyboardType: numeric
        ? const TextInputType.numberWithOptions(decimal: true)
        : TextInputType.text,
    onChanged: onChanged ?? (_) => setState(() {}),
    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
    decoration: MealPlansTheme.inputDecoration(hintText: hint ?? '0').copyWith(
      labelText: label,
      labelStyle: const TextStyle(
        fontSize: 12.5,
        color: MealPlansTheme.mutedText,
      ),
      floatingLabelBehavior: FloatingLabelBehavior.always,
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
    ),
  );

  Widget _itemCore(
    _MealItemDraft item,
    String key, {
    required bool isAlt,
    VoidCallback? onRemove,
    int? number,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            if (number != null) ...[
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isAlt
                      ? MealPlansTheme.kcalBg
                      : MealPlansTheme.paleSage,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  isAlt ? 'or' : '$number',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: isAlt
                        ? MealPlansTheme.kcalFg
                        : MealPlansTheme.forestGreen,
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: TextFormField(
                key: ValueKey('food_name_$key'),
                controller: item.nameCtrl,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                ),
                decoration: MealPlansTheme.inputDecoration(
                  hintText: isAlt
                      ? 'Alternative food'
                      : 'Search food library or type a food',
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    size: 19,
                    color: MealPlansTheme.mutedText,
                  ),
                ),
                onChanged: (v) => _onFoodSearch(v, key),
              ),
            ),
            if (onRemove != null)
              IconButton(
                tooltip: isAlt ? 'Remove alternative' : 'Remove food item',
                visualDensity: VisualDensity.compact,
                onPressed: onRemove,
                icon: Icon(
                  isAlt ? Icons.close_rounded : Icons.delete_outline_rounded,
                  size: 19,
                  color: MealPlansTheme.danger,
                ),
              ),
          ],
        ),
        if (_activeAutocompleteKey == key && _foodSuggestions.isNotEmpty)
          _buildSuggestionsBox(
            onSelect: (food) {
              setState(() {
                item.selectFood(food);
                _activeAutocompleteKey = null;
                _foodSuggestions = [];
              });
            },
          ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 78,
              child: _miniField(
                item.qtyCtrl,
                'Qty',
                key: ValueKey('food_qty_$key'),
                hint: '1',
                onChanged: (v) => setState(() => item.scaleForQuantity(v)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  '× ${_servingLabel(item)}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: MealPlansTheme.mutedText,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 92,
              child: _miniField(
                item.calCtrl,
                'kcal',
                key: ValueKey('food_kcal_$key'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _miniField(
                item.proCtrl,
                'Protein g',
                key: ValueKey('food_pro_$key'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(child: _miniField(item.carbsCtrl, 'Carbs g')),
            const SizedBox(width: 8),
            Expanded(child: _miniField(item.fatsCtrl, 'Fat g')),
          ],
        ),
      ],
    );
  }

  Widget _buildFoodItemEditor(_MealSectionDraft meal, int mIdx, int iIdx) {
    final item = meal.items[iIdx];
    final key = 'm${mIdx}_i$iIdx';
    final hasDetails =
        item.notesCtrl.text.trim().isNotEmpty ||
        item.linkCtrl.text.trim().isNotEmpty;
    final open = _openItemDetails.contains(item) || hasDetails;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(10, 10, 6, 4),
      decoration: BoxDecoration(
        color: MealPlansTheme.warmOffWhite,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: MealPlansTheme.sageBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: _itemCore(
              item,
              key,
              isAlt: false,
              number: iIdx + 1,
              onRemove: meal.items.length > 1
                  ? () => setState(() {
                      meal.items[iIdx].dispose();
                      meal.items.removeAt(iIdx);
                    })
                  : null,
            ),
          ),
          if (open) ...[
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: _miniField(
                item.notesCtrl,
                'Cooking instructions',
                key: ValueKey('food_notes_$key'),
                numeric: false,
                hint: 'e.g. Use minimal oil',
              ),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: _miniField(
                item.linkCtrl,
                'Recipe URL',
                key: ValueKey('food_link_$key'),
                numeric: false,
                hint: 'https://…',
              ),
            ),
          ],
          for (var aIdx = 0; aIdx < item.alternatives.length; aIdx++)
            _buildAlternativeEditor(item, mIdx, iIdx, aIdx),
          Wrap(
            spacing: 2,
            children: [
              if (!hasDetails)
                TextButton.icon(
                  key: ValueKey('food_details_toggle_$key'),
                  onPressed: () => setState(
                    () => open
                        ? _openItemDetails.remove(item)
                        : _openItemDetails.add(item),
                  ),
                  icon: Icon(
                    open ? Icons.expand_less_rounded : Icons.menu_book_outlined,
                    size: 16,
                  ),
                  label: Text(
                    open ? 'Hide instructions' : 'Instructions & recipe',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  style: TextButton.styleFrom(
                    foregroundColor: MealPlansTheme.forestGreen,
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              TextButton.icon(
                key: ValueKey('food_add_alt_$key'),
                onPressed: () => setState(
                  () => item.alternatives.add(_MealItemDraft.empty()),
                ),
                icon: const Icon(Icons.alt_route_rounded, size: 16),
                label: const Text(
                  'Add alternative',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
                style: TextButton.styleFrom(
                  foregroundColor: MealPlansTheme.kcalFg,
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAlternativeEditor(
    _MealItemDraft parent,
    int mIdx,
    int iIdx,
    int aIdx,
  ) {
    final alt = parent.alternatives[aIdx];
    final key = 'm${mIdx}_i${iIdx}_a$aIdx';
    return Container(
      margin: const EdgeInsets.only(top: 10, right: 4),
      padding: const EdgeInsets.fromLTRB(10, 10, 6, 10),
      decoration: BoxDecoration(
        color: MealPlansTheme.otherBg.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: MealPlansTheme.kcalBg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _itemCore(
            alt,
            key,
            isAlt: true,
            number: aIdx + 1,
            onRemove: () => setState(() {
              alt.dispose();
              parent.alternatives.removeAt(aIdx);
            }),
          ),
          const SizedBox(height: 10),
          _miniField(alt.notesCtrl, 'Notes', numeric: false, hint: 'Optional'),
          const SizedBox(height: 10),
          _miniField(
            alt.linkCtrl,
            'Recipe URL',
            numeric: false,
            hint: 'https://…',
          ),
        ],
      ),
    );
  }

  Widget _buildSuggestionsBox({
    required void Function(Map<String, dynamic> food) onSelect,
  }) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Material(
        color: MealPlansTheme.cardWhite,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: const BorderSide(color: MealPlansTheme.sageBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: _foodSuggestions.map((f) {
            final food = Map<String, dynamic>.from(f as Map);
            return ListTile(
              dense: true,
              title: Text(
                (food['name'] ?? '').toString(),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              trailing: Text(
                '${food['calories'] ?? 0} kcal',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: MealPlansTheme.forestGreen,
                ),
              ),
              onTap: () => onSelect(food),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _responsivePair({required Widget left, required Widget right}) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 300) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [left, const SizedBox(height: 10), right],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: left),
            const SizedBox(width: 10),
            Expanded(child: right),
          ],
        );
      },
    );
  }

  Widget _totalPill(String text, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }
}
