import 'package:flutter/material.dart';

import '../ui/admin_ui.dart';

/// Classes palette — the shared Nutricare admin tokens.
class CL {
  CL._();
  static const headerGradient = AdminTokens.headerGradient;
  static const tabInactive = AdminTokens.tabInactive;

  static const teal = AdminTokens.teal;
  static const tealSoft = AdminTokens.tealSoft;
  static const bg = AdminTokens.background;
  static const card = AdminTokens.card;
  static const border = AdminTokens.border;
  static const text = AdminTokens.text;
  static const muted = AdminTokens.muted;
  static const sub = AdminTokens.sub;

  static const chipSel = AdminTokens.oliveSoft;
  static const chipSelText = AdminTokens.oliveSoftText;

  static const success = AdminTokens.success;
  static const successSoft = AdminTokens.successSoft;
  static const warning = AdminTokens.warning;
  static const warningSoft = AdminTokens.warningSoft;
  static const error = AdminTokens.error;
  static const errorSoft = AdminTokens.errorSoft;

  static const radius = AdminTokens.radius;
  static const wide = 900.0;
}

bool clReduceMotion(BuildContext c) => MediaQuery.disableAnimationsOf(c);

Duration clDuration(BuildContext c, [int ms = 220]) =>
    clReduceMotion(c) ? Duration.zero : Duration(milliseconds: ms);

IconData classIcon(String? name) {
  final n = (name ?? '').toLowerCase();
  if (n.contains('yoga')) return Icons.self_improvement;
  if (n.contains('zumba') || n.contains('dance')) return Icons.music_note;
  if (n.contains('box')) return Icons.sports_mma;
  if (n.contains('hiit')) return Icons.bolt;
  if (n.contains('spin') || n.contains('cycl')) return Icons.directions_bike;
  if (n.contains('cardio') || n.contains('run')) return Icons.directions_run;
  if (n.contains('pilates')) return Icons.accessibility_new;
  if (n.contains('cross') || n.contains('strength')) return Icons.fitness_center;
  return Icons.event_available;
}

({Color fg, Color bg}) classStatusColors(String? status) => switch (status) {
  'Inactive' => (fg: CL.error, bg: CL.errorSoft),
  'Paused' => (fg: CL.warning, bg: CL.warningSoft),
  _ => (fg: CL.success, bg: CL.successSoft),
};

class ClCard extends StatelessWidget {
  const ClCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: CL.card,
      elevation: 0.6,
      shadowColor: AdminTokens.olive.withValues(alpha: 0.25),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(CL.radius),
        side: const BorderSide(color: CL.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

class ClPill extends StatelessWidget {
  const ClPill(this.label, {super.key, required this.fg, required this.bg});
  final String label;
  final Color fg, bg;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(color: fg, fontSize: 11.5, fontWeight: FontWeight.w700),
    ),
  );
}

class ClStatusPill extends StatelessWidget {
  const ClStatusPill(this.status, {super.key});
  final String? status;

  @override
  Widget build(BuildContext context) {
    final c = classStatusColors(status);
    return ClPill(status ?? 'Active', fg: c.fg, bg: c.bg);
  }
}

class ClIconCircle extends StatelessWidget {
  const ClIconCircle(
    this.icon, {
    super.key,
    this.size = 44,
    this.color = CL.teal,
    this.bg = CL.tealSoft,
  });
  final IconData icon;
  final double size;
  final Color color, bg;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
    child: Icon(icon, color: color, size: size * 0.5),
  );
}

class ClPrimaryButton extends StatelessWidget {
  const ClPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.busy = false,
    this.expand = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool busy, expand;

  @override
  Widget build(BuildContext context) {
    final child = busy
        ? const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Colors.white,
            ),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[Icon(icon, size: 18), const SizedBox(width: 6)],
              Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
            ],
          );
    final b = FilledButton(
      onPressed: busy ? null : onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: CL.teal,
        foregroundColor: Colors.white,
        disabledBackgroundColor: CL.teal.withValues(alpha: 0.4),
        disabledForegroundColor: Colors.white,
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
      ),
      child: child,
    );
    return expand ? SizedBox(width: double.infinity, child: b) : b;
  }
}

class ClOutlineButton extends StatelessWidget {
  const ClOutlineButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.color = CL.text,
  });
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Color color;

  @override
  Widget build(BuildContext context) => OutlinedButton(
    onPressed: onPressed,
    style: OutlinedButton.styleFrom(
      foregroundColor: color,
      side: const BorderSide(color: CL.border),
      minimumSize: const Size(0, 44),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[Icon(icon, size: 17), const SizedBox(width: 6)],
        Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
      ],
    ),
  );
}

/// "Manage Classes" intro card.
class ClIntroCard extends StatelessWidget {
  const ClIntroCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.action,
  });
  final IconData icon;
  final String title, subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: CL.text)),
        const SizedBox(height: 3),
        Text(subtitle, style: const TextStyle(fontSize: 12.5, color: CL.sub, height: 1.35)),
      ],
    );
    return ClCard(
      child: LayoutBuilder(
        builder: (context, c) {
          final stack = action != null && c.maxWidth < 600;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ClIconCircle(icon),
                  const SizedBox(width: 12),
                  Expanded(child: text),
                  if (action != null && !stack) ...[const SizedBox(width: 10), action!],
                ],
              ),
              if (stack) ...[const SizedBox(height: 12), SizedBox(width: double.infinity, child: action)],
            ],
          );
        },
      ),
    );
  }
}

class ClEmptyState extends StatelessWidget {
  const ClEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });
  final IconData icon;
  final String title, message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClIconCircle(icon, size: 72),
          const SizedBox(height: 16),
          Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: CL.text)),
          const SizedBox(height: 6),
          Text(message, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: CL.sub, height: 1.4)),
          if (action != null) ...[const SizedBox(height: 18), action!],
        ],
      ),
    ),
  );
}

class ClErrorState extends StatelessWidget {
  const ClErrorState({super.key, required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => ClEmptyState(
    icon: Icons.cloud_off_outlined,
    title: 'Could not load data',
    message: message,
    action: ClOutlineButton(label: 'Retry', icon: Icons.refresh, onPressed: onRetry, color: CL.teal),
  );
}

class ClSectionTitle extends StatelessWidget {
  const ClSectionTitle(this.title, {super.key, this.subtitle, this.trailing});
  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: CL.text)),
            if (subtitle != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(subtitle!, style: const TextStyle(fontSize: 12.5, color: CL.sub)),
              ),
          ],
        ),
      ),
      if (trailing != null) ...[
        const SizedBox(width: 8),
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.5),
          child: trailing!,
        ),
      ],
    ],
  );
}

InputDecoration clInput({
  String? hint,
  IconData? icon,
  String? error,
  Widget? suffix,
}) => adminInput(hint: hint, icon: icon, error: error, suffix: suffix);

class ClFieldLabel extends StatelessWidget {
  const ClFieldLabel(this.text, {super.key, this.required = false});
  final String text;
  final bool required;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text.rich(
      TextSpan(
        text: text,
        children: [if (required) const TextSpan(text: ' *', style: TextStyle(color: CL.error))],
      ),
      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: CL.text),
    ),
  );
}

class ClSearchField extends StatelessWidget {
  const ClSearchField({super.key, required this.controller, required this.hint, required this.onChanged});
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    onChanged: onChanged,
    style: const TextStyle(fontSize: 13.5, color: CL.text),
    decoration: clInput(
      hint: hint,
      icon: Icons.search,
      suffix: controller.text.isEmpty
          ? null
          : IconButton(
              tooltip: 'Clear search',
              icon: const Icon(Icons.close, size: 18, color: CL.muted),
              onPressed: () {
                controller.clear();
                onChanged('');
              },
            ),
    ),
  );
}

/// Day chip — selected uses pale green with dark green text.
class ClDayChip extends StatelessWidget {
  const ClDayChip(this.label, {super.key, this.selected = true, this.onTap, this.dense = false});
  final String label;
  final bool selected, dense;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: selected ? CL.chipSel : Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: BorderSide(color: selected ? CL.chipSel : CL.border),
    ),
    child: InkWell(
      onTap: onTap,
      customBorder: const StadiumBorder(),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: dense ? 9 : 14, vertical: dense ? 3 : 8),
        child: Text(
          label,
          style: TextStyle(
            fontSize: dense ? 11.5 : 13,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? CL.chipSelText : CL.sub,
          ),
        ),
      ),
    ),
  );
}

void showClSnack(BuildContext context, String message, {bool error = false}) {
  final m = ScaffoldMessenger.maybeOf(context);
  if (m == null) return;
  m
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: error ? CL.error : CL.text,
        content: Row(
          children: [
            Icon(error ? Icons.error_outline : Icons.check_circle_outline, color: Colors.white, size: 20),
            const SizedBox(width: 10),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    );
}

Future<bool> confirmCl(
  BuildContext context, {
  required String title,
  required String message,
  String confirm = 'Confirm',
  bool destructive = false,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: CL.text)),
      content: Text(message, style: const TextStyle(color: CL.sub, height: 1.4)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel', style: TextStyle(color: CL.sub))),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: destructive ? CL.error : CL.teal),
          onPressed: () => Navigator.pop(c, true),
          child: Text(confirm),
        ),
      ],
    ),
  );
  return ok ?? false;
}

String initialsOf(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first[0].toUpperCase();
  return (parts.first[0] + parts.last[0]).toUpperCase();
}

class ClAvatar extends StatelessWidget {
  const ClAvatar(this.name, {super.key, this.size = 36});
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: const BoxDecoration(color: CL.chipSel, shape: BoxShape.circle),
    child: Text(initialsOf(name), style: TextStyle(color: CL.chipSelText, fontWeight: FontWeight.w800, fontSize: size * 0.36)),
  );
}
