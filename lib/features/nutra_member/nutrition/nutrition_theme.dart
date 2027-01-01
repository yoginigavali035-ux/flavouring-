import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/constants/api_constants.dart';

typedef ActiveMealPlansFetcher = Future<List<dynamic>> Function();
typedef DayMealsFetcher = Future<List<dynamic>> Function(String dateKey);
typedef RecipesFetcher = Future<List<dynamic>> Function();
typedef MealHistoryFetcher = Future<List<dynamic>> Function(int year, int month);
typedef NutritionGoalsFetcher = Future<Map<String, dynamic>?> Function();
typedef MealLogSaver = Future<Map<String, dynamic>?> Function(
  Map<String, dynamic> payload, {
  XFile? photo,
});
typedef MealImagePicker = Future<XFile?> Function(ImageSource source);

/// Shared Nutricare Clinic theme tokens and helpers for the member Nutrition flow.
class NutritionTheme {
  static const Color forestGreen = Color(BrandHex.primary);
  static const Color warmIvory = Color(0xFFF8F8F2);
  static const Color warmWhite = Color(0xFFFCFDF9);
  static const Color darkGreenText = Color(BrandHex.ink);
  static const Color mutedText = Color(BrandHex.inkMuted);
  static const Color paleSage = Color(BrandHex.tint1);
  static const Color tabTrackBg = Color(BrandHex.tint1);
  static const Color paleMintCard = Color(BrandHex.tint9);
  static const Color sageBorder = Color(BrandHex.tint8);
  static const Color cardBorder = Color(BrandHex.tint6);
  static const Color selectedCardBg = Color(BrandHex.tint9);
  static const Color barFill = Color(0xFF65A30D);
  static const Color barTrack = Color(BrandHex.tint1);
  static const Color errorBg = Color(0xFFFEE2E2);
  static const Color errorBorder = Color(0xFFFCA5A5);
  static const Color errorText = Color(0xFFB91C1C);

  static String toDateKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static String formatShortDate(DateTime d) =>
      DateFormat('EEE, d MMM').format(d);

  static String formatCount(int val) => NumberFormat('#,##0').format(val);

  static int toInt(dynamic value, {int fallback = 0}) {
    if (value == null) return fallback;
    if (value is num) return value.round();
    final parsed = double.tryParse(value.toString().trim());
    return parsed?.round() ?? fallback;
  }

  static String resolveImageUrl(dynamic raw) {
    if (raw == null) return '';
    final str = raw.toString().trim();
    if (str.isEmpty || str.toLowerCase() == 'null') return '';
    if (str.startsWith('http://') ||
        str.startsWith('https://') ||
        str.startsWith('data:')) {
      return str;
    }
    final base = ApiConstants.imageBaseUrl.replaceAll(RegExp(r'/+$'), '');
    final cleaned = str.replaceAll(RegExp(r'^/+'), '');
    return '$base/$cleaned';
  }

  static String extractImageUrl(Map<String, dynamic> map) {
    return resolveImageUrl(
      map['imageUrl'] ??
          map['photoUrl'] ??
          map['alternativeFoodPhotoUrl'] ??
          map['photo'] ??
          map['image'] ??
          map['thumbnail'],
    );
  }

  static List<dynamic> extractListResponse(dynamic body) {
    if (body is List) return List<dynamic>.from(body);
    if (body is Map) {
      final raw = body['data'] ??
          body['plans'] ??
          body['mealPlans'] ??
          body['meals'] ??
          body['logs'] ??
          body['recipes'] ??
          body['result'];
      if (raw is List) return List<dynamic>.from(raw);
      if (raw != null) return [raw];
    }
    return const [];
  }

  static String normalizeMealType(String raw) {
    final t = raw.toLowerCase().trim().replaceAll(' ', '_');
    const allowed = [
      'breakfast',
      'morning_snack',
      'lunch',
      'evening_snack',
      'dinner',
      'pre_workout',
      'post_workout',
      'snack',
    ];
    if (allowed.contains(t)) return t;
    if (t.contains('breakfast')) return 'breakfast';
    if (t.contains('morning')) return 'morning_snack';
    if (t.contains('lunch')) return 'lunch';
    if (t.contains('evening')) return 'evening_snack';
    if (t.contains('dinner')) return 'dinner';
    if (t.contains('pre')) return 'pre_workout';
    if (t.contains('post')) return 'post_workout';
    return 'snack';
  }

  static String formatMealTypeLabel(String raw) {
    final cleaned = raw.trim().replaceAll('_', ' ');
    if (cleaned.isEmpty) return 'Meal';
    return cleaned
        .split(RegExp(r'\s+'))
        .map((w) => w.isEmpty
            ? ''
            : '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}')
        .join(' ');
  }

  /// Combines recipe lists and removes duplicates by existing recipe ID
  /// (`_id` or `id`) while preserving distinct recipes.
  static List<Map<String, dynamic>> mergeUniqueRecipes(
    List<dynamic> primary,
    List<dynamic> secondary,
  ) {
    final List<Map<String, dynamic>> out = [];
    final Set<String> seenIds = {};
    final Set<String> seenFallback = {};

    void ingest(List<dynamic> source) {
      for (final item in source) {
        if (item is! Map) continue;
        final map = Map<String, dynamic>.from(item);
        final id = (map['_id'] ?? map['id'])?.toString().trim() ?? '';
        if (id.isNotEmpty) {
          if (seenIds.contains(id)) continue;
          seenIds.add(id);
          out.add(map);
        } else {
          final title = (map['title'] ?? map['name'] ?? '')
              .toString()
              .toLowerCase()
              .trim();
          final cal = toInt(map['calories']);
          final fallbackKey = '$title|$cal';
          if (title.isEmpty || seenFallback.contains(fallbackKey)) continue;
          seenFallback.add(fallbackKey);
          out.add(map);
        }
      }
    }

    ingest(primary);
    ingest(secondary);
    return out;
  }

  /// Extracts assigned meal slots for [selectedDate] from active meal plans.
  static List<AssignedMealSlot> mealsForDate(
    List<dynamic> plans,
    DateTime selectedDate,
  ) {
    final String fullDay = DateFormat('EEEE').format(selectedDate).toLowerCase();
    final String shortDay = DateFormat('EEE').format(selectedDate).toLowerCase();
    final List<AssignedMealSlot> slots = [];

    for (final rawPlan in plans) {
      if (rawPlan is! Map) continue;
      final plan = Map<String, dynamic>.from(rawPlan);
      final planId = (plan['_id'] ?? plan['id'] ?? plan['name'] ?? '').toString();
      final planName = (plan['name'] ?? 'Meal Plan').toString();

      List<dynamic> dayMeals = const [];
      final dailyMeals = plan['dailyMeals'];
      final bool perDay =
          plan['sameMealsForAllDays'] == false && dailyMeals is Map;

      if (dailyMeals is Map && (perDay || dailyMeals.isNotEmpty)) {
        for (final entry in dailyMeals.entries) {
          final k = entry.key.toString().trim().toLowerCase();
          if (k == fullDay ||
              k == shortDay ||
              k.startsWith(shortDay) ||
              fullDay.startsWith(k)) {
            if (entry.value is List) {
              dayMeals = List<dynamic>.from(entry.value as List);
            }
            break;
          }
        }
        // Fallback to flat meals only when sameMealsForAllDays is not false
        if (dayMeals.isEmpty &&
            plan['sameMealsForAllDays'] != false &&
            plan['meals'] is List) {
          dayMeals = List<dynamic>.from(plan['meals'] as List);
        }
      } else if (plan['meals'] is List) {
        dayMeals = List<dynamic>.from(plan['meals'] as List);
      }

      for (int mi = 0; mi < dayMeals.length; mi++) {
        final rawMeal = dayMeals[mi];
        if (rawMeal is! Map) continue;
        final meal = Map<String, dynamic>.from(rawMeal);
        final mealType = (meal['mealType'] ?? meal['type'] ?? 'Meal').toString();
        final time = (meal['time'] ?? '').toString();
        final rawItems = (meal['items'] as List?) ?? const [];

        final List<AssignedMealItem> items = [];
        for (final rawItem in rawItems) {
          if (rawItem is! Map) continue;
          final item = Map<String, dynamic>.from(rawItem);
          final itemName =
              (item['name'] ?? item['item'] ?? item['title'] ?? 'Food Item')
                  .toString()
                  .trim();
          items.add(
            AssignedMealItem(
              name: itemName.isEmpty ? 'Food Item' : itemName,
              quantity: (item['quantity'] ?? '').toString().trim(),
              calories: toInt(item['calories']),
              protein: toInt(item['protein']),
              carbs: toInt(item['carbs']),
              fat: toInt(item['fat'] ?? item['fats']),
              imageUrl: extractImageUrl(item),
            ),
          );
        }

        if (items.isEmpty) {
          final fallbackName =
              (meal['name'] ?? meal['title'] ?? '').toString().trim();
          if (fallbackName.isNotEmpty) {
            items.add(
              AssignedMealItem(
                name: fallbackName,
                quantity: (meal['quantity'] ?? '').toString().trim(),
                calories: toInt(meal['calories']),
                protein: toInt(meal['protein']),
                carbs: toInt(meal['carbs']),
                fat: toInt(meal['fat'] ?? meal['fats']),
                imageUrl: extractImageUrl(meal),
              ),
            );
          }
        }

        if (items.isEmpty) continue;

        slots.add(
          AssignedMealSlot(
            key: '$planId|${normalizeMealType(mealType)}|$time|$mi',
            planId: planId,
            planName: planName,
            mealType: mealType,
            time: time,
            items: items,
          ),
        );
      }
    }

    return slots;
  }

  /// Finds the matching logged entry for an assigned meal slot on a given date.
  static Map<String, dynamic>? findLogForSlot(
    AssignedMealSlot slot,
    List<dynamic> dayLogs,
    String dateKey,
  ) {
    final normSlotType = normalizeMealType(slot.mealType);
    final itemNames =
        slot.items.map((i) => i.name.toLowerCase().trim()).toSet();

    for (final raw in dayLogs) {
      if (raw is! Map) continue;
      final log = Map<String, dynamic>.from(raw);
      final rawDate = (log['date'] ?? log['createdAt'] ?? '').toString();
      if (rawDate.isNotEmpty && !rawDate.startsWith(dateKey)) {
        continue;
      }

      final logType = normalizeMealType((log['mealType'] ?? '').toString());
      final logPlanId = (log['planId'] ?? '').toString();
      final logName = (log['name'] ?? '').toString().toLowerCase().trim();
      final checkStatus = (log['checkStatus'] ?? '').toString().toLowerCase();

      final bool planMatches =
          slot.planId.isEmpty || logPlanId.isEmpty || logPlanId == slot.planId;
      final bool typeMatches = logType == normSlotType;

      if (planMatches && typeMatches) {
        if (checkStatus == 'other') return log;
        if (itemNames.contains(logName)) return log;
        if (itemNames.any((n) => logName.contains(n))) return log;
        if (logPlanId.isNotEmpty && logPlanId == slot.planId) return log;
      }
    }
    return null;
  }

  /// Clinic-themed date picker matching forest green & warm ivory.
  static Future<DateTime?> pickClinicDate(
    BuildContext context, {
    required DateTime initialDate,
    DateTime? firstDate,
    DateTime? lastDate,
  }) {
    final now = DateTime.now();
    return showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate ?? now.subtract(const Duration(days: 365)),
      lastDate: lastDate ?? now.add(const Duration(days: 30)),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: const ColorScheme.light(
            primary: forestGreen,
            onPrimary: Colors.white,
            surface: warmWhite,
            onSurface: darkGreenText,
            secondary: paleSage,
            onSecondary: darkGreenText,
          ),
          dialogTheme: DialogThemeData(
            backgroundColor: warmWhite,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
          ),
          textButtonTheme: TextButtonThemeData(
            style: TextButton.styleFrom(
              foregroundColor: forestGreen,
              textStyle: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ),
        child: child!,
      ),
    );
  }
}

class AssignedMealItem {
  final String name;
  final String quantity;
  final int calories;
  final int protein;
  final int carbs;
  final int fat;
  final String imageUrl;

  const AssignedMealItem({
    required this.name,
    required this.quantity,
    required this.calories,
    required this.protein,
    required this.carbs,
    required this.fat,
    required this.imageUrl,
  });
}

class AssignedMealSlot {
  final String key;
  final String planId;
  final String planName;
  final String mealType;
  final String time;
  final List<AssignedMealItem> items;

  const AssignedMealSlot({
    required this.key,
    required this.planId,
    required this.planName,
    required this.mealType,
    required this.time,
    required this.items,
  });

  String get displayTitle => items.map((i) => i.name).join(' / ');
  int get totalCalories => items.fold(0, (s, i) => s + i.calories);
}

/// Square rounded food thumbnail with graceful fallback icon.
class FoodThumbnail extends StatelessWidget {
  final String imageUrl;
  final double size;
  final double radius;
  final IconData fallbackIcon;

  const FoodThumbnail({
    super.key,
    required this.imageUrl,
    this.size = 58,
    this.radius = 12,
    this.fallbackIcon = Icons.restaurant_rounded,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: NutritionTheme.paleSage,
          borderRadius: BorderRadius.circular(radius),
        ),
        child: imageUrl.isNotEmpty
            ? Image.network(
                imageUrl,
                width: size,
                height: size,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => _fallback(),
              )
            : _fallback(),
      ),
    );
  }

  Widget _fallback() => Center(
        child: Icon(
          fallbackIcon,
          color: NutritionTheme.forestGreen,
          size: size * 0.45,
        ),
      );
}

/// Small decorative salad plate illustration used on the "No active meal plan" card.
class SaladPlateIllustration extends StatelessWidget {
  final double size;
  const SaladPlateIllustration({super.key, this.size = 64});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: size * 0.88,
            height: size * 0.88,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              border: Border.all(
                color: NutritionTheme.sageBorder,
                width: 2,
              ),
              boxShadow: [
                BoxShadow(
                  color: NutritionTheme.forestGreen.withValues(alpha: 0.08),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
          ),
          Container(
            width: size * 0.66,
            height: size * 0.66,
            decoration: const BoxDecoration(
              color: Color(BrandHex.tint6),
              shape: BoxShape.circle,
            ),
          ),
          Positioned(
            top: size * 0.22,
            left: size * 0.24,
            child: Container(
              width: size * 0.22,
              height: size * 0.22,
              decoration: const BoxDecoration(
                color: Color(0xFF22C55E),
                shape: BoxShape.circle,
              ),
            ),
          ),
          Positioned(
            bottom: size * 0.22,
            right: size * 0.20,
            child: Container(
              width: size * 0.24,
              height: size * 0.24,
              decoration: const BoxDecoration(
                color: Color(0xFFEF4444),
                shape: BoxShape.circle,
              ),
            ),
          ),
          Positioned(
            top: size * 0.28,
            right: size * 0.22,
            child: Container(
              width: size * 0.16,
              height: size * 0.16,
              decoration: const BoxDecoration(
                color: Color(0xFFF59E0B),
                shape: BoxShape.circle,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Clinic-themed recipe details modal showing macros, description, ingredients, and instructions.
class RecipeDetailSheet extends StatelessWidget {
  final Map<String, dynamic> recipe;
  const RecipeDetailSheet({super.key, required this.recipe});

  static void show(BuildContext context, Map<String, dynamic> recipe) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => RecipeDetailSheet(recipe: recipe),
    );
  }

  List<String> _extractInstructions() {
    final List<String> out = [];
    final rawSteps = recipe['steps'] ?? recipe['instructions'];
    if (rawSteps is List) {
      for (final s in rawSteps) {
        if (s is Map) {
          final text = (s['description'] ?? s['text'] ?? s['step'] ?? '')
              .toString()
              .trim();
          if (text.isNotEmpty) out.add(text);
        } else {
          final text = s.toString().trim();
          if (text.isNotEmpty) out.add(text);
        }
      }
    } else if (rawSteps is String && rawSteps.trim().isNotEmpty) {
      out.addAll(
        rawSteps
            .split(RegExp(r'\r?\n'))
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty),
      );
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final title =
        (recipe['title'] ?? recipe['name'] ?? 'Recipe').toString().trim();
    final imageUrl = NutritionTheme.extractImageUrl(recipe);
    final ingredients = (recipe['ingredients'] as List?) ?? const [];
    final steps = _extractInstructions();
    final description = (recipe['description'] ?? '').toString().trim();
    final videoUrl = (recipe['videoUrl'] ?? '').toString().trim();

    final calories = NutritionTheme.toInt(recipe['calories']);
    final protein = NutritionTheme.toInt(recipe['protein']);
    final carbs = NutritionTheme.toInt(recipe['carbs']);
    final fat = NutritionTheme.toInt(recipe['fat'] ?? recipe['fats']);

    return Container(
      height: MediaQuery.of(context).size.height * 0.88,
      decoration: const BoxDecoration(
        color: NutritionTheme.warmIvory,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: NutritionTheme.sageBorder,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 10, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: NutritionTheme.darkGreenText,
                        height: 1.2,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(
                      Icons.close_rounded,
                      color: NutritionTheme.darkGreenText,
                    ),
                    tooltip: 'Close',
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (imageUrl.isNotEmpty) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Image.network(
                          imageUrl,
                          height: 180,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    Row(
                      children: [
                        _MacroStatBox(
                          value: '$calories',
                          unit: 'kcal',
                          label: 'Calories',
                          bg: const Color(0xFFFFF4E6),
                          border: const Color(0xFFFAD1BE),
                          accent: const Color(0xFFD97706),
                        ),
                        const SizedBox(width: 8),
                        _MacroStatBox(
                          value: '${protein}g',
                          unit: '',
                          label: 'Protein',
                          bg: const Color(0xFFECFDF3),
                          border: NutritionTheme.sageBorder,
                          accent: NutritionTheme.forestGreen,
                        ),
                        const SizedBox(width: 8),
                        _MacroStatBox(
                          value: '${carbs}g',
                          unit: '',
                          label: 'Carbs',
                          bg: const Color(0xFFEEF6FF),
                          border: const Color(0xFFBFDBFE),
                          accent: const Color(0xFF1D4ED8),
                        ),
                        const SizedBox(width: 8),
                        _MacroStatBox(
                          value: '${fat}g',
                          unit: '',
                          label: 'Fat',
                          bg: const Color(0xFFFEF9E7),
                          border: const Color(0xFFFDE68A),
                          accent: const Color(0xFFB45309),
                        ),
                      ],
                    ),
                    if (description.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: NutritionTheme.paleSage.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: NutritionTheme.sageBorder),
                        ),
                        child: Text(
                          description,
                          style: const TextStyle(
                            fontSize: 13.5,
                            color: NutritionTheme.darkGreenText,
                            height: 1.45,
                          ),
                        ),
                      ),
                    ],
                    if (videoUrl.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      InkWell(
                        onTap: () async {
                          final uri = Uri.tryParse(videoUrl);
                          if (uri != null) {
                            await launchUrl(
                              uri,
                              mode: LaunchMode.externalApplication,
                            );
                          }
                        },
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: NutritionTheme.warmWhite,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: NutritionTheme.cardBorder),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 34,
                                height: 34,
                                decoration: const BoxDecoration(
                                  color: NutritionTheme.paleSage,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.play_arrow_rounded,
                                  color: NutritionTheme.forestGreen,
                                ),
                              ),
                              const SizedBox(width: 12),
                              const Expanded(
                                child: Text(
                                  'Watch preparation video',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                    color: NutritionTheme.darkGreenText,
                                  ),
                                ),
                              ),
                              const Icon(
                                Icons.open_in_new_rounded,
                                size: 18,
                                color: NutritionTheme.mutedText,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                    if (ingredients.isNotEmpty) ...[
                      const SizedBox(height: 18),
                      const Text(
                        'Ingredients',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: NutritionTheme.darkGreenText,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: NutritionTheme.warmWhite,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: NutritionTheme.cardBorder),
                        ),
                        child: Column(
                          children: ingredients.asMap().entries.map((entry) {
                            final ing = entry.value;
                            final String ingName = ing is Map
                                ? (ing['name'] ?? '-').toString()
                                : ing.toString();
                            final String ingAmount = ing is Map
                                ? (ing['amount'] ?? ing['quantity'] ?? '')
                                    .toString()
                                : '';
                            final bool isLast =
                                entry.key == ingredients.length - 1;
                            return Column(
                              children: [
                                Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 4),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          ingName,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                            fontSize: 14,
                                            color: NutritionTheme.darkGreenText,
                                          ),
                                        ),
                                      ),
                                      if (ingAmount.isNotEmpty) ...[
                                        const SizedBox(width: 12),
                                        Text(
                                          ingAmount,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            color: NutritionTheme.mutedText,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                if (!isLast)
                                  const Divider(
                                    height: 12,
                                    color: Color(BrandHex.tint5),
                                  ),
                              ],
                            );
                          }).toList(),
                        ),
                      ),
                    ],
                    if (steps.isNotEmpty) ...[
                      const SizedBox(height: 18),
                      const Text(
                        'Instructions',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: NutritionTheme.darkGreenText,
                        ),
                      ),
                      const SizedBox(height: 10),
                      ...steps.asMap().entries.map((entry) {
                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: NutritionTheme.warmWhite,
                            borderRadius: BorderRadius.circular(14),
                            border:
                                Border.all(color: NutritionTheme.cardBorder),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 26,
                                height: 26,
                                decoration: const BoxDecoration(
                                  color: NutritionTheme.forestGreen,
                                  shape: BoxShape.circle,
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  '${entry.key + 1}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  entry.value,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    color: NutritionTheme.darkGreenText,
                                    height: 1.45,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MacroStatBox extends StatelessWidget {
  final String value;
  final String unit;
  final String label;
  final Color bg;
  final Color border;
  final Color accent;

  const _MacroStatBox({
    required this.value,
    required this.unit,
    required this.label,
    required this.bg,
    required this.border,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: border),
        ),
        child: Column(
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                unit.isEmpty ? value : '$value $unit',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: accent,
                ),
              ),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: NutritionTheme.mutedText,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
