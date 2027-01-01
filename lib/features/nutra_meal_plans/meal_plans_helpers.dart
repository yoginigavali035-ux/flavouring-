import 'package:intl/intl.dart';
import '../../core/constants/api_constants.dart';

const List<String> kMealPlanWeekDays = [
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];

const List<String> kDefaultMealTypes = [
  'BREAKFAST',
  'LUNCH',
  'DINNER',
  'SNACK',
  'PRE-WORKOUT',
  'POST-WORKOUT',
];

const Map<String, String> _kGoalLabelOverrides = {
  'weight_loss': 'Weight Loss',
  'weight_gain': 'Weight Gain',
  'muscle_building': 'Muscle Building',
  'general_health': 'General Fitness',
};

/// Formats raw goal slugs (`weight_loss`) to display labels (`Weight Loss`),
/// matching `NutraPlanList.jsx`.
String humanizeMealPlanGoal(dynamic rawGoal) {
  final str = (rawGoal ?? '').toString().trim();
  if (str.isEmpty) return 'General Fitness';
  final override = _kGoalLabelOverrides[str.toLowerCase()];
  if (override != null) return override;
  return str
      .replaceAll('_', ' ')
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .map((w) => '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}')
      .join(' ');
}

/// Formats a numeric nutrition value (`9.0` -> `9`, `4.5` -> `4.5`).
String formatNutritionNum(num? value, {int decimals = 1}) {
  final v = (value ?? 0).toDouble();
  if (v == v.roundToDouble()) return v.toInt().toString();
  final fixed = v.toStringAsFixed(decimals);
  return fixed.replaceFirst(RegExp(r'\.?0+$'), '');
}

double parseMealNum(dynamic value) {
  if (value == null) return 0;
  if (value is num) return value.isFinite ? value.toDouble() : 0;
  return double.tryParse(value.toString().trim()) ?? 0;
}

int parseMealTimeToMinutes(dynamic rawTime) {
  final value = (rawTime ?? '').toString().trim().toLowerCase();
  if (value.isEmpty) return 1 << 20;

  final ampmMatch = RegExp(r'^(\d{1,2})(?::(\d{2}))?\s*(am|pm)$').firstMatch(value);
  if (ampmMatch != null) {
    var hours = int.tryParse(ampmMatch.group(1) ?? '') ?? 0;
    final mins = int.tryParse(ampmMatch.group(2) ?? '0') ?? 0;
    final period = ampmMatch.group(3);
    if (hours == 12) hours = 0;
    if (period == 'pm') hours += 12;
    return hours * 60 + mins;
  }

  final twentyFour = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(value);
  if (twentyFour != null) {
    final hours = int.tryParse(twentyFour.group(1) ?? '') ?? 0;
    final mins = int.tryParse(twentyFour.group(2) ?? '0') ?? 0;
    return hours * 60 + mins;
  }

  return 1 << 20;
}

/// Sorts meal blocks chronologically by `time` then `mealType` (web `sortMealBlocksByTime`).
List<Map<String, dynamic>> sortMealBlocksByTime(List<dynamic>? rawMeals) {
  if (rawMeals == null || rawMeals.isEmpty) return [];
  final list = rawMeals
      .whereType<Map>()
      .map((m) => Map<String, dynamic>.from(m))
      .toList();
  list.sort((a, b) {
    final timeDiff = parseMealTimeToMinutes(a['time']) -
        parseMealTimeToMinutes(b['time']);
    if (timeDiff != 0) return timeDiff;
    final ta = (a['mealType'] ?? 'zz').toString().toLowerCase();
    final tb = (b['mealType'] ?? 'zz').toString().toLowerCase();
    return ta.compareTo(tb);
  });
  return list;
}

class MacroTotals {
  final double calories;
  final double protein;
  final double carbs;
  final double fats;

  const MacroTotals({
    this.calories = 0,
    this.protein = 0,
    this.carbs = 0,
    this.fats = 0,
  });
}

Map<String, dynamic>? _lookupFoodEntry(
  Map item,
  List<dynamic> foodLibrary,
) {
  if (foodLibrary.isEmpty) return null;
  final id = (item['foodId'] ?? '').toString().trim();
  if (id.isNotEmpty) {
    for (final f in foodLibrary) {
      if (f is Map && (f['_id'] ?? f['id'] ?? '').toString() == id) {
        return Map<String, dynamic>.from(f);
      }
    }
  }
  final name = (item['name'] ?? '').toString().trim().toLowerCase();
  if (name.isNotEmpty) {
    for (final f in foodLibrary) {
      if (f is Map &&
          (f['name'] ?? '').toString().trim().toLowerCase() == name) {
        return Map<String, dynamic>.from(f);
      }
    }
  }
  return null;
}

double resolveItemMacro(
  dynamic rawItem,
  String key, {
  List<dynamic> foodLibrary = const [],
}) {
  if (rawItem is! Map) return 0;
  final direct = parseMealNum(rawItem[key]);
  if (direct > 0) return direct;
  if (rawItem['macros'] is Map) {
    final nested = parseMealNum((rawItem['macros'] as Map)[key]);
    if (nested > 0) return nested;
  }
  final libraryFood = _lookupFoodEntry(rawItem, foodLibrary);
  if (libraryFood != null) {
    final fromMacros = libraryFood['macros'] is Map
        ? parseMealNum((libraryFood['macros'] as Map)[key])
        : 0.0;
    if (fromMacros > 0) return fromMacros;
    return parseMealNum(libraryFood[key]);
  }
  return direct;
}

/// Computes meal calories & macros including alternatives, matching web
/// `getMealNutritionSummary` and `parseMealMacroTotals`.
MacroTotals calcMealNutritionSummary(
  dynamic rawMeal, {
  List<dynamic> foodLibrary = const [],
}) {
  if (rawMeal is! Map) return const MacroTotals();
  final items = rawMeal['items'] is List ? rawMeal['items'] as List : const [];
  var cal = 0.0;
  var pro = 0.0;
  var carbs = 0.0;
  var fats = 0.0;

  for (final item in items) {
    if (item is! Map) continue;
    cal += parseMealNum(item['calories']);
    pro += resolveItemMacro(item, 'protein', foodLibrary: foodLibrary);
    carbs += resolveItemMacro(item, 'carbs', foodLibrary: foodLibrary);
    fats += resolveItemMacro(item, 'fats', foodLibrary: foodLibrary);

    final alts = item['alternatives'] is List ? item['alternatives'] as List : const [];
    for (final alt in alts) {
      if (alt is! Map) continue;
      cal += parseMealNum(alt['calories']);
      pro += resolveItemMacro(alt, 'protein', foodLibrary: foodLibrary);
      carbs += resolveItemMacro(alt, 'carbs', foodLibrary: foodLibrary);
      fats += resolveItemMacro(alt, 'fats', foodLibrary: foodLibrary);
    }
  }

  return MacroTotals(calories: cal, protein: pro, carbs: carbs, fats: fats);
}

/// Computes planned calories from primary meal items (matching web
/// `NutraCreatePlan.calculateTotalCalories`).
double calcPlannedItemCalories(List<dynamic> meals) {
  var cal = 0.0;
  for (final meal in meals) {
    if (meal is! Map) continue;
    final items = meal['items'] is List ? meal['items'] as List : const [];
    for (final item in items) {
      if (item is Map) cal += parseMealNum(item['calories']);
    }
  }
  return cal;
}

/// Computes nutrition totals across a list of meal blocks (matches web `calculateMealsMacros`).
MacroTotals calcMealsMacroTotals(
  List<dynamic> meals, {
  List<dynamic> foodLibrary = const [],
}) {
  var cal = 0.0;
  var pro = 0.0;
  var carbs = 0.0;
  var fats = 0.0;
  for (final m in meals) {
    final s = calcMealNutritionSummary(m, foodLibrary: foodLibrary);
    cal += s.calories;
    pro += s.protein;
    carbs += s.carbs;
    fats += s.fats;
  }
  return MacroTotals(calories: cal, protein: pro, carbs: carbs, fats: fats);
}

/// Returns meals for a plan (using `dailyMeals[firstActiveDay]` for per-day plans,
/// or `meals` for shared-routine plans), matching backend `calculatePlanMacros`.
List<Map<String, dynamic>> extractRepresentativeMeals(Map<String, dynamic> plan) {
  if (plan['sameMealsForAllDays'] == false && plan['dailyMeals'] is Map) {
    final dm = plan['dailyMeals'] as Map;
    final activeDays = plan['activeDays'] is List
        ? (plan['activeDays'] as List).map((e) => e.toString()).toList()
        : <String>[];
    for (final day in activeDays) {
      if (dm[day] is List) {
        return sortMealBlocksByTime(dm[day] as List);
      }
    }
    for (final value in dm.values) {
      if (value is List) return sortMealBlocksByTime(value);
    }
  }
  return sortMealBlocksByTime(plan['meals'] is List ? plan['meals'] as List : const []);
}

/// Calculated protein derived strictly from food items (preferring `calculatedProtein`
/// from API when > 0, otherwise computing from meal items).
double calculatedProteinFromPlan(
  Map<String, dynamic> plan, {
  List<dynamic> foodLibrary = const [],
}) {
  final computed = calcMealsMacroTotals(
    extractRepresentativeMeals(plan),
    foodLibrary: foodLibrary,
  ).protein;
  if (computed > 0) return computed;
  return parseMealNum(plan['calculatedProtein']);
}

double configuredTargetProtein(Map<String, dynamic> plan) {
  return parseMealNum(plan['targetProtein'] ?? plan['targets']?['protein']);
}

int countPlanMeals(Map<String, dynamic> plan) {
  if (plan['sameMealsForAllDays'] == false && plan['dailyMeals'] is Map) {
    final dm = plan['dailyMeals'] as Map;
    if (dm.isNotEmpty) {
      final first = dm.values.firstWhere((v) => v is List, orElse: () => const []);
      if (first is List && first.isNotEmpty) return first.length;
    }
  }
  final meals = plan['meals'];
  if (meals is List && meals.isNotEmpty) return meals.length;
  return parseMealNum(plan['mealsCount']).round();
}

String? resolveAttachmentUrl(dynamic raw) {
  final str = (raw ?? '').toString().trim().replaceAll('\\', '/');
  if (str.isEmpty || str.toLowerCase() == 'null') return null;
  if (str.startsWith('http://') || str.startsWith('https://')) return str;
  final base = ApiConstants.imageBaseUrl.replaceAll(RegExp(r'/+$'), '');
  final clean = str.startsWith('/') ? str : '/$str';
  return '$base$clean';
}

String resolveMemberIdentity(dynamic rawMember) {
  if (rawMember is! Map) return '';
  final rawUser = rawMember['userId'] ?? rawMember['user'];
  if (rawUser is Map) {
    final uid = (rawUser['_id'] ?? rawUser['id'] ?? '').toString().trim();
    if (uid.isNotEmpty) return uid;
  } else if (rawUser != null && rawUser.toString().trim().isNotEmpty) {
    return rawUser.toString().trim();
  }
  return (rawMember['_id'] ?? rawMember['id'] ?? '').toString().trim();
}

String resolveMemberName(dynamic rawMember) {
  if (rawMember is! Map) return 'Unknown Member';
  final user = rawMember['user'] is Map ? rawMember['user'] as Map : null;
  final name = (rawMember['name'] ??
          rawMember['fullName'] ??
          user?['name'] ??
          user?['fullName'] ??
          '')
      .toString()
      .trim();
  return name.isNotEmpty ? name : 'Unknown Member';
}

String resolveMemberEmail(dynamic rawMember) {
  if (rawMember is! Map) return '';
  final user = rawMember['user'] is Map ? rawMember['user'] as Map : null;
  return (rawMember['email'] ??
          user?['email'] ??
          rawMember['phone'] ??
          rawMember['phoneNumber'] ??
          '')
      .toString()
      .trim();
}

// ============================================================
// MEAL LOG CLASSIFICATION & GROUPING (matches NutraMealCheckLogs.jsx)
// ============================================================

/// Matches web rule: `log.checkStatus === 'other'` -> Other; anything else -> Planned.
bool isOtherMealLog(dynamic log) {
  if (log is! Map) return false;
  return (log['checkStatus'] ?? '').toString().trim().toLowerCase() == 'other';
}

bool isPlannedMealLog(dynamic log) => !isOtherMealLog(log);

DateTime? parseLogDateTime(dynamic log) {
  if (log is! Map) return null;
  final raw = (log['date'] ?? log['createdAt'] ?? '').toString().trim();
  if (raw.isEmpty) return null;
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) return null;
  return parsed.isUtc ? parsed.toLocal() : parsed;
}

String mealLogDateKey(dynamic log) {
  final dt = parseLogDateTime(log);
  if (dt == null) return 'unknown';
  return DateFormat('yyyy-MM-dd').format(dt);
}

String formatLogGroupHeading(String dateKey) {
  if (dateKey == 'unknown') return 'Unknown Date';
  final dt = DateTime.tryParse(dateKey);
  if (dt == null) return dateKey;
  return DateFormat('EEE, d MMM yyyy').format(dt);
}

// ============================================================
// FOOD LIBRARY SERVING & SCALING (matches NutraFoodLibrary.jsx)
// ============================================================

class FoodUnitOption {
  final String value;
  final String label;
  final double step;
  final double min;

  const FoodUnitOption({
    required this.value,
    required this.label,
    required this.step,
    required this.min,
  });
}

const List<FoodUnitOption> kFoodUnitOptions = [
  FoodUnitOption(value: 'pieces', label: 'Pieces', step: 1, min: 1),
  FoodUnitOption(value: 'bowl', label: 'Bowl', step: 1, min: 1),
  FoodUnitOption(value: 'cup', label: 'Cup', step: 1, min: 1),
  FoodUnitOption(value: 'glass', label: 'Glass', step: 1, min: 1),
  FoodUnitOption(value: 'plate', label: 'Plate', step: 1, min: 1),
  FoodUnitOption(value: 'serving', label: 'Serving', step: 1, min: 1),
  FoodUnitOption(value: 'gm', label: 'Gram (g)', step: 50, min: 50),
  FoodUnitOption(value: 'kg', label: 'Kilogram (kg)', step: 0.1, min: 0.1),
  FoodUnitOption(value: 'ml', label: 'Millilitre (ml)', step: 50, min: 50),
  FoodUnitOption(value: 'litre', label: 'Litre (L)', step: 0.5, min: 0.5),
];

const Map<String, String> _kServingUnitAliases = {
  'g': 'gm',
  'gm': 'gm',
  'gram': 'gm',
  'grams': 'gm',
  'kg': 'kg',
  'kilogram': 'kg',
  'kilograms': 'kg',
  'ml': 'ml',
  'millilitre': 'ml',
  'millilitres': 'ml',
  'milliliter': 'ml',
  'milliliters': 'ml',
  'l': 'litre',
  'litre': 'litre',
  'litres': 'litre',
  'liter': 'litre',
  'liters': 'litre',
  'bowl': 'bowl',
  'bowls': 'bowl',
  'cup': 'cup',
  'cups': 'cup',
  'glass': 'glass',
  'glasses': 'glass',
  'plate': 'plate',
  'plates': 'plate',
  'serving': 'serving',
  'servings': 'serving',
  'piece': 'pieces',
  'pieces': 'pieces',
};

String normalizeFoodUnit(String? unit) {
  final raw = (unit ?? '').trim().toLowerCase();
  if (raw == 'piece') return 'pieces';
  return _kServingUnitAliases[raw] ?? (raw.isEmpty ? 'serving' : raw);
}

FoodUnitOption getFoodUnitOption(String? unit) {
  final normalized = normalizeFoodUnit(unit);
  return kFoodUnitOptions.firstWhere(
    (u) => u.value == normalized,
    orElse: () => kFoodUnitOptions[5], // serving
  );
}

({double quantity, String unit})? parseFoodServingSize(String? servingSize) {
  final raw = (servingSize ?? '').trim();
  if (raw.isEmpty) return null;
  final match = RegExp(r'^(\d+(?:\.\d+)?)\s*([a-zA-Z]+)$').firstMatch(raw);
  if (match == null) return null;
  final qty = double.tryParse(match.group(1) ?? '');
  final unit = _kServingUnitAliases[(match.group(2) ?? '').toLowerCase()];
  if (qty == null || qty <= 0 || unit == null) return null;
  return (quantity: qty, unit: normalizeFoodUnit(unit));
}

String formatFoodQuantity(double quantity, String unit) {
  final qStr = formatNutritionNum(quantity, decimals: 2);
  return '$qStr ${normalizeFoodUnit(unit)}'.trim();
}

/// Resolves initial stored serving `(quantity, unit)` without scaling stored nutrients.
({double quantity, String unit}) resolveInitialFoodServing(Map<String, dynamic>? food) {
  if (food == null) return (quantity: 1, unit: 'serving');
  final parsed = parseFoodServingSize(food['servingSize']?.toString());
  final fallbackUnit = normalizeFoodUnit(food['baseUnit']?.toString() ?? 'serving');
  final hasBaseQty = parseMealNum(food['baseQuantity']) > 0;
  final resolvedUnit = hasBaseQty ? fallbackUnit : (parsed?.unit ?? fallbackUnit);
  final minVal = getFoodUnitOption(resolvedUnit).min;
  final rawQty = hasBaseQty ? parseMealNum(food['baseQuantity']) : (parsed?.quantity ?? minVal);
  final qty = rawQty > minVal ? rawQty : minVal;
  return (quantity: qty, unit: resolvedUnit);
}

/// Scales a nutrient field proportionally by `nextQty / currentQty`, trimming trailing `.00`.
String scaleFoodNutrientText(String currentText, double ratio) {
  if (currentText.trim().isEmpty) return '';
  final numVal = double.tryParse(currentText.trim());
  if (numVal == null) return currentText;
  final scaled = double.parse((numVal * ratio).toStringAsFixed(2));
  return formatNutritionNum(scaled, decimals: 2);
}
