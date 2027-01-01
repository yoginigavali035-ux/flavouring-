import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import 'admin_ui.dart';

// Shared admin interaction pieces: press feedback, entrance animation,
// sheet/modal panels and snackbars. All respect reduced motion.

/// Scales the child down slightly while pressed (off under reduced motion).
class AdminPressScale extends StatefulWidget {
  const AdminPressScale({super.key, required this.child});
  final Widget child;

  @override
  State<AdminPressScale> createState() => _AdminPressScaleState();
}

class _AdminPressScaleState extends State<AdminPressScale> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    if (adminReduceMotion(context)) return widget.child;
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _down ? 0.96 : 1,
        duration: const Duration(milliseconds: 110),
        child: widget.child,
      ),
    );
  }
}

/// Fade + small rise on first build, staggered by [index] (capped).
class AdminEntrance extends StatelessWidget {
  const AdminEntrance({super.key, required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (adminReduceMotion(context)) return child;
    final ms = 260 + (index.clamp(0, 6) * 45);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: ms),
      curve: Curves.easeOutCubic,
      builder: (_, t, c) => Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, (1 - t) * 14), child: c),
      ),
      child: child,
    );
  }
}

class AdminIconBox extends StatelessWidget {
  const AdminIconBox(this.icon, {super.key, this.size = 44, this.color = AdminTokens.olive, this.bg = AdminTokens.oliveSoft});
  final IconData icon;
  final double size;
  final Color color, bg;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(size * 0.28)),
    child: Icon(icon, color: color, size: size * 0.5),
  );
}

/// Mobile → bottom sheet, wide → centred modal over a blurred backdrop.
Future<T?> showAdminPanel<T>(
  BuildContext context, {
  required Widget Function(bool wide) builder,
  String label = 'Close',
  bool dismissible = true,
}) {
  final wide = MediaQuery.sizeOf(context).width >= 720;
  if (!wide) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      enableDrag: false,
      isDismissible: dismissible,
      backgroundColor: Colors.transparent,
      sheetAnimationStyle: adminReduceMotion(context) ? AnimationStyle.noAnimation : null,
      builder: (_) => builder(false),
    );
  }
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: dismissible,
    barrierLabel: label,
    barrierColor: Colors.black.withValues(alpha: 0.28),
    transitionDuration: adminDuration(context, 200),
    pageBuilder: (c, _, _) => BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
      child: Center(child: builder(true)),
    ),
    transitionBuilder: (c, a, _, child) {
      final t = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: t,
        child: ScaleTransition(scale: Tween(begin: 0.96, end: 1.0).animate(t), child: child),
      );
    },
  );
}

/// Rounded white surface used by sheets (top corners) and modals (all).
class AdminPanelSurface extends StatelessWidget {
  const AdminPanelSurface({super.key, required this.wide, required this.child, this.maxWidth = 600});
  final bool wide;
  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    return Material(
      color: Colors.white,
      elevation: wide ? 8 : 0,
      shadowColor: AdminTokens.olive.withValues(alpha: 0.2),
      borderRadius: wide
          ? BorderRadius.circular(18)
          : const BorderRadius.vertical(top: Radius.circular(22)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: wide ? maxWidth : double.infinity, maxHeight: h * (wide ? 0.88 : 0.92)),
        child: child,
      ),
    );
  }
}

/// Header row for sheets / modals: icon, title, close.
class AdminPanelHeader extends StatelessWidget {
  const AdminPanelHeader({
    super.key,
    required this.icon,
    required this.title,
    this.onClose,
    this.subtitle,
    this.handle = false,
  });
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onClose;

  /// Small grab bar above the header (bottom sheets).
  final bool handle;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(18, handle ? 8 : 16, 8, 12),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (handle)
          Container(
            width: 40,
            height: 4,
            margin: const EdgeInsets.only(bottom: 10, right: 10),
            decoration: BoxDecoration(color: AdminTokens.border, borderRadius: BorderRadius.circular(2)),
          ),
        _row(),
      ],
    ),
  );

  Widget _row() => Row(
      children: [
        AdminIconBox(icon, size: 38),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AdminTokens.text)),
              if (subtitle != null)
                Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: AdminTokens.sub)),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Close',
          onPressed: onClose,
          icon: const Icon(Icons.close_rounded, color: AdminTokens.sub),
        ),
      ],
  );
}

/// Themed delete confirmation. Resolves true only on explicit confirmation.
Future<bool> confirmAdminDelete(
  BuildContext context, {
  required String title,
  required String name,
  required String message,
  String keyPrefix = 'delete',
}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => Dialog(
      key: ValueKey('${keyPrefix}_dialog'),
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 24, 22, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const AdminIconBox(Icons.warning_amber_rounded, size: 56, color: AdminTokens.error, bg: AdminTokens.errorSoft),
              const SizedBox(height: 14),
              Text(title, textAlign: TextAlign.center, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AdminTokens.text)),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(color: AdminTokens.oliveSoft, borderRadius: BorderRadius.circular(20)),
                child: Text(name, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AdminTokens.olive)),
              ),
              const SizedBox(height: 10),
              Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: AdminTokens.sub, height: 1.4),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: ValueKey('${keyPrefix}_cancel'),
                      style: adminSecondaryButtonStyle(),
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      key: ValueKey('${keyPrefix}_confirm'),
                      style: adminPrimaryButtonStyle().copyWith(backgroundColor: const WidgetStatePropertyAll(AdminTokens.error)),
                      onPressed: () => Navigator.pop(ctx, true),
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      label: const Text('Delete'),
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
  return r ?? false;
}

void showAdminSnack(BuildContext context, String msg, {bool error = false}) {
  final m = ScaffoldMessenger.maybeOf(context);
  if (m == null) return;
  m.hideCurrentSnackBar();
  m.showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      backgroundColor: error ? AdminTokens.error : AdminTokens.olive,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      content: Row(
        children: [
          Icon(error ? Icons.error_outline_rounded : Icons.check_circle_rounded, color: Colors.white, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(msg)),
        ],
      ),
    ),
  );
}
