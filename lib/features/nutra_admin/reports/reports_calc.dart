import 'dart:math' as math;

import 'package:intl/intl.dart';

/// Pure report calculations (no Flutter / network), shared by tabs and tests.

num toNum(dynamic v) =>
    v is num ? v : (num.tryParse(v?.toString().trim() ?? '') ?? 0);

/// Parses a nullable numeric API value; null/blank stays null.
double? toDoubleOrNull(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  final s = v.toString().trim();
  if (s.isEmpty || s.toLowerCase() == 'null') return null;
  return double.tryParse(s);
}

DateTime? parseDate(dynamic v) {
  if (v == null) return null;
  if (v is DateTime) return v;
  final s = v.toString().trim();
  if (s.isEmpty || s == 'null') return null;
  return DateTime.tryParse(s)?.toLocal();
}

final NumberFormat _inr = NumberFormat('#,##,##0', 'en_IN');

String formatInr(num v) => '₹${_inr.format(v.round())}';

/// Compact ₹ for chart labels: ₹950, ₹12.9K, ₹1.2L.
String formatInrCompact(num v) {
  final a = v.abs();
  if (a >= 100000) {
    return '₹${(v / 100000).toStringAsFixed(a >= 1000000 ? 0 : 1)}L';
  }
  if (a >= 1000) return '₹${(v / 1000).toStringAsFixed(a >= 10000 ? 1 : 1)}K';
  return '₹${v.round()}';
}

String formatMetric(num? v) {
  if (v == null) return '—';
  return v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);
}

// ── Plan report ────────────────────────────────────────────────────────────

class PlanSlice {
  const PlanSlice({
    required this.plan,
    required this.count,
    required this.revenue,
  });
  final String plan;
  final int count;
  final num revenue;
}

/// Merges `membershipDistribution` (counts) and `membershipRevenue` by plan.
List<PlanSlice> mergePlanSlices(Map<String, dynamic> dashboard) {
  final counts = <String, int>{};
  final revenue = <String, num>{};
  for (final d in (dashboard['membershipDistribution'] as List? ?? const [])) {
    if (d is! Map) continue;
    final plan = (d['plan'] ?? d['name'] ?? 'Unknown').toString();
    counts[plan] = (counts[plan] ?? 0) + toNum(d['count']).toInt();
  }
  for (final r in (dashboard['membershipRevenue'] as List? ?? const [])) {
    if (r is! Map) continue;
    final plan = (r['plan'] ?? r['name'] ?? 'Unknown').toString();
    revenue[plan] =
        (revenue[plan] ?? 0) + toNum(r['revenue'] ?? r['totalRevenue']);
  }
  final names = {...counts.keys, ...revenue.keys};
  final list =
      [
        for (final n in names)
          PlanSlice(plan: n, count: counts[n] ?? 0, revenue: revenue[n] ?? 0),
      ]..sort((a, b) {
        final c = b.count.compareTo(a.count);
        return c != 0 ? c : b.revenue.compareTo(a.revenue);
      });
  return list;
}

/// Plan Report "Total Revenue", same rule as the web Plan Report: the sum of
/// `membershipRevenue` (amount paid by members who enrolled on a plan in the
/// period). The dashboard's `totalRevenue` is a different figure (every
/// completed ledger payment in the period, incl. renewals and installments,
/// filtered by payment date) and belongs to the Revenue tab.
num planRevenueTotal(Map<String, dynamic> dashboard) {
  num total = 0;
  for (final r in (dashboard['membershipRevenue'] as List? ?? const [])) {
    if (r is Map) total += toNum(r['revenue'] ?? r['totalRevenue']);
  }
  return total;
}

/// Most enrolled plan from `membershipDistribution` (highest member count,
/// falling back cleanly when API order varies). Null when nobody is enrolled.
({String plan, int count})? topPlanOf(Map<String, dynamic> dashboard) {
  ({String plan, int count})? best;
  for (final d in (dashboard['membershipDistribution'] as List? ?? const [])) {
    if (d is! Map) continue;
    final c = toNum(d['count']).toInt();
    if (c <= 0) continue;
    if (best == null || c > best.count) {
      best = (
        plan: (d['plan'] ?? d['name'] ?? 'Unknown').toString().trim(),
        count: c,
      );
    }
  }
  return best;
}

/// Enrolments per year and plan, from `yearlyPlanDistribution`.
class PlanYearTrend {
  const PlanYearTrend({
    required this.years,
    required this.plans,
    required this.counts,
  });
  final List<int> years; // ascending
  final List<String> plans;

  /// counts[year][plan]
  final Map<int, Map<String, int>> counts;

  bool get isEmpty => years.isEmpty;
  int count(int year, String plan) => counts[year]?[plan] ?? 0;
  int yearTotal(int year) =>
      counts[year]?.values.fold<int>(0, (a, b) => a + b) ?? 0;
  int get maxCount {
    var m = 0;
    for (final y in counts.values) {
      for (final c in y.values) {
        if (c > m) m = c;
      }
    }
    return m;
  }
}

/// [planOrder] keeps colours consistent with the distribution chart; plans
/// not in it are appended.
PlanYearTrend planYearTrend(
  Map<String, dynamic> dashboard, {
  List<String> planOrder = const [],
}) {
  final counts = <int, Map<String, int>>{};
  final seen = <String>{};
  for (final r in (dashboard['yearlyPlanDistribution'] as List? ?? const [])) {
    if (r is! Map) continue;
    final year = toNum(r['year']).toInt();
    final c = toNum(r['count']).toInt();
    if (year <= 0 || c <= 0) continue;
    final plan = (r['plan'] ?? 'Unknown').toString();
    final y = counts.putIfAbsent(year, () => {});
    y[plan] = (y[plan] ?? 0) + c;
    seen.add(plan);
  }
  final plans = [
    for (final p in planOrder)
      if (seen.contains(p)) p,
    for (final p in seen)
      if (!planOrder.contains(p)) p,
  ];
  return PlanYearTrend(
    years: counts.keys.toList()..sort(),
    plans: plans,
    counts: counts,
  );
}

/// Plan Breakdown rows: enrolled plans plus active plans from `planDetails`
/// that have no members in the period (shown with 0), so every plan is listed.
List<PlanSlice> breakdownSlices(
  Map<String, dynamic> dashboard,
  List<PlanSlice> slices,
) {
  String norm(String s) => s.trim().toLowerCase();
  final have = {for (final s in slices) norm(s.plan)};
  final extra = <PlanSlice>[];
  for (final p in (dashboard['planDetails'] as List? ?? const [])) {
    if (p is! Map || p['isActive'] == false) continue;
    final name = (p['name'] ?? '').toString().trim();
    if (name.isEmpty || !have.add(norm(name))) continue;
    extra.add(PlanSlice(plan: name, count: 0, revenue: 0));
  }
  return [...slices, ...extra];
}

class StatusSplit {
  const StatusSplit({required this.total, required this.active});
  final int total;
  final int active;
  int get inactive => math.max(0, total - active);
  double get activePct => total == 0 ? 0 : active / total * 100;
  double get inactivePct => total == 0 ? 0 : inactive / total * 100;
  int get activePctRounded => total == 0 ? 0 : activePct.round();
  int get inactivePctRounded => total == 0 ? 0 : 100 - activePctRounded;
}

/// Whether a member record's membership is currently active (explicit `'active'`
/// status and not expired by `endDate` / `membershipExpiryDate` / `isExpired`).
bool isMemberMembershipActive(Map m, {DateTime? now}) {
  if (m['isExpired'] == true || m['expired'] == true) return false;
  final rawStatus = (m['status'] ?? '').toString().trim().toLowerCase();
  if (rawStatus != 'active') return false;
  final expiry = parseDate(
    m['endDate'] ??
        m['membershipExpiryDate'] ??
        m['expiryDate'] ??
        m['validUntil'],
  );
  if (expiry != null) {
    final ref = (now ?? DateTime.now()).toLocal();
    final today = DateTime(ref.year, ref.month, ref.day);
    final expiryDay = DateTime(expiry.year, expiry.month, expiry.day);
    if (expiryDay.isBefore(today)) return false;
  }
  return true;
}

/// Human-readable status badge accounting for expired end dates.
String memberStatusLabel(Map m, {DateTime? now}) {
  final raw = (m['status'] ?? '').toString().trim();
  if (m['isExpired'] == true || m['expired'] == true) return 'Expired';
  if (raw.toLowerCase() == 'active' && !isMemberMembershipActive(m, now: now)) {
    return 'Expired';
  }
  return raw.isEmpty ? 'Inactive' : raw;
}

/// Active vs. inactive/expired membership split derived dynamically from the
/// period's member records (`memberDetailedList`) and `statusDistribution`.
StatusSplit statusSplit(Map<String, dynamic> dashboard, {DateTime? now}) {
  var distTotal = 0;
  var distActive = 0;
  for (final s in (dashboard['statusDistribution'] as List? ?? const [])) {
    if (s is! Map) continue;
    final c = toNum(s['count']).toInt();
    distTotal += c;
    if ((s['status'] ?? '').toString().trim().toLowerCase() == 'active') {
      distActive += c;
    }
  }

  final members = [
    for (final m in (dashboard['memberDetailedList'] as List? ?? const []))
      if (m is Map) Map<String, dynamic>.from(m),
  ];

  if (members.isNotEmpty) {
    final detailedActive = members
        .where((m) => isMemberMembershipActive(m, now: now))
        .length;
    if (members.length >= distTotal) {
      return StatusSplit(total: members.length, active: detailedActive);
    }
    var expiredWhileMarkedActive = 0;
    for (final m in members) {
      final raw = (m['status'] ?? '').toString().trim().toLowerCase();
      if (raw == 'active' && !isMemberMembershipActive(m, now: now)) {
        expiredWhileMarkedActive++;
      }
    }
    return StatusSplit(
      total: distTotal,
      active: (distActive - expiredWhileMarkedActive).clamp(0, distTotal),
    );
  }

  if (distTotal > 0) {
    return StatusSplit(
      total: distTotal,
      active: distActive.clamp(0, distTotal),
    );
  }

  final totalMembers = toNum(dashboard['totalMembers']).toInt();
  if (dashboard['activeMembers'] != null && totalMembers > 0) {
    final activeMembers = toNum(dashboard['activeMembers']).toInt();
    return StatusSplit(
      total: totalMembers,
      active: activeMembers.clamp(0, totalMembers),
    );
  }

  return const StatusSplit(total: 0, active: 0);
}

/// Members on [plan] from `memberDetailedList`.
List<Map<String, dynamic>> membersOnPlan(
  Map<String, dynamic> dashboard,
  String plan,
) {
  final list = dashboard['memberDetailedList'] as List? ?? const [];
  return [
    for (final m in list)
      if (m is Map && (m['plan'] ?? '').toString() == plan)
        Map<String, dynamic>.from(m),
  ];
}

// ── Revenue ────────────────────────────────────────────────────────────────

class RevenueSummary {
  const RevenueSummary({
    required this.gross,
    required this.due,
    required this.count,
  });
  final num gross;
  final num due;
  final int count;

  /// Same estimate the web dashboard uses ("Net Profit (Est)" = 85% of gross);
  /// the backend has no expense records.
  num get estimatedNet => (gross * 0.85).round();
}

/// Gross = sum of payment amounts. Due counts each member once, using their
/// most recent payment row (payments arrive newest first), like the web.
RevenueSummary revenueSummary(List<Map<String, dynamic>> payments) {
  num gross = 0;
  final dues = <String, num>{};
  final sorted = [...payments]
    ..sort(
      (a, b) => (parseDate(b['date']) ?? DateTime(0)).compareTo(
        parseDate(a['date']) ?? DateTime(0),
      ),
    );
  for (final p in sorted) {
    gross += toNum(p['amount']);
    final key = (p['memberName'] ?? '').toString().trim();
    if (key.isNotEmpty && !dues.containsKey(key)) {
      dues[key] = toNum(p['dueAmount']);
    }
  }
  return RevenueSummary(
    gross: gross,
    due: dues.values.fold<num>(0, (s, d) => s + d),
    count: payments.length,
  );
}

/// Each member's most recent payment that still leaves a balance due —
/// the rows behind the "Arrears / Due" total (same keying as
/// [revenueSummary]), largest due first.
List<Map<String, dynamic>> outstandingByMember(
  List<Map<String, dynamic>> payments,
) {
  final sorted = [...payments]
    ..sort(
      (a, b) => (parseDate(b['date']) ?? DateTime(0)).compareTo(
        parseDate(a['date']) ?? DateTime(0),
      ),
    );
  final seen = <String>{};
  final out = <Map<String, dynamic>>[];
  for (final p in sorted) {
    final key = (p['memberName'] ?? '').toString().trim();
    if (key.isEmpty || !seen.add(key)) continue;
    if (toNum(p['dueAmount']) > 0) out.add(p);
  }
  out.sort((a, b) => toNum(b['dueAmount']).compareTo(toNum(a['dueAmount'])));
  return out;
}

/// Payment modes as {mode: total amount}, largest first.
List<MapEntry<String, num>> paymentModeTotals(
  List<Map<String, dynamic>> payments,
) {
  final m = <String, num>{};
  for (final p in payments) {
    final mode = (p['paymentMode'] ?? 'Other').toString().trim();
    final key = mode.isEmpty ? 'Other' : mode;
    m[key] = (m[key] ?? 0) + toNum(p['amount']);
  }
  return m.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
}

/// Search by member, phone, email or payment mode, plus an optional day.
List<Map<String, dynamic>> filterPayments(
  List<Map<String, dynamic>> payments, {
  String query = '',
  DateTime? day,
}) {
  final q = query.trim().toLowerCase();
  return payments.where((p) {
    if (day != null) {
      final d = parseDate(p['date']);
      if (d == null ||
          d.year != day.year ||
          d.month != day.month ||
          d.day != day.day) {
        return false;
      }
    }
    if (q.isEmpty) return true;
    return [
      p['memberName'],
      p['mobile'],
      p['email'],
      p['paymentMode'],
      p['plan'],
    ].any((v) => (v ?? '').toString().toLowerCase().contains(q));
  }).toList();
}

class TrendPoint {
  const TrendPoint(this.label, this.value, {this.date, this.daily = false});
  final String label;
  final num value;
  final DateTime? date;

  /// True for one-day buckets, false for month buckets.
  final bool daily;
}

/// Revenue `data` rows → chart points. Daily rows over a long window are
/// grouped by month so the chart stays readable.
List<TrendPoint> revenueTrend(List<dynamic> rows) {
  final daily = <DateTime, num>{};
  final labelled = <TrendPoint>[];
  for (final r in rows) {
    if (r is! Map) continue;
    final d = parseDate(r['date']);
    if (d != null) {
      final k = DateTime(d.year, d.month, d.day);
      daily[k] = (daily[k] ?? 0) + toNum(r['revenue']);
    } else {
      labelled.add(
        TrendPoint(
          (r['label'] ?? r['month'] ?? '').toString(),
          toNum(r['revenue']),
        ),
      );
    }
  }
  if (daily.isEmpty) return labelled;
  final days = daily.keys.toList()..sort();
  if (days.last.difference(days.first).inDays <= 45) {
    return [
      for (final d in days)
        TrendPoint(
          DateFormat('d MMM').format(d),
          daily[d]!,
          date: d,
          daily: true,
        ),
    ];
  }
  final monthly = <DateTime, num>{};
  for (final d in days) {
    final k = DateTime(d.year, d.month);
    monthly[k] = (monthly[k] ?? 0) + daily[d]!;
  }
  final months = monthly.keys.toList()..sort();
  return [
    for (final m in months)
      TrendPoint(DateFormat('MMM yy').format(m), monthly[m]!, date: m),
  ];
}

// ── Monthly ────────────────────────────────────────────────────────────────

class MonthlySummary {
  const MonthlySummary({
    required this.newMembers,
    required this.renewals,
    required this.newRevenue,
    required this.renewalRevenue,
  });
  final int newMembers;
  final int renewals;
  final num newRevenue;
  final num renewalRevenue;
  num get revenue => newRevenue + renewalRevenue;
  int get total => newMembers + renewals;
  double get newPct => total == 0 ? 0 : newMembers / total * 100;
  double get renewalPct => total == 0 ? 0 : renewals / total * 100;
}

MonthlySummary monthlySummary(Map<String, dynamic> monthly) {
  final s = monthly['summary'] is Map ? monthly['summary'] as Map : const {};
  return MonthlySummary(
    newMembers: toNum(s['newRegistrationsCount']).toInt(),
    renewals: toNum(s['renewalCount']).toInt(),
    newRevenue: toNum(s['newRevenue']),
    renewalRevenue: toNum(s['renewalRevenue']),
  );
}

DateTime monthOnly(DateTime d) => DateTime(d.year, d.month);

/// [count] months ending at [month], oldest first.
List<DateTime> trailingMonths(DateTime month, int count) => [
  for (var i = count - 1; i >= 0; i--) DateTime(month.year, month.month - i),
];

// ── Body composition / progress ───────────────────────────────────────────

class BodyMetric {
  const BodyMetric(this.key, this.label, this.unit, {this.min = 0, this.max});
  final String key;
  final String label;
  final String unit;
  final double min;
  final double? max;
}

/// Top-level numeric log fields (keys match the backend model).
const List<BodyMetric> kCoreMetrics = [
  BodyMetric('weight', 'Weight', 'kg', max: 400),
  BodyMetric('height', 'Height', 'cm', max: 272),
  BodyMetric('bodyFatPercent', 'Body Fat', '%', max: 100),
  BodyMetric('muscleMass', 'Muscle Mass', 'kg', max: 200),
  BodyMetric('visceralFat', 'Visceral Fat', 'level', max: 60),
  BodyMetric('bodyWaterPercent', 'Body Water', '%', max: 100),
  BodyMetric('boneMass', 'Bone Mass', 'kg', max: 20),
  BodyMetric('metabolicAge', 'Metabolic Age', 'yrs', max: 120),
  BodyMetric('bmr', 'BMR', 'kcal', max: 6000),
];

/// `measurements.*` circumference fields (cm).
const List<BodyMetric> kCircumferences = [
  BodyMetric('waist', 'Waist', 'cm', max: 300),
  BodyMetric('hip', 'Hip', 'cm', max: 300),
  BodyMetric('chest', 'Chest', 'cm', max: 300),
  BodyMetric('neck', 'Neck', 'cm', max: 100),
  BodyMetric('thigh', 'Thigh', 'cm', max: 150),
  BodyMetric('calf', 'Calf', 'cm', max: 100),
  BodyMetric('muac', 'MUAC', 'cm', max: 100),
];

/// Metrics charted on the Progress tab.
const List<BodyMetric> kTrendMetrics = [
  BodyMetric('weight', 'Weight', 'kg'),
  BodyMetric('bodyFatPercent', 'Body Fat', '%'),
  BodyMetric('muscleMass', 'Muscle', 'kg'),
  BodyMetric('bodyWaterPercent', 'Water', '%'),
];

/// Validates one numeric input. Blank is allowed (all metrics optional).
String? validateMetric(String raw, BodyMetric m) {
  final t = raw.trim();
  if (t.isEmpty) return null;
  final v = double.tryParse(t);
  if (v == null) return 'Enter a number';
  if (v <= m.min) return 'Must be more than ${formatMetric(m.min)}';
  if (m.max != null && v > m.max!) {
    return 'Max ${formatMetric(m.max)} ${m.unit}';
  }
  return null;
}

List<Map<String, dynamic>> sortByRecorded(List<Map<String, dynamic>> history) =>
    [...history]..sort(
      (a, b) => (parseDate(a['recordedAt']) ?? DateTime(0)).compareTo(
        parseDate(b['recordedAt']) ?? DateTime(0),
      ),
    );

/// Points for one metric over time (entries missing the metric are skipped).
List<TrendPoint> metricTrend(List<Map<String, dynamic>> history, String key) {
  final out = <TrendPoint>[];
  for (final e in sortByRecorded(history)) {
    final v = toDoubleOrNull(e[key]);
    final d = parseDate(e['recordedAt']);
    if (v == null || d == null) continue;
    out.add(TrendPoint(DateFormat('d MMM yy').format(d), v, date: d));
  }
  return out;
}

/// Latest recorded value per metric (walks back so a log missing one metric
/// doesn't hide an earlier value).
Map<String, double> latestValues(List<Map<String, dynamic>> history) {
  final out = <String, double>{};
  for (final e in sortByRecorded(history).reversed) {
    for (final m in kCoreMetrics) {
      final v = toDoubleOrNull(e[m.key]);
      if (v != null) out.putIfAbsent(m.key, () => v);
    }
  }
  return out;
}
