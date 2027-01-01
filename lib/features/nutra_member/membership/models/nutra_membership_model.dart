double? _tryParseOptionalDouble(dynamic raw) {
  if (raw == null) return null;
  if (raw is num) return raw.toDouble();
  final trimmed = raw.toString().trim();
  if (trimmed.isEmpty || trimmed.toLowerCase() == 'null') return null;
  return double.tryParse(trimmed);
}

int? _tryParseOptionalInt(dynamic raw) {
  if (raw == null) return null;
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  final trimmed = raw.toString().trim();
  if (trimmed.isEmpty || trimmed.toLowerCase() == 'null') return null;
  return int.tryParse(trimmed);
}

bool? _tryParseOptionalBool(dynamic raw) {
  if (raw is bool) return raw;
  if (raw is String) {
    final s = raw.trim().toLowerCase();
    if (s == 'true' || s == '1') return true;
    if (s == 'false' || s == '0') return false;
  }
  return null;
}

String _extractTrainerName(dynamic raw) {
  if (raw == null) return '';
  if (raw is Map) {
    return (raw['name'] ?? raw['fullName'] ?? raw['trainerName'] ?? '')
        .toString()
        .trim();
  }
  final str = raw.toString().trim();
  if (str.toLowerCase() == 'null') return '';
  return str;
}

class PaymentHistoryItem {
  final String id;
  final String paymentDate;
  final double amount;
  final String paymentType;
  final String paymentMethod;
  final String description;
  final String status;
  final String startDate;
  final String membershipExpiryDate;
  final String nextPaymentDate;
  final String receiptNo;
  final String transactionId;
  final String planName;
  final double? planAmount;
  final double? paidAmount;
  final double? dueAmount;
  final double? discountValue;
  final String? discountType;
  final double? originalAmount;
  final double? finalAmount;
  final double? gstPercent;
  final String pdfUrl;
  final String membershipPlanId;
  final String notes;

  PaymentHistoryItem({
    required this.id,
    required this.paymentDate,
    required this.amount,
    required this.paymentType,
    required this.paymentMethod,
    required this.description,
    required this.status,
    required this.startDate,
    required this.membershipExpiryDate,
    required this.nextPaymentDate,
    this.receiptNo = '',
    this.transactionId = '',
    this.planName = '',
    this.planAmount,
    this.paidAmount,
    this.dueAmount,
    this.discountValue,
    this.discountType,
    this.originalAmount,
    this.finalAmount,
    this.gstPercent,
    this.pdfUrl = '',
    this.membershipPlanId = '',
    this.notes = '',
  });

  factory PaymentHistoryItem.fromJson(Map<String, dynamic> json) {
    return PaymentHistoryItem(
      id: json['_id']?.toString() ?? json['id']?.toString() ?? '',
      paymentDate:
          json['paymentDate']?.toString() ?? json['createdAt']?.toString() ?? '',
      amount: (json['amount'] as num?)?.toDouble() ??
          double.tryParse(json['amount']?.toString() ?? '') ??
          0.0,
      paymentType: json['paymentType']?.toString() ??
          json['type']?.toString() ??
          'Membership',
      paymentMethod: json['paymentMethod']?.toString() ??
          json['paymentMode']?.toString() ??
          'Online',
      description: json['description']?.toString() ?? '',
      status: json['status']?.toString() ?? 'Success',
      startDate: json['startDate']?.toString() ?? '',
      membershipExpiryDate: json['membershipExpiryDate']?.toString() ?? '',
      nextPaymentDate: json['nextPaymentDate']?.toString() ?? '',
      receiptNo: json['receiptNo']?.toString() ?? '',
      transactionId: (json['transactionId'] ?? json['referenceNumber'] ?? json['txnNo'] ?? '')
          .toString()
          .trim(),
      planName:
          (json['planName'] ?? json['membershipPlan'] ?? '').toString().trim(),
      planAmount: _tryParseOptionalDouble(json['planAmount']),
      paidAmount: _tryParseOptionalDouble(json['paidAmount']),
      dueAmount: _tryParseOptionalDouble(json['dueAmount']),
      discountValue:
          _tryParseOptionalDouble(json['discountValue'] ?? json['discount']),
      discountType: json['discountType']?.toString(),
      originalAmount: _tryParseOptionalDouble(json['originalAmount']),
      finalAmount: _tryParseOptionalDouble(json['finalAmount']),
      gstPercent: _tryParseOptionalDouble(json['gstPercent']),
      pdfUrl: (json['receiptPdfUrl'] ?? json['pdfUrl'] ?? '').toString().trim(),
      membershipPlanId: json['membershipPlanId'] is Map
          ? (json['membershipPlanId']['_id'] ??
                  json['membershipPlanId']['id'] ??
                  '')
              .toString()
              .trim()
          : (json['membershipPlanId'] ?? '').toString().trim(),
      notes: (json['notes'] ?? '').toString().trim(),
    );
  }
}

class NutraMemberProfileModel {
  final String id;
  final String name;
  final String status;
  final String? rawStatus;
  final String? rawMembershipStatus;
  final bool? rawIsActive;
  final bool? rawIsExpired;
  final String planId;
  final String membershipPlan;
  final String startDate;
  final String expiryDate;
  final double planAmount;
  final double paidAmount;
  final double dueAmount;
  final double discount;
  final double finalAmount;
  final double? recordedPlanAmount;
  final double? recordedPaidAmount;
  final double? recordedDueAmount;
  final double? recordedDiscount;
  final double? recordedFinalAmount;
  final String? paymentStatus;
  final String nextPaymentDate;
  final String batchTime;
  final String accessHours;
  final String assignTrainer;
  final String paymentMode;
  final String transactionId;
  final String paymentDate;
  final String notes;
  final int planDuration;
  final int? recordedPlanDuration;
  final bool hasPendingRenewal;
  final String? pendingRenewalStatus;
  final String email;
  final String phone;
  final String memberCode;
  final String fitnessGoals;
  final String medicalConditions;
  final String dietaryPreference;
  final List<PaymentHistoryItem> paymentHistory;

  NutraMemberProfileModel({
    required this.id,
    required this.name,
    required this.status,
    this.rawStatus,
    this.rawMembershipStatus,
    this.rawIsActive,
    this.rawIsExpired,
    this.planId = '',
    required this.membershipPlan,
    required this.startDate,
    required this.expiryDate,
    required this.planAmount,
    required this.paidAmount,
    required this.dueAmount,
    required this.discount,
    required this.finalAmount,
    this.recordedPlanAmount,
    this.recordedPaidAmount,
    this.recordedDueAmount,
    this.recordedDiscount,
    this.recordedFinalAmount,
    this.paymentStatus,
    required this.nextPaymentDate,
    required this.batchTime,
    this.accessHours = '',
    required this.assignTrainer,
    required this.paymentMode,
    required this.transactionId,
    required this.paymentDate,
    required this.notes,
    required this.planDuration,
    this.recordedPlanDuration,
    this.hasPendingRenewal = false,
    this.pendingRenewalStatus,
    this.email = '',
    this.phone = '',
    this.memberCode = '',
    this.fitnessGoals = '',
    this.medicalConditions = '',
    this.dietaryPreference = '',
    required this.paymentHistory,
  });

  /// True only when the billing record explicitly confirms no balance remains
  /// (e.g., settled payment status, non-zero paid covering final/plan amount,
  /// or explicit 100% discount to ₹0). A ₹0 final/paid balance without payment
  /// confirmation will return false so unconfirmed ₹0 does not claim "Fully paid".
  bool get isFullyPaidConfirmed {
    final due = recordedDueAmount;
    if (due == null || due > 0) return false;

    final pStatus = paymentStatus?.trim().toLowerCase() ?? '';
    if (pStatus == 'paid' ||
        pStatus == 'completed' ||
        pStatus == 'settled' ||
        pStatus == 'fully paid') {
      return true;
    }

    final paid = recordedPaidAmount ?? 0.0;
    final finalAmt = recordedFinalAmount;
    final planAmt = recordedPlanAmount ?? 0.0;
    final disc = recordedDiscount ?? 0.0;

    if (paid > 0 && (finalAmt == null || paid >= finalAmt)) {
      if (finalAmt != null && finalAmt > 0) return true;
      if (planAmt > 0 && paid >= (planAmt - disc).clamp(0.0, planAmt)) {
        return true;
      }
      if (finalAmt == null && planAmt == 0) return true;
    }

    if (planAmt > 0 &&
        disc >= planAmt &&
        finalAmt != null &&
        finalAmt <= 0) {
      return true;
    }

    if (paymentHistory.any((h) {
          final st = h.status.trim().toLowerCase();
          return h.amount > 0 &&
              (st == 'success' || st == 'paid' || st == 'completed');
        }) &&
        finalAmt != null &&
        finalAmt > 0 &&
        paid >= finalAmt) {
      return true;
    }

    return false;
  }

  factory NutraMemberProfileModel.fromJson(Map<String, dynamic> json) {
    final rawHist =
        json['paymentHistory'] is List ? json['paymentHistory'] as List : [];

    final rawStatus = json['status']?.toString().trim();
    final rawMembershipStatus =
        (json['membershipStatus'] ?? json['planStatus'])?.toString().trim();
    final rawIsActive = _tryParseOptionalBool(json['isActive']);
    final rawIsExpired = _tryParseOptionalBool(json['isExpired']);

    final recPlanAmt =
        _tryParseOptionalDouble(json['planAmount'] ?? json['amount']);
    final recPaidAmt = _tryParseOptionalDouble(json['paidAmount']);
    final recDueAmt = _tryParseOptionalDouble(json['dueAmount']);
    final recDiscount = _tryParseOptionalDouble(json['discount']);
    final recFinalAmt = _tryParseOptionalDouble(json['finalAmount']);
    final recDuration = _tryParseOptionalInt(json['planDuration']);

    final rawBatch = json['batchTime']?.toString().trim() ?? '';
    final rawAccess = json['accessHours']?.toString().trim() ?? '';
    final trainerFromField = _extractTrainerName(json['assignTrainer']);
    final trainerFromAlt = _extractTrainerName(json['trainerName']);
    final resolvedTrainer =
        trainerFromField.isNotEmpty ? trainerFromField : trainerFromAlt;
    final rawPayMode =
        (json['paymentMode'] ?? json['paymentMethod'])?.toString().trim() ?? '';

    final rawPlanObj = json['plan'];
    final resolvedPlanId = json['planId']?.toString().trim() ??
        json['membershipPlanId']?.toString().trim() ??
        (rawPlanObj is Map
            ? (rawPlanObj['_id'] ?? rawPlanObj['id'] ?? '').toString().trim()
            : '');
    final resolvedPlanName = json['membershipPlan']?.toString().trim() ??
        json['planName']?.toString().trim() ??
        (rawPlanObj is Map
            ? (rawPlanObj['name'] ?? rawPlanObj['planName'] ?? '')
                .toString()
                .trim()
            : '');

    final pendingFlag =
        _tryParseOptionalBool(json['hasPendingRenewal']) ??
            _tryParseOptionalBool(json['pendingRenewalRequest']) ??
            _tryParseOptionalBool(json['pendingRenewal']) ??
            false;
    final rawRenewalObj =
        json['renewalRequest'] ?? json['pendingRenewal'] ?? json['pendingRenewalRequest'];
    final nestedRenewalStatus = rawRenewalObj is Map
        ? rawRenewalObj['status']?.toString().trim()
        : null;
    final pendingList = json['pendingRequests'] ?? json['renewalRequests'];
    final bool hasPendingInList = pendingList is List &&
        pendingList.any((e) =>
            e is Map &&
            (e['status']?.toString().trim().toLowerCase() ?? 'pending') ==
                'pending');
    final pendingStatusStr =
        json['renewalStatus']?.toString().trim() ?? nestedRenewalStatus;

    return NutraMemberProfileModel(
      id: json['_id']?.toString() ?? json['id']?.toString() ?? '',
      name: json['name']?.toString() ??
          json['fullName']?.toString() ??
          json['memberName']?.toString() ??
          'Valued Member',
      status: (rawStatus != null && rawStatus.isNotEmpty)
          ? rawStatus
          : ((rawMembershipStatus != null && rawMembershipStatus.isNotEmpty)
              ? rawMembershipStatus
              : ''),
      rawStatus: (rawStatus != null && rawStatus.isNotEmpty) ? rawStatus : null,
      rawMembershipStatus:
          (rawMembershipStatus != null && rawMembershipStatus.isNotEmpty)
              ? rawMembershipStatus
              : null,
      rawIsActive: rawIsActive,
      rawIsExpired: rawIsExpired,
      planId: resolvedPlanId,
      membershipPlan: resolvedPlanName.isNotEmpty
          ? resolvedPlanName
          : 'Standard Membership',
      startDate: json['startDate']?.toString() ?? '',
      expiryDate: json['expiryDate']?.toString() ??
          json['membershipExpiryDate']?.toString() ??
          '',
      planAmount: recPlanAmt ?? 0.0,
      paidAmount: recPaidAmt ?? 0.0,
      dueAmount: recDueAmt ?? 0.0,
      discount: recDiscount ?? 0.0,
      finalAmount: recFinalAmt ?? 0.0,
      recordedPlanAmount: recPlanAmt,
      recordedPaidAmount: recPaidAmt,
      recordedDueAmount: recDueAmt,
      recordedDiscount: recDiscount,
      recordedFinalAmount: recFinalAmt,
      paymentStatus: json['paymentStatus']?.toString().trim(),
      nextPaymentDate: json['nextPaymentDate']?.toString() ?? '',
      batchTime: rawBatch.isNotEmpty ? rawBatch : 'Not recorded',
      accessHours: rawAccess,
      assignTrainer:
          resolvedTrainer.isNotEmpty ? resolvedTrainer : 'Not assigned',
      paymentMode: rawPayMode.isNotEmpty ? rawPayMode : 'Not recorded',
      transactionId: json['transactionId']?.toString() ?? '',
      paymentDate: json['paymentDate']?.toString() ?? '',
      notes: json['notes']?.toString() ?? '',
      planDuration: recDuration ?? 30,
      recordedPlanDuration: recDuration,
      hasPendingRenewal: pendingFlag ||
          hasPendingInList ||
          (pendingStatusStr != null &&
              pendingStatusStr.toLowerCase() == 'pending'),
      pendingRenewalStatus:
          (pendingStatusStr != null && pendingStatusStr.isNotEmpty)
              ? pendingStatusStr
              : null,
      email: json['email']?.toString().trim() ?? '',
      phone:
          (json['mobileNumber'] ?? json['phone'] ?? json['phoneNumber'] ?? '')
              .toString()
              .trim(),
      memberCode:
          (json['memberCode'] ?? json['membershipId'] ?? json['id'] ?? json['_id'] ?? '')
              .toString()
              .trim(),
      fitnessGoals:
          (json['fitnessGoal'] ?? json['fitnessGoals'] ?? json['goal'] ?? '')
              .toString()
              .trim(),
      medicalConditions:
          (json['medicalConditions'] ?? '').toString().trim(),
      dietaryPreference:
          (json['dietaryPreference'] ??
                  (json['consultationForm'] is Map
                      ? json['consultationForm']['dietaryPreference']
                      : null) ??
                  '')
              .toString()
              .trim(),
      paymentHistory: rawHist
          .whereType<Map>()
          .map((e) => PaymentHistoryItem.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }

  factory NutraMemberProfileModel.empty() {
    return NutraMemberProfileModel(
      id: '',
      name: 'Valued Member',
      status: '',
      membershipPlan: 'Standard Membership',
      startDate: '',
      expiryDate: '',
      planAmount: 0.0,
      paidAmount: 0.0,
      dueAmount: 0.0,
      discount: 0.0,
      finalAmount: 0.0,
      nextPaymentDate: '',
      batchTime: 'Not recorded',
      assignTrainer: 'Not assigned',
      paymentMode: 'Not recorded',
      transactionId: '',
      paymentDate: '',
      notes: '',
      planDuration: 30,
      paymentHistory: [],
    );
  }
}

class MembershipPlanModel {
  final String id;
  final String name;
  final String description;
  final double price;
  final String billingCycle;
  final int customDurationDays;
  final String accessHours;
  final int classesPerMonth;
  final int personalTrainingSessions;
  final int guestPasses;
  final List<String> features;

  MembershipPlanModel({
    required this.id,
    required this.name,
    required this.description,
    required this.price,
    required this.billingCycle,
    required this.customDurationDays,
    required this.accessHours,
    required this.classesPerMonth,
    required this.personalTrainingSessions,
    required this.guestPasses,
    required this.features,
  });

  factory MembershipPlanModel.fromJson(Map<String, dynamic> json) {
    final rawFeat = json['features'] is List ? json['features'] as List : [];
    return MembershipPlanModel(
      id: json['_id']?.toString() ?? json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? json['planName']?.toString() ?? 'Plan',
      description: json['description']?.toString() ?? '',
      price: (json['price'] as num?)?.toDouble() ??
          (json['amount'] as num?)?.toDouble() ??
          double.tryParse((json['price'] ?? json['amount'] ?? '').toString()) ??
          0.0,
      billingCycle: json['billingCycle']?.toString() ?? 'Monthly',
      customDurationDays: (json['customDurationDays'] as num?)?.toInt() ?? 30,
      accessHours: json['accessHours']?.toString() ?? '24/7',
      classesPerMonth: (json['classesPerMonth'] as num?)?.toInt() ?? -1,
      personalTrainingSessions:
          (json['personalTrainingSessions'] as num?)?.toInt() ?? 0,
      guestPasses: (json['guestPasses'] as num?)?.toInt() ?? 0,
      features: rawFeat.map((e) => e.toString()).toList(),
    );
  }
}

class AttendanceRecordModel {
  final String date;
  final String checkInTime;
  final String checkOutTime;
  final String totalHours;
  final String status;

  AttendanceRecordModel({
    required this.date,
    required this.checkInTime,
    required this.checkOutTime,
    required this.totalHours,
    required this.status,
  });

  factory AttendanceRecordModel.fromJson(Map<String, dynamic> json) {
    return AttendanceRecordModel(
      date: json['date']?.toString() ?? '',
      checkInTime: json['checkInTime']?.toString() ?? '',
      checkOutTime: json['checkOutTime']?.toString() ?? '',
      totalHours: json['totalHours']?.toString() ?? '—',
      status: json['status']?.toString() ?? 'Present',
    );
  }
}

class AttendanceStatsModel {
  final int present;
  final int absent;
  final int? totalWorkingDays;
  final double attendanceRate;

  AttendanceStatsModel({
    required this.present,
    required this.absent,
    this.totalWorkingDays,
    required this.attendanceRate,
  });

  int get workingDays => totalWorkingDays ?? (present + absent);

  factory AttendanceStatsModel.fromJson(Map<String, dynamic> json) {
    final present = (json['present'] as num?)?.toInt() ?? 0;
    final absent = (json['absent'] as num?)?.toInt() ?? 0;
    final rawWorking =
        _tryParseOptionalInt(json['workingDays'] ?? json['totalWorkingDays']);
    return AttendanceStatsModel(
      present: present,
      absent: absent,
      totalWorkingDays: rawWorking,
      attendanceRate: (json['attendanceRate'] as num?)?.toDouble() ?? 0.0,
    );
  }
}
