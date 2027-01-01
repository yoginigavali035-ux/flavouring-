
import 'package:flutter/material.dart';

import '../ui/admin_panels.dart';
import '../ui/admin_ui.dart';
import 'plans_logic.dart';

typedef PlanCallback = void Function(Map<String, dynamic> plan);

// ── Small building blocks ───────────────────────────────────────────────────

/// White card that lifts a little on hover (desktop).
class PlanHoverCard extends StatefulWidget {
  const PlanHoverCard({super.key, required this.child, this.highlight = false});
  final Widget child;
  final bool highlight;

  @override
  State<PlanHoverCard> createState() => _PlanHoverCardState();
}

class _PlanHoverCardState extends State<PlanHoverCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final reduce = adminReduceMotion(context);
    final lifted = _hover && !reduce;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: reduce ? Duration.zero : const Duration(milliseconds: 160),
        transform: Matrix4.translationValues(0, lifted ? -2 : 0, 0),
        decoration: BoxDecoration(
          color: AdminTokens.card,
          borderRadius: BorderRadius.circular(AdminTokens.radius),
          border: Border.all(
            color: widget.highlight || lifted ? AdminTokens.olive.withValues(alpha: 0.45) : AdminTokens.border,
            width: widget.highlight ? 1.5 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: AdminTokens.olive.withValues(alpha: lifted ? 0.10 : 0.05),
              blurRadius: lifted ? 18 : 10,
              offset: Offset(0, lifted ? 6 : 3),
            ),
          ],
        ),
        child: widget.child,
      ),
    );
  }
}

class PlanStatusPill extends StatelessWidget {
  const PlanStatusPill({super.key, required this.active});
  final bool active;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: active ? AdminTokens.successSoft : AdminTokens.warningSoft,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      active ? 'Active' : 'Inactive',
      style: TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w700,
        color: active ? AdminTokens.success : AdminTokens.warning,
      ),
    ),
  );
}

class PlanCyclePill extends StatelessWidget {
  const PlanCyclePill(this.label, {super.key});
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(color: AdminTokens.oliveSoft, borderRadius: BorderRadius.circular(20)),
    child: Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AdminTokens.oliveSoftText),
    ),
  );
}

class PlanInfoChip extends StatelessWidget {
  const PlanInfoChip({super.key, required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: AdminTokens.background,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: AdminTokens.border),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: AdminTokens.olive),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AdminTokens.text),
          ),
        ),
      ],
    ),
  );
}

/// Square outlined icon action (table rows, card delete).
class PlanIconAction extends StatelessWidget {
  const PlanIconAction({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.color,
    required this.onPressed,
    this.busy = false,
    this.size = 36,
  });
  final IconData icon;
  final String tooltip;
  final Color color;
  final VoidCallback? onPressed;
  final bool busy;
  final double size;

  @override
  Widget build(BuildContext context) => AdminPressScale(
    child: Tooltip(
      message: tooltip,
      child: Material(
        color: color.withValues(alpha: 0.08),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: color.withValues(alpha: 0.35)),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: busy ? null : onPressed,
          child: SizedBox(
            width: size,
            height: size,
            child: Center(
              child: busy
                  ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: color))
                  : Icon(icon, size: 18, color: color, semanticLabel: tooltip),
            ),
          ),
        ),
      ),
    ),
  );
}

// ── Plan card (mobile + grid) ───────────────────────────────────────────────

class PlanCard extends StatelessWidget {
  const PlanCard({
    super.key,
    required this.plan,
    required this.onView,
    required this.onEdit,
    required this.onToggle,
    required this.onDelete,
    this.toggling = false,
    this.highlight = false,
  });

  final Map<String, dynamic> plan;
  final VoidCallback onView, onEdit, onToggle, onDelete;
  final bool toggling, highlight;

  @override
  Widget build(BuildContext context) {
    final id = planId(plan);
    final active = planActive(plan);
    final code = planCode(plan);
    final cycle = planCycle(plan);
    final days = planCustomDays(plan);
    final narrow = MediaQuery.sizeOf(context).width < 360;

    return PlanHoverCard(
      highlight: highlight,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: ValueKey('plan_card_$id'),
          borderRadius: BorderRadius.circular(AdminTokens.radius),
          onTap: onView,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const AdminIconBox(Icons.card_membership_rounded, size: 40),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            planName(plan),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: AdminTokens.text),
                          ),
                          if (code.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                'ID: $code',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 11, color: AdminTokens.sub),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    PlanStatusPill(active: active),
                  ],
                ),
                const SizedBox(height: 12),
                PlanCyclePill('${cycleLabel(cycle, days)} Billing'),
                const SizedBox(height: 8),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: formatRupees(planPrice(plan)),
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: AdminTokens.text),
                      ),
                      TextSpan(
                        text: '  ${priceSuffix(cycle, days)}',
                        style: const TextStyle(fontSize: 12.5, color: AdminTokens.sub),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    PlanInfoChip(
                      icon: Icons.event_available_rounded,
                      label: classesLabel(plan['classesPerMonth']) == 'Unlimited'
                          ? 'Unlimited Classes'
                          : '${classesLabel(plan['classesPerMonth'])} Classes',
                    ),
                    PlanInfoChip(icon: Icons.fitness_center_rounded, label: '${ptLabel(plan['personalTrainingSessions'])} PT Sessions'),
                    PlanInfoChip(icon: Icons.schedule_rounded, label: planAccessHours(plan)),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: AdminPressScale(
                        child: OutlinedButton.icon(
                          key: ValueKey('plan_edit_$id'),
                          onPressed: onEdit,
                          icon: const Icon(Icons.edit_outlined, size: 16),
                          label: const Text('Edit'),
                          style: adminSecondaryButtonStyle(foreground: AdminTokens.olive).copyWith(
                            side: WidgetStatePropertyAll(BorderSide(color: AdminTokens.olive.withValues(alpha: 0.5))),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: narrow ? 1 : 2,
                      child: AdminPressScale(
                        child: OutlinedButton.icon(
                          key: ValueKey('plan_toggle_$id'),
                          onPressed: toggling ? null : onToggle,
                          icon: toggling
                              ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                              : Icon(Icons.power_settings_new_rounded, size: 16, color: active ? AdminTokens.warning : AdminTokens.success),
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(active ? 'Deactivate' : 'Activate'),
                          ),
                          style: adminSecondaryButtonStyle(
                            foreground: active ? AdminTokens.warning : AdminTokens.success,
                          ).copyWith(
                            backgroundColor: WidgetStatePropertyAll(
                              (active ? AdminTokens.warningSoft : AdminTokens.successSoft).withValues(alpha: 0.6),
                            ),
                            side: WidgetStatePropertyAll(
                              BorderSide(color: (active ? AdminTokens.warning : AdminTokens.success).withValues(alpha: 0.45)),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    PlanIconAction(
                      key: ValueKey('plan_delete_$id'),
                      icon: Icons.delete_outline_rounded,
                      tooltip: 'Delete plan',
                      color: AdminTokens.error,
                      size: AdminTokens.buttonHeight,
                      onPressed: onDelete,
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

// ── Desktop table ───────────────────────────────────────────────────────────

class PlanTable extends StatelessWidget {
  const PlanTable({
    super.key,
    required this.plans,
    required this.onView,
    required this.onEdit,
    required this.onToggle,
    required this.onDelete,
    required this.togglingIds,
    this.highlightId,
  });

  final List<Map<String, dynamic>> plans;
  final PlanCallback onView, onEdit, onToggle, onDelete;
  final Set<String> togglingIds;
  final String? highlightId;

  static const _flex = [3, 26, 22, 14, 12, 11, 10, 11, 11];

  Widget _cell(int i, Widget child, {bool center = false}) => Expanded(
    flex: _flex[i],
    child: Align(alignment: center ? Alignment.center : Alignment.centerLeft, child: child),
  );

  static const _head = TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AdminTokens.text);
  static const _body = TextStyle(fontSize: 13, color: AdminTokens.text);

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('plans_table'),
      decoration: AdminTokens.cardDecoration(),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            color: AdminTokens.background,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                _cell(0, const Text('#', style: _head)),
                _cell(1, const Text('Plan Name', style: _head)),
                _cell(2, const Text('Plan ID', style: _head)),
                _cell(3, const Text('Billing Cycle', style: _head)),
                _cell(4, const Text('Price', style: _head)),
                _cell(5, const Text('Classes', style: _head)),
                _cell(6, const Text('PT', style: _head), center: true),
                _cell(7, const Text('Access', style: _head)),
                _cell(8, const Text('Status', style: _head)),
                const SizedBox(width: 176, child: Center(child: Text('Actions', style: _head))),
              ],
            ),
          ),
          for (var i = 0; i < plans.length; i++) _row(context, i, plans[i]),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, int i, Map<String, dynamic> p) {
    final id = planId(p);
    final active = planActive(p);
    return AdminEntrance(
      index: i,
      child: AnimatedContainer(
        key: ValueKey('plan_row_$id'),
        duration: adminDuration(context, 400),
        decoration: BoxDecoration(
          color: id == highlightId ? AdminTokens.oliveSoft : Colors.white,
          border: const Border(top: BorderSide(color: AdminTokens.border)),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            _cell(0, Text('${i + 1}', style: _body)),
            _cell(1, Text(planName(p), maxLines: 2, overflow: TextOverflow.ellipsis, style: _body.copyWith(fontWeight: FontWeight.w700))),
            _cell(2, Text(planCode(p).isEmpty ? '—' : planCode(p), maxLines: 1, overflow: TextOverflow.ellipsis, style: _body.copyWith(fontSize: 11.5, color: AdminTokens.sub))),
            _cell(3, PlanCyclePill(cycleLabel(planCycle(p), planCustomDays(p)))),
            _cell(4, Text(formatRupees(planPrice(p)), style: _body.copyWith(fontWeight: FontWeight.w800, color: AdminTokens.olive))),
            _cell(5, Text(classesLabel(p['classesPerMonth']), style: _body)),
            _cell(6, Text(ptLabel(p['personalTrainingSessions']), style: _body), center: true),
            _cell(7, Text(planAccessHours(p), maxLines: 1, overflow: TextOverflow.ellipsis, style: _body)),
            _cell(8, PlanStatusPill(active: active)),
            SizedBox(
              width: 176,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  PlanIconAction(key: ValueKey('plan_view_$id'), icon: Icons.visibility_outlined, tooltip: 'View plan', color: AdminTokens.olive, onPressed: () => onView(p)),
                  const SizedBox(width: 6),
                  PlanIconAction(key: ValueKey('plan_edit_$id'), icon: Icons.edit_outlined, tooltip: 'Edit plan', color: AdminTokens.olive, onPressed: () => onEdit(p)),
                  const SizedBox(width: 6),
                  PlanIconAction(
                    key: ValueKey('plan_toggle_$id'),
                    icon: Icons.power_settings_new_rounded,
                    tooltip: active ? 'Deactivate plan' : 'Activate plan',
                    color: active ? AdminTokens.warning : AdminTokens.success,
                    busy: togglingIds.contains(id),
                    onPressed: () => onToggle(p),
                  ),
                  const SizedBox(width: 6),
                  PlanIconAction(key: ValueKey('plan_delete_$id'), icon: Icons.delete_outline_rounded, tooltip: 'Delete plan', color: AdminTokens.error, onPressed: () => onDelete(p)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Dialogs, sheets, feedback ──────────────────────────────────────────────

/// Read-only view of every plan field.
Future<void> showPlanDetails(BuildContext context, Map<String, dynamic> plan, {VoidCallback? onEdit}) {
  return showAdminPanel<void>(
    context,
    label: 'Close plan details',
    builder: (wide) => Builder(
      builder: (ctx) {
        final features = planFeatures(plan);
        final desc = (plan['description'] ?? '').toString().trim();
        final terms = (plan['termsAndConditions'] ?? '').toString().trim();
        final cycle = planCycle(plan);
        final days = planCustomDays(plan);
        Widget section(String t, Widget child) => Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AdminTokens.text)),
              const SizedBox(height: 8),
              child,
            ],
          ),
        );
        return AdminPanelSurface(
          wide: wide,
          maxWidth: 560,
          child: Column(
            key: const ValueKey('plan_details'),
            mainAxisSize: MainAxisSize.min,
            children: [
              AdminPanelHeader(
                icon: Icons.card_membership_rounded,
                title: planName(plan),
                subtitle: planCode(plan).isEmpty ? null : 'ID: ${planCode(plan)}',
                onClose: () => Navigator.pop(ctx),
              ),
              const Divider(height: 1, color: AdminTokens.border),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [PlanStatusPill(active: planActive(plan)), PlanCyclePill(cycleLabel(cycle, days))],
                      ),
                      const SizedBox(height: 10),
                      Text.rich(TextSpan(children: [
                        TextSpan(text: formatRupees(planPrice(plan)), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: AdminTokens.text)),
                        TextSpan(text: '  ${priceSuffix(cycle, days)}', style: const TextStyle(fontSize: 13, color: AdminTokens.sub)),
                      ])),
                      const SizedBox(height: 10),
                      Wrap(spacing: 6, runSpacing: 6, children: [
                        PlanInfoChip(icon: Icons.event_available_rounded, label: 'Classes: ${classesLabel(plan['classesPerMonth'])}'),
                        PlanInfoChip(icon: Icons.fitness_center_rounded, label: 'PT Sessions: ${ptLabel(plan['personalTrainingSessions'])}'),
                        PlanInfoChip(icon: Icons.schedule_rounded, label: 'Access: ${planAccessHours(plan)}'),
                      ]),
                      if (desc.isNotEmpty) section('Description', Text(desc, style: const TextStyle(fontSize: 13.5, color: AdminTokens.sub, height: 1.4))),
                      section(
                        'Features',
                        features.isEmpty
                            ? const Text('No features added', style: TextStyle(fontSize: 13, color: AdminTokens.muted))
                            : Column(children: [for (final f in features) PlanFeatureTile(label: f)]),
                      ),
                      if (terms.isNotEmpty)
                        section(
                          'Terms & Conditions',
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AdminTokens.background,
                              borderRadius: BorderRadius.circular(AdminTokens.fieldRadius),
                              border: Border.all(color: AdminTokens.border),
                            ),
                            child: Text(terms, style: const TextStyle(fontSize: 13, color: AdminTokens.sub, height: 1.4)),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (onEdit != null)
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        key: const ValueKey('plan_details_edit'),
                        style: adminPrimaryButtonStyle(),
                        onPressed: () {
                          Navigator.pop(ctx);
                          onEdit();
                        },
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        label: const Text('Edit Plan'),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    ),
  );
}

/// One feature row (star, label, optional remove).
class PlanFeatureTile extends StatelessWidget {
  const PlanFeatureTile({super.key, required this.label, this.onRemove});
  final String label;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 8),
    padding: EdgeInsets.fromLTRB(12, onRemove == null ? 10 : 4, 4, onRemove == null ? 10 : 4),
    decoration: BoxDecoration(
      color: AdminTokens.oliveSoft.withValues(alpha: 0.7),
      borderRadius: BorderRadius.circular(AdminTokens.fieldRadius),
      border: Border.all(color: AdminTokens.border),
    ),
    child: Row(
      children: [
        const Icon(Icons.star_border_rounded, size: 18, color: AdminTokens.olive),
        const SizedBox(width: 10),
        Expanded(
          child: Text(label, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: AdminTokens.text)),
        ),
        if (onRemove != null)
          IconButton(
            tooltip: 'Remove $label',
            onPressed: onRemove,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.close_rounded, size: 18, color: AdminTokens.text),
          ),
      ],
    ),
  );
}

/// Asks before deleting. Resolves true only on explicit confirmation.
Future<bool> confirmDeletePlan(BuildContext context, String name) => confirmAdminDelete(
  context,
  title: 'Delete membership plan?',
  name: name,
  message: 'This plan will be removed permanently. This action cannot be undone.',
  keyPrefix: 'plan_delete',
);
