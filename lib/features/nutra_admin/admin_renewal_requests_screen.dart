import 'package:nutraite/core/brand/brand.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/constants/api_constants.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/services/api_service.dart';
import '../nutra_member/membership/member_receipt_preview_screen.dart';
import '../nutra_member/membership/membership_theme.dart';
import '../nutra_member/membership/models/nutra_membership_model.dart';
import 'admin_navigation.dart';

class _RenewalPalette {
  static const Color forestGreen = Color(BrandHex.primary);
  static const Color background = Color(0xFFF7F7F2);
  static const Color surface = Colors.white;
  static const Color sageBorder = Color(BrandHex.tint3);
  static const Color sageSoft = Color(BrandHex.tint1);
  static const Color darkText = Color(BrandHex.ink);
  static const Color mutedText = Color(0xFF5A6D60);
  static const Color approvedPillBg = Color(BrandHex.tint1);
  static const Color approvedIcon = Color(0xFF3E7B3A);
  static const Color rejectedPillBg = Color(0xFFFEE2E2);
  static const Color rejectedText = Color(0xFFB91C1C);
}

typedef RenewalListFetcher = Future<List<dynamic>> Function();
typedef RenewalMemberFetcher =
    Future<Map<String, dynamic>?> Function(String memberId);
typedef RenewalApproveSubmitter =
    Future<Map<String, dynamic>> Function(
      String requestId,
      Map<String, dynamic> payload,
    );
typedef RenewalRejectSubmitter =
    Future<Map<String, dynamic>> Function(String requestId);

class RenewalReceiptReference {
  final String memberId;
  final String paymentId;
  final String receiptUrl;
  final String receiptPdfUrl;

  const RenewalReceiptReference({
    required this.memberId,
    required this.paymentId,
    required this.receiptUrl,
    required this.receiptPdfUrl,
  });

  bool get hasExplicitReceipt =>
      paymentId.isNotEmpty || receiptUrl.isNotEmpty || receiptPdfUrl.isNotEmpty;
}

String _firstNonEmptyRenewal(List<dynamic> candidates) {
  for (final c in candidates) {
    if (c == null) continue;
    final s = c.toString().trim();
    if (s.isNotEmpty && s.toLowerCase() != 'null') return s;
  }
  return '';
}

String extractRenewalPlanName(Map<String, dynamic> renewal) {
  if (renewal['requestType'] == 'selfService' &&
      renewal['selfServicePackage'] is Map) {
    final pkg = Map<String, dynamic>.from(
      renewal['selfServicePackage'] as Map,
    );
    return _firstNonEmptyRenewal([pkg['name'], 'Self-service package']);
  }
  if (renewal['requestedPlan'] is Map) {
    final plan = Map<String, dynamic>.from(renewal['requestedPlan'] as Map);
    return _firstNonEmptyRenewal([plan['name'], 'N/A']);
  }
  return _firstNonEmptyRenewal([
    renewal['planName'],
    renewal['requestedPlan'],
    'N/A',
  ]);
}

String extractRenewalPlanId(Map<String, dynamic> renewal) {
  if (renewal['requestedPlan'] is Map) {
    final plan = Map<String, dynamic>.from(renewal['requestedPlan'] as Map);
    return _firstNonEmptyRenewal([plan['_id'], plan['id']]);
  }
  return _firstNonEmptyRenewal([renewal['planId'], renewal['requestedPlan']]);
}

double extractRenewalPlanPrice(Map<String, dynamic> renewal) {
  dynamic raw;
  if (renewal['requestType'] == 'selfService' &&
      renewal['selfServicePackage'] is Map) {
    raw = (renewal['selfServicePackage'] as Map)['price'];
  } else if (renewal['requestedPlan'] is Map) {
    raw = (renewal['requestedPlan'] as Map)['price'];
  }
  raw ??= renewal['finalAmount'] ?? renewal['paidAmount'] ?? renewal['amount'];
  if (raw is num) return raw.toDouble();
  return double.tryParse((raw ?? '').toString()) ?? 0.0;
}

int extractRenewalPlanDuration(Map<String, dynamic> renewal) {
  dynamic raw;
  if (renewal['requestType'] == 'selfService' &&
      renewal['selfServicePackage'] is Map) {
    raw = (renewal['selfServicePackage'] as Map)['durationDays'];
  } else if (renewal['requestedPlan'] is Map) {
    final plan = renewal['requestedPlan'] as Map;
    raw = plan['duration'] ?? plan['customDurationDays'];
  }
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  return int.tryParse((raw ?? '').toString()) ?? 30;
}

String extractRenewalMemberName(Map<String, dynamic> renewal) {
  if (renewal['member'] is Map) {
    final member = renewal['member'] as Map;
    if (member['user'] is Map) {
      final user = member['user'] as Map;
      final name = _firstNonEmptyRenewal([user['fullName'], user['name']]);
      if (name.isNotEmpty) return name;
    }
    final name = _firstNonEmptyRenewal([
      member['fullName'],
      member['name'],
    ]);
    if (name.isNotEmpty) return name;
  }
  return _firstNonEmptyRenewal([renewal['memberName'], 'Unknown Patient']);
}

String extractRenewalMembershipId(Map<String, dynamic> renewal) {
  if (renewal['member'] is Map) {
    final member = renewal['member'] as Map;
    return _firstNonEmptyRenewal([
      member['membershipId'],
      member['memberCode'],
      member['code'],
    ]);
  }
  return _firstNonEmptyRenewal([renewal['membershipId']]);
}

DateTime? parseRenewalDate(dynamic raw) {
  final str = _firstNonEmptyRenewal([raw]);
  if (str.isEmpty) return null;
  return DateTime.tryParse(str);
}

String formatRenewalCardDate(Map<String, dynamic> renewal) {
  final dt = parseRenewalDate(
    renewal['processedAt'] ??
        renewal['updatedAt'] ??
        renewal['paymentDate'] ??
        renewal['createdAt'],
  );
  if (dt == null) return '-';
  return DateFormat('dd MMM yyyy').format(dt.toLocal());
}

/// Extracts any receipt/payment ID or receipt URL directly carried on a
/// renewal record, including URLs such as `/receipt/payment/<paymentId>`.
RenewalReceiptReference extractRenewalReceiptReference(
  Map<String, dynamic> renewal,
) {
  final memberId = renewal['member'] is Map
      ? _firstNonEmptyRenewal([
          (renewal['member'] as Map)['_id'],
          (renewal['member'] as Map)['id'],
        ])
      : _firstNonEmptyRenewal([renewal['member'], renewal['memberId']]);

  final paymentObj = renewal['payment'] is Map
      ? Map<String, dynamic>.from(renewal['payment'] as Map)
      : const <String, dynamic>{};
  final receiptObj = renewal['receipt'] is Map
      ? Map<String, dynamic>.from(renewal['receipt'] as Map)
      : const <String, dynamic>{};

  String paymentId = _firstNonEmptyRenewal([
    renewal['paymentId'],
    renewal['paymentHistoryId'],
    renewal['receiptId'],
    renewal['transactionRecordId'],
    paymentObj['_id'],
    paymentObj['id'],
    receiptObj['paymentId'],
    receiptObj['_id'],
    receiptObj['id'],
  ]);

  final receiptUrl = _firstNonEmptyRenewal([
    renewal['receiptUrl'],
    receiptObj['receiptUrl'],
    receiptObj['url'],
  ]);

  final receiptPdfUrl = _firstNonEmptyRenewal([
    renewal['receiptPdfUrl'],
    renewal['pdfUrl'],
    receiptObj['receiptPdfUrl'],
    receiptObj['pdfUrl'],
    paymentObj['receiptPdfUrl'],
    paymentObj['pdfUrl'],
  ]);

  if (paymentId.isEmpty) {
    for (final candidate in [receiptUrl, receiptPdfUrl]) {
      if (candidate.isEmpty) continue;
      final match = RegExp(
        r'/receipt/payment/([^/?#]+)|/payment/([^/?#]+)',
        caseSensitive: false,
      ).firstMatch(candidate);
      final extracted = match?.group(1) ?? match?.group(2) ?? '';
      if (extracted.isNotEmpty) {
        paymentId = extracted.trim();
        break;
      }
    }
  }

  return RenewalReceiptReference(
    memberId: memberId,
    paymentId: paymentId,
    receiptUrl: receiptUrl,
    receiptPdfUrl: receiptPdfUrl,
  );
}

bool hasRenewalReceipt(Map<String, dynamic> renewal) {
  final status = (renewal['status'] ?? '').toString().trim().toLowerCase();
  if (status == 'approved') return true;
  if (status == 'rejected') {
    return extractRenewalReceiptReference(renewal).hasExplicitReceipt;
  }
  return extractRenewalReceiptReference(renewal).hasExplicitReceipt;
}

/// Finds the exact [PaymentHistoryItem] inside [paymentHistory] belonging to
/// [renewal] so opening two renewals for the same patient never collapses to
/// the patient's latest receipt.
PaymentHistoryItem? matchRenewalPaymentFromHistory(
  Map<String, dynamic> renewal,
  List<PaymentHistoryItem> paymentHistory, {
  String explicitPaymentId = '',
}) {
  if (paymentHistory.isEmpty) return null;

  if (explicitPaymentId.isNotEmpty) {
    for (final item in paymentHistory) {
      if (item.id == explicitPaymentId) return item;
    }
  }

  final targetDt = parseRenewalDate(
    renewal['processedAt'] ?? renewal['updatedAt'] ?? renewal['createdAt'],
  )?.toUtc();
  final targetPlanId = extractRenewalPlanId(renewal);
  final targetPlanName = extractRenewalPlanName(renewal).toLowerCase();
  final targetNotes = (renewal['adminNotes'] ?? '').toString().trim().toLowerCase();
  final targetPrice = extractRenewalPlanPrice(renewal);

  PaymentHistoryItem? bestMatch;
  int bestScore = 0;

  for (final item in paymentHistory) {
    int score = 0;

    final itemDt = parseRenewalDate(item.paymentDate)?.toUtc();
    if (targetDt != null && itemDt != null) {
      final diffSeconds = targetDt.difference(itemDt).inSeconds.abs();
      if (diffSeconds <= 15) {
        score += 1000;
      } else if (diffSeconds <= 300) {
        score += 450;
      } else if (targetDt.year == itemDt.year &&
          targetDt.month == itemDt.month &&
          targetDt.day == itemDt.day) {
        score += 120;
      }
    }

    if (targetNotes.isNotEmpty &&
        item.notes.trim().toLowerCase() == targetNotes) {
      score += 320;
    }

    if (targetPlanId.isNotEmpty && item.membershipPlanId == targetPlanId) {
      score += 260;
    }

    if (targetPlanName.isNotEmpty && targetPlanName != 'n/a') {
      final itemPlan = item.planName.toLowerCase();
      final itemDesc = item.description.toLowerCase();
      if (itemPlan == targetPlanName ||
          itemDesc.contains(targetPlanName) ||
          itemPlan.contains(targetPlanName)) {
        score += 220;
      }
    }

    if (targetPrice > 0 &&
        ((item.originalAmount != null &&
                (item.originalAmount! - targetPrice).abs() < 0.01) ||
            (item.amount - targetPrice).abs() < 0.01)) {
      score += 40;
    }

    if (score > bestScore) {
      bestScore = score;
      bestMatch = item;
    }
  }

  return bestScore > 0 ? bestMatch : null;
}

class AdminRenewalRequestsScreen extends StatefulWidget {
  final bool autoFetch;
  final List<dynamic>? initialPending;
  final List<dynamic>? initialHistory;
  final List<dynamic>? initialPlans;
  final RenewalListFetcher? onFetchPending;
  final RenewalListFetcher? onFetchHistory;
  final RenewalListFetcher? onFetchPlans;
  final RenewalMemberFetcher? onFetchMemberProfile;
  final ReceiptPayloadFetcher? onFetchReceipt;
  final ClinicBrandingFetcher? onFetchBrandingSettings;
  final ReceiptAssetFetcher? onFetchAssetBytes;
  final ReceiptPdfRasterizer? onRasterizePdf;
  final ReceiptPdfDownloader? onDownloadPdf;
  final ReceiptPdfPrinter? onPrintPdf;
  final RenewalApproveSubmitter? onApproveRenewal;
  final RenewalRejectSubmitter? onRejectRenewal;

  const AdminRenewalRequestsScreen({
    super.key,
    this.autoFetch = true,
    this.initialPending,
    this.initialHistory,
    this.initialPlans,
    this.onFetchPending,
    this.onFetchHistory,
    this.onFetchPlans,
    this.onFetchMemberProfile,
    this.onFetchReceipt,
    this.onFetchBrandingSettings,
    this.onFetchAssetBytes,
    this.onRasterizePdf,
    this.onDownloadPdf,
    this.onPrintPdf,
    this.onApproveRenewal,
    this.onRejectRenewal,
  });

  @override
  State<AdminRenewalRequestsScreen> createState() =>
      _AdminRenewalRequestsScreenState();
}

class _AdminRenewalRequestsScreenState
    extends State<AdminRenewalRequestsScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  final ScrollController _pendingScrollCtrl = ScrollController();
  final ScrollController _historyScrollCtrl = ScrollController();

  List<dynamic> _requests = [];
  List<dynamic> _history = [];
  List<dynamic> _plans = [];
  bool _isLoading = true;
  String _activeTab = 'pending';
  String _searchTerm = '';
  String? _processingId;
  String? _openingReceiptId;

  @override
  void initState() {
    super.initState();
    if (widget.initialPending != null ||
        widget.initialHistory != null ||
        widget.initialPlans != null) {
      _requests = List<dynamic>.from(widget.initialPending ?? const []);
      _history = List<dynamic>.from(widget.initialHistory ?? const []);
      _plans = List<dynamic>.from(widget.initialPlans ?? const []);
      _isLoading = false;
    }
    if (widget.autoFetch) {
      _fetchData();
    } else if (_isLoading) {
      _isLoading = false;
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _pendingScrollCtrl.dispose();
    _historyScrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchData() async {
    if (mounted) setState(() => _isLoading = true);
    try {
      final results = await Future.wait<List<dynamic>>([
        _loadPending(),
        _loadPlans(),
        _loadHistory(),
      ]);

      if (mounted) {
        setState(() {
          _requests = results[0];
          _plans = results[1];
          _history = results[2];
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to load renewal requests: $e'),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<List<dynamic>> _loadPending() async {
    if (widget.onFetchPending != null) return widget.onFetchPending!();
    final res = await ApiService.get(ApiConstants.nutraRenewalPending);
    if (res.data is Map && res.data['success'] == true) {
      return List<dynamic>.from(res.data['data'] as List? ?? const []);
    }
    return const [];
  }

  Future<List<dynamic>> _loadPlans() async {
    if (widget.onFetchPlans != null) return widget.onFetchPlans!();
    final res = await ApiService.get(ApiConstants.nutraMembershipPlans);
    if (res.data is Map && res.data['success'] == true) {
      return List<dynamic>.from(res.data['data'] as List? ?? const []);
    }
    return const [];
  }

  Future<List<dynamic>> _loadHistory() async {
    if (widget.onFetchHistory != null) return widget.onFetchHistory!();
    final res = await ApiService.get(ApiConstants.nutraRenewalHistory);
    if (res.data is Map && res.data['success'] == true) {
      return List<dynamic>.from(res.data['data'] as List? ?? const []);
    }
    return const [];
  }

  Future<void> _handleReject(String requestId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Reject Request',
          style: TextStyle(
            color: _RenewalPalette.darkText,
            fontWeight: FontWeight.w800,
          ),
        ),
        content: const Text(
          'Are you sure you want to reject this renewal request?',
          style: TextStyle(color: _RenewalPalette.mutedText),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text(
              'Cancel',
              style: TextStyle(
                color: _RenewalPalette.mutedText,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _RenewalPalette.rejectedText,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Reject'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() => _processingId = requestId);
    try {
      final Map<String, dynamic> resMap;
      if (widget.onRejectRenewal != null) {
        resMap = await widget.onRejectRenewal!(requestId);
      } else {
        final res = await ApiService.post(
          ApiConstants.nutraRenewalReject(requestId),
          data: {'notes': 'Rejected by Admin'},
        );
        resMap = res.data is Map
            ? Map<String, dynamic>.from(res.data as Map)
            : <String, dynamic>{'success': false};
      }
      if (resMap['success'] == true) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Request rejected'),
              backgroundColor: _RenewalPalette.forestGreen,
            ),
          );
        }
        await _fetchData();
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Failed to reject request'),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _processingId = null);
    }
  }

  void _showApprovalModal(Map<String, dynamic> request) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _ApprovalModal(
        request: request,
        plans: _plans,
        onApproveRenewal: widget.onApproveRenewal,
        onSuccess: () {
          Navigator.pop(ctx);
          _fetchData();
        },
      ),
    );
  }

  Future<Map<String, dynamic>?> _loadMemberDetailMap(String memberId) async {
    if (memberId.isEmpty) return null;
    if (widget.onFetchMemberProfile != null) {
      return widget.onFetchMemberProfile!(memberId);
    }
    try {
      final res = await ApiService.get(ApiConstants.nutraMemberDetail(memberId));
      if (res.data is Map && res.data['data'] is Map) {
        return Map<String, dynamic>.from(res.data['data'] as Map);
      }
    } catch (_) {}
    return null;
  }

  Future<void> _openRenewalReceipt(Map<String, dynamic> renewal) async {
    final renewalKey = _firstNonEmptyRenewal([
      renewal['_id'],
      renewal['id'],
      extractRenewalPlanName(renewal),
    ]);
    if (_openingReceiptId != null) return;

    final ref = extractRenewalReceiptReference(renewal);
    if (ref.memberId.isEmpty && !ref.hasExplicitReceipt) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Receipt is unavailable for this renewal')),
      );
      return;
    }

    setState(() => _openingReceiptId = renewalKey);

    try {
      final memberMap = ref.memberId.isNotEmpty
          ? await _loadMemberDetailMap(ref.memberId)
          : null;

      final NutraMemberProfileModel memberProfile = memberMap != null
          ? NutraMemberProfileModel.fromJson(memberMap)
          : _buildFallbackProfileFromRenewal(renewal, ref.memberId);

      final PaymentHistoryItem? matchedPayment = matchRenewalPaymentFromHistory(
        renewal,
        memberProfile.paymentHistory,
        explicitPaymentId: ref.paymentId,
      );

      final String resolvedPaymentId = ref.paymentId.isNotEmpty
          ? ref.paymentId
          : (matchedPayment?.id ?? '');

      final String renewalPlanName = extractRenewalPlanName(renewal);
      final String renewalDateIso = _firstNonEmptyRenewal([
        matchedPayment?.paymentDate,
        renewal['processedAt'],
        renewal['updatedAt'],
        renewal['paymentDate'],
        renewal['createdAt'],
      ]);
      final double fallbackAmount = _parseRenewalDouble(
        renewal['paidAmount'] ?? renewal['finalAmount'] ?? renewal['amount'],
        fallback: extractRenewalPlanPrice(renewal),
      );
      final String fallbackMode = _firstNonEmptyRenewal([
        matchedPayment?.paymentMethod,
        renewal['paymentMode'],
        renewal['paymentMethod'],
        'Cash',
      ]);

      final PaymentHistoryItem selectedPayment = matchedPayment != null
          ? PaymentHistoryItem(
              id: resolvedPaymentId.isNotEmpty
                  ? resolvedPaymentId
                  : matchedPayment.id,
              paymentDate: matchedPayment.paymentDate.isNotEmpty
                  ? matchedPayment.paymentDate
                  : renewalDateIso,
              amount: matchedPayment.amount,
              paymentType: matchedPayment.paymentType,
              paymentMethod: matchedPayment.paymentMethod,
              description: matchedPayment.description,
              status: matchedPayment.status,
              startDate: matchedPayment.startDate,
              membershipExpiryDate: matchedPayment.membershipExpiryDate,
              nextPaymentDate: matchedPayment.nextPaymentDate,
              receiptNo: _firstNonEmptyRenewal([
                matchedPayment.receiptNo,
                renewal['receiptNo'],
              ]),
              transactionId: _firstNonEmptyRenewal([
                matchedPayment.transactionId,
                renewal['txnNo'],
                renewal['referenceNumber'],
              ]),
              planName: renewalPlanName.isNotEmpty && renewalPlanName != 'N/A'
                  ? renewalPlanName
                  : matchedPayment.planName,
              planAmount: matchedPayment.planAmount,
              paidAmount: matchedPayment.paidAmount,
              dueAmount: matchedPayment.dueAmount,
              discountValue: matchedPayment.discountValue,
              discountType: matchedPayment.discountType,
              originalAmount: matchedPayment.originalAmount,
              finalAmount: matchedPayment.finalAmount,
              gstPercent: matchedPayment.gstPercent,
              pdfUrl: ref.receiptPdfUrl.isNotEmpty
                  ? ref.receiptPdfUrl
                  : matchedPayment.pdfUrl,
              membershipPlanId: matchedPayment.membershipPlanId,
              notes: matchedPayment.notes,
            )
          : PaymentHistoryItem(
              id: resolvedPaymentId,
              paymentDate: renewalDateIso,
              amount: fallbackAmount,
              paymentType: renewal['requestType'] == 'selfService'
                  ? 'Others'
                  : 'Membership',
              paymentMethod: fallbackMode,
              description: renewalPlanName == 'N/A'
                  ? 'Membership renewal'
                  : 'Nutra Membership renewal for $renewalPlanName',
              status: _firstNonEmptyRenewal([renewal['status'], 'Completed']),
              startDate: _firstNonEmptyRenewal([
                renewal['startDate'],
                renewal['requestedStartDate'],
              ]),
              membershipExpiryDate: _firstNonEmptyRenewal([
                renewal['endDate'],
                renewal['expiryDate'],
              ]),
              nextPaymentDate: _firstNonEmptyRenewal([
                renewal['nextPaymentDate'],
              ]),
              receiptNo: _firstNonEmptyRenewal([renewal['receiptNo']]),
              transactionId: _firstNonEmptyRenewal([
                renewal['txnNo'],
                renewal['referenceNumber'],
              ]),
              planName: renewalPlanName == 'N/A' ? '' : renewalPlanName,
              planAmount: _parseOptionalRenewalDouble(
                renewal['finalAmount'] ?? renewal['planAmount'],
              ),
              paidAmount: _parseOptionalRenewalDouble(renewal['paidAmount']) ??
                  fallbackAmount,
              dueAmount: _parseOptionalRenewalDouble(renewal['dueAmount']),
              discountValue: _parseOptionalRenewalDouble(
                renewal['discountValue'],
              ),
              discountType: renewal['discountType']?.toString(),
              originalAmount: _parseOptionalRenewalDouble(
                renewal['originalAmount'],
              ) ?? extractRenewalPlanPrice(renewal),
              finalAmount: _parseOptionalRenewalDouble(renewal['finalAmount']),
              pdfUrl: ref.receiptPdfUrl,
            );

      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => MemberReceiptPreviewScreen(
            payment: selectedPayment,
            memberProfile: memberProfile,
            showBottomPrintBar: true,
            onFetchReceipt: (paymentId, memberId) =>
                _fetchSpecificRenewalReceipt(
                  paymentId: paymentId,
                  memberId: memberId,
                  renewal: renewal,
                  ref: ref,
                  selectedPayment: selectedPayment,
                ),
            onFetchBrandingSettings: widget.onFetchBrandingSettings,
            onFetchAssetBytes: widget.onFetchAssetBytes,
            onRasterizePdf: widget.onRasterizePdf,
            onDownloadPdf: widget.onDownloadPdf,
            onPrintPdf: widget.onPrintPdf,
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Could not open receipt'),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _openingReceiptId = null);
    }
  }

  Future<Map<String, dynamic>?> _fetchSpecificRenewalReceipt({
    required String paymentId,
    required String memberId,
    required Map<String, dynamic> renewal,
    required RenewalReceiptReference ref,
    required PaymentHistoryItem selectedPayment,
  }) async {
    Map<String, dynamic>? raw;
    if (widget.onFetchReceipt != null) {
      raw = await widget.onFetchReceipt!(paymentId, memberId);
    } else {
      final List<String> candidates = [
        if (paymentId.trim().isNotEmpty)
          ApiConstants.nutraPublicReceiptByPaymentId(paymentId.trim()),
        if (paymentId.trim().isNotEmpty)
          ApiConstants.nutraReceiptByPaymentHistory(paymentId.trim()),
        if (ref.receiptUrl.isNotEmpty &&
            !ref.receiptUrl.contains('/receipt/member/') &&
            ref.receiptUrl.contains('/api/'))
          ref.receiptUrl,
        if (paymentId.trim().isEmpty && memberId.trim().isNotEmpty)
          ApiConstants.nutraPublicReceiptByMemberId(memberId.trim()),
        if (paymentId.trim().isEmpty && memberId.trim().isNotEmpty)
          ApiConstants.nutraReceiptByMember(memberId.trim()),
      ];

      for (final endpoint in candidates) {
        try {
          final res = await ApiService.get(endpoint);
          if (res.data is Map) {
            final map = Map<String, dynamic>.from(res.data as Map);
            if (map['success'] != false) {
              final data = map['data'];
              raw = data is Map
                  ? Map<String, dynamic>.from(data)
                  : map;
              break;
            }
          }
        } catch (_) {}
      }
    }

    if (raw == null) return null;

    // Preserve the exact tapped renewal's plan name when the backend endpoint
    // populates `member.membershipPlan` from the member's latest active plan.
    final renewalPlan = selectedPayment.planName.trim();
    if (renewalPlan.isNotEmpty && raw['member'] is Map) {
      final normalized = Map<String, dynamic>.from(raw);
      final memberCopy = Map<String, dynamic>.from(raw['member'] as Map);
      memberCopy['membershipPlan'] = renewalPlan;
      normalized['member'] = memberCopy;
      return normalized;
    }

    return raw;
  }

  NutraMemberProfileModel _buildFallbackProfileFromRenewal(
    Map<String, dynamic> renewal,
    String memberId,
  ) {
    final memberMap = renewal['member'] is Map
        ? Map<String, dynamic>.from(renewal['member'] as Map)
        : const <String, dynamic>{};
    final userMap = memberMap['user'] is Map
        ? Map<String, dynamic>.from(memberMap['user'] as Map)
        : const <String, dynamic>{};
    final planName = extractRenewalPlanName(renewal);

    return NutraMemberProfileModel(
      id: memberId,
      name: extractRenewalMemberName(renewal),
      status: 'Active',
      membershipPlan: planName == 'N/A' ? 'Membership' : planName,
      startDate: _firstNonEmptyRenewal([
        renewal['startDate'],
        renewal['requestedStartDate'],
        memberMap['startDate'],
      ]),
      expiryDate: _firstNonEmptyRenewal([
        renewal['endDate'],
        memberMap['endDate'],
        memberMap['expiryDate'],
      ]),
      planAmount: extractRenewalPlanPrice(renewal),
      paidAmount: _parseRenewalDouble(
        renewal['paidAmount'] ?? renewal['amount'],
        fallback: extractRenewalPlanPrice(renewal),
      ),
      dueAmount: _parseRenewalDouble(renewal['dueAmount']),
      discount: _parseRenewalDouble(renewal['discountValue']),
      finalAmount: _parseRenewalDouble(
        renewal['finalAmount'],
        fallback: extractRenewalPlanPrice(renewal),
      ),
      nextPaymentDate: _firstNonEmptyRenewal([renewal['nextPaymentDate']]),
      batchTime: '',
      assignTrainer: '',
      paymentMode: _firstNonEmptyRenewal([renewal['paymentMode'], 'Cash']),
      transactionId: _firstNonEmptyRenewal([renewal['txnNo']]),
      paymentDate: _firstNonEmptyRenewal([
        renewal['processedAt'],
        renewal['updatedAt'],
      ]),
      notes: _firstNonEmptyRenewal([renewal['adminNotes']]),
      planDuration: extractRenewalPlanDuration(renewal),
      email: _firstNonEmptyRenewal([userMap['email'], memberMap['email']]),
      phone: _firstNonEmptyRenewal([
        userMap['phoneNumber'],
        memberMap['mobileNumber'],
        memberMap['phone'],
      ]),
      memberCode: extractRenewalMembershipId(renewal),
      paymentHistory: const [],
    );
  }

  List<dynamic> get _filteredData {
    final list = _activeTab == 'pending' ? _requests : _history;
    final query = _searchTerm.trim().toLowerCase();
    if (query.isEmpty) return list;

    return list.where((item) {
      if (item is! Map) return false;
      final map = Map<String, dynamic>.from(item);
      final name = extractRenewalMemberName(map).toLowerCase();
      final membershipId = extractRenewalMembershipId(map).toLowerCase();
      final memberId = map['member'] is Map
          ? _firstNonEmptyRenewal([
              (map['member'] as Map)['_id'],
              (map['member'] as Map)['id'],
            ]).toLowerCase()
          : '';
      return name.contains(query) ||
          membershipId.contains(query) ||
          memberId.contains(query);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();

    return Scaffold(
      backgroundColor: _RenewalPalette.background,
      appBar: AppBar(
        backgroundColor: _RenewalPalette.forestGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Renewal Requests',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 19,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _isLoading ? null : _fetchData,
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
          ),
        ],
      ),
      drawer: const NutraAdminDrawer(currentRoute: 'Renewal Requests'),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(
                color: _RenewalPalette.forestGreen,
              ),
            )
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                  child: Column(
                    children: [
                      _buildTabSwitch(),
                      const SizedBox(height: 12),
                      _buildSearchField(),
                    ],
                  ),
                ),
                Expanded(
                  child: RefreshIndicator(
                    color: _RenewalPalette.forestGreen,
                    onRefresh: _fetchData,
                    child: _activeTab == 'pending'
                        ? _buildPendingList()
                        : _buildHistoryList(),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildTabSwitch() {
    Widget tabButton({
      required Key key,
      required String tabId,
      required String label,
      required int count,
    }) {
      final isSelected = _activeTab == tabId;
      return Expanded(
        child: Semantics(
          button: true,
          selected: isSelected,
          label: '$label $count',
          child: Material(
            key: key,
            color: isSelected
                ? _RenewalPalette.forestGreen
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              onTap: () {
                if (_activeTab == tabId) return;
                setState(() => _activeTab = tabId);
              },
              borderRadius: BorderRadius.circular(10),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                child: Center(
                  child: Text(
                    '$label  $count',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: isSelected
                          ? Colors.white
                          : _RenewalPalette.darkText,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: _RenewalPalette.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _RenewalPalette.sageBorder),
      ),
      child: Row(
        children: [
          tabButton(
            key: const Key('renewal_tab_pending'),
            tabId: 'pending',
            label: 'Pending',
            count: _requests.length,
          ),
          tabButton(
            key: const Key('renewal_tab_history'),
            tabId: 'history',
            label: 'History',
            count: _history.length,
          ),
        ],
      ),
    );
  }

  Widget _buildSearchField() {
    return Container(
      decoration: BoxDecoration(
        color: _RenewalPalette.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: _RenewalPalette.sageBorder),
      ),
      child: Row(
        children: [
          const Padding(
            padding: EdgeInsets.only(left: 14, right: 8),
            child: Icon(
              Icons.search_rounded,
              color: _RenewalPalette.darkText,
              size: 20,
            ),
          ),
          Expanded(
            child: TextField(
              key: const Key('renewal_search_field'),
              controller: _searchCtrl,
              onChanged: (v) => setState(() => _searchTerm = v),
              style: const TextStyle(
                fontSize: 14.5,
                color: _RenewalPalette.darkText,
              ),
              decoration: const InputDecoration(
                hintText: 'Search by patient name or ID',
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.symmetric(vertical: 12),
                hintStyle: TextStyle(
                  fontSize: 14.5,
                  color: _RenewalPalette.mutedText,
                ),
              ),
            ),
          ),
          if (_searchTerm.isNotEmpty)
            IconButton(
              key: const Key('renewal_search_clear'),
              tooltip: 'Clear search',
              onPressed: () {
                _searchCtrl.clear();
                setState(() => _searchTerm = '');
              },
              icon: const Icon(
                Icons.close_rounded,
                size: 18,
                color: _RenewalPalette.mutedText,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPendingList() {
    final list = _filteredData;
    if (list.isEmpty) {
      return ListView(
        controller: _pendingScrollCtrl,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
        children: [
          const SizedBox(height: 24),
          Center(
            child: Container(
              width: 108,
              height: 108,
              decoration: const BoxDecoration(
                color: _RenewalPalette.sageSoft,
                shape: BoxShape.circle,
              ),
              child: const Center(
                child: Icon(
                  Icons.pending_actions_outlined,
                  size: 46,
                  color: _RenewalPalette.forestGreen,
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'No pending renewal requests',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: _RenewalPalette.darkText,
            ),
          ),
          if (_searchTerm.trim().isNotEmpty && _requests.isNotEmpty) ...[
            const SizedBox(height: 6),
            const Text(
              'Try clearing your search to view all pending requests.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                color: _RenewalPalette.mutedText,
              ),
            ),
          ],
        ],
      );
    }

    return ListView.separated(
      key: const PageStorageKey<String>('renewal_pending_list'),
      controller: _pendingScrollCtrl,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        16,
        4,
        16,
        24 + MediaQuery.paddingOf(context).bottom,
      ),
      itemCount: list.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (ctx, i) {
        final r = Map<String, dynamic>.from(list[i] as Map);
        final reqId = _firstNonEmptyRenewal([r['_id'], r['id']]);
        final memberName = extractRenewalMemberName(r);
        final membershipId = extractRenewalMembershipId(r);
        final currentPlan = _firstNonEmptyRenewal([
          r['currentPlan'] is Map ? (r['currentPlan'] as Map)['name'] : r['currentPlan'],
          'N/A',
        ]);
        final reqPlan = extractRenewalPlanName(r);
        final isSelfService = r['requestType'] == 'selfService';
        final durationDays = extractRenewalPlanDuration(r);
        final priceVal = extractRenewalPlanPrice(r);
        final priceText = priceVal == priceVal.roundToDouble()
            ? priceVal.toStringAsFixed(0)
            : priceVal.toStringAsFixed(2);
        final isProcessing = _processingId == reqId;

        return Container(
          key: Key('renewal_pending_card_$reqId'),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _RenewalPalette.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _RenewalPalette.sageBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: _RenewalPalette.sageSoft,
                    child: Text(
                      memberName.isNotEmpty
                          ? memberName[0].toUpperCase()
                          : '?',
                      style: const TextStyle(
                        color: _RenewalPalette.forestGreen,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          memberName,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: _RenewalPalette.darkText,
                          ),
                        ),
                        if (membershipId.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            membershipId,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: _RenewalPalette.mutedText,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                        if (isSelfService) ...[
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: _RenewalPalette.sageSoft,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              'Self-service package',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: _RenewalPalette.forestGreen,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: _RenewalPalette.background,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _RenewalPalette.sageBorder),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Current',
                            style: TextStyle(
                              fontSize: 11,
                              color: _RenewalPalette.mutedText,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            currentPlan,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: _RenewalPalette.darkText,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: Icon(
                        Icons.arrow_forward_rounded,
                        size: 16,
                        color: _RenewalPalette.forestGreen,
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          const Text(
                            'Requested',
                            style: TextStyle(
                              fontSize: 11,
                              color: _RenewalPalette.forestGreen,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            isSelfService
                                ? '$reqPlan · $durationDays days'
                                : reqPlan,
                            textAlign: TextAlign.right,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: _RenewalPalette.darkText,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Plan price',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: _RenewalPalette.mutedText,
                          ),
                        ),
                        Text(
                          '₹$priceText',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: _RenewalPalette.forestGreen,
                          ),
                        ),
                      ],
                    ),
                  ),
                  OutlinedButton(
                    key: Key('renewal_reject_$reqId'),
                    onPressed: isProcessing ? null : () => _handleReject(reqId),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _RenewalPalette.rejectedText,
                      side: const BorderSide(color: Color(0xFFFCA5A5)),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Text(
                      'Reject',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    key: Key('renewal_approve_$reqId'),
                    onPressed: isProcessing
                        ? null
                        : () => _showApprovalModal(r),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _RenewalPalette.forestGreen,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: isProcessing
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : const Icon(Icons.check_circle_outline, size: 17),
                    label: const Text(
                      'Approve',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildHistoryList() {
    final list = _filteredData;
    if (list.isEmpty) {
      return ListView(
        controller: _historyScrollCtrl,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 64),
        children: const [
          Icon(
            Icons.history_rounded,
            size: 48,
            color: _RenewalPalette.mutedText,
          ),
          SizedBox(height: 12),
          Text(
            'No renewal history found',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: _RenewalPalette.darkText,
            ),
          ),
        ],
      );
    }

    return ListView.separated(
      key: const PageStorageKey<String>('renewal_history_list'),
      controller: _historyScrollCtrl,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        16,
        4,
        16,
        24 + MediaQuery.paddingOf(context).bottom,
      ),
      itemCount: list.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (ctx, i) {
        final h = Map<String, dynamic>.from(list[i] as Map);
        final renewalId = _firstNonEmptyRenewal([h['_id'], h['id'], '$i']);
        final memberName = extractRenewalMemberName(h);
        final membershipId = extractRenewalMembershipId(h);
        final planName = extractRenewalPlanName(h);
        final dateText = formatRenewalCardDate(h);
        final status = _firstNonEmptyRenewal([h['status'], 'Unknown']);
        final isApproved = status.toLowerCase() == 'approved';
        final showReceiptBtn = hasRenewalReceipt(h);
        final isOpening = _openingReceiptId == renewalId;

        return Container(
          key: Key('renewal_history_card_$renewalId'),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _RenewalPalette.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _RenewalPalette.sageBorder),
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
                          memberName,
                          style: const TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                            color: _RenewalPalette.darkText,
                          ),
                        ),
                        if (membershipId.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            membershipId,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _RenewalPalette.mutedText,
                            ),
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
                      color: isApproved
                          ? _RenewalPalette.approvedPillBg
                          : _RenewalPalette.rejectedPillBg,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isApproved ? Icons.check_circle : Icons.cancel,
                          size: 14,
                          color: isApproved
                              ? _RenewalPalette.approvedIcon
                              : _RenewalPalette.rejectedText,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          status,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: isApproved
                                ? _RenewalPalette.forestGreen
                                : _RenewalPalette.rejectedText,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                planName,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: _RenewalPalette.darkText,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                runSpacing: 8,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.calendar_today_outlined,
                        size: 15,
                        color: _RenewalPalette.mutedText,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        dateText,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                          color: _RenewalPalette.darkText,
                        ),
                      ),
                    ],
                  ),
                  if (showReceiptBtn)
                    OutlinedButton.icon(
                      key: Key('renewal_view_receipt_$renewalId'),
                      onPressed:
                          isOpening ? null : () => _openRenewalReceipt(h),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _RenewalPalette.forestGreen,
                        backgroundColor: Colors.white,
                        side: const BorderSide(
                          color: _RenewalPalette.sageBorder,
                          width: 1.2,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      icon: isOpening
                          ? const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: _RenewalPalette.forestGreen,
                              ),
                            )
                          : const Icon(
                              Icons.receipt_long_outlined,
                              size: 16,
                              color: _RenewalPalette.forestGreen,
                            ),
                      label: const Text(
                        'View receipt',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: _RenewalPalette.darkText,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

double _parseRenewalDouble(dynamic raw, {double fallback = 0.0}) {
  if (raw == null) return fallback;
  if (raw is num) return raw.isFinite ? raw.toDouble() : fallback;
  return double.tryParse(raw.toString().trim()) ?? fallback;
}

double? _parseOptionalRenewalDouble(dynamic raw) {
  if (raw == null) return null;
  if (raw is num) return raw.isFinite ? raw.toDouble() : null;
  final s = raw.toString().trim();
  if (s.isEmpty || s.toLowerCase() == 'null') return null;
  return double.tryParse(s);
}

class _ApprovalModal extends StatefulWidget {
  final Map<String, dynamic> request;
  final List<dynamic> plans;
  final RenewalApproveSubmitter? onApproveRenewal;
  final VoidCallback onSuccess;

  const _ApprovalModal({
    required this.request,
    required this.plans,
    this.onApproveRenewal,
    required this.onSuccess,
  });

  @override
  State<_ApprovalModal> createState() => _ApprovalModalState();
}

class _ApprovalModalState extends State<_ApprovalModal> {
  late String _planId;
  String _discountType = 'Amount';
  double _discountValue = 0;
  double _finalAmount = 0;
  double _paidAmount = 0;
  DateTime _startDate = DateTime.now();
  DateTime _endDate = DateTime.now();
  DateTime _nextPaymentDate = DateTime.now();
  String _paymentMode = 'Cash';
  final TextEditingController _notesCtrl = TextEditingController();
  final TextEditingController _discCtrl = TextEditingController(text: '0');
  final TextEditingController _paidCtrl = TextEditingController();
  final TextEditingController _finalCtrl = TextEditingController();

  bool _isProcessing = false;

  bool get _isSelfService => widget.request['requestType'] == 'selfService';

  @override
  void initState() {
    super.initState();
    _planId = extractRenewalPlanId(widget.request);

    final startStr = widget.request['requestedStartDate'];
    if (startStr != null) {
      try {
        _startDate = DateTime.parse(startStr.toString());
      } catch (_) {}
    }

    final reqName = extractRenewalPlanName(widget.request);
    _notesCtrl.text = _isSelfService
        ? 'Self-service package approved: $reqName'
        : 'Renewal approved for $reqName';
    _calculateAll();
  }

  @override
  void dispose() {
    _notesCtrl.dispose();
    _discCtrl.dispose();
    _paidCtrl.dispose();
    _finalCtrl.dispose();
    super.dispose();
  }

  void _calculateAll() {
    int duration = 30;
    double basePrice = 0;

    if (_isSelfService) {
      duration = extractRenewalPlanDuration(widget.request);
      basePrice = extractRenewalPlanPrice(widget.request);
    } else {
      final dynamic plan = widget.plans.firstWhere(
        (p) => (p is Map) && (p['_id'] ?? p['id']).toString() == _planId,
        orElse: () => widget.request['requestedPlan'],
      );
      if (plan is Map) {
        duration =
            int.tryParse(
              (plan['duration'] ?? plan['customDurationDays'] ?? 30).toString(),
            ) ??
            30;
        basePrice = _parseRenewalDouble(plan['price']);
      }
    }

    _endDate = _startDate.add(Duration(days: duration));
    _nextPaymentDate = _endDate;

    final double disc = _discountType == 'Percentage'
        ? (basePrice * _discountValue) / 100
        : _discountValue;

    _finalAmount = (basePrice - disc) > 0 ? (basePrice - disc) : 0;
    _paidAmount = _finalAmount;
    _finalCtrl.text = _finalAmount.toStringAsFixed(0);
    _paidCtrl.text = _paidAmount.toStringAsFixed(0);
  }

  Future<void> _submit() async {
    if (_isProcessing) return;
    setState(() => _isProcessing = true);
    try {
      final payload = <String, dynamic>{
        'planId': _planId,
        'discountType': _discountType,
        'discountValue': _discountValue,
        'finalAmount': _finalAmount,
        'paidAmount': double.tryParse(_paidCtrl.text) ?? 0,
        'startDate': DateFormat('yyyy-MM-dd').format(_startDate),
        'endDate': DateFormat('yyyy-MM-dd').format(_endDate),
        'nextPaymentDate': DateFormat('yyyy-MM-dd').format(_nextPaymentDate),
        'paymentMode': _paymentMode,
        'notes': _notesCtrl.text.trim(),
      };

      final reqId = _firstNonEmptyRenewal([
        widget.request['_id'],
        widget.request['id'],
      ]);
      final Map<String, dynamic> resMap;
      if (widget.onApproveRenewal != null) {
        resMap = await widget.onApproveRenewal!(reqId, payload);
      } else {
        final res = await ApiService.post(
          ApiConstants.nutraRenewalApprove(reqId),
          data: payload,
        );
        resMap = res.data is Map
            ? Map<String, dynamic>.from(res.data as Map)
            : <String, dynamic>{'success': false};
      }

      if (resMap['success'] == true) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                _isSelfService
                    ? 'Self-service package activated!'
                    : 'Membership renewed successfully!',
              ),
              backgroundColor: _RenewalPalette.forestGreen,
            ),
          );
        }
        widget.onSuccess();
      } else {
        throw Exception(resMap['message'] ?? 'Failed to approve');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _selectDate(
    BuildContext context,
    DateTime current,
    void Function(DateTime) onSelect,
  ) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.light(
            primary: _RenewalPalette.forestGreen,
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() {
        onSelect(picked);
        _calculateAll();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final memberName = extractRenewalMemberName(widget.request);
    final planIds = widget.plans
        .whereType<Map>()
        .map((p) => (p['_id'] ?? p['id']).toString())
        .toList();

    return Dialog(
      backgroundColor: _RenewalPalette.background,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _isSelfService
                      ? 'Approve Self-Service Package'
                      : 'Approve Renewal',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: _RenewalPalette.forestGreen,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  memberName,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: _RenewalPalette.mutedText,
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: _RenewalPalette.sageBorder),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    children: [
                      if (_isSelfService)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: _RenewalPalette.sageSoft,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '${extractRenewalPlanName(widget.request)} · ${extractRenewalPlanDuration(widget.request)} days · ₹${extractRenewalPlanPrice(widget.request).toStringAsFixed(0)}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: _RenewalPalette.forestGreen,
                            ),
                          ),
                        )
                      else
                        DropdownButtonFormField<String>(
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Select Membership Plan',
                            border: OutlineInputBorder(),
                          ),
                          initialValue: planIds.contains(_planId) ? _planId : null,
                          items: widget.plans
                              .whereType<Map>()
                              .map(
                                (p) => DropdownMenuItem<String>(
                                  value: (p['_id'] ?? p['id']).toString(),
                                  child: Text(
                                    '${p['name']} - ₹${p['price']}',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) {
                              setState(() {
                                _planId = v;
                                _calculateAll();
                              });
                            }
                          },
                        ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Discount Type',
                                border: OutlineInputBorder(),
                              ),
                              initialValue: _discountType,
                              items: const [
                                DropdownMenuItem(
                                  value: 'Percentage',
                                  child: Text('Percentage %'),
                                ),
                                DropdownMenuItem(
                                  value: 'Amount',
                                  child: Text('Amount ₹'),
                                ),
                              ],
                              onChanged: (v) {
                                if (v != null) {
                                  setState(() {
                                    _discountType = v;
                                    _calculateAll();
                                  });
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              controller: _discCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Discount Value',
                                border: OutlineInputBorder(),
                              ),
                              keyboardType: TextInputType.number,
                              onChanged: (v) {
                                _discountValue = double.tryParse(v) ?? 0;
                                _calculateAll();
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              onTap: () => _selectDate(
                                context,
                                _startDate,
                                (d) => _startDate = d,
                              ),
                              child: InputDecorator(
                                decoration: const InputDecoration(
                                  labelText: 'Start Date *',
                                  border: OutlineInputBorder(),
                                ),
                                child: Text(
                                  DateFormat('yyyy-MM-dd').format(_startDate),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: InkWell(
                              onTap: () => _selectDate(
                                context,
                                _endDate,
                                (d) => _endDate = d,
                              ),
                              child: InputDecorator(
                                decoration: const InputDecoration(
                                  labelText: 'End Date *',
                                  border: OutlineInputBorder(),
                                ),
                                child: Text(
                                  DateFormat('yyyy-MM-dd').format(_endDate),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              readOnly: true,
                              controller: _finalCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Final Amount *',
                                border: OutlineInputBorder(),
                                filled: true,
                                fillColor: _RenewalPalette.background,
                              ),
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                color: _RenewalPalette.forestGreen,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              controller: _paidCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Paid Amount *',
                                border: OutlineInputBorder(),
                              ),
                              keyboardType: TextInputType.number,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              onTap: () => _selectDate(
                                context,
                                _nextPaymentDate,
                                (d) => _nextPaymentDate = d,
                              ),
                              child: InputDecorator(
                                decoration: const InputDecoration(
                                  labelText: 'Next Payment Date',
                                  border: OutlineInputBorder(),
                                ),
                                child: Text(
                                  DateFormat('yyyy-MM-dd')
                                      .format(_nextPaymentDate),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Payment Mode',
                                border: OutlineInputBorder(),
                              ),
                              initialValue: _paymentMode,
                              items: const [
                                DropdownMenuItem(
                                  value: 'Cash',
                                  child: Text('Cash'),
                                ),
                                DropdownMenuItem(
                                  value: 'UPI',
                                  child: Text('UPI'),
                                ),
                                DropdownMenuItem(
                                  value: 'Card',
                                  child: Text('Card'),
                                ),
                                DropdownMenuItem(
                                  value: 'Bank Transfer',
                                  child: Text('Bank Transfer'),
                                ),
                              ],
                              onChanged: (v) {
                                if (v != null) {
                                  setState(() => _paymentMode = v);
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _notesCtrl,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: 'Admin Notes',
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          side: const BorderSide(
                            color: _RenewalPalette.sageBorder,
                          ),
                          backgroundColor: Colors.white,
                          foregroundColor: _RenewalPalette.darkText,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: () => Navigator.pop(context),
                        child: const Text(
                          'Cancel',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _RenewalPalette.forestGreen,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: _isProcessing ? null : _submit,
                        child: _isProcessing
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text(
                                'Complete renewal',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
