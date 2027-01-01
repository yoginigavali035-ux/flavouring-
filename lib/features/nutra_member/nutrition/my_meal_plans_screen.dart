import 'package:flutter/material.dart';
import '../../../core/constants/api_constants.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/org_features_service.dart';
import '../member_bottom_nav.dart';
import 'meal_plan_detail_screen.dart';
import 'nutrition_theme.dart';

/// Displays the member's active assigned meal plans with macro targets and daily meals.
class MyMealPlansScreen extends StatefulWidget {
  final List<dynamic>? initialPlans;
  final ActiveMealPlansFetcher? onFetchActivePlans;
  final bool? featureEnabledOverride;
  final String? metricsDisplayOverride;

  const MyMealPlansScreen({
    super.key,
    this.initialPlans,
    this.onFetchActivePlans,
    this.featureEnabledOverride,
    this.metricsDisplayOverride,
  });

  @override
  State<MyMealPlansScreen> createState() => _MyMealPlansScreenState();
}

class _MyMealPlansScreenState extends State<MyMealPlansScreen> {
  bool _isLoading = true;
  bool? _featureEnabled;
  String _metricsDisplay = 'both';
  String? _error;
  List<dynamic> _plans = [];

  @override
  void initState() {
    super.initState();
    if (widget.metricsDisplayOverride != null) {
      _metricsDisplay = OrgFeaturesService.normalizeMetricsDisplay(
        widget.metricsDisplayOverride,
      );
    }
    if (widget.initialPlans != null) {
      _plans = List<dynamic>.from(widget.initialPlans!);
      _featureEnabled = widget.featureEnabledOverride ?? true;
      _isLoading = false;
      if (widget.metricsDisplayOverride == null) {
        OrgFeaturesService.getMemberAccess().then((access) {
          if (mounted) {
            setState(() => _metricsDisplay = access.mealPlanMetricsDisplay);
          }
        });
      }
    } else {
      _loadPlans();
    }
  }

  Future<void> _loadPlans() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final access = await OrgFeaturesService.getMemberAccess();
      // Default Meal Plans only gates the shared template library, NOT a member's
      // individually assigned active meal plans. Only disable if explicitly forced via test override.
      final bool enabled = widget.featureEnabledOverride ?? true;
      if (!mounted) return;
      _featureEnabled = enabled;
      if (widget.metricsDisplayOverride == null) {
        _metricsDisplay = access.mealPlanMetricsDisplay;
      }
      if (!enabled) {
        setState(() => _isLoading = false);
        return;
      }

      if (widget.onFetchActivePlans != null) {
        final list = await widget.onFetchActivePlans!();
        if (mounted) {
          setState(() => _plans = list);
        }
      } else {
        final res = await ApiService.get(ApiConstants.nutraMemberActiveMealPlans);
        if (!mounted) return;
        setState(() => _plans = NutritionTheme.extractListResponse(res.data));
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not load your meal plans.');
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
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
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(),
          tooltip: 'Back',
        ),
        title: const Text(
          'My meal plans',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 20,
          ),
        ),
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
    if (_featureEnabled == false) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: const BoxDecoration(
                  color: NutritionTheme.paleSage,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.lock_outline_rounded,
                  size: 40,
                  color: NutritionTheme.forestGreen,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Meal plans disabled',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: NutritionTheme.darkGreenText,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'This feature is currently disabled by your clinic administrator.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.5,
                  color: NutritionTheme.mutedText,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline_rounded,
                size: 44,
                color: NutritionTheme.errorText,
              ),
              const SizedBox(height: 12),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  color: NutritionTheme.darkGreenText,
                ),
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                onPressed: _loadPlans,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Retry'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: NutritionTheme.forestGreen,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_plans.isEmpty) {
      return RefreshIndicator(
        onRefresh: _loadPlans,
        color: NutritionTheme.forestGreen,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: NutritionTheme.warmWhite,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: NutritionTheme.cardBorder),
              ),
              child: const Column(
                children: [
                  SaladPlateIllustration(size: 64),
                  SizedBox(height: 12),
                  Text(
                    'No active meal plans assigned yet',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: NutritionTheme.darkGreenText,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Your dietitian’s assigned meal plan will appear here once active.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13.5,
                      color: NutritionTheme.mutedText,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadPlans,
      color: NutritionTheme.forestGreen,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _plans.length,
        itemBuilder: (_, idx) => _buildPlanCard(_plans[idx]),
      ),
    );
  }

  Widget _buildPlanCard(dynamic rawPlan) {
    final plan = rawPlan is Map
        ? Map<String, dynamic>.from(rawPlan)
        : <String, dynamic>{};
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
  }
}
