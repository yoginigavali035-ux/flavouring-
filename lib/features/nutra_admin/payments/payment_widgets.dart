import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';

import '../ui/admin_ui.dart';
import 'payment_models.dart';

/// Payment Management palette — the shared Nutricare admin tokens.
class PaymentTheme {
  PaymentTheme._();

  static const Color forestDark = AdminTokens.olive;
  static const Color forestAccent = AdminTokens.olive;
  static const Color appBarGradientStart = AdminTokens.headerStart;
  static const Color appBarGradientMid = AdminTokens.headerEnd;
  static const Color appBarGradientEnd = AdminTokens.headerEnd;

  static const Color teal = AdminTokens.teal;
  static const Color emerald = AdminTokens.success;
  static const Color freshGreen = AdminTokens.success;
  static const Color amber = Color(0xFFE08A2E); // soft orange
  static const Color orange = AdminTokens.warning;
  static const Color red = AdminTokens.error;
  // No purple/blue in the clinic theme: these map to olive / deep teal.
  static const Color purple = Color(0xFF5E7A2E);
  static const Color blue = Color(BrandHex.staffDeep);

  static const Color background = AdminTokens.background;
  static const Color cardBorder = AdminTokens.border;
  static const Color paleMint = AdminTokens.tealSoft;
  static const Color paleSage = AdminTokens.oliveSoft;
  static const Color paleAmber = AdminTokens.warningSoft;
  static const Color paleRose = AdminTokens.errorSoft;
  static const Color paleBlue = Color(BrandHex.tint9);
  static const Color palePurple = Color(BrandHex.tintLeaf);

  static const Color primaryText = AdminTokens.text;
  static const Color secondaryText = AdminTokens.sub;

  static BoxDecoration cardDecoration({
    Color color = Colors.white,
    double radius = 16,
    Color borderColor = cardBorder,
    double borderWidth = 1,
    bool shadow = true,
  }) {
    return BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: borderColor, width: borderWidth),
      boxShadow: shadow
          ? [
              BoxShadow(
                color: forestDark.withValues(alpha: 0.045),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ]
          : null,
    );
  }
}

/// Interactive wrapper providing crisp hover + press scale animations without sluggishness.
class AnimatedPressableCard extends StatefulWidget {
  const AnimatedPressableCard({
    super.key,
    required this.child,
    this.onTap,
    this.borderRadius = 16,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double borderRadius;

  @override
  State<AnimatedPressableCard> createState() => _AnimatedPressableCardState();
}

class _AnimatedPressableCardState extends State<AnimatedPressableCard> {
  bool _pressed = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final bool reduced = MediaQuery.disableAnimationsOf(context);
    final double scale = _pressed && !reduced ? 0.985 : 1.0;

    return MouseRegion(
      cursor: widget.onTap != null
          ? SystemMouseCursors.click
          : MouseCursor.defer,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: widget.onTap != null
            ? (_) => setState(() => _pressed = true)
            : null,
        onTapUp: widget.onTap != null
            ? (_) => setState(() => _pressed = false)
            : null,
        onTapCancel: widget.onTap != null
            ? () => setState(() => _pressed = false)
            : null,
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: scale,
          duration: Duration(milliseconds: reduced ? 0 : 120),
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: Duration(milliseconds: reduced ? 0 : 160),
            curve: Curves.easeOutCubic,
            transform: Matrix4.translationValues(
              0,
              _hovered && !reduced ? -1.5 : 0,
              0,
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// Top hero banner with clinic wallet icon, Record Payment CTA, and Excel export trigger.
class PaymentHeroCard extends StatelessWidget {
  const PaymentHeroCard({
    super.key,
    required this.onRecordPayment,
    required this.onExportExcel,
    required this.isDesktop,
    this.exporting = false,
  });

  final VoidCallback onRecordPayment;
  final VoidCallback onExportExcel;
  final bool isDesktop;
  final bool exporting;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(isDesktop ? 22 : 18),
      decoration: PaymentTheme.cardDecoration(radius: 18),
      child: isDesktop
          ? Row(
              children: [
                _walletBadge(),
                const SizedBox(width: 14),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Payment Management',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: PaymentTheme.primaryText,
                          letterSpacing: -0.3,
                        ),
                      ),
                      SizedBox(height: 3),
                      Text(
                        'Track member payments, invoices & revenue',
                        style: TextStyle(
                          fontSize: 13.5,
                          color: PaymentTheme.secondaryText,
                        ),
                      ),
                    ],
                  ),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('export_excel_btn'),
                  onPressed: exporting ? null : onExportExcel,
                  icon: exporting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.table_chart_outlined, size: 18),
                  label: Text(exporting ? 'Exporting...' : 'Export Excel'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: PaymentTheme.forestDark,
                    backgroundColor: PaymentTheme.paleSage,
                    side: const BorderSide(color: PaymentTheme.cardBorder),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                _recordButton(compact: false),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    _walletBadge(),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Payment Management',
                            style: TextStyle(
                              fontSize: 17.5,
                              fontWeight: FontWeight.w800,
                              color: PaymentTheme.primaryText,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Track member payments & revenue',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: PaymentTheme.secondaryText,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Tooltip(
                      message: 'Export Excel',
                      child: InkWell(
                        key: const ValueKey('export_excel_btn'),
                        onTap: exporting ? null : onExportExcel,
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: PaymentTheme.paleSage,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: PaymentTheme.cardBorder),
                          ),
                          child: exporting
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: PaymentTheme.forestDark,
                                  ),
                                )
                              : const Icon(
                                  Icons.file_download_outlined,
                                  size: 19,
                                  color: PaymentTheme.forestDark,
                                ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _recordButton(compact: true),
              ],
            ),
    );
  }

  Widget _walletBadge() {
    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        color: PaymentTheme.paleMint,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: PaymentTheme.teal.withValues(alpha: 0.2)),
      ),
      child: const Icon(
        Icons.account_balance_wallet_rounded,
        color: PaymentTheme.teal,
        size: 24,
      ),
    );
  }

  Widget _recordButton({required bool compact}) {
    return ElevatedButton.icon(
      key: const ValueKey('record_payment_btn'),
      onPressed: onRecordPayment,
      icon: const Icon(Icons.add_rounded, color: Colors.white, size: 20),
      label: const Text(
        'Record Payment',
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
        ),
      ),
      style: ElevatedButton.styleFrom(
        backgroundColor: PaymentTheme.teal,
        foregroundColor: Colors.white,
        elevation: 0,
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 16 : 20,
          vertical: compact ? 13 : 15,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}

enum PaymentSummarySelection {
  none,
  totalRevenue,
  thisMonth,
  totalTransactions,
}

/// Three responsive clickable KPI cards matching the reference mockup.
class PaymentSummarySection extends StatelessWidget {
  const PaymentSummarySection({
    super.key,
    required this.stats,
    required this.loading,
    required this.selection,
    required this.onCardTap,
  });

  final PaymentStats stats;
  final bool loading;
  final PaymentSummarySelection selection;
  final ValueChanged<PaymentSummarySelection> onCardTap;

  @override
  Widget build(BuildContext context) {
    final cards = [
      (
        id: PaymentSummarySelection.totalRevenue,
        key: const ValueKey('summary_card_total_revenue'),
        label: 'Total Revenue',
        value: formatCompactRevenue(stats.totalRevenue),
        tooltip: formatInr(stats.totalRevenue),
        sub: 'All time',
        accent: PaymentTheme.teal,
        bg: PaymentTheme.paleMint,
        icon: Icons.trending_up_rounded,
      ),
      (
        id: PaymentSummarySelection.thisMonth,
        key: const ValueKey('summary_card_this_month'),
        label: 'This Month',
        value: formatCompactRevenue(stats.thisMonthRevenue),
        tooltip: formatInr(stats.thisMonthRevenue),
        sub: '${stats.thisMonthTransactions} txns',
        accent: PaymentTheme.emerald,
        bg: AdminTokens.successSoft,
        icon: Icons.calendar_today_rounded,
      ),
      (
        id: PaymentSummarySelection.totalTransactions,
        key: const ValueKey('summary_card_total_txns'),
        label: 'Total Txns',
        value: '${stats.totalTransactions}',
        tooltip: '${stats.totalTransactions} transactions',
        sub: '${stats.thisMonthTransactions} this month',
        accent: PaymentTheme.amber,
        bg: PaymentTheme.paleAmber,
        icon: Icons.layers_outlined,
      ),
    ];

    return Row(
      children: [
        for (var i = 0; i < cards.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: AnimatedPressableCard(
              onTap: () => onCardTap(cards[i].id),
              borderRadius: 14,
              child: AnimatedContainer(
                key: cards[i].key,
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.fromLTRB(11, 12, 10, 12),
                decoration: BoxDecoration(
                  color: cards[i].bg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: selection == cards[i].id
                        ? cards[i].accent
                        : cards[i].accent.withValues(alpha: 0.25),
                    width: selection == cards[i].id ? 1.8 : 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: cards[i].accent.withValues(
                        alpha: selection == cards[i].id ? 0.14 : 0.05,
                      ),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: loading
                    ? const SizedBox(
                        height: 68,
                        child: Center(
                          child: SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: PaymentTheme.teal,
                            ),
                          ),
                        ),
                      )
                    : Container(
                        padding: const EdgeInsets.only(left: 8),
                        decoration: BoxDecoration(
                          border: Border(
                            left: BorderSide(
                              color: cards[i].accent,
                              width: 3.5,
                            ),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              cards[i].icon,
                              size: 18,
                              color: cards[i].accent,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              cards[i].label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: PaymentTheme.secondaryText,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Tooltip(
                              message: cards[i].tooltip,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  cards[i].value,
                                  style: TextStyle(
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w800,
                                    color: cards[i].accent == PaymentTheme.amber
                                        ? PaymentTheme.orange
                                        : cards[i].accent,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              cards[i].sub,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w500,
                                color: PaymentTheme.secondaryText,
                              ),
                            ),
                          ],
                        ),
                      ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class PaymentMemberAvatar extends StatelessWidget {
  const PaymentMemberAvatar({
    super.key,
    required this.initial,
    this.imageUrl,
    this.radius = 20,
  });

  final String initial;
  final String? imageUrl;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final fallback = CircleAvatar(
      radius: radius,
      backgroundColor: PaymentTheme.paleMint,
      child: Text(
        initial,
        style: TextStyle(
          color: PaymentTheme.teal,
          fontWeight: FontWeight.w800,
          fontSize: radius * 0.78,
        ),
      ),
    );

    final url = imageUrl?.trim();
    if (url == null || url.isEmpty) return fallback;

    return CircleAvatar(
      radius: radius,
      backgroundColor: PaymentTheme.paleMint,
      child: ClipOval(
        child: Image.network(
          url,
          width: radius * 2,
          height: radius * 2,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => fallback,
        ),
      ),
    );
  }
}

class PaymentStatusBadge extends StatelessWidget {
  const PaymentStatusBadge({super.key, required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color fg) = switch (status) {
      'Paid' => (PaymentTheme.paleMint, PaymentTheme.teal),
      'Partially Paid' => (PaymentTheme.paleAmber, PaymentTheme.orange),
      'Pending' || 'Failed' => (PaymentTheme.paleRose, PaymentTheme.red),
      'Refunded' => (PaymentTheme.palePurple, PaymentTheme.purple),
      _ => (const Color(0xFFF1F5F9), PaymentTheme.secondaryText),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        status,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fg),
      ),
    );
  }
}

class PaymentTagChip extends StatelessWidget {
  const PaymentTagChip({
    super.key,
    required this.label,
    required this.backgroundColor,
    required this.textColor,
  });

  final String label;
  final Color backgroundColor;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: textColor,
        ),
      ),
    );
  }
}

/// Mobile payment transaction card matching Panel 1 of the reference design.
class PaymentTransactionCard extends StatelessWidget {
  const PaymentTransactionCard({
    super.key,
    required this.payment,
    required this.onView,
    required this.onPrint,
    this.onDelete,
    this.allowDelete = true,
  });

  final PaymentRecord payment;
  final VoidCallback onView;
  final VoidCallback onPrint;
  final VoidCallback? onDelete;
  final bool allowDelete;

  @override
  Widget build(BuildContext context) {
    final status = payment.resolvedStatus;
    final subLine = payment.memberPhone.isNotEmpty
        ? payment.memberPhone
        : (payment.transactionId.isNotEmpty
              ? payment.transactionId
              : (payment.displayNotes.isNotEmpty
                    ? payment.displayNotes
                    : 'Receipt #${payment.displayReceiptNo}'));

    return AnimatedPressableCard(
      onTap: onView,
      child: Container(
        key: ValueKey<String>('payment_card_${payment.id}'),
        padding: const EdgeInsets.all(15),
        decoration: PaymentTheme.cardDecoration(radius: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                PaymentMemberAvatar(
                  initial: payment.initial,
                  imageUrl: payment.profileImage,
                  radius: 21,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        payment.memberName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: PaymentTheme.primaryText,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subLine,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: PaymentTheme.secondaryText,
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
                      formatInr(payment.amount),
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: PaymentTheme.teal,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      formatPaymentDate(payment.paymentDate),
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: PaymentTheme.secondaryText,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 11),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                PaymentTagChip(
                  label: payment.paymentType,
                  backgroundColor: PaymentTheme.paleBlue,
                  textColor: PaymentTheme.blue,
                ),
                PaymentTagChip(
                  label: payment.paymentMethod,
                  backgroundColor: PaymentTheme.palePurple,
                  textColor: PaymentTheme.purple,
                ),
                PaymentStatusBadge(status: status),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _actionButton(
                    key: ValueKey<String>('view_payment_${payment.id}'),
                    icon: Icons.visibility_outlined,
                    label: 'View',
                    bg: PaymentTheme.paleBlue,
                    fg: PaymentTheme.blue,
                    border: const Color(0xFFBFDBFE),
                    onTap: onView,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _actionButton(
                    key: ValueKey<String>('print_payment_${payment.id}'),
                    icon: Icons.print_outlined,
                    label: 'Print',
                    bg: PaymentTheme.paleMint,
                    fg: PaymentTheme.teal,
                    border: const Color(0xFF99F6E4),
                    onTap: onPrint,
                  ),
                ),
                if (allowDelete && onDelete != null) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: _actionButton(
                      key: ValueKey<String>('delete_payment_${payment.id}'),
                      icon: Icons.delete_outline_rounded,
                      label: 'Delete',
                      bg: PaymentTheme.paleRose,
                      fg: PaymentTheme.red,
                      border: const Color(0xFFFECDD3),
                      onTap: onDelete!,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _actionButton({
    required Key key,
    required IconData icon,
    required String label,
    required Color bg,
    required Color fg,
    required Color border,
    required VoidCallback onTap,
  }) {
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        key: key,
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: border),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: fg),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Structured desktop/tablet payment table with row hover & actions.
class DesktopPaymentTable extends StatelessWidget {
  const DesktopPaymentTable({
    super.key,
    required this.payments,
    required this.onView,
    required this.onPrint,
    this.onDelete,
    this.allowDelete = true,
  });

  final List<PaymentRecord> payments;
  final ValueChanged<PaymentRecord> onView;
  final ValueChanged<PaymentRecord> onPrint;
  final ValueChanged<PaymentRecord>? onDelete;
  final bool allowDelete;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('desktop_payment_table'),
      decoration: PaymentTheme.cardDecoration(radius: 16),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
            decoration: const BoxDecoration(
              color: Color(0xFFF4F7F1),
              border: Border(
                bottom: BorderSide(color: PaymentTheme.cardBorder),
              ),
            ),
            child: const Row(
              children: [
                Expanded(flex: 3, child: _HeaderCell('MEMBER')),
                Expanded(flex: 2, child: _HeaderCell('AMOUNT')),
                Expanded(flex: 2, child: _HeaderCell('TYPE')),
                Expanded(flex: 2, child: _HeaderCell('METHOD')),
                Expanded(flex: 2, child: _HeaderCell('DATE')),
                Expanded(flex: 2, child: _HeaderCell('STATUS')),
                SizedBox(
                  width: 140,
                  child: Text(
                    'ACTIONS',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                      color: PaymentTheme.secondaryText,
                    ),
                  ),
                ),
              ],
            ),
          ),
          for (var i = 0; i < payments.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: PaymentTheme.cardBorder),
            InkWell(
              onTap: () => onView(payments[i]),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 13,
                ),
                child: Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: Row(
                        children: [
                          PaymentMemberAvatar(
                            initial: payments[i].initial,
                            imageUrl: payments[i].profileImage,
                            radius: 17,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  payments[i].memberName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: PaymentTheme.primaryText,
                                  ),
                                ),
                                if (payments[i].memberPhone.isNotEmpty)
                                  Text(
                                    payments[i].memberPhone,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: PaymentTheme.secondaryText,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        formatInr(payments[i].amount),
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: PaymentTheme.teal,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        payments[i].paymentType,
                        style: const TextStyle(
                          fontSize: 13,
                          color: PaymentTheme.primaryText,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        payments[i].paymentMethod,
                        style: const TextStyle(
                          fontSize: 13,
                          color: PaymentTheme.primaryText,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        formatPaymentDate(payments[i].paymentDate),
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: PaymentTheme.secondaryText,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: PaymentStatusBadge(
                          status: payments[i].resolvedStatus,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 140,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _iconAction(
                            key: ValueKey('desktop_view_${payments[i].id}'),
                            icon: Icons.visibility_outlined,
                            color: PaymentTheme.blue,
                            bg: PaymentTheme.paleBlue,
                            tooltip: 'View Receipt',
                            onTap: () => onView(payments[i]),
                          ),
                          const SizedBox(width: 6),
                          _iconAction(
                            key: ValueKey('desktop_print_${payments[i].id}'),
                            icon: Icons.print_outlined,
                            color: PaymentTheme.teal,
                            bg: PaymentTheme.paleMint,
                            tooltip: 'Print Receipt',
                            onTap: () => onPrint(payments[i]),
                          ),
                          if (allowDelete && onDelete != null) ...[
                            const SizedBox(width: 6),
                            _iconAction(
                              key: ValueKey('desktop_delete_${payments[i].id}'),
                              icon: Icons.delete_outline_rounded,
                              color: PaymentTheme.red,
                              bg: PaymentTheme.paleRose,
                              tooltip: 'Delete Payment',
                              onTap: () => onDelete!(payments[i]),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _iconAction({
    required Key key,
    required IconData icon,
    required Color color,
    required Color bg,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          key: key,
          onTap: onTap,
          borderRadius: BorderRadius.circular(9),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Icon(icon, size: 17, color: color),
          ),
        ),
      ),
    );
  }
}

class _HeaderCell extends StatelessWidget {
  const _HeaderCell(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.6,
        color: PaymentTheme.secondaryText,
      ),
    );
  }
}

class PaymentEmptyState extends StatelessWidget {
  const PaymentEmptyState({
    super.key,
    required this.title,
    required this.subtitle,
    this.icon = Icons.receipt_long_outlined,
    this.iconColor = PaymentTheme.teal,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color iconColor;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 34),
      decoration: PaymentTheme.cardDecoration(radius: 16),
      child: Column(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: PaymentTheme.paleSage,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Icon(icon, size: 30, color: iconColor),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w800,
              color: PaymentTheme.primaryText,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13,
              color: PaymentTheme.secondaryText,
            ),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: onAction,
              icon: const Icon(Icons.refresh_rounded, size: 17),
              label: Text(actionLabel!),
              style: OutlinedButton.styleFrom(
                foregroundColor: PaymentTheme.forestDark,
                side: const BorderSide(color: PaymentTheme.cardBorder),
                backgroundColor: PaymentTheme.paleSage,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
