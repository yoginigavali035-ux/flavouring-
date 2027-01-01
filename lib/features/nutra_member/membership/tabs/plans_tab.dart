import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../../../core/constants/api_constants.dart';
import '../../../../core/services/api_service.dart';
import '../../member_bottom_nav.dart';
import '../membership_theme.dart';
import '../models/nutra_membership_model.dart';

class _PlanActionOutcome {
  final bool succeeded;
  final bool isPendingRenewal;
  final String? serverStatus;
  final String message;

  const _PlanActionOutcome({
    required this.succeeded,
    required this.isPendingRenewal,
    this.serverStatus,
    required this.message,
  });
}

/// Parses renewal/switch API responses and Dio errors to distinguish a
/// confirmed pending renewal conflict from general network/server errors.
class _MembershipPlanRequestErrorParser {
  static _PlanActionOutcome fromResponseMap(
    Map<String, dynamic> map, {
    required bool isSwitch,
  }) {
    final inner = map['data'] is Map
        ? Map<String, dynamic>.from(map['data'] as Map)
        : <String, dynamic>{};

    final code = (map['code'] ??
            map['errorCode'] ??
            inner['code'] ??
            inner['errorCode'] ??
            '')
        .toString()
        .trim()
        .toLowerCase();

    final msg = (map['message'] ??
            map['error'] ??
            map['msg'] ??
            inner['message'] ??
            inner['error'] ??
            '')
        .toString()
        .trim();

    final bool hasFlag = map['hasPendingRenewal'] == true ||
        map['pendingRenewal'] == true ||
        inner['hasPendingRenewal'] == true ||
        inner['pendingRenewal'] == true;

    final bool confirmedPending =
        _isConfirmedPending(code: code, msg: msg, hasFlag: hasFlag);

    if (confirmedPending) {
      return const _PlanActionOutcome(
        succeeded: false,
        isPendingRenewal: true,
        serverStatus: 'Pending',
        message: 'You already have a pending renewal request',
      );
    }

    return _PlanActionOutcome(
      succeeded: false,
      isPendingRenewal: false,
      message: msg.isNotEmpty
          ? msg
          : (isSwitch
              ? 'Could not submit plan switch request.'
              : 'Could not submit renewal request.'),
    );
  }

  static _PlanActionOutcome fromException(
    Object error, {
    required bool isSwitch,
  }) {
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map) {
        return fromResponseMap(
          Map<String, dynamic>.from(data),
          isSwitch: isSwitch,
        );
      }
      if (data is String && data.trim().isNotEmpty) {
        try {
          final decoded = jsonDecode(data);
          if (decoded is Map) {
            return fromResponseMap(
              Map<String, dynamic>.from(decoded),
              isSwitch: isSwitch,
            );
          }
        } catch (_) {}
        final rawMsg = data.trim();
        if (_isConfirmedPending(code: '', msg: rawMsg, hasFlag: false)) {
          return const _PlanActionOutcome(
            succeeded: false,
            isPendingRenewal: true,
            serverStatus: 'Pending',
            message: 'You already have a pending renewal request',
          );
        }
        return _PlanActionOutcome(
          succeeded: false,
          isPendingRenewal: false,
          message: rawMsg,
        );
      }

      if (error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.receiveTimeout ||
          error.type == DioExceptionType.connectionError) {
        return const _PlanActionOutcome(
          succeeded: false,
          isPendingRenewal: false,
          message: 'Network error. Please check your connection and try again.',
        );
      }

      final statusCode = error.response?.statusCode;
      return _PlanActionOutcome(
        succeeded: false,
        isPendingRenewal: false,
        message: statusCode != null
            ? 'Request failed ($statusCode). Please try again.'
            : 'Failed to submit request. Please try again.',
      );
    }

    final clean = error.toString().replaceFirst('Exception: ', '').trim();
    if (clean.isNotEmpty &&
        _isConfirmedPending(code: '', msg: clean, hasFlag: false)) {
      return const _PlanActionOutcome(
        succeeded: false,
        isPendingRenewal: true,
        serverStatus: 'Pending',
        message: 'You already have a pending renewal request',
      );
    }

    return _PlanActionOutcome(
      succeeded: false,
      isPendingRenewal: false,
      message: clean.isNotEmpty && !clean.startsWith('Instance of ')
          ? clean
          : 'Failed to submit request. Please try again.',
    );
  }

  static bool _isConfirmedPending({
    required String code,
    required String msg,
    required bool hasFlag,
  }) {
    if (hasFlag) return true;
    if (code == 'pending_renewal' ||
        code == 'renewal_pending' ||
        code == 'already_pending_renewal' ||
        code == 'duplicate_renewal_request' ||
        code == 'pending_renewal_request' ||
        (code.contains('pending') && code.contains('renewal'))) {
      return true;
    }

    final lower = msg.toLowerCase();
    return lower.contains('pending renewal') ||
        lower.contains('already have a pending renewal') ||
        lower.contains('already has a pending renewal') ||
        (lower.contains('already') &&
            lower.contains('pending') &&
            lower.contains('renewal'));
  }
}

class PlansTab extends StatefulWidget {
  final NutraMemberProfileModel member;
  final List<MembershipPlanModel> allPlans;
  final MembershipStatusResolution statusResolution;
  final VoidCallback onRefresh;
  final MembershipRenewalRequester? onRequestRenewal;
  final MembershipRenewalRequester? onRequestPlanSwitch;
  final Future<bool> Function()? onRetryPendingCheck;
  final ValueChanged<String?>? onRequestStatusChanged;
  final String? activeServerStatus;

  const PlansTab({
    super.key,
    required this.member,
    required this.allPlans,
    required this.statusResolution,
    required this.onRefresh,
    this.onRequestRenewal,
    this.onRequestPlanSwitch,
    this.onRetryPendingCheck,
    this.onRequestStatusChanged,
    this.activeServerStatus,
  });

  @override
  State<PlansTab> createState() => _PlansTabState();
}

class _PlansTabState extends State<PlansTab> {
  bool _detailsExpanded = false;
  bool _isSubmitting = false;

  bool _isCurrentPlan(MembershipPlanModel plan) {
    if (widget.member.planId.isNotEmpty &&
        plan.id.isNotEmpty &&
        plan.id == widget.member.planId) {
      return true;
    }
    return plan.name.trim().toLowerCase() ==
        widget.member.membershipPlan.trim().toLowerCase();
  }

  MembershipPlanModel? _findCurrentPlanModel() {
    for (final p in widget.allPlans) {
      if (_isCurrentPlan(p)) return p;
    }
    return null;
  }

  Future<_PlanActionOutcome> _submitPlanAction({
    required String planId,
    required bool isSwitch,
  }) async {
    if (_isSubmitting) {
      return const _PlanActionOutcome(
        succeeded: false,
        isPendingRenewal: false,
        message: '',
      );
    }
    setState(() => _isSubmitting = true);

    final startIso = DateTime.now().toIso8601String();
    try {
      Map<String, dynamic>? body;
      final customCallback = isSwitch
          ? (widget.onRequestPlanSwitch ?? widget.onRequestRenewal)
          : widget.onRequestRenewal;

      if (customCallback != null) {
        body = await customCallback(planId, startIso);
      } else {
        final res = await ApiService.post(
          ApiConstants.nutraRenewalRequest,
          data: {'planId': planId, 'startDate': startIso},
        );
        if (res.data is Map) {
          body = Map<String, dynamic>.from(res.data as Map);
        }
      }

      if (!mounted) {
        return const _PlanActionOutcome(
          succeeded: false,
          isPendingRenewal: false,
          message: '',
        );
      }

      if (body != null && body['success'] == false) {
        final parsed = _MembershipPlanRequestErrorParser.fromResponseMap(
          body,
          isSwitch: isSwitch,
        );
        if (parsed.isPendingRenewal) {
          widget.onRequestStatusChanged?.call('Pending');
        } else {
          _showSnack(parsed.message, isError: true);
        }
        return parsed;
      }

      final inner = body?['data'] is Map
          ? Map<String, dynamic>.from(body!['data'] as Map)
          : <String, dynamic>{};
      final rawServerStatus =
          (inner['status'] ?? body?['status'] ?? '').toString().trim();
      final statusDisplay = rawServerStatus.isNotEmpty
          ? rawServerStatus[0].toUpperCase() + rawServerStatus.substring(1)
          : 'Pending approval';
      final message = (body?['message']?.toString().trim() ?? '').isNotEmpty
          ? body!['message'].toString().trim()
          : (isSwitch
              ? 'Switch request submitted ($statusDisplay).'
              : 'Renewal request submitted ($statusDisplay).');

      widget.onRequestStatusChanged?.call(statusDisplay);
      _showSnack(message);
      widget.onRefresh();
      return _PlanActionOutcome(
        succeeded: true,
        isPendingRenewal: false,
        serverStatus: statusDisplay,
        message: message,
      );
    } catch (e) {
      final parsed = _MembershipPlanRequestErrorParser.fromException(
        e,
        isSwitch: isSwitch,
      );
      if (mounted) {
        if (parsed.isPendingRenewal) {
          widget.onRequestStatusChanged?.call('Pending');
        } else {
          _showSnack(parsed.message, isError: true);
        }
      }
      return parsed;
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _showSnack(String message, {bool isError = false}) {
    if (message.trim().isEmpty) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor:
              isError ? MembershipTheme.errorText : MembershipTheme.forestGreen,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          content: Row(
            children: [
              Icon(
                isError
                    ? Icons.error_outline_rounded
                    : Icons.check_circle_outline_rounded,
                color: Colors.white,
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
  }

  Future<void> _openPendingRenewalWarning() async {
    if (!mounted) return;
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PendingRenewalWarningScreen(
          onRetry: () async {
            if (widget.onRetryPendingCheck != null) {
              return widget.onRetryPendingCheck!();
            }
            widget.onRefresh();
            return widget.member.hasPendingRenewal;
          },
        ),
      ),
    );
  }

  Future<void> _openSwitchReviewSheet(MembershipPlanModel plan) async {
    if (_isCurrentPlan(plan)) {
      _handleCurrentPlanRenewal();
      return;
    }
    if (_isSubmitting) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        bool sheetSubmitting = false;
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final termSuffix = MembershipTheme.formatBillingTerm(
              plan.billingCycle,
              plan.customDurationDays,
            );
            final accessSummary =
                '${plan.accessHours} access · ${plan.classesPerMonth == -1 ? 'Unlimited classes' : '${plan.classesPerMonth} classes'}';

            return SafeArea(
              top: false,
              child: Container(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(ctx).height * 0.85,
                ),
                decoration: const BoxDecoration(
                  color: MembershipTheme.warmWhite,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                ),
                padding: EdgeInsets.fromLTRB(
                  18,
                  10,
                  18,
                  MediaQuery.of(ctx).viewInsets.bottom + 16,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: MembershipTheme.sageBorder,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: MembershipTheme.paleSage,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              Icons.swap_horiz_rounded,
                              color: MembershipTheme.forestGreen,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Text(
                              'Switch membership plan?',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: MembershipTheme.darkGreenText,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: MembershipTheme.cardBorder),
                        ),
                        child: Column(
                          children: [
                            _sheetRow(
                              'Current plan',
                              widget.member.membershipPlan,
                            ),
                            const Divider(
                              height: 14,
                              color: MembershipTheme.paleSage,
                            ),
                            _sheetRow('New plan', plan.name),
                            const Divider(
                              height: 14,
                              color: MembershipTheme.paleSage,
                            ),
                            _sheetRow(
                              'Plan price',
                              '${MembershipTheme.formatAmount(plan.price)} $termSuffix',
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        accessSummary,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 13,
                          color: MembershipTheme.mutedText,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: sheetSubmitting || _isSubmitting
                              ? null
                              : () async {
                                  setSheetState(() => sheetSubmitting = true);
                                  final outcome = await _submitPlanAction(
                                    planId: plan.id,
                                    isSwitch: true,
                                  );
                                  if (ctx.mounted) {
                                    Navigator.of(ctx).pop();
                                  }
                                  if (outcome.isPendingRenewal && mounted) {
                                    await _openPendingRenewalWarning();
                                  }
                                },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: MembershipTheme.forestGreen,
                            foregroundColor: Colors.white,
                            disabledBackgroundColor:
                                MembershipTheme.forestGreen.withValues(alpha: 0.55),
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: sheetSubmitting
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text(
                                  'Request switch',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton(
                          onPressed: sheetSubmitting
                              ? null
                              : () => Navigator.of(ctx).pop(),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: MembershipTheme.darkGreenText,
                            side: const BorderSide(
                              color: MembershipTheme.sageBorder,
                              width: 1.4,
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: const Text(
                            'Keep current plan',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _handleCurrentPlanRenewal() async {
    final currentPlan = _findCurrentPlanModel();
    final targetPlanId = (currentPlan != null && currentPlan.id.isNotEmpty)
        ? currentPlan.id
        : (widget.member.planId.isNotEmpty
            ? widget.member.planId
            : widget.member.membershipPlan);
    final outcome = await _submitPlanAction(
      planId: targetPlanId,
      isSwitch: false,
    );
    if (outcome.isPendingRenewal && mounted) {
      await _openPendingRenewalWarning();
    }
  }

  void _openAllPlansScreen() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AvailablePlansScreen(
          member: widget.member,
          plans: widget.allPlans,
          onSelectPlan: (plan) => _openSwitchReviewSheet(plan),
          isCurrentPlan: _isCurrentPlan,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final status = widget.statusResolution;
    final currentPlanModel = _findCurrentPlanModel();
    final accessValue = currentPlanModel != null &&
            currentPlanModel.accessHours.trim().isNotEmpty
        ? currentPlanModel.accessHours
        : (widget.member.accessHours.trim().isNotEmpty
            ? widget.member.accessHours
            : '24/7');

    final previewPlans =
        widget.allPlans.where((p) => !_isCurrentPlan(p)).toList();
    final displayedPreview = previewPlans.isNotEmpty
        ? previewPlans.take(2).toList()
        : widget.allPlans.take(2).toList();

    final bool hasServerPending = widget.member.hasPendingRenewal ||
        (widget.activeServerStatus != null &&
            widget.activeServerStatus!.isNotEmpty);
    final bool isEligibleForRenewal = !hasServerPending &&
        (widget.member.membershipPlan.trim().isNotEmpty ||
            currentPlanModel != null ||
            widget.member.planId.isNotEmpty);

    final String pendingBannerText =
        widget.activeServerStatus ?? widget.member.pendingRenewalStatus ?? 'Pending approval';

    return RefreshIndicator(
      onRefresh: () async => widget.onRefresh(),
      color: MembershipTheme.forestGreen,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          // ── Membership Hero Card ──
          Container(
            decoration: BoxDecoration(
              color: MembershipTheme.heroMintBg,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: MembershipTheme.sageBorder),
            ),
            child: Stack(
              children: [
                const Positioned(
                  top: 8,
                  right: 10,
                  child: MembershipLeafAccent(),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Your membership',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: MembershipTheme.mutedText,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Padding(
                        padding: const EdgeInsets.only(right: 52),
                        child: Text(
                          widget.member.membershipPlan,
                          softWrap: true,
                          style: const TextStyle(
                            fontSize: 23,
                            fontWeight: FontWeight.w800,
                            color: MembershipTheme.darkGreenText,
                            height: 1.2,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: MembershipTheme.badgeBg(status.kind),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: MembershipTheme.badgeBorder(status.kind),
                          ),
                        ),
                        child: Text(
                          status.label,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: MembershipTheme.badgeText(status.kind),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 12,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            '${widget.member.planDuration} days',
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: MembershipTheme.darkGreenText,
                            ),
                          ),
                          if (status.canShowDaysRemaining)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: MembershipTheme.warmWhite,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: MembershipTheme.sageBorder,
                                ),
                              ),
                              child: Text(
                                '${status.daysRemaining} ${status.daysRemaining == 1 ? 'day' : 'days'} remaining',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: MembershipTheme.forestGreen,
                                ),
                              ),
                            ),
                        ],
                      ),
                      if (status.canShowProgress) ...[
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: status.progress!,
                            minHeight: 8,
                            backgroundColor: MembershipTheme.warmWhite,
                            color: (status.daysRemaining ?? 0) <= 7
                                ? MembershipTheme.amberBorder
                                : MembershipTheme.forestGreen,
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      const Divider(
                        height: 1,
                        color: MembershipTheme.sageBorder,
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Membership amount',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                                color: MembershipTheme.darkGreenText,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            MembershipTheme.formatAmount(
                              widget.member.recordedPlanAmount,
                            ),
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: MembershipTheme.darkGreenText,
                            ),
                          ),
                        ],
                      ),
                      if (!_detailsExpanded) ...[
                        const SizedBox(height: 14),
                        InkWell(
                          onTap: () => setState(() => _detailsExpanded = true),
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 11,
                            ),
                            decoration: BoxDecoration(
                              color: MembershipTheme.warmWhite,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: MembershipTheme.sageBorder,
                              ),
                            ),
                            child: const Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Plan details',
                                    style: TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w700,
                                      color: MembershipTheme.darkGreenText,
                                    ),
                                  ),
                                ),
                                Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  color: MembershipTheme.darkGreenText,
                                  size: 22,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),

          // ── Expanded Plan Details Card ──
          if (_detailsExpanded) ...[
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(
                color: MembershipTheme.warmWhite,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: MembershipTheme.cardBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  InkWell(
                    onTap: () => setState(() => _detailsExpanded = false),
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(16),
                    ),
                    child: const Padding(
                      padding: EdgeInsets.fromLTRB(16, 14, 14, 12),
                      child: Row(
                        children: [
                          Icon(
                            Icons.calendar_today_outlined,
                            size: 19,
                            color: MembershipTheme.forestGreen,
                          ),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Plan details',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: MembershipTheme.darkGreenText,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.keyboard_arrow_up_rounded,
                            color: MembershipTheme.darkGreenText,
                            size: 22,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Divider(height: 1, color: MembershipTheme.paleSage),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Column(
                      children: [
                        _detailRow(
                          'Duration',
                          '${widget.member.planDuration} days',
                        ),
                        const Divider(
                          height: 1,
                          color: MembershipTheme.paleSage,
                        ),
                        _detailRow('Batch time', widget.member.batchTime),
                        const Divider(
                          height: 1,
                          color: MembershipTheme.paleSage,
                        ),
                        _detailRow('Access', accessValue),
                        const Divider(
                          height: 1,
                          color: MembershipTheme.paleSage,
                        ),
                        _detailRow('Trainer', widget.member.assignTrainer),
                        const Divider(
                          height: 1,
                          color: MembershipTheme.paleSage,
                        ),
                        _detailRow(
                          'Start date',
                          MembershipTheme.formatDate(widget.member.startDate),
                        ),
                        const Divider(
                          height: 1,
                          color: MembershipTheme.paleSage,
                        ),
                        _detailRow(
                          'Expiry date',
                          MembershipTheme.formatDate(widget.member.expiryDate),
                        ),
                      ],
                    ),
                  ),
                  if (currentPlanModel != null &&
                      currentPlanModel.features.isNotEmpty) ...[
                    const Divider(height: 1, color: MembershipTheme.paleSage),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            "What's included",
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: MembershipTheme.mutedText,
                            ),
                          ),
                          const SizedBox(height: 8),
                          for (final f in currentPlanModel.features)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Padding(
                                    padding: EdgeInsets.only(top: 2),
                                    child: Icon(
                                      Icons.check_circle_outline_rounded,
                                      size: 16,
                                      color: MembershipTheme.forestGreen,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      f,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        color: MembershipTheme.darkGreenText,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],

          // ── Renewal Action or Server Status ──
          if (hasServerPending) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: MembershipTheme.mintSelectedFill,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: MembershipTheme.sageBorder),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.hourglass_top_rounded,
                    color: MembershipTheme.forestGreen,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Request status: $pendingBannerText',
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: MembershipTheme.darkGreenText,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ] else if (isEligibleForRenewal) ...[
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _isSubmitting ? null : _handleCurrentPlanRenewal,
                style: ElevatedButton.styleFrom(
                  backgroundColor: MembershipTheme.forestGreen,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor:
                      MembershipTheme.forestGreen.withValues(alpha: 0.55),
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _isSubmitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Text(
                        'Request renewal',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
            ),
          ],

          // ── Available plans preview ──
          const SizedBox(height: 22),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Available plans',
                  style: TextStyle(
                    fontSize: 17.5,
                    fontWeight: FontWeight.w800,
                    color: MembershipTheme.darkGreenText,
                  ),
                ),
              ),
              if (widget.allPlans.isNotEmpty)
                InkWell(
                  onTap: _openAllPlansScreen,
                  borderRadius: BorderRadius.circular(8),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'View all',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: MembershipTheme.darkGreenText,
                          ),
                        ),
                        SizedBox(width: 2),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: MembershipTheme.darkGreenText,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (displayedPreview.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
              decoration: BoxDecoration(
                color: MembershipTheme.warmWhite,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: MembershipTheme.cardBorder),
              ),
              alignment: Alignment.center,
              child: const Text(
                'No plans available',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: MembershipTheme.mutedText,
                ),
              ),
            )
          else
            for (int i = 0; i < displayedPreview.length; i++) ...[
              if (i > 0) const SizedBox(height: 10),
              _compactPlanRow(displayedPreview[i]),
            ],
        ],
      ),
    );
  }

  Widget _compactPlanRow(MembershipPlanModel plan) {
    final isCurrent = _isCurrentPlan(plan);
    return InkWell(
      onTap: () => _openSwitchReviewSheet(plan),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        decoration: BoxDecoration(
          color: MembershipTheme.warmWhite,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: MembershipTheme.cardBorder),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    plan.name,
                    softWrap: true,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      color: MembershipTheme.darkGreenText,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        plan.billingCycle,
                        style: const TextStyle(
                          fontSize: 13,
                          color: MembershipTheme.mutedText,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (isCurrent) _yourPlanBadge(),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Text(
              MembershipTheme.formatAmount(plan.price),
              style: const TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w800,
                color: MembershipTheme.darkGreenText,
              ),
            ),
            const SizedBox(width: 4),
            const Icon(
              Icons.chevron_right_rounded,
              color: MembershipTheme.mutedText,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 14,
                color: MembershipTheme.mutedText,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: Text(
              value,
              textAlign: TextAlign.right,
              softWrap: true,
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: MembershipTheme.darkGreenText,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sheetRow(String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 14,
            color: MembershipTheme.mutedText,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            softWrap: true,
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: MembershipTheme.darkGreenText,
            ),
          ),
        ),
      ],
    );
  }
}

Widget _yourPlanBadge() {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: MembershipTheme.mintSelectedFill,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: MembershipTheme.sageBorder),
    ),
    child: const Text(
      'Your plan',
      style: TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w700,
        color: MembershipTheme.forestGreen,
      ),
    ),
  );
}

/// Warning screen displayed when a member already has a confirmed pending
/// renewal request and attempts to switch or renew.
class PendingRenewalWarningScreen extends StatefulWidget {
  final Future<bool> Function() onRetry;

  const PendingRenewalWarningScreen({
    super.key,
    required this.onRetry,
  });

  @override
  State<PendingRenewalWarningScreen> createState() =>
      _PendingRenewalWarningScreenState();
}

class _PendingRenewalWarningScreenState
    extends State<PendingRenewalWarningScreen> {
  bool _retrying = false;

  Future<void> _handleRetry() async {
    if (_retrying) return;
    setState(() => _retrying = true);
    try {
      final stillPending = await widget.onRetry();
      if (!mounted) return;
      if (!stillPending) {
        Navigator.of(context).pop(true);
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: MembershipTheme.errorText,
            content: Text(
              'Could not refresh status. Please try again.',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
            ),
          ),
        );
    } finally {
      if (mounted) setState(() => _retrying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: MembershipTheme.warmIvory,
      bottomNavigationBar: const MemberBottomNav(activeIndex: -1),
      appBar: AppBar(
        backgroundColor: MembershipTheme.forestGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(false),
        ),
        title: const Text(
          'Switch plan',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 19,
          ),
        ),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 96),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 30),
            decoration: BoxDecoration(
              color: MembershipTheme.warmWhite,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: MembershipTheme.cardBorder),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  size: 64,
                  color: Color(0xFFDC2626),
                ),
                const SizedBox(height: 16),
                const Text(
                  'You already have a pending renewal request',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: MembershipTheme.darkGreenText,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 22),
                SizedBox(
                  width: 160,
                  child: ElevatedButton(
                    onPressed: _retrying ? null : _handleRetry,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: MembershipTheme.forestGreen,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor:
                          MembershipTheme.forestGreen.withValues(alpha: 0.55),
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: _retrying
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : const Text(
                            'Retry',
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Full list screen opened from "View all" in PlansTab.
class AvailablePlansScreen extends StatelessWidget {
  final NutraMemberProfileModel member;
  final List<MembershipPlanModel> plans;
  final ValueChanged<MembershipPlanModel> onSelectPlan;
  final bool Function(MembershipPlanModel) isCurrentPlan;

  const AvailablePlansScreen({
    super.key,
    required this.member,
    required this.plans,
    required this.onSelectPlan,
    required this.isCurrentPlan,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: MembershipTheme.warmIvory,
      bottomNavigationBar: const MemberBottomNav(activeIndex: -1),
      appBar: AppBar(
        backgroundColor: MembershipTheme.forestGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text(
          'Available plans',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 19,
          ),
        ),
      ),
      body: plans.isEmpty
          ? const Center(
              child: Text(
                'No plans available',
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: MembershipTheme.mutedText,
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              itemCount: plans.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final plan = plans[index];
                final isCurrent = isCurrentPlan(plan);
                final classesLabel = plan.classesPerMonth == -1
                    ? 'Unlimited classes'
                    : '${plan.classesPerMonth} classes';
                final subtitleLine = '${plan.accessHours} access · $classesLabel';

                return InkWell(
                  onTap: () => onSelectPlan(plan),
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: MembershipTheme.warmWhite,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isCurrent
                            ? MembershipTheme.forestGreen.withValues(alpha: 0.45)
                            : MembershipTheme.cardBorder,
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                plan.name,
                                softWrap: true,
                                style: const TextStyle(
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w800,
                                  color: MembershipTheme.darkGreenText,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    plan.billingCycle,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      color: MembershipTheme.mutedText,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  if (isCurrent) _yourPlanBadge(),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                subtitleLine,
                                softWrap: true,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: MembershipTheme.mutedText,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          MembershipTheme.formatAmount(plan.price),
                          style: const TextStyle(
                            fontSize: 17.5,
                            fontWeight: FontWeight.w800,
                            color: MembershipTheme.darkGreenText,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: MembershipTheme.mutedText,
                          size: 20,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
