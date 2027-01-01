import 'package:nutraite/core/brand/brand.dart';
import 'dart:typed_data';
import 'package:intl/intl.dart';
import '../../../../core/constants/api_constants.dart';
import '../models/nutra_membership_model.dart';

/// How a clinic's Organization Settings -> Branding & Theme -> Brand Assets & Footer
/// configuration affects PDF and preview rendering.
enum ReceiptLetterheadMode {
  /// No letterhead uploaded or configured: render the standard web receipt design.
  standard,

  /// Admin uploaded a digital letterhead image (`letterheadBgUrl`): use it as
  /// the A4 page background and inset content within configured/safe margins.
  digitalLetterhead,

  /// Admin explicitly selected "Content only (no background)" for pre-printed
  /// stationery: blank background + configured clear space (default 45mm top, 25mm bottom).
  contentOnly,
}

class ClinicBrandingConfig {
  final String companyName;
  final String tagline;
  final String address;
  final String phone;
  final String email;
  final String website;
  final String logoUrl;
  final String letterheadBgUrl;
  final String signatureUrl;
  final String footerText;
  final int brandPrimaryColorHex;
  final double letterheadTopMm;
  final double letterheadBottomMm;
  final ReceiptLetterheadMode letterheadMode;

  const ClinicBrandingConfig({
    this.companyName = Brand.appName,
    this.tagline = '',
    this.address = '',
    this.phone = '',
    this.email = '',
    this.website = '',
    this.logoUrl = '',
    this.letterheadBgUrl = '',
    this.signatureUrl = '',
    this.footerText = '',
    this.brandPrimaryColorHex = BrandHex.staff,
    this.letterheadTopMm = 45.0,
    this.letterheadBottomMm = 25.0,
    this.letterheadMode = ReceiptLetterheadMode.standard,
  });

  factory ClinicBrandingConfig.fromSources({
    Map<String, dynamic>? hrSettings,
    Map<String, dynamic>? receiptOrganization,
  }) {
    final hr = hrSettings ?? const <String, dynamic>{};
    final org = receiptOrganization ?? const <String, dynamic>{};

    // Prefer the issuing clinic's Organization Profile fields (/api/hr/settings)
    // for clinic name, phone, and email, falling back to public receipt org info.
    final name = _firstNonEmpty([
      hr['companyName'],
      hr['legalEntityName'],
      org['companyName'],
      org['name'],
      hr['organizationName'],
      Brand.appName,
    ]);

    final tagline = _firstNonEmpty([org['tagline'], hr['tagline']]);
    final address = _formatAddress(hr['registeredAddress']).isNotEmpty
        ? _formatAddress(hr['registeredAddress'])
        : (_formatAddress(hr['corporateAddress']).isNotEmpty
            ? _formatAddress(hr['corporateAddress'])
            : _formatAddress(org['address']));
    final phone = _firstNonEmpty([hr['contactPhone'], hr['phone'], org['phone']]);
    final email = _firstNonEmpty([hr['contactEmail'], hr['email'], org['email']]);
    final website = _firstNonEmpty([hr['website'], org['website']]);

    // Company Logo from Branding & Theme (/api/hr/settings)
    final rawLogo = _firstNonEmpty([hr['logoUrl'], org['logoUrl']]);
    final rawLetterhead = _firstNonEmpty([
      hr['letterheadBgUrl'],
      org['letterheadBgUrl'],
    ]);
    final rawSignature = _firstNonEmpty([
      org['signature'],
      org['defaultSignatureUrl'],
      hr['defaultSignatureUrl'],
      hr['signatureUrl'],
    ]);
    final rawFooter = _firstNonEmpty([hr['footerText'], org['footerText']]);

    final topMm = _parseMarginMm(
      hr['letterheadTopMm'] ?? org['letterheadTopMm'],
      fallback: 45.0,
    );
    final bottomMm = _parseMarginMm(
      hr['letterheadBottomMm'] ?? org['letterheadBottomMm'],
      fallback: 25.0,
    );

    final rawMode = (hr['letterheadMode'] ?? org['letterheadMode'] ?? '')
        .toString()
        .trim()
        .toLowerCase();
    final bool explicitContentOnly = hr['contentOnly'] == true ||
        org['contentOnly'] == true ||
        hr['preprintedStationery'] == true ||
        rawMode == 'content_only' ||
        rawMode == 'contentonly' ||
        rawMode == 'preprinted';

    // When CompanyBranding.jsx saves "Content only (no background)", it submits
    // an empty string (`''`) for `letterheadBgUrl` alongside `letterheadTopMm` /
    // `letterheadBottomMm`. When a clinic has never touched Branding & Theme,
    // `letterheadBgUrl` is omitted/null and no branding override is saved.
    final bool hasSavedContentOnlyEmptyBg =
        hr.containsKey('letterheadBgUrl') &&
        hr['letterheadBgUrl'] is String &&
        (hr['letterheadBgUrl'] as String).trim().isEmpty &&
        (hr.containsKey('letterheadTopMm') ||
            hr.containsKey('letterheadBottomMm'));

    final ReceiptLetterheadMode mode;
    if (rawLetterhead.isNotEmpty) {
      mode = ReceiptLetterheadMode.digitalLetterhead;
    } else if (explicitContentOnly || hasSavedContentOnlyEmptyBg) {
      mode = ReceiptLetterheadMode.contentOnly;
    } else {
      mode = ReceiptLetterheadMode.standard;
    }

    final rawBrandHex =
        (hr['brandPrimaryColor'] ?? org['brandPrimaryColor'] ?? '')
            .toString()
            .trim()
            .toLowerCase();
    final bool isDefaultPlaceholderColor = rawBrandHex.isEmpty ||
        rawBrandHex == '#000000' ||
        rawBrandHex == '#000' ||
        rawBrandHex == '#ffffff' ||
        rawBrandHex == '#fff';
    final colorHex = _parseHexColor(
      isDefaultPlaceholderColor ? '#0D9488' : rawBrandHex,
    );

    return ClinicBrandingConfig(
      companyName: name,
      tagline: tagline,
      address: address,
      phone: phone,
      email: email,
      website: website,
      logoUrl: resolveAssetUrl(rawLogo),
      letterheadBgUrl: resolveAssetUrl(rawLetterhead),
      signatureUrl: resolveAssetUrl(rawSignature),
      footerText: rawFooter,
      brandPrimaryColorHex: colorHex,
      letterheadTopMm: topMm,
      letterheadBottomMm: bottomMm,
      letterheadMode: mode,
    );
  }

  static String resolveAssetUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed.toLowerCase() == 'null') return '';
    if (trimmed.startsWith('http://') ||
        trimmed.startsWith('https://') ||
        trimmed.startsWith('data:')) {
      return trimmed;
    }
    final base = ApiConstants.imageBaseUrl.replaceAll(RegExp(r'/+$'), '');
    final cleaned = trimmed.replaceAll(RegExp(r'^/+'), '');
    return '$base/$cleaned';
  }

  static String _firstNonEmpty(List<dynamic> candidates) {
    for (final c in candidates) {
      if (c == null) continue;
      final s = c.toString().trim();
      if (s.isNotEmpty && s.toLowerCase() != 'null') return s;
    }
    return '';
  }

  static String _formatAddress(dynamic raw) {
    if (raw == null) return '';
    if (raw is String) {
      return raw.trim().toLowerCase() == 'null' ? '' : raw.trim();
    }
    if (raw is Map) {
      final parts = [
        raw['street'],
        raw['city'],
        raw['state'],
        raw['zipCode'],
        raw['country'],
      ]
          .map((e) => (e ?? '').toString().trim())
          .where((s) => s.isNotEmpty && s.toLowerCase() != 'null')
          .toList();
      return parts.join(', ');
    }
    return '';
  }

  static double _parseMarginMm(dynamic raw, {required double fallback}) {
    if (raw == null) return fallback;
    final val = (raw is num) ? raw.toDouble() : double.tryParse(raw.toString().trim());
    if (val == null || val.isNaN || !val.isFinite) return fallback;
    return val.clamp(0.0, 120.0);
  }

  static int _parseHexColor(String hex) {
    final clean = hex.replaceAll('#', '').trim();
    if (clean.length == 6) {
      final parsed = int.tryParse('FF$clean', radix: 16);
      if (parsed != null) return parsed;
    } else if (clean.length == 8) {
      final parsed = int.tryParse(clean, radix: 16);
      if (parsed != null) return parsed;
    }
    return BrandHex.staff;
  }
}

class ReceiptTransactionRow {
  final String date;
  final String type;
  final String method;
  final double amount;
  final bool isSelected;

  const ReceiptTransactionRow({
    required this.date,
    required this.type,
    required this.method,
    required this.amount,
    this.isSelected = false,
  });
}

class ReceiptLoadedAssets {
  final Uint8List? logoBytes;
  final Uint8List? letterheadBytes;
  final Uint8List? signatureBytes;

  const ReceiptLoadedAssets({
    this.logoBytes,
    this.letterheadBytes,
    this.signatureBytes,
  });
}

class MemberReceiptData {
  final ClinicBrandingConfig branding;
  final String memberName;
  final String memberPhone;
  final String memberEmail;
  final String memberCode;
  final String receiptNo;
  final String txnNo;
  final String receiptDate;
  final String paymentMode;
  final String paymentStatus;
  final String paymentType;
  final String planName;
  final String billingCycle;
  final String planLabel;
  final String startDate;
  final String endDate;
  final double planValue;
  final String discountDisplay;
  final double netPlanValue;
  final double thisTransactionAmount;
  final double totalPaid;
  final double dueAmount;
  final String nextPaymentDate;
  final double gstPercent;
  final double taxableValue;
  final double gstAmount;
  final List<ReceiptTransactionRow> transactions;
  final String bodyGoals;
  final String assignedSpecialist;
  final String clinicalConditions;
  final String dietaryPreferences;
  final String amountInWords;
  final String authorizedSignatory;
  final String termsAndConditions;
  final String officialPdfUrl;

  const MemberReceiptData({
    required this.branding,
    required this.memberName,
    required this.memberPhone,
    required this.memberEmail,
    required this.memberCode,
    required this.receiptNo,
    required this.txnNo,
    required this.receiptDate,
    required this.paymentMode,
    required this.paymentStatus,
    required this.paymentType,
    required this.planName,
    required this.billingCycle,
    required this.planLabel,
    required this.startDate,
    required this.endDate,
    required this.planValue,
    required this.discountDisplay,
    required this.netPlanValue,
    required this.thisTransactionAmount,
    required this.totalPaid,
    required this.dueAmount,
    required this.nextPaymentDate,
    this.gstPercent = 0.0,
    this.taxableValue = 0.0,
    this.gstAmount = 0.0,
    this.transactions = const [],
    this.bodyGoals = '',
    this.assignedSpecialist = '',
    this.clinicalConditions = '',
    this.dietaryPreferences = '',
    required this.amountInWords,
    this.authorizedSignatory = 'Admin',
    this.termsAndConditions = '',
    this.officialPdfUrl = '',
  });

  bool get hasClinicalProfile =>
      bodyGoals.isNotEmpty ||
      assignedSpecialist.isNotEmpty ||
      clinicalConditions.isNotEmpty ||
      dietaryPreferences.isNotEmpty;

  String get sanitizedFileName {
    final cleaned = receiptNo
        .trim()
        .replaceAll(RegExp(r'[^a-zA-Z0-9_-]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return 'Receipt-${cleaned.isEmpty ? 'Payment' : cleaned}.pdf';
  }

  /// Combines the official receipt endpoint payload (`member`, `organization`)
  /// with clinic branding settings and fallback member/payment history details,
  /// reproducing the web `memberReceiptPDF.js` calculations cleanly.
  factory MemberReceiptData.resolve({
    required PaymentHistoryItem payment,
    required NutraMemberProfileModel memberProfile,
    Map<String, dynamic>? receiptPayload,
    Map<String, dynamic>? hrSettings,
  }) {
    final rawMember = receiptPayload?['member'] is Map
        ? Map<String, dynamic>.from(receiptPayload!['member'] as Map)
        : (receiptPayload != null &&
                receiptPayload['organization'] == null &&
                receiptPayload.containsKey('receiptNo')
            ? Map<String, dynamic>.from(receiptPayload)
            : const <String, dynamic>{});

    final rawOrg = receiptPayload?['organization'] is Map
        ? Map<String, dynamic>.from(receiptPayload!['organization'] as Map)
        : const <String, dynamic>{};

    final branding = ClinicBrandingConfig.fromSources(
      hrSettings: hrSettings,
      receiptOrganization: rawOrg,
    );

    final officialPdfUrl = ClinicBrandingConfig.resolveAssetUrl(
      (receiptPayload?['pdfUrl'] ??
              receiptPayload?['receiptPdfUrl'] ??
              rawMember['receiptPdfUrl'] ??
              rawMember['pdfUrl'] ??
              payment.pdfUrl)
          .toString(),
    );

    final memberName = _firstNonEmpty([
      rawMember['fullName'],
      rawMember['name'],
      memberProfile.name,
      'Member',
    ]);
    final memberPhone = _firstNonEmpty([
      rawMember['mobileNumber'],
      rawMember['mobile'],
      rawMember['phone'],
      memberProfile.phone,
    ]);
    final memberEmail = _firstNonEmpty([
      rawMember['email'],
      memberProfile.email,
    ]);
    final memberCode = _firstNonEmpty([
      rawMember['memberCode'],
      rawMember['membershipId'],
      memberProfile.memberCode,
      memberProfile.id,
      'N/A',
    ]);

    final fallbackRecNo = payment.id.isNotEmpty
        ? 'NUTRA-${payment.id.substring((payment.id.length - 6).clamp(0, payment.id.length)).toUpperCase()}'
        : (memberProfile.id.isNotEmpty
            ? 'NUTRA-${memberProfile.id.substring((memberProfile.id.length - 6).clamp(0, memberProfile.id.length)).toUpperCase()}'
            : 'NUTRA-RECEIPT');
    final receiptNo = _firstNonEmpty([
      rawMember['receiptNo'],
      payment.receiptNo,
      fallbackRecNo,
    ]);

    final fallbackTxnNo = payment.id.isNotEmpty
        ? 'TXN-${payment.id.substring((payment.id.length - 8).clamp(0, payment.id.length)).toUpperCase()}'
        : '';
    final txnNo = _firstNonEmpty([
      rawMember['txnNo'],
      rawMember['transactionId'],
      payment.transactionId,
      memberProfile.transactionId,
      fallbackTxnNo,
      'N/A',
    ]);

    final rawPayDate = _firstNonEmpty([
      rawMember['paymentDate'],
      payment.paymentDate,
      memberProfile.paymentDate,
    ]);
    final receiptDate = formatReceiptDate(rawPayDate);

    final paymentMode = _firstNonEmpty([
      rawMember['paymentMode'],
      rawMember['paymentMethod'],
      payment.paymentMethod,
      memberProfile.paymentMode,
      'Cash',
    ]);
    final paymentType = _firstNonEmpty([
      rawMember['paymentType'],
      payment.paymentType,
      'Membership',
    ]);

    final planName = _firstNonEmpty([
      rawMember['membershipPlan'],
      payment.planName,
      memberProfile.membershipPlan,
      'Membership',
    ]);
    final planDetails = rawMember['planDetails'] is Map
        ? Map<String, dynamic>.from(rawMember['planDetails'] as Map)
        : const <String, dynamic>{};
    final billingCycle = _firstNonEmpty([
      rawMember['planDuration'],
      rawMember['duration'],
      planDetails['billingCycle'],
      memberProfile.recordedPlanDuration != null
          ? '${memberProfile.recordedPlanDuration} Days'
          : '',
    ]);
    final planLabel =
        billingCycle.isNotEmpty ? '$planName ($billingCycle)' : planName;

    final rawStart = _firstNonEmpty([
      rawMember['startDate'],
      payment.startDate,
      memberProfile.startDate,
    ]);
    final startDate = formatReceiptDate(rawStart);

    final rawEnd = _firstNonEmpty([
      rawMember['endDate'],
      rawMember['membershipExpiryDate'],
      rawMember['expiryDate'],
      payment.membershipExpiryDate,
      memberProfile.expiryDate,
    ]);
    final String endDate = rawEnd.isNotEmpty
        ? formatReceiptDate(rawEnd)
        : _deriveEndDate(
            rawStart,
            billingCycle,
            '$planName ${(rawMember['notes'] ?? memberProfile.notes).toString()}',
          );

    // Discount & Totals matching web `memberReceiptPDF.js` lines 182-238:
    // Keep Net Plan Value (netPrice) and Amount Paid strictly separate!
    final double discountVal = _parseDouble(
      rawMember['discountValue'] ??
          rawMember['discount'] ??
          payment.discountValue ??
          memberProfile.recordedDiscount,
    );
    final rawDiscountType =
        (rawMember['discountType'] ?? payment.discountType ?? '').toString().toLowerCase();
    final bool isPercentDiscount =
        rawDiscountType.contains('percent') || rawDiscountType.contains('%');

    final double? explicitFinal = _parseOptionalDouble(
      rawMember['finalAmount'] ??
          rawMember['netPrice'] ??
          payment.finalAmount ??
          memberProfile.recordedFinalAmount,
    );
    final double? explicitOrig = _parseOptionalDouble(
      rawMember['originalAmount'] ??
          rawMember['mrp'] ??
          payment.originalAmount,
    );
    final double? explicitPlanAmt = _parseOptionalDouble(
      rawMember['planAmount'] ?? payment.planAmount ?? memberProfile.recordedPlanAmount,
    );

    final double txnAmount = _parseDouble(
      rawMember['txnAmount'] ?? rawMember['amount'] ?? payment.amount,
    );

    double mrp = explicitOrig ?? 0.0;
    if (mrp <= 0 && (explicitPlanAmt ?? 0.0) > 0) {
      mrp = explicitPlanAmt!;
    }

    double netPrice = (explicitFinal != null && explicitFinal > 0) ? explicitFinal : 0.0;
    if (netPrice <= 0) {
      if (mrp > 0 && discountVal > 0) {
        netPrice = isPercentDiscount
            ? (mrp - (mrp * discountVal) / 100.0).clamp(0.0, double.infinity)
            : (mrp - discountVal).clamp(0.0, double.infinity);
      } else if ((explicitPlanAmt ?? 0.0) > 0) {
        netPrice = explicitPlanAmt!;
      } else {
        netPrice = txnAmount;
      }
    }

    if (mrp <= 0 || mrp < netPrice) {
      if (discountVal > 0) {
        if (isPercentDiscount && discountVal < 100) {
          mrp = netPrice / (1.0 - (discountVal / 100.0));
        } else {
          mrp = netPrice + discountVal;
        }
      } else {
        mrp = netPrice;
      }
    }

    String discountDisplay = '₹0.00';
    if (discountVal > 0) {
      discountDisplay = isPercentDiscount
          ? '${_cleanNumberStr(discountVal)}%'
          : '₹${discountVal.toStringAsFixed(2)}';
    } else if (mrp - netPrice > 0.005) {
      discountDisplay = '₹${(mrp - netPrice).toStringAsFixed(2)}';
    }

    final double paid = _parseDouble(
      rawMember['totalPaid'] ??
          rawMember['paidAmount'] ??
          payment.paidAmount ??
          memberProfile.recordedPaidAmount ??
          txnAmount,
    );

    final double? explicitDue = _parseOptionalDouble(
      rawMember['balanceDue'] ?? rawMember['dueAmount'] ?? payment.dueAmount,
    );
    final double balance = explicitDue != null
        ? explicitDue.clamp(0.0, double.infinity)
        : (netPrice - paid).clamp(0.0, double.infinity);

    final String paymentStatus = (balance <= 0 || (netPrice > 0 && paid >= netPrice))
        ? 'COMPLETED'
        : (paid > 0 ? 'PARTIALLY PAID' : 'PENDING');

    final double gstPercent = _parseDouble(
      rawMember['gstPercent'] ?? payment.gstPercent,
    );
    double taxableValue = netPrice;
    double gstAmount = 0.0;
    if (gstPercent > 0) {
      taxableValue = netPrice / (1.0 + gstPercent / 100.0);
      gstAmount = netPrice - taxableValue;
    }

    String dueDate = '-';
    if (balance > 0) {
      final explicitDueDate = _firstNonEmpty([
        rawMember['nextPaymentDate'],
        rawMember['dueDate'],
        payment.nextPaymentDate,
        memberProfile.nextPaymentDate,
      ]);
      dueDate = explicitDueDate.isNotEmpty
          ? formatReceiptDate(explicitDueDate)
          : formatReceiptDate(DateTime.now().add(const Duration(days: 14)).toIso8601String());
    }

    // Build transaction history rows for this receipt.
    final List<ReceiptTransactionRow> txRows = [];
    final rawTxList = receiptPayload?['transactions'] ?? rawMember['transactions'];
    if (rawTxList is List && rawTxList.isNotEmpty) {
      for (final rawTx in rawTxList) {
        if (rawTx is! Map) continue;
        final tx = Map<String, dynamic>.from(rawTx);
        final txId = (tx['_id'] ?? tx['id'] ?? '').toString();
        txRows.add(
          ReceiptTransactionRow(
            date: formatReceiptDate(tx['paymentDate']?.toString() ?? rawPayDate),
            type: _firstNonEmpty([tx['paymentType'], tx['type'], paymentType]),
            method: _firstNonEmpty([tx['paymentMethod'], tx['paymentMode'], paymentMode]),
            amount: _parseDouble(tx['amount'] ?? tx['paidAmount']),
            isSelected: payment.id.isNotEmpty && txId == payment.id,
          ),
        );
      }
    }
    if (txRows.isEmpty) {
      txRows.add(
        ReceiptTransactionRow(
          date: receiptDate,
          type: paymentType,
          method: paymentMode,
          amount: txnAmount,
          isSelected: true,
        ),
      );
    }

    final bodyGoals = _firstNonEmpty([
      rawMember['fitnessGoals'],
      rawMember['goal'],
      memberProfile.fitnessGoals,
    ]);
    final rawSpecialist = _firstNonEmpty([
      rawMember['nutritionist'],
      rawMember['assignTrainer'],
      memberProfile.assignTrainer == 'Not assigned'
          ? ''
          : memberProfile.assignTrainer,
    ]);
    final clinicalConditions = _firstNonEmpty([
      rawMember['medicalConditions'],
      memberProfile.medicalConditions,
    ]);
    final dietaryPreferences = _firstNonEmpty([
      rawMember['dietaryPreference'],
      memberProfile.dietaryPreference,
    ]);

    final authorizedSignatory = _firstNonEmpty([
      rawOrg['collectedBy'],
      rawMember['addedBy'],
      'Admin',
    ]);

    final termsAndConditions = _firstNonEmpty([
      planDetails['termsAndConditions'],
      rawMember['termsAndConditions'],
    ]);

    return MemberReceiptData(
      branding: branding,
      memberName: memberName,
      memberPhone: memberPhone,
      memberEmail: memberEmail,
      memberCode: memberCode,
      receiptNo: receiptNo,
      txnNo: txnNo,
      receiptDate: receiptDate,
      paymentMode: paymentMode,
      paymentStatus: paymentStatus,
      paymentType: paymentType,
      planName: planName,
      billingCycle: billingCycle,
      planLabel: planLabel,
      startDate: startDate,
      endDate: endDate,
      planValue: mrp,
      discountDisplay: discountDisplay,
      netPlanValue: netPrice,
      thisTransactionAmount: txnAmount,
      totalPaid: paid,
      dueAmount: balance,
      nextPaymentDate: dueDate,
      gstPercent: gstPercent,
      taxableValue: taxableValue,
      gstAmount: gstAmount,
      transactions: txRows,
      bodyGoals: bodyGoals,
      assignedSpecialist: rawSpecialist,
      clinicalConditions: clinicalConditions,
      dietaryPreferences: dietaryPreferences,
      amountInWords: 'Amount In Words (Current Payment): Rupees ${numberToIndianWords(txnAmount)} Only',
      authorizedSignatory: authorizedSignatory,
      termsAndConditions: termsAndConditions,
      officialPdfUrl: officialPdfUrl,
    );
  }

  /// Matches web `formatDate` (`dd/MM/yyyy` or `'N/A'`).
  static String formatReceiptDate(String? value) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty || trimmed.toLowerCase() == 'null') return 'N/A';
    final datePart = trimmed.split('T').first.split(' ').first;
    final isoMatch = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(datePart);
    if (isoMatch != null) {
      final y = isoMatch.group(1)!;
      final m = isoMatch.group(2)!.padLeft(2, '0');
      final d = isoMatch.group(3)!.padLeft(2, '0');
      return '$d/$m/$y';
    }
    final parsed = DateTime.tryParse(trimmed);
    if (parsed != null) {
      return DateFormat('dd/MM/yyyy').format(parsed.toLocal());
    }
    return 'N/A';
  }

  static String _deriveEndDate(String rawStart, String durationStr, String hintText) {
    if (rawStart.isEmpty) return '-';
    final start = DateTime.tryParse(rawStart);
    if (start == null) return '-';

    final ds = durationStr.toLowerCase();
    final desc = hintText.toLowerCase();
    int months = 0;
    int days = 0;

    final numMatch = RegExp(r'\d+').firstMatch(ds);
    final numVal = numMatch != null ? (int.tryParse(numMatch.group(0)!) ?? 0) : 0;

    if (ds.contains('month')) {
      months = numVal > 0 ? numVal : 1;
    } else if (ds.contains('quarter')) {
      months = 3;
    } else if (ds.contains('half')) {
      months = 6;
    } else if (ds.contains('year')) {
      months = 12;
    } else if (numVal > 0 && ds.contains('day')) {
      days = numVal;
    }

    if (months == 0 && days == 0) {
      final dayMatch = RegExp(r'(\d+)\s*days?').firstMatch(desc);
      final monthMatch = RegExp(r'(\d+)\s*months?').firstMatch(desc);
      if (dayMatch != null) {
        days = int.tryParse(dayMatch.group(1)!) ?? 0;
      } else if (monthMatch != null) {
        months = int.tryParse(monthMatch.group(1)!) ?? 0;
      }
    }

    if (months == 0 && days == 0) return '-';
    final end = months > 0
        ? DateTime(start.year, start.month + months, start.day)
        : start.add(Duration(days: days));
    return DateFormat('dd/MM/yyyy').format(end);
  }

  static String numberToIndianWords(num value) {
    int n = value.floor();
    final int paise = ((value - n) * 100).round();
    final String wholeWords = _intToWords(n);
    if (paise > 0 && paise < 100) {
      return '$wholeWords and ${_intToWords(paise)} Paise';
    }
    return wholeWords;
  }

  static String _intToWords(int num) {
    const ones = [
      '',
      'One',
      'Two',
      'Three',
      'Four',
      'Five',
      'Six',
      'Seven',
      'Eight',
      'Nine',
      'Ten',
      'Eleven',
      'Twelve',
      'Thirteen',
      'Fourteen',
      'Fifteen',
      'Sixteen',
      'Seventeen',
      'Eighteen',
      'Nineteen',
    ];
    const tens = [
      '',
      '',
      'Twenty',
      'Thirty',
      'Forty',
      'Fifty',
      'Sixty',
      'Seventy',
      'Eighty',
      'Ninety',
    ];

    if (num == 0) return 'Zero';
    if (num < 0) return 'Minus ${_intToWords(-num)}';

    final buf = StringBuffer();
    if (num ~/ 10000000 > 0) {
      buf.write('${_intToWords(num ~/ 10000000)} Crore ');
      num %= 10000000;
    }
    if (num ~/ 100000 > 0) {
      buf.write('${_intToWords(num ~/ 100000)} Lakh ');
      num %= 100000;
    }
    if (num ~/ 1000 > 0) {
      buf.write('${_intToWords(num ~/ 1000)} Thousand ');
      num %= 1000;
    }
    if (num ~/ 100 > 0) {
      buf.write('${_intToWords(num ~/ 100)} Hundred ');
      num %= 100;
    }
    if (num > 0) {
      if (num < 20) {
        buf.write('${ones[num]} ');
      } else {
        buf.write('${tens[num ~/ 10]} ');
        if (num % 10 > 0) buf.write('${ones[num % 10]} ');
      }
    }
    return buf.toString().trim();
  }

  static String _firstNonEmpty(List<dynamic> candidates) {
    for (final c in candidates) {
      if (c == null) continue;
      final s = c.toString().trim();
      if (s.isNotEmpty && s.toLowerCase() != 'null') return s;
    }
    return '';
  }

  static double _parseDouble(dynamic raw, {double fallback = 0.0}) {
    if (raw == null) return fallback;
    if (raw is num) return raw.isFinite ? raw.toDouble() : fallback;
    final cleaned = raw.toString().replaceAll(RegExp(r'[^0-9.-]'), '');
    return double.tryParse(cleaned) ?? fallback;
  }

  static double? _parseOptionalDouble(dynamic raw) {
    if (raw == null) return null;
    if (raw is num) return raw.isFinite ? raw.toDouble() : null;
    final cleaned = raw.toString().replaceAll(RegExp(r'[^0-9.-]'), '');
    if (cleaned.isEmpty) return null;
    return double.tryParse(cleaned);
  }

  static String _cleanNumberStr(double v) =>
      (v - v.round()).abs() < 0.005 ? v.round().toString() : v.toStringAsFixed(2);
}
