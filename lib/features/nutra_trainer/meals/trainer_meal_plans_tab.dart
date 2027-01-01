import 'package:nutraite/core/brand/brand.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/services/org_features_service.dart';
import '../../nutra_admin/meal_plan_pdf.dart';
import 'package:nutraite/core/extensions/string_extension.dart';
import 'package:nutraite/core/providers/auth_provider.dart';
import 'package:provider/provider.dart';

class TrainerMealPlansTab extends StatefulWidget {
  const TrainerMealPlansTab({super.key});

  @override
  State<TrainerMealPlansTab> createState() => _TrainerMealPlansTabState();
}

class _TrainerMealPlansTabState extends State<TrainerMealPlansTab> {
  static const _teal = Color(BrandHex.staff);

  bool? _featureEnabled;
  String _view = 'library'; // 'library' or 'create'
  int _activeStep = 1;
  bool _isLoading = true;
  bool _isGridMode = true;

  List<dynamic> _plans = [];
  List<dynamic> _foodLibrary = [];
  List<dynamic> _members = [];
  // Matches web's NutraCreatePlan.jsx base goal list exactly; custom org
  // goals fetched from the API are merged in on top, never replace this.
  List<dynamic> _goals = [
    {'value': 'weight_loss', 'name': 'Weight Loss'},
    {'value': 'weight_gain', 'name': 'Weight Gain'},
    {'value': 'muscle_building', 'name': 'Muscle Building'},
    {'value': 'general_health', 'name': 'General Fitness'},
  ];
  String _searchQuery = '';
  String _goalFilter = '';

  // Form State
  final _formKey = GlobalKey<FormState>();
  String _planName = '';
  String _selectedGoal = 'weight_loss';
  String _customGoal = '';
  bool _isAddingGoal = false;
  String _targetCalories = '2000';
  String _targetProtein = '150';
  String _targetCarbs = '200';
  String _targetFats = '65';
  String _durationDays = '28';
  List<String> _activeDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  bool _sameMealsForAllDays = true;
  String _notes = '';
  String _description = '';
  List<Map<String, dynamic>> _meals = [];
  Map<String, List<Map<String, dynamic>>> _dailyMeals = {};
  String _activeDayTab = 'Mon';

  dynamic _editingPlan;
  Map<String, dynamic>? _copiedPlan;
  Map<String, dynamic>? _copiedMealBlock;

  final List<String> _dayOrder = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  @override
  void initState() {
    super.initState();
    _checkFeature();
  }

  Future<void> _checkFeature() async {
    final features = await OrgFeaturesService.getFeatures();
    if (mounted) setState(() => _featureEnabled = features['defaultMealPlans'] ?? true);
    if (_featureEnabled != false) _loadAllData();
  }

  Future<void> _loadAllData() async {
    setState(() => _isLoading = true);
    await Future.wait([
      _fetchPlans(),
      _fetchFoodLibrary(),
      _fetchMembers(),
      _fetchGoals(),
    ]);
    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _fetchPlans() async {
    try {
      dynamic res;
      // Mirror the web client: always prefer the macro-resolved endpoints
      // (mapMealItemWithResolvedMacros on the backend backfills protein/
      // carbs/fats from the food library and only falls back to the raw
      // `/admin/plans` CRUD listing — which skips that resolution entirely
      // and produces "Food Item" / 0g macros — if both active-plan calls fail.
      try {
        res = await ApiService.get(ApiConstants.nutraTrainerActiveMealPlans, queryParams: {'module': 'nutra'});
        debugPrint('Fetched trainer active plans: status ${res?.statusCode}');
      } catch (e) {
        debugPrint('Trainer active plans failed: $e. Trying admin active plans...');
        try {
          res = await ApiService.get(ApiConstants.nutraAdminActiveMealPlans, queryParams: {'module': 'nutra'});
          debugPrint('Fetched admin active plans: status ${res?.statusCode}');
        } catch (e2) {
          debugPrint('Admin active plans failed: $e2. Trying raw admin plans...');
          res = await ApiService.get(ApiConstants.nutraMealPlansAdmin);
          debugPrint('Fetched admin plans: status ${res?.statusCode}, success ${res?.data?['success']}');
        }
      }

      if (res != null && res.data['success'] == true) {
        final rawData = res.data['data'] ?? res.data['plans'] ?? [];
        final List planList = rawData is List ? rawData : (rawData is Map ? [rawData] : []);
        final List normalizedList = planList.map((p) {
          final map = Map<String, dynamic>.from(p);
          if (map['id'] != null && map['_id'] == null) {
            map['_id'] = map['id'].toString();
          }
          if (map['_id'] != null && map['id'] == null) {
            map['id'] = map['_id'].toString();
          }
          return map;
        }).toList();
        setState(() {
          _plans = normalizedList;
        });
        debugPrint('Plans loaded successfully: ${_plans.length} items');
      } else {
        debugPrint('Failed to fetch plans or success is false: res=$res');
      }
    } catch (e, stack) {
      debugPrint('Error fetching meal plans: $e\n$stack');
    }
  }


  Future<void> _fetchFoodLibrary() async {
    try {
      final res = await ApiService.get(ApiConstants.nutraFoodLibrary);
      if (res.data['success'] == true) {
        setState(() => _foodLibrary = res.data['data'] ?? []);
      }
    } catch (e) {
      debugPrint('Error fetching food library: $e');
    }
  }


  Future<void> _fetchMembers() async {
    try {
      final res = await ApiService.get(ApiConstants.nutraTrainerClients);
      setState(() => _members = res.data['data'] ?? res.data ?? []);
    } catch (e) {
      debugPrint('Error fetching clients: $e');
    }
  }


  /// Mirrors web's NutraCreatePlan.jsx `fetchGoals`: the backend's
  /// NutraPlanGoal schema only stores `name` (no `value`), so `value` is
  /// derived client-side the same way web does. Custom org goals are merged
  /// into the fixed base list — never replace it — and a goal whose derived
  /// value collides with an existing one is skipped, which also guarantees
  /// no duplicate dropdown values (the cause of a DropdownButtonFormField crash).
  Future<void> _fetchGoals() async {
    try {
      dynamic res;
      try {
        res = await ApiService.get(ApiConstants.nutraPlanGoalsAdmin);
      } catch (_) {
        res = await ApiService.get(ApiConstants.nutraPlanGoalsTrainer);
      }
      if (res.data['success'] == true && res.data['data'] is List) {
        final customGoals = <Map<String, String>>[];
        for (final g in (res.data['data'] as List)) {
          final name = (g is Map ? g['name'] : null)?.toString().trim() ?? '';
          if (name.isEmpty) continue;
          customGoals.add({
            'value': name.toLowerCase().replaceAll(RegExp(r'\s+'), '_'),
            'name': name,
          });
        }
        if (mounted) {
          setState(() {
            for (final cg in customGoals) {
              if (!_goals.any((b) => b['value'] == cg['value'])) {
                _goals.add(cg);
              }
            }
          });
        }
      }
    } catch (e) {
      debugPrint('Failed to load custom goals: $e');
    }
  }

  /// Mirrors web's `handleAddGoal`: saves an org-specific custom goal, then
  /// selects it immediately.
  Future<void> _addGoal() async {
    final name = _customGoal.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Goal name cannot be empty'), backgroundColor: Colors.red));
      return;
    }
    try {
      dynamic res;
      try {
        res = await ApiService.post(ApiConstants.nutraPlanGoalsAdmin, data: {'name': name});
      } catch (_) {
        res = await ApiService.post(ApiConstants.nutraPlanGoalsTrainer, data: {'name': name});
      }
      if (res.data['success'] != true) {
        throw Exception(res.data['message'] ?? 'Failed to add goal');
      }
      final savedName = (res.data['data']?['name'] ?? name).toString();
      final newGoal = {
        'value': savedName.toLowerCase().replaceAll(RegExp(r'\s+'), '_'),
        'name': savedName,
      };
      setState(() {
        if (!_goals.any((g) => g['value'] == newGoal['value'])) _goals.add(newGoal);
        _selectedGoal = newGoal['value']!;
        _customGoal = '';
        _isAddingGoal = false;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('New goal added successfully!'), backgroundColor: Colors.green));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to add goal: $e'), backgroundColor: Colors.red));
      }
    }
  }

  void _resetForm() {
    setState(() {
      _planName = '';
      _selectedGoal = 'weight_loss';
      _customGoal = '';
      _isAddingGoal = false;
      _targetCalories = '2000';
      _targetProtein = '150';
      _targetCarbs = '200';
      _targetFats = '65';
      _durationDays = '28';
      _activeDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
      _sameMealsForAllDays = true;
      _notes = '';
      _description = '';
      _meals = [
        {'id': 1, 'mealType': 'BREAKFAST', 'time': '08:00', 'items': [{'name': '', 'quantity': '', 'calories': '', 'protein': '', 'carbs': '', 'fats': '', 'alternatives': []}]},
        {'id': 2, 'mealType': 'LUNCH', 'time': '13:00', 'items': [{'name': '', 'quantity': '', 'calories': '', 'protein': '', 'carbs': '', 'fats': '', 'alternatives': []}]},
        {'id': 3, 'mealType': 'DINNER', 'time': '19:30', 'items': [{'name': '', 'quantity': '', 'calories': '', 'protein': '', 'carbs': '', 'fats': '', 'alternatives': []}]},
      ];
      _dailyMeals = {};
      _activeStep = 1;
      _editingPlan = null;
      _view = 'library';
    });
  }

  void _startCreate() {
    _resetForm();
    setState(() => _view = 'create');
  }

  void _editPlan(dynamic plan) {
    setState(() {
      _editingPlan = plan;
      _planName = plan['name'] ?? '';
      _selectedGoal = plan['goal'] ?? 'weight_loss';
      _targetCalories = (plan['targetCalories'] ?? 2000).toString();
      _targetProtein = (plan['targetProtein'] ?? 150).toString();
      _targetCarbs = (plan['targetCarbs'] ?? 200).toString();
      _targetFats = (plan['targetFats'] ?? 65).toString();
      _durationDays = (plan['durationNumberOfDays'] ?? plan['durationDays'] ?? 28).toString();
      _activeDays = List<String>.from(plan['activeDays'] ?? ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']);
      _sameMealsForAllDays = plan['sameMealsForAllDays'] ?? true;
      _description = plan['description'] ?? '';
      _notes = plan['notes'] ?? '';

      if (_sameMealsForAllDays) {
        final rawMeals = plan['meals'] as List? ?? [];
        _meals = rawMeals.map<Map<String, dynamic>>((m) => Map<String, dynamic>.from(m)).toList();
      } else {
        final Map rawDaily = plan['dailyMeals'] ?? {};
        _dailyMeals = {};
        rawDaily.forEach((k, v) {
          if (v is List) {
            _dailyMeals[k.toString()] = v.map<Map<String, dynamic>>((m) => Map<String, dynamic>.from(m)).toList();
          }
        });
      }

      _activeDayTab = _activeDays.isNotEmpty ? _activeDays[0] : 'Mon';
      _activeStep = 1;
      _view = 'create';
    });
  }

  /// Stages [plan] for pasting elsewhere. Mirrors the web "Copy Plan" action:
  /// data is only staged here — nothing is applied until [_pastePlan] runs.
  void _copyPlan(dynamic plan) {
    setState(() => _copiedPlan = Map<String, dynamic>.from(plan as Map));
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('Plan copied! Tap the paste icon to use it in a new plan.'),
      backgroundColor: _teal,
    ));
  }

  /// Applies the staged [_copiedPlan] to the form. Only runs when the user
  /// explicitly taps Paste — copying never auto-fills the form.
  void _pastePlan() {
    final p = _copiedPlan;
    if (p == null) return;
    // Deep-clone nested meal data so editing the pasted plan can't mutate
    // the original plan still sitting in `_plans`.
    final clone = jsonDecode(jsonEncode(p)) as Map<String, dynamic>;
    setState(() {
      _planName = clone['name'] != null ? '${clone['name']} - Copied' : _planName;
      _selectedGoal = clone['goal'] ?? _selectedGoal;
      _targetCalories = (clone['targetCalories'] ?? _targetCalories).toString();
      _targetProtein = (clone['targetProtein'] ?? _targetProtein).toString();
      _targetCarbs = (clone['targetCarbs'] ?? _targetCarbs).toString();
      _targetFats = (clone['targetFats'] ?? _targetFats).toString();
      _durationDays = (clone['durationNumberOfDays'] ?? clone['durationNumberOfWeeks'] ?? _durationDays).toString();
      if (clone['activeDays'] is List) _activeDays = List<String>.from(clone['activeDays']);
      _description = clone['description'] ?? _description;
      _notes = clone['notes'] ?? _notes;
      _sameMealsForAllDays = clone['sameMealsForAllDays'] != false;

      if (_sameMealsForAllDays) {
        final rawMeals = clone['meals'] as List? ?? [];
        _meals = rawMeals.map<Map<String, dynamic>>((m) => Map<String, dynamic>.from(m)).toList();
      } else {
        final Map rawDaily = clone['dailyMeals'] ?? {};
        _dailyMeals = {};
        rawDaily.forEach((k, v) {
          if (v is List) {
            _dailyMeals[k.toString()] = v.map<Map<String, dynamic>>((m) => Map<String, dynamic>.from(m)).toList();
          }
        });
      }
      _activeDayTab = _activeDays.isNotEmpty ? _activeDays[0] : 'Mon';
    });
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Plan data pasted successfully!'), backgroundColor: Colors.green));
  }

  Future<void> _downloadPlanPdf(dynamic plan) async {
    try {
      await MealPlanPdf.downloadServerPdf(Map<String, dynamic>.from(plan as Map), isTrainer: true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to generate PDF: $e')));
      }
    }
  }

  /// Stages [meal]'s food items for pasting into another meal block,
  /// mirroring web's "Copy Meal Block" / "Paste Meal Items" pair.
  void _copyMealBlock(Map<String, dynamic> meal) {
    setState(() => _copiedMealBlock = {'items': jsonDecode(jsonEncode(meal['items'] ?? []))});
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('Meal block copied! Tap the paste icon on any meal to use it.'),
      backgroundColor: _teal,
    ));
  }

  /// Applies the staged meal block's items into the meal block at [mIdx] of
  /// [targetList]. Only runs when the user explicitly taps Paste.
  void _pasteMealBlock(List<Map<String, dynamic>> targetList, int mIdx) {
    final copied = _copiedMealBlock;
    if (copied == null) return;
    final items = (jsonDecode(jsonEncode(copied['items'] ?? [])) as List)
        .map<Map<String, dynamic>>((e) => Map<String, dynamic>.from(e))
        .toList();
    setState(() => targetList[mIdx]['items'] = items);
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Meal contents pasted successfully!'), backgroundColor: Colors.green));
  }

  Future<void> _savePlan() async {
    final payload = {
      'name': _planName,
      'goal': _selectedGoal,
      'targetCalories': int.tryParse(_targetCalories) ?? 2000,
      'targetProtein': int.tryParse(_targetProtein) ?? 150,
      'targetCarbs': int.tryParse(_targetCarbs) ?? 200,
      'targetFats': int.tryParse(_targetFats) ?? 65,
      'durationNumberOfDays': int.tryParse(_durationDays) ?? 28,
      'activeDays': _activeDays,
      'sameMealsForAllDays': _sameMealsForAllDays,
      'description': _description,
      'notes': _notes,
      'meals': _sameMealsForAllDays ? _meals : [],
      'dailyMeals': !_sameMealsForAllDays ? _dailyMeals : {},
    };

    try {
      setState(() => _isLoading = true);
      if (_editingPlan != null && _editingPlan['_id'] != null && !_editingPlan['_id'].toString().startsWith('plan_')) {
        await ApiService.put(ApiConstants.nutraDeleteMealPlan(_editingPlan['_id']), data: payload);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Meal plan updated successfully'), backgroundColor: Colors.green));
      } else if (_editingPlan != null && _editingPlan['_id'].toString().startsWith('plan_')) {
        setState(() {
          _editingPlan['name'] = _planName;
          _editingPlan['targetCalories'] = int.tryParse(_targetCalories) ?? 2000;
          _editingPlan['description'] = _description;
        });
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Meal plan updated successfully'), backgroundColor: Colors.green));
      } else {
        await ApiService.post(ApiConstants.nutraMealPlansAdmin, data: payload);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Meal plan created successfully'), backgroundColor: Colors.green));
      }
      _resetForm();
      await _fetchPlans();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error saving meal plan: $e')));
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _deletePlan(dynamic plan) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('Delete Meal Plan', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0f172a))),
        content: Text('Are you sure you want to delete "${plan['name']}"?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel', style: TextStyle(color: Color(0xFF64748b)))),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        if (!plan['_id'].toString().startsWith('plan_')) {
          await ApiService.delete(ApiConstants.nutraDeleteMealPlan(plan['_id']));
        }
        setState(() {
          _plans.removeWhere((p) => p['_id'] == plan['_id']);
        });
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Meal plan deleted successfully!'), backgroundColor: Colors.green));
      } catch (e) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error deleting meal plan: $e')));
      }
    }
  }

  Widget _buildAssignedMembersSection(dynamic plan) {
    final List assigned = plan['assignedMembers'] is List ? plan['assignedMembers'] : [];
    if (assigned.isEmpty) {
      return Text('No members assigned'.t, style: TextStyle(fontSize: 11, color: Color(0xFF94a3b8), fontWeight: FontWeight.w600));
    }
    final int maxToShow = 3;
    final List displayList = assigned.take(maxToShow).toList();
    final int overflow = assigned.length - maxToShow;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: (displayList.length * 20.0) + (overflow > 0 ? 24.0 : 0.0),
          height: 28,
          child: Stack(
            children: [
              for (int i = 0; i < displayList.length; i++)
                Positioned(
                  left: i * 18.0,
                  child: CircleAvatar(
                    radius: 14,
                    backgroundColor: _teal.withValues(alpha: 0.15),
                    child: Text(
                      (displayList[i]['name'] ?? displayList[i]['memberName'] ?? 'M')[0].toUpperCase(),
                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: _teal),
                    ),
                  ),
                ),
              if (overflow > 0)
                Positioned(
                  left: displayList.length * 18.0,
                  child: CircleAvatar(
                    radius: 14,
                    backgroundColor: const Color(0xFFf1f5f9),
                    child: Text(
                      '+$overflow',
                      style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFF64748b)),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text('${assigned.length} assigned', style: const TextStyle(fontSize: 11, color: Color(0xFF64748b), fontWeight: FontWeight.bold)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    if (_featureEnabled == null) return const Center(child: CircularProgressIndicator(color: _teal));
    if (_featureEnabled == false) return _buildFeatureDisabled('Default Meal Plans');
    if (_isLoading && _plans.isEmpty) return const Center(child: CircularProgressIndicator(color: _teal));
    return _view == 'library' ? _buildLibraryView() : _buildCreateView();
  }

  Widget _buildFeatureDisabled(String name) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(color: const Color(0xFFf1f5f9), shape: BoxShape.circle),
              child: const Icon(Icons.lock_outline_rounded, size: 48, color: Color(0xFF94a3b8)),
            ),
            const SizedBox(height: 20),
            Text('$name Disabled', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFF1e293b))),
            SizedBox(height: 8),
            Text('This feature has been disabled by your organization administrator.'.t,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: Color(0xFF64748b)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLibraryView() {
    final filtered = _plans.where((p) {
      final matchSearch = (p['name'] ?? '').toString().toLowerCase().contains(_searchQuery.toLowerCase());
      final matchGoal = _goalFilter.isEmpty || p['goal'] == _goalFilter;
      return matchSearch && matchGoal;
    }).toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Meal Plan Templates', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Color(0xFF0f172a)), maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 2),
                    Text('${filtered.length} plans ready for client deployment', style: const TextStyle(fontSize: 13, color: Color(0xFF64748b)), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Row(
                children: [
                  Container(
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFe2e8f0))),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: Icon(Icons.grid_view_rounded, size: 20, color: _isGridMode ? _teal : const Color(0xFF94a3b8)),
                          onPressed: () => setState(() => _isGridMode = true),
                        ),
                        IconButton(
                          icon: Icon(Icons.view_list_rounded, size: 20, color: !_isGridMode ? _teal : const Color(0xFF94a3b8)),
                          onPressed: () => setState(() => _isGridMode = false),
                        ),
                      ],
                    ),
                  ),
                  if (_copiedPlan != null) ...[
                    const SizedBox(width: 12),
                    Tooltip(
                      message: 'Paste copied plan',
                      child: IconButton(
                        icon: const Icon(Icons.content_paste_rounded, color: _teal),
                        onPressed: () {
                          _startCreate();
                          _pastePlan();
                        },
                      ),
                    ),
                  ],
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    onPressed: _startCreate,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Create Plan', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _teal,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      elevation: 0,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 24),

          // Filters Bar
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), border: Border.all(color: const Color(0xFFe2e8f0))),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    onChanged: (v) => setState(() => _searchQuery = v),
                    style: const TextStyle(fontSize: 14, color: Color(0xFF0f172a)),
                    decoration: const InputDecoration(
                      hintText: 'Search meal plans...',
                      hintStyle: TextStyle(color: Color(0xFF94a3b8), fontSize: 14),
                      prefixIcon: Icon(Icons.search_rounded, color: Color(0xFF94a3b8), size: 20),
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
                Container(width: 1, height: 28, color: const Color(0xFFe2e8f0), margin: const EdgeInsets.symmetric(horizontal: 12)),
                DropdownButton<String>(
                  value: (_goalFilter.isEmpty || !_goals.any((g) => g['value'].toString() == _goalFilter)) ? null : _goalFilter,
                  underline: const SizedBox(),
                  icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Color(0xFF64748b)),
                  hint: const Text('All Goals', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF64748b))),
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF0f172a)),
                  items: _goals.map((g) => DropdownMenuItem<String>(value: g['value'].toString(), child: Text(g['name'].toString()))).toList(),
                  onChanged: (v) => setState(() => _goalFilter = v ?? ''),
                ),
                if (_searchQuery.isNotEmpty || _goalFilter.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: Colors.redAccent, size: 20),
                    tooltip: 'Clear Filters',
                    onPressed: () => setState(() { _searchQuery = ''; _goalFilter = ''; }),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 24),

          // Grid / List
          filtered.isEmpty
              ? Container(
                  padding: const EdgeInsets.all(48),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(32), border: Border.all(color: const Color(0xFFe2e8f0))),
                  child: Center(
                    child: Column(
                      children: [
                        Icon(Icons.restaurant_menu_rounded, size: 64, color: Colors.grey.shade300),
                        const SizedBox(height: 16),
                        const Text('No Meal Plans Found', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF64748b))),
                        const SizedBox(height: 8),
                        const Text('Create your first professional nutrition plan to deploy to your clients.', style: TextStyle(fontSize: 13, color: Color(0xFF94a3b8)), textAlign: TextAlign.center),
                      ],
                    ),
                  ),
                )
              : _isGridMode
                  ? GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                        maxCrossAxisExtent: 380,
                        mainAxisExtent: 310,
                        crossAxisSpacing: 20,
                        mainAxisSpacing: 20,
                      ),
                      itemCount: filtered.length,
                      itemBuilder: (_, i) => _buildGridCard(filtered[i]),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 16),
                      itemBuilder: (_, i) => _buildListCard(filtered[i]),
                    ),
        ],
      ),
    );
  }

  Widget _buildGridCard(dynamic plan) {
    final int mealsCount = (plan['meals'] as List?)?.length ?? (plan['mealsCount'] ?? 3);
    final String goalStr = (plan['goal'] ?? 'general').toString().replaceAll('_', ' ').toUpperCase();

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: const Color(0xFFe2e8f0)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: const Color(BrandHex.staffTint), borderRadius: BorderRadius.circular(10)),
                child: Text(goalStr, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: _teal)),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.content_copy_rounded, size: 18, color: Color(0xFF64748b)),
                    tooltip: 'Copy Plan',
                    constraints: const BoxConstraints(),
                    padding: const EdgeInsets.all(4),
                    onPressed: () => _copyPlan(plan),
                  ),
                  IconButton(
                    icon: const Icon(Icons.edit_rounded, size: 18, color: Color(0xFF64748b)),
                    tooltip: 'Edit Plan',
                    constraints: const BoxConstraints(),
                    padding: const EdgeInsets.all(4),
                    onPressed: () => _editPlan(plan),
                  ),
                  IconButton(
                    icon: const Icon(Icons.download_rounded, size: 18, color: Color(0xFF64748b)),
                    tooltip: 'Download PDF',
                    constraints: const BoxConstraints(),
                    padding: const EdgeInsets.all(4),
                    onPressed: () => _downloadPlanPdf(plan),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_rounded, size: 18, color: Colors.redAccent),
                    tooltip: 'Delete Plan',
                    constraints: const BoxConstraints(),
                    padding: const EdgeInsets.all(4),
                    onPressed: () => _deletePlan(plan),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(plan['name'] ?? 'Meal Plan', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF0f172a)), maxLines: 2, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 8),
                Text(plan['description'] ?? 'Personalized client diet protocol', style: const TextStyle(fontSize: 12, color: Color(0xFF64748b)), maxLines: 2, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          const Divider(color: Color(0xFFf1f5f9)),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildMetricBadge(Icons.local_fire_department_rounded, '${plan['targetCalories'] ?? 2000} kcal'),
              _buildMetricBadge(Icons.restaurant_rounded, '$mealsCount Meals'),
              _buildMetricBadge(Icons.timer_rounded, '${plan['durationNumberOfDays'] ?? 28} Days'),
            ],
          ),
          const SizedBox(height: 12),
          _buildAssignedMembersSection(plan),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _showPreviewModal(plan),
                  style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 12), side: const BorderSide(color: Color(0xFFe2e8f0)), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                  child: const Text('Preview', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF475569))),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton(
                  onPressed: () => _showAssignModal(plan),
                  style: ElevatedButton.styleFrom(backgroundColor: _teal, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), elevation: 0),
                  child: const Text('Assign', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildListCard(dynamic plan) {
    final int mealsCount = (plan['meals'] as List?)?.length ?? (plan['mealsCount'] ?? 3);
    final String goalStr = (plan['goal'] ?? 'general').toString().replaceAll('_', ' ').toUpperCase();

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFe2e8f0)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 60, height: 60,
                decoration: BoxDecoration(color: const Color(BrandHex.staffTint), borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(BrandHex.staffTintStrong))),
                child: const Icon(Icons.restaurant_menu_rounded, color: _teal, size: 28),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: const Color(BrandHex.staffTint), borderRadius: BorderRadius.circular(10)), child: Text(goalStr, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: _teal))),
                    const SizedBox(height: 6),
                    Text(plan['name'] ?? 'Meal Plan', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF0f172a))),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('${plan['targetCalories'] ?? 2000} kcal', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: _teal)),
                  const SizedBox(height: 4),
                  Text('$mealsCount Meals • ${plan['durationNumberOfDays'] ?? 28} Days', style: const TextStyle(fontSize: 12, color: Color(0xFF64748b), fontWeight: FontWeight.bold)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(color: Color(0xFFf1f5f9)),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildAssignedMembersSection(plan),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  OutlinedButton(
                    onPressed: () => _showPreviewModal(plan),
                    style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12), side: const BorderSide(color: Color(0xFFe2e8f0)), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                    child: const Text('Preview', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF475569))),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton(
                    onPressed: () => _showAssignModal(plan),
                    style: ElevatedButton.styleFrom(backgroundColor: _teal, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), elevation: 0),
                    child: const Text('Assign', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  ),
                  const SizedBox(width: 10),
                  IconButton(icon: const Icon(Icons.content_copy_rounded, color: Color(0xFF64748b)), tooltip: 'Copy Plan', onPressed: () => _copyPlan(plan)),
                  IconButton(icon: const Icon(Icons.edit_rounded, color: Color(0xFF64748b)), tooltip: 'Edit', onPressed: () => _editPlan(plan)),
                  IconButton(icon: const Icon(Icons.download_rounded, color: Color(0xFF64748b)), tooltip: 'Download PDF', onPressed: () => _downloadPlanPdf(plan)),
                  IconButton(icon: const Icon(Icons.delete_rounded, color: Colors.redAccent), tooltip: 'Delete', onPressed: () => _deletePlan(plan)),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMetricBadge(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: const Color(0xFF94a3b8)),
        const SizedBox(width: 6),
        Text(text, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF475569))),
      ],
    );
  }

  void _showPreviewModal(dynamic plan) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _MealPlanPreviewModal(plan: plan),
    );
  }

  void _showAssignModal(dynamic plan) {
    showDialog(
      context: context,
      builder: (_) => _MealAssignModal(
        plan: plan,
        members: _members,
        onAssign: (memberIds) async {
          try {
            await ApiService.post(ApiConstants.nutraAssignMealPlan, data: {
              'planId': plan['_id'] ?? plan['id'],
              'memberIds': memberIds,
            });
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Meal plan assigned successfully!'), backgroundColor: Colors.green));
            Navigator.pop(context);
            _fetchPlans();
          } catch (e) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error assigning meal plan: $e')));
          }
        },
      ),
    );
  }

  // CREATE VIEW WIZARD
  Widget _buildCreateView() {
    return Column(
      children: [
        _buildWizardHeader(),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: _activeStep == 1 ? _buildStep1() : (_activeStep == 2 ? _buildStep2() : _buildStep3()),
          ),
        ),
        _buildWizardFooter(),
      ],
    );
  }

  Widget _buildWizardHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 24),
      decoration: BoxDecoration(color: Colors.white, border: Border(bottom: BorderSide(color: Colors.grey.shade100))),
      child: Row(
        children: [
          IconButton(onPressed: _resetForm, icon: const Icon(Icons.arrow_back_rounded, color: Color(0xFF0f172a))),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_editingPlan != null ? 'Edit Meal Plan' : 'New Meal Plan', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 20, color: Color(0xFF0f172a))),
                const SizedBox(height: 2),
                const Text('', style: TextStyle(fontSize: 12, color: Color(0xFF64748b))),
              ],
            ),
          ),
          Row(
            children: [1, 2, 3].map((s) {
              bool active = _activeStep == s;
              bool done = _activeStep > s;
              return Container(
                margin: const EdgeInsets.only(left: 10),
                width: 32, height: 32,
                decoration: BoxDecoration(
                  color: active ? _teal : (done ? const Color(BrandHex.staffTint) : Colors.white),
                  border: Border.all(color: active || done ? _teal : const Color(0xFFe2e8f0), width: 2),
                  shape: BoxShape.circle,
                ),
                child: Center(child: done ? const Icon(Icons.check_rounded, size: 16, color: _teal) : Text('$s', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: active ? Colors.white : const Color(0xFF94a3b8)))),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildWizardFooter() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: Colors.grey.shade100))),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          if (_activeStep > 1)
            OutlinedButton.icon(
              onPressed: () => setState(() => _activeStep--),
              icon: const Icon(Icons.arrow_back_rounded, size: 16),
              label: const Text('Back'),
              style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14), side: const BorderSide(color: Color(0xFFe2e8f0)), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
            )
          else
            const SizedBox(),
          ElevatedButton.icon(
            onPressed: () {
              if (_activeStep == 1 && !_formKey.currentState!.validate()) return;
              if (_activeStep < 3) {
                setState(() => _activeStep++);
              } else {
                _savePlan();
              }
            },
            icon: Icon(_activeStep == 3 ? Icons.check_circle_rounded : Icons.arrow_forward_rounded, size: 18),
            label: Text(_activeStep == 3 ? 'Save & Publish Plan' : 'Proceed to Step ${_activeStep + 1}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
            style: ElevatedButton.styleFrom(backgroundColor: _teal, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)), elevation: 0),
          ),
        ],
      ),
    );
  }

  Widget _buildStep1() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildTextField('Plan Name', 'e.g. 28-Day Fat Shredder Protocol', (v) => _planName = v, initial: _planName),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Primary Goal', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
              InkWell(
                onTap: () => setState(() => _isAddingGoal = !_isAddingGoal),
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
                  child: Row(mainAxisSize: MainAxisSize.min, children: const [
                    Icon(Icons.add_rounded, size: 14, color: _teal),
                    SizedBox(width: 2),
                    Text('ADD NEW', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: _teal, letterSpacing: 0.5)),
                  ]),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _isAddingGoal
              ? Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        initialValue: _customGoal,
                        autofocus: true,
                        style: const TextStyle(fontSize: 14, color: Color(0xFF0f172a), fontWeight: FontWeight.w600),
                        onChanged: (v) => _customGoal = v,
                        decoration: _inputDecoration('e.g. Marathon'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: _addGoal,
                      style: ElevatedButton.styleFrom(backgroundColor: _teal, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)), elevation: 0),
                      child: const Text('Save', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ],
                )
              : DropdownButtonFormField<String>(
                  isExpanded: true,
                  value: (_selectedGoal.isEmpty || !_goals.any((g) => g['value'].toString() == _selectedGoal)) ? null : _selectedGoal,
                  style: const TextStyle(fontSize: 14, color: Color(0xFF0f172a), fontWeight: FontWeight.w600),
                  icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Color(0xFF64748b)),
                  items: _goals.map((g) => DropdownMenuItem<String>(value: g['value'].toString(), child: Text(g['name'].toString()))).toList(),
                  onChanged: (v) => setState(() => _selectedGoal = v ?? ''),
                  decoration: _inputDecoration('Select Primary Goal'),
                ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(child: _buildTextField('Daily Calories (kcal)', 'e.g. 2100', (v) => _targetCalories = v, initial: _targetCalories, isNumber: true)),
              const SizedBox(width: 16),
              Expanded(child: _buildTextField('Duration (Days)', 'e.g. 28', (v) => _durationDays = v, initial: _durationDays, isNumber: true)),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(child: _buildTextField('Protein Target (g)', '150', (v) => _targetProtein = v, initial: _targetProtein, isNumber: true)),
              const SizedBox(width: 12),
              Expanded(child: _buildTextField('Carbs Target (g)', '200', (v) => _targetCarbs = v, initial: _targetCarbs, isNumber: true)),
              const SizedBox(width: 12),
              Expanded(child: _buildTextField('Fats Target (g)', '65', (v) => _targetFats = v, initial: _targetFats, isNumber: true)),
            ],
          ),
          const SizedBox(height: 28),
          const Text('ACTIVE TRAINING / FEEDING DAYS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF94a3b8), letterSpacing: 1.0)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: _dayOrder.map((d) {
              bool selected = _activeDays.contains(d);
              return FilterChip(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                label: Text(d, style: TextStyle(fontWeight: FontWeight.bold, color: selected ? _teal : const Color(0xFF475569))),
                selected: selected,
                onSelected: (v) {
                  setState(() {
                    if (v) _activeDays.add(d);
                    else _activeDays.remove(d);
                  });
                },
                backgroundColor: Colors.white,
                selectedColor: const Color(BrandHex.staffTint),
                checkmarkColor: _teal,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: selected ? _teal : const Color(0xFFe2e8f0))),
              );
            }).toList(),
          ),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: const Color(0xFFf8fafc), borderRadius: BorderRadius.circular(24), border: Border.all(color: const Color(0xFFf1f5f9))),
            child: SwitchListTile(
              title: const Text('Same Meals for All Selected Days', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF0f172a))),
              subtitle: const Text('Apply identical food block configurations across all scheduled days.', style: TextStyle(fontSize: 13, color: Color(0xFF64748b))),
              value: _sameMealsForAllDays,
              onChanged: (v) => setState(() => _sameMealsForAllDays = v),
              activeColor: _teal,
              contentPadding: EdgeInsets.zero,
            ),
          ),
          const SizedBox(height: 24),
          _buildTextField('Plan Notes / Directives', 'Provide specific instructions regarding meal timing, hydration targets, or cooking oils...', (v) => _description = v, initial: _description, maxLines: 3),
        ],
      ),
    );
  }

  Widget _buildStep2() {
    final List<String> daysToBuild = _sameMealsForAllDays ? ['master'] : (_activeDays.isEmpty ? ['Mon'] : _activeDays);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: daysToBuild.map((dayKey) {
        String label = dayKey == 'master' ? 'Global Daily Meal Blocks' : 'Day $dayKey Meal Blocks';
        final List<Map<String, dynamic>> mealBlocks = _sameMealsForAllDays ? _meals : (_dailyMeals[dayKey] ?? []);

        return Container(
          margin: const EdgeInsets.only(bottom: 28),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(32), border: Border.all(color: const Color(0xFFe2e8f0)), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 10, offset: const Offset(0, 4))]),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(24),
                child: Row(
                  children: [
                    Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: const Color(BrandHex.staffTint), borderRadius: BorderRadius.circular(16)), child: const Icon(Icons.restaurant_rounded, color: _teal, size: 24)),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(label, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: Color(0xFF0f172a))),
                          const SizedBox(height: 2),
                          Text(dayKey == 'master' ? 'Meals applied to every scheduled feeding day' : 'Meals configured for this specific day', style: const TextStyle(fontSize: 12, color: Color(0xFF64748b))),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(color: Color(0xFFf1f5f9), height: 1),
              if (mealBlocks.isEmpty)
                Padding(padding: const EdgeInsets.all(36), child: Center(child: Text('No meal blocks configured yet.', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.grey.shade400))))
              else
                ...mealBlocks.asMap().entries.map((entry) => _buildMealBlockEditor(entry.value, entry.key, dayKey, mealBlocks)),
              Padding(
                padding: const EdgeInsets.all(24),
                child: OutlinedButton.icon(
                  onPressed: () {
                    setState(() {
                      mealBlocks.add({
                        'id': DateTime.now().millisecondsSinceEpoch,
                        'mealType': 'SNACK',
                        'time': '16:00',
                        'items': [{'name': '', 'quantity': '', 'calories': '', 'protein': '', 'carbs': '', 'fats': '', 'alternatives': []}],
                      });
                      if (!_sameMealsForAllDays) _dailyMeals[dayKey] = mealBlocks;
                    });
                  },
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Add Meal Block (e.g. Post-Workout Snack)'),
                  style: OutlinedButton.styleFrom(minimumSize: const Size(double.infinity, 54), side: const BorderSide(color: _teal, width: 1.5), foregroundColor: _teal, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildMealBlockEditor(Map<String, dynamic> meal, int mIdx, String dayKey, List<Map<String, dynamic>> targetList) {
    final List items = meal['items'] ?? [];

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFf1f5f9)))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButton<String>(
                    value: ['BREAKFAST', 'LUNCH', 'DINNER', 'SNACK', 'PRE-WORKOUT', 'POST-WORKOUT'].contains(meal['mealType']) ? meal['mealType'] : 'SNACK',
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: Color(0xFF0f172a)),
                    underline: const SizedBox(),
                    icon: const Icon(Icons.keyboard_arrow_down_rounded, color: _teal),
                    items: ['BREAKFAST', 'LUNCH', 'DINNER', 'SNACK', 'PRE-WORKOUT', 'POST-WORKOUT'].map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                    onChanged: (v) => setState(() => meal['mealType'] = v ?? 'SNACK'),
                  ),
                  const SizedBox(width: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(color: const Color(0xFFf8fafc), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFe2e8f0))),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.access_time_rounded, size: 14, color: _teal),
                        const SizedBox(width: 6),
                        Text(meal['time'] ?? '12:00', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF0f172a))),
                      ],
                    ),
                  ),
                ],
              ),
              Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(
                  icon: const Icon(Icons.content_copy_rounded, size: 18, color: Color(0xFF64748b)),
                  tooltip: 'Copy Meal',
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  padding: EdgeInsets.zero,
                  onPressed: () => _copyMealBlock(meal),
                ),
                if (_copiedMealBlock != null)
                  IconButton(
                    icon: const Icon(Icons.content_paste_rounded, size: 18, color: _teal),
                    tooltip: 'Paste Meal Items',
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                    padding: EdgeInsets.zero,
                    onPressed: () => _pasteMealBlock(targetList, mIdx),
                  ),
                const SizedBox(width: 4),
                IconButton(
                  icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  padding: EdgeInsets.zero,
                  onPressed: () => setState(() => targetList.removeAt(mIdx)),
                ),
              ]),
            ],
          ),
          const SizedBox(height: 16),
          ...items.asMap().entries.map((itemEntry) {
            final item = itemEntry.value;
            final iIdx = itemEntry.key;
            final List alts = item['alternatives'] ?? [];

            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: const Color(0xFFf8fafc), borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFe2e8f0))),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextFormField(
                          initialValue: item['name'] ?? '',
                          onChanged: (v) => item['name'] = v,
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                          decoration: InputDecoration(hintText: 'Food Item (e.g. Scrambled Egg Whites)', hintStyle: const TextStyle(color: Color(0xFF94a3b8), fontSize: 13), filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none), contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12)),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 1,
                        child: TextFormField(initialValue: item['quantity'] ?? '', onChanged: (v) => item['quantity'] = v, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14), decoration: InputDecoration(hintText: 'Qty', hintStyle: const TextStyle(color: Color(0xFF94a3b8), fontSize: 13), filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none), contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12))),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 1,
                        child: TextFormField(initialValue: item['calories']?.toString() ?? '', onChanged: (v) => item['calories'] = v, keyboardType: TextInputType.number, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14), decoration: InputDecoration(hintText: 'Kcal', hintStyle: const TextStyle(color: Color(0xFF94a3b8), fontSize: 13), filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none), contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12))),
                      ),
                      IconButton(icon: const Icon(Icons.close_rounded, color: Color(0xFF94a3b8), size: 20), onPressed: () => setState(() => items.removeAt(iIdx))),
                    ],
                  ),
                  if (alts.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    const Text('ALTERNATIVE FOODS', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Colors.orange, letterSpacing: 0.8)),
                    const SizedBox(height: 6),
                    ...alts.asMap().entries.map((altEntry) {
                      final alt = altEntry.value;
                      final aIdx = altEntry.key;
                      return Container(
                        margin: const EdgeInsets.only(top: 6),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(color: Colors.orange.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.orange.withValues(alpha: 0.2))),
                        child: Row(
                          children: [
                            Expanded(flex: 3, child: TextFormField(initialValue: alt['name'] ?? '', onChanged: (v) => alt['name'] = v, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13), decoration: const InputDecoration(hintText: 'Alternative (e.g. Boiled Eggs)', border: InputBorder.none, isDense: true))),
                            Expanded(flex: 1, child: TextFormField(initialValue: alt['quantity'] ?? '', onChanged: (v) => alt['quantity'] = v, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13), decoration: const InputDecoration(hintText: 'Qty', border: InputBorder.none, isDense: true))),
                            Expanded(flex: 1, child: TextFormField(initialValue: alt['calories']?.toString() ?? '', onChanged: (v) => alt['calories'] = v, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13), decoration: const InputDecoration(hintText: 'Kcal', border: InputBorder.none, isDense: true))),
                            IconButton(icon: const Icon(Icons.close_rounded, color: Colors.orange, size: 16), onPressed: () => setState(() => alts.removeAt(aIdx))),
                          ],
                        ),
                      );
                    }),
                  ],
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: () {
                      setState(() {
                        item['alternatives'] ??= [];
                        item['alternatives'].add({'name': '', 'quantity': '', 'calories': ''});
                      });
                    },
                    icon: const Icon(Icons.alt_route_rounded, size: 16, color: Colors.orange),
                    label: const Text('Add Alternative Food', style: TextStyle(color: Colors.orange, fontWeight: FontWeight.bold, fontSize: 12)),
                  ),
                ],
              ),
            );
          }),
          TextButton.icon(
            onPressed: () {
              setState(() {
                items.add({'name': '', 'quantity': '', 'calories': '', 'alternatives': []});
              });
            },
            icon: const Icon(Icons.add_circle_rounded, size: 18, color: _teal),
            label: const Text('Add Food Item', style: TextStyle(color: _teal, fontWeight: FontWeight.bold, fontSize: 13)),
          ),
        ],
      ),
    );
  }

  Widget _buildStep3() {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(32),
          decoration: BoxDecoration(color: const Color(BrandHex.staffTint), shape: BoxShape.circle, border: Border.all(color: const Color(BrandHex.staffTintStrong), width: 2)),
          child: const Icon(Icons.check_circle_rounded, size: 72, color: _teal),
        ),
        const SizedBox(height: 24),
        const Text('Ready to Publish Nutrition Plan!', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: Color(0xFF0f172a))),
        const SizedBox(height: 8),
        const Text('Review your master protocol configuration before saving.', style: TextStyle(fontSize: 14, color: Color(0xFF64748b))),
        const SizedBox(height: 36),
        Container(
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(32), border: Border.all(color: const Color(0xFFe2e8f0)), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 10, offset: const Offset(0, 4))]),
          child: Column(
            children: [
              _summaryItem('Plan Name', _planName, Icons.badge_rounded),
              const Divider(color: Color(0xFFf1f5f9), height: 1),
              _summaryItem('Primary Target', _selectedGoal.toUpperCase(), Icons.track_changes_rounded),
              const Divider(color: Color(0xFFf1f5f9), height: 1),
              _summaryItem('Daily Target', '$_targetCalories kcal', Icons.local_fire_department_rounded),
              const Divider(color: Color(0xFFf1f5f9), height: 1),
              _summaryItem('Macro Split', '${_targetProtein}g Pro • ${_targetCarbs}g Carb • ${_targetFats}g Fat', Icons.pie_chart_rounded),
              const Divider(color: Color(0xFFf1f5f9), height: 1),
              _summaryItem('Feeding Span', '$_durationDays Days total duration', Icons.calendar_month_rounded),
            ],
          ),
        ),
      ],
    );
  }

  Widget _summaryItem(String label, String value, IconData icon) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Row(
        children: [
          Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: const Color(BrandHex.staffTint), borderRadius: BorderRadius.circular(16)), child: Icon(icon, size: 24, color: _teal)),
          const SizedBox(width: 20),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontSize: 12, color: Color(0xFF64748b), fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text(value, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Color(0xFF0f172a))),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTextField(String label, String hint, Function(String) onChanged, {String initial = '', bool isNumber = false, int maxLines = 1}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
        const SizedBox(height: 8),
        TextFormField(
          initialValue: initial,
          onChanged: onChanged,
          maxLines: maxLines,
          keyboardType: isNumber ? TextInputType.number : TextInputType.text,
          style: const TextStyle(fontSize: 14, color: Color(0xFF0f172a), fontWeight: FontWeight.w600),
          decoration: _inputDecoration(hint),
          validator: (v) => v == null || v.isEmpty ? 'This field is required' : null,
        ),
      ],
    );
  }

  InputDecoration _inputDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF94a3b8), fontSize: 14, fontWeight: FontWeight.normal),
      filled: true,
      fillColor: const Color(0xFFf8fafc),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: const BorderSide(color: Color(0xFFe2e8f0))),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: const BorderSide(color: _teal, width: 2)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
    );
  }
}

class _MealAssignModal extends StatefulWidget {
  final dynamic plan;
  final List<dynamic> members;
  final Function(List<String>) onAssign;
  const _MealAssignModal({required this.plan, required this.members, required this.onAssign});

  @override
  State<_MealAssignModal> createState() => _MealAssignModalState();
}

class _MealAssignModalState extends State<_MealAssignModal> {
  static const _teal = Color(BrandHex.staff);
  final List<String> _selectedIds = [];
  String _search = '';

  @override
  void initState() {
    super.initState();
    final List assigned = widget.plan['assignedMembers'] is List ? widget.plan['assignedMembers'] : [];
    for (var a in assigned) {
      final mId = a['memberId']?.toString() ?? a['_id']?.toString() ?? '';
      if (mId.isNotEmpty) _selectedIds.add(mId);
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    final filtered = widget.members.where((m) {
      return (m['name'] ?? m['fullName'] ?? '').toString().toLowerCase().contains(_search.toLowerCase());
    }).toList();

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(32)),
      insetPadding: const EdgeInsets.all(20),
      child: Container(
        width: double.infinity,
        constraints: const BoxConstraints(maxHeight: 640),
        padding: const EdgeInsets.all(28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Assign Meal Plan', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Color(0xFF0f172a))),
                      const SizedBox(height: 2),
                      Text(widget.plan['name'] ?? 'Plan', style: const TextStyle(fontSize: 13, color: _teal, fontWeight: FontWeight.bold), overflow: TextOverflow.ellipsis),
                    ],
                  ),
                ),
                IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded, color: Color(0xFF64748b))),
              ],
            ),
            const SizedBox(height: 20),
            TextField(
              onChanged: (v) => setState(() => _search = v),
              style: const TextStyle(fontSize: 14, color: Color(0xFF0f172a)),
              decoration: InputDecoration(hintText: 'Search your clients...', hintStyle: const TextStyle(color: Color(0xFF94a3b8)), prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFF94a3b8)), filled: true, fillColor: const Color(0xFFf8fafc), border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none)),
            ),
            const SizedBox(height: 20),
            Expanded(
              child: filtered.isEmpty
                  ? const Center(child: Text('No clients found.', style: TextStyle(color: Color(0xFF94a3b8), fontWeight: FontWeight.bold)))
                  : ListView.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const Divider(color: Color(0xFFf1f5f9)),
                      itemBuilder: (context, index) {
                        final m = filtered[index];
                        final mId = m['_id']?.toString() ?? m['id']?.toString() ?? '';
                        bool selected = _selectedIds.contains(mId);
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Container(width: 44, height: 44, decoration: BoxDecoration(color: const Color(BrandHex.staffTint), borderRadius: BorderRadius.circular(14)), child: Center(child: Text((m['name'] ?? m['fullName'] ?? 'C')[0].toUpperCase(), style: const TextStyle(fontWeight: FontWeight.bold, color: _teal, fontSize: 18)))),
                          title: Text(m['name'] ?? m['fullName'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0f172a))),
                          subtitle: Text(m['email'] ?? '', style: const TextStyle(fontSize: 12, color: Color(0xFF64748b))),
                          trailing: Checkbox(value: selected, activeColor: _teal, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)), onChanged: (v) { setState(() { if (v == true) _selectedIds.add(mId); else _selectedIds.remove(mId); }); }),
                          onTap: () { setState(() { if (selected) _selectedIds.remove(mId); else _selectedIds.add(mId); }); },
                        );
                      },
                    ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(context), style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16), side: const BorderSide(color: Color(0xFFe2e8f0)), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))), child: const Text('Cancel', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF64748b))))),
                const SizedBox(width: 12),
                Expanded(child: ElevatedButton(onPressed: _selectedIds.isEmpty ? null : () => widget.onAssign(_selectedIds), style: ElevatedButton.styleFrom(backgroundColor: _teal, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)), elevation: 0), child: Text('Assign (${_selectedIds.length})', style: const TextStyle(fontWeight: FontWeight.bold)))),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MealPlanPreviewModal extends StatefulWidget {
  final dynamic plan;
  const _MealPlanPreviewModal({required this.plan});

  @override
  State<_MealPlanPreviewModal> createState() => _MealPlanPreviewModalState();
}

class _MealPlanPreviewModalState extends State<_MealPlanPreviewModal> {
  static const _teal = Color(BrandHex.staff);
  String _activeDay = '';
  bool _downloadingPdf = false;

  dynamic get plan => widget.plan;

  Future<void> _downloadPdf() async {
    if (_downloadingPdf) return;
    setState(() => _downloadingPdf = true);
    try {
      await MealPlanPdf.downloadServerPdf(Map<String, dynamic>.from(plan as Map), isTrainer: true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to generate PDF: $e')));
      }
    } finally {
      if (mounted) setState(() => _downloadingPdf = false);
    }
  }

  /// Copies a readable summary of [meal] to the system clipboard, mirroring
  /// the admin app's "Copy this meal" action.
  void _copyMeal(dynamic meal) {
    final buf = StringBuffer();
    final type = (meal['mealType'] ?? 'MEAL').toString();
    final time = (meal['time'] ?? '').toString();
    buf.writeln(time.isNotEmpty ? '$type ($time)' : type);
    final items = meal['items'] is List ? List.from(meal['items']) : [];
    for (final it in items) {
      final m = (it is Map) ? it : <dynamic, dynamic>{};
      final name = (m['name'] ?? '').toString();
      if (name.isEmpty) continue;
      final qty = (m['quantity'] ?? '').toString();
      final cal = m['calories'] ?? 0;
      buf.writeln('• $name${qty.isNotEmpty ? ' - $qty' : ''} ($cal kcal)');
      final p = _macroOf(m, 'protein');
      final c = _macroOf(m, 'carbs');
      final f = _macroOf(m, 'fats');
      if (p > 0 || c > 0 || f > 0) {
        buf.writeln('   P${_fmt(p)}g · C${_fmt(c)}g · F${_fmt(f)}g');
      }
      if ((m['notes'] ?? '').toString().isNotEmpty) {
        buf.writeln('   Note: ${m['notes']}');
      }
      if (m['alternatives'] is List) {
        for (final alt in (m['alternatives'] as List)) {
          final altMap = (alt is Map) ? alt : <dynamic, dynamic>{};
          final altName = (altMap['name'] ?? '').toString();
          if (altName.isEmpty) continue;
          final altQty = (altMap['quantity'] ?? '').toString();
          buf.writeln('   or $altName${altQty.isNotEmpty ? ' - $altQty' : ''} (${altMap['calories'] ?? 0} kcal)');
        }
      }
    }
    Clipboard.setData(ClipboardData(text: buf.toString().trim()));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('$type copied to clipboard'),
      backgroundColor: _teal,
      duration: const Duration(seconds: 2),
    ));
  }

  @override
  void initState() {
    super.initState();
    if (plan['sameMealsForAllDays'] == false) {
      final days = (plan['activeDays'] is List) ? List<String>.from(plan['activeDays']) : <String>[];
      _activeDay = days.isNotEmpty ? days.first : '';
    }
  }

  num _macroOf(Map item, String key) {
    final direct = num.tryParse('${item[key] ?? ''}');
    if (direct != null) return direct;
    if (item['macros'] is Map) {
      return num.tryParse('${(item['macros'] as Map)[key] ?? ''}') ?? 0;
    }
    return 0;
  }

  Future<void> _openLink(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  String _fmt(num v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

  List _mealsToRender() {
    List raw;
    if (plan['sameMealsForAllDays'] == false && plan['dailyMeals'] is Map) {
      final dayMeals = (plan['dailyMeals'] as Map)[_activeDay];
      raw = (dayMeals is List) ? List.from(dayMeals) : [];
    } else {
      raw = (plan['meals'] is List) ? List.from(plan['meals']) : [];
    }
    raw.sort((a, b) => (a['time']?.toString() ?? '00:00').compareTo(b['time']?.toString() ?? '00:00'));
    return raw;
  }

  /// Sums calories + macros across a list of food items.
  Map<String, num> _sumItems(List items) {
    num kcal = 0, p = 0, c = 0, f = 0;
    for (final it in items) {
      final m = (it is Map) ? it : <dynamic, dynamic>{};
      kcal += num.tryParse('${m['calories'] ?? 0}') ?? 0;
      p += _macroOf(m, 'protein');
      c += _macroOf(m, 'carbs');
      f += _macroOf(m, 'fats');
    }
    return {'kcal': kcal, 'p': p, 'c': c, 'f': f};
  }

  /// Totals for one meal block (sum of its items).
  Map<String, num> _mealTotals(dynamic meal) =>
      _sumItems(meal['items'] is List ? meal['items'] : []);

  /// Plan totals computed from the currently rendered day's meals.
  Map<String, num> _dayTotals() {
    num kcal = 0, p = 0, c = 0, f = 0;
    for (final meal in _mealsToRender()) {
      final t = _mealTotals(meal);
      kcal += t['kcal']!; p += t['p']!; c += t['c']!; f += t['f']!;
    }
    return {'kcal': kcal, 'p': p, 'c': c, 'f': f};
  }

  /// Prefer the stored target value; fall back to the computed sum when the
  /// stored value is missing or zero so the preview always shows real numbers.
  String _preferred(dynamic stored, num computed) {
    final s = num.tryParse('${stored ?? ''}') ?? 0;
    return _fmt(s > 0 ? s : computed);
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    final isPerDay = plan['sameMealsForAllDays'] == false;
    final activeDays = (plan['activeDays'] is List) ? List<String>.from(plan['activeDays']) : <String>[];
    final meals = _mealsToRender();
    final description = (plan['description'] ?? '').toString();
    final duration = plan['durationNumberOfDays'] ?? plan['durationNumberOfWeeks'] ?? 28;
    final daysPerWeek = plan['durationDaysPerWeek'] ?? activeDays.length;
    final totals = _dayTotals();

    return Container(
      height: MediaQuery.of(context).size.height * 0.92,
      decoration: const BoxDecoration(color: Color(0xFFf8fafc), borderRadius: BorderRadius.vertical(top: Radius.circular(32))),
      child: Column(
        children: [
          // Header
          Container(
            padding: const EdgeInsets.all(24),
            decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(32)), border: Border(bottom: BorderSide(color: Color(0xFFf1f5f9)))),
            child: Row(
              children: [
                Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: const Color(BrandHex.staffTint), borderRadius: BorderRadius.circular(16)), child: const Icon(Icons.restaurant_rounded, color: _teal, size: 28)),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(plan['name'] ?? 'Meal Plan Preview', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Color(0xFF0f172a)), maxLines: 2, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 2),
                      Text('${_preferred(plan['targetCalories'], totals['kcal']!)} kcal • ${(plan['goal'] ?? 'general').toString().replaceAll('_', ' ').toUpperCase()}', style: const TextStyle(fontSize: 13, color: Color(0xFF64748b), fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
                Tooltip(
                  message: 'Download PDF',
                  child: InkWell(
                    onTap: _downloadingPdf ? null : _downloadPdf,
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                      decoration: BoxDecoration(color: _teal, borderRadius: BorderRadius.circular(12)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        _downloadingPdf
                            ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.download_outlined, size: 16, color: Colors.white),
                        const SizedBox(width: 6),
                        const Text('PDF', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
                      ]),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded, color: Color(0xFF64748b))),
              ],
            ),
          ),
          // Body
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                // Description / instructions
                if (description.isNotEmpty) ...[
                  _sectionLabel('INSTRUCTIONS'),
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFe2e8f0))),
                    child: Text(description, style: const TextStyle(fontSize: 13, color: Color(0xFF475569), height: 1.5)),
                  ),
                  const SizedBox(height: 20),
                ],

                // Targets
                _sectionLabel('PLAN TARGETS'),
                const SizedBox(height: 8),
                Row(children: [
                  _statChip('Calories', _preferred(plan['targetCalories'], totals['kcal']!), 'kcal', Icons.local_fire_department_rounded, Colors.orange),
                  const SizedBox(width: 10),
                  _statChip('Water', '${plan['targetWater'] ?? 3}', 'L', Icons.water_drop_rounded, Colors.blue),
                  const SizedBox(width: 10),
                  _statChip('Duration', '$duration', 'days', Icons.calendar_month_rounded, _teal),
                ]),
                const SizedBox(height: 10),
                Row(children: [
                  _statChip('Protein', _preferred(plan['targetProtein'], totals['p']!), 'g', Icons.fitness_center_rounded, Colors.red.shade400),
                  const SizedBox(width: 10),
                  _statChip('Carbs', _preferred(plan['targetCarbs'], totals['c']!), 'g', Icons.grain_rounded, Colors.green),
                  const SizedBox(width: 10),
                  _statChip('Fats', _preferred(plan['targetFats'], totals['f']!), 'g', Icons.opacity_rounded, Colors.amber.shade700),
                ]),
                const SizedBox(height: 20),

                // Schedule + active days
                _sectionLabel('SCHEDULE'),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFe2e8f0))),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      const Icon(Icons.event_repeat_rounded, size: 16, color: _teal),
                      const SizedBox(width: 8),
                      Text('$daysPerWeek day${daysPerWeek == 1 ? '' : 's'} / week',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
                      const SizedBox(width: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(color: const Color(BrandHex.staffTint), borderRadius: BorderRadius.circular(8)),
                        child: Text(isPerDay ? 'Per-Day Meals' : 'Same Meals Daily',
                            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: _teal)),
                      ),
                    ]),
                    if (activeDays.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Wrap(spacing: 6, runSpacing: 6, children: activeDays.map((d) => Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(color: const Color(BrandHex.staffTint), borderRadius: BorderRadius.circular(8)),
                        child: Text(d, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: _teal)),
                      )).toList()),
                    ],
                  ]),
                ),
                const SizedBox(height: 20),

                // Per-day tabs
                if (isPerDay && activeDays.isNotEmpty) ...[
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(children: activeDays.map((day) => GestureDetector(
                      onTap: () => setState(() => _activeDay = day),
                      child: Container(
                        margin: const EdgeInsets.only(right: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                        decoration: BoxDecoration(
                            color: _activeDay == day ? _teal : Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: _activeDay == day ? _teal : const Color(0xFFe2e8f0))),
                        child: Text(day, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: _activeDay == day ? Colors.white : const Color(0xFF64748b))),
                      ),
                    )).toList()),
                  ),
                  const SizedBox(height: 16),
                ],

                _sectionLabel('DAILY MEALS'),
                const SizedBox(height: 12),

                if (meals.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(32),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFe2e8f0))),
                    child: const Text('No meal items configured for this plan.', style: TextStyle(color: Color(0xFF64748b), fontWeight: FontWeight.bold)),
                  )
                else
                  ...meals.map(_mealCard),
              ],
            ),
          ),
          // Footer
          Container(
            padding: const EdgeInsets.all(24),
            decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: Color(0xFFf1f5f9)))),
            child: ElevatedButton(onPressed: () => Navigator.pop(context), style: ElevatedButton.styleFrom(backgroundColor: _teal, foregroundColor: Colors.white, minimumSize: const Size(double.infinity, 56), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)), elevation: 0), child: const Text('Close Preview', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(String text) => Text(text,
      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF94a3b8), letterSpacing: 1.0));

  Widget _statChip(String label, String value, String unit, IconData icon, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(16)),
        child: Column(children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text('$value $unit', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: color)),
          ),
          const SizedBox(height: 2),
          Text(label.toUpperCase(), style: TextStyle(fontSize: 8, fontWeight: FontWeight.w700, color: color.withValues(alpha: 0.7), letterSpacing: 0.4)),
        ]),
      ),
    );
  }

  Widget _mealCard(dynamic meal) {
    final List items = meal['items'] is List ? meal['items'] : [];
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), border: Border.all(color: const Color(0xFFe2e8f0)), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 10, offset: const Offset(0, 4))]),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), decoration: BoxDecoration(color: const Color(BrandHex.staffTint), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(BrandHex.staffTintStrong))), child: Text((meal['mealType'] ?? 'MEAL').toString().toUpperCase(), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: _teal, letterSpacing: 0.5))),
              Row(mainAxisSize: MainAxisSize.min, children: [
                Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: const Color(0xFFf8fafc), borderRadius: BorderRadius.circular(10)), child: Row(children: [const Icon(Icons.access_time_rounded, size: 14, color: Color(0xFF64748b)), const SizedBox(width: 4), Text(meal['time'] ?? '12:00', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF475569)))])),
                const SizedBox(width: 6),
                Tooltip(
                  message: 'Copy this meal',
                  child: InkWell(
                    onTap: () => _copyMeal(meal),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(color: _teal.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(8)),
                      child: const Icon(Icons.content_copy_rounded, size: 14, color: _teal),
                    ),
                  ),
                ),
              ]),
            ],
          ),
          const SizedBox(height: 12),
          // Per-meal totals (computed from this meal's items)
          Builder(builder: (_) {
            final t = _mealTotals(meal);
            return Wrap(spacing: 8, runSpacing: 6, children: [
              _macroTag('🔥', '${_fmt(t['kcal']!)} kcal', Colors.orange.shade700),
              _macroTag('P', '${_fmt(t['p']!)}g', Colors.red.shade400),
              _macroTag('C', '${_fmt(t['c']!)}g', Colors.green),
              _macroTag('F', '${_fmt(t['f']!)}g', Colors.amber.shade700),
              _macroTag('🍽', '${items.length} item${items.length == 1 ? '' : 's'}', _teal),
            ]);
          }),
          const SizedBox(height: 12),
          if (items.isEmpty)
            const Text('No items', style: TextStyle(fontSize: 13, color: Color(0xFF94a3b8)))
          else
            ...items.map((item) {
              final List alts = item['alternatives'] is List ? item['alternatives'] : [];
              final m = (item is Map) ? item : <dynamic, dynamic>{};
              final p = _macroOf(m, 'protein');
              final c = _macroOf(m, 'carbs');
              final f = _macroOf(m, 'fats');
              final notes = (item['notes'] ?? '').toString();
              return Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFf1f5f9)))),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(child: Text(item['name'] ?? 'Food Item', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF0f172a)))),
                        const SizedBox(width: 8),
                        Text('${item['quantity'] ?? '1'} • ${item['calories'] ?? 0} kcal', style: const TextStyle(fontSize: 13, color: _teal, fontWeight: FontWeight.bold)),
                      ],
                    ),
                    if (p > 0 || c > 0 || f > 0) ...[
                      const SizedBox(height: 6),
                      Wrap(spacing: 8, children: [
                        _macroTag('P', '${_fmt(p)}g', Colors.red.shade400),
                        _macroTag('C', '${_fmt(c)}g', Colors.green),
                        _macroTag('F', '${_fmt(f)}g', Colors.amber.shade700),
                      ]),
                    ],
                    if (notes.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Icon(Icons.sticky_note_2_outlined, size: 13, color: Color(0xFF94a3b8)),
                        const SizedBox(width: 4),
                        Expanded(child: Text(notes, style: const TextStyle(fontSize: 12, color: Color(0xFF94a3b8), fontStyle: FontStyle.italic))),
                      ]),
                    ],
                    if (alts.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(color: Colors.orange.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.orange.withValues(alpha: 0.2))),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: alts.map((alt) {
                            final altMap = (alt is Map) ? alt : <dynamic, dynamic>{};
                            final ap = _macroOf(altMap, 'protein');
                            final ac = _macroOf(altMap, 'carbs');
                            final af = _macroOf(altMap, 'fats');
                            final altNotes = (altMap['notes'] ?? '').toString();
                            final altLink = (altMap['link'] ?? '').toString();
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
                                          Text('or ${altMap['name'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.orange, fontStyle: FontStyle.italic)),
                                          if (altLink.isNotEmpty)
                                            Padding(
                                              padding: const EdgeInsets.only(left: 4),
                                              child: InkWell(
                                                onTap: () => _openLink(altLink),
                                                borderRadius: BorderRadius.circular(6),
                                                child: const Padding(
                                                  padding: EdgeInsets.all(2),
                                                  child: Icon(Icons.link_rounded, size: 13, color: Colors.orange),
                                                ),
                                              ),
                                            ),
                                        ]),
                                      ),
                                      const SizedBox(width: 8),
                                      Text('${altMap['quantity'] ?? '1'} • ${altMap['calories'] ?? 0} kcal', style: const TextStyle(fontSize: 12, color: Colors.orange, fontWeight: FontWeight.bold)),
                                    ],
                                  ),
                                  if (altNotes.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Text(altNotes, style: const TextStyle(fontSize: 11, color: Colors.orange, fontStyle: FontStyle.italic)),
                                    ),
                                  if (ap > 0 || ac > 0 || af > 0)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Wrap(spacing: 6, children: [
                                        _macroTag('P', '${_fmt(ap)}g', Colors.orange),
                                        _macroTag('C', '${_fmt(ac)}g', Colors.orange),
                                        _macroTag('F', '${_fmt(af)}g', Colors.orange),
                                      ]),
                                    ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ],
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _macroTag(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8)),
      child: Text('$label $value', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: color)),
    );
  }
}
