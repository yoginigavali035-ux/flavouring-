import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../member_bottom_nav.dart';
import 'nutrition_theme.dart';

/// Temporary meal simulator showing how an estimated meal adds to the member's
/// logged intake for the selected date against actual daily targets.
class MealSimulatorScreen extends StatefulWidget {
  final DateTime selectedDate;
  final int loggedCalories;
  final int loggedProtein;
  final int loggedCarbs;
  final int loggedFat;
  final int targetCalories;
  final int targetProtein;
  final int targetCarbs;
  final int targetFat;

  const MealSimulatorScreen({
    super.key,
    required this.selectedDate,
    this.loggedCalories = 0,
    this.loggedProtein = 0,
    this.loggedCarbs = 0,
    this.loggedFat = 0,
    this.targetCalories = 2500,
    this.targetProtein = 150,
    this.targetCarbs = 250,
    this.targetFat = 70,
  });

  @override
  State<MealSimulatorScreen> createState() => _MealSimulatorScreenState();
}

class _MealSimulatorScreenState extends State<MealSimulatorScreen> {
  final TextEditingController _calCtrl = TextEditingController();
  final TextEditingController _proteinCtrl = TextEditingController();
  final TextEditingController _carbsCtrl = TextEditingController();
  final TextEditingController _fatCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _calCtrl.addListener(_onFieldChanged);
    _proteinCtrl.addListener(_onFieldChanged);
    _carbsCtrl.addListener(_onFieldChanged);
    _fatCtrl.addListener(_onFieldChanged);
  }

  void _onFieldChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _calCtrl.dispose();
    _proteinCtrl.dispose();
    _carbsCtrl.dispose();
    _fatCtrl.dispose();
    super.dispose();
  }

  int _parseVal(TextEditingController ctrl) {
    final v = int.tryParse(ctrl.text.trim()) ?? 0;
    return v < 0 ? 0 : v;
  }

  int get _estCal => _parseVal(_calCtrl);
  int get _estProtein => _parseVal(_proteinCtrl);
  int get _estCarbs => _parseVal(_carbsCtrl);
  int get _estFat => _parseVal(_fatCtrl);

  int get _projectedCal => widget.loggedCalories + _estCal;
  int get _projectedProtein => widget.loggedProtein + _estProtein;
  int get _projectedCarbs => widget.loggedCarbs + _estCarbs;
  int get _projectedFat => widget.loggedFat + _estFat;

  void _step(TextEditingController ctrl, int delta) {
    final next = (_parseVal(ctrl) + delta).clamp(0, 99999);
    ctrl.text = next == 0 ? '' : next.toString();
  }

  void _resetSimulation() {
    _calCtrl.clear();
    _proteinCtrl.clear();
    _carbsCtrl.clear();
    _fatCtrl.clear();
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
          'Meal simulator',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 20,
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 48),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'See how a meal fits your daily goals (${NutritionTheme.formatShortDate(widget.selectedDate)}).',
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: NutritionTheme.mutedText,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 14),

            // Card 1: Meal estimate
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: NutritionTheme.warmWhite,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: NutritionTheme.cardBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Meal estimate',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: NutritionTheme.darkGreenText,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _EstimateInputBox(
                          label: 'Calories',
                          unit: 'kcal',
                          controller: _calCtrl,
                          onIncrement: () => _step(_calCtrl, 25),
                          onDecrement: () => _step(_calCtrl, -25),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _EstimateInputBox(
                          label: 'Protein',
                          unit: 'g',
                          controller: _proteinCtrl,
                          onIncrement: () => _step(_proteinCtrl, 5),
                          onDecrement: () => _step(_proteinCtrl, -5),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _EstimateInputBox(
                          label: 'Carbs',
                          unit: 'g',
                          controller: _carbsCtrl,
                          onIncrement: () => _step(_carbsCtrl, 5),
                          onDecrement: () => _step(_carbsCtrl, -5),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _EstimateInputBox(
                          label: 'Fat',
                          unit: 'g',
                          controller: _fatCtrl,
                          onIncrement: () => _step(_fatCtrl, 2),
                          onDecrement: () => _step(_fatCtrl, -2),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Card 2: Projected daily totals
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: NutritionTheme.warmWhite,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: NutritionTheme.cardBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Projected daily totals',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: NutritionTheme.darkGreenText,
                    ),
                  ),
                  const SizedBox(height: 16),
                  _ProjectedRow(
                    label: 'Calories',
                    projected: _projectedCal,
                    target: widget.targetCalories,
                    unit: 'kcal',
                    barColor: NutritionTheme.forestGreen,
                  ),
                  const SizedBox(height: 14),
                  _ProjectedRow(
                    label: 'Protein',
                    projected: _projectedProtein,
                    target: widget.targetProtein,
                    unit: 'g',
                    barColor: NutritionTheme.barFill,
                  ),
                  const SizedBox(height: 14),
                  _ProjectedRow(
                    label: 'Carbs',
                    projected: _projectedCarbs,
                    target: widget.targetCarbs,
                    unit: 'g',
                    barColor: NutritionTheme.barFill,
                  ),
                  const SizedBox(height: 14),
                  _ProjectedRow(
                    label: 'Fat',
                    projected: _projectedFat,
                    target: widget.targetFat,
                    unit: 'g',
                    barColor: NutritionTheme.barFill,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Reset simulation button
            SizedBox(
              height: 50,
              child: OutlinedButton.icon(
                onPressed: _resetSimulation,
                icon: const Icon(
                  Icons.refresh_rounded,
                  size: 20,
                  color: NutritionTheme.forestGreen,
                ),
                label: const Text(
                  'Reset simulation',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: NutritionTheme.darkGreenText,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  backgroundColor: NutritionTheme.warmWhite,
                  side: const BorderSide(color: NutritionTheme.sageBorder),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EstimateInputBox extends StatelessWidget {
  final String label;
  final String unit;
  final TextEditingController controller;
  final VoidCallback onIncrement;
  final VoidCallback onDecrement;

  const _EstimateInputBox({
    required this.label,
    required this.unit,
    required this.controller,
    required this.onIncrement,
    required this.onDecrement,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
      decoration: BoxDecoration(
        color: NutritionTheme.warmIvory,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: NutritionTheme.sageBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: NutritionTheme.darkGreenText,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: controller,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: NutritionTheme.darkGreenText,
                  ),
                  decoration: InputDecoration(
                    hintText: '0',
                    hintStyle: const TextStyle(
                      color: NutritionTheme.mutedText,
                      fontWeight: FontWeight.w500,
                    ),
                    suffixText: ' $unit',
                    suffixStyle: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: NutritionTheme.darkGreenText,
                    ),
                    isDense: true,
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 4),
                  ),
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  InkWell(
                    onTap: onIncrement,
                    borderRadius: BorderRadius.circular(6),
                    child: const Padding(
                      padding: EdgeInsets.all(2),
                      child: Icon(
                        Icons.keyboard_arrow_up_rounded,
                        size: 16,
                        color: NutritionTheme.mutedText,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: onDecrement,
                    borderRadius: BorderRadius.circular(6),
                    child: const Padding(
                      padding: EdgeInsets.all(2),
                      child: Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 16,
                        color: NutritionTheme.mutedText,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ProjectedRow extends StatelessWidget {
  final String label;
  final int projected;
  final int target;
  final String unit;
  final Color barColor;

  const _ProjectedRow({
    required this.label,
    required this.projected,
    required this.target,
    required this.unit,
    required this.barColor,
  });

  @override
  Widget build(BuildContext context) {
    final int safeTarget = target > 0 ? target : 1;
    final double ratio = (projected / safeTarget).clamp(0.0, 1.0);
    final bool over = target > 0 && projected > target;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: NutritionTheme.darkGreenText,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${NutritionTheme.formatCount(projected)} / ${NutritionTheme.formatCount(target)} $unit',
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: over
                    ? NutritionTheme.errorText
                    : NutritionTheme.darkGreenText,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: ratio,
            minHeight: 10,
            backgroundColor: NutritionTheme.barTrack,
            color: over ? NutritionTheme.errorText : barColor,
          ),
        ),
      ],
    );
  }
}
