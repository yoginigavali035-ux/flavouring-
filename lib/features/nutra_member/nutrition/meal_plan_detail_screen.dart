import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import '../member_bottom_nav.dart';
import 'nutrition_theme.dart';

/// Shared mobile-friendly Active Meal Plan card used in NutritionScreen and MyMealPlansScreen.
class MealPlanCard extends StatelessWidget {
  final Map<String, dynamic> plan;
  final String metricsDisplay;
  final VoidCallback onViewDetails;

  const MealPlanCard({
    super.key,
    required this.plan,
    required this.onViewDetails,
    this.metricsDisplay = 'both',
  });

  static String formatVersion(dynamic rawVersion) {
    final v = (rawVersion ?? '').toString().trim();
    if (v.isEmpty || v.toLowerCase() == 'null') return '';
    return v.toLowerCase().startsWith('v') ? v : 'v$v';
  }

  static String formatWaterTarget(Map<String, dynamic> plan) {
    final raw = plan['targetWater'] ??
        plan['waterTarget'] ??
        plan['dailyWater'] ??
        plan['waterIntake'];
    if (raw == null) return '';
    final str = raw.toString().trim();
    if (str.isEmpty || str.toLowerCase() == 'null') return '';
    final numVal = double.tryParse(str);
    if (numVal != null) {
      final clean = numVal == numVal.roundToDouble()
          ? numVal.round().toString()
          : numVal.toStringAsFixed(1);
      return '${clean}L';
    }
    return str.toLowerCase().endsWith('l') ? str : '${str}L';
  }

  @override
  Widget build(BuildContext context) {
    final name = (plan['name'] ?? 'Meal Plan').toString().trim();
    final version = formatVersion(plan['version']);
    final status = (plan['status'] ?? 'Active').toString().trim();
    final desc = (plan['description'] ?? '').toString().trim();
    final goal = NutritionTheme.formatMealTypeLabel(
      (plan['goal'] ?? '').toString().replaceAll('_', ' '),
    );
    final hasGoal = (plan['goal'] ?? '').toString().trim().isNotEmpty;

    final cal = NutritionTheme.toInt(plan['targetCalories'] ?? plan['calories']);
    final pro = NutritionTheme.toInt(plan['targetProtein'] ?? plan['protein']);
    final carbs = NutritionTheme.toInt(plan['targetCarbs'] ?? plan['carbs']);
    final fat = NutritionTheme.toInt(
      plan['targetFats'] ?? plan['targetFat'] ?? plan['fats'],
    );
    final water = formatWaterTarget(plan);

    final stats = <Widget>[];
    if (metricsDisplay == 'calories_only') {
      stats.add(_miniStat('$cal kcal', 'Calories'));
    } else if (metricsDisplay == 'protein_only') {
      stats.add(_miniStat('${pro}g', 'Protein'));
    } else {
      stats.addAll([
        _miniStat('$cal', 'kcal'),
        const SizedBox(width: 6),
        _miniStat('${pro}g', 'Protein'),
        const SizedBox(width: 6),
        _miniStat('${carbs}g', 'Carbs'),
        const SizedBox(width: 6),
        _miniStat('${fat}g', 'Fats'),
      ]);
    }
    if (water.isNotEmpty) {
      if (stats.isNotEmpty) stats.add(const SizedBox(width: 6));
      stats.add(_miniStat(water, 'Water'));
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: NutritionTheme.warmWhite,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: NutritionTheme.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: NutritionTheme.paleSage,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.restaurant_menu_rounded,
                  color: NutritionTheme.forestGreen,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name.isEmpty ? 'Meal Plan' : name,
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: NutritionTheme.darkGreenText,
                      ),
                    ),
                    if (version.isNotEmpty || hasGoal) ...[
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          if (version.isNotEmpty)
                            _metaChip(version, NutritionTheme.forestGreen),
                          if (hasGoal)
                            _metaChip('Goal: $goal', NutritionTheme.mutedText),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: NutritionTheme.paleSage,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: NutritionTheme.sageBorder),
                ),
                child: Text(
                  status.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: NutritionTheme.forestGreen,
                  ),
                ),
              ),
            ],
          ),
          if (desc.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              desc,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13.5,
                color: NutritionTheme.mutedText,
                height: 1.4,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(children: stats),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 44,
            child: ElevatedButton.icon(
              onPressed: onViewDetails,
              icon: const Icon(Icons.visibility_outlined, size: 18),
              label: const Text(
                'View Details',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: NutritionTheme.forestGreen,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _metaChip(String label, Color textColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: NutritionTheme.paleSage.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: textColor,
        ),
      ),
    );
  }

  Widget _miniStat(String val, String label) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          decoration: BoxDecoration(
            color: NutritionTheme.paleSage.withValues(alpha: 0.65),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  val,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: NutritionTheme.forestGreen,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: NutritionTheme.mutedText,
                ),
              ),
            ],
          ),
        ),
      );
}

/// Separate detail page for a selected Active Meal Plan showing full metadata,
/// macro/water/duration targets, and complete structured daily meal schedule.
class MealPlanDetailScreen extends StatefulWidget {
  final Map<String, dynamic> plan;
  final String metricsDisplay;

  const MealPlanDetailScreen({
    super.key,
    required this.plan,
    this.metricsDisplay = 'both',
  });

  @override
  State<MealPlanDetailScreen> createState() => _MealPlanDetailScreenState();
}

class _MealPlanDetailScreenState extends State<MealPlanDetailScreen> {
  static const List<String> _mealOrder = [
    'breakfast',
    'morning_snack',
    'lunch',
    'evening_snack',
    'dinner',
    'pre_workout',
    'post_workout',
    'snack',
  ];

  late List<String> _dayKeys;
  String? _selectedDay;

  @override
  void initState() {
    super.initState();
    _dayKeys = _extractDayKeys(widget.plan);
    _selectedDay = _dayKeys.isNotEmpty ? _dayKeys.first : null;
  }

  List<String> _extractDayKeys(Map<String, dynamic> plan) {
    final dm = plan['dailyMeals'];
    if (dm is Map && dm.isNotEmpty && plan['sameMealsForAllDays'] != true) {
      return dm.keys.map((e) => e.toString()).toList();
    }
    return const [];
  }

  List<Map<String, dynamic>> _mealsForSelectedView() {
    List<dynamic> rawList = const [];
    final dm = widget.plan['dailyMeals'];
    if (_selectedDay != null && dm is Map && dm[_selectedDay] is List) {
      rawList = dm[_selectedDay] as List;
    } else if (widget.plan['meals'] is List) {
      rawList = widget.plan['meals'] as List;
    }
    final parsed = rawList
        .whereType<Map>()
        .map((m) => Map<String, dynamic>.from(m))
        .toList();
    parsed.sort((a, b) {
      final ta = NutritionTheme.normalizeMealType(
        (a['mealType'] ?? a['type'] ?? '').toString(),
      );
      final tb = NutritionTheme.normalizeMealType(
        (b['mealType'] ?? b['type'] ?? '').toString(),
      );
      final ia = _mealOrder.indexOf(ta);
      final ib = _mealOrder.indexOf(tb);
      return (ia == -1 ? 99 : ia).compareTo(ib == -1 ? 99 : ib);
    });
    return parsed;
  }

  String _extractClinicName(Map<String, dynamic> plan) {
    final org = plan['organization'];
    final clinic = plan['clinic'];
    return (plan['clinicName'] ??
            plan['organizationName'] ??
            plan['orgName'] ??
            (org is Map ? org['name'] : null) ??
            (clinic is Map ? clinic['name'] : null) ??
            '')
        .toString()
        .trim();
  }

  String _extractCreatorName(Map<String, dynamic> plan) {
    final createdBy = plan['createdBy'];
    final assignedBy = plan['assignedBy'];
    final trainer = plan['trainer'];
    return (plan['creatorName'] ??
            plan['trainerName'] ??
            plan['dietitianName'] ??
            (createdBy is Map ? createdBy['name'] : createdBy) ??
            (assignedBy is Map ? assignedBy['name'] : assignedBy) ??
            (trainer is Map ? trainer['name'] : null) ??
            '')
        .toString()
        .trim();
  }

  String _formatDuration(Map<String, dynamic> plan) {
    final days = plan['durationNumberOfDays'] ?? plan['durationDays'];
    if (days != null && days.toString().trim().isNotEmpty) {
      return '$days days';
    }
    final weeks = plan['durationNumberOfWeeks'] ?? plan['durationWeeks'];
    if (weeks != null && weeks.toString().trim().isNotEmpty) {
      return '$weeks weeks';
    }
    final raw = (plan['duration'] ?? '').toString().trim();
    return raw;
  }

  @override
  Widget build(BuildContext context) {
    final plan = widget.plan;
    final name = (plan['name'] ?? 'Meal Plan').toString().trim();
    final version = MealPlanCard.formatVersion(plan['version']);
    final status = (plan['status'] ?? 'Active').toString().trim();
    final desc = (plan['description'] ?? '').toString().trim();
    final notes = (plan['notes'] ?? '').toString().trim();
    final goalRaw = (plan['goal'] ?? '').toString().trim();
    final goal = NutritionTheme.formatMealTypeLabel(
      goalRaw.replaceAll('_', ' '),
    );
    final clinicName = _extractClinicName(plan);
    final creatorName = _extractCreatorName(plan);
    final duration = _formatDuration(plan);
    final water = MealPlanCard.formatWaterTarget(plan);

    final cal = NutritionTheme.toInt(plan['targetCalories'] ?? plan['calories']);
    final pro = NutritionTheme.toInt(plan['targetProtein'] ?? plan['protein']);
    final carbs = NutritionTheme.toInt(plan['targetCarbs'] ?? plan['carbs']);
    final fat = NutritionTheme.toInt(
      plan['targetFats'] ?? plan['targetFat'] ?? plan['fats'],
    );
    final activeDays = (plan['activeDays'] as List?)
            ?.map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList() ??
        const <String>[];

    final meals = _mealsForSelectedView();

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
          'Meal plan details',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 20,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          // Overview Card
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
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name.isEmpty ? 'Meal Plan' : name,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: NutritionTheme.darkGreenText,
                            ),
                          ),
                          if (version.isNotEmpty || goalRaw.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                if (version.isNotEmpty)
                                  _tag(version, NutritionTheme.forestGreen),
                                if (goalRaw.isNotEmpty)
                                  _tag('Goal: $goal', NutritionTheme.mutedText),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: NutritionTheme.paleSage,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: NutritionTheme.sageBorder),
                      ),
                      child: Text(
                        status.toUpperCase(),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: NutritionTheme.forestGreen,
                        ),
                      ),
                    ),
                  ],
                ),
                if (clinicName.isNotEmpty || creatorName.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Divider(color: Color(BrandHex.tint5)),
                  const SizedBox(height: 8),
                  if (clinicName.isNotEmpty)
                    _infoRow(
                      Icons.local_hospital_outlined,
                      'Clinic',
                      clinicName,
                    ),
                  if (creatorName.isNotEmpty)
                    _infoRow(
                      Icons.person_outline_rounded,
                      'Created by',
                      creatorName,
                    ),
                ],
                if (desc.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    desc,
                    style: const TextStyle(
                      fontSize: 14,
                      color: NutritionTheme.mutedText,
                      height: 1.45,
                    ),
                  ),
                ],
                if (notes.isNotEmpty && notes != desc) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: NutritionTheme.paleMintCard,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      notes,
                      style: const TextStyle(
                        fontSize: 13,
                        color: NutritionTheme.darkGreenText,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Targets & Duration Card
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
                  'Daily targets & duration',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: NutritionTheme.darkGreenText,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (widget.metricsDisplay != 'protein_only')
                      _targetTile('Calories', '$cal kcal'),
                    if (widget.metricsDisplay != 'calories_only')
                      _targetTile('Protein', '${pro}g'),
                    if (widget.metricsDisplay == 'both') ...[
                      _targetTile('Carbohydrates', '${carbs}g'),
                      _targetTile('Fats', '${fat}g'),
                    ],
                    if (water.isNotEmpty) _targetTile('Water', water),
                    if (duration.isNotEmpty) _targetTile('Duration', duration),
                  ],
                ),
                if (activeDays.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: activeDays
                        .map((d) => _tag(d, NutritionTheme.forestGreen))
                        .toList(),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 18),

          // Schedule Heading + Per-day Switcher
          const Text(
            'Nutrition schedule',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: NutritionTheme.darkGreenText,
            ),
          ),
          if (_dayKeys.isNotEmpty) ...[
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _dayKeys.map((day) {
                  final selected = _selectedDay == day;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(day),
                      selected: selected,
                      selectedColor: NutritionTheme.forestGreen,
                      backgroundColor: NutritionTheme.warmWhite,
                      side: BorderSide(
                        color: selected
                            ? NutritionTheme.forestGreen
                            : NutritionTheme.cardBorder,
                      ),
                      labelStyle: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: selected
                            ? Colors.white
                            : NutritionTheme.darkGreenText,
                      ),
                      onSelected: (_) => setState(() => _selectedDay = day),
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
          const SizedBox(height: 12),

          if (meals.isEmpty)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: NutritionTheme.warmWhite,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: NutritionTheme.cardBorder),
              ),
              child: const Text(
                'No meals scheduled in this plan.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  color: NutritionTheme.mutedText,
                ),
              ),
            )
          else
            ...meals.map(_buildMealSectionCard),
        ],
      ),
    );
  }

  Widget _buildMealSectionCard(Map<String, dynamic> meal) {
    final mealType = NutritionTheme.formatMealTypeLabel(
      (meal['mealType'] ?? meal['type'] ?? 'Meal').toString(),
    );
    final time = (meal['time'] ?? '').toString().trim();
    final items = (meal['items'] as List?)
            ?.whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList() ??
        const <Map<String, dynamic>>[];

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
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: NutritionTheme.paleSage,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  mealType,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: NutritionTheme.forestGreen,
                  ),
                ),
              ),
              if (time.isNotEmpty) ...[
                const SizedBox(width: 10),
                Text(
                  time,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: NutritionTheme.mutedText,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          if (items.isEmpty)
            const Text(
              'No food items listed.',
              style: TextStyle(fontSize: 13, color: NutritionTheme.mutedText),
            )
          else
            ...items.asMap().entries.map((entry) {
              final idx = entry.key;
              final item = entry.value;
              final itemName =
                  (item['name'] ?? item['item'] ?? item['foodName'] ?? 'Food item')
                      .toString()
                      .trim();
              final quantity =
                  (item['quantity'] ?? item['amount'] ?? item['serving'] ?? '')
                      .toString()
                      .trim();
              final itemCal = NutritionTheme.toInt(item['calories']);
              final itemPro = NutritionTheme.toInt(item['protein']);
              final itemCarbs = NutritionTheme.toInt(item['carbs']);
              final itemFat =
                  NutritionTheme.toInt(item['fats'] ?? item['fat']);
              final itemNotes = (item['notes'] ?? '').toString().trim();

              return Container(
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  border: idx == items.length - 1
                      ? null
                      : const Border(
                          bottom: BorderSide(color: Color(BrandHex.tint5)),
                        ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 6, right: 8),
                          child: Icon(
                            Icons.circle,
                            size: 6,
                            color: NutritionTheme.forestGreen,
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                itemName,
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                  color: NutritionTheme.darkGreenText,
                                ),
                              ),
                              if (quantity.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Text(
                                    quantity,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      color: NutritionTheme.mutedText,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (widget.metricsDisplay != 'protein_only')
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: NutritionTheme.paleSage.withValues(
                                alpha: 0.65,
                              ),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '$itemCal kcal',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: NutritionTheme.forestGreen,
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (widget.metricsDisplay == 'both' &&
                        (itemPro > 0 || itemCarbs > 0 || itemFat > 0))
                      Padding(
                        padding: const EdgeInsets.only(left: 14, top: 4),
                        child: Text(
                          'Protein ${itemPro}g · Carbs ${itemCarbs}g · Fats ${itemFat}g',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: NutritionTheme.mutedText,
                          ),
                        ),
                      ),
                    if (itemNotes.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(left: 14, top: 3),
                        child: Text(
                          itemNotes,
                          style: const TextStyle(
                            fontSize: 12,
                            fontStyle: FontStyle.italic,
                            color: NutritionTheme.mutedText,
                          ),
                        ),
                      ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _tag(String label, Color textColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: NutritionTheme.paleSage.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: textColor,
        ),
      ),
    );
  }

  Widget _infoRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Icon(icon, size: 16, color: NutritionTheme.forestGreen),
          const SizedBox(width: 8),
          Text(
            '$label: ',
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: NutritionTheme.darkGreenText,
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 13,
                color: NutritionTheme.mutedText,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _targetTile(String label, String value) {
    return Container(
      constraints: const BoxConstraints(minWidth: 96),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: NutritionTheme.paleSage.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: NutritionTheme.forestGreen,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: NutritionTheme.mutedText,
            ),
          ),
        ],
      ),
    );
  }
}
