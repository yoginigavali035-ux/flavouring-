import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:nutraite/core/extensions/string_extension.dart';
import 'package:nutraite/core/providers/auth_provider.dart';

/// BottomIndex reference for Receptionist:
///   0 = Members
///   1 = Renewals
///   2 = Dashboard (center logo)
///   3 = Enquiries
///   4 = Follow-Ups
class ReceptionistBottomNav extends StatelessWidget {
  final int activeIndex;
  final ValueChanged<int> onTap;

  const ReceptionistBottomNav({
    Key? key,
    required this.activeIndex,
    required this.onTap,
  }) : super(key: key);

  static const _teal   = Color(BrandHex.staff);
  static const double _fabSize   = 64;
  static const double _barHeight = 70;

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    return SizedBox(
      height: _barHeight + MediaQuery.of(context).padding.bottom,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // ── Bar with notch ─────────────────────────────────────────────
          Positioned.fill(
            child: CustomPaint(
              painter: _NotchedBarPainter(),
            ),
          ),

          // ── 4 nav items (2 left | gap | 2 right) ──────────────────────
          Positioned(
            left: 0, right: 0,
            bottom: MediaQuery.of(context).padding.bottom,
            height: _barHeight,
            child: Row(
              children: [
                // LEFT 1 – Members
                Expanded(child: _BarItem(
                  icon: Icons.groups_rounded,
                  label: 'Members'.t,
                  active: activeIndex == 0,
                  onTap: () => onTap(0),
                )),
                // LEFT 2 – Renewals
                Expanded(child: _BarItem(
                  icon: Icons.autorenew_rounded,
                  label: 'Renewals',
                  active: activeIndex == 1,
                  onTap: () => onTap(1),
                )),
                // CENTER GAP
                const SizedBox(width: _fabSize + 16),
                // RIGHT 1 – Enquiries
                Expanded(child: _BarItem(
                  icon: Icons.question_answer_rounded,
                  label: 'Enquiries',
                  active: activeIndex == 3,
                  onTap: () => onTap(3),
                )),
                // RIGHT 2 – Follow-Ups
                Expanded(child: _BarItem(
                  icon: Icons.today_rounded,
                  label: 'Follow-Ups',
                  active: activeIndex == 4,
                  onTap: () => onTap(4),
                )),
              ],
            ),
          ),

          // ── Center FAB with custom gym icon ────────────────────────────
          Positioned(
            top: -(_fabSize * 0.42),
            left: 0, right: 0,
            child: Center(
              child: _CenterFab(onTap: () => onTap(2)),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  Glowing floating center FAB  (pure icon, no image asset)
// ─────────────────────────────────────────────────────────────────────────────
class _CenterFab extends StatefulWidget {
  final VoidCallback onTap;
  const _CenterFab({required this.onTap});

  @override
  State<_CenterFab> createState() => _CenterFabState();
}

class _CenterFabState extends State<_CenterFab>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 140));
    _scale = Tween(begin: 1.0, end: 0.90).animate(
        CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => _ctrl.forward(),
      onTapUp: (_) {
        _ctrl.reverse();
        widget.onTap();
      },
      onTapCancel: () => _ctrl.reverse(),
      child: ScaleTransition(
        scale: _scale,
        child: Container(
          width: 64, height: 64,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                  color: const Color(BrandHex.staff).withOpacity(0.55),
                  blurRadius: 22, spreadRadius: 1,
                  offset: const Offset(0, 6)),
              BoxShadow(
                  color: const Color(BrandHex.staff).withOpacity(0.20),
                  blurRadius: 40, spreadRadius: 8,
                  offset: const Offset(0, 2)),
            ],
            border: Border.all(color: const Color(BrandHex.staff), width: 3),
          ),
          child: ClipOval(
            child: Container(
              color: Colors.white,
              padding: const EdgeInsets.all(8),
              child: Image.asset(Brand.logoAsset, fit: BoxFit.contain),
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  Single nav item with animated pill indicator
// ─────────────────────────────────────────────────────────────────────────────
class _BarItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _BarItem({
    required this.icon, required this.label,
    required this.active, required this.onTap,
  });

  static const _teal  = Color(BrandHex.staff);
  static const _muted = Color(0xFFa0aec0);

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      splashColor: _teal.withOpacity(0.08),
      highlightColor: Colors.transparent,
      borderRadius: BorderRadius.circular(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // Icon inside animated pill
          AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            padding: EdgeInsets.symmetric(
                horizontal: active ? 16 : 10, vertical: 6),
            decoration: BoxDecoration(
              color: active
                  ? _teal.withOpacity(0.12)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Icon(icon,
                size: 22,
                color: active ? _teal : _muted),
          ),
          const SizedBox(height: 3),
          AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 200),
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              color: active ? _teal : _muted,
              letterSpacing: active ? 0.4 : 0.2,
            ),
            child: Text(label),
          ),
          const SizedBox(height: 4),
          // Active dot
          AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            width: active ? 18 : 0,
            height: active ? 3 : 0,
            decoration: BoxDecoration(
              color: _teal,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  CustomPainter – white card with a smooth circular notch in the center top
// ─────────────────────────────────────────────────────────────────────────────
class _NotchedBarPainter extends CustomPainter {
  static const double notchR   = 38;   // radius of the notch arc
  static const double cornerR  = 28;   // top-left / top-right corner radius
  static const double notchGap = 10;   // gap between bar and FAB circle

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;

    final shadowPaint = Paint()
      ..color = Colors.black.withOpacity(0.07)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);

    final cx = size.width / 2;
    const cy = 0.0;

    final path = Path();

    // Start top-left corner
    path.moveTo(cornerR, 0);

    // Line to where notch starts (left side of notch)
    final notchLeft  = cx - notchR - notchGap;
    final notchRight = cx + notchR + notchGap;

    path.lineTo(notchLeft, 0);

    // Draw notch arc (going down then up) using a quadratic bezier approach
    // We'll use arcTo for a perfect circular notch
    path.arcToPoint(
      Offset(notchRight, 0),
      radius: const Radius.circular(notchR + notchGap),
      clockwise: false,
    );

    // Line to top-right, then corner
    path.lineTo(size.width - cornerR, 0);
    path.quadraticBezierTo(size.width, 0, size.width, cornerR);

    // Right side down
    path.lineTo(size.width, size.height);

    // Bottom
    path.lineTo(0, size.height);

    // Left side up
    path.lineTo(0, cornerR);
    path.quadraticBezierTo(0, 0, cornerR, 0);

    path.close();

    // Draw shadow first
    canvas.drawPath(path, shadowPaint);
    // Draw white bar
    canvas.drawPath(path, paint);

    // Thin separator line at the notch top edges for polish
    final linePaint = Paint()
      ..color = const Color(0xFFe2e8f0)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawPath(path, linePaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
