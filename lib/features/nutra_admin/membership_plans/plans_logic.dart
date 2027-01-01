import 'package:intl/intl.dart';

/// Billing cycles accepted by the backend (`membershipPlanModel` enum).
const kBillingCycles = ['Monthly', 'Quarterly', 'Half-Yearly', 'Yearly', 'Lifetime', 'Custom'];

const kPlanStatusFilters = ['All', 'Active', 'Inactive'];

int? planInt(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toInt();
  return int.tryParse(v.toString().trim());
}

double planPrice(Map<String, dynamic> p) {
  final v = p['price'];
  if (v is num) return v.toDouble();
  return double.tryParse(v?.toString() ?? '') ?? 0;
}

String planId(Map<String, dynamic> p) => (p['_id'] ?? '').toString();
String planCode(Map<String, dynamic> p) => (p['planId'] ?? '').toString();
String planName(Map<String, dynamic> p) => (p['name'] ?? '').toString();
bool planActive(Map<String, dynamic> p) => p['isActive'] == true;
String planCycle(Map<String, dynamic> p) => (p['billingCycle'] ?? 'Monthly').toString();
int? planCustomDays(Map<String, dynamic> p) =>
    planInt(p['customDurationDays']) ?? planInt(p['customDurationMonths']);
List<String> planFeatures(Map<String, dynamic> p) => p['features'] is List
    ? (p['features'] as List).map((e) => e.toString()).where((e) => e.trim().isNotEmpty).toList()
    : <String>[];
String planAccessHours(Map<String, dynamic> p) {
  final v = (p['accessHours'] ?? '').toString().trim();
  return v.isEmpty ? '24/7' : v;
}

/// ₹ with Indian digit grouping, no trailing ".0".
String formatRupees(num v) {
  final f = NumberFormat.decimalPatternDigits(locale: 'en_IN', decimalDigits: v % 1 == 0 ? 0 : 2);
  return '₹${f.format(v)}';
}

/// "Monthly", "Custom (45 days)".
String cycleLabel(String cycle, [int? customDays]) =>
    cycle == 'Custom' ? 'Custom (${customDays ?? '—'} days)' : cycle;

/// Suffix shown after the price: "/month", "one-time", "/45 days".
String priceSuffix(String cycle, [int? customDays]) => switch (cycle) {
  'Monthly' => '/month',
  'Quarterly' => '/quarter',
  'Half-Yearly' => '/6 months',
  'Yearly' => '/year',
  'Lifetime' => 'one-time',
  'Custom' => '/${customDays ?? '—'} days',
  _ => '/${cycle.toLowerCase()}',
};

String cycleAccessHint(String cycle) => switch (cycle) {
  'Monthly' => 'Total access: 30 days',
  'Quarterly' => 'Total access: 3 months (90 days)',
  'Half-Yearly' => 'Total access: 6 months (180 days)',
  'Yearly' => 'Total access: 12 months (365 days)',
  'Lifetime' => 'Total access: lifetime',
  'Custom' => 'Enter the number of days below',
  _ => '',
};

/// Backend default is -1 (unlimited).
String classesLabel(dynamic v) {
  final n = planInt(v);
  if (n == null || n < 0) return 'Unlimited';
  return '$n';
}

String ptLabel(dynamic v) => '${planInt(v) ?? 0}';

List<Map<String, dynamic>> filterPlans(
  List<Map<String, dynamic>> plans, {
  String query = '',
  String status = 'All',
  String cycle = 'All',
}) {
  final q = query.trim().toLowerCase();
  return plans.where((p) {
    if (status == 'Active' && !planActive(p)) return false;
    if (status == 'Inactive' && planActive(p)) return false;
    if (cycle != 'All' && planCycle(p) != cycle) return false;
    if (q.isEmpty) return true;
    return planName(p).toLowerCase().contains(q) || planCode(p).toLowerCase().contains(q);
  }).toList();
}

/// Raw form values, as typed.
class PlanFormValues {
  const PlanFormValues({
    required this.name,
    required this.cycle,
    required this.price,
    this.customDays = '',
    this.classes = '',
    this.ptSessions = '',
    this.accessHours = '',
    this.description = '',
    this.terms = '',
    this.features = const [],
  });

  final String name, cycle, price, customDays, classes, ptSessions, accessHours, description, terms;
  final List<String> features;
}

/// Field → message. Empty when valid.
Map<String, String> validatePlanForm(PlanFormValues v) {
  final e = <String, String>{};
  final name = v.name.trim();
  if (name.isEmpty) {
    e['name'] = 'Plan name is required';
  } else if (name.length < 2) {
    e['name'] = 'Plan name must be at least 2 characters';
  }
  if (!kBillingCycles.contains(v.cycle)) e['cycle'] = 'Select a plan duration';
  final price = double.tryParse(v.price.trim());
  if (v.price.trim().isEmpty) {
    e['price'] = 'Price is required';
  } else if (price == null || price < 0) {
    e['price'] = 'Enter a valid amount';
  }
  if (v.cycle == 'Custom') {
    final d = int.tryParse(v.customDays.trim());
    if (d == null || d < 1) e['customDays'] = 'Enter the number of days (1 or more)';
  }
  if (v.classes.trim().isNotEmpty) {
    final c = int.tryParse(v.classes.trim());
    if (c == null || c < -1) e['classes'] = 'Whole number, or -1 for unlimited';
  }
  if (v.ptSessions.trim().isNotEmpty) {
    final s = int.tryParse(v.ptSessions.trim());
    if (s == null || s < 0) e['ptSessions'] = 'Enter 0 or more';
  }
  return e;
}

/// Request body for create / update — same fields the screen always sent.
Map<String, dynamic> buildPlanPayload(PlanFormValues v) {
  final payload = <String, dynamic>{
    'name': v.name.trim(),
    'description': v.description.trim(),
    'price': double.parse(v.price.trim()),
    'billingCycle': v.cycle,
    'features': v.features,
    'accessHours': v.accessHours.trim().isEmpty ? '24/7' : v.accessHours.trim(),
    'termsAndConditions': v.terms.trim(),
  };
  if (v.classes.trim().isNotEmpty) payload['classesPerMonth'] = int.parse(v.classes.trim());
  if (v.ptSessions.trim().isNotEmpty) payload['personalTrainingSessions'] = int.parse(v.ptSessions.trim());
  if (v.cycle == 'Custom') payload['customDurationDays'] = int.parse(v.customDays.trim());
  return payload;
}

/// Error for a new feature, or null when it can be added.
String? featureError(String raw, List<String> existing) {
  final f = raw.trim();
  if (f.isEmpty) return 'Enter a feature first';
  if (existing.any((e) => e.toLowerCase() == f.toLowerCase())) return 'This feature is already added';
  return null;
}
