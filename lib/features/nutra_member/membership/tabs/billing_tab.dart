import 'package:flutter/material.dart';

import '../../../../core/constants/api_constants.dart';
import '../../../../core/services/api_service.dart';
import '../member_receipt_preview_screen.dart';
import '../membership_theme.dart';
import '../models/nutra_membership_model.dart';

class BillingTab extends StatefulWidget {
  final NutraMemberProfileModel member;
  final VoidCallback onRefresh;
  final MembershipPaymentSubmitter? onSubmitPayment;
  final ReceiptPayloadFetcher? onFetchReceipt;
  final ClinicBrandingFetcher? onFetchBrandingSettings;
  final ReceiptAssetFetcher? onFetchAssetBytes;
  final ReceiptPdfRasterizer? onRasterizePdf;
  final ReceiptPdfDownloader? onDownloadPdf;
  final ReceiptPdfPrinter? onPrintPdf;

  const BillingTab({
    super.key,
    required this.member,
    required this.onRefresh,
    this.onSubmitPayment,
    this.onFetchReceipt,
    this.onFetchBrandingSettings,
    this.onFetchAssetBytes,
    this.onRasterizePdf,
    this.onDownloadPdf,
    this.onPrintPdf,
  });

  @override
  State<BillingTab> createState() => _BillingTabState();
}

class _BillingTabState extends State<BillingTab> {
  bool _isPaying = false;
  String _selectedMode = 'Cash';

  void _showPaymentModal() {
    setState(() => _selectedMode = 'Cash');
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        top: false,
        child: Container(
          decoration: const BoxDecoration(
            color: MembershipTheme.warmWhite,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: EdgeInsets.fromLTRB(
            20,
            16,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: StatefulBuilder(
            builder: (ctx, setModalState) {
              const modes = [
                {'id': 'Cash', 'label': 'Cash', 'icon': Icons.money_rounded},
                {'id': 'UPI', 'label': 'UPI', 'icon': Icons.qr_code_rounded},
                {'id': 'Card', 'label': 'Card', 'icon': Icons.credit_card_rounded},
                {
                  'id': 'Bank Transfer',
                  'label': 'Bank Transfer',
                  'icon': Icons.account_balance_rounded,
                },
                {
                  'id': 'Cheque',
                  'label': 'Cheque',
                  'icon': Icons.request_quote_rounded,
                },
                {'id': 'Other', 'label': 'Other', 'icon': Icons.more_horiz_rounded},
              ];

              return SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Expanded(
                          child: Text(
                            'Select payment method',
                            style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                              color: MembershipTheme.darkGreenText,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.close_rounded,
                            color: MembershipTheme.mutedText,
                          ),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Choose how you will pay your pending dues of ${MembershipTheme.formatAmount(widget.member.recordedDueAmount)}.',
                      style: const TextStyle(
                        color: MembershipTheme.mutedText,
                        fontSize: 13.5,
                      ),
                    ),
                    const SizedBox(height: 16),
                    GridView.count(
                      crossAxisCount: 3,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      childAspectRatio: 1.15,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                      children: modes.map((m) {
                        final isSel = _selectedMode == m['id'];
                        return InkWell(
                          onTap: () {
                            setModalState(() => _selectedMode = m['id'] as String);
                            setState(() => _selectedMode = m['id'] as String);
                          },
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            decoration: BoxDecoration(
                              color: isSel
                                  ? MembershipTheme.mintSelectedFill
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isSel
                                    ? MembershipTheme.forestGreen
                                    : MembershipTheme.cardBorder,
                                width: isSel ? 1.8 : 1.1,
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  m['icon'] as IconData,
                                  color: isSel
                                      ? MembershipTheme.forestGreen
                                      : MembershipTheme.mutedText,
                                  size: 22,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  m['label'] as String,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: MembershipTheme.darkGreenText,
                                    fontWeight: isSel
                                        ? FontWeight.w700
                                        : FontWeight.w600,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _isPaying
                            ? null
                            : () {
                                Navigator.pop(ctx);
                                _submitPaymentRequest();
                              },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: MembershipTheme.forestGreen,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 15),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: const Text(
                          'Submit payment request',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15.5,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Future<void> _submitPaymentRequest() async {
    if (_isPaying) return;
    setState(() => _isPaying = true);
    final payload = <String, dynamic>{
      'profileId': widget.member.id,
      'amount': widget.member.dueAmount,
      'paymentMode': _selectedMode,
      'notes':
          'Payment via $_selectedMode - Requested via Member Dashboard for pending dues.',
    };

    try {
      Map<String, dynamic>? body;
      if (widget.onSubmitPayment != null) {
        body = await widget.onSubmitPayment!(payload);
      } else {
        final res = await ApiService.post(
          ApiConstants.gymPaymentRequest,
          data: payload,
        );
        if (res.data is Map) {
          body = Map<String, dynamic>.from(res.data as Map);
        }
      }

      if (!mounted) return;
      if (body != null && body['success'] == false) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              body['message']?.toString() ?? 'Failed to submit payment request.',
            ),
            backgroundColor: MembershipTheme.errorText,
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }

      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            backgroundColor: MembershipTheme.forestGreen,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            content: Row(
              children: [
                const Icon(Icons.check_circle_outline_rounded, color: Colors.white),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Payment request ($_selectedMode) submitted. Admin will review.',
                  ),
                ),
              ],
            ),
          ),
        );
      widget.onRefresh();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Failed to submit payment request. Contact admin.'),
          backgroundColor: MembershipTheme.errorText,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isPaying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.member;
    final hasPendingDue = (m.recordedDueAmount ?? 0) > 0;
    final fullyPaid = m.isFullyPaidConfirmed;

    return RefreshIndicator(
      onRefresh: () async => widget.onRefresh(),
      color: MembershipTheme.forestGreen,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          // ── Hero Amount Due Card ──
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: MembershipTheme.heroMintBg,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: MembershipTheme.sageBorder),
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
                          const Text(
                            'Amount due',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: MembershipTheme.darkGreenText,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            MembershipTheme.formatAmount(m.recordedDueAmount),
                            style: TextStyle(
                              fontSize: m.recordedDueAmount == null ? 22 : 34,
                              fontWeight: FontWeight.w800,
                              color: hasPendingDue
                                  ? MembershipTheme.errorText
                                  : MembershipTheme.darkGreenText,
                              height: 1.1,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: MembershipTheme.warmWhite.withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.account_balance_wallet_outlined,
                        color: MembershipTheme.forestGreen,
                        size: 24,
                      ),
                    ),
                  ],
                ),
                if (fullyPaid) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: MembershipTheme.mintSelectedFill,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: MembershipTheme.sageBorder),
                    ),
                    child: const Text(
                      'Fully paid',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: MembershipTheme.forestGreen,
                      ),
                    ),
                  ),
                ],
                if (hasPendingDue) ...[
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _isPaying ? null : _showPaymentModal,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: MembershipTheme.forestGreen,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: _isPaying
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2,
                              ),
                            )
                          : const Icon(Icons.payments_outlined, size: 18),
                      label: Text(
                        _isPaying ? 'Requesting...' : 'Pay dues now',
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),

          // ── Billing details Card ──
          Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            decoration: BoxDecoration(
              color: MembershipTheme.warmWhite,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: MembershipTheme.cardBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.receipt_long_outlined,
                      size: 20,
                      color: MembershipTheme.forestGreen,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Billing details',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: MembershipTheme.darkGreenText,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Divider(height: 1, color: MembershipTheme.paleSage),
                _keyValueRow(
                  'Plan amount',
                  MembershipTheme.formatAmount(m.recordedPlanAmount),
                ),
                if (m.recordedDiscount != null && m.recordedDiscount! > 0) ...[
                  const Divider(height: 1, color: MembershipTheme.paleSage),
                  _keyValueRow(
                    'Discount',
                    '- ${MembershipTheme.formatAmount(m.recordedDiscount)}',
                  ),
                ],
                const Divider(height: 1, color: MembershipTheme.paleSage),
                _keyValueRow(
                  'Final amount',
                  MembershipTheme.formatAmount(m.recordedFinalAmount),
                ),
                const Divider(height: 1, color: MembershipTheme.paleSage),
                _keyValueRow(
                  'Amount paid',
                  MembershipTheme.formatAmount(m.recordedPaidAmount),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // ── Payment details Card ──
          Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            decoration: BoxDecoration(
              color: MembershipTheme.warmWhite,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: MembershipTheme.cardBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.credit_card_outlined,
                      size: 20,
                      color: MembershipTheme.forestGreen,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Payment details',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: MembershipTheme.darkGreenText,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Divider(height: 1, color: MembershipTheme.paleSage),
                _keyValueRow('Payment method', m.paymentMode),
                const Divider(height: 1, color: MembershipTheme.paleSage),
                _keyValueRow(
                  'Payment date',
                  MembershipTheme.formatDate(m.paymentDate),
                ),
                if (m.transactionId.trim().isNotEmpty) ...[
                  const Divider(height: 1, color: MembershipTheme.paleSage),
                  _keyValueRow('Transaction ID', m.transactionId),
                ],
              ],
            ),
          ),

          if (m.notes.trim().isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: MembershipTheme.paleSage.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: MembershipTheme.sageBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Clinic notes',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: MembershipTheme.forestGreen,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    m.notes,
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: MembershipTheme.darkGreenText,
                    ),
                  ),
                ],
              ),
            ),
          ],

          if (m.paymentHistory.isNotEmpty) ...[
            const SizedBox(height: 20),
            const Text(
              'Transaction history',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: MembershipTheme.darkGreenText,
              ),
            ),
            const SizedBox(height: 10),
            for (int i = 0; i < m.paymentHistory.length; i++) ...[
              if (i > 0) const SizedBox(height: 10),
              _historyTile(m.paymentHistory[i], m),
            ],
          ],
        ],
      ),
    );
  }

  Widget _keyValueRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 14.5,
                color: MembershipTheme.mutedText,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: Text(
              value,
              textAlign: TextAlign.right,
              softWrap: true,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: MembershipTheme.darkGreenText,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _historyTile(PaymentHistoryItem hist, NutraMemberProfileModel member) {
    return InkWell(
      onTap: () => _openFullReceipt(context, hist, member),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: MembershipTheme.warmWhite,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: MembershipTheme.cardBorder),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: MembershipTheme.paleSage,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.receipt_long_rounded,
                color: MembershipTheme.forestGreen,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    hist.description.isNotEmpty
                        ? hist.description
                        : 'Membership fee',
                    softWrap: true,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14.5,
                      color: MembershipTheme.darkGreenText,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${MembershipTheme.formatDate(hist.paymentDate)} · ${hist.paymentMethod}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: MembershipTheme.mutedText,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  MembershipTheme.formatAmount(hist.amount),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: MembershipTheme.darkGreenText,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  hist.status,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: MembershipTheme.forestGreen,
                  ),
                ),
              ],
            ),
            const SizedBox(width: 4),
            const Icon(
              Icons.chevron_right_rounded,
              color: MembershipTheme.mutedText,
              size: 18,
            ),
          ],
        ),
      ),
    );
  }

  void _openFullReceipt(
    BuildContext context,
    PaymentHistoryItem item,
    NutraMemberProfileModel member,
  ) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => MemberReceiptPreviewScreen(
          payment: item,
          memberProfile: member,
          onFetchReceipt: widget.onFetchReceipt,
          onFetchBrandingSettings: widget.onFetchBrandingSettings,
          onFetchAssetBytes: widget.onFetchAssetBytes,
          onRasterizePdf: widget.onRasterizePdf,
          onDownloadPdf: widget.onDownloadPdf,
          onPrintPdf: widget.onPrintPdf,
        ),
      ),
    );
  }
}
