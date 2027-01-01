import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/constants/api_constants.dart';
import '../../../core/providers/auth_provider.dart';
import '../../../core/providers/text_scale_provider.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/org_features_service.dart';
import '../member_bottom_nav.dart';
import '../member_navigation.dart';
import 'meal_check_section.dart';
import 'meal_plan_detail_screen.dart';
import 'nutrition_theme.dart';
import 'self_service_meal_plans_screen.dart';

class NutritionScreen extends StatefulWidget {
  /// Tab indexes:
  ///  0 = Meals
  ///  1 = Recipes
  ///  2 = History
  final int initialTab;

  /// Sub-tab inside Meals:
  ///  0 = My Plans (N)
  ///  1 = Meal Check
  final int initialMealsSubTab;
  final ActiveMealPlansFetcher? onFetchActivePlans;
  final DayMealsFetcher? onFetchDayMeals;
  final RecipesFetcher? onFetchRecipeLibrary;
  final RecipesFetcher? onFetchRecipes;
  final MealHistoryFetcher? onFetchHistory;
  final NutritionGoalsFetcher? onFetchNutritionGoals;
  final MealLogSaver? onSaveMeal;
  final MealImagePicker? onPickImage;
  final DateTime Function()? nowProvider;
  final bool? mealPlansEnabledOverride;
  final bool? selfServiceEnabledOverride;
  final String? metricsDisplayOverride;
  final Future<OrgFeatureAccess> Function()? onFetchAccess;

  const NutritionScreen({
    super.key,
    this.initialTab = 0,
    this.initialMealsSubTab = 0,
    this.onFetchActivePlans,
    this.onFetchDayMeals,
    this.onFetchRecipeLibrary,
    this.onFetchRecipes,
    this.onFetchHistory,
    this.onFetchNutritionGoals,
    this.onSaveMeal,
    this.onPickImage,
    this.nowProvider,
    this.mealPlansEnabledOverride,
    this.selfServiceEnabledOverride,
    this.metricsDisplayOverride,
    this.onFetchAccess,
  });

  @override
  State<NutritionScreen> createState() => _NutritionScreenState();
}

class _NutritionScreenState extends State<NutritionScreen> {
  static const List<String> _tabTitles = ['Meals', 'Recipes', 'History'];

  late int _activeTab;
  late int _activeMealsSubTab;
  double _textScaleChoice = 1.0;

  // Meals tab state
  late DateTime _selectedDate;
  bool _loadingMeals = true;
  bool _loadingDateLogs = false;
  String? _mealsError;
  List<dynamic> _activePlans = [];
  List<dynamic> _dayLogs = [];

  // Nutrition targets for simulator
  int _targetCal = 2500;
  int _targetProtein = 150;
  int _targetCarbs = 250;
  int _targetFat = 70;
  bool _selfServiceEnabled = false;
  String _metricsDisplay = 'both';

  // Recipes tab state
  bool _loadingRecipes = true;
  String? _recipesError;
  List<Map<String, dynamic>> _recipes = [];
  String _recipeSearchQuery = '';
  final TextEditingController _recipeSearchCtrl = TextEditingController();

  // History tab state
  late DateTime _historyDate;
  late int _historyYear;
  late int _historyMonth;
  bool _loadingHistory = true;
  String? _historyError;
  List<Map<String, dynamic>> _historyRaw = [];
  String _historySearchQuery = '';
  final TextEditingController _historySearchCtrl = TextEditingController();

  DateTime _now() => widget.nowProvider?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    _activeTab = widget.initialTab.clamp(0, 2);
    _activeMealsSubTab = widget.initialMealsSubTab.clamp(0, 1);
    final now = _now();
    _selectedDate = DateTime(now.year, now.month, now.day);
    _historyDate = DateTime(now.year, now.month, now.day);
    _historyYear = now.year;
    _historyMonth = now.month;

    _loadTextScaleChoice();
    _loadAllInitialData();
  }

  String _currentUserId() {
    try {
      final user = context.read<AuthProvider?>()?.nutraUser;
      final id = (user?['_id'] ?? user?['id'] ?? user?['email'] ?? '').toString().trim();
      return id;
    } catch (_) {
      return '';
    }
  }

  @override
  void dispose() {
    _recipeSearchCtrl.dispose();
    _historySearchCtrl.dispose();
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

  Future<void> _loadAllInitialData() async {
    await Future.wait([
      _loadOrgAccess(),
      _loadPlansAndDayMeals(),
      _loadRecipes(),
      _loadHistory(),
      _loadNutritionGoals(),
    ]);
  }

  Future<void> _loadOrgAccess() async {
    try {
      if (widget.selfServiceEnabledOverride != null &&
          widget.metricsDisplayOverride != null) {
        if (mounted) {
          setState(() {
            _selfServiceEnabled = widget.selfServiceEnabledOverride!;
            _metricsDisplay = OrgFeaturesService.normalizeMetricsDisplay(
              widget.metricsDisplayOverride,
            );
          });
        }
        return;
      }
      final access = widget.onFetchAccess != null
          ? await widget.onFetchAccess!()
          : await OrgFeaturesService.getMemberAccess();
      if (!mounted) return;
      setState(() {
        _selfServiceEnabled =
            widget.selfServiceEnabledOverride ?? access.showSelfServiceEntry;
        _metricsDisplay = widget.metricsDisplayOverride != null
            ? OrgFeaturesService.normalizeMetricsDisplay(
                widget.metricsDisplayOverride,
              )
            : access.mealPlanMetricsDisplay;
      });
    } catch (_) {}
  }

  // ── Data Loaders ──────────────────────────────────────────────────────────

  Future<List<dynamic>> _fetchLogsForDate(DateTime date) async {
    final dateKey = NutritionTheme.toDateKey(date);
    if (widget.onFetchDayMeals != null) {
      return widget.onFetchDayMeals!(dateKey);
    }
    final monthStr = '${date.year}-${date.month.toString().padLeft(2, '0')}';
    final res = await ApiService.get(
      ApiConstants.nutraMemberMeals,
      queryParams: {'month': monthStr, 'all': 1, 'date': dateKey},
    );
    final list = NutritionTheme.extractListResponse(res.data);
    return list.where((item) {
      if (item is! Map) return false;
      final rawDate = (item['date'] ?? item['createdAt'] ?? '').toString();
      if (rawDate.isEmpty) return true;
      return rawDate.split('T').first.startsWith(dateKey);
    }).toList();
  }

  Future<void> _loadPlansAndDayMeals() async {
    if (!mounted) return;
    final reqDate = _selectedDate;
    final reqDateKey = NutritionTheme.toDateKey(reqDate);
    setState(() {
      _loadingMeals = true;
      _mealsError = null;
    });

    try {
      final plansFuture = widget.onFetchActivePlans != null
          ? widget.onFetchActivePlans!()
          : ApiService.get(ApiConstants.nutraMemberActiveMealPlans)
              .then((res) => NutritionTheme.extractListResponse(res.data));

      final logsFuture = _fetchLogsForDate(reqDate).catchError((_) => <dynamic>[]);

      final results = await Future.wait([plansFuture, logsFuture]);
      if (!mounted) return;

      final plans = results[0];
      final logs = results[1];

      setState(() {
        _activePlans = plans;
        if (NutritionTheme.toDateKey(_selectedDate) == reqDateKey) {
          _dayLogs = logs;
        }
        _applyPlanFallbackTargets(plans);
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _mealsError = 'Could not load your meals. Please try again.';
        });
      }
    } finally {
      if (mounted) setState(() => _loadingMeals = false);
    }
  }

  Future<void> _onMealCheckDateChanged(DateTime newDate) async {
    final normalized = DateTime(newDate.year, newDate.month, newDate.day);
    final reqDateKey = NutritionTheme.toDateKey(normalized);
    setState(() {
      _selectedDate = normalized;
      _loadingDateLogs = true;
      _dayLogs = const [];
    });
    try {
      final logs = await _fetchLogsForDate(normalized).catchError((_) => <dynamic>[]);
      if (!mounted) return;
      if (NutritionTheme.toDateKey(_selectedDate) != reqDateKey) return;
      setState(() {
        _dayLogs = logs;
      });
    } finally {
      if (mounted && NutritionTheme.toDateKey(_selectedDate) == reqDateKey) {
        setState(() => _loadingDateLogs = false);
      }
    }
  }

  Future<void> _refreshLogsAndHistory() async {
    final reqDate = _selectedDate;
    final reqDateKey = NutritionTheme.toDateKey(reqDate);
    try {
      final logs = await _fetchLogsForDate(reqDate).catchError((_) => _dayLogs);
      if (mounted && NutritionTheme.toDateKey(_selectedDate) == reqDateKey) {
        setState(() => _dayLogs = logs);
      }
    } catch (_) {}
    await _loadHistory();
  }

  Future<void> _loadRecipes() async {
    if (!mounted) return;
    setState(() {
      _loadingRecipes = true;
      _recipesError = null;
    });

    try {
      late final List<dynamic> libraryList;
      late final List<dynamic> extraList;

      if (widget.onFetchRecipeLibrary != null || widget.onFetchRecipes != null) {
        final f1 = widget.onFetchRecipeLibrary != null
            ? widget.onFetchRecipeLibrary!()
            : Future<List<dynamic>>.value(const []);
        final f2 = widget.onFetchRecipes != null
            ? widget.onFetchRecipes!()
            : Future<List<dynamic>>.value(const []);
        final res = await Future.wait([f1, f2]);
        libraryList = res[0];
        extraList = res[1];
      } else {
        final f1 = ApiService.get(ApiConstants.nutraAdminRecipes)
            .then((r) => NutritionTheme.extractListResponse(r.data));
        final f2 = ApiService.get(ApiConstants.nutraTrainerRecipes)
            .then((r) => NutritionTheme.extractListResponse(r.data))
            .catchError((_) => <dynamic>[]);
        final res = await Future.wait([f1, f2]);
        libraryList = res[0];
        extraList = res[1];
      }

      if (!mounted) return;
      setState(() {
        _recipes = NutritionTheme.mergeUniqueRecipes(libraryList, extraList);
      });
    } catch (_) {
      if (mounted) {
        setState(() => _recipesError = 'Could not load recipes.');
      }
    } finally {
      if (mounted) setState(() => _loadingRecipes = false);
    }
  }

  Future<void> _loadHistory() async {
    if (!mounted) return;
    setState(() {
      _loadingHistory = true;
      _historyError = null;
    });

    try {
      final monthStr =
          '$_historyYear-${_historyMonth.toString().padLeft(2, '0')}';
      final raw = widget.onFetchHistory != null
          ? await widget.onFetchHistory!(_historyYear, _historyMonth)
          : NutritionTheme.extractListResponse(
              (await ApiService.get(
                ApiConstants.nutraMemberMealLog,
                queryParams: {'month': monthStr, 'limit': 200, 'all': 1},
              ))
                  .data,
            );
      if (!mounted) return;
      setState(() {
        _historyRaw = _deduplicateMeals(raw);
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _historyError = 'Could not load meal history.';
        });
      }
    } finally {
      if (mounted) setState(() => _loadingHistory = false);
    }
  }

  Future<void> _loadNutritionGoals() async {
    try {
      Map<String, dynamic>? g;
      if (widget.onFetchNutritionGoals != null) {
        g = await widget.onFetchNutritionGoals!();
      } else {
        final res = await ApiService.get(ApiConstants.nutraMemberNutritionGoals);
        if (res.data is Map &&
            res.data['success'] == true &&
            res.data['data'] is Map) {
          g = Map<String, dynamic>.from(res.data['data'] as Map);
        }
      }
      if (!mounted || g == null) return;
      final cal = NutritionTheme.toInt(g['calories'] ?? g['targetCalories']);
      final pro = NutritionTheme.toInt(g['protein'] ?? g['targetProtein']);
      final carb = NutritionTheme.toInt(g['carbs'] ?? g['targetCarbs']);
      final fat =
          NutritionTheme.toInt(g['fat'] ?? g['fats'] ?? g['targetFats']);
      setState(() {
        if (cal > 0) _targetCal = cal;
        if (pro > 0) _targetProtein = pro;
        if (carb > 0) _targetCarbs = carb;
        if (fat > 0) _targetFat = fat;
      });
    } catch (_) {}
  }

  void _applyPlanFallbackTargets(List<dynamic> plans) {
    if (plans.isEmpty) return;
    final first = plans.first;
    if (first is! Map) return;
    // Only fill targets from plan when goals API hasn't customized them away from defaults
    final pCal = NutritionTheme.toInt(first['targetCalories']);
    final pPro = NutritionTheme.toInt(first['targetProtein']);
    final pCarb = NutritionTheme.toInt(first['targetCarbs']);
    final pFat = NutritionTheme.toInt(first['targetFats'] ?? first['targetFat']);
    if (_targetCal == 2500 && pCal > 0) _targetCal = pCal;
    if (_targetProtein == 150 && pPro > 0) _targetProtein = pPro;
    if (_targetCarbs == 250 && pCarb > 0) _targetCarbs = pCarb;
    if (_targetFat == 70 && pFat > 0) _targetFat = pFat;
  }

  List<Map<String, dynamic>> _deduplicateMeals(List<dynamic> raw) {
    final List<Map<String, dynamic>> out = [];
    final Set<String> seenKeys = {};

    for (final item in raw) {
      if (item is! Map) continue;
      final map = Map<String, dynamic>.from(item);
      final id = (map['_id'] ?? map['id'])?.toString().trim() ?? '';
      final datePart =
          (map['date'] ?? map['createdAt'] ?? '').toString().split('T').first;
      final mealType =
          NutritionTheme.normalizeMealType((map['mealType'] ?? '').toString());
      final name = (map['name'] ?? '').toString().toLowerCase().trim();
      final planId = (map['planId'] ?? '').toString().trim();

      final String key = id.isNotEmpty
          ? 'id:$id'
          : 'entry:$datePart|$mealType|$name|$planId';
      if (seenKeys.contains(key)) continue;
      seenKeys.add(key);
      out.add(map);
    }
    return out;
  }

  // ── Actions ───────────────────────────────────────────────────────────────

  void _switchTab(int index) {
    final target = index.clamp(0, 2);
    if (_activeTab != target) {
      setState(() => _activeTab = target);
    }
  }

  void _openSelfServiceMealPlans() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SelfServiceMealPlansScreen(
          metricsDisplayOverride: _metricsDisplay,
        ),
      ),
    );
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final bool globalActive = GlobalTextScaleScope.isActive(context);
    final phoneScale = MediaQuery.textScalerOf(context).scale(1.0);
    final effectiveScale = globalActive ? phoneScale : phoneScale * _textScaleChoice;

    return MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(effectiveScale),
      ),
      child: Scaffold(
        backgroundColor: NutritionTheme.warmIvory,
        drawer: const NutraMemberDrawer(currentRoute: 'Nutrition'),
        bottomNavigationBar: const MemberBottomNav(activeIndex: 3),
        appBar: AppBar(
          backgroundColor: NutritionTheme.forestGreen,
          foregroundColor: Colors.white,
          elevation: 0,
          leading: Builder(
            builder: (ctx) => IconButton(
              icon: const Icon(Icons.menu_rounded, color: Colors.white),
              onPressed: () => Scaffold.of(ctx).openDrawer(),
              tooltip: 'Menu',
            ),
          ),
          title: const Text(
            'Nutrition',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 20,
            ),
          ),
        ),
        body: Column(
          children: [
            _buildSegmentedTabBar(),
            Expanded(
              child: IndexedStack(
                index: _activeTab,
                children: [
                  _buildMealsTab(),
                  _buildRecipesTab(),
                  _buildHistoryTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSegmentedTabBar() {
    return Container(
      color: NutritionTheme.warmIvory,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: NutritionTheme.tabTrackBg,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: List.generate(_tabTitles.length, (i) {
            final bool selected = _activeTab == i;
            return Expanded(
              child: GestureDetector(
                onTap: () => _switchTab(i),
                behavior: HitTestBehavior.opaque,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOut,
                  constraints: const BoxConstraints(minHeight: 40),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                  decoration: BoxDecoration(
                    color: selected
                        ? NutritionTheme.forestGreen
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      _tabTitles[i],
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                        color: selected
                            ? Colors.white
                            : NutritionTheme.darkGreenText,
                      ),
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }

  // ── Tab 0: Meals ──────────────────────────────────────────────────────────

  Widget _buildMealsTab() {
    return RefreshIndicator(
      onRefresh: () async {
        await Future.wait([
          _loadPlansAndDayMeals(),
          _loadRecipes(),
        ]);
      },
      color: NutritionTheme.forestGreen,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 48),
        children: [
          _buildMealsSubTabBar(),
          const SizedBox(height: 14),
          if (_activeMealsSubTab == 0) ...[
            const Text(
              'Active meal plans',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: NutritionTheme.darkGreenText,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 12),
            if (_loadingMeals)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Center(
                  child: CircularProgressIndicator(
                    color: NutritionTheme.forestGreen,
                  ),
                ),
              )
            else if (_mealsError != null)
              _errorCard(
                message: _mealsError!,
                onRetry: _loadPlansAndDayMeals,
              )
            else if (_activePlans.isEmpty) ...[
              _noActivePlanCard(),
              const SizedBox(height: 14),
              _browseRecipesButton(),
            ] else ...[
              ..._activePlans.whereType<Map>().map((rawPlan) {
                final plan = Map<String, dynamic>.from(rawPlan);
                return MealPlanCard(
                  plan: plan,
                  metricsDisplay: _metricsDisplay,
                  onViewDetails: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => MealPlanDetailScreen(
                          plan: plan,
                          metricsDisplay: _metricsDisplay,
                        ),
                      ),
                    );
                  },
                );
              }),
            ],
            if (_selfServiceEnabled) ...[
              const SizedBox(height: 10),
              _quickNavCard(
                icon: Icons.restaurant_menu_rounded,
                title: 'Self-service meal plans',
                subtitle: 'Browse org catalogue & build your own plan.',
                onTap: _openSelfServiceMealPlans,
              ),
            ],
          ] else ...[
            MealCheckSection(
              selectedDate: _selectedDate,
              onDateChanged: _onMealCheckDateChanged,
              activePlans: _activePlans,
              dayLogs: _dayLogs,
              loading: _loadingMeals,
              loadingDateLogs: _loadingDateLogs,
              errorMessage: _mealsError,
              onRetry: _loadPlansAndDayMeals,
              userId: _currentUserId(),
              onSaveMeal: widget.onSaveMeal,
              onPickImage: widget.onPickImage,
              onMealSaved: _refreshLogsAndHistory,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMealsSubTabBar() {
    final labels = ['My Plans (${_activePlans.length})', 'Meal Check'];
    return Row(
      children: List.generate(labels.length, (i) {
        final bool selected = _activeMealsSubTab == i;
        return Expanded(
          child: InkWell(
            onTap: () {
              if (_activeMealsSubTab != i) {
                setState(() => _activeMealsSubTab = i);
              }
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      labels[i],
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                        color: selected
                            ? NutritionTheme.darkGreenText
                            : NutritionTheme.mutedText,
                      ),
                    ),
                  ),
                ),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  height: selected ? 2.5 : 1,
                  color: selected
                      ? NutritionTheme.forestGreen
                      : NutritionTheme.sageBorder,
                ),
              ],
            ),
          ),
        );
      }),
    );
  }

  Widget _noActivePlanCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: NutritionTheme.paleMintCard,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: NutritionTheme.sageBorder),
      ),
      child: const Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'No active meal plan',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: NutritionTheme.darkGreenText,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Your assigned meals will appear here.',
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
          SizedBox(width: 12),
          SaladPlateIllustration(size: 68),
        ],
      ),
    );
  }

  Widget _browseRecipesButton() {
    return SizedBox(
      height: 50,
      child: ElevatedButton.icon(
        onPressed: () => _switchTab(1),
        icon: const Icon(Icons.search_rounded, size: 20),
        label: const Text(
          'Browse recipes',
          style: TextStyle(
            fontSize: 15.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: NutritionTheme.forestGreen,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    );
  }

  Widget _quickNavCard({
    required IconData icon,
    required String title,
    String? subtitle,
    required VoidCallback onTap,
  }) {
    return Material(
      color: NutritionTheme.warmWhite,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          constraints: const BoxConstraints(minHeight: 58),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: NutritionTheme.cardBorder),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: NutritionTheme.paleSage,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  icon,
                  color: NutritionTheme.forestGreen,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: NutritionTheme.darkGreenText,
                      ),
                    ),
                    if (subtitle != null && subtitle.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: NutritionTheme.mutedText,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: NutritionTheme.forestGreen,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Tab 1: Recipes ────────────────────────────────────────────────────────

  List<Map<String, dynamic>> get _filteredRecipes {
    final q = _recipeSearchQuery.toLowerCase().trim();
    if (q.isEmpty) return _recipes;
    return _recipes.where((r) {
      final title = (r['title'] ?? r['name'] ?? '').toString().toLowerCase();
      final desc = (r['description'] ?? '').toString().toLowerCase();
      return title.contains(q) || desc.contains(q);
    }).toList();
  }

  Widget _buildRecipesTab() {
    final list = _filteredRecipes;

    return RefreshIndicator(
      onRefresh: _loadRecipes,
      color: NutritionTheme.forestGreen,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 48),
        children: [
          const Text(
            'Recipe library',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: NutritionTheme.darkGreenText,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 12),

          // Search box
          _searchField(
            controller: _recipeSearchCtrl,
            hint: 'Search recipes',
            query: _recipeSearchQuery,
            onChanged: (v) => setState(() => _recipeSearchQuery = v),
            onClear: () {
              _recipeSearchCtrl.clear();
              setState(() => _recipeSearchQuery = '');
            },
          ),
          const SizedBox(height: 14),

          if (_loadingRecipes)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(
                child: CircularProgressIndicator(
                  color: NutritionTheme.forestGreen,
                ),
              ),
            )
          else if (_recipesError != null && _recipes.isEmpty)
            _errorCard(
              message: _recipesError!,
              onRetry: _loadRecipes,
            )
          else if (list.isEmpty)
            _emptyRecipesCard()
          else
            ...list.map((recipe) => _recipeRowCard(recipe)),
        ],
      ),
    );
  }

  Widget _recipeRowCard(Map<String, dynamic> recipe) {
    final title =
        (recipe['title'] ?? recipe['name'] ?? 'Recipe').toString().trim();
    final calories = NutritionTheme.toInt(recipe['calories']);
    final imageUrl = NutritionTheme.extractImageUrl(recipe);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: NutritionTheme.warmWhite,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: () => RecipeDetailSheet.show(context, recipe),
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: NutritionTheme.cardBorder),
            ),
            child: Row(
              children: [
                FoodThumbnail(
                  imageUrl: imageUrl,
                  size: 60,
                  radius: 12,
                  fallbackIcon: Icons.menu_book_rounded,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        softWrap: true,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: NutritionTheme.darkGreenText,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$calories kcal',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: NutritionTheme.mutedText,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: NutritionTheme.forestGreen,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _emptyRecipesCard() {
    final bool isSearching = _recipeSearchQuery.trim().isNotEmpty;
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: NutritionTheme.warmWhite,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: NutritionTheme.cardBorder),
      ),
      child: Column(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: const BoxDecoration(
              color: NutritionTheme.paleSage,
              shape: BoxShape.circle,
            ),
            child: Icon(
              isSearching
                  ? Icons.search_off_rounded
                  : Icons.menu_book_outlined,
              size: 28,
              color: NutritionTheme.forestGreen,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            isSearching
                ? 'No recipes match "$_recipeSearchQuery"'
                : 'No recipes available yet',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: NutritionTheme.darkGreenText,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            isSearching
                ? 'Try a different keyword or clear the search.'
                : 'Clinic recipes will appear here once published.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13.5,
              color: NutritionTheme.mutedText,
            ),
          ),
          if (isSearching) ...[
            const SizedBox(height: 14),
            OutlinedButton(
              onPressed: () {
                _recipeSearchCtrl.clear();
                setState(() => _recipeSearchQuery = '');
              },
              style: OutlinedButton.styleFrom(
                foregroundColor: NutritionTheme.darkGreenText,
                side: const BorderSide(color: NutritionTheme.sageBorder),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'Clear search',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ── Tab 2: History ────────────────────────────────────────────────────────

  List<_HistoryDayGroup> get _filteredHistoryGroups {
    final targetKey = NutritionTheme.toDateKey(_historyDate);
    final grouped = _groupHistoryByDate(_historyRaw)
        .where((day) => day.dateKey == targetKey)
        .toList();
    final q = _historySearchQuery.toLowerCase().trim();
    if (q.isEmpty) return grouped;

    return grouped
        .map((day) {
          final matches = day.meals.where((m) {
            final name = (m['name'] ?? '').toString().toLowerCase();
            final alt =
                (m['alternativeFoodName'] ?? '').toString().toLowerCase();
            final planName = (m['mealPlanName'] ?? '').toString().toLowerCase();
            final rawType = (m['mealType'] ?? '').toString().toLowerCase();
            final prettyType = rawType.replaceAll('_', ' ');
            return name.contains(q) ||
                alt.contains(q) ||
                planName.contains(q) ||
                rawType.contains(q) ||
                prettyType.contains(q);
          }).toList();
          if (matches.isEmpty) return null;
          return _HistoryDayGroup.fromMeals(day.dateKey, matches);
        })
        .whereType<_HistoryDayGroup>()
        .toList();
  }

  List<_HistoryDayGroup> _groupHistoryByDate(List<Map<String, dynamic>> raw) {
    final Map<String, List<Map<String, dynamic>>> buckets = {};
    for (final m in raw) {
      final rawDate =
          (m['date'] ?? m['createdAt'] ?? NutritionTheme.toDateKey(_now()))
              .toString();
      final key = rawDate.split('T').first;
      buckets.putIfAbsent(key, () => []).add(m);
    }
    final keys = buckets.keys.toList()..sort((a, b) => b.compareTo(a));
    return keys
        .map((k) => _HistoryDayGroup.fromMeals(k, buckets[k]!))
        .toList();
  }

  void _stepHistoryDate(int delta) {
    final next = _historyDate.add(Duration(days: delta));
    final monthChanged =
        next.year != _historyYear || next.month != _historyMonth;
    setState(() {
      _historyDate = next;
      _historyYear = next.year;
      _historyMonth = next.month;
    });
    if (monthChanged) {
      _loadHistory();
    }
  }

  Future<void> _pickHistoryDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _historyDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: const ColorScheme.light(
            primary: NutritionTheme.forestGreen,
            onPrimary: Colors.white,
            surface: NutritionTheme.warmWhite,
            onSurface: NutritionTheme.darkGreenText,
          ),
        ),
        child: child!,
      ),
    );
    if (picked == null) return;
    final clean = DateTime(picked.year, picked.month, picked.day);
    final monthChanged =
        clean.year != _historyYear || clean.month != _historyMonth;
    setState(() {
      _historyDate = clean;
      _historyYear = clean.year;
      _historyMonth = clean.month;
    });
    if (monthChanged) {
      _loadHistory();
    }
  }

  Widget _buildHistoryTab() {
    final dateLabel = DateFormat('EEE, d MMM yyyy').format(_historyDate);
    final groups = _filteredHistoryGroups;
    final hasLogsForDay = _groupHistoryByDate(_historyRaw)
        .any((day) => day.dateKey == NutritionTheme.toDateKey(_historyDate));

    return RefreshIndicator(
      onRefresh: _loadHistory,
      color: NutritionTheme.forestGreen,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 48),
        children: [
          const Text(
            'Meal history',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: NutritionTheme.darkGreenText,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 12),

          // Full date selector bar
          Container(
            constraints: const BoxConstraints(minHeight: 48),
            decoration: BoxDecoration(
              color: NutritionTheme.warmWhite,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: NutritionTheme.sageBorder),
            ),
            child: Row(
              children: [
                IconButton(
                  onPressed: () => _stepHistoryDate(-1),
                  icon: const Icon(
                    Icons.chevron_left_rounded,
                    color: NutritionTheme.darkGreenText,
                  ),
                  tooltip: 'Previous day',
                ),
                Expanded(
                  child: InkWell(
                    onTap: _pickHistoryDate,
                    borderRadius: BorderRadius.circular(10),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.calendar_today_outlined,
                            size: 17,
                            color: NutritionTheme.forestGreen,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              dateLabel,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                                color: NutritionTheme.darkGreenText,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => _stepHistoryDate(1),
                  icon: const Icon(
                    Icons.chevron_right_rounded,
                    color: NutritionTheme.darkGreenText,
                  ),
                  tooltip: 'Next day',
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Search box
          _searchField(
            controller: _historySearchCtrl,
            hint: 'Search by food or meal type',
            query: _historySearchQuery,
            onChanged: (v) => setState(() => _historySearchQuery = v),
            onClear: () {
              _historySearchCtrl.clear();
              setState(() => _historySearchQuery = '');
            },
          ),
          const SizedBox(height: 14),

          if (_loadingHistory)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(
                child: CircularProgressIndicator(
                  color: NutritionTheme.forestGreen,
                ),
              ),
            )
          else if (_historyError != null)
            _errorCard(
              message: _historyError!,
              onRetry: _loadHistory,
            )
          else if (!hasLogsForDay)
            _emptyHistoryMonthCard()
          else if (groups.isEmpty)
            _emptyHistorySearchCard(dateLabel)
          else
            ...groups.map(_buildHistoryDayGroup),
        ],
      ),
    );
  }

  Widget _emptyHistoryMonthCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
      decoration: BoxDecoration(
        color: NutritionTheme.warmWhite,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: NutritionTheme.cardBorder),
      ),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: const BoxDecoration(
              color: NutritionTheme.paleSage,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.schedule_rounded,
              size: 30,
              color: NutritionTheme.forestGreen,
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'No meals logged this month',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: NutritionTheme.darkGreenText,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Meals you log will appear here.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: NutritionTheme.mutedText,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 46,
            child: OutlinedButton(
              onPressed: () => _switchTab(0),
              style: OutlinedButton.styleFrom(
                foregroundColor: NutritionTheme.darkGreenText,
                side: const BorderSide(color: NutritionTheme.sageBorder),
                padding: const EdgeInsets.symmetric(horizontal: 22),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'Go to Meals',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _emptyHistorySearchCard(String monthLabel) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 30),
      decoration: BoxDecoration(
        color: NutritionTheme.warmWhite,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: NutritionTheme.cardBorder),
      ),
      child: Column(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: const BoxDecoration(
              color: NutritionTheme.paleSage,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.search_off_rounded,
              size: 28,
              color: NutritionTheme.forestGreen,
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'No matching meals found',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: NutritionTheme.darkGreenText,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'No meals match "$_historySearchQuery" in $monthLabel.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13.5,
              color: NutritionTheme.mutedText,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 46,
            child: OutlinedButton(
              onPressed: () {
                _historySearchCtrl.clear();
                setState(() => _historySearchQuery = '');
              },
              style: OutlinedButton.styleFrom(
                foregroundColor: NutritionTheme.darkGreenText,
                side: const BorderSide(color: NutritionTheme.sageBorder),
                padding: const EdgeInsets.symmetric(horizontal: 22),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'Clear search',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryDayGroup(_HistoryDayGroup day) {
    final parsed = DateTime.tryParse(day.dateKey);
    final label = parsed != null
        ? DateFormat('EEEE, d MMM yyyy').format(parsed)
        : day.dateKey;

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.calendar_today_outlined,
                size: 14,
                color: NutritionTheme.forestGreen,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: NutritionTheme.darkGreenText,
                  ),
                ),
              ),
              Text(
                '${day.totalCalories} kcal',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: NutritionTheme.forestGreen,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: NutritionTheme.warmWhite,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: NutritionTheme.cardBorder),
            ),
            child: Column(
              children: day.meals.asMap().entries.map((entry) {
                final m = entry.value;
                final isLast = entry.key == day.meals.length - 1;
                final typeLabel = NutritionTheme.formatMealTypeLabel(
                  (m['mealType'] ?? 'Meal').toString(),
                );
                final name =
                    (m['name'] ?? m['mealPlanName'] ?? 'Meal').toString();
                final cal = NutritionTheme.toInt(m['calories']);
                final pro = NutritionTheme.toInt(m['protein']);
                final carb = NutritionTheme.toInt(m['carbs']);
                final fat = NutritionTheme.toInt(m['fat'] ?? m['fats']);
                final hasPhoto = NutritionTheme.extractImageUrl(m).isNotEmpty;

                return Column(
                  children: [
                    InkWell(
                      onTap: () => _showMealHistoryDetail(m),
                      borderRadius: BorderRadius.circular(16),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: NutritionTheme.paleSage,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                typeLabel,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: NutritionTheme.forestGreen,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name,
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: NutritionTheme.darkGreenText,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'P ${pro}g · C ${carb}g · F ${fat}g',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: NutritionTheme.mutedText,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  '$cal kcal',
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: NutritionTheme.forestGreen,
                                  ),
                                ),
                                if (hasPhoto)
                                  const Padding(
                                    padding: EdgeInsets.only(top: 3),
                                    child: Icon(
                                      Icons.camera_alt_outlined,
                                      size: 14,
                                      color: NutritionTheme.mutedText,
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (!isLast)
                      const Divider(
                        height: 1,
                        indent: 14,
                        endIndent: 14,
                        color: Color(BrandHex.tint5),
                      ),
                  ],
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  void _showMealHistoryDetail(Map<String, dynamic> meal) {
    final name = (meal['name'] ?? meal['mealPlanName'] ?? 'Meal').toString();
    final typeLabel =
        NutritionTheme.formatMealTypeLabel((meal['mealType'] ?? 'Meal').toString());
    final photoUrl = NutritionTheme.extractImageUrl(meal);
    final cal = NutritionTheme.toInt(meal['calories']);
    final pro = NutritionTheme.toInt(meal['protein']);
    final carb = NutritionTheme.toInt(meal['carbs']);
    final fat = NutritionTheme.toInt(meal['fat'] ?? meal['fats']);
    final notes = (meal['notes'] ?? meal['mealDescription'] ?? '').toString().trim();

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetCtx) => Container(
        decoration: const BoxDecoration(
          color: NutritionTheme.warmIvory,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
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
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: NutritionTheme.darkGreenText,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          typeLabel,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: NutritionTheme.forestGreen,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(sheetCtx),
                    icon: const Icon(
                      Icons.close_rounded,
                      color: NutritionTheme.mutedText,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: NutritionTheme.warmWhite,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: NutritionTheme.cardBorder),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _detailStat('$cal kcal', 'Calories'),
                    _detailStat('${pro}g', 'Protein'),
                    _detailStat('${carb}g', 'Carbs'),
                    _detailStat('${fat}g', 'Fat'),
                  ],
                ),
              ),
              if (notes.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  notes,
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: NutritionTheme.mutedText,
                  ),
                ),
              ],
              if (photoUrl.isNotEmpty) ...[
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.network(
                    photoUrl,
                    height: 180,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _detailStat(String val, String label) => Column(
        children: [
          Text(
            val,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: NutritionTheme.forestGreen,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11.5,
              color: NutritionTheme.mutedText,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      );

  // ── Shared UI Helpers ─────────────────────────────────────────────────────

  Widget _searchField({
    required TextEditingController controller,
    required String hint,
    required String query,
    required ValueChanged<String> onChanged,
    required VoidCallback onClear,
  }) {
    return TextField(
      controller: controller,
      onChanged: onChanged,
      style: const TextStyle(
        fontSize: 15,
        color: NutritionTheme.darkGreenText,
        fontWeight: FontWeight.w500,
      ),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(
          color: NutritionTheme.mutedText,
          fontSize: 14.5,
        ),
        prefixIcon: const Icon(
          Icons.search_rounded,
          color: NutritionTheme.mutedText,
          size: 21,
        ),
        suffixIcon: query.isNotEmpty
            ? IconButton(
                onPressed: onClear,
                icon: const Icon(
                  Icons.close_rounded,
                  size: 19,
                  color: NutritionTheme.mutedText,
                ),
                tooltip: 'Clear search',
              )
            : null,
        filled: true,
        fillColor: NutritionTheme.warmWhite,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: NutritionTheme.sageBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: NutritionTheme.sageBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(
            color: NutritionTheme.forestGreen,
            width: 1.8,
          ),
        ),
      ),
    );
  }

  Widget _errorCard({
    required String message,
    required VoidCallback onRetry,
  }) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: NutritionTheme.warmWhite,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: NutritionTheme.cardBorder),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 38,
            color: NutritionTheme.errorText,
          ),
          const SizedBox(height: 10),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
              color: NutritionTheme.darkGreenText,
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 46,
            child: ElevatedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text(
                'Retry',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: NutritionTheme.forestGreen,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HistoryDayGroup {
  final String dateKey;
  final List<Map<String, dynamic>> meals;
  final int totalCalories;

  const _HistoryDayGroup({
    required this.dateKey,
    required this.meals,
    required this.totalCalories,
  });

  factory _HistoryDayGroup.fromMeals(
    String dateKey,
    List<Map<String, dynamic>> meals,
  ) {
    final cal = meals.fold<int>(
      0,
      (s, m) => s + NutritionTheme.toInt(m['calories']),
    );
    return _HistoryDayGroup(
      dateKey: dateKey,
      meals: meals,
      totalCalories: cal,
    );
  }
}
