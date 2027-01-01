import 'package:flutter/material.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/services/api_service.dart';
import '../meal_plans_helpers.dart';
import '../meal_plans_theme.dart';
import 'meal_ui_controls.dart';

typedef FoodSaver = Future<void> Function({
  String? editId,
  required Map<String, dynamic> payload,
});

/// Full-screen form for creating and editing custom foods in the Food Library,
/// matching web's unit/quantity scaling rules and nutrition groups.
class FoodFormScreen extends StatefulWidget {
  final bool isTrainer;
  final Map<String, dynamic>? initialFood;
  final FoodSaver? onSaveFood;

  const FoodFormScreen({
    super.key,
    required this.isTrainer,
    this.initialFood,
    this.onSaveFood,
  });

  @override
  State<FoodFormScreen> createState() => _FoodFormScreenState();
}

class _FoodFormScreenState extends State<FoodFormScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameCtrl;
  late final TextEditingController _categoryCtrl;
  late final TextEditingController _qtyCtrl;
  late final TextEditingController _caloriesCtrl;
  late final TextEditingController _notesCtrl;

  late final Map<String, TextEditingController> _macros;
  late final Map<String, TextEditingController> _micros;

  late String _unit;
  late double _quantity;

  // Anchor values allow exact scaling up and back down without rounding drift.
  late double _anchorQty;
  late String _anchorCalories;
  late Map<String, String> _anchorMacros;
  late Map<String, String> _anchorMicros;

  bool _macrosExpanded = true;
  bool _microsExpanded = false;
  bool _saving = false;

  bool get _isEdit => widget.initialFood != null;

  @override
  void initState() {
    super.initState();
    final d = widget.initialFood;
    final serving = resolveInitialFoodServing(d);
    _unit = serving.unit;
    _quantity = serving.quantity;

    final rawMacros =
        d?['macros'] is Map ? d!['macros'] as Map : const <dynamic, dynamic>{};
    final rawMicros =
        d?['micros'] is Map ? d!['micros'] as Map : const <dynamic, dynamic>{};

    _nameCtrl = TextEditingController(text: (d?['name'] ?? '').toString());
    _categoryCtrl =
        TextEditingController(text: (d?['category'] ?? 'General').toString());
    _qtyCtrl = TextEditingController(
      text: formatNutritionNum(_quantity, decimals: 2),
    );
    _caloriesCtrl = TextEditingController(text: _initialNumText(d?['calories']));
    _notesCtrl = TextEditingController(text: (d?['notes'] ?? '').toString());

    _macros = {
      'protein': TextEditingController(
          text: _initialNumText(rawMacros['protein'] ?? d?['protein'])),
      'carbs': TextEditingController(
          text: _initialNumText(rawMacros['carbs'] ?? d?['carbs'])),
      'fats': TextEditingController(
          text: _initialNumText(rawMacros['fats'] ?? d?['fats'])),
      'fibre': TextEditingController(text: _initialNumText(rawMacros['fibre'])),
      'sugar': TextEditingController(text: _initialNumText(rawMacros['sugar'])),
    };

    _micros = {
      'sodium': TextEditingController(text: _initialNumText(rawMicros['sodium'])),
      'cholesterol':
          TextEditingController(text: _initialNumText(rawMicros['cholesterol'])),
      'calcium':
          TextEditingController(text: _initialNumText(rawMicros['calcium'])),
      'iron': TextEditingController(text: _initialNumText(rawMicros['iron'])),
      'vitaminC':
          TextEditingController(text: _initialNumText(rawMicros['vitaminC'])),
      'folate': TextEditingController(text: _initialNumText(rawMicros['folate'])),
    };

    _captureAnchor();
  }

  String _initialNumText(dynamic raw) {
    if (raw == null || raw.toString().trim().isEmpty) return '';
    final n = num.tryParse(raw.toString().trim());
    if (n == null) return '';
    return formatNutritionNum(n, decimals: 2);
  }

  void _captureAnchor() {
    _anchorQty = _quantity > 0 ? _quantity : getFoodUnitOption(_unit).min;
    _anchorCalories = _caloriesCtrl.text;
    _anchorMacros = _macros.map((k, v) => MapEntry(k, v.text));
    _anchorMicros = _micros.map((k, v) => MapEntry(k, v.text));
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _categoryCtrl.dispose();
    _qtyCtrl.dispose();
    _caloriesCtrl.dispose();
    _notesCtrl.dispose();
    for (final c in _macros.values) {
      c.dispose();
    }
    for (final c in _micros.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _applyScaledQuantity(double nextRawQuantity) {
    final config = getFoodUnitOption(_unit);
    final safeNext = double.parse(
      (nextRawQuantity < config.min ? config.min : nextRawQuantity)
          .toStringAsFixed(2),
    );
    final ratio = _anchorQty > 0 ? (safeNext / _anchorQty) : 1.0;

    setState(() {
      _quantity = safeNext;
      _qtyCtrl.text = formatNutritionNum(safeNext, decimals: 2);
      _caloriesCtrl.text = scaleFoodNutrientText(_anchorCalories, ratio);
      for (final entry in _macros.entries) {
        entry.value.text =
            scaleFoodNutrientText(_anchorMacros[entry.key] ?? '', ratio);
      }
      for (final entry in _micros.entries) {
        entry.value.text =
            scaleFoodNutrientText(_anchorMicros[entry.key] ?? '', ratio);
      }
    });
  }

  void _adjustQuantity(int deltaSign) {
    final config = getFoodUnitOption(_unit);
    final current = _quantity > 0 ? _quantity : config.min;
    final next = deltaSign > 0
        ? current + config.step
        : (current - config.step).clamp(config.min, double.infinity);
    _applyScaledQuantity(next);
  }

  void _onQuantityTextSubmitted(String value) {
    final parsed = double.tryParse(value.trim());
    final config = getFoodUnitOption(_unit);
    if (parsed == null || parsed <= 0) {
      _applyScaledQuantity(config.min);
      return;
    }
    _applyScaledQuantity(parsed);
  }

  void _onUnitChanged(String? nextUnit) {
    if (nextUnit == null) return;
    final normalized = normalizeFoodUnit(nextUnit);
    final config = getFoodUnitOption(normalized);
    setState(() {
      _unit = normalized;
      _quantity = config.min;
      _qtyCtrl.text = formatNutritionNum(config.min, decimals: 2);
      _captureAnchor();
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    // Ensure typed quantity is applied if changed right before tapping Save.
    final typedQty = double.tryParse(_qtyCtrl.text.trim());
    if (typedQty != null &&
        typedQty > 0 &&
        (typedQty - _quantity).abs() > 0.001) {
      _applyScaledQuantity(typedQty);
    }

    final normalizedUnit = normalizeFoodUnit(_unit);
    final qty = _quantity > 0 ? _quantity : getFoodUnitOption(normalizedUnit).min;
    final payload = <String, dynamic>{
      'name': _nameCtrl.text.trim(),
      'baseQuantity': qty,
      'baseUnit': normalizedUnit,
      'servingSize': formatFoodQuantity(qty, normalizedUnit),
      'category': _categoryCtrl.text.trim().isEmpty
          ? 'General'
          : _categoryCtrl.text.trim(),
      'calories': num.tryParse(_caloriesCtrl.text.trim()) ?? 0,
      'notes': _notesCtrl.text.trim(),
      'macros': _macros.map(
        (k, c) => MapEntry(k, num.tryParse(c.text.trim()) ?? 0),
      ),
      'micros': _micros.map(
        (k, c) => MapEntry(k, num.tryParse(c.text.trim()) ?? 0),
      ),
    };

    final editId = _isEdit
        ? (widget.initialFood?['_id'] ?? widget.initialFood?['id'])?.toString()
        : null;

    setState(() => _saving = true);
    try {
      if (widget.onSaveFood != null) {
        await widget.onSaveFood!(editId: editId, payload: payload);
      } else {
        final res = _isEdit && editId != null && editId.isNotEmpty
            ? await ApiService.put(
                widget.isTrainer
                    ? ApiConstants.nutraTrainerFoodLibraryItem(editId)
                    : ApiConstants.nutraFoodLibraryItem(editId),
                data: payload,
              )
            : await ApiService.post(
                widget.isTrainer
                    ? ApiConstants.nutraTrainerFoodLibrary
                    : ApiConstants.nutraFoodLibrary,
                data: payload,
              );
        if (res.data is Map && res.data['success'] != true) {
          throw Exception(res.data['message'] ?? 'Save failed');
        }
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_isEdit ? 'Food updated' : 'Custom food added'),
          backgroundColor: MealPlansTheme.forestGreen,
        ),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to save food: $e'),
            backgroundColor: MealPlansTheme.danger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final unitOpts = kFoodUnitOptions;
    final servingLabel = formatFoodQuantity(_quantity, _unit);

    return Scaffold(
      backgroundColor: MealPlansTheme.warmOffWhite,
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        backgroundColor: MealPlansTheme.forestGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(
          _isEdit ? 'Edit Custom Food' : 'Create Custom Food',
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: MealPlansTheme.cardDecoration(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  MealPlansTheme.labeledField(
                    label: 'Food name *',
                    child: TextFormField(
                      controller: _nameCtrl,
                      decoration: MealPlansTheme.inputDecoration(
                        hintText: 'e.g. Adai',
                      ),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'Food name is required' : null,
                    ),
                  ),
                  const SizedBox(height: 14),
                  MealPlansTheme.labeledField(
                    label: 'Category',
                    child: TextFormField(
                      controller: _categoryCtrl,
                      decoration: MealPlansTheme.inputDecoration(
                        hintText: 'e.g. Breakfast',
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  MealPlansTheme.labeledField(
                    label: 'Serving size',
                    helperText:
                        'Saved serving: $servingLabel · Values scale when quantity changes',
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final unitDrop = MealSelectField(
                          key: const ValueKey('food_unit_select'),
                          title: 'Serving unit',
                          icon: Icons.straighten_rounded,
                          value: unitOpts.any((u) => u.value == _unit) ? _unit : 'serving',
                          options: [
                            for (final u in unitOpts)
                              MealSelectOption(
                                u.value,
                                u.label,
                                subtitle: u.step == 1
                                    ? null
                                    : 'Adjusts in steps of ${formatNutritionNum(u.step)}',
                              ),
                          ],
                          onChanged: _onUnitChanged,
                        );

                        final stepper = Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _stepButton(
                              tooltip: 'Decrease serving quantity',
                              icon: Icons.remove_rounded,
                              onPressed: () => _adjustQuantity(-1),
                            ),
                            const SizedBox(width: 6),
                            SizedBox(
                              width: 64,
                              child: TextFormField(
                                controller: _qtyCtrl,
                                textAlign: TextAlign.center,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                  decimal: true,
                                ),
                                decoration: MealPlansTheme.inputDecoration(),
                                onFieldSubmitted: _onQuantityTextSubmitted,
                                onEditingComplete: () =>
                                    _onQuantityTextSubmitted(_qtyCtrl.text),
                              ),
                            ),
                            const SizedBox(width: 6),
                            _stepButton(
                              tooltip: 'Increase serving quantity',
                              icon: Icons.add_rounded,
                              onPressed: () => _adjustQuantity(1),
                            ),
                          ],
                        );

                        if (constraints.maxWidth < 310) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              unitDrop,
                              const SizedBox(height: 8),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: stepper,
                              ),
                            ],
                          );
                        }
                        return Row(
                          children: [
                            Expanded(child: unitDrop),
                            const SizedBox(width: 10),
                            stepper,
                          ],
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 14),
                  MealPlansTheme.labeledField(
                    label: 'Total calories (kcal) *',
                    helperText: 'For $servingLabel',
                    child: TextFormField(
                      controller: _caloriesCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: MealPlansTheme.inputDecoration(
                        hintText: 'e.g. 220',
                      ),
                      onChanged: (_) => _captureAnchor(),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'Calories required' : null,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            // Macronutrients (grams)
            _expandableSectionCard(
              title: 'Macronutrients (g)',
              expanded: _macrosExpanded,
              onToggle: () =>
                  setState(() => _macrosExpanded = !_macrosExpanded),
              fields: [
                ('Protein (g)', _macros['protein']!),
                ('Carbs (g)', _macros['carbs']!),
                ('Fats (g)', _macros['fats']!),
                ('Fibre (g)', _macros['fibre']!),
                ('Sugar (g)', _macros['sugar']!),
              ],
            ),
            const SizedBox(height: 14),
            // Micronutrients (mg / mcg)
            _expandableSectionCard(
              title: 'Micronutrients (mg / mcg)',
              expanded: _microsExpanded,
              onToggle: () =>
                  setState(() => _microsExpanded = !_microsExpanded),
              fields: [
                ('Sodium (mg)', _micros['sodium']!),
                ('Cholesterol (mg)', _micros['cholesterol']!),
                ('Calcium (mg)', _micros['calcium']!),
                ('Iron (mg)', _micros['iron']!),
                ('Vitamin C (mg)', _micros['vitaminC']!),
                ('Folate (mcg)', _micros['folate']!),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: MealPlansTheme.cardDecoration(),
              child: MealPlansTheme.labeledField(
                label: 'Note',
                child: TextFormField(
                  controller: _notesCtrl,
                  maxLines: 3,
                  decoration: MealPlansTheme.inputDecoration(
                    hintText: 'Mixed lentils and rice.',
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: const BoxDecoration(
            color: MealPlansTheme.cardWhite,
            border: Border(top: BorderSide(color: MealPlansTheme.sageBorder)),
          ),
          child: SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _saving ? null : _save,
              style: ElevatedButton.styleFrom(
                backgroundColor: MealPlansTheme.forestGreen,
                foregroundColor: Colors.white,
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
                      _isEdit ? 'Update food' : 'Save food',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _stepButton({
    required String tooltip,
    required IconData icon,
    required VoidCallback onPressed,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: MealPlansTheme.cardWhite,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            width: 40,
            height: 42,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: MealPlansTheme.sageBorder),
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 18, color: MealPlansTheme.forestGreen),
          ),
        ),
      ),
    );
  }

  Widget _expandableSectionCard({
    required String title,
    required bool expanded,
    required VoidCallback onToggle,
    required List<(String, TextEditingController)> fields,
  }) {
    return Container(
      decoration: MealPlansTheme.cardDecoration(),
      child: Column(
        children: [
          InkWell(
            onTap: onToggle,
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: MealPlansTheme.darkText,
                      ),
                    ),
                  ),
                  Icon(
                    expanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: MealPlansTheme.forestGreen,
                  ),
                ],
              ),
            ),
          ),
          if (expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final twoCols = constraints.maxWidth >= 250;
                  final tileW = twoCols
                      ? (constraints.maxWidth - 10) / 2
                      : constraints.maxWidth;
                  return Wrap(
                    spacing: 10,
                    runSpacing: 12,
                    children: fields.map((f) {
                      return SizedBox(
                        width: tileW,
                        child: MealPlansTheme.labeledField(
                          label: f.$1,
                          child: TextFormField(
                            controller: f.$2,
                            keyboardType:
                                const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: MealPlansTheme.inputDecoration(
                              hintText: '0',
                            ),
                            onChanged: (_) => _captureAnchor(),
                          ),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
