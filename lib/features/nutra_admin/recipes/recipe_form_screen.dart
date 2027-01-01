import 'package:flutter/material.dart';

import 'recipe_model.dart';
import 'recipe_service.dart';
import 'recipe_theme.dart';

class _IngredientControllers {
  _IngredientControllers({String name = '', String amount = ''})
      : name = TextEditingController(text: name),
        amount = TextEditingController(text: amount);

  final TextEditingController name;
  final TextEditingController amount;

  void dispose() {
    name.dispose();
    amount.dispose();
  }
}

/// Structured Create / Edit Recipe screen matching the Nutricare mobile UI reference.
class RecipeFormScreen extends StatefulWidget {
  const RecipeFormScreen({
    super.key,
    required this.repository,
    this.editRecipe,
  });

  final RecipeRepository repository;
  final RecipeModel? editRecipe;

  @override
  State<RecipeFormScreen> createState() => _RecipeFormScreenState();
}

class _RecipeFormScreenState extends State<RecipeFormScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _titleCtrl;
  late final TextEditingController _videoCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _tagsCtrl;
  late final TextEditingController _caloriesCtrl;
  late final TextEditingController _proteinCtrl;
  late final TextEditingController _carbsCtrl;
  late final TextEditingController _fatCtrl;

  String _visibility = 'public';
  late final List<_IngredientControllers> _ingredients;
  late final List<TextEditingController> _steps;

  bool _saving = false;
  String? _submitError;

  bool get _isEdit => widget.editRecipe != null;

  @override
  void initState() {
    super.initState();
    final r = widget.editRecipe;
    _titleCtrl = TextEditingController(text: r?.title ?? '');
    _videoCtrl = TextEditingController(text: r?.videoUrl ?? '');
    _descCtrl = TextEditingController(text: r?.description ?? '');
    _tagsCtrl = TextEditingController(text: r == null ? '' : r.tags.join(', '));
    _caloriesCtrl = TextEditingController(
      text: r == null ? '' : r.formattedCalories,
    );
    _proteinCtrl = TextEditingController(
      text: r == null ? '' : r.formattedProtein,
    );
    _carbsCtrl = TextEditingController(
      text: r == null ? '' : r.formattedCarbs,
    );
    _fatCtrl = TextEditingController(text: r == null ? '' : r.formattedFat);
    _visibility = r?.visibility == 'assigned' ? 'assigned' : 'public';

    if (r != null && r.ingredients.isNotEmpty) {
      _ingredients = r.ingredients
          .map(
            (i) => _IngredientControllers(name: i.name, amount: i.amount),
          )
          .toList();
    } else {
      _ingredients = [_IngredientControllers()];
    }

    if (r != null && r.steps.isNotEmpty) {
      _steps = r.steps
          .map((s) => TextEditingController(text: s.description))
          .toList();
    } else {
      _steps = [TextEditingController()];
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _videoCtrl.dispose();
    _descCtrl.dispose();
    _tagsCtrl.dispose();
    _caloriesCtrl.dispose();
    _proteinCtrl.dispose();
    _carbsCtrl.dispose();
    _fatCtrl.dispose();
    for (final ing in _ingredients) {
      ing.dispose();
    }
    for (final step in _steps) {
      step.dispose();
    }
    super.dispose();
  }

  String? _validateOptionalNumber(String? value, {required bool requiredField}) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) {
      return requiredField ? 'Required' : null;
    }
    final parsed = double.tryParse(trimmed);
    if (parsed == null || parsed < 0) {
      return 'Invalid number';
    }
    return null;
  }

  String? _validateVideoUrl(String? value) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) return null;
    final parsed = parseRecipeVideoUrl(trimmed);
    if (parsed.type == RecipeVideoType.invalid) {
      return parsed.errorMessage ?? 'Enter a valid video URL';
    }
    return null;
  }

  Future<void> _handleSubmit() async {
    if (_saving) return;
    setState(() => _submitError = null);
    if (!_formKey.currentState!.validate()) return;

    setState(() => _saving = true);
    try {
      final tags = _tagsCtrl.text
          .split(',')
          .map((t) => t.trim())
          .where((t) => t.isNotEmpty)
          .toList(growable: false);

      final ingredients = _ingredients
          .where((i) => i.name.text.trim().isNotEmpty)
          .map(
            (i) => RecipeIngredient(
              name: i.name.text.trim(),
              amount: i.amount.text.trim(),
            ).toJson(),
          )
          .toList(growable: false);

      final steps = _steps
          .where((s) => s.text.trim().isNotEmpty)
          .map((s) => RecipeStep(description: s.text.trim()).toJson())
          .toList(growable: false);

      num? parseNum(String raw) {
        final d = double.tryParse(raw.trim());
        if (d == null) return 0;
        return d == d.roundToDouble() ? d.round() : d;
      }

      final payload = <String, dynamic>{
        'title': _titleCtrl.text.trim(),
        'videoUrl': _videoCtrl.text.trim(),
        'description': _descCtrl.text.trim(),
        'calories': parseNum(_caloriesCtrl.text) ?? 0,
        'protein': parseNum(_proteinCtrl.text) ?? 0,
        'carbs': parseNum(_carbsCtrl.text) ?? 0,
        'fat': parseNum(_fatCtrl.text) ?? 0,
        'tags': tags,
        'visibility': _visibility,
        'ingredients': ingredients,
        'steps': steps,
      };

      final saved = _isEdit
          ? await widget.repository.updateRecipe(widget.editRecipe!.id, payload)
          : await widget.repository.createRecipe(payload);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isEdit
                ? 'Recipe updated successfully'
                : 'Recipe saved successfully',
          ),
          backgroundColor: RecipeTheme.darkGreen,
        ),
      );
      Navigator.of(context).pop(saved);
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitError = e.toString());
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: RecipeTheme.background,
      appBar: AppBar(
        backgroundColor: RecipeTheme.darkGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(
          _isEdit ? 'Edit Recipe' : 'Create New Recipe',
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: RecipeTheme.border)),
          ),
          child: SizedBox(
            height: 48,
            child: ElevatedButton(
              onPressed: _saving ? null : _handleSubmit,
              style: ElevatedButton.styleFrom(
                backgroundColor: RecipeTheme.darkGreen,
                foregroundColor: Colors.white,
                disabledBackgroundColor:
                    RecipeTheme.darkGreen.withValues(alpha: 0.6),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      _isEdit ? 'Update Recipe' : 'Save Recipe',
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
          ),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
          children: [
            if (_submitError != null) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: RecipeTheme.redBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: RecipeTheme.red.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      color: RecipeTheme.red,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _submitError!,
                        style: const TextStyle(
                          color: RecipeTheme.red,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            // SECTION A – CORE METADATA
            _SectionCard(
              title: 'CORE METADATA',
              icon: Icons.menu_book_outlined,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _fieldLabel('Recipe Title *'),
                  TextFormField(
                    key: const ValueKey('recipe_title_field'),
                    controller: _titleCtrl,
                    textInputAction: TextInputAction.next,
                    decoration: RecipeTheme.inputDecoration(
                      hintText: 'e.g. Goan Prawn Curry',
                      prefixIcon: const Icon(
                        Icons.menu_book_outlined,
                        color: RecipeTheme.darkGreen,
                        size: 19,
                      ),
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Recipe title is required'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  _fieldLabel('Video / Reference URL'),
                  TextFormField(
                    key: const ValueKey('recipe_video_field'),
                    controller: _videoCtrl,
                    keyboardType: TextInputType.url,
                    textInputAction: TextInputAction.next,
                    decoration: RecipeTheme.inputDecoration(
                      hintText: 'https://www.youtube.com/watch?v=...',
                      prefixIcon: const Icon(
                        Icons.link_rounded,
                        color: RecipeTheme.darkGreen,
                        size: 19,
                      ),
                    ),
                    validator: _validateVideoUrl,
                  ),
                  const SizedBox(height: 12),
                  _fieldLabel('Description / Guide'),
                  TextFormField(
                    key: const ValueKey('recipe_description_field'),
                    controller: _descCtrl,
                    maxLines: 3,
                    decoration: RecipeTheme.inputDecoration(
                      hintText: 'Short guide or description of the dish...',
                      prefixIcon: const Icon(
                        Icons.description_outlined,
                        color: RecipeTheme.darkGreen,
                        size: 19,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _fieldLabel('Tags (comma separated)'),
                  TextFormField(
                    key: const ValueKey('recipe_tags_field'),
                    controller: _tagsCtrl,
                    decoration: RecipeTheme.inputDecoration(
                      hintText: 'e.g. Non-Veg Curry, Lunch/Dinner',
                      prefixIcon: const Icon(
                        Icons.sell_outlined,
                        color: RecipeTheme.darkGreen,
                        size: 19,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // SECTION B – VISIBILITY
            _SectionCard(
              title: 'VISIBILITY',
              icon: Icons.visibility_outlined,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 320;
                  final publicTile = _VisibilityOptionTile(
                    selected: _visibility == 'public',
                    title: 'Public',
                    subtitle: 'Visible to everyone',
                    onTap: () => setState(() => _visibility = 'public'),
                  );
                  final assignedTile = _VisibilityOptionTile(
                    selected: _visibility == 'assigned',
                    title: 'Assigned only',
                    subtitle: 'Restricted scope',
                    onTap: () => setState(() => _visibility = 'assigned'),
                  );
                  if (wide) {
                    return Row(
                      children: [
                        Expanded(child: publicTile),
                        const SizedBox(width: 10),
                        Expanded(child: assignedTile),
                      ],
                    );
                  }
                  return Column(
                    children: [
                      publicTile,
                      const SizedBox(height: 8),
                      assignedTile,
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 14),

            // SECTION C – MACROS PER SERVING
            _SectionCard(
              title: 'MACROS PER SERVING',
              icon: Icons.bolt_outlined,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final twoCols = constraints.maxWidth >= 250;
                  final fields = <Widget>[
                    _macroField(
                      key: const ValueKey('recipe_calories_field'),
                      controller: _caloriesCtrl,
                      label: 'Calories *',
                      hint: 'e.g. 260',
                      icon: Icons.local_fire_department_outlined,
                      iconColor: RecipeTheme.orange,
                      requiredField: true,
                    ),
                    _macroField(
                      key: const ValueKey('recipe_protein_field'),
                      controller: _proteinCtrl,
                      label: 'Protein (g)',
                      hint: 'e.g. 22',
                      icon: Icons.fitness_center_outlined,
                      iconColor: RecipeTheme.red,
                      requiredField: false,
                    ),
                    _macroField(
                      key: const ValueKey('recipe_carbs_field'),
                      controller: _carbsCtrl,
                      label: 'Carbs (g)',
                      hint: 'e.g. 10',
                      icon: Icons.grain_outlined,
                      iconColor: RecipeTheme.darkGreen,
                      requiredField: false,
                    ),
                    _macroField(
                      key: const ValueKey('recipe_fat_field'),
                      controller: _fatCtrl,
                      label: 'Fat (g)',
                      hint: 'e.g. 15',
                      icon: Icons.water_drop_outlined,
                      iconColor: RecipeTheme.orange,
                      requiredField: false,
                    ),
                  ];

                  if (!twoCols) {
                    return Column(
                      children: [
                        for (var i = 0; i < fields.length; i++) ...[
                          fields[i],
                          if (i < fields.length - 1) const SizedBox(height: 10),
                        ],
                      ],
                    );
                  }

                  return Column(
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: fields[0]),
                          const SizedBox(width: 10),
                          Expanded(child: fields[1]),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: fields[2]),
                          const SizedBox(width: 10),
                          Expanded(child: fields[3]),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 14),

            // SECTION D – INGREDIENTS
            _SectionCard(
              title: 'INGREDIENTS',
              icon: Icons.shopping_basket_outlined,
              trailing: TextButton.icon(
                onPressed: () {
                  setState(() => _ingredients.add(_IngredientControllers()));
                },
                icon: const Icon(
                  Icons.add_rounded,
                  size: 18,
                  color: RecipeTheme.darkGreen,
                ),
                label: const Text(
                  'Add',
                  style: TextStyle(
                    color: RecipeTheme.darkGreen,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
              ),
              child: _ingredients.isEmpty
                  ? const Text(
                      'No ingredients added. Tap + Add to list ingredients.',
                      style: TextStyle(
                        fontSize: 13,
                        color: RecipeTheme.secondaryText,
                      ),
                    )
                  : Column(
                      children: [
                        for (var i = 0; i < _ingredients.length; i++) ...[
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 11,
                                child: TextFormField(
                                  key: ValueKey('ingredient_name_$i'),
                                  controller: _ingredients[i].name,
                                  minLines: 1,
                                  maxLines: 2,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    color: RecipeTheme.primaryText,
                                  ),
                                  decoration: RecipeTheme.inputDecoration(
                                    hintText: 'Ingredient name',
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 11,
                                    ),
                                  ),
                                  validator: (v) {
                                    if (v == null || v.trim().isEmpty) {
                                      return 'Name required';
                                    }
                                    return null;
                                  },
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                flex: 9,
                                child: TextFormField(
                                  key: ValueKey('ingredient_amount_$i'),
                                  controller: _ingredients[i].amount,
                                  minLines: 1,
                                  maxLines: 2,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    color: RecipeTheme.primaryText,
                                  ),
                                  decoration: RecipeTheme.inputDecoration(
                                    hintText: 'Amount',
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 11,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: SizedBox(
                                  width: 32,
                                  height: 36,
                                  child: IconButton(
                                    tooltip: 'Remove ingredient',
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(),
                                    onPressed: () {
                                      setState(() {
                                        final removed = _ingredients.removeAt(i);
                                        removed.dispose();
                                      });
                                    },
                                    icon: const Icon(
                                      Icons.remove_circle_outline_rounded,
                                      color: RecipeTheme.red,
                                      size: 22,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (i < _ingredients.length - 1)
                            const SizedBox(height: 10),
                        ],
                      ],
                    ),
            ),
            const SizedBox(height: 14),

            // SECTION E – PREPARATION STEPS
            _SectionCard(
              title: 'PREPARATION STEPS',
              icon: Icons.format_list_numbered_rounded,
              trailing: TextButton.icon(
                onPressed: () {
                  setState(() => _steps.add(TextEditingController()));
                },
                icon: const Icon(
                  Icons.add_rounded,
                  size: 18,
                  color: RecipeTheme.darkGreen,
                ),
                label: const Text(
                  'Add',
                  style: TextStyle(
                    color: RecipeTheme.darkGreen,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
              ),
              child: _steps.isEmpty
                  ? const Text(
                      'No preparation steps added. Tap + Add to describe steps.',
                      style: TextStyle(
                        fontSize: 13,
                        color: RecipeTheme.secondaryText,
                      ),
                    )
                  : Column(
                      children: [
                        for (var i = 0; i < _steps.length; i++) ...[
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                margin: const EdgeInsets.only(top: 10),
                                width: 26,
                                height: 26,
                                decoration: const BoxDecoration(
                                  color: RecipeTheme.lightGreen,
                                  shape: BoxShape.circle,
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  '${i + 1}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: RecipeTheme.darkGreen,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextFormField(
                                  key: ValueKey('step_desc_$i'),
                                  controller: _steps[i],
                                  maxLines: 2,
                                  decoration: RecipeTheme.inputDecoration(
                                    hintText: 'Describe this step',
                                  ),
                                  validator: (v) {
                                    if (v == null || v.trim().isEmpty) {
                                      return 'Step description required';
                                    }
                                    return null;
                                  },
                                ),
                              ),
                              const SizedBox(width: 4),
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: SizedBox(
                                  width: 32,
                                  height: 36,
                                  child: IconButton(
                                    tooltip: 'Remove step',
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(),
                                    onPressed: () {
                                      setState(() {
                                        final removed = _steps.removeAt(i);
                                        removed.dispose();
                                      });
                                    },
                                    icon: const Icon(
                                      Icons.remove_circle_outline_rounded,
                                      color: RecipeTheme.red,
                                      size: 22,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (i < _steps.length - 1) const SizedBox(height: 10),
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _fieldLabel(String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: RecipeTheme.primaryText,
        ),
      ),
    );
  }

  Widget _macroField({
    required Key key,
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    required Color iconColor,
    required bool requiredField,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _fieldLabel(label),
        TextFormField(
          key: key,
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: RecipeTheme.inputDecoration(
            hintText: hint,
            prefixIcon: Icon(icon, color: iconColor, size: 18),
          ),
          validator: (v) =>
              _validateOptionalNumber(v, requiredField: requiredField),
        ),
      ],
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.icon,
    required this.child,
    this.trailing,
  });

  final String title;
  final IconData icon;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: RecipeTheme.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 17, color: RecipeTheme.darkGreen),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                    color: RecipeTheme.darkGreen,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

class _VisibilityOptionTile extends StatelessWidget {
  const _VisibilityOptionTile({
    required this.selected,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final bool selected;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? RecipeTheme.lightGreen : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? RecipeTheme.darkGreen : RecipeTheme.border,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              color: selected ? RecipeTheme.darkGreen : RecipeTheme.secondaryText,
              size: 20,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: RecipeTheme.primaryText,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 11,
                      color: RecipeTheme.secondaryText,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
