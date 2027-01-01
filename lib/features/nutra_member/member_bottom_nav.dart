import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import 'water_tracker_screen.dart';
import 'workouts/workout_plan_screen.dart';
import 'member_dashboard.dart';
import 'nutrition/nutrition_screen.dart';
import 'sessions/sessions_screen.dart';

/// BottomIndex reference:
///  -1 = Dashboard (logo/home)
///   0 = Hydration & Activity
///   1 = Workouts
///   2 = My Sessions
///   3 = Nutrition
class MemberBottomNav extends StatelessWidget {
  final int activeIndex;
  const MemberBottomNav({super.key, this.activeIndex = -1});

  static const Color _forestGreen = Color(BrandHex.primary);
  static const Color _muted = Color(0xFF5B6E64);
  static const double _barHeight = 68;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).padding.bottom;
    return SizedBox(
      height: _barHeight + bottomInset,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.bottomCenter,
        children: [
          // ── White Bar with smooth curved notch ────────────────────────────
          Positioned.fill(
            child: CustomPaint(
              painter: _NotchedBarPainter(),
            ),
          ),

          // ── 5 Nav slots (Hydration, Workouts, Home text gap, Sessions, Nutrition) ──
          Positioned(
            left: 0,
            right: 0,
            bottom: bottomInset,
            height: _barHeight,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 0: Hydration
                Expanded(
                  child: _BarItem(
                    icon: Icons.water_drop_outlined,
                    label: 'Hydration',
                    active: activeIndex == 0,
                    onTap: () => _go(context, 0),
                  ),
                ),
                // 1: Workouts
                Expanded(
                  child: _BarItem(
                    icon: Icons.fitness_center_rounded,
                    label: 'Workouts',
                    active: activeIndex == 1,
                    onTap: () => _go(context, 1),
                  ),
                ),
                // Center slot: label "Home" under the raised button
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _go(context, -1),
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: activeIndex == -1
                                ? _forestGreen.withValues(alpha: 0.10)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            'Home',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: activeIndex == -1
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: activeIndex == -1 ? _forestGreen : _muted,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                // 2: Sessions
                Expanded(
                  child: _BarItem(
                    icon: Icons.calendar_today_outlined,
                    label: 'Sessions',
                    active: activeIndex == 2,
                    onTap: () => _go(context, 2),
                  ),
                ),
                // 3: Nutrition
                Expanded(
                  child: _BarItem(
                    icon: Icons.restaurant_rounded,
                    label: 'Nutrition',
                    active: activeIndex == 3,
                    onTap: () => _go(context, 3),
                  ),
                ),
              ],
            ),
          ),

          // ── Raised Center Home Button with Clinic Logo ──────────────────
          Positioned(
            top: -24,
            child: _CenterHomeFab(
              active: activeIndex == -1,
              onTap: () => _go(context, -1),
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
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const MemberDashboardScreen()),
          (_) => false,
        );
        break;
      case 0:
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const WaterTrackerScreen()),
        );
        break;
      case 1:
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const WorkoutPlanScreen()),
        );
        break;
      case 2:
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const SessionsScreen()),
        );
        break;
      case 3:
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const NutritionScreen()),
        );
        break;
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  Raised Center Home FAB with Nutricare clinic logo
// ─────────────────────────────────────────────────────────────────────────────
class _CenterHomeFab extends StatefulWidget {
  final bool active;
  final VoidCallback onTap;
  const _CenterHomeFab({required this.active, required this.onTap});

  @override
  State<_CenterHomeFab> createState() => _CenterHomeFabState();
}

class _CenterHomeFabState extends State<_CenterHomeFab>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 140),
    );
    _scale = Tween(begin: 1.0, end: 0.92).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut),
    );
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
          width: 58,
          height: 58,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white,
            border: Border.all(
              color: const Color(BrandHex.primary),
              width: 2.0,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(BrandHex.primary).withValues(alpha: 0.18),
                blurRadius: 14,
                spreadRadius: 1,
                offset: const Offset(0, 4),
              ),
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.06),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          alignment: Alignment.center,
          padding: const EdgeInsets.all(7),
          child: Image.asset(
            Brand.logoAsset,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => Image.asset(
              Brand.logoAsset,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const Icon(
                Icons.local_hospital_rounded,
                color: Color(BrandHex.primary),
                size: 26,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  Single Bar Item
// ─────────────────────────────────────────────────────────────────────────────
class _BarItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _BarItem({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  static const Color _forestGreen = Color(BrandHex.primary);
  static const Color _muted = Color(0xFF5B6E64);

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      splashColor: _forestGreen.withValues(alpha: 0.08),
      highlightColor: Colors.transparent,
      borderRadius: BorderRadius.circular(20),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            icon,
            size: 23,
            color: active ? _forestGreen : _muted,
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: active ? FontWeight.w800 : FontWeight.w600,
              color: active ? _forestGreen : _muted,
              letterSpacing: 0.2,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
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
  static const double notchR = 35; // radius of notch arc
  static const double cornerR = 24; // top-left / top-right corner radius
  static const double notchGap = 6; // gap between bar and FAB circle

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;

    final shadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.06)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);

    final cx = size.width / 2;
    final path = Path();

    // Top-left corner
    path.moveTo(cornerR, 0);

    // Line to left side of notch
    final notchLeft = cx - notchR - notchGap;
    final notchRight = cx + notchR + notchGap;

    path.lineTo(notchLeft, 0);

    // Smooth circular notch arc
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

    // Draw shadow first, then white fill
    canvas.drawPath(path, shadowPaint);
    canvas.drawPath(path, paint);

    // Subtle hairline border
    final borderPaint = Paint()
      ..color = const Color(0xFFE2E8F0)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawPath(path, borderPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
