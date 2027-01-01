import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:nutraite/core/extensions/string_extension.dart';
import 'package:nutraite/core/providers/auth_provider.dart';
import 'trainer_dashboard.dart';
import 'workouts/trainer_workout_tabs_screen.dart';
import 'meals/trainer_meal_tabs_screen.dart';
import 'sessions/trainer_sessions_screen.dart';
import 'attendance/trainer_class_attendance_screen.dart';

/// BottomIndex reference:
///  -1 = Dashboard (logo/home)
///   0 = Workout Plans
///   1 = Meal Plans
///   2 = My Sessions
///   3 = Class Attendance
class TrainerBottomNav extends StatelessWidget {
  final int activeIndex;
  const TrainerBottomNav({Key? key, this.activeIndex = -1}) : super(key: key);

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
          // Bar with notch
          Positioned.fill(
            child: CustomPaint(
              painter: _NotchedBarPainter(),
            ),
          ),

          // 4 nav items (2 left | gap | 2 right)
          Positioned(
            left: 0, right: 0,
            bottom: MediaQuery.of(context).padding.bottom,
            height: _barHeight,
            child: Row(
              children: [
                // LEFT 1 – Workout Plans
                Expanded(child: _BarItem(
                  icon: Icons.fitness_center_rounded,
                  label: 'Workouts',
                  active: activeIndex == 0,
                  onTap: () => _go(context, 0),
                )),
                // LEFT 2 – Meal Plans
                Expanded(child: _BarItem(
                  icon: Icons.restaurant_menu_rounded,
                  label: 'Meal Plans',
                  active: activeIndex == 1,
                  onTap: () => _go(context, 1),
                )),
                // CENTER GAP
                const SizedBox(width: _fabSize + 16),
                // RIGHT 1 – My Sessions
                Expanded(child: _BarItem(
                  icon: Icons.videocam_rounded,
                  label: 'Sessions',
                  active: activeIndex == 2,
                  onTap: () => _go(context, 2),
                )),
                // RIGHT 2 – Class Attendance
                Expanded(child: _BarItem(
                  icon: Icons.event_available_rounded,
                  label: 'Attendance'.t,
                  active: activeIndex == 3,
                  onTap: () => _go(context, 3),
                )),
              ],
            ),
          ),

          // Center FAB with trainer logo
          Positioned(
            top: -(_fabSize * 0.42),
            left: 0, right: 0,
            child: Center(
              child: _CenterFab(
                active: activeIndex == -1,
                onTap: () => _go(context, -1),
              ),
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
            MaterialPageRoute(builder: (_) => const TrainerDashboardScreen()),
            (_) => false);
        break;
      case 0:
        Navigator.push(context,
            MaterialPageRoute(builder: (_) => const TrainerWorkoutTabsScreen()));
        break;
      case 1:
        Navigator.push(context,
            MaterialPageRoute(builder: (_) => const TrainerMealTabsScreen()));
        break;
      case 2:
        Navigator.push(context,
            MaterialPageRoute(builder: (_) => const TrainerSessionsScreen()));
        break;
      case 3:
        Navigator.push(context,
            MaterialPageRoute(builder: (_) => const TrainerClassAttendanceScreen()));
        break;
    }
  }
}

// Center FAB with app logo and teal glow
class _CenterFab extends StatefulWidget {
  final bool active;
  final VoidCallback onTap;
  const _CenterFab({required this.active, required this.onTap});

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
                  color: const Color(BrandHex.staff).withOpacity(widget.active ? 0.65 : 0.40),
                  blurRadius: 22, spreadRadius: 1,
                  offset: const Offset(0, 6)),
              BoxShadow(
                  color: const Color(BrandHex.staff).withOpacity(widget.active ? 0.25 : 0.12),
                  blurRadius: 40, spreadRadius: 8,
                  offset: const Offset(0, 2)),
            ],
            border: Border.all(
              color: widget.active
                  ? const Color(BrandHex.staff)
                  : const Color(BrandHex.staff).withOpacity(0.6),
              width: 3,
            ),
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

// Single nav item with animated pill indicator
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
          AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            padding: EdgeInsets.symmetric(
                horizontal: active ? 14 : 10, vertical: 6),
            decoration: BoxDecoration(
              color: active ? _teal.withOpacity(0.12) : Colors.transparent,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Icon(icon, size: 22, color: active ? _teal : _muted),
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

// CustomPainter – white card with smooth circular notch in the center top
class _NotchedBarPainter extends CustomPainter {
  static const double notchR   = 38;
  static const double cornerR  = 28;
  static const double notchGap = 10;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;

    final shadowPaint = Paint()
      ..color = Colors.black.withOpacity(0.07)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);

    final cx = size.width / 2;

    final path = Path();
    path.moveTo(cornerR, 0);

    final notchLeft  = cx - notchR - notchGap;
    final notchRight = cx + notchR + notchGap;

    path.lineTo(notchLeft, 0);
    path.arcToPoint(
      Offset(notchRight, 0),
      radius: Radius.circular(notchR + notchGap),
      clockwise: false,
    );

    path.lineTo(size.width - cornerR, 0);
    path.quadraticBezierTo(size.width, 0, size.width, cornerR);
    path.lineTo(size.width, size.height);
    path.lineTo(0, size.height);
    path.lineTo(0, cornerR);
    path.quadraticBezierTo(0, 0, cornerR, 0);
    path.close();

    canvas.drawPath(path, shadowPaint);
    canvas.drawPath(path, paint);

    final linePaint = Paint()
      ..color = const Color(0xFFe2e8f0)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawPath(path, linePaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
