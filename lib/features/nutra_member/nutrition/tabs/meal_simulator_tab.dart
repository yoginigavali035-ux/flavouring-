import 'package:flutter/material.dart';
import 'package:nutraite/core/brand/brand.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/constants/api_constants.dart';

class MealSimulatorTab extends StatefulWidget {
  const MealSimulatorTab({Key? key}) : super(key: key);
  @override
  State<MealSimulatorTab> createState() => _MealSimulatorTabState();
}

class _MealSimulatorTabState extends State<MealSimulatorTab> {
  final _calCtrl     = TextEditingController();
  final _proteinCtrl = TextEditingController();
  final _carbsCtrl   = TextEditingController();
  final _fatCtrl     = TextEditingController();

  // Targets fetched from API (defaults from web)
  int _targetCal     = 2500;
  int _targetProtein = 150;
  int _targetCarbs   = 250;
  int _targetFat     = 70;

  // Current consumed today (fetched from meals API)
  int _curCal     = 0;
  int _curProtein = 0;
  int _curCarbs   = 0;
  int _curFat     = 0;

  bool _loading = true;

  static const _teal   = Color(BrandHex.staff);
  static const _purple = Color(0xFF7c3aed);

  @override
  void initState() {
    super.initState();
    _calCtrl.addListener(_rebuild);
    _proteinCtrl.addListener(_rebuild);
    _carbsCtrl.addListener(_rebuild);
    _fatCtrl.addListener(_rebuild);
    _fetchData();
  }

  void _rebuild() => setState(() {});

  @override
  void dispose() {
    _calCtrl.dispose(); _proteinCtrl.dispose();
    _carbsCtrl.dispose(); _fatCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchData() async {
    try {
      final results = await Future.wait([
        ApiService.get(ApiConstants.nutraMemberMealLog).catchError((_) => null),
        ApiService.get(ApiConstants.nutraMemberNutritionGoals).catchError((_) => null),
      ]);

      // Sum today's logged meals for current intake
      if (results[0]?.data?['success'] == true) {
        final meals = results[0]!.data['data'] as List? ?? [];
        _curCal     = meals.fold(0, (s, m) => s + (int.tryParse(m['calories']?.toString() ?? '0') ?? 0));
        _curProtein = meals.fold(0, (s, m) => s + (int.tryParse(m['protein']?.toString()  ?? '0') ?? 0));
        _curCarbs   = meals.fold(0, (s, m) => s + (int.tryParse(m['carbs']?.toString()    ?? '0') ?? 0));
        _curFat     = meals.fold(0, (s, m) => s + (int.tryParse(m['fat']?.toString()       ?? '0') ?? 0));
      }

      // Nutrition goals
      if (results[1]?.data?['success'] == true) {
        final g = results[1]!.data['data'];
        if (g != null) {
          _targetCal     = int.tryParse(g['calories']?.toString()  ?? '') ?? _targetCal;
          _targetProtein = int.tryParse(g['protein']?.toString()   ?? '') ?? _targetProtein;
          _targetCarbs   = int.tryParse(g['carbs']?.toString()     ?? '') ?? _targetCarbs;
          _targetFat     = int.tryParse(g['fat']?.toString()        ?? '') ?? _targetFat;
        }
      }
    } catch (_) {} finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  int get _simCal     => _curCal     + (int.tryParse(_calCtrl.text)     ?? 0);
  int get _simProtein => _curProtein + (int.tryParse(_proteinCtrl.text) ?? 0);
  int get _simCarbs   => _curCarbs   + (int.tryParse(_carbsCtrl.text)   ?? 0);
  int get _simFat     => _curFat     + (int.tryParse(_fatCtrl.text)     ?? 0);

  double _pct(int val, int max) => (val / (max == 0 ? 1 : max)).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator(color: _teal));
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // Info banner
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [_purple.withOpacity(0.08), _purple.withOpacity(0.04)]),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _purple.withOpacity(0.2)),
          ),
          child: Row(children: [
            Icon(Icons.info_outline_rounded, color: _purple, size: 20),
            const SizedBox(width: 10),
            const Expanded(child: Text(
              'Enter a meal you\'re considering to see how it affects your daily goals before you eat it.',
              style: TextStyle(fontSize: 12, color: Color(0xFF4c1d95), fontWeight: FontWeight.w600, height: 1.4),
            )),
          ]),
        ),
        const SizedBox(height: 20),

        // Input section
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFe2e8f0)),
            boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 10, offset: const Offset(0, 4))],
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(Icons.science_outlined, color: _purple, size: 20),
              const SizedBox(width: 8),
              const Text('Hypothetical Meal', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: Color(BrandHex.staffDark))),
            ]),
            const SizedBox(height: 16),
            TextField(
              controller: _calCtrl,
              keyboardType: TextInputType.number,
              style: const TextStyle(fontWeight: FontWeight.w700, color: Colors.orange, fontSize: 15),
              decoration: InputDecoration(
                hintText: 'Estimated Calories (kcal)',
                hintStyle: const TextStyle(color: Colors.orange, fontSize: 13),
                filled: true, fillColor: Colors.orange.withOpacity(0.06),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                contentPadding: const EdgeInsets.all(14),
              ),
            ),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: _SimField(_proteinCtrl, 'Protein (g)', Colors.red)),
              const SizedBox(width: 8),
              Expanded(child: _SimField(_carbsCtrl, 'Carbs (g)', Colors.blue)),
              const SizedBox(width: 8),
              Expanded(child: _SimField(_fatCtrl, 'Fat (g)', Colors.amber)),
            ]),
          ]),
        ),
        const SizedBox(height: 20),

        // Projection section
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFe2e8f0)),
            boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 10, offset: const Offset(0, 4))],
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Daily Nutrition Projection',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: Color(BrandHex.staffDark))),
            const SizedBox(height: 18),
            _ProjectionBar(
              label: 'Calories',
              current: _curCal, simAdded: _simCal - _curCal,
              target: _targetCal, unit: 'kcal',
              currentColor: const Color(0xFF94a3b8),
              addedColor: Colors.orange,
            ),
            const SizedBox(height: 14),
            _ProjectionBar(
              label: 'Protein',
              current: _curProtein, simAdded: _simProtein - _curProtein,
              target: _targetProtein, unit: 'g',
              currentColor: const Color(0xFF94a3b8),
              addedColor: Colors.red,
            ),
            const SizedBox(height: 14),
            _ProjectionBar(
              label: 'Carbs',
              current: _curCarbs, simAdded: _simCarbs - _curCarbs,
              target: _targetCarbs, unit: 'g',
              currentColor: const Color(0xFF94a3b8),
              addedColor: Colors.blue,
            ),
            const SizedBox(height: 14),
            _ProjectionBar(
              label: 'Fat',
              current: _curFat, simAdded: _simFat - _curFat,
              target: _targetFat, unit: 'g',
              currentColor: const Color(0xFF94a3b8),
              addedColor: Colors.amber,
            ),
          ]),
        ),
        const SizedBox(height: 16),

        // Reset button
        SizedBox(
          width: double.infinity,
          height: 48,
          child: OutlinedButton.icon(
            onPressed: () {
              _calCtrl.clear(); _proteinCtrl.clear();
              _carbsCtrl.clear(); _fatCtrl.clear();
            },
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Reset Simulation', style: TextStyle(fontWeight: FontWeight.w700)),
            style: OutlinedButton.styleFrom(
              foregroundColor: _purple,
              side: BorderSide(color: _purple.withOpacity(0.4)),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ),
      ]),
    );
  }
}

class _SimField extends StatelessWidget {
  final TextEditingController ctrl;
  final String hint;
  final Color color;
  const _SimField(this.ctrl, this.hint, this.color);

  @override
  Widget build(BuildContext context) => TextField(
    controller: ctrl,
    keyboardType: TextInputType.number,
    style: TextStyle(fontWeight: FontWeight.w700, color: color, fontSize: 13),
    decoration: InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: color.withOpacity(0.5), fontSize: 11),
      filled: true, fillColor: color.withOpacity(0.06),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
      contentPadding: const EdgeInsets.all(10),
    ),
  );
}

class _ProjectionBar extends StatelessWidget {
  final String label, unit;
  final int current, simAdded, target;
  final Color currentColor, addedColor;

  const _ProjectionBar({
    required this.label, required this.unit,
    required this.current, required this.simAdded, required this.target,
    required this.currentColor, required this.addedColor,
  });

  double _pct(int val) => (val / (target == 0 ? 1 : target)).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final projected = current + simAdded;
    final over = projected > target;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF64748b))),
        Text('$projected / $target $unit',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700,
                color: over ? Colors.red : const Color(BrandHex.staffDark))),
      ]),
      const SizedBox(height: 6),
      ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          height: 12,
          child: Stack(children: [
            // Background
            Container(color: const Color(0xFFf1f5f9)),
            // Current bar
            FractionallySizedBox(
              widthFactor: _pct(current),
              child: Container(color: currentColor),
            ),
            // Simulated added bar
            if (simAdded > 0)
              FractionallySizedBox(
                widthFactor: _pct(current) + _pct(simAdded).clamp(0.0, 1.0 - _pct(current)),
                alignment: Alignment.centerLeft,
                child: Row(children: [
                  Flexible(flex: current, fit: FlexFit.tight, child: Container(color: currentColor)),
                  Flexible(flex: simAdded.clamp(1, 9999), fit: FlexFit.tight, child: Container(color: addedColor)),
                ]),
              ),
          ]),
        ),
      ),
    ]);
  }
}
