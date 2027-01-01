import 'package:flutter/material.dart';

import '../ui/admin_ui.dart';
import 'activity_monitoring_models.dart';

/// Activity Log & Water Intakes palette — the shared Nutricare admin tokens.
class ActivityTheme {
  ActivityTheme._();

  static const Color darkGreen = AdminTokens.olive;
  static const Color primaryTeal = AdminTokens.teal;
  static const Color freshGreen = AdminTokens.success;
  static const Color background = AdminTokens.background;
  static const Color cardBg = AdminTokens.card;
  static const Color lightGreen = AdminTokens.oliveSoft;
  static const Color border = AdminTokens.border;
  static const Color primaryText = AdminTokens.text;
  static const Color secondaryText = AdminTokens.sub;
  static const Color orange = Color(0xFFE08A2E);
  static const Color orangeDark = AdminTokens.warning;
  static const Color red = AdminTokens.error;
  static const Color waterBlue = Color(0xFF2B8A9E); // muted water teal
  static const Color progressPurple = AdminTokens.success; // progress accent

  static BoxDecoration cardDecoration({
    Color color = cardBg,
    Color borderColor = border,
    double radius = 16,
  }) {
    return BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: borderColor),
      boxShadow: [
        BoxShadow(
          color: darkGreen.withValues(alpha: 0.04),
          blurRadius: 10,
          offset: const Offset(0, 3),
        ),
      ],
    );
  }
}

class MonitoringIntroCard extends StatelessWidget {
  const MonitoringIntroCard({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: ActivityTheme.cardDecoration(),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: ActivityTheme.lightGreen,
              borderRadius: BorderRadius.circular(13),
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 24, color: ActivityTheme.darkGreen),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: ActivityTheme.primaryText,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  description,
                  style: const TextStyle(
                    fontSize: 12.5,
                    height: 1.35,
                    color: ActivityTheme.secondaryText,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class SummarySectionHeader extends StatelessWidget {
  const SummarySectionHeader({
    super.key,
    required this.selectedFilter,
    required this.filterOptions,
    required this.onFilterSelected,
    this.filterButtonKey,
  });

  final String selectedFilter;
  final List<String> filterOptions;
  final ValueChanged<String> onFilterSelected;
  final Key? filterButtonKey;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Expanded(
          child: Text(
            'Today Summary',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: ActivityTheme.primaryText,
            ),
          ),
        ),
        PopupMenuButton<String>(
          key: filterButtonKey,
          onSelected: onFilterSelected,
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: ActivityTheme.border),
          ),
          itemBuilder: (_) => filterOptions
              .map(
                (opt) => PopupMenuItem<String>(
                  value: opt,
                  child: Row(
                    children: [
                      Icon(
                        opt == selectedFilter
                            ? Icons.check_circle_rounded
                            : Icons.circle_outlined,
                        size: 16,
                        color: opt == selectedFilter
                            ? ActivityTheme.darkGreen
                            : ActivityTheme.secondaryText,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        opt,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: opt == selectedFilter
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: ActivityTheme.primaryText,
                        ),
                      ),
                    ],
                  ),
                ),
              )
              .toList(growable: false),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            decoration: BoxDecoration(
              color: ActivityTheme.lightGreen,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: ActivityTheme.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  selectedFilter,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: ActivityTheme.darkGreen,
                  ),
                ),
                const SizedBox(width: 3),
                const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 16,
                  color: ActivityTheme.darkGreen,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class SummaryStatCard extends StatelessWidget {
  const SummaryStatCard({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: ActivityTheme.cardDecoration(radius: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: iconColor),
          const SizedBox(height: 8),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: ActivityTheme.secondaryText,
            ),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: ActivityTheme.primaryText,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class SearchAndLayoutControls extends StatelessWidget {
  const SearchAndLayoutControls({
    super.key,
    required this.controller,
    required this.searchQuery,
    required this.onSearchChanged,
    required this.onClearSearch,
    required this.isGridView,
    required this.onLayoutChanged,
    required this.searchFieldKey,
    required this.listButtonKey,
    required this.gridButtonKey,
  });

  final TextEditingController controller;
  final String searchQuery;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onClearSearch;
  final bool isGridView;
  final ValueChanged<bool> onLayoutChanged;
  final Key searchFieldKey;
  final Key listButtonKey;
  final Key gridButtonKey;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: TextField(
            key: searchFieldKey,
            controller: controller,
            onChanged: onSearchChanged,
            style: const TextStyle(
              fontSize: 13.5,
              color: ActivityTheme.primaryText,
            ),
            decoration: InputDecoration(
              hintText: 'Search member by name, email or phone...',
              hintStyle: const TextStyle(
                color: ActivityTheme.secondaryText,
                fontSize: 12.5,
              ),
              prefixIcon: const Icon(
                Icons.search_rounded,
                size: 20,
                color: ActivityTheme.secondaryText,
              ),
              suffixIcon: searchQuery.isNotEmpty
                  ? IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: ActivityTheme.secondaryText,
                      ),
                      onPressed: onClearSearch,
                    )
                  : null,
              filled: true,
              fillColor: Colors.white,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 12,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: ActivityTheme.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: ActivityTheme.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(
                  color: ActivityTheme.darkGreen,
                  width: 1.5,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: ActivityTheme.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _toggleBtn(
                key: listButtonKey,
                selected: !isGridView,
                icon: Icons.view_list_rounded,
                tooltip: 'List view',
                onTap: () => onLayoutChanged(false),
              ),
              const SizedBox(width: 2),
              _toggleBtn(
                key: gridButtonKey,
                selected: isGridView,
                icon: Icons.grid_view_rounded,
                tooltip: 'Grid view',
                onTap: () => onLayoutChanged(true),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _toggleBtn({
    required Key key,
    required bool selected,
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        key: key,
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? ActivityTheme.darkGreen : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(
            icon,
            size: 18,
            color: selected ? Colors.white : ActivityTheme.secondaryText,
          ),
        ),
      ),
    );
  }
}

class MemberProfileAvatar extends StatelessWidget {
  const MemberProfileAvatar({
    super.key,
    required this.initial,
    this.imageUrl,
    this.radius = 20,
  });

  final String initial;
  final String? imageUrl;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final fallback = CircleAvatar(
      radius: radius,
      backgroundColor: ActivityTheme.lightGreen,
      child: Text(
        initial,
        style: TextStyle(
          fontWeight: FontWeight.w800,
          color: ActivityTheme.darkGreen,
          fontSize: radius * 0.78,
        ),
      ),
    );

    final url = (imageUrl ?? '').trim();
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      return fallback;
    }

    return ClipOval(
      child: SizedBox(
        width: radius * 2,
        height: radius * 2,
        child: Image.network(
          url,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => fallback,
        ),
      ),
    );
  }
}

class MonitoringStateCard extends StatelessWidget {
  const MonitoringStateCard({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.iconColor = ActivityTheme.darkGreen,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: ActivityTheme.cardDecoration(),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: const BoxDecoration(
              color: ActivityTheme.lightGreen,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 26, color: iconColor),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: ActivityTheme.primaryText,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13,
              color: ActivityTheme.secondaryText,
            ),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 14),
            OutlinedButton(
              onPressed: onAction,
              style: OutlinedButton.styleFrom(
                foregroundColor: ActivityTheme.darkGreen,
                side: const BorderSide(color: ActivityTheme.border),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(
                actionLabel!,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Interactive sheet for viewing and updating a member's daily water target (in L).
class EditWaterTargetSheet extends StatefulWidget {
  const EditWaterTargetSheet({
    super.key,
    required this.member,
    required this.initialLiters,
    required this.onSave,
  });

  final WaterMemberRecord member;
  final String initialLiters;
  final Future<bool> Function(double liters) onSave;

  @override
  State<EditWaterTargetSheet> createState() => _EditWaterTargetSheetState();
}

class _EditWaterTargetSheetState extends State<EditWaterTargetSheet> {
  late final TextEditingController _ctrl;
  bool _saving = false;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialLiters);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    final err = validateWaterTargetLiters(_ctrl.text);
    if (err != null) {
      setState(() => _validationError = err);
      return;
    }

    final liters = double.parse(_ctrl.text.trim());
    setState(() {
      _validationError = null;
      _saving = true;
    });
    final ok = await widget.onSave(liters);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop(true);
    } else {
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.member;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: ActivityTheme.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  MemberProfileAvatar(
                    initial: m.initial,
                    imageUrl: m.profileImage,
                    radius: 22,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          m.name,
                          style: const TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                            color: ActivityTheme.primaryText,
                          ),
                        ),
                        if (m.email.isNotEmpty)
                          Text(
                            m.email,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: ActivityTheme.secondaryText,
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.of(context).pop(false),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _sheetStatTile(
                      'Today Intake',
                      '${m.todayLiters.toStringAsFixed(1)} L',
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _sheetStatTile(
                      '7-Day Total',
                      '${m.weekLiters.toStringAsFixed(1)} L',
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _sheetStatTile(
                      'Last Update',
                      formatWaterDate(m.lastUpdate),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Text(
                'Daily Water Target (Liters)',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: ActivityTheme.primaryText,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                key: const ValueKey('water_target_input'),
                controller: _ctrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) {
                  if (_validationError != null) {
                    setState(() => _validationError = null);
                  }
                },
                decoration: InputDecoration(
                  hintText: 'e.g. 2.5',
                  suffixText: 'L',
                  errorText: _validationError,
                  filled: true,
                  fillColor: ActivityTheme.background,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 13,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: ActivityTheme.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: ActivityTheme.border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(
                      color: ActivityTheme.darkGreen,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final preset in const [1.5, 2.0, 2.5, 3.0, 4.0])
                    ActionChip(
                      label: Text('${preset.toStringAsFixed(1)} L'),
                      backgroundColor: ActivityTheme.lightGreen,
                      side: const BorderSide(color: ActivityTheme.border),
                      labelStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: ActivityTheme.darkGreen,
                      ),
                      onPressed: _saving
                          ? null
                          : () {
                              _ctrl.text = preset.toStringAsFixed(1);
                              setState(() => _validationError = null);
                            },
                    ),
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 48,
                child: ElevatedButton.icon(
                  key: const ValueKey('save_water_target_btn'),
                  onPressed: _saving ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: ActivityTheme.darkGreen,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor:
                        ActivityTheme.darkGreen.withValues(alpha: 0.6),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.save_outlined, size: 19),
                  label: Text(
                    _saving ? 'Saving...' : 'Save Target',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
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

  Widget _sheetStatTile(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      decoration: BoxDecoration(
        color: ActivityTheme.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: ActivityTheme.border),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 10.5,
              color: ActivityTheme.secondaryText,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: ActivityTheme.primaryText,
            ),
          ),
        ],
      ),
    );
  }
}

/// "Workout & Activity Monitoring" overview at the top of the Activity Log:
/// the whole header toggles it; it links to the detailed Monitoring screen.
/// Values come from today's activity records and members' water targets.
class MonitoringOverviewCard extends StatelessWidget {
  const MonitoringOverviewCard({
    super.key,
    required this.expanded,
    required this.loading,
    required this.members,
    required this.workoutMinutes,
    required this.caloriesBurned,
    required this.waterTargetLiters,
    required this.onToggle,
    required this.onOpenDetails,
  });

  final bool expanded;
  final bool loading;
  final int members;
  final int workoutMinutes;
  final num caloriesBurned;

  /// Sum of members' daily water targets; null when water data is unavailable.
  final double? waterTargetLiters;
  final VoidCallback onToggle;
  final VoidCallback onOpenDetails;

  @override
  Widget build(BuildContext context) {
    final dur = adminDuration(context, 220);
    String v(String s) => loading ? '…' : s;
    final water = waterTargetLiters;
    final tiles = <(IconData, Color, String, String)>[
      (Icons.groups_rounded, ActivityTheme.darkGreen, 'Members', v(formatCommaNumber(members))),
      (Icons.fitness_center_rounded, ActivityTheme.primaryTeal, 'Workout', v('$workoutMinutes mins')),
      (Icons.local_fire_department_rounded, ActivityTheme.orange, 'Calories', v('${formatCommaNumber(caloriesBurned)} kcal')),
      (
        Icons.water_drop_rounded,
        ActivityTheme.waterBlue,
        'Water Target',
        v(water == null ? '—' : '${water.toStringAsFixed(water % 1 == 0 ? 0 : 1)} L'),
      ),
    ];

    final width = MediaQuery.sizeOf(context).width;
    final cols = width >= 700 ? 4 : 2;
    return Container(
      key: const ValueKey('monitoring_overview_card'),
      decoration: AdminTokens.cardDecoration(radius: 16),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              key: const ValueKey('monitoring_overview_toggle'),
              onTap: onToggle,
              child: Semantics(
                button: true,
                expanded: expanded,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
                  child: Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: const BoxDecoration(color: AdminTokens.tealSoft, shape: BoxShape.circle),
                        child: const Icon(Icons.monitor_heart_outlined, color: AdminTokens.teal, size: 22),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Workout & Activity Monitoring',
                              style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: AdminTokens.text),
                            ),
                            SizedBox(height: 2),
                            Text(
                              "Today's totals across members",
                              style: TextStyle(fontSize: 12.5, color: AdminTokens.sub),
                            ),
                          ],
                        ),
                      ),
                      AnimatedRotation(
                        turns: expanded ? 0.5 : 0,
                        duration: dur,
                        child: const Icon(Icons.keyboard_arrow_down_rounded, color: AdminTokens.sub, size: 26),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          AdminAnimatedSize(
            child: !expanded
                ? const SizedBox(width: double.infinity)
                : Padding(
                    key: const ValueKey('monitoring_overview_body'),
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        GridView(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: cols,
                            mainAxisSpacing: 8,
                            crossAxisSpacing: 8,
                            mainAxisExtent: 64 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.4),
                          ),
                          children: [
                            for (final t in tiles)
                              _MonitorTile(icon: t.$1, color: t.$2, label: t.$3, value: t.$4),
                          ],
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          key: const ValueKey('open_monitoring_details_btn'),
                          onPressed: onOpenDetails,
                          style: adminSecondaryButtonStyle(foreground: AdminTokens.teal),
                          icon: const Icon(Icons.open_in_new_rounded, size: 18),
                          label: const Text('Open detailed monitoring'),
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _MonitorTile extends StatelessWidget {
  const _MonitorTile({required this.icon, required this.color, required this.label, required this.value});
  final IconData icon;
  final Color color;
  final String label, value;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.07),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: color.withValues(alpha: 0.18)),
    ),
    child: Row(
      children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11.5, color: AdminTokens.sub, fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(value,
                    style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: AdminTokens.text)),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
