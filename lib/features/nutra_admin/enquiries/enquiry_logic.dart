import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// Pure helpers for the Enquiries module. Field names and rules mirror the
/// website (NutraAdminEnquiry.jsx) and `/api/gym/inquiry` so both show the
/// same data.

// ── Record helpers ───────────────────────────────────────────────────────────

/// `convertedToMember` holds a member id (or populated object) once converted;
/// it is never the boolean `true`, so test for presence, like the website.
bool isEnquiryConverted(Map e) {
  final ref = e['convertedToMember'];
  final hasRef = ref != null && ref != false && ref.toString().trim().isNotEmpty;
  return hasRef || (e['status'] ?? '').toString().toLowerCase() == 'converted';
}

String enquiryId(Map e) => (e['_id'] ?? e['id'] ?? '').toString();

/// Trimmed text, or `N/A` when missing.
String orNA(dynamic v) {
  if (v == null) return 'N/A';
  if (v is Map) return orNA(v['fullName'] ?? v['name']);
  final s = v.toString().trim();
  return s.isEmpty || s == 'null' ? 'N/A' : s;
}

DateTime? parseDate(dynamic v) {
  if (v == null) return null;
  final d = DateTime.tryParse(v.toString().trim());
  return d?.toLocal();
}

String formatDate(dynamic v, {String fallback = 'N/A'}) {
  final d = v is DateTime ? v : parseDate(v);
  return d == null ? fallback : DateFormat('dd/MM/yyyy').format(d);
}

String isoDate(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

/// Website `getAddedByName`: the assigned staff member, else the public form.
String addedBy(Map e, {List staff = const []}) {
  final s = e['assignedToStaff'];
  if (s == null || (s is String && s.isEmpty)) return 'Website / QR Code';
  if (s is Map) {
    final n = (s['fullName'] ?? s['name'] ?? s['username'] ?? '').toString().trim();
    return n.isEmpty ? 'Admin' : n;
  }
  for (final m in staff.whereType<Map>()) {
    if ((m['_id'] ?? m['id'])?.toString() == s.toString()) {
      final n = (m['fullName'] ?? m['name'] ?? m['username'] ?? '').toString().trim();
      if (n.isNotEmpty) return n;
    }
  }
  return 'Website / QR Code';
}

// ── WhatsApp ─────────────────────────────────────────────────────────────────

/// Digits in international form (India default, as on the website), or null
/// when the number cannot be a valid phone number.
String? whatsappNumber(dynamic raw) {
  if (raw == null) return null;
  var d = raw.toString().replaceAll(RegExp(r'\D'), '');
  if (d.startsWith('00')) d = d.substring(2);
  if (d.length == 11 && d.startsWith('0')) d = d.substring(1);
  if (d.length == 10) {
    // Indian mobiles start with 6–9.
    return RegExp(r'^[6-9]').hasMatch(d) ? '91$d' : null;
  }
  if (d.length >= 11 && d.length <= 15 && !d.startsWith('0')) return d;
  return null;
}

Uri whatsappUri(String number, {String? text}) =>
    Uri.https('wa.me', '/$number', text == null || text.isEmpty ? null : {'text': text});

// ── Membership conversion ────────────────────────────────────────────────────

/// Website `getPlanDurationDays`.
int planDurationDays(Map? plan) {
  if (plan == null) return 90;
  final cycle = (plan['billingCycle'] ?? '').toString().toLowerCase();
  final days = num.tryParse('${plan['customDurationDays']}');
  final months = num.tryParse('${plan['customDurationMonths']}');
  if (cycle == 'custom') {
    if (days != null && days > 0) return days.toInt();
    if (months != null && months > 0) return months.toInt() * 30;
  }
  switch (cycle) {
    case 'monthly':
      return 30;
    case 'quarterly':
      return 90;
    case 'half-yearly':
    case 'half yearly':
    case 'halfyearly':
      return 180;
    case 'yearly':
      return 365;
    case 'lifetime':
      return 3650;
  }
  final name = (plan['name'] ?? '').toString().toLowerCase();
  int? m(String unit) {
    final r = RegExp('(\\d+)\\s*$unit').firstMatch(name);
    return r == null ? null : int.parse(r.group(1)!);
  }

  final dd = m('day');
  if (dd != null) return dd;
  final w = m('week');
  if (w != null) return w * 7;
  final mo = m('month');
  if (mo != null) return mo * 30;
  final y = m('year');
  if (y != null) return y * 365;
  return 90;
}

double planPrice(Map? plan) => plan == null ? 0 : (num.tryParse('${plan['price']}') ?? 0).toDouble();

enum DiscountType { amount, percentage }

extension DiscountTypeApi on DiscountType {
  /// Value the backend expects.
  String get api => this == DiscountType.amount ? 'Amount' : 'Percentage';
}

class ConversionTotals {
  const ConversionTotals({
    required this.price,
    required this.discountAmount,
    required this.finalAmount,
    required this.due,
  });
  final double price, discountAmount, finalAmount, due;
}

/// Same arithmetic as the website.
ConversionTotals conversionTotals({
  required double price,
  required DiscountType type,
  required double discount,
  required double paid,
}) {
  final disc = type == DiscountType.percentage ? price * discount / 100 : discount;
  final fin = (price - disc).clamp(0, double.infinity).toDouble();
  final due = (fin - paid).clamp(0, double.infinity).toDouble();
  return ConversionTotals(price: price, discountAmount: disc, finalAmount: fin, due: due);
}

String money(num v) {
  final f = NumberFormat.decimalPattern('en_IN');
  final s = v == v.roundToDouble() ? f.format(v.round()) : NumberFormat('#,##,##0.00', 'en_IN').format(v);
  return '₹$s';
}

/// Field errors for the convert form; empty when valid.
Map<String, String> validateConversion({
  required Map? plan,
  required DiscountType type,
  required double? discount,
  required double? paid,
  required DateTime? start,
  required DateTime? end,
}) {
  final e = <String, String>{};
  final price = planPrice(plan);
  if (plan == null) e['plan'] = 'Select a membership plan';
  if (discount == null || discount < 0) {
    e['discount'] = 'Enter a valid discount';
  } else if (type == DiscountType.percentage && discount > 100) {
    e['discount'] = 'Discount cannot exceed 100%';
  } else if (type == DiscountType.amount && plan != null && discount > price) {
    e['discount'] = 'Discount cannot exceed the plan amount';
  }
  if (paid == null || paid < 0) {
    e['paid'] = 'Enter a valid amount';
  } else if (discount != null && e['discount'] == null) {
    final t = conversionTotals(price: price, type: type, discount: discount, paid: 0);
    if (paid > t.finalAmount) e['paid'] = 'Paid amount cannot exceed the final amount';
  }
  if (start == null) e['start'] = 'Select a start date';
  if (end == null) {
    e['end'] = 'Select an end date';
  } else if (start != null && !end.isAfter(start)) {
    e['end'] = 'End date must be after the start date';
  }
  return e;
}

/// Body for `POST /api/gym/inquiry/:id/convert-to-member` (website parity).
Map<String, dynamic> convertPayload({
  required Map plan,
  required String goal,
  required DiscountType type,
  required double discount,
  required double paid,
  required String paymentMode,
  required DateTime start,
  required DateTime end,
  required DateTime? nextPayment,
  required String? trainerId,
}) {
  final price = planPrice(plan);
  final t = conversionTotals(price: price, type: type, discount: discount, paid: paid);
  return {
    'conversionModule': 'nutra',
    'membershipPlan': (plan['name'] ?? '').toString(),
    if ((plan['_id'] ?? plan['id']) != null) 'membershipPlanId': (plan['_id'] ?? plan['id']).toString(),
    'planAmount': price,
    'planDuration': planDurationDays(plan),
    'assignTrainer': (trainerId == null || trainerId.isEmpty) ? 'Not assigned' : trainerId,
    if (goal.isNotEmpty) 'accessType': goal,
    'discountType': type.api,
    'discount': discount,
    'finalAmount': t.finalAmount,
    'paidAmount': paid,
    'dueAmount': t.due,
    'paymentMode': paymentMode,
    'startDate': isoDate(start),
    'endDate': isoDate(end),
    if (nextPayment != null) 'nextPaymentDate': isoDate(nextPayment),
  };
}

const paymentModes = ['Cash', 'Card', 'UPI', 'Bank Transfer'];

// ── Appointment ──────────────────────────────────────────────────────────────

const consultationModes = ['Online Video Call', 'Offline In-Person', 'Phone Call'];

/// "10:00 AM", as the website sends it.
String format12h(TimeOfDay t) {
  final h = t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod;
  final p = t.period == DayPeriod.am ? 'AM' : 'PM';
  return '${h.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')} $p';
}

String timeSlot(TimeOfDay start, TimeOfDay end) => '${format12h(start)} - ${format12h(end)}';

int _mins(TimeOfDay t) => t.hour * 60 + t.minute;

/// Parses "10:00 AM" / "14:30". Null when unreadable.
TimeOfDay? parseTime(String s) {
  final m = RegExp(r'(\d{1,2}):(\d{2})\s*(AM|PM)?', caseSensitive: false).firstMatch(s);
  if (m == null) return null;
  var h = int.parse(m.group(1)!);
  final min = int.parse(m.group(2)!);
  final p = m.group(3)?.toUpperCase();
  if (p == 'PM' && h < 12) h += 12;
  if (p == 'AM' && h == 12) h = 0;
  if (h > 23 || min > 59) return null;
  return TimeOfDay(hour: h, minute: min);
}

/// Existing appointment slot ("10:00 AM - 10:30 AM") as start/end.
(TimeOfDay, TimeOfDay)? parseTimeSlot(dynamic slot) {
  if (slot == null) return null;
  final parts = slot.toString().split(RegExp(r'\s*[-–—]\s*'));
  if (parts.length < 2) return null;
  final a = parseTime(parts[0]), b = parseTime(parts[1]);
  return a == null || b == null ? null : (a, b);
}

Map<String, String> validateAppointment({
  required String? mode,
  required DateTime? date,
  required TimeOfDay? start,
  required TimeOfDay? end,
  DateTime? now,
}) {
  final e = <String, String>{};
  if (mode == null || mode.isEmpty) e['mode'] = 'Select a consultation mode';
  final today = DateUtils.dateOnly(now ?? DateTime.now());
  if (date == null) {
    e['date'] = 'Select a date';
  } else if (DateUtils.dateOnly(date).isBefore(today)) {
    e['date'] = 'Date cannot be in the past';
  }
  if (start == null) e['start'] = 'Select a start time';
  if (end == null) e['end'] = 'Select an end time';
  if (start != null && end != null && _mins(end) <= _mins(start)) {
    e['end'] = 'End time must be after the start time';
  }
  if (e['date'] == null && start != null && date != null) {
    final at = DateTime(date.year, date.month, date.day, start.hour, start.minute);
    if (at.isBefore(now ?? DateTime.now())) e['start'] = 'Start time has already passed';
  }
  return e;
}

/// Body for `PUT /api/gym/inquiry/:id/schedule-appointment`.
Map<String, dynamic> appointmentPayload({
  required String mode,
  required DateTime date,
  required TimeOfDay start,
  required TimeOfDay end,
  String location = '',
  String notes = '',
}) => {
  'consultationMode': mode,
  'scheduledDate': isoDate(date),
  'timeSlot': timeSlot(start, end),
  'location': mode == 'Offline In-Person' ? location.trim() : '',
  'notes': notes.trim(),
};

// ── Listing & counts ─────────────────────────────────────────────────────────

/// Status filters. `All` hides converted enquiries, like the website.
const enquiryFilters = ['All', 'New', 'Follow-up', 'Converted'];

/// Query for one page of `GET /api/gym/inquiry`. Converted/Not Converted are
/// applied on the client (the API has no such filter).
Map<String, dynamic> enquiryQuery({
  required String filter,
  String search = '',
  String startDate = '',
  String endDate = '',
  String staff = '',
  int skip = 0,
  int limit = 100,
}) => {
  'skip': skip,
  'limit': limit,
  if (filter == 'Today Follow-up') 'todayFollowup': 'true',
  if (!const {'All', 'Not Converted', 'Today Follow-up'}.contains(filter)) 'status': filter,
  if (search.trim().isNotEmpty) 'search': search.trim(),
  if (startDate.isNotEmpty) 'startDate': startDate,
  if (endDate.isNotEmpty) 'endDate': endDate,
  if (staff.isNotEmpty) 'assignedToStaff': staff,
};

/// Client part of the filter, same as the website.
List<Map<String, dynamic>> applyEnquiryFilter(List<Map<String, dynamic>> list, String filter) {
  switch (filter) {
    case 'All':
    case 'Not Converted':
      return list.where((e) => !isEnquiryConverted(e)).toList();
    case 'Converted':
      return list.where(isEnquiryConverted).toList();
    default:
      return list;
  }
}

/// Drops repeated ids (pages can shift if records are added mid-fetch).
List<Map<String, dynamic>> dedupeEnquiries(Iterable<Map<String, dynamic>> list) {
  final seen = <String>{};
  return [
    for (final e in list)
      if (enquiryId(e).isEmpty || seen.add(enquiryId(e))) e,
  ];
}

/// Counts from `/api/gym/inquiry/stats/dashboard`, matching the website's
/// cards: "Total Enquiries" there is total minus converted.
class EnquiryCounts {
  const EnquiryCounts({this.total = 0, this.converted = 0});

  factory EnquiryCounts.fromStats(Map? stats) {
    num first(String k) {
      final v = stats?[k];
      if (v is List && v.isNotEmpty && v.first is Map) return (num.tryParse('${v.first['count']}') ?? 0);
      return 0;
    }

    return EnquiryCounts(total: first('total').toInt(), converted: first('converted').toInt());
  }

  /// Every enquiry, converted or not.
  final int total;
  final int converted;

  /// Enquiries still open — the website's "Total Enquiries" / "Not Converted".
  int get active => (total - converted).clamp(0, total);

  String get rate => total > 0 ? (converted / total * 100).toStringAsFixed(1) : '0.0';
}
