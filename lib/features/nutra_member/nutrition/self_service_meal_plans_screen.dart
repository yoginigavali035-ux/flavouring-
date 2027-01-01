import 'package:flutter/material.dart';
import '../../../core/constants/api_constants.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/org_features_service.dart';
import '../member_bottom_nav.dart';
import 'nutrition_theme.dart';

typedef SelfServiceStatusFetcher = Future<Map<String, dynamic>?> Function();
typedef SelfServicePlansFetcher = Future<List<dynamic>> Function();
typedef SelfServicePlanCreator = Future<Map<String, dynamic>?> Function(
  Map<String, dynamic> payload,
);
typedef SelfServicePlanCopier = Future<void> Function(String planId);
typedef SelfServicePlanDeleter = Future<void> Function(String planId);

/// Member Self-Service Meal Plans screen allowing members to browse
/// organization meal plan templates and create/manage their own plans when
/// permitted by Organization Access settings.
class SelfServiceMealPlansScreen extends StatefulWidget {
  final String metricsDisplayOverride;
  final SelfServiceStatusFetcher? onFetchStatus;
  final SelfServicePlansFetcher? onFetchCatalogue;
  final SelfServicePlansFetcher? onFetchMyPlans;
  final SelfServicePlanCreator? onCreatePlan;
  final SelfServicePlanCopier? onCopyPlan;
  final SelfServicePlanDeleter? onDeletePlan;

  const SelfServiceMealPlansScreen({
    super.key,
    this.metricsDisplayOverride = '',
    this.onFetchStatus,
    this.onFetchCatalogue,
    this.onFetchMyPlans,
    this.onCreatePlan,
    this.onCopyPlan,
    this.onDeletePlan,
  });

  @override
  State<SelfServiceMealPlansScreen> createState() =>
      _SelfServiceMealPlansScreenState();
}

class _SelfServiceMealPlansScreenState
    extends State<SelfServiceMealPlansScreen> {
  bool _isLoading = true;
  int _activeTab = 0; // 0 = Catalogue, 1 = My Plans
  Map<String, dynamic> _access = const <String, dynamic>{};
  String _metricsDisplay = 'both';
  List<dynamic> _catalogue = [];
  List<dynamic> _myPlans = [];
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  bool get _canViewOrgPlans =>
      _access['enabled'] == true &&
      (_access['canViewOrgPlans'] == true ||
          _access['enquiryViewOrgPlans'] == true ||
          !_access.containsKey('canViewOrgPlans'));

  bool get _canCreatePlans =>
      _access['enabled'] == true &&
      (_access['canCreatePlans'] == true ||
          _access['memberCreatePlans'] == true);

  bool get _isLocked => _access['locked'] == true;

  Future<void> _loadAll() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      String resolvedMetrics = widget.metricsDisplayOverride.trim().isNotEmpty
          ? OrgFeaturesService.normalizeMetricsDisplay(
              widget.metricsDisplayOverride,
            )
          : 'both';
      if (widget.metricsDisplayOverride.trim().isEmpty) {
        final orgAccess = await OrgFeaturesService.getMemberAccess();
        resolvedMetrics = orgAccess.mealPlanMetricsDisplay;
      }

      Map<String, dynamic> statusMap = <String, dynamic>{};
      if (widget.onFetchStatus != null) {
        statusMap = (await widget.onFetchStatus!()) ?? <String, dynamic>{};
      } else {
        final res = await ApiService.get(ApiConstants.nutraSelfServiceStatus);
        if (res.data is Map && res.data['data'] is Map) {
          statusMap = Map<String, dynamic>.from(res.data['data'] as Map);
        }
      }

      final enabled = statusMap['enabled'] == true;
      final locked = statusMap['locked'] == true;
      final canView = statusMap['canViewOrgPlans'] == true ||
          statusMap['enquiryViewOrgPlans'] == true ||
          (!statusMap.containsKey('canViewOrgPlans') && enabled);

      List<dynamic> catalogue = const [];
      List<dynamic> myPlans = const [];
      if (enabled && !locked) {
        final futures = await Future.wait([
          canView
              ? (widget.onFetchCatalogue != null
                  ? widget.onFetchCatalogue!()
                  : ApiService.get(ApiConstants.nutraSelfServicePlanLibrary)
                      .then((r) => NutritionTheme.extractListResponse(r.data))
                      .catchError((_) => <dynamic>[]))
              : Future<List<dynamic>>.value(const []),
          widget.onFetchMyPlans != null
              ? widget.onFetchMyPlans!()
              : ApiService.get(ApiConstants.nutraSelfServiceMyPlans)
                  .then((r) => NutritionTheme.extractListResponse(r.data))
                  .catchError((_) => <dynamic>[]),
        ]);
        catalogue = futures[0];
        myPlans = futures[1];
      }

      if (!mounted) return;
      setState(() {
        _access = statusMap;
        _metricsDisplay = resolvedMetrics;
        _catalogue = catalogue;
        _myPlans = myPlans;
        if (!canView) _activeTab = 1;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not load self-service meal plans.');
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _copyToMine(dynamic plan) async {
    final id = (plan['_id'] ?? plan['id'] ?? '').toString();
    if (id.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      if (widget.onCopyPlan != null) {
        await widget.onCopyPlan!(id);
      } else {
        await ApiService.post(ApiConstants.nutraSelfServiceCopyPlan(id));
      }
      await _loadAll();
      if (mounted) {
        setState(() => _activeTab = 1);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Plan copied to My Plans'),
            backgroundColor: NutritionTheme.forestGreen,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not copy meal plan.'),
            backgroundColor: NutritionTheme.errorText,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteMyPlan(dynamic plan) async {
    final id = (plan['_id'] ?? plan['id'] ?? '').toString();
    if (id.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      if (widget.onDeletePlan != null) {
        await widget.onDeletePlan!(id);
      } else {
        await ApiService.delete(ApiConstants.nutraSelfServicePlan(id));
      }
      await _loadAll();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not delete plan.'),
            backgroundColor: NutritionTheme.errorText,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openCreateDialog() async {
    final nameCtrl = TextEditingController();
    final calCtrl = TextEditingController(text: '1800');
    final proCtrl = TextEditingController(text: '120');
    bool submitting = false;
    String? err;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          backgroundColor: NutritionTheme.warmWhite,
          title: const Text(
            'Create custom meal plan',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: NutritionTheme.darkGreenText,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Plan name',
                  hintText: 'e.g. High Protein Weekday',
                ),
              ),
              if (_metricsDisplay != 'protein_only') ...[
                const SizedBox(height: 10),
                TextField(
                  controller: calCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Daily Calories (kcal)',
                  ),
                ),
              ],
              if (_metricsDisplay != 'calories_only') ...[
                const SizedBox(height: 10),
                TextField(
                  controller: proCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Daily Protein (g)',
                  ),
                ),
              ],
              if (err != null) ...[
                const SizedBox(height: 8),
                Text(
                  err!,
                  style: const TextStyle(
                    color: NutritionTheme.errorText,
                    fontSize: 12,
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: submitting ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: NutritionTheme.forestGreen,
                foregroundColor: Colors.white,
              ),
              onPressed: submitting
                  ? null
                  : () async {
                      final name = nameCtrl.text.trim();
                      if (name.isEmpty) {
                        setDlgState(() => err = 'Enter a plan name');
                        return;
                      }
                      setDlgState(() {
                        submitting = true;
                        err = null;
                      });
                      try {
                        final payload = <String, dynamic>{
                          'name': name,
                          'targetCalories': int.tryParse(calCtrl.text.trim()) ?? 1800,
                          'targetProtein': int.tryParse(proCtrl.text.trim()) ?? 120,
                        };
                        if (widget.onCreatePlan != null) {
                          await widget.onCreatePlan!(payload);
                        } else {
                          await ApiService.post(
                            ApiConstants.nutraSelfServiceMyPlans,
                            data: payload,
                          );
                        }
                        if (ctx.mounted) Navigator.pop(ctx);
                        await _loadAll();
                        if (mounted) setState(() => _activeTab = 1);
                      } catch (_) {
                        setDlgState(() {
                          submitting = false;
                          err = 'Could not create plan';
                        });
                      }
                    },
              child: const Text('Create Plan'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: NutritionTheme.warmIvory,
      bottomNavigationBar: const MemberBottomNav(activeIndex: 3),
      appBar: AppBar(
        backgroundColor: NutritionTheme.forestGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Self-service meal plans',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 19),
        ),
        actions: [
          if (_canCreatePlans && !_isLocked)
            IconButton(
              tooltip: 'Create Plan',
              icon: const Icon(Icons.add_rounded),
              onPressed: _openCreateDialog,
            ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: NutritionTheme.forestGreen),
      );
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: _loadAll,
                style: ElevatedButton.styleFrom(
                  backgroundColor: NutritionTheme.forestGreen,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }
    if (_access['enabled'] != true || (!_canViewOrgPlans && !_canCreatePlans)) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Self-service meal plans are not available for your organization.',
            textAlign: TextAlign.center,
            style: TextStyle(color: NutritionTheme.mutedText, fontSize: 14),
          ),
        ),
      );
    }
    if (_isLocked) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Your self-service free trial has ended. Contact your clinic to unlock a package.',
            textAlign: TextAlign.center,
            style: TextStyle(color: NutritionTheme.mutedText, fontSize: 14),
          ),
        ),
      );
    }

    final list = _activeTab == 0 ? _catalogue : _myPlans;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: NutritionTheme.tabTrackBg,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                if (_canViewOrgPlans)
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _activeTab = 0),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _activeTab == 0
                              ? NutritionTheme.forestGreen
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          'Catalogue',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: _activeTab == 0
                                ? Colors.white
                                : NutritionTheme.darkGreenText,
                          ),
                        ),
                      ),
                    ),
                  ),
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _activeTab = 1),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _activeTab == 1
                            ? NutritionTheme.forestGreen
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        'My Plans',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: _activeTab == 1
                              ? Colors.white
                              : NutritionTheme.darkGreenText,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: list.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _activeTab == 0
                              ? 'No organization plans in the catalogue yet.'
                              : 'You have not built any plans yet.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: NutritionTheme.mutedText,
                            fontSize: 14,
                          ),
                        ),
                        if (_activeTab == 1 && _canCreatePlans) ...[
                          const SizedBox(height: 12),
                          ElevatedButton(
                            onPressed: _openCreateDialog,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: NutritionTheme.forestGreen,
                              foregroundColor: Colors.white,
                            ),
                            child: const Text('Create Plan'),
                          ),
                        ],
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: list.length,
                  itemBuilder: (_, idx) => _planCard(list[idx]),
                ),
        ),
      ],
    );
  }

  Widget _planCard(dynamic rawPlan) {
    final plan = rawPlan is Map
        ? Map<String, dynamic>.from(rawPlan)
        : <String, dynamic>{};
    final name = (plan['name'] ?? 'Meal Plan').toString();
    final cal = NutritionTheme.toInt(plan['targetCalories']);
    final pro = NutritionTheme.toInt(plan['targetProtein']);
    final showCal = _metricsDisplay != 'protein_only';
    final showPro = _metricsDisplay != 'calories_only';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: NutritionTheme.warmWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: NutritionTheme.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  name,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: NutritionTheme.darkGreenText,
                  ),
                ),
              ),
              if (_activeTab == 0)
                TextButton(
                  onPressed: _busy ? null : () => _copyToMine(plan),
                  child: const Text('Use plan'),
                )
              else
                IconButton(
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    color: NutritionTheme.errorText,
                  ),
                  onPressed: _busy ? null : () => _deleteMyPlan(plan),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (showCal) _metricChip('$cal kcal Target'),
              if (showPro) _metricChip('${pro}g Protein'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _metricChip(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: NutritionTheme.paleSage,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: NutritionTheme.sageBorder),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: NutritionTheme.forestGreen,
        ),
      ),
    );
  }
}
