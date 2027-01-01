import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../meal_plans_helpers.dart';
import '../meal_plans_theme.dart';
import 'meal_ui_controls.dart';

typedef MealPdfDownloadHandler =
    Future<void> Function(
      Map<String, dynamic> plan, {
      String? memberName,
      String? memberEmail,
    });

typedef AssignmentDeleteHandler =
    Future<bool> Function(Map<String, dynamic> assignment);

/// Full-screen detail view for both Library plans ("View details") and
/// Assigned plans ("Open plan"), clearly distinguishing configured protein
/// targets from protein calculated from food items.
class PlanDetailScreen extends StatefulWidget {
  final Map<String, dynamic> plan;
  final List<dynamic> foodLibrary;
  final bool isTrainer;
  final List<Map<String, dynamic>>? assignedMembers;
  final MealPdfDownloadHandler onDownloadPdf;
  final void Function(Map<String, dynamic> mealBlock)? onCopyMealBlock;
  final AssignmentDeleteHandler? onRemoveAssignment;

  const PlanDetailScreen({
    super.key,
    required this.plan,
    this.foodLibrary = const [],
    this.isTrainer = false,
    this.assignedMembers,
    required this.onDownloadPdf,
    this.onCopyMealBlock,
    this.onRemoveAssignment,
  });

  @override
  State<PlanDetailScreen> createState() => _PlanDetailScreenState();
}

class _PlanDetailScreenState extends State<PlanDetailScreen> {
  String _selectedDay = '';
  bool _downloading = false;
  late List<Map<String, dynamic>> _members;
  final Set<String> _removingIds = <String>{};

  @override
  void initState() {
    super.initState();
    _members = List<Map<String, dynamic>>.from(
      widget.assignedMembers ?? const [],
    );
    final activeDays = _activeDays;
    if (activeDays.isNotEmpty) {
      _selectedDay = activeDays.first;
    } else if (widget.plan['dailyMeals'] is Map &&
        (widget.plan['dailyMeals'] as Map).isNotEmpty) {
      _selectedDay = (widget.plan['dailyMeals'] as Map).keys.first.toString();
    }
  }

  List<String> get _activeDays {
    final raw = widget.plan['activeDays'];
    if (raw is List) {
      return raw
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }
    return [];
  }

  List<Map<String, dynamic>> get _mealsForDisplay {
    final p = widget.plan;
    if (p['sameMealsForAllDays'] == false && p['dailyMeals'] is Map) {
      final dm = p['dailyMeals'] as Map;
      final list = dm[_selectedDay];
      if (list is List) return sortMealBlocksByTime(list);
      return [];
    }
    return sortMealBlocksByTime(
      p['meals'] is List ? p['meals'] as List : const [],
    );
  }

  List<String> _stringList(dynamic raw) {
    if (raw is List) {
      return raw
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }
    final str = (raw ?? '').toString().trim();
    if (str.isEmpty) return [];
    return str
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  static String _memberName(Map<String, dynamic> member) =>
      (member['memberName'] ?? member['assignedTo'] ?? 'Unknown Member')
          .toString();

  static String _memberEmail(Map<String, dynamic> member) {
    final details = member['memberDetails'];
    return (member['memberEmail'] ??
            (details is Map ? details['email'] : null) ??
            '')
        .toString()
        .trim();
  }

  /// The plan record to print for [member]. Every assignment is its own copy
  /// of the plan, and `widget.plan` is only the first copy of the group, so
  /// printing that one would put the first member's details on every PDF.
  Map<String, dynamic> _planForPdf(Map<String, dynamic>? member) {
    final own = member?['planData'];
    return <String, dynamic>{
      ...(own is Map ? Map<String, dynamic>.from(own) : widget.plan),
      'memberDetails': member?['memberDetails'],
    };
  }

  /// App bar download. A plan shared by several members has one PDF per
  /// member, so ask whose it is.
  Future<void> _downloadFromAppBar() async {
    if (_members.length <= 1) return _download(_members.firstOrNull);
    final picked = await showMealSelectSheet(
      context,
      title: 'Download PDF for',
      options: [
        for (var i = 0; i < _members.length; i++)
          MealSelectOption(
            '$i',
            _memberName(_members[i]),
            subtitle: _memberEmail(_members[i]),
          ),
      ],
      selected: '',
    );
    final index = int.tryParse(picked ?? '');
    if (index == null || !mounted) return;
    await _download(_members[index]);
  }

  Future<void> _download(Map<String, dynamic>? member) async {
    if (_downloading) return;
    setState(() => _downloading = true);
    try {
      await widget.onDownloadPdf(
        _planForPdf(member),
        memberName: member == null ? null : _memberName(member),
        memberEmail: member == null ? null : _memberEmail(member),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('PDF download failed: $e'),
            backgroundColor: MealPlansTheme.danger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  Future<void> _openExternalUrl(String rawUrl) async {
    final resolved = resolveAttachmentUrl(rawUrl) ?? rawUrl.trim();
    final uri = Uri.tryParse(resolved);
    if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https')) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Invalid guide URL')));
      }
      return;
    }
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open link on device')),
      );
    }
  }

  Future<void> _confirmAndRemove(Map<String, dynamic> assignment) async {
    if (widget.onRemoveAssignment == null) return;
    final id =
        (assignment['recordId'] ??
                assignment['id'] ??
                assignment['_id'] ??
                assignment['planId'] ??
                '')
            .toString()
            .trim();
    final memberName =
        (assignment['memberName'] ?? assignment['assignedTo'] ?? 'Member')
            .toString();
    final planName = (widget.plan['name'] ?? 'this plan').toString();

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove Assignment'),
        content: Text(
          'Remove "$planName" from $memberName?\nRecord ID: ${id.isNotEmpty ? id : 'unknown'}',
        ),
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
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    setState(() => _removingIds.add(id));
    final removed = await widget.onRemoveAssignment!(assignment);
    if (!mounted) return;
    setState(() {
      _removingIds.remove(id);
      if (removed) {
        _members.removeWhere(
          (m) =>
              (m['recordId'] ?? m['id'] ?? m['_id'] ?? m['planId'] ?? '')
                  .toString() ==
              id,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final plan = widget.plan;
    final name = (plan['name'] ?? 'Meal Plan').toString();
    final creator = (plan['creatorName'] ?? '').toString().trim();
    final goal = humanizeMealPlanGoal(plan['goal']);
    final desc = (plan['description'] ?? '').toString().trim();
    final instructions = (plan['notes'] ?? '').toString().trim();
    final attachedUrl = resolveAttachmentUrl(plan['attachedFile']);
    final restrictions = _stringList(plan['dietaryRestrictions']);
    final supplements = _stringList(plan['supplements']);

    final activeDays = _activeDays;
    final isPerDay =
        plan['sameMealsForAllDays'] == false && activeDays.isNotEmpty;
    final meals = _mealsForDisplay;

    final targetCal = parseMealNum(plan['targetCalories']);
    final plannedCal = calcPlannedItemCalories(
      extractRepresentativeMeals(plan),
    );
    final configuredProtein = configuredTargetProtein(plan);
    final calculatedProtein = calculatedProteinFromPlan(
      plan,
      foodLibrary: widget.foodLibrary,
    );
    final calculatedMacros = calcMealsMacroTotals(
      extractRepresentativeMeals(plan),
      foodLibrary: widget.foodLibrary,
    );
    final displayCarbs = calculatedMacros.carbs > 0
        ? calculatedMacros.carbs
        : parseMealNum(plan['targetCarbs']);
    final displayFats = calculatedMacros.fats > 0
        ? calculatedMacros.fats
        : parseMealNum(plan['targetFats']);
    final water = parseMealNum(plan['targetWater'] ?? 3);
    final totalDays =
        plan['durationNumberOfDays'] ?? plan['durationNumberOfWeeks'] ?? 28;
    final daysPerWeek =
        plan['durationDaysPerWeek'] ??
        (activeDays.isNotEmpty ? activeDays.length : 7);

    return Scaffold(
      backgroundColor: MealPlansTheme.warmOffWhite,
      appBar: AppBar(
        backgroundColor: MealPlansTheme.forestGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(
          name,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: 'Download PDF',
            onPressed: _downloading ? null : _downloadFromAppBar,
            icon: _downloading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.download_outlined),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          // Title & metadata summary card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: MealPlansTheme.cardDecoration(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: MealPlansTheme.darkText,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (creator.isNotEmpty)
                      Text(
                        'by $creator',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: MealPlansTheme.mutedText,
                        ),
                      ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: MealPlansTheme.paleSage,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        goal,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: MealPlansTheme.forestGreen,
                        ),
                      ),
                    ),
                  ],
                ),
                if (desc.isNotEmpty && desc != 'No directive details.') ...[
                  const SizedBox(height: 12),
                  const Text(
                    'Instructions & Notes',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: MealPlansTheme.darkText,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    desc,
                    style: const TextStyle(
                      fontSize: 13,
                      color: MealPlansTheme.mutedText,
                      height: 1.4,
                    ),
                  ),
                ],
                if (instructions.isNotEmpty && instructions != desc) ...[
                  const SizedBox(height: 8),
                  Text(
                    instructions,
                    style: const TextStyle(
                      fontSize: 13,
                      color: MealPlansTheme.mutedText,
                      height: 1.4,
                    ),
                  ),
                ],
                if (attachedUrl != null) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () => _openExternalUrl(attachedUrl),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: MealPlansTheme.forestGreen,
                      side: const BorderSide(color: MealPlansTheme.sageBorder),
                    ),
                    icon: const Icon(Icons.attach_file_rounded, size: 17),
                    label: const Text('Open attached guide'),
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 14),

          // Nutrition Summary Card (distinguishing configured protein vs calculated from foods)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: MealPlansTheme.cardDecoration(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Nutrition Summary',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: MealPlansTheme.darkText,
                  ),
                ),
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final twoCols = constraints.maxWidth >= 280;
                    final tileW = twoCols
                        ? (constraints.maxWidth - 10) / 2
                        : constraints.maxWidth;
                    return Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        _summaryMetricTile(
                          width: tileW,
                          label: 'Protein Target (configured)',
                          value: configuredProtein > 0
                              ? '${formatNutritionNum(configuredProtein)} g'
                              : 'Not set',
                          bg: MealPlansTheme.paleSage,
                          fg: MealPlansTheme.forestGreen,
                        ),
                        _summaryMetricTile(
                          width: tileW,
                          label: 'Protein from Foods (calculated)',
                          value: '${formatNutritionNum(calculatedProtein)} g',
                          bg: MealPlansTheme.proteinBg,
                          fg: MealPlansTheme.proteinFg,
                        ),
                        _summaryMetricTile(
                          width: tileW,
                          label: 'Target Calories',
                          value: targetCal > 0
                              ? '${formatNutritionNum(targetCal)} kcal'
                              : 'Not set',
                          bg: MealPlansTheme.kcalBg,
                          fg: MealPlansTheme.kcalFg,
                        ),
                        _summaryMetricTile(
                          width: tileW,
                          label: 'Planned Meal Calories',
                          value: '${formatNutritionNum(plannedCal)} kcal',
                          bg: MealPlansTheme.badgeSage,
                          fg: MealPlansTheme.darkText,
                        ),
                        _summaryMetricTile(
                          width: tileW,
                          label: 'Carbs / Fats',
                          value:
                              '${formatNutritionNum(displayCarbs)} g / ${formatNutritionNum(displayFats)} g',
                          bg: MealPlansTheme.carbsBg,
                          fg: MealPlansTheme.carbsFg,
                        ),
                        _summaryMetricTile(
                          width: tileW,
                          label: 'Water Target',
                          value: '${formatNutritionNum(water)} L/day',
                          bg: MealPlansTheme.badgeSage,
                          fg: MealPlansTheme.darkText,
                        ),
                        _summaryMetricTile(
                          width: tileW,
                          label: 'Duration',
                          value: '$daysPerWeek days/wk · $totalDays days',
                          bg: MealPlansTheme.badgeSage,
                          fg: MealPlansTheme.darkText,
                        ),
                      ],
                    );
                  },
                ),
                if (activeDays.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: activeDays
                        .map(
                          (d) => Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: MealPlansTheme.badgeSage,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              d,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: MealPlansTheme.forestGreen,
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ],
                if (restrictions.isNotEmpty || supplements.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  if (restrictions.isNotEmpty) ...[
                    const Text(
                      'Dietary Restrictions',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: MealPlansTheme.darkText,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: restrictions
                          .map(
                            (r) => Chip(
                              label: Text(
                                r,
                                style: const TextStyle(fontSize: 11.5),
                              ),
                              backgroundColor: MealPlansTheme.fatBg,
                              side: BorderSide.none,
                              visualDensity: VisualDensity.compact,
                            ),
                          )
                          .toList(),
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (supplements.isNotEmpty) ...[
                    const Text(
                      'Supplements',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: MealPlansTheme.darkText,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: supplements
                          .map(
                            (s) => Chip(
                              label: Text(
                                s,
                                style: const TextStyle(fontSize: 11.5),
                              ),
                              backgroundColor: MealPlansTheme.carbsBg,
                              side: BorderSide.none,
                              visualDensity: VisualDensity.compact,
                            ),
                          )
                          .toList(),
                    ),
                  ],
                ],
              ],
            ),
          ),

          if (widget.assignedMembers != null) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: MealPlansTheme.cardDecoration(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Members on this plan (${_members.length})',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: MealPlansTheme.darkText,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (_members.isEmpty)
                    const Text(
                      'No members assigned.',
                      style: TextStyle(color: MealPlansTheme.mutedText),
                    )
                  else
                    for (final member in _members)
                      _memberAssignmentTile(member),
                ],
              ),
            ),
          ],

          const SizedBox(height: 16),

          // Day switcher for per-day plans
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Daily Meals',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: MealPlansTheme.darkText,
                  ),
                ),
              ),
            ],
          ),
          if (isPerDay) ...[
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: activeDays.map((day) {
                  final selected = _selectedDay == day;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(day),
                      selected: selected,
                      selectedColor: MealPlansTheme.forestGreen,
                      labelStyle: TextStyle(
                        color: selected
                            ? Colors.white
                            : MealPlansTheme.darkText,
                        fontWeight: FontWeight.w700,
                      ),
                      onSelected: (_) => setState(() => _selectedDay = day),
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
          const SizedBox(height: 10),

          if (meals.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: MealPlansTheme.cardDecoration(),
              alignment: Alignment.center,
              child: const Text(
                'No meals configured for this schedule.',
                style: TextStyle(color: MealPlansTheme.mutedText),
              ),
            )
          else
            for (final meal in meals) _mealBlockCard(meal),
        ],
      ),
    );
  }

  Widget _summaryMetricTile({
    required double width,
    required String label,
    required String value,
    required Color bg,
    required Color fg,
  }) {
    return Container(
      width: width,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: fg.withValues(alpha: 0.85),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }

  Widget _memberAssignmentTile(Map<String, dynamic> member) {
    final recordId =
        (member['recordId'] ??
                member['id'] ??
                member['_id'] ??
                member['planId'] ??
                '')
            .toString();
    final memberName = _memberName(member);
    final assignedDate = (member['assignedDate'] ?? '').toString().trim();
    final isRemoving = _removingIds.contains(recordId);

    return Container(
      key: ValueKey('detail_assign_$recordId'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: MealPlansTheme.warmOffWhite,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: MealPlansTheme.sageBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  memberName,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: MealPlansTheme.darkText,
                  ),
                ),
                if (assignedDate.isNotEmpty)
                  Text(
                    'Assigned on $assignedDate',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: MealPlansTheme.mutedText,
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Download PDF for $memberName',
            icon: const Icon(
              Icons.download_outlined,
              color: MealPlansTheme.forestGreen,
              size: 20,
            ),
            onPressed: _downloading ? null : () => _download(member),
          ),
          if (!widget.isTrainer && widget.onRemoveAssignment != null)
            IconButton(
              tooltip: 'Remove assignment for $memberName',
              icon: isRemoving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(
                      Icons.delete_outline_rounded,
                      color: MealPlansTheme.danger,
                      size: 20,
                    ),
              onPressed: isRemoving ? null : () => _confirmAndRemove(member),
            ),
        ],
      ),
    );
  }

  Widget _mealBlockCard(Map<String, dynamic> meal) {
    final summary = calcMealNutritionSummary(
      meal,
      foodLibrary: widget.foodLibrary,
    );
    final items = meal['items'] is List
        ? (meal['items'] as List).whereType<Map>().toList()
        : const <Map>[];
    final mealType = (meal['mealType'] ?? 'MEAL').toString();
    final time = (meal['time'] ?? '').toString().trim();

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: MealPlansTheme.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: MealPlansTheme.paleSage,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        mealTypeLabel(mealType),
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: MealPlansTheme.forestGreen,
                        ),
                      ),
                    ),
                    if (time.isNotEmpty)
                      Text(
                        time,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: MealPlansTheme.mutedText,
                        ),
                      ),
                  ],
                ),
              ),
              if (widget.onCopyMealBlock != null)
                TextButton.icon(
                  onPressed: () {
                    widget.onCopyMealBlock!(meal);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Meal block copied for pasting'),
                      ),
                    );
                  },
                  icon: const Icon(Icons.copy_outlined, size: 15),
                  label: const Text('Copy meal'),
                  style: TextButton.styleFrom(
                    foregroundColor: MealPlansTheme.forestGreen,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _miniTag(
                '${formatNutritionNum(summary.calories)} kcal',
                MealPlansTheme.kcalBg,
                MealPlansTheme.kcalFg,
              ),
              _miniTag(
                'Protein ${formatNutritionNum(summary.protein)}g',
                MealPlansTheme.proteinBg,
                MealPlansTheme.proteinFg,
              ),
              _miniTag(
                'Carbs ${formatNutritionNum(summary.carbs)}g',
                MealPlansTheme.carbsBg,
                MealPlansTheme.carbsFg,
              ),
              _miniTag(
                'Fat ${formatNutritionNum(summary.fats)}g',
                MealPlansTheme.fatBg,
                MealPlansTheme.fatFg,
              ),
            ],
          ),
          const Divider(height: 20, color: MealPlansTheme.sageBorder),
          for (final item in items) _foodItemRow(item),
        ],
      ),
    );
  }

  Widget _foodItemRow(Map item) {
    final p = resolveItemMacro(
      item,
      'protein',
      foodLibrary: widget.foodLibrary,
    );
    final c = resolveItemMacro(item, 'carbs', foodLibrary: widget.foodLibrary);
    final f = resolveItemMacro(item, 'fats', foodLibrary: widget.foodLibrary);
    final qty = (item['quantity'] ?? '').toString().trim();
    final cal = formatNutritionNum(parseMealNum(item['calories']));
    final notes = (item['notes'] ?? '').toString().trim();
    final link = (item['link'] ?? '').toString().trim();
    final alts = item['alternatives'] is List
        ? (item['alternatives'] as List).whereType<Map>().toList()
        : const <Map>[];

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  (item['name'] ?? '').toString(),
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: MealPlansTheme.darkText,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${qty.isNotEmpty ? '$qty · ' : ''}$cal kcal',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: MealPlansTheme.forestGreen,
                ),
              ),
            ],
          ),
          if (p > 0 || c > 0 || f > 0)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                'Protein ${formatNutritionNum(p)}g · Carbs ${formatNutritionNum(c)}g · Fat ${formatNutritionNum(f)}g',
                style: const TextStyle(
                  fontSize: 11.5,
                  color: MealPlansTheme.mutedText,
                ),
              ),
            ),
          if (notes.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                notes,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: MealPlansTheme.mutedText,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          if (link.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: InkWell(
                onTap: () => _openExternalUrl(link),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.link_rounded,
                      size: 14,
                      color: MealPlansTheme.forestGreen,
                    ),
                    SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        'Open recipe / guide',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: MealPlansTheme.forestGreen,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (alts.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 12, top: 6),
              child: Container(
                padding: const EdgeInsets.only(left: 10),
                decoration: const BoxDecoration(
                  border: Border(
                    left: BorderSide(color: MealPlansTheme.kcalFg, width: 2),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: alts.map((alt) {
                    final ap = resolveItemMacro(
                      alt,
                      'protein',
                      foodLibrary: widget.foodLibrary,
                    );
                    final ac = resolveItemMacro(
                      alt,
                      'carbs',
                      foodLibrary: widget.foodLibrary,
                    );
                    final af = resolveItemMacro(
                      alt,
                      'fats',
                      foodLibrary: widget.foodLibrary,
                    );
                    final altQty = (alt['quantity'] ?? '').toString().trim();
                    final altCal = formatNutritionNum(
                      parseMealNum(alt['calories']),
                    );
                    final altLink = (alt['link'] ?? '').toString().trim();
                    final altNotes = (alt['notes'] ?? '').toString().trim();
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Text(
                                  'or ${alt['name'] ?? ''}',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    fontStyle: FontStyle.italic,
                                    color: MealPlansTheme.kcalFg,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '${altQty.isNotEmpty ? '$altQty · ' : ''}$altCal kcal',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: MealPlansTheme.kcalFg,
                                ),
                              ),
                            ],
                          ),
                          if (ap > 0 || ac > 0 || af > 0)
                            Text(
                              'Protein ${formatNutritionNum(ap)}g · Carbs ${formatNutritionNum(ac)}g · Fat ${formatNutritionNum(af)}g',
                              style: const TextStyle(
                                fontSize: 11,
                                color: MealPlansTheme.mutedText,
                              ),
                            ),
                          if (altNotes.isNotEmpty)
                            Text(
                              altNotes,
                              style: const TextStyle(
                                fontSize: 11,
                                fontStyle: FontStyle.italic,
                                color: MealPlansTheme.mutedText,
                              ),
                            ),
                          if (altLink.isNotEmpty)
                            InkWell(
                              onTap: () => _openExternalUrl(altLink),
                              child: const Text(
                                'Open recipe link',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: MealPlansTheme.kcalFg,
                                  decoration: TextDecoration.underline,
                                ),
                              ),
                            ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _miniTag(String text, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fg),
      ),
    );
  }
}
