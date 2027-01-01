import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/api_constants.dart';
import '../../core/services/api_service.dart';
import '../../core/services/device_downloads.dart';
import '../nutra_admin/meal_plan_pdf.dart';
import 'meal_plans_helpers.dart';
import 'meal_plans_theme.dart';
import 'widgets/assign_plan_sheet.dart';
import 'widgets/food_form_screen.dart';
import 'widgets/plan_builder_screen.dart';
import 'widgets/meal_ui_controls.dart';
import 'widgets/plan_detail_sheet.dart';

typedef MealListFetcher = Future<List<dynamic>> Function();
typedef MealPlanDeleteHandler = Future<void> Function(String id);

/// Shared Meal Plans workspace serving both Admin (`isTrainer: false`) and
/// Trainer (`isTrainer: true`) routes with Nutricare's forest-green theme and
/// four short tabs: Plans, Assigned, Logs, Foods.
class MealPlansWorkspace extends StatefulWidget {
  final bool isTrainer;
  final Widget? drawer;
  final Widget? bottomNavigationBar;
  final int initialTab;
  final MealListFetcher? onFetchPlans;
  final MealListFetcher? onFetchAssigned;
  final MealListFetcher? onFetchLogs;
  final MealListFetcher? onFetchFoods;
  final MealListFetcher? onFetchMembers;
  final MealPlanDeleteHandler? onDeletePlan;
  final MealPlanDeleteHandler? onDeleteAssignment;
  final AssignPlanSubmitHandler? onAssignPlan;
  final MealPdfDownloadHandler? onDownloadPdf;
  final PlanGoalsFetcher? onFetchGoals;
  final PlanGoalCreator? onCreateGoal;
  final PlanSaver? onSavePlan;
  final FoodSaver? onSaveFood;

  const MealPlansWorkspace({
    super.key,
    required this.isTrainer,
    this.drawer,
    this.bottomNavigationBar,
    this.initialTab = 0,
    this.onFetchPlans,
    this.onFetchAssigned,
    this.onFetchLogs,
    this.onFetchFoods,
    this.onFetchMembers,
    this.onDeletePlan,
    this.onDeleteAssignment,
    this.onAssignPlan,
    this.onDownloadPdf,
    this.onFetchGoals,
    this.onCreateGoal,
    this.onSavePlan,
    this.onSaveFood,
  });

  @override
  State<MealPlansWorkspace> createState() => _MealPlansWorkspaceState();
}

class _MealPlansWorkspaceState extends State<MealPlansWorkspace> {
  static const List<String> _tabLabels = ['Plans', 'Assigned', 'Logs', 'Foods'];
  late int _activeTab;

  List<dynamic> _plans = [];
  List<dynamic> _assignedPlans = [];
  List<dynamic> _mealLogs = [];
  List<dynamic> _foodLibrary = [];
  List<dynamic> _members = [];

  bool _loadingPlans = true;
  bool _loadingAssigned = true;
  bool _loadingLogs = true;
  bool _loadingFoods = true;

  // Library state
  String _planSearch = '';
  final TextEditingController _planSearchCtrl = TextEditingController();
  bool _plansGridView = false; // default List view per mockup & web

  // Assigned state
  String _assignedSearch = '';
  final TextEditingController _assignedSearchCtrl = TextEditingController();
  final Set<String> _expandedAssignedKeys = <String>{};

  // Logs state (kept at workspace level so viewing details never resets them)
  final TextEditingController _logSearchCtrl = TextEditingController();
  String _logSearch = '';
  String _logMemberFilter = 'all';
  String _logStatusFilter = 'all'; // all | planned | other
  DateTime? _logDateFilter;

  // Food library state
  String _foodSearch = '';
  final TextEditingController _foodSearchCtrl = TextEditingController();
  bool _foodsGridView = false;

  // Clipboard helper across detail & builder
  Map<String, dynamic>? _copiedMealBlock;

  @override
  void initState() {
    super.initState();
    _activeTab = widget.initialTab.clamp(0, 3);
    _loadAll();
  }

  @override
  void dispose() {
    _logSearchCtrl.dispose();
    _planSearchCtrl.dispose();
    _assignedSearchCtrl.dispose();
    _foodSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    await Future.wait([
      _fetchPlans(),
      _fetchAssigned(),
      _fetchFoods(),
      _fetchMembers(),
      _fetchLogs(),
    ]);
  }

  Future<void> _fetchPlans() async {
    if (mounted) setState(() => _loadingPlans = true);
    try {
      final List<dynamic> data;
      if (widget.onFetchPlans != null) {
        data = await widget.onFetchPlans!();
      } else {
        final endpoint = widget.isTrainer
            ? ApiConstants.nutraTrainerActiveMealPlans
            : ApiConstants.nutraAdminActiveMealPlans;
        final res = await ApiService.get(
          endpoint,
          queryParams: {'module': 'nutra'},
        );
        data = res.data is Map && res.data['data'] is List
            ? List.from(res.data['data'] as List)
            : const [];
      }
      if (mounted) setState(() => _plans = data);
    } catch (e) {
      debugPrint('Error loading meal plans: $e');
    } finally {
      if (mounted) setState(() => _loadingPlans = false);
    }
  }

  Future<void> _fetchAssigned() async {
    if (mounted) setState(() => _loadingAssigned = true);
    try {
      final List<dynamic> data;
      if (widget.onFetchAssigned != null) {
        data = await widget.onFetchAssigned!();
      } else {
        final endpoint = widget.isTrainer
            ? ApiConstants.nutraTrainerAssignedMealPlans
            : ApiConstants.nutraAdminAssignedMealPlans;
        final res = await ApiService.get(
          endpoint,
          queryParams: {'module': 'nutra'},
        );
        data = res.data is Map && res.data['data'] is List
            ? List.from(res.data['data'] as List)
            : const [];
      }
      if (mounted) {
        setState(() {
          _assignedPlans = data;
          if (_expandedAssignedKeys.isEmpty && data.isNotEmpty) {
            final first = _groupAssignedPlans(data).firstOrNull;
            if (first != null) {
              _expandedAssignedKeys.add(first['groupKey'].toString());
            }
          }
        });
      }
    } catch (e) {
      debugPrint('Error loading assigned plans: $e');
    } finally {
      if (mounted) setState(() => _loadingAssigned = false);
    }
  }

  Future<void> _fetchFoods() async {
    if (mounted) setState(() => _loadingFoods = true);
    try {
      final List<dynamic> data;
      if (widget.onFetchFoods != null) {
        data = await widget.onFetchFoods!();
      } else {
        final endpoint = widget.isTrainer
            ? ApiConstants.nutraTrainerFoodLibrary
            : ApiConstants.nutraFoodLibrary;
        final res = await ApiService.get(endpoint);
        final raw = res.data is Map ? (res.data['data'] ?? res.data) : res.data;
        data = raw is List ? List.from(raw) : const [];
      }
      if (mounted) setState(() => _foodLibrary = data);
    } catch (e) {
      debugPrint('Error loading food library: $e');
    } finally {
      if (mounted) setState(() => _loadingFoods = false);
    }
  }

  Future<void> _fetchMembers() async {
    try {
      final List<dynamic> data;
      if (widget.onFetchMembers != null) {
        data = await widget.onFetchMembers!();
      } else {
        final endpoint = widget.isTrainer
            ? ApiConstants.nutraTrainerClients
            : ApiConstants.nutraAdminMembers;
        final res = await ApiService.get(endpoint);
        final raw = res.data is Map ? (res.data['data'] ?? res.data) : res.data;
        data = raw is List ? List.from(raw) : const [];
      }
      if (mounted) setState(() => _members = data);
    } catch (e) {
      debugPrint('Error loading members: $e');
    }
  }

  Future<void> _fetchLogs() async {
    if (mounted) setState(() => _loadingLogs = true);
    try {
      final List<dynamic> data;
      if (widget.onFetchLogs != null) {
        data = await widget.onFetchLogs!();
      } else {
        final assignedEndpoint = widget.isTrainer
            ? ApiConstants.nutraTrainerAssignedMealPlans
            : ApiConstants.nutraAdminAssignedMealPlans;
        final assignedRes = await ApiService.get(
          assignedEndpoint,
          queryParams: {'module': 'nutra'},
        );
        final assignedList =
            assignedRes.data is Map && assignedRes.data['data'] is List
            ? List.from(assignedRes.data['data'] as List)
            : const [];
        final planIds = assignedList
            .whereType<Map>()
            .map((p) => (p['id'] ?? p['_id'])?.toString() ?? '')
            .where((id) => id.isNotEmpty)
            .toList();
        if (planIds.isEmpty) {
          if (mounted) setState(() => _mealLogs = []);
          return;
        }
        final logsRes = await ApiService.get(
          ApiConstants.nutraMealCheckLogs,
          queryParams: {'planIds': planIds.join(','), 'all': 1},
        );
        final raw = logsRes.data is Map
            ? (logsRes.data['data'] ?? logsRes.data)
            : logsRes.data;
        data = raw is List ? List.from(raw) : const [];
      }
      if (mounted) setState(() => _mealLogs = data);
    } catch (e) {
      debugPrint('Error loading meal logs: $e');
    } finally {
      if (mounted) setState(() => _loadingLogs = false);
    }
  }

  bool _downloading = false;

  /// Saves the plan PDF straight to Downloads with progress and feedback.
  Future<void> _downloadPdf(
    Map<String, dynamic> plan, {
    String? memberName,
    String? memberEmail,
  }) async {
    if (widget.onDownloadPdf != null) {
      await widget.onDownloadPdf!(
        plan,
        memberName: memberName,
        memberEmail: memberEmail,
      );
      return;
    }
    if (_downloading) return;
    _downloading = true;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context, rootNavigator: true);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const PopScope(
        canPop: false,
        child: Dialog(
          backgroundColor: MealPlansTheme.warmOffWhite,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 22, vertical: 20),
            child: Row(
              children: [
                SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.6,
                    color: MealPlansTheme.forestGreen,
                  ),
                ),
                SizedBox(width: 16),
                Expanded(
                  child: Text(
                    'Preparing PDF…',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: MealPlansTheme.darkText,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    try {
      final saved = await MealPlanPdf.downloadWithFallback(
        plan,
        isTrainer: widget.isTrainer,
        memberName: memberName,
        memberEmail: memberEmail,
      );
      navigator.pop();
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: MealPlansTheme.forestGreen,
            content: Text('Saved to ${saved.location}: ${saved.fileName}'),
            action: SnackBarAction(
              label: 'Open',
              textColor: MealPlansTheme.freshGreen,
              onPressed: () => DeviceDownloads.open(saved),
            ),
          ),
        );
    } catch (e) {
      navigator.pop();
      final msg = e.toString().replaceFirst('Exception: ', '');
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: MealPlansTheme.danger,
            content: Text('Could not download the PDF. $msg'),
          ),
        );
    } finally {
      _downloading = false;
    }
  }

  Future<void> _openPlanBuilder({
    Map<String, dynamic>? plan,
    bool isDuplicate = false,
  }) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PlanBuilderScreen(
          isTrainer: widget.isTrainer,
          initialPlan: plan,
          isDuplicate: isDuplicate,
          foodLibrary: _foodLibrary,
          copiedMealBlock: _copiedMealBlock,
          onCopyMealBlock: (b) => _copiedMealBlock = b,
          onFetchGoals: widget.onFetchGoals,
          onCreateGoal: widget.onCreateGoal,
          onSavePlan: widget.onSavePlan,
        ),
      ),
    );
    if (saved == true) {
      await _fetchPlans();
    }
  }

  Future<void> _openFoodForm({Map<String, dynamic>? food}) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => FoodFormScreen(
          isTrainer: widget.isTrainer,
          initialFood: food,
          onSaveFood: widget.onSaveFood,
        ),
      ),
    );
    if (saved == true) {
      await _fetchFoods();
    }
  }

  Future<void> _openAssignSheet(Map<String, dynamic> plan) async {
    final assigned = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: MealPlansTheme.warmOffWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => AssignPlanBottomSheet(
        plan: plan,
        members: _members,
        assignedPlans: _assignedPlans,
        onSubmit: (planId, memberIds) async {
          if (widget.onAssignPlan != null) {
            await widget.onAssignPlan!(planId, memberIds);
            return;
          }
          final res = await ApiService.post(
            ApiConstants.nutraAssignMealPlan,
            data: {'planId': planId, 'memberIds': memberIds},
          );
          if (res.data is Map && res.data['success'] != true) {
            throw Exception(res.data['message'] ?? 'Assign failed');
          }
        },
      ),
    );
    if (assigned == true) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Plan assigned successfully'),
            backgroundColor: MealPlansTheme.forestGreen,
          ),
        );
      }
      await Future.wait([_fetchPlans(), _fetchAssigned()]);
    }
  }

  Future<void> _confirmAndDeletePlan(Map<String, dynamic> plan) async {
    final id = (plan['id'] ?? plan['_id'] ?? '').toString().trim();
    final name = (plan['name'] ?? 'this plan').toString();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Plan'),
        content: Text('Delete "$name"? This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: MealPlansTheme.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirm != true || id.isEmpty) return;

    try {
      if (widget.onDeletePlan != null) {
        await widget.onDeletePlan!(id);
      } else {
        await ApiService.delete(ApiConstants.nutraDeleteMealPlan(id));
      }
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Deleted "$name"')));
      }
      await _fetchPlans();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to delete plan: $e'),
            backgroundColor: MealPlansTheme.danger,
          ),
        );
      }
    }
  }

  Future<bool> _removeAssignment(Map<String, dynamic> assignment) async {
    final id =
        (assignment['recordId'] ??
                assignment['id'] ??
                assignment['_id'] ??
                assignment['planId'] ??
                '')
            .toString()
            .trim();
    if (id.isEmpty) return false;
    try {
      if (widget.onDeleteAssignment != null) {
        await widget.onDeleteAssignment!(id);
      } else {
        await ApiService.delete(ApiConstants.nutraDeleteMealPlan(id));
      }
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Assignment removed')));
      }
      await _fetchAssigned();
      return true;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to remove assignment: $e'),
            backgroundColor: MealPlansTheme.danger,
          ),
        );
      }
      return false;
    }
  }

  void _openPlanDetail(
    Map<String, dynamic> plan, {
    List<Map<String, dynamic>>? assignedMembers,
  }) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PlanDetailScreen(
          plan: plan,
          foodLibrary: _foodLibrary,
          isTrainer: widget.isTrainer,
          assignedMembers: assignedMembers,
          onDownloadPdf: _downloadPdf,
          onCopyMealBlock: (b) => setState(() => _copiedMealBlock = b),
          onRemoveAssignment: _removeAssignment,
        ),
      ),
    );
  }

  // Matches web grouping: `${source === 'self' ? 'self' : 'staff'}:${name}`
  // while preserving every distinct assignment `recordId`.
  List<Map<String, dynamic>> _groupAssignedPlans(List<dynamic> rawList) {
    final grouped = <String, Map<String, dynamic>>{};
    for (final raw in rawList) {
      if (raw is! Map) continue;
      final item = Map<String, dynamic>.from(raw);
      final planObj = item['plan'] is Map
          ? Map<String, dynamic>.from(item['plan'] as Map)
          : item;
      final planName =
          (item['name'] ?? item['planName'] ?? planObj['name'] ?? 'Meal Plan')
              .toString()
              .trim();
      final source = (item['source'] ?? 'staff').toString().toLowerCase();
      final key = '${source == 'self' ? 'self' : 'staff'}:$planName';

      if (!grouped.containsKey(key)) {
        final fullLibraryPlan = _plans.whereType<Map>().firstWhere(
          (p) =>
              (p['id'] ?? p['_id'])?.toString() ==
                  (item['sourcePlanId'] ?? item['planId'])?.toString() ||
              (p['name'] ?? '').toString().trim() == planName,
          orElse: () => const <dynamic, dynamic>{},
        );
        grouped[key] = {
          if (fullLibraryPlan.isNotEmpty)
            ...Map<String, dynamic>.from(fullLibraryPlan),
          ...planObj,
          ...item,
          'name': planName,
          'groupKey': key,
          'assignedMembers': <Map<String, dynamic>>[],
        };
      }

      final recordId = (item['id'] ?? item['_id'] ?? item['assignmentId'] ?? '')
          .toString();
      final memberMap = item['member'] is Map
          ? item['member'] as Map
          : const {};
      final memberDetails = item['memberDetails'] is Map
          ? Map<String, dynamic>.from(item['memberDetails'] as Map)
          : null;
      final memberName =
          (item['assignedTo'] ??
                  item['memberName'] ??
                  memberMap['name'] ??
                  memberMap['fullName'] ??
                  'Unknown Member')
              .toString();
      final memberEmail =
          (item['memberEmail'] ??
                  memberDetails?['email'] ??
                  memberMap['email'] ??
                  '')
              .toString()
              .trim();

      String assignedDate = '';
      final rawDate =
          item['assignedDate'] ?? item['assignedAt'] ?? item['createdAt'];
      if (rawDate != null && rawDate.toString().trim().isNotEmpty) {
        final dt = DateTime.tryParse(rawDate.toString().trim());
        assignedDate = dt != null
            ? DateFormat('d MMM yyyy').format(dt.toLocal())
            : rawDate.toString().trim();
      } else if ((item['createdDate'] ?? '').toString().trim().isNotEmpty) {
        assignedDate = item['createdDate'].toString().trim();
      }

      (grouped[key]!['assignedMembers'] as List<Map<String, dynamic>>).add({
        'recordId': recordId,
        'planId': recordId,
        'memberName': memberName,
        'memberEmail': memberEmail,
        'memberDetails': memberDetails,
        'assignedDate': assignedDate,
        'planData': {...planObj, ...item, 'name': planName},
      });
    }
    return grouped.values.toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: MealPlansTheme.warmOffWhite,
      drawer: widget.drawer,
      bottomNavigationBar: widget.bottomNavigationBar,
      appBar: AppBar(
        backgroundColor: MealPlansTheme.forestGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Meal Plans',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 19),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh meal plans',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadAll,
          ),
        ],
      ),
      body: Column(
        children: [
          _buildTopTabStrip(),
          Expanded(
            child: IndexedStack(
              index: _activeTab,
              children: [
                _buildPlansTab(),
                _buildAssignedTab(),
                _buildLogsTab(),
                _buildFoodsTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopTabStrip() {
    return Container(
      width: double.infinity,
      color: MealPlansTheme.warmOffWhite,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      child: Row(
        children: List.generate(_tabLabels.length, (index) {
          final selected = _activeTab == index;
          return Expanded(
            child: GestureDetector(
              key: ValueKey('meal_tab_${_tabLabels[index].toLowerCase()}'),
              onTap: () => setState(() => _activeTab = index),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                decoration: BoxDecoration(
                  color: selected
                      ? MealPlansTheme.activeTabFill
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(18),
                ),
                alignment: Alignment.center,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _tabLabels[index],
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      color: selected
                          ? MealPlansTheme.forestGreen
                          : MealPlansTheme.mutedText,
                    ),
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  // ============================================================
  // TAB 1: PLANS LIBRARY
  // ============================================================

  Widget _buildPlansTab() {
    if (_loadingPlans) {
      return const Center(
        child: CircularProgressIndicator(color: MealPlansTheme.forestGreen),
      );
    }

    final q = _planSearch.trim().toLowerCase();
    final plans = _plans
        .whereType<Map>()
        .map((p) => Map<String, dynamic>.from(p))
        .where((p) {
          if (q.isEmpty) return true;
          return [
            p['name'],
            p['creatorName'],
            humanizeMealPlanGoal(p['goal']),
            p['description'],
          ].any((v) => (v ?? '').toString().toLowerCase().contains(q));
        })
        .toList();

    return RefreshIndicator(
      color: MealPlansTheme.forestGreen,
      onRefresh: _fetchPlans,
      child: ListView(
        key: const PageStorageKey('meal_plans_library_list'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          _sectionHeader(
            title: 'Meal Plan Library',
            count: q.isEmpty
                ? '${_plans.length} active plan${_plans.length == 1 ? '' : 's'}'
                : '${plans.length} of ${_plans.length} plans',
            actionLabel: 'Create plan',
            actionKey: const ValueKey('plans_create_button'),
            onAction: () => _openPlanBuilder(),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _searchField(
                  key: const ValueKey('plans_search_field'),
                  controller: _planSearchCtrl,
                  hint: 'Search plans, goals or trainers',
                  onChanged: (v) => setState(() => _planSearch = v),
                ),
              ),
              const SizedBox(width: 8),
              MealViewToggle(
                key: const ValueKey('plans_view_toggle'),
                isGrid: _plansGridView,
                onChanged: (grid) => setState(() => _plansGridView = grid),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (plans.isEmpty)
            _emptyCard(
              q.isEmpty
                  ? Icons.restaurant_menu_rounded
                  : Icons.search_off_rounded,
              q.isEmpty
                  ? 'No meal plans yet'
                  : 'No plans match "${_planSearch.trim()}"',
              onClear: q.isEmpty
                  ? null
                  : () => _clearSearch(_planSearchCtrl, () => _planSearch = ''),
            )
          else if (_plansGridView)
            ..._gridRows(plans, _planGridCard)
          else
            for (final plan in plans) ...[
              _planListRow(plan),
              const SizedBox(height: 10),
            ],
        ],
      ),
    );
  }

  // ── shared list helpers ───────────────────────────────────

  Widget _sectionHeader({
    required String title,
    required String count,
    String? actionLabel,
    Key? actionKey,
    VoidCallback? onAction,
  }) {
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 10,
      runSpacing: 8,
      children: [
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w800,
                color: MealPlansTheme.darkText,
              ),
            ),
            Text(
              count,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: MealPlansTheme.mutedText,
              ),
            ),
          ],
        ),
        if (actionLabel != null && onAction != null)
          ElevatedButton.icon(
            key: actionKey,
            onPressed: onAction,
            style: _primaryButtonStyle(),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: Text(
              actionLabel,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
              ),
            ),
          ),
      ],
    );
  }

  ButtonStyle _primaryButtonStyle({EdgeInsets? padding}) =>
      ElevatedButton.styleFrom(
        backgroundColor: MealPlansTheme.forestGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        side: BorderSide.none,
        padding:
            padding ?? const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      );

  Widget _searchField({
    required Key key,
    required TextEditingController controller,
    required String hint,
    required ValueChanged<String> onChanged,
  }) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) => TextField(
        key: key,
        controller: controller,
        onChanged: onChanged,
        textInputAction: TextInputAction.search,
        decoration: MealPlansTheme.inputDecoration(
          hintText: hint,
          prefixIcon: const Icon(
            Icons.search_rounded,
            color: MealPlansTheme.mutedText,
          ),
          suffixIcon: value.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear search',
                  icon: const Icon(
                    Icons.close_rounded,
                    size: 19,
                    color: MealPlansTheme.mutedText,
                  ),
                  onPressed: () {
                    controller.clear();
                    onChanged('');
                  },
                ),
        ),
      ),
    );
  }

  void _clearSearch(TextEditingController ctrl, VoidCallback reset) {
    ctrl.clear();
    setState(reset);
  }

  /// 2 columns on phones, 3 on wide screens, rows of equal height.
  /// Grid rows as separate scroll children, so the ListView only builds and
  /// lays out the rows on screen (one big Column made the toggle lag on
  /// large libraries). Each card is built lazily inside its row's Builder.
  List<Widget> _gridRows<T>(List<T> items, Widget Function(T) card) {
    // Tabs use 16 px horizontal padding on each side.
    final w = MediaQuery.sizeOf(context).width - 32;
    final cols = w >= 900 ? 3 : (w >= 300 ? 2 : 1);
    const gap = 10.0;
    return [
      for (var i = 0; i < items.length; i += cols)
        Builder(
          key: ValueKey('grid_row_$i'),
          builder: (_) {
            final cells = <Widget>[];
            for (var c = 0; c < cols; c++) {
              if (c > 0) cells.add(const SizedBox(width: gap));
              cells.add(
                Expanded(
                  child: i + c < items.length
                      ? card(items[i + c])
                      : const SizedBox(),
                ),
              );
            }
            return Padding(
              padding: const EdgeInsets.only(bottom: gap),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: cells,
                ),
              ),
            );
          },
        ),
    ];
  }

  ({
    String name,
    String creator,
    String desc,
    String goal,
    String protein,
    int meals,
    int activeDays,
    String? totalDays,
  })
  _planInfo(Map<String, dynamic> plan) {
    final configuredProtein = configuredTargetProtein(plan);
    final calcProtein = calculatedProteinFromPlan(
      plan,
      foodLibrary: _foodLibrary,
    );
    final displayProtein = configuredProtein > 0
        ? configuredProtein
        : calcProtein;
    final activeDays = plan['activeDays'] is List
        ? (plan['activeDays'] as List)
              .map((e) => e.toString().trim())
              .where((e) => e.isNotEmpty)
              .length
        : 0;
    final total = plan['durationNumberOfDays'] ?? plan['durationNumberOfWeeks'];
    final desc = (plan['description'] ?? '').toString().trim();
    return (
      name: (plan['name'] ?? 'Meal Plan').toString(),
      creator: (plan['creatorName'] ?? '').toString().trim(),
      desc: desc == 'No directive details.' ? '' : desc,
      goal: humanizeMealPlanGoal(plan['goal']),
      protein:
          '${formatNutritionNum(displayProtein)} g${configuredProtein > 0 ? '' : ' (calc)'}',
      meals: countPlanMeals(plan),
      activeDays: activeDays > 0
          ? activeDays
          : parseMealNum(plan['durationDaysPerWeek']).round(),
      totalDays: total == null || total.toString().trim().isEmpty
          ? null
          : total.toString(),
    );
  }

  Widget _planMenu(Map<String, dynamic> plan) => MealActionMenu(
    key: ValueKey('plan_menu_${plan['_id'] ?? plan['id'] ?? plan['name']}'),
    actions: const [
      MealMenuAction('pdf', 'Download PDF', Icons.download_rounded),
      MealMenuAction('duplicate', 'Duplicate', Icons.copy_all_rounded),
      MealMenuAction('edit', 'Edit', Icons.edit_outlined),
      MealMenuAction(
        'delete',
        'Delete',
        Icons.delete_outline_rounded,
        destructive: true,
      ),
    ],
    onSelected: (action) {
      switch (action) {
        case 'pdf':
          _downloadPdf(plan);
        case 'duplicate':
          _openPlanBuilder(plan: plan, isDuplicate: true);
        case 'edit':
          _openPlanBuilder(plan: plan, isDuplicate: false);
        case 'delete':
          _confirmAndDeletePlan(plan);
      }
    },
  );

  Widget _miniStat(IconData icon, String text) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 15, color: MealPlansTheme.forestGreen),
      const SizedBox(width: 5),
      Flexible(
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: MealPlansTheme.darkText,
          ),
        ),
      ),
    ],
  );

  Widget _goalChip(String goal) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
    decoration: BoxDecoration(
      color: MealPlansTheme.paleSage,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      goal,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w700,
        color: MealPlansTheme.forestGreen,
      ),
    ),
  );

  Widget _planGridCard(Map<String, dynamic> plan) {
    final i = _planInfo(plan);
    return Material(
      key: ValueKey('plan_grid_${plan['_id'] ?? plan['id'] ?? i.name}'),
      color: MealPlansTheme.cardWhite,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: MealPlansTheme.sageBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openPlanDetail(plan),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 2, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        i.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: MealPlansTheme.darkText,
                          height: 1.2,
                        ),
                      ),
                    ),
                  ),
                  _planMenu(plan),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (i.creator.isNotEmpty)
                      Text(
                        'by ${i.creator}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: MealPlansTheme.mutedText,
                        ),
                      ),
                    if (i.desc.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        i.desc,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: MealPlansTheme.mutedText,
                          height: 1.3,
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    _goalChip(i.goal),
                    const SizedBox(height: 8),
                    _miniStat(Icons.egg_alt_outlined, i.protein),
                    const SizedBox(height: 4),
                    _miniStat(
                      Icons.restaurant_rounded,
                      '${i.meals} meal${i.meals == 1 ? '' : 's'}',
                    ),
                    if (i.activeDays > 0) ...[
                      const SizedBox(height: 4),
                      _miniStat(
                        Icons.event_repeat_rounded,
                        '${i.activeDays} days/week',
                      ),
                    ],
                    if (i.totalDays != null) ...[
                      const SizedBox(height: 4),
                      _miniStat(
                        Icons.date_range_rounded,
                        '${i.totalDays} days',
                      ),
                    ],
                  ],
                ),
              ),
              const Spacer(),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => _openAssignSheet(plan),
                    style: _primaryButtonStyle(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                    child: const Text(
                      'Assign',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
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

  Widget _planListRow(Map<String, dynamic> plan) {
    final i = _planInfo(plan);
    final stats = [
      i.protein,
      '${i.meals} meal${i.meals == 1 ? '' : 's'}',
      if (i.activeDays > 0) '${i.activeDays} days/wk',
      if (i.totalDays != null) '${i.totalDays} days',
    ].join(' · ');
    return Container(
      key: ValueKey('plan_row_${plan['_id'] ?? plan['id'] ?? i.name}'),
      padding: const EdgeInsets.fromLTRB(14, 8, 4, 12),
      decoration: MealPlansTheme.cardDecoration(radius: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        i.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: MealPlansTheme.darkText,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _goalChip(i.goal),
                          if (i.creator.isNotEmpty)
                            Text(
                              'by ${i.creator}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: MealPlansTheme.mutedText,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              _planMenu(plan),
            ],
          ),
          if (i.desc.isNotEmpty) ...[
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: Text(
                i.desc,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: MealPlansTheme.mutedText,
                ),
              ),
            ),
          ],
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: Text(
              stats,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: MealPlansTheme.darkText,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _openPlanDetail(plan),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: MealPlansTheme.forestGreen,
                      side: const BorderSide(color: MealPlansTheme.sageBorder),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Text(
                      'View details',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => _openAssignSheet(plan),
                    style: _primaryButtonStyle(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                    child: const Text(
                      'Assign',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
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

  // ============================================================
  // TAB 2: ASSIGNED PLANS
  // ============================================================

  Widget _buildAssignedTab() {
    if (_loadingAssigned) {
      return const Center(
        child: CircularProgressIndicator(color: MealPlansTheme.forestGreen),
      );
    }

    final q = _assignedSearch.trim().toLowerCase();
    final grouped = _groupAssignedPlans(_assignedPlans).where((g) {
      if (q.isEmpty) return true;
      final matchesPlan = (g['name'] ?? '').toString().toLowerCase().contains(
        q,
      );
      final members = g['assignedMembers'] as List<Map<String, dynamic>>;
      final matchesMember = members.any(
        (m) => (m['memberName'] ?? '').toString().toLowerCase().contains(q),
      );
      return matchesPlan || matchesMember;
    }).toList();

    return RefreshIndicator(
      color: MealPlansTheme.forestGreen,
      onRefresh: () async {
        await Future.wait([_fetchPlans(), _fetchAssigned()]);
      },
      child: ListView(
        key: const PageStorageKey('meal_plans_assigned_list'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          _sectionHeader(
            title: 'Assigned Plans',
            count:
                '${grouped.length} plan${grouped.length == 1 ? '' : 's'} · '
                '${grouped.fold<int>(0, (n, g) => n + (g['assignedMembers'] as List).length)} assignments',
          ),
          const SizedBox(height: 10),
          _searchField(
            key: const ValueKey('assigned_search_field'),
            controller: _assignedSearchCtrl,
            hint: 'Search plan or member',
            onChanged: (v) => setState(() => _assignedSearch = v),
          ),
          const SizedBox(height: 12),
          if (grouped.isEmpty)
            _emptyCard(
              _assignedSearch.trim().isEmpty
                  ? Icons.assignment_outlined
                  : Icons.search_off_rounded,
              _assignedSearch.trim().isEmpty
                  ? 'No assigned meal plans yet'
                  : 'No plans or members match "${_assignedSearch.trim()}"',
              onClear: _assignedSearch.trim().isEmpty
                  ? null
                  : () => _clearSearch(
                      _assignedSearchCtrl,
                      () => _assignedSearch = '',
                    ),
            )
          else
            for (final group in grouped) ...[
              _assignedGroupCard(group),
              const SizedBox(height: 12),
            ],
        ],
      ),
    );
  }

  Widget _assignedGroupCard(Map<String, dynamic> group) {
    final groupKey = (group['groupKey'] ?? group['name']).toString();
    final members = (group['assignedMembers'] as List<Map<String, dynamic>>);
    final cal = formatNutritionNum(
      parseMealNum(group['targetCalories'] ?? 2000),
    );
    final mealsCount = countPlanMeals(group);
    final activeDays = group['activeDays'] is List
        ? (group['activeDays'] as List)
              .where((e) => e.toString().trim().isNotEmpty)
              .length
        : parseMealNum(group['durationDaysPerWeek']).round();
    final totalDays =
        group['durationNumberOfDays'] ?? group['durationNumberOfWeeks'];
    final names = members
        .map((m) => (m['memberName'] ?? '').toString().trim())
        .where((n) => n.isNotEmpty)
        .toSet()
        .toList();
    final preview = names.isEmpty
        ? ''
        : names.take(2).join(', ') +
              (names.length > 2 ? ' +${names.length - 2} more' : '');

    Widget stat(String value, String label) => Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
        decoration: BoxDecoration(
          color: MealPlansTheme.paleSage,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                maxLines: 1,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: MealPlansTheme.darkText,
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                color: MealPlansTheme.mutedText,
              ),
            ),
          ],
        ),
      ),
    );

    return Container(
      key: ValueKey('assigned_card_$groupKey'),
      padding: const EdgeInsets.all(14),
      decoration: MealPlansTheme.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: MealPlansTheme.paleSage,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.restaurant_menu_rounded,
                  color: MealPlansTheme.forestGreen,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      (group['name'] ?? 'Meal Plan').toString(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: MealPlansTheme.darkText,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(
                          Icons.people_alt_outlined,
                          size: 15,
                          color: MealPlansTheme.teal,
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            '${members.length} member${members.length == 1 ? '' : 's'} assigned',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: MealPlansTheme.teal,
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
          Row(
            children: [
              stat(cal, 'kcal / day'),
              const SizedBox(width: 8),
              stat('$mealsCount', mealsCount == 1 ? 'meal' : 'meals'),
              const SizedBox(width: 8),
              stat(
                activeDays > 0 ? '$activeDays/wk' : '—',
                totalDays != null ? '$totalDays days' : 'active days',
              ),
            ],
          ),
          if (preview.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              preview,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                color: MealPlansTheme.mutedText,
              ),
            ),
          ],
          const SizedBox(height: 12),
          ElevatedButton.icon(
            key: ValueKey('assigned_open_$groupKey'),
            onPressed: () => _openPlanDetail(group, assignedMembers: members),
            style: _primaryButtonStyle(
              padding: const EdgeInsets.symmetric(vertical: 11),
            ),
            icon: const Icon(Icons.open_in_new_rounded, size: 17),
            label: const Text(
              'Open plan',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // TAB 3: MEAL LOGS
  // ============================================================

  Widget _buildLogsTab() {
    if (_loadingLogs) {
      return const Center(
        child: CircularProgressIndicator(color: MealPlansTheme.forestGreen),
      );
    }

    // Counters come from live records using web's `checkStatus !== 'other'` rule.
    final allLogs = _mealLogs
        .whereType<Map>()
        .map((l) => Map<String, dynamic>.from(l))
        .toList();
    final totalCount = allLogs.length;
    final plannedCount = allLogs.where(isPlannedMealLog).length;
    final otherCount = allLogs.where(isOtherMealLog).length;

    final memberNames =
        allLogs
            .map(
              (l) => (l['memberDisplayName'] ?? l['memberName'] ?? '')
                  .toString()
                  .trim(),
            )
            .where((s) => s.isNotEmpty)
            .toSet()
            .toList()
          ..sort();

    final q = _logSearch.trim().toLowerCase();
    final selectedDateStr = _logDateFilter == null
        ? ''
        : DateFormat('yyyy-MM-dd').format(_logDateFilter!);

    final filtered = allLogs.where((log) {
      final member = (log['memberDisplayName'] ?? log['memberName'] ?? '')
          .toString();
      final matchesSearch =
          q.isEmpty ||
          member.toLowerCase().contains(q) ||
          (log['mealPlanName'] ?? '').toString().toLowerCase().contains(q) ||
          (log['name'] ?? '').toString().toLowerCase().contains(q) ||
          (log['alternativeFoodName'] ?? '').toString().toLowerCase().contains(
            q,
          );
      final matchesMember =
          _logMemberFilter == 'all' || member == _logMemberFilter;
      final matchesDate =
          selectedDateStr.isEmpty || mealLogDateKey(log) == selectedDateStr;
      final matchesStatus =
          _logStatusFilter == 'all' ||
          (_logStatusFilter == 'planned'
              ? isPlannedMealLog(log)
              : isOtherMealLog(log));
      return matchesSearch && matchesMember && matchesDate && matchesStatus;
    }).toList();

    final grouped = <String, List<Map<String, dynamic>>>{};
    for (final log in filtered) {
      final key = mealLogDateKey(log);
      grouped.putIfAbsent(key, () => []).add(log);
    }
    final sortedDates = grouped.keys.toList()..sort((a, b) => b.compareTo(a));

    return RefreshIndicator(
      color: MealPlansTheme.forestGreen,
      onRefresh: _fetchLogs,
      child: ListView(
        key: const PageStorageKey('meal_plans_logs_list'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          _sectionHeader(
            title: 'Meal Logs',
            count: '${filtered.length} of $totalCount logs shown',
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _logCounterCard(
                'all',
                'Total',
                totalCount,
                Icons.receipt_long_rounded,
              ),
              const SizedBox(width: 8),
              _logCounterCard(
                'planned',
                'Planned',
                plannedCount,
                Icons.task_alt_rounded,
              ),
              const SizedBox(width: 8),
              _logCounterCard(
                'other',
                'Other',
                otherCount,
                Icons.swap_horiz_rounded,
              ),
            ],
          ),
          const SizedBox(height: 12),
          _searchField(
            key: const ValueKey('logs_search_field'),
            controller: _logSearchCtrl,
            hint: 'Search member, plan or food',
            onChanged: (v) => setState(() => _logSearch = v),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: MealSelectField(
                  key: const ValueKey('logs_member_select'),
                  title: 'Filter by member',
                  icon: Icons.person_outline_rounded,
                  searchable: memberNames.length > 6,
                  value:
                      (_logMemberFilter == 'all' ||
                          memberNames.contains(_logMemberFilter))
                      ? _logMemberFilter
                      : 'all',
                  options: [
                    const MealSelectOption('all', 'All members'),
                    for (final m in memberNames) MealSelectOption(m, m),
                  ],
                  onChanged: (v) => setState(() => _logMemberFilter = v),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(flex: 2, child: _logDateField()),
            ],
          ),
          if (_logFiltersActive)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const ValueKey('logs_clear_filters'),
                onPressed: () {
                  _logSearchCtrl.clear();
                  setState(() {
                    _logSearch = '';
                    _logMemberFilter = 'all';
                    _logDateFilter = null;
                    _logStatusFilter = 'all';
                  });
                },
                style: TextButton.styleFrom(
                  foregroundColor: MealPlansTheme.forestGreen,
                ),
                icon: const Icon(Icons.filter_alt_off_outlined, size: 17),
                label: const Text(
                  'Clear filters',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          const SizedBox(height: 12),
          if (sortedDates.isEmpty)
            _emptyCard(
              _logFiltersActive
                  ? Icons.search_off_rounded
                  : Icons.receipt_long_outlined,
              _logFiltersActive
                  ? 'No meal logs match these filters'
                  : 'No meal logs yet',
            )
          else
            for (final dateKey in sortedDates) ...[
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: MealPlansTheme.paleSage,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  formatLogGroupHeading(dateKey),
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: MealPlansTheme.darkText,
                  ),
                ),
              ),
              for (final log in grouped[dateKey]!) ...[
                _mealLogCard(log),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 6),
            ],
        ],
      ),
    );
  }

  bool get _logFiltersActive =>
      _logSearch.trim().isNotEmpty ||
      _logMemberFilter != 'all' ||
      _logDateFilter != null ||
      _logStatusFilter != 'all';

  Widget _logCounterCard(
    String filter,
    String label,
    int value,
    IconData icon,
  ) {
    final on = _logStatusFilter == filter;
    return Expanded(
      child: Semantics(
        selected: on,
        button: true,
        label: '$label meal logs: $value',
        excludeSemantics: true,
        child: Material(
          color: on ? MealPlansTheme.forestGreen : MealPlansTheme.cardWhite,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: on
                  ? MealPlansTheme.forestGreen
                  : MealPlansTheme.sageBorder,
            ),
          ),
          child: InkWell(
            key: ValueKey('logs_counter_$filter'),
            borderRadius: BorderRadius.circular(14),
            onTap: () => setState(() => _logStatusFilter = filter),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 8),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        icon,
                        size: 15,
                        color: on ? Colors.white : MealPlansTheme.mutedText,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: on ? Colors.white : MealPlansTheme.mutedText,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '$value',
                    style: TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                      color: on ? Colors.white : MealPlansTheme.darkText,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _logDateField() {
    final d = _logDateFilter;
    return Material(
      color: d == null ? MealPlansTheme.cardWhite : MealPlansTheme.paleSage,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: d == null
              ? MealPlansTheme.sageBorder
              : MealPlansTheme.forestGreen,
        ),
      ),
      child: InkWell(
        key: const ValueKey('logs_date_field'),
        borderRadius: BorderRadius.circular(12),
        onTap: () async {
          final picked = await showDatePicker(
            context: context,
            initialDate: d ?? DateTime.now(),
            firstDate: DateTime(2020),
            lastDate: DateTime.now().add(const Duration(days: 365)),
            helpText: 'Show logs for',
            builder: (ctx, child) => Theme(
              data: Theme.of(ctx).copyWith(
                colorScheme: Theme.of(ctx).colorScheme.copyWith(
                  primary: MealPlansTheme.forestGreen,
                  onPrimary: Colors.white,
                  surface: MealPlansTheme.warmOffWhite,
                  onSurface: MealPlansTheme.darkText,
                ),
                datePickerTheme: const DatePickerThemeData(
                  backgroundColor: MealPlansTheme.warmOffWhite,
                  headerBackgroundColor: MealPlansTheme.forestGreen,
                  headerForegroundColor: Colors.white,
                ),
              ),
              child: child!,
            ),
          );
          if (picked != null && mounted)
            setState(() => _logDateFilter = picked);
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 46),
          child: Padding(
            padding: const EdgeInsets.only(left: 10),
            child: Row(
              children: [
                const Icon(
                  Icons.calendar_today_rounded,
                  size: 16,
                  color: MealPlansTheme.forestGreen,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    d == null ? 'Any date' : DateFormat('d MMM yyyy').format(d),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: d == null
                          ? MealPlansTheme.mutedText
                          : MealPlansTheme.darkText,
                    ),
                  ),
                ),
                if (d != null)
                  IconButton(
                    key: const ValueKey('logs_date_clear'),
                    tooltip: 'Clear date',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: MealPlansTheme.forestGreen,
                    ),
                    onPressed: () => setState(() => _logDateFilter = null),
                  )
                else
                  const SizedBox(width: 10),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _mealLogCard(Map<String, dynamic> log) {
    final isOther = isOtherMealLog(log);
    final memberName =
        (log['memberDisplayName'] ?? log['memberName'] ?? 'Member').toString();
    final mealName = (log['name'] ?? log['alternativeFoodName'] ?? 'Meal')
        .toString();
    final planName = (log['mealPlanName'] ?? 'No plan').toString();
    final mealType = humanizeMealPlanGoal(log['mealType'] ?? 'Meal');
    final cal = formatNutritionNum(parseMealNum(log['calories']));

    return InkWell(
      onTap: () => _openLogBottomSheet(log),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: MealPlansTheme.cardDecoration(radius: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    memberName,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: MealPlansTheme.darkText,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: isOther
                        ? MealPlansTheme.otherBg
                        : MealPlansTheme.plannedBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    isOther ? 'Other' : 'Planned',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: isOther
                          ? MealPlansTheme.otherFg
                          : MealPlansTheme.plannedFg,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              mealName,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: MealPlansTheme.darkText,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              planName,
              style: const TextStyle(
                fontSize: 12,
                color: MealPlansTheme.mutedText,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: MealPlansTheme.badgeSage,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          mealType,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: MealPlansTheme.darkText,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: MealPlansTheme.kcalBg,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '$cal kcal',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: MealPlansTheme.kcalFg,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'View',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: MealPlansTheme.forestGreen,
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 16,
                      color: MealPlansTheme.forestGreen,
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _openLogBottomSheet(Map<String, dynamic> log) {
    final isOther = isOtherMealLog(log);
    final memberName =
        (log['memberDisplayName'] ?? log['memberName'] ?? 'Member').toString();
    final mealName = (log['name'] ?? log['alternativeFoodName'] ?? 'Meal')
        .toString();
    final planName = (log['mealPlanName'] ?? 'No plan').toString();
    final mealType = humanizeMealPlanGoal(log['mealType'] ?? 'Meal');
    final cal = formatNutritionNum(parseMealNum(log['calories']));
    final dt = parseLogDateTime(log);
    final loggedOn = dt != null
        ? DateFormat('d MMM yyyy').format(dt)
        : 'Unknown Date';
    final altName = (log['alternativeFoodName'] ?? '').toString().trim();
    final refLink = (log['referenceLink'] ?? '').toString().trim();
    final notes = (log['notes'] ?? log['comment'] ?? '').toString().trim();
    final photoUrl = resolveAttachmentUrl(
      log['alternativeFoodPhotoUrl'] ??
          log['photoUrl'] ??
          log['imageUrl'] ??
          log['photo'],
    );

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: MealPlansTheme.cardWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * 0.85,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 10),
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: MealPlansTheme.sageBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              mealName,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: MealPlansTheme.darkText,
                              ),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ],
                      ),
                      Text(
                        planName,
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: MealPlansTheme.mutedText,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: isOther
                                  ? MealPlansTheme.otherBg
                                  : MealPlansTheme.plannedBg,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Text(
                              isOther ? 'Other meal' : 'Planned meal',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: isOther
                                    ? MealPlansTheme.otherFg
                                    : MealPlansTheme.plannedFg,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: MealPlansTheme.cardWhite,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: MealPlansTheme.sageBorder,
                              ),
                            ),
                            child: Text(
                              mealType,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: MealPlansTheme.darkText,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      const Divider(color: MealPlansTheme.sageBorder),
                      _detailKvRow('Member', memberName),
                      const Divider(color: MealPlansTheme.sageBorder),
                      _detailKvRow('Logged on', loggedOn),
                      const Divider(color: MealPlansTheme.sageBorder),
                      _detailKvRow('Calories', '$cal kcal'),
                      if (altName.isNotEmpty) ...[
                        const Divider(color: MealPlansTheme.sageBorder),
                        _detailKvRow('Alternative', altName),
                      ],
                      if (notes.isNotEmpty) ...[
                        const Divider(color: MealPlansTheme.sageBorder),
                        _detailKvRow('Notes', notes),
                      ],
                      if (refLink.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: () async {
                            final uri = Uri.tryParse(refLink);
                            if (uri != null) {
                              await launchUrl(
                                uri,
                                mode: LaunchMode.externalApplication,
                              );
                            }
                          },
                          icon: const Icon(Icons.open_in_new_rounded, size: 16),
                          label: const Text('Open Guide'),
                        ),
                      ],
                      if (photoUrl != null) ...[
                        const SizedBox(height: 12),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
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
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: MealPlansTheme.forestGreen,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Done',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _detailKvRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              color: MealPlansTheme.mutedText,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: MealPlansTheme.darkText,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // TAB 4: FOOD LIBRARY
  // ============================================================

  int _foodGridColumnCount(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width - 32;
    return w >= 900 ? 3 : (w >= 300 ? 2 : 1);
  }

  Widget _buildFoodsTab() {
    if (_loadingFoods) {
      return const Center(
        child: CircularProgressIndicator(color: MealPlansTheme.forestGreen),
      );
    }

    final q = _foodSearch.trim().toLowerCase();
    final foods = _foodLibrary
        .whereType<Map>()
        .map((f) => Map<String, dynamic>.from(f))
        .where((f) {
          if (q.isEmpty) return true;
          return [
            f['name'],
            f['category'],
            f['servingSize'],
          ].any((v) => (v ?? '').toString().toLowerCase().contains(q));
        })
        .toList();

    final cols = _foodsGridView ? _foodGridColumnCount(context) : 1;
    final rowCount = foods.isEmpty
        ? 1
        : (_foodsGridView ? (foods.length / cols).ceil() : foods.length);

    return RefreshIndicator(
      color: MealPlansTheme.forestGreen,
      onRefresh: _fetchFoods,
      child: ListView.builder(
        key: const PageStorageKey('meal_plans_food_library_list'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          16,
          4,
          16,
          widget.bottomNavigationBar != null ? 40 : 28,
        ),
        itemCount: 1 + rowCount,
        itemBuilder: (context, index) {
          if (index == 0) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _sectionHeader(
                  title: 'Food Library',
                  count: q.isEmpty
                      ? '${_foodLibrary.length} food${_foodLibrary.length == 1 ? '' : 's'}'
                      : '${foods.length} of ${_foodLibrary.length} foods',
                  actionLabel: 'Create Custom Food',
                  actionKey: const ValueKey('foods_create_button'),
                  onAction: () => _openFoodForm(),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _searchField(
                        key: const ValueKey('foods_search_field'),
                        controller: _foodSearchCtrl,
                        hint: 'Search foods or categories',
                        onChanged: (v) => setState(() => _foodSearch = v),
                      ),
                    ),
                    const SizedBox(width: 8),
                    MealViewToggle(
                      key: const ValueKey('foods_view_toggle'),
                      isGrid: _foodsGridView,
                      onChanged: (grid) =>
                          setState(() => _foodsGridView = grid),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
            );
          }

          if (foods.isEmpty) {
            return _emptyCard(
              q.isEmpty ? Icons.fastfood_outlined : Icons.search_off_rounded,
              q.isEmpty
                  ? 'No foods in the library yet'
                  : 'No foods match "${_foodSearch.trim()}"',
              onClear: q.isEmpty
                  ? null
                  : () => _clearSearch(_foodSearchCtrl, () => _foodSearch = ''),
            );
          }

          final dataIndex = index - 1;
          if (!_foodsGridView) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _foodListRow(foods[dataIndex]),
            );
          }

          final start = dataIndex * cols;
          const gap = 10.0;
          return Padding(
            key: ValueKey('grid_row_$start'),
            padding: const EdgeInsets.only(bottom: gap),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var c = 0; c < cols; c++) ...[
                    if (c > 0) const SizedBox(width: gap),
                    Expanded(
                      child: start + c < foods.length
                          ? _foodGridCard(foods[start + c])
                          : const SizedBox(),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  ({
    String name,
    String category,
    String serving,
    String cal,
    String pro,
    String carbs,
    String fats,
    String fibre,
    String? imageUrl,
  })
  _foodInfo(Map<String, dynamic> food) {
    final macros = food['macros'] is Map ? food['macros'] as Map : const {};
    final serving = resolveInitialFoodServing(food);
    final rawServing = (food['servingSize'] ?? '').toString().trim();
    final servingText = rawServing.isNotEmpty
        ? rawServing
        : formatFoodQuantity(serving.quantity, serving.unit);
    final rawCat = (food['category'] ?? '').toString().trim();
    return (
      name: (food['name'] ?? 'Food').toString().trim().isEmpty
          ? 'Food'
          : (food['name'] ?? 'Food').toString().trim(),
      category: rawCat.isEmpty ? 'General' : rawCat,
      serving: servingText.isEmpty ? '1 serving' : servingText,
      cal: formatNutritionNum(
        parseMealNum(food['calories'] ?? macros['calories']),
      ),
      pro: formatNutritionNum(
        parseMealNum(macros['protein'] ?? food['protein']),
      ),
      carbs: formatNutritionNum(parseMealNum(macros['carbs'] ?? food['carbs'])),
      fats: formatNutritionNum(
        parseMealNum(
          macros['fats'] ?? macros['fat'] ?? food['fats'] ?? food['fat'],
        ),
      ),
      fibre: formatNutritionNum(
        parseMealNum(
          macros['fiber'] ?? macros['fibre'] ?? food['fiber'] ?? food['fibre'],
        ),
      ),
      imageUrl: resolveAttachmentUrl(
        food['imageUrl'] ?? food['photoUrl'] ?? food['image'] ?? food['photo'],
      ),
    );
  }

  IconData _foodCategoryIcon(String category) {
    final c = category.toLowerCase();
    if (c.contains('beverage') || c.contains('drink') || c.contains('juice')) {
      return Icons.local_cafe_outlined;
    }
    if (c.contains('dessert') || c.contains('sweet')) {
      return Icons.cake_outlined;
    }
    if (c.contains('nut') ||
        c.contains('seed') ||
        c.contains('fruit') ||
        c.contains('veg')) {
      return Icons.eco_outlined;
    }
    if (c.contains('breakfast')) {
      return Icons.egg_alt_outlined;
    }
    return Icons.restaurant_rounded;
  }

  Widget _foodAvatar(String? imageUrl, String category, {double size = 48}) {
    final fallback = Icon(
      _foodCategoryIcon(category),
      color: MealPlansTheme.forestGreen,
      size: size * 0.48,
    );
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: MealPlansTheme.paleSage,
        shape: BoxShape.circle,
        border: Border.all(color: MealPlansTheme.sageBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: imageUrl != null
          ? Image.network(
              imageUrl,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => Center(child: fallback),
            )
          : Center(child: fallback),
    );
  }

  Widget _foodCategoryPill(String category) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: MealPlansTheme.proteinBg,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Text(
      category,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: MealPlansTheme.proteinFg,
      ),
    ),
  );

  Widget _foodEditButton(Map<String, dynamic> food, String name) => IconButton(
    key: ValueKey('food_edit_${food['_id'] ?? food['id'] ?? name}'),
    tooltip: 'Edit $name',
    visualDensity: VisualDensity.compact,
    constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
    padding: const EdgeInsets.all(6),
    onPressed: () => _openFoodForm(food: food),
    icon: const Icon(
      Icons.edit_outlined,
      size: 19,
      color: MealPlansTheme.forestGreen,
    ),
  );

  Widget _macroChip(
    String label,
    String value,
    Color bg,
    Color fg, {
    bool compact = false,
  }) => Container(
    padding: EdgeInsets.symmetric(
      horizontal: compact ? 6 : 8,
      vertical: compact ? 3 : 4,
    ),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      '$label $value${compact ? 'g' : 'g'}',
      maxLines: 1,
      style: TextStyle(
        fontSize: compact ? 10.5 : 11.5,
        fontWeight: FontWeight.w700,
        color: fg,
      ),
    ),
  );

  Widget _foodGridCard(Map<String, dynamic> food) {
    final f = _foodInfo(food);
    return Container(
      key: ValueKey('food_grid_${food['_id'] ?? food['id'] ?? f.name}'),
      padding: const EdgeInsets.fromLTRB(10, 8, 8, 10),
      decoration: MealPlansTheme.cardDecoration(radius: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            alignment: Alignment.center,
            children: [
              Align(
                alignment: Alignment.center,
                child: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: _foodAvatar(f.imageUrl, f.category, size: 46),
                ),
              ),
              Positioned(
                top: -4,
                right: -4,
                child: _foodEditButton(food, f.name),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      f.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: MealPlansTheme.darkText,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 4),
                    _foodCategoryPill(f.category),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                decoration: BoxDecoration(
                  color: MealPlansTheme.kcalBg,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  '${f.cal} kcal',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: MealPlansTheme.kcalFg,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Serving: ${f.serving}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11,
              color: MealPlansTheme.mutedText,
            ),
          ),
          const Spacer(),
          const SizedBox(height: 8),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              _macroChip(
                'P:',
                f.pro,
                MealPlansTheme.proteinBg,
                MealPlansTheme.proteinFg,
                compact: true,
              ),
              _macroChip(
                'C:',
                f.carbs,
                MealPlansTheme.carbsBg,
                MealPlansTheme.carbsFg,
                compact: true,
              ),
              _macroChip(
                'F:',
                f.fats,
                MealPlansTheme.fatBg,
                MealPlansTheme.fatFg,
                compact: true,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _foodListRow(Map<String, dynamic> food) {
    final f = _foodInfo(food);
    return Container(
      key: ValueKey('food_row_${food['_id'] ?? food['id'] ?? f.name}'),
      padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
      decoration: MealPlansTheme.cardDecoration(radius: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _foodAvatar(f.imageUrl, f.category, size: 48),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      f.name,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: MealPlansTheme.darkText,
                      ),
                    ),
                    _foodCategoryPill(f.category),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Serving: ${f.serving}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: MealPlansTheme.mutedText,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _macroChip(
                      'Protein:',
                      f.pro,
                      MealPlansTheme.proteinBg,
                      MealPlansTheme.proteinFg,
                    ),
                    _macroChip(
                      'Carbs:',
                      f.carbs,
                      MealPlansTheme.carbsBg,
                      MealPlansTheme.carbsFg,
                    ),
                    _macroChip(
                      'Fat:',
                      f.fats,
                      MealPlansTheme.fatBg,
                      MealPlansTheme.fatFg,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _foodEditButton(food, f.name),
              const SizedBox(height: 4),
              Container(
                constraints: const BoxConstraints(minWidth: 54),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: MealPlansTheme.kcalBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        f.cal,
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: MealPlansTheme.kcalFg,
                        ),
                      ),
                    ),
                    const Text(
                      'kcal',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: MealPlansTheme.kcalFg,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _emptyCard(IconData icon, String message, {VoidCallback? onClear}) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 20),
      decoration: MealPlansTheme.cardDecoration(),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: const BoxDecoration(
              color: MealPlansTheme.paleSage,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 30, color: MealPlansTheme.forestGreen),
          ),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: MealPlansTheme.darkText,
            ),
          ),
          if (onClear != null) ...[
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: onClear,
              style: OutlinedButton.styleFrom(
                foregroundColor: MealPlansTheme.forestGreen,
                side: const BorderSide(color: MealPlansTheme.sageBorder),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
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
}
