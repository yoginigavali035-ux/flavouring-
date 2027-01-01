import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/services/org_features_service.dart';
import 'package:nutraite/core/extensions/string_extension.dart';
import 'package:nutraite/core/providers/auth_provider.dart';
import 'package:provider/provider.dart';

/// My Plans tab — shows active assigned meal plan cards.
/// Meal Check is now a separate top-level tab (MealCheckTab).
class MealPlansTab extends StatefulWidget {
  const MealPlansTab({Key? key}) : super(key: key);
  @override
  State<MealPlansTab> createState() => _MealPlansTabState();
}

class _MealPlansTabState extends State<MealPlansTab> {
  bool? _featureEnabled;
  bool _isLoading = true;
  List<dynamic> _plans = [];
  static const _teal = Color(BrandHex.staff);

  @override
  void initState() {
    super.initState();
    _checkFeature();
  }

  Future<void> _checkFeature() async {
    await OrgFeaturesService.getMemberAccess();
    // Keep individually assigned meal plans accessible regardless of Default Meal Plans templates setting.
    if (mounted) setState(() => _featureEnabled = true);
    _fetch();
  }

  Future<void> _fetch() async {
    setState(() => _isLoading = true);
    try {
      final r = await ApiService.get('/api/nutra/member/active-meal-plans');
      if (r.data['success'] == true) {
        final raw = r.data['data'];
        setState(() => _plans = raw is List ? raw : (raw != null ? [raw] : []));
      }
    } catch (_) {} finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    if (_featureEnabled == null) return const Center(child: CircularProgressIndicator(color: _teal));
    if (_featureEnabled == false) {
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
              const Text('Meal Plans Disabled', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFF1e293b))),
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
    if (_isLoading) return const Center(child: CircularProgressIndicator(color: _teal));
    if (_plans.isEmpty) {
      return const Center(child: Padding(
        padding: EdgeInsets.all(40),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.set_meal_outlined, size: 48, color: Color(0xFFcbd5e1)),
          SizedBox(height: 12),
          Text('No active meal plans assigned yet.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFF94a3b8), fontWeight: FontWeight.w600)),
        ]),
      ));
    }
    return RefreshIndicator(
      onRefresh: _fetch,
      color: _teal,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _plans.length,
        itemBuilder: (_, i) => _PlanCard(plan: _plans[i]),
      ),
    );
  }
}

// ── Plan card ─────────────────────────────────────────────────────────────────
class _PlanCard extends StatelessWidget {
  final dynamic plan;
  const _PlanCard({required this.plan});
  static const _teal = Color(BrandHex.staff);

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: const Border(left: BorderSide(color: _teal, width: 4)),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: _teal.withOpacity(0.08), borderRadius: BorderRadius.circular(10)),
            child: const Icon(Icons.restaurant_outlined, color: _teal, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(plan['name'] ?? 'Meal Plan',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: Color(BrandHex.staffDark)))),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(color: _teal.withOpacity(0.08), borderRadius: BorderRadius.circular(20)),
            child: Text((plan['status'] ?? 'Active').toString().toUpperCase(),
                style: const TextStyle(fontSize: 9, color: _teal, fontWeight: FontWeight.w800)),
          ),
        ]),
        if (plan['description'] != null) ...[
          const SizedBox(height: 8),
          Text(plan['description'],
              style: const TextStyle(fontSize: 12, color: Color(0xFF64748b)),
              maxLines: 2, overflow: TextOverflow.ellipsis),
        ],
        const SizedBox(height: 12),
        Row(children: [
          _MacroBox('${plan['targetCalories'] ?? 0}', 'kcal', Colors.orange),
          const SizedBox(width: 6),
          _MacroBox('${plan['targetProtein'] ?? 0}g', 'Protein', Colors.red),
          const SizedBox(width: 6),
          _MacroBox('${plan['targetCarbs'] ?? 0}g', 'Carbs', Colors.blue),
          const SizedBox(width: 6),
          _MacroBox('${plan['targetFats'] ?? 0}g', 'Fat', Colors.amber),
        ]),
        if (plan['goal'] != null) ...[
          const SizedBox(height: 8),
          Text('Goal: ${plan['goal'].toString().replaceAll('_', ' ')}',
              style: const TextStyle(fontSize: 11, color: Color(0xFF94a3b8), fontWeight: FontWeight.w600)),
        ],
        if ((plan['meals'] as List?)?.isNotEmpty == true) ...[
          const SizedBox(height: 14),
          const Divider(color: Color(0xFFF1F5F9)),
          const SizedBox(height: 6),
          const Text('MEALS', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800,
              color: Color(0xFF94a3b8), letterSpacing: 0.8)),
          const SizedBox(height: 8),
          ...(plan['meals'] as List).take(4).map<Widget>((m) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(children: [
              const Icon(Icons.circle, size: 5, color: _teal),
              const SizedBox(width: 8),
              Expanded(child: Text(m['mealType'] ?? '-',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF334155)))),
              if (m['time'] != null)
                Text(m['time'], style: const TextStyle(fontSize: 10, color: Color(0xFF94a3b8))),
            ]),
          )),
        ],
      ]),
    );
  }
}

class _MacroBox extends StatelessWidget {
  final String value, label;
  final Color color;
  const _MacroBox(this.value, this.label, this.color);
  @override
  Widget build(BuildContext context) => Expanded(child: Container(
    padding: const EdgeInsets.symmetric(vertical: 8),
    decoration: BoxDecoration(color: color.withOpacity(0.08), borderRadius: BorderRadius.circular(10)),
    child: Column(children: [
      Text(value, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: color)),
      Text(label, style: const TextStyle(fontSize: 8, color: Color(0xFF94a3b8), fontWeight: FontWeight.w600)),
    ]),
  ));
}
