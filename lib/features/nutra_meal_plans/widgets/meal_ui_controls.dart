import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../meal_plans_theme.dart';

/// Display labels for stored meal types (values are unchanged on save).
const Map<String, String> kMealTypeLabels = {
  'BREAKFAST': 'Breakfast',
  'LUNCH': 'Lunch',
  'SNACK': 'Evening Snack',
  'DINNER': 'Dinner',
  'PRE-WORKOUT': 'Pre-workout',
  'POST-WORKOUT': 'Post-workout',
};

String mealTypeLabel(String raw) {
  final key = raw.trim().toUpperCase();
  final known = kMealTypeLabels[key];
  if (known != null) return known;
  final words = raw.replaceAll(RegExp(r'[_-]+'), ' ').trim().toLowerCase().split(RegExp(r'\s+'));
  return words.where((w) => w.isNotEmpty).map((w) => '${w[0].toUpperCase()}${w.substring(1)}').join(' ');
}

/// Stored form of a typed-in meal type, in capitals like the built-in ones
/// ("Midnight snack" is saved as "MIDNIGHT SNACK", the same as on the web).
String normalizeCustomMealType(String raw) =>
    raw.trim().replaceAll(RegExp(r'\s+'), ' ').toUpperCase();

class MealSelectOption {
  const MealSelectOption(this.value, this.label, {this.subtitle});
  final String value;
  final String label;
  final String? subtitle;
}

/// Opens a theme-matched, scrollable bottom-sheet picker. Returns the chosen
/// value, or null when dismissed.
///
/// With [customHint] set, a "Custom section" box under the list lets the user
/// type a meal type that is not listed; it is returned in its stored form.
Future<String?> showMealSelectSheet(
  BuildContext context, {
  required String title,
  required List<MealSelectOption> options,
  required String selected,
  bool searchable = false,
  String? customHint,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: MealPlansTheme.warmOffWhite,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => _MealSelectSheet(
      title: title,
      options: options,
      selected: selected,
      searchable: searchable,
      customHint: customHint,
    ),
  );
}

class _MealSelectSheet extends StatefulWidget {
  const _MealSelectSheet({
    required this.title,
    required this.options,
    required this.selected,
    required this.searchable,
    this.customHint,
  });
  final String title;
  final List<MealSelectOption> options;
  final String selected;
  final bool searchable;
  final String? customHint;

  @override
  State<_MealSelectSheet> createState() => _MealSelectSheetState();
}

class _MealSelectSheetState extends State<_MealSelectSheet> {
  String _q = '';
  final TextEditingController _customCtrl = TextEditingController();

  @override
  void dispose() {
    _customCtrl.dispose();
    super.dispose();
  }

  void _addCustom() {
    final value = normalizeCustomMealType(_customCtrl.text);
    if (value.isEmpty) return;
    Navigator.of(context).pop(value);
  }

  Widget _customSection() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      decoration: const BoxDecoration(
        color: MealPlansTheme.paleSage,
        border: Border(top: BorderSide(color: MealPlansTheme.sageBorder)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Custom section',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: MealPlansTheme.darkText,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('meal_type_custom_field'),
                  controller: _customCtrl,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.done,
                  inputFormatters: [LengthLimitingTextInputFormatter(40)],
                  onSubmitted: (_) => _addCustom(),
                  decoration: MealPlansTheme.inputDecoration(
                    hintText: widget.customHint,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              IconButton(
                key: const ValueKey('meal_type_custom_add'),
                tooltip: 'Use this meal type',
                onPressed: _addCustom,
                style: IconButton.styleFrom(
                  backgroundColor: MealPlansTheme.forestGreen,
                  foregroundColor: Colors.white,
                  fixedSize: const Size(46, 46),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.add_rounded),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    final visible = q.isEmpty
        ? widget.options
        : widget.options.where((o) => o.label.toLowerCase().contains(q)).toList();
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.72),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 10),
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: MealPlansTheme.sageBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
                child: Text(
                  widget.title,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: MealPlansTheme.darkText,
                  ),
                ),
              ),
              if (widget.searchable)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: TextField(
                    key: const ValueKey('meal_select_search'),
                    autofocus: false,
                    onChanged: (v) => setState(() => _q = v),
                    decoration: MealPlansTheme.inputDecoration(
                      hintText: 'Search',
                      prefixIcon: const Icon(Icons.search_rounded, color: MealPlansTheme.mutedText),
                    ),
                  ),
                ),
              Flexible(
                child: visible.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'No matches',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: MealPlansTheme.mutedText),
                        ),
                      )
                    : ListView.builder(
                        shrinkWrap: true,
                        padding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
                        itemCount: visible.length,
                        itemBuilder: (_, i) {
                          final o = visible[i];
                          final on = o.value == widget.selected;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Material(
                              color: on ? MealPlansTheme.paleSage : MealPlansTheme.cardWhite,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                                side: BorderSide(
                                  color: on ? MealPlansTheme.forestGreen : MealPlansTheme.sageBorder,
                                ),
                              ),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () => Navigator.of(context).pop(o.value),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              o.label,
                                              style: TextStyle(
                                                fontSize: 14.5,
                                                fontWeight: on ? FontWeight.w800 : FontWeight.w600,
                                                color: MealPlansTheme.darkText,
                                              ),
                                            ),
                                            if (o.subtitle != null && o.subtitle!.isNotEmpty)
                                              Text(
                                                o.subtitle!,
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  color: MealPlansTheme.mutedText,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                      if (on)
                                        const Icon(
                                          Icons.check_circle_rounded,
                                          color: MealPlansTheme.forestGreen,
                                          size: 22,
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
              if (widget.customHint != null) _customSection(),
            ],
          ),
        ),
      ),
    );
  }
}

/// A field-looking control that opens [showMealSelectSheet].
class MealSelectField extends StatelessWidget {
  const MealSelectField({
    super.key,
    required this.title,
    required this.value,
    required this.options,
    required this.onChanged,
    this.placeholder = 'Select',
    this.icon,
    this.searchable = false,
    this.dense = false,
    this.customHint,
  });

  final String title;
  final String value;
  final List<MealSelectOption> options;
  final ValueChanged<String> onChanged;
  final String placeholder;
  final IconData? icon;
  final bool searchable;
  final bool dense;

  /// See [showMealSelectSheet].
  final String? customHint;

  @override
  Widget build(BuildContext context) {
    final match = options.where((o) => o.value == value).toList();
    final label = match.isEmpty ? placeholder : match.first.label;
    return Semantics(
      button: true,
      label: '$title: $label',
      excludeSemantics: true,
      child: Material(
        color: MealPlansTheme.cardWhite,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: MealPlansTheme.sageBorder),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () async {
            final picked = await showMealSelectSheet(
              context,
              title: title,
              options: options,
              selected: value,
              searchable: searchable,
              customHint: customHint,
            );
            if (picked != null) onChanged(picked);
          },
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: dense ? 42 : 46),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 18, color: MealPlansTheme.forestGreen),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: match.isEmpty ? MealPlansTheme.mutedText : MealPlansTheme.darkText,
                      ),
                    ),
                  ),
                  const Icon(Icons.keyboard_arrow_down_rounded, color: MealPlansTheme.forestGreen),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// List / Grid segmented toggle with a filled active state.
class MealViewToggle extends StatelessWidget {
  const MealViewToggle({super.key, required this.isGrid, required this.onChanged});
  final bool isGrid;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget seg(bool grid, IconData icon, String tip) {
      final on = isGrid == grid;
      return Semantics(
        selected: on,
        button: true,
        label: tip,
        excludeSemantics: true,
        child: Tooltip(
          message: tip,
          child: Material(
            color: on ? MealPlansTheme.forestGreen : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            child: InkWell(
              key: ValueKey(grid ? 'view_toggle_grid' : 'view_toggle_list'),
              borderRadius: BorderRadius.circular(9),
              onTap: () => onChanged(grid),
              child: SizedBox(
                width: 40,
                height: 38,
                child: Icon(icon, size: 20, color: on ? Colors.white : MealPlansTheme.mutedText),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: MealPlansTheme.cardWhite,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: MealPlansTheme.sageBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          seg(false, Icons.view_agenda_outlined, 'List view'),
          const SizedBox(width: 2),
          seg(true, Icons.grid_view_rounded, 'Grid view'),
        ],
      ),
    );
  }
}

class MealMenuAction {
  const MealMenuAction(this.value, this.label, this.icon, {this.destructive = false});
  final String value;
  final String label;
  final IconData icon;
  final bool destructive;
}

/// Three-dot menu that opens just below its icon, inside the screen, with
/// the Nutricare surface, rounded corners and a subtle shadow.
class MealActionMenu extends StatelessWidget {
  const MealActionMenu({
    super.key,
    required this.actions,
    required this.onSelected,
    this.tooltip = 'More actions',
  });
  final List<MealMenuAction> actions;
  final ValueChanged<String> onSelected;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: tooltip,
      position: PopupMenuPosition.under,
      offset: const Offset(0, 4),
      color: const Color(0xFFFFFDF7),
      surfaceTintColor: Colors.transparent,
      elevation: 6,
      shadowColor: MealPlansTheme.forestGreen.withValues(alpha: 0.25),
      constraints: const BoxConstraints(minWidth: 190, maxWidth: 240),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: MealPlansTheme.sageBorder),
      ),
      icon: const Icon(Icons.more_vert_rounded, color: MealPlansTheme.mutedText),
      onSelected: onSelected,
      itemBuilder: (_) => [
        for (final a in actions)
          PopupMenuItem<String>(
            value: a.value,
            height: 44,
            child: Row(
              children: [
                Icon(
                  a.icon,
                  size: 19,
                  color: a.destructive ? MealPlansTheme.danger : MealPlansTheme.forestGreen,
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Text(
                    a.label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: a.destructive ? MealPlansTheme.danger : MealPlansTheme.darkText,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
