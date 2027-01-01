import 'package:nutraite/core/brand/brand.dart';
import 'dart:typed_data';

import 'package:excel/excel.dart' as excel_lib;
import 'package:intl/intl.dart';

/// Canonical payment statuses shown in the Payment Management UI.
const List<String> kPaymentStatusFilterOptions = [
  'All Status',
  'Pending',
  'Partially Paid',
  'Paid',
];

const List<String> kPaymentTypeFilterOptions = [
  'All',
  'Membership',
  'Training Session',
  'Classes',
  'Products',
];

const List<String> kRecordPaymentMethods = [
  'Cash',
  'UPI',
  'Card',
  'Bank Transfer',
  'Cheque',
  'Other',
];

/// The backend's `paymentMethod` enum spells the catch-all as "Others".
String paymentMethodApiValue(String label) =>
    label == 'Other' ? 'Others' : label;

/// Cheque details are kept in the payment's existing `referenceNumber`
/// (cheque number) and `notes` (bank + cheque date) fields.
String chequeNotes({required String bankName, required DateTime chequeDate}) =>
    'Cheque | Bank: ${bankName.trim()} | Cheque Date: ${DateFormat('dd/MM/yyyy').format(chequeDate)}';

const List<String> kRecordPaymentTypes = [
  'Membership',
  'Training Session',
  'Classes',
  'Products',
];

enum PaymentDateFilterMode { none, dateRange, month, year }

/// Represents a selected date range, month, or year filter.
class PaymentDateFilter {
  const PaymentDateFilter({
    this.mode = PaymentDateFilterMode.none,
    this.startDate,
    this.endDate,
    this.monthYear,
    this.month,
    this.year,
  });

  const PaymentDateFilter.none() : this();

  final PaymentDateFilterMode mode;
  final DateTime? startDate;
  final DateTime? endDate;
  final int? monthYear;
  final int? month;
  final int? year;

  bool get isActive => mode != PaymentDateFilterMode.none;

  DateTime? get effectiveStartDate {
    switch (mode) {
      case PaymentDateFilterMode.none:
        return null;
      case PaymentDateFilterMode.dateRange:
        return startDate;
      case PaymentDateFilterMode.month:
        if (monthYear == null || month == null) return null;
        return DateTime(monthYear!, month!, 1);
      case PaymentDateFilterMode.year:
        if (year == null) return null;
        return DateTime(year!, 1, 1);
    }
  }

  DateTime? get effectiveEndDate {
    switch (mode) {
      case PaymentDateFilterMode.none:
        return null;
      case PaymentDateFilterMode.dateRange:
        return endDate ?? startDate;
      case PaymentDateFilterMode.month:
        if (monthYear == null || month == null) return null;
        return DateTime(monthYear!, month! + 1, 0);
      case PaymentDateFilterMode.year:
        if (year == null) return null;
        return DateTime(year!, 12, 31);
    }
  }

  bool matches(DateTime? dt) {
    if (!isActive) return true;
    if (dt == null) return false;
    final local = dt.toLocal();
    final dayOnly = DateTime(local.year, local.month, local.day);
    final start = effectiveStartDate;
    final end = effectiveEndDate;
    if (start != null &&
        dayOnly.isBefore(DateTime(start.year, start.month, start.day))) {
      return false;
    }
    if (end != null &&
        dayOnly.isAfter(DateTime(end.year, end.month, end.day))) {
      return false;
    }
    return true;
  }

  String get dateChipLabel {
    if (mode != PaymentDateFilterMode.dateRange || startDate == null)
      return 'By Date';
    if (endDate == null || isSameDay(startDate!, endDate!)) {
      return DateFormat('dd MMM').format(startDate!);
    }
    if (startDate!.month == endDate!.month &&
        startDate!.year == endDate!.year) {
      return '${startDate!.day}–${endDate!.day} ${DateFormat('MMM').format(startDate!)}';
    }
    return '${DateFormat('dd MMM').format(startDate!)} – ${DateFormat('dd MMM').format(endDate!)}';
  }

  String get monthChipLabel {
    if (mode != PaymentDateFilterMode.month ||
        monthYear == null ||
        month == null) {
      return 'By Month';
    }
    return DateFormat('MMM yyyy').format(DateTime(monthYear!, month!, 1));
  }

  String get yearChipLabel {
    if (mode != PaymentDateFilterMode.year || year == null) return 'By Year';
    return '$year';
  }

  static bool isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}

class PaymentStats {
  const PaymentStats({
    this.totalRevenue = 0,
    this.thisMonthRevenue = 0,
    this.totalTransactions = 0,
    this.thisMonthTransactions = 0,
  });

  final double totalRevenue;
  final double thisMonthRevenue;
  final int totalTransactions;
  final int thisMonthTransactions;

  factory PaymentStats.fromJson(Map<String, dynamic> json) {
    return PaymentStats(
      totalRevenue: _toDouble(json['totalRevenue']),
      thisMonthRevenue: _toDouble(json['thisMonthRevenue']),
      totalTransactions: _toInt(json['totalTransactions']),
      thisMonthTransactions: _toInt(json['thisMonthTransactions']),
    );
  }
}

class PaymentMemberOption {
  const PaymentMemberOption({
    required this.id,
    required this.name,
    this.phone = '',
    this.email = '',
    this.membershipPlan = 'Active Plan',
    this.profileImage,
  });

  final String id;
  final String name;
  final String phone;
  final String email;
  final String membershipPlan;
  final String? profileImage;

  String get initial =>
      name.trim().isNotEmpty ? name.trim()[0].toUpperCase() : 'M';

  String get shortId => id.length > 8
      ? id.substring(id.length - 8).toUpperCase()
      : id.toUpperCase();

  bool matchesQuery(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return name.toLowerCase().contains(q) ||
        phone.toLowerCase().contains(q) ||
        email.toLowerCase().contains(q) ||
        id.toLowerCase().contains(q);
  }

  factory PaymentMemberOption.fromJson(Map<String, dynamic> json) {
    final rawName = _firstNonEmpty([
      json['name'],
      json['fullName'],
      json['memberName'],
      'Member',
    ]);
    final rawPlan = json['membershipPlan'] is Map
        ? _firstNonEmpty([
            (json['membershipPlan'] as Map)['name'],
            'Active Plan',
          ])
        : _firstNonEmpty([
            json['membershipPlan'],
            json['planName'],
            'Active Plan',
          ]);
    final img = _firstNonEmpty([
      json['profilePicture'],
      json['avatar'],
      json['image'],
    ]);
    return PaymentMemberOption(
      id: _firstNonEmpty([json['_id'], json['id'], json['memberId']]),
      name: rawName,
      phone: _firstNonEmpty([
        json['mobileNumber'],
        json['phone'],
        json['phoneNumber'],
      ]),
      email: _firstNonEmpty([json['email']]),
      membershipPlan: rawPlan,
      profileImage: img.isEmpty ? null : img,
    );
  }
}

class RecordPaymentPayload {
  const RecordPaymentPayload({
    required this.memberId,
    required this.amount,
    required this.paymentMethod,
    required this.paymentType,
    this.transactionId = '',
    this.description = '',
    this.referenceNumber = '',
    this.notes = '',
  });

  final String memberId;
  final double amount;

  /// UI label (e.g. "Other"); sent using the backend enum value.
  final String paymentMethod;
  final String paymentType;
  final String transactionId;
  final String description;

  /// Cheque number when paying by cheque.
  final String referenceNumber;
  final String notes;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'memberId': memberId,
      'amount': amount,
      'paymentMethod': paymentMethodApiValue(paymentMethod),
      'paymentType': paymentType,
      if (transactionId.trim().isNotEmpty)
        'transactionId': transactionId.trim(),
      if (description.trim().isNotEmpty) 'description': description.trim(),
      if (referenceNumber.trim().isNotEmpty)
        'referenceNumber': referenceNumber.trim(),
      if (notes.trim().isNotEmpty) 'notes': notes.trim(),
    };
  }
}

class PaymentRecord {
  const PaymentRecord({
    required this.id,
    required this.memberId,
    required this.memberName,
    this.memberPhone = '',
    this.memberEmail = '',
    this.memberCode = '',
    this.profileImage,
    required this.amount,
    this.paymentType = 'Membership',
    this.paymentMethod = 'Cash',
    this.paymentDate,
    this.rawStatus = '',
    this.transactionId = '',
    this.referenceNumber = '',
    this.description = '',
    this.notes = '',
    this.receiptNo = '',
    this.officialPdfUrl = '',
    this.planAmount = 0,
    this.originalAmount = 0,
    this.discountValue = 0,
    this.discountType = 'Amount',
    this.finalAmount = 0,
    this.paidAmount,
    this.dueAmount,
    this.memberPlanAmount = 0,
    this.memberOriginalAmount = 0,
    this.memberDiscountValue = 0,
    this.memberFinalAmount = 0,
    this.memberPaidAmount,
    this.memberDueAmount,
    this.planName = '',
    this.startDate,
    this.expiryDate,
    this.nextPaymentDate,
    this.trainerName = '',
    this.fitnessGoals = '',
    this.medicalConditions = '',
    this.rawJson = const <String, dynamic>{},
  });

  final String id;
  final String memberId;
  final String memberName;
  final String memberPhone;
  final String memberEmail;
  final String memberCode;
  final String? profileImage;
  final double amount;
  final String paymentType;
  final String paymentMethod;
  final DateTime? paymentDate;
  final String rawStatus;
  final String transactionId;
  final String referenceNumber;
  final String description;
  final String notes;
  final String receiptNo;
  final String officialPdfUrl;

  final double planAmount;
  final double originalAmount;
  final double discountValue;
  final String discountType;
  final double finalAmount;
  final double? paidAmount;
  final double? dueAmount;

  final double memberPlanAmount;
  final double memberOriginalAmount;
  final double memberDiscountValue;
  final double memberFinalAmount;
  final double? memberPaidAmount;
  final double? memberDueAmount;

  final String planName;
  final DateTime? startDate;
  final DateTime? expiryDate;
  final DateTime? nextPaymentDate;
  final String trainerName;
  final String fitnessGoals;
  final String medicalConditions;
  final Map<String, dynamic> rawJson;

  String get initial =>
      memberName.trim().isNotEmpty ? memberName.trim()[0].toUpperCase() : 'U';

  String get invoiceTag {
    if (id.isEmpty) return 'RECEIPT';
    return id.length > 8
        ? id.substring(id.length - 8).toUpperCase()
        : id.toUpperCase();
  }

  String get displayReceiptNo =>
      receiptNo.trim().isNotEmpty ? receiptNo.trim() : invoiceTag;

  String get displayNotes {
    if (notes.trim().isNotEmpty) return notes.trim();
    if (description.trim().isNotEmpty) return description.trim();
    return '';
  }

  String get displayPlanTitle {
    if (planName.trim().isNotEmpty) return planName.trim();
    if (displayNotes.isNotEmpty) return displayNotes;
    return paymentType.isNotEmpty ? paymentType : 'Membership Plan';
  }

  /// Effective base plan total before discount.
  double get effectivePlanTotal {
    if (originalAmount > 0) return originalAmount;
    if (memberOriginalAmount > 0) return memberOriginalAmount;
    if (planAmount > 0) return planAmount;
    if (memberPlanAmount > 0) return memberPlanAmount;
    if (finalAmount > 0) return finalAmount;
    if (memberFinalAmount > 0) return memberFinalAmount;
    return amount;
  }

  double get effectiveDiscount =>
      discountValue > 0 ? discountValue : memberDiscountValue;

  double get effectiveNetPlanTotal {
    if (finalAmount > 0) return finalAmount;
    if (memberFinalAmount > 0) return memberFinalAmount;
    final base = effectivePlanTotal;
    if (base > 0 && effectiveDiscount > 0) {
      return (base - effectiveDiscount).clamp(0.0, double.infinity);
    }
    return base > 0 ? base : amount;
  }

  double get effectiveTotalPaid => memberPaidAmount ?? paidAmount ?? amount;

  double get effectiveBalanceDue {
    if (dueAmount != null) return dueAmount!.clamp(0.0, double.infinity);
    if (memberDueAmount != null) {
      return memberDueAmount!.clamp(0.0, double.infinity);
    }
    if (effectiveNetPlanTotal > 0) {
      return (effectiveNetPlanTotal - effectiveTotalPaid).clamp(
        0.0,
        double.infinity,
      );
    }
    return 0.0;
  }

  bool get hasPlanFinancialSummary =>
      planAmount > 0 ||
      originalAmount > 0 ||
      finalAmount > 0 ||
      memberPlanAmount > 0 ||
      memberOriginalAmount > 0 ||
      memberFinalAmount > 0 ||
      (dueAmount != null && dueAmount! > 0) ||
      (memberDueAmount != null && memberDueAmount! > 0);

  /// Matches web `getPaymentStatus(payment)` logic cleanly across both formats.
  String get resolvedStatus {
    final s = rawStatus.trim();
    final lower = s.toLowerCase();
    if (lower == 'cancelled' || lower == 'canceled') return 'Cancelled';
    if (lower == 'failed') return 'Failed';
    if (lower == 'refunded') return 'Refunded';
    if (lower == 'pending' || lower == 'fully pending') return 'Pending';
    if (lower == 'partially paid' || lower == 'partial')
      return 'Partially Paid';

    final explicitDue = dueAmount ?? memberDueAmount;
    if (explicitDue != null && explicitDue <= 0) {
      return 'Paid';
    }

    final netPlan = effectiveNetPlanTotal;
    final paid = effectiveTotalPaid;
    if (netPlan > 0 && hasPlanFinancialSummary) {
      if (paid <= 0) return 'Pending';
      if (paid >= netPlan || (explicitDue != null && explicitDue <= 0)) {
        return 'Paid';
      }
      return 'Partially Paid';
    }

    if (lower == 'completed' ||
        lower == 'paid' ||
        lower == 'fully paid' ||
        s.isEmpty) {
      return 'Paid';
    }
    return s;
  }

  /// True for payments that contribute collected revenue (excludes pending/cancelled/failed/refunded).
  bool get isCollectedRevenue {
    final st = resolvedStatus;
    return st == 'Paid' || st == 'Partially Paid';
  }

  bool matchesStatusFilter(String filter) {
    if (filter == 'All' || filter == 'All Status') return true;
    return resolvedStatus == filter;
  }

  bool matchesTypeFilter(String filter) {
    if (filter == 'All' || filter == 'All Type') return true;
    return paymentType.toLowerCase() == filter.toLowerCase();
  }

  bool matchesSearch(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return memberName.toLowerCase().contains(q) ||
        memberPhone.toLowerCase().contains(q) ||
        memberEmail.toLowerCase().contains(q) ||
        transactionId.toLowerCase().contains(q) ||
        receiptNo.toLowerCase().contains(q) ||
        displayNotes.toLowerCase().contains(q);
  }

  bool isInMonthOf(DateTime now) {
    if (paymentDate == null) return false;
    final local = paymentDate!.toLocal();
    return local.year == now.year && local.month == now.month;
  }

  factory PaymentRecord.fromJson(Map<String, dynamic> json) {
    final memberMap = json['memberId'] is Map
        ? Map<String, dynamic>.from(json['memberId'] as Map)
        : const <String, dynamic>{};

    final resolvedMemberId = memberMap.isNotEmpty
        ? _firstNonEmpty([memberMap['_id'], memberMap['id']])
        : _firstNonEmpty([json['memberId']]);

    final memberName = _firstNonEmpty([
      json['memberName'],
      memberMap['fullName'],
      memberMap['name'],
      'Unknown Member',
    ]);

    final trainerObj = memberMap['assignedTrainer'] ?? memberMap['trainerId'];
    final trainerName = trainerObj is Map
        ? _firstNonEmpty([trainerObj['name'], trainerObj['fullName']])
        : _firstNonEmpty([json['trainerName']]);

    final avatar = _firstNonEmpty([
      json['memberProfilePicture'],
      memberMap['profilePicture'],
      memberMap['avatar'],
    ]);

    return PaymentRecord(
      id: _firstNonEmpty([json['_id'], json['id']]),
      memberId: resolvedMemberId,
      memberName: memberName,
      memberPhone: _firstNonEmpty([
        json['memberPhone'],
        memberMap['mobileNumber'],
        memberMap['phone'],
      ]),
      memberEmail: _firstNonEmpty([json['memberEmail'], memberMap['email']]),
      memberCode: _firstNonEmpty([
        json['memberCode'],
        memberMap['membershipId'],
        memberMap['memberCode'],
      ]),
      profileImage: avatar.isEmpty ? null : avatar,
      amount: _toDouble(json['amount']),
      paymentType: _firstNonEmpty([json['paymentType'], 'Membership']),
      paymentMethod: _firstNonEmpty([json['paymentMethod'], 'Cash']),
      paymentDate: _parseDate(json['paymentDate'] ?? json['createdAt']),
      rawStatus: _firstNonEmpty([json['status']]),
      transactionId: _firstNonEmpty([json['transactionId'], json['txnNo']]),
      referenceNumber: _firstNonEmpty([
        json['referenceNumber'],
        json['transactionId'],
      ]),
      description: _firstNonEmpty([json['description']]),
      notes: _firstNonEmpty([json['notes']]),
      receiptNo: _firstNonEmpty([json['receiptNo'], memberMap['receiptNo']]),
      officialPdfUrl: _firstNonEmpty([json['pdfUrl'], json['receiptPdfUrl']]),
      planAmount: _toDouble(json['planAmount']),
      originalAmount: _toDouble(json['originalAmount']),
      discountValue: _toDouble(json['discountValue'] ?? json['discount']),
      discountType: _firstNonEmpty([
        json['discountType'],
        memberMap['discountType'],
        'Amount',
      ]),
      finalAmount: _toDouble(json['finalAmount'] ?? json['netPrice']),
      paidAmount: _toNullableDouble(json['paidAmount']),
      dueAmount: _toNullableDouble(json['dueAmount']),
      memberPlanAmount: _toDouble(memberMap['planAmount']),
      memberOriginalAmount: _toDouble(memberMap['originalAmount']),
      memberDiscountValue: _toDouble(
        memberMap['discountValue'] ?? memberMap['discount'],
      ),
      memberFinalAmount: _toDouble(memberMap['finalAmount']),
      memberPaidAmount: _toNullableDouble(memberMap['paidAmount']),
      memberDueAmount: _toNullableDouble(memberMap['dueAmount']),
      planName: _firstNonEmpty([
        json['membershipPlan'],
        memberMap['membershipPlan'],
      ]),
      startDate: _parseDate(
        json['startDate'] ??
            memberMap['startDate'] ??
            memberMap['membershipStartDate'],
      ),
      expiryDate: _parseDate(
        json['membershipExpiryDate'] ?? json['endDate'] ?? memberMap['endDate'],
      ),
      nextPaymentDate: _parseDate(
        json['nextPaymentDate'] ?? memberMap['nextPaymentDate'],
      ),
      trainerName: trainerName,
      fitnessGoals: _firstNonEmpty([
        json['fitnessGoals'],
        memberMap['fitnessGoals'],
        memberMap['fitnessGoal'],
      ]),
      medicalConditions: _firstNonEmpty([
        json['medicalConditions'],
        memberMap['medicalConditions'],
      ]),
      rawJson: Map<String, dynamic>.from(json),
    );
  }
}

/// Formats currency cleanly using Indian digit grouping (e.g. `₹4,500`, `₹1,25,000`).
String formatInr(num value) {
  final formatter = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: value % 1 == 0 ? 0 : 2,
  );
  return formatter.format(value);
}

/// Formats decimal INR cleanly for tabular receipts (`₹2,700.00`).
String formatInrDecimal(num value) {
  final formatter = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 2,
  );
  return formatter.format(value);
}

/// Formats compact revenue KPI metrics matching Web Payment Management (`₹0.50L`, `₹0.32L`, `₹1.25L`, `₹850`).
String formatCompactRevenue(num value) {
  final sign = value < 0 ? '-' : '';
  final abs = value.abs().toDouble();
  if (abs >= 1000) {
    // Half-up rounding to 2 decimal places in Lakhs (e.g. 49900 -> 0.50L, 31500 -> 0.32L).
    final hundredths = ((abs / 1000.0) + 1e-9).round();
    return '$sign₹${(hundredths / 100.0).toStringAsFixed(2)}L';
  }
  return '$sign₹${abs.toStringAsFixed(0)}';
}

/// Deduplicates payment records by non-empty [PaymentRecord.id] while preserving order.
List<PaymentRecord> dedupePaymentRecords(Iterable<PaymentRecord> records) {
  final seen = <String>{};
  final result = <PaymentRecord>[];
  for (final record in records) {
    final id = record.id.trim();
    if (id.isEmpty || seen.add(id)) {
      result.add(record);
    }
  }
  return result;
}

/// Computes fallback [PaymentStats] from deduplicated records excluding cancelled/failed/refunded/pending rows.
PaymentStats computePaymentStats(
  Iterable<PaymentRecord> records, {
  DateTime? now,
}) {
  final target = now ?? DateTime.now();
  final unique = dedupePaymentRecords(records);
  double totalRevenue = 0;
  double monthRevenue = 0;
  int totalTxns = 0;
  int monthTxns = 0;

  for (final p in unique) {
    final st = p.resolvedStatus;
    if (st == 'Cancelled' || st == 'Failed' || st == 'Refunded') {
      continue;
    }
    totalTxns++;
    if (p.isCollectedRevenue) {
      totalRevenue += p.amount;
    }
    if (p.isInMonthOf(target)) {
      monthTxns++;
      if (p.isCollectedRevenue) {
        monthRevenue += p.amount;
      }
    }
  }

  return PaymentStats(
    totalRevenue: totalRevenue,
    thisMonthRevenue: monthRevenue,
    totalTransactions: totalTxns,
    thisMonthTransactions: monthTxns,
  );
}

String formatPaymentDate(DateTime? dt) {
  if (dt == null) return 'N/A';
  return DateFormat('dd/MM/yyyy').format(dt.toLocal());
}

String formatPaymentDateTime(DateTime? dt) {
  if (dt == null) return 'N/A';
  return DateFormat('dd/MM/yyyy  HH:mm').format(dt.toLocal());
}

/// Builds an Excel workbook (.xlsx) matching web `exportToExcel`.
Uint8List? buildPaymentsExcelBytes(List<PaymentRecord> payments) {
  final excel = excel_lib.Excel.createExcel();
  final defaultSheet = excel.getDefaultSheet();
  final sheet = excel['Payments'];
  excel.setDefaultSheet('Payments');
  if (defaultSheet != null && defaultSheet != 'Payments') {
    excel.delete(defaultSheet);
  }

  final headerStyle = excel_lib.CellStyle(
    bold: true,
    backgroundColorHex: excel_lib.ExcelColor.fromHexString(Brand.primaryCss),
    fontColorHex: excel_lib.ExcelColor.fromHexString('#FFFFFF'),
  );

  const headers = [
    'Member Name',
    'Phone',
    'Email',
    'Amount (INR)',
    'Type',
    'Method',
    'Date',
    'Status',
    'Transaction ID',
    'Notes',
  ];

  sheet.appendRow(headers.map((h) => excel_lib.TextCellValue(h)).toList());
  for (var col = 0; col < headers.length; col++) {
    sheet
            .cell(
              excel_lib.CellIndex.indexByColumnRow(
                columnIndex: col,
                rowIndex: 0,
              ),
            )
            .cellStyle =
        headerStyle;
  }

  for (final p in payments) {
    sheet.appendRow([
      excel_lib.TextCellValue(p.memberName),
      excel_lib.TextCellValue(p.memberPhone.isNotEmpty ? p.memberPhone : 'N/A'),
      excel_lib.TextCellValue(p.memberEmail.isNotEmpty ? p.memberEmail : 'N/A'),
      excel_lib.DoubleCellValue(p.amount),
      excel_lib.TextCellValue(p.paymentType),
      excel_lib.TextCellValue(p.paymentMethod),
      excel_lib.TextCellValue(formatPaymentDate(p.paymentDate)),
      excel_lib.TextCellValue(p.resolvedStatus),
      excel_lib.TextCellValue(
        p.transactionId.isNotEmpty ? p.transactionId : 'N/A',
      ),
      excel_lib.TextCellValue(p.displayNotes),
    ]);
  }

  final encoded = excel.encode();
  if (encoded == null) return null;
  return Uint8List.fromList(encoded);
}

String _firstNonEmpty(List<dynamic> candidates) {
  for (final item in candidates) {
    if (item == null) continue;
    final s = item.toString().trim();
    if (s.isNotEmpty && s.toLowerCase() != 'null') return s;
  }
  return '';
}

int _toInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.round();
  if (value is String) return num.tryParse(value.trim())?.round() ?? 0;
  return 0;
}

double _toDouble(dynamic value) {
  if (value is double) return value.isFinite ? value : 0.0;
  if (value is int) return value.toDouble();
  if (value is num) return value.toDouble();
  if (value is String) {
    return double.tryParse(value.replaceAll(RegExp(r'[^0-9.-]'), '').trim()) ??
        0.0;
  }
  return 0.0;
}

double? _toNullableDouble(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.isFinite ? value.toDouble() : null;
  final s = value.toString().trim();
  if (s.isEmpty || s.toLowerCase() == 'null') return null;
  return double.tryParse(s.replaceAll(RegExp(r'[^0-9.-]'), ''));
}

DateTime? _parseDate(dynamic value) {
  if (value == null) return null;
  return DateTime.tryParse(value.toString().trim());
}
