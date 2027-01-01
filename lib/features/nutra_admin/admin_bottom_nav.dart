import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:nutraite/core/extensions/string_extension.dart';
import 'package:nutraite/core/providers/auth_provider.dart';
import 'admin_dashboard.dart';
import 'admin_members_screen.dart';
import 'admin_attendance_reports_screen.dart';
import 'admin_activity_log_screen.dart';
import 'admin_payments_screen.dart';

/// BottomIndex reference:
///  -1 = Dashboard (logo/home)
///   0 = Members
///   1 = Attendance
///   2 = Activity
///   3 = Payments
class AdminBottomNav extends StatelessWidget {
  final int activeIndex;
  const AdminBottomNav({super.key, this.activeIndex = -1});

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
                  onTap: () => _go(context, 0),
                )),
                // LEFT 2 – Attendance
                Expanded(child: _BarItem(
                  icon: Icons.calendar_month_rounded,
                  label: 'Attendance'.t,
                  active: activeIndex == 1,
                  onTap: () => _go(context, 1),
                )),
                // CENTER GAP
                const SizedBox(width: _fabSize + 16),
                // RIGHT 1 – Activity Log
                Expanded(child: _BarItem(
                  icon: Icons.directions_run_rounded,
                  label: 'Activity',
                  active: activeIndex == 2,
                  onTap: () => _go(context, 2),
                )),
                // RIGHT 2 – Payments
                Expanded(child: _BarItem(
                  icon: Icons.account_balance_wallet_rounded,
                  label: 'Payments',
                  active: activeIndex == 3,
                  onTap: () => _go(context, 3),
                )),
              ],
            ),
          ),

          // ── Center FAB with custom gym icon ────────────────────────────
          Positioned(
            top: -(_fabSize * 0.42),
            left: 0, right: 0,
            child: Center(
              child: _CenterFab(onTap: () => _go(context, -1)),
            ),
          ),
        ],
      ),
    );
  }

  void _go(BuildContext context, int index) {
    if (index == activeIndex) return;
    switch (index) {
      case -1:
        Navigator.pushAndRemoveUntil(context,
            MaterialPageRoute(builder: (_) => const AdminDashboardScreen()),
            (_) => false);
        break;
      case 0:
        Navigator.push(context,
            MaterialPageRoute(builder: (_) => const AdminMembersScreen()));
        break;
      case 1:
        Navigator.push(context,
            MaterialPageRoute(builder: (_) => const AdminAttendanceReportsScreen()));
        break;
      case 2:
        Navigator.push(context,
            MaterialPageRoute(builder: (_) => const AdminActivityLogScreen()));
        break;
      case 3:
        Navigator.push(context,
            MaterialPageRoute(builder: (_) => const AdminPaymentsScreen()));
        break;
    }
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
            color: Colors.white,
            boxShadow: [
              BoxShadow(
                  color: const Color(BrandHex.primary).withValues(alpha: 0.25),
                  blurRadius: 18, spreadRadius: 1,
                  offset: const Offset(0, 4)),
              BoxShadow(
                  color: const Color(BrandHex.staff).withValues(alpha: 0.14),
                  blurRadius: 28, spreadRadius: 4,
                  offset: const Offset(0, 2)),
            ],
            border: Border.all(color: const Color(BrandHex.primary), width: 2.5),
          ),
          alignment: Alignment.center,
          child: _buildCircularClinicLogo(52),
        ),
      ),
    );
  }

  Widget _buildCircularClinicLogo(double size) {
    return SizedBox(
      width: size,
      height: size,
      child: Padding(
        padding: const EdgeInsets.all(5.0),
        child: Image.asset(
          Brand.logoAsset,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => const Icon(
            Icons.local_hospital_rounded,
            color: Color(0xFF2E6B15),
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
      splashColor: _teal.withValues(alpha: 0.08),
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
                  ? _teal.withValues(alpha: 0.12)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Icon(icon,
                size: 22,
                color: active ? _teal : _muted),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 200),
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                color: active ? _teal : _muted,
                letterSpacing: active ? 0.4 : 0.2,
              ),
              child: Text(label, maxLines: 1),
            ),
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
      ..color = Colors.black.withValues(alpha: 0.07)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);

    final cx = size.width / 2;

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
