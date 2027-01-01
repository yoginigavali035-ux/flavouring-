import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../admin_about_us_screen.dart';
import '../admin_activity_log_screen.dart';
import '../admin_advertisement_screen.dart';
import '../admin_attendance_reports_screen.dart';
import '../admin_challenges_screen.dart';
import '../admin_classes_screen.dart';
import '../admin_comprehensive_reports_screen.dart';
import '../admin_consultation_list_screen.dart';
import '../admin_enquiries_screen.dart';
import '../admin_feedback_screen.dart';
import '../admin_marketing_screen.dart';
import '../admin_meal_plans_screen.dart';
import '../admin_members_screen.dart';
import '../admin_membership_plans_screen.dart';
import '../admin_monitoring_screen.dart';
import '../admin_organization_settings_screen.dart';
import '../admin_payments_screen.dart';
import '../admin_products_screen.dart';
import '../admin_recipe_maker_screen.dart';
import '../admin_renewal_requests_screen.dart';
import '../admin_sessions_screen.dart';
import '../admin_staff_management_screen.dart';
import '../admin_workout_plan_screen.dart';

/// Shared theme tokens for the Modules dashboard grid and All Modules screen.
class AdminModulesTheme {
  static const Color headerGreen = Color(BrandHex.primary);
  static const Color iconGreen = Color(0xFF157A3D);
  static const Color darkGreenText = Color(BrandHex.ink);
  static const Color mutedText = Color(0xFF64748B);
  static const Color warmBackground = Color(0xFFF7F7F1);
  static const Color cardLightGreen = Color(BrandHex.tintLeaf);
  static const Color cardBorderGreen = Color(BrandHex.tint8);
  static const Color searchBorderGreen = Color(BrandHex.tint6);
  static const Color searchIconGreen = Color(0xFF6AB344);
}

enum AdminModuleIconType {
  patients,
  trainers,
  enquiries,
  renewals,
  consultations,
  mealPlans,
  recipeMaker,
  workoutPlans,
  classes,
  liveSessions,
  appointments,
  calendar,
  advertisements,
  challenges,
  marketing,
  staffManagement,
  attendance,
  payments,
  reports,
  activityLog,
  monitoring,
  membershipPlans,
  products,
  aboutUs,
  settings,
  feedback,
}

class AdminModuleItem {
  final String title;
  final String category;
  final List<String> permissionKeys;
  final AdminModuleIconType iconType;
  final bool showOnDashboard;
  final Widget Function() destinationBuilder;

  const AdminModuleItem({
    required this.title,
    required this.category,
    required this.permissionKeys,
    required this.iconType,
    required this.destinationBuilder,
    this.showOnDashboard = false,
  });
}

/// Single catalog preserving every existing Nutricare admin module, route,
/// and permission key across both the Dashboard grid (top 9) and All Modules.
List<AdminModuleItem> buildAdminModuleCatalog() {
  return [
    AdminModuleItem(
      title: 'Patients',
      category: 'People',
      permissionKeys: const ['members'],
      iconType: AdminModuleIconType.patients,
      showOnDashboard: true,
      destinationBuilder: () => const AdminMembersScreen(),
    ),
    AdminModuleItem(
      title: 'Trainers',
      category: 'People',
      permissionKeys: const ['trainers', 'staff'],
      iconType: AdminModuleIconType.trainers,
      showOnDashboard: true,
      destinationBuilder: () => const AdminStaffManagementScreen(),
    ),
    AdminModuleItem(
      title: 'Enquiries',
      category: 'Admin',
      permissionKeys: const ['enquiries'],
      iconType: AdminModuleIconType.enquiries,
      showOnDashboard: true,
      destinationBuilder: () => const AdminEnquiriesScreen(),
    ),
    AdminModuleItem(
      title: 'Renewals',
      category: 'Admin',
      permissionKeys: const ['renewals', 'renewal'],
      iconType: AdminModuleIconType.renewals,
      showOnDashboard: true,
      destinationBuilder: () => const AdminRenewalRequestsScreen(),
    ),
    AdminModuleItem(
      title: 'Consultations',
      category: 'Care',
      permissionKeys: const ['consultations'],
      iconType: AdminModuleIconType.consultations,
      showOnDashboard: true,
      destinationBuilder: () => const AdminConsultationListScreen(),
    ),
    AdminModuleItem(
      title: 'Meal Plans',
      category: 'Care',
      permissionKeys: const ['meal_plans', 'meals'],
      iconType: AdminModuleIconType.mealPlans,
      showOnDashboard: true,
      destinationBuilder: () => const AdminMealPlansScreen(),
    ),
    AdminModuleItem(
      title: 'Recipe Maker',
      category: 'Care',
      permissionKeys: const ['recipes'],
      iconType: AdminModuleIconType.recipeMaker,
      destinationBuilder: () => const AdminRecipeMakerScreen(),
    ),
    AdminModuleItem(
      title: 'Workout Plans',
      category: 'Care',
      permissionKeys: const ['workouts'],
      iconType: AdminModuleIconType.workoutPlans,
      showOnDashboard: true,
      destinationBuilder: () => const AdminWorkoutPlanScreen(),
    ),
    AdminModuleItem(
      title: 'Classes',
      category: 'Care',
      permissionKeys: const ['classes'],
      iconType: AdminModuleIconType.classes,
      showOnDashboard: true,
      destinationBuilder: () => const AdminClassesScreen(),
    ),
    AdminModuleItem(
      title: 'Live Sessions',
      category: 'Care',
      permissionKeys: const ['sessions'],
      iconType: AdminModuleIconType.liveSessions,
      showOnDashboard: true,
      destinationBuilder: () => const AdminSessionsScreen(initialTab: 0),
    ),
    AdminModuleItem(
      title: 'Appointments',
      category: 'Care',
      permissionKeys: const ['appointments', 'sessions'],
      iconType: AdminModuleIconType.appointments,
      destinationBuilder: () => const AdminAppointmentsScreen(),
    ),
    AdminModuleItem(
      title: 'Calendar',
      category: 'Care',
      permissionKeys: const ['sessions', 'calendar'],
      iconType: AdminModuleIconType.calendar,
      destinationBuilder: () => const AdminSessionsScreen(initialTab: 2),
    ),
    AdminModuleItem(
      title: 'Advertisements',
      category: 'Admin',
      permissionKeys: const ['advertisements'],
      iconType: AdminModuleIconType.advertisements,
      destinationBuilder: () => const AdminAdvertisementScreen(),
    ),
    AdminModuleItem(
      title: 'Challenges',
      category: 'Admin',
      permissionKeys: const ['challenges'],
      iconType: AdminModuleIconType.challenges,
      destinationBuilder: () => const AdminChallengesScreen(),
    ),
    AdminModuleItem(
      title: 'Marketing',
      category: 'Admin',
      permissionKeys: const ['marketing'],
      iconType: AdminModuleIconType.marketing,
      destinationBuilder: () => const AdminMarketingScreen(),
    ),
    AdminModuleItem(
      title: 'Staff Management',
      category: 'People',
      permissionKeys: const ['trainers', 'staff'],
      iconType: AdminModuleIconType.staffManagement,
      destinationBuilder: () => const AdminStaffManagementScreen(),
    ),
    AdminModuleItem(
      title: 'Attendance',
      category: 'Admin',
      permissionKeys: const ['attendance'],
      iconType: AdminModuleIconType.attendance,
      destinationBuilder: () => const AdminAttendanceReportsScreen(),
    ),
    AdminModuleItem(
      title: 'Payments',
      category: 'Admin',
      permissionKeys: const ['payments'],
      iconType: AdminModuleIconType.payments,
      destinationBuilder: () => const AdminPaymentsScreen(),
    ),
    AdminModuleItem(
      title: 'Comprehensive Reports',
      category: 'Admin',
      permissionKeys: const ['reports'],
      iconType: AdminModuleIconType.reports,
      destinationBuilder: () => const AdminComprehensiveReportsScreen(),
    ),
    AdminModuleItem(
      title: 'Activity Log',
      category: 'Admin',
      permissionKeys: const ['activity'],
      iconType: AdminModuleIconType.activityLog,
      destinationBuilder: () => const AdminActivityLogScreen(),
    ),
    AdminModuleItem(
      title: 'Monitoring',
      category: 'Care',
      permissionKeys: const ['monitoring'],
      iconType: AdminModuleIconType.monitoring,
      destinationBuilder: () => const AdminMonitoringScreen(),
    ),
    AdminModuleItem(
      title: 'Membership Plans',
      category: 'Admin',
      permissionKeys: const ['memberships', 'membership_plans'],
      iconType: AdminModuleIconType.membershipPlans,
      destinationBuilder: () => const AdminMembershipPlansScreen(),
    ),
    AdminModuleItem(
      title: 'Products',
      category: 'Admin',
      permissionKeys: const ['products'],
      iconType: AdminModuleIconType.products,
      destinationBuilder: () => const AdminProductsScreen(),
    ),
    AdminModuleItem(
      title: 'About Us',
      category: 'Admin',
      permissionKeys: const ['about_us'],
      iconType: AdminModuleIconType.aboutUs,
      destinationBuilder: () => const AdminAboutUsScreen(),
    ),
    AdminModuleItem(
      title: 'Organization Settings',
      category: 'Admin',
      permissionKeys: const ['settings'],
      iconType: AdminModuleIconType.settings,
      destinationBuilder: () => const AdminOrganizationSettingsScreen(),
    ),
    AdminModuleItem(
      title: 'Feedback',
      category: 'Admin',
      permissionKeys: const ['feedback'],
      iconType: AdminModuleIconType.feedback,
      destinationBuilder: () => const AdminFeedbackScreen(),
    ),
  ];
}

/// Computes a responsive child aspect ratio so 3-column cards stay balanced at
/// default scale while expanding slightly when larger text is selected.
double adminModuleGridAspectRatio(BuildContext context) {
  final scale = MediaQuery.textScalerOf(context).scale(1.0);
  if (scale >= 1.25) return 0.78;
  if (scale >= 1.12) return 0.84;
  return 0.90;
}

/// Shared flat light-green module card used across the Dashboard and All Modules.
class AdminModuleCard extends StatelessWidget {
  final AdminModuleItem item;
  final VoidCallback onTap;

  const AdminModuleCard({super.key, required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AdminModulesTheme.cardLightGreen,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(
          color: AdminModulesTheme.cardBorderGreen,
          width: 1.1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        splashColor: AdminModulesTheme.headerGreen.withValues(alpha: 0.08),
        highlightColor: AdminModulesTheme.headerGreen.withValues(alpha: 0.04),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                width: 44,
                height: 44,
                child: Center(
                  child: AdminModuleFlatIcon(type: item.iconType, size: 38),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                item.title,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AdminModulesTheme.darkGreenText,
                  height: 1.15,
                  letterSpacing: -0.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Crisp, flat 2D vector icons with consistent stroke weight across modules.
class AdminModuleFlatIcon extends StatelessWidget {
  final AdminModuleIconType type;
  final double size;

  const AdminModuleFlatIcon({super.key, required this.type, this.size = 38});

  @override
  Widget build(BuildContext context) {
    const green = AdminModulesTheme.iconGreen;
    switch (type) {
      case AdminModuleIconType.patients:
        return PhosphorIcon(
          PhosphorIconsDuotone.users,
          color: green,
          size: size,
        );
      case AdminModuleIconType.trainers:
      case AdminModuleIconType.workoutPlans:
        return PhosphorIcon(
          PhosphorIconsFill.barbell,
          color: green,
          size: size,
        );
      case AdminModuleIconType.enquiries:
        return PhosphorIcon(
          PhosphorIconsDuotone.chatsCircle,
          color: green,
          size: size,
        );
      case AdminModuleIconType.renewals:
        return CustomPaint(
          size: Size.square(size),
          painter: const _RenewalsFlatPainter(),
        );
      case AdminModuleIconType.consultations:
        return PhosphorIcon(
          PhosphorIconsRegular.stethoscope,
          color: green,
          size: size,
        );
      case AdminModuleIconType.mealPlans:
        return CustomPaint(
          size: Size.square(size),
          painter: const _MealPlansFlatPainter(),
        );
      case AdminModuleIconType.recipeMaker:
        return CustomPaint(
          size: Size.square(size),
          painter: const _RecipePotFlatPainter(),
        );
      case AdminModuleIconType.classes:
        return PhosphorIcon(
          PhosphorIconsDuotone.chalkboardTeacher,
          color: green,
          size: size,
        );
      case AdminModuleIconType.liveSessions:
        return PhosphorIcon(
          PhosphorIconsRegular.videoCamera,
          color: const Color(0xFFE11D74),
          size: size,
        );
      case AdminModuleIconType.appointments:
        return PhosphorIcon(
          PhosphorIconsRegular.calendarCheck,
          color: green,
          size: size,
        );
      case AdminModuleIconType.calendar:
        return PhosphorIcon(
          PhosphorIconsDuotone.calendarDots,
          color: green,
          size: size,
        );
      case AdminModuleIconType.advertisements:
        return PhosphorIcon(
          PhosphorIconsRegular.megaphone,
          color: const Color(0xFFEA580C),
          size: size,
        );
      case AdminModuleIconType.challenges:
        return PhosphorIcon(
          PhosphorIconsDuotone.trophy,
          color: const Color(0xFFD97706),
          size: size,
        );
      case AdminModuleIconType.marketing:
        return CustomPaint(
          size: Size.square(size),
          painter: const _MarketingGrowthFlatPainter(),
        );
      case AdminModuleIconType.staffManagement:
        return PhosphorIcon(
          PhosphorIconsRegular.identificationBadge,
          color: const Color(BrandHex.staff),
          size: size,
        );
      case AdminModuleIconType.attendance:
        return PhosphorIcon(
          PhosphorIconsRegular.userCheck,
          color: green,
          size: size,
        );
      case AdminModuleIconType.payments:
        return PhosphorIcon(
          PhosphorIconsRegular.wallet,
          color: const Color(BrandHex.staff),
          size: size,
        );
      case AdminModuleIconType.reports:
        return PhosphorIcon(
          PhosphorIconsRegular.chartBar,
          color: green,
          size: size,
        );
      case AdminModuleIconType.activityLog:
        return PhosphorIcon(
          PhosphorIconsRegular.footprints,
          color: const Color(0xFF7C3AED),
          size: size,
        );
      case AdminModuleIconType.monitoring:
        return PhosphorIcon(
          PhosphorIconsRegular.heartbeat,
          color: const Color(0xFF059669),
          size: size,
        );
      case AdminModuleIconType.membershipPlans:
        return PhosphorIcon(
          PhosphorIconsRegular.creditCard,
          color: const Color(0xFFEA580C),
          size: size,
        );
      case AdminModuleIconType.products:
        return PhosphorIcon(
          PhosphorIconsRegular.package,
          color: const Color(BrandHex.staff),
          size: size,
        );
      case AdminModuleIconType.aboutUs:
        return PhosphorIcon(
          PhosphorIconsRegular.info,
          color: green,
          size: size,
        );
      case AdminModuleIconType.settings:
        return PhosphorIcon(
          PhosphorIconsRegular.gearSix,
          color: const Color(0xFF475569),
          size: size,
        );
      case AdminModuleIconType.feedback:
        return PhosphorIcon(
          PhosphorIconsRegular.chatTeardropText,
          color: const Color(0xFFD946EF),
          size: size,
        );
    }
  }
}

class _RenewalsFlatPainter extends CustomPainter {
  const _RenewalsFlatPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final strokeWidth = s * 0.085;
    final rect = Rect.fromLTWH(s * 0.16, s * 0.16, s * 0.68, s * 0.68);

    final greenPaint = Paint()
      ..color = AdminModulesTheme.iconGreen
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    final orangePaint = Paint()
      ..color = const Color(0xFFF57C00)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    // Top-left green arc
    canvas.drawArc(rect, -2.55, 2.25, false, greenPaint);
    // Arrow head on right of green arc
    final gFill = Paint()..color = AdminModulesTheme.iconGreen;
    final gArrow = Path()
      ..moveTo(s * 0.86, s * 0.44)
      ..lineTo(s * 0.72, s * 0.40)
      ..lineTo(s * 0.80, s * 0.28)
      ..close();
    canvas.drawPath(gArrow, gFill);

    // Bottom-right orange arc
    canvas.drawArc(rect, 0.58, 2.25, false, orangePaint);
    // Arrow head on left of orange arc
    final oFill = Paint()..color = const Color(0xFFF57C00);
    final oArrow = Path()
      ..moveTo(s * 0.14, s * 0.56)
      ..lineTo(s * 0.28, s * 0.60)
      ..lineTo(s * 0.20, s * 0.72)
      ..close();
    canvas.drawPath(oArrow, oFill);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _MealPlansFlatPainter extends CustomPainter {
  const _MealPlansFlatPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final strokeWidth = s * 0.075;

    final leafStroke = Paint()
      ..color = AdminModulesTheme.iconGreen
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth * 0.9
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final leafFill = Paint()
      ..color = const Color(0xFF4CAF50).withValues(alpha: 0.35);

    // Left leaf
    final leftLeaf = Path()
      ..moveTo(s * 0.48, s * 0.48)
      ..quadraticBezierTo(s * 0.24, s * 0.36, s * 0.28, s * 0.18)
      ..quadraticBezierTo(s * 0.46, s * 0.20, s * 0.48, s * 0.48);
    canvas.drawPath(leftLeaf, leafFill);
    canvas.drawPath(leftLeaf, leafStroke);

    // Right leaf
    final rightLeaf = Path()
      ..moveTo(s * 0.50, s * 0.48)
      ..quadraticBezierTo(s * 0.52, s * 0.22, s * 0.74, s * 0.16)
      ..quadraticBezierTo(s * 0.78, s * 0.36, s * 0.50, s * 0.48);
    canvas.drawPath(rightLeaf, leafFill);
    canvas.drawPath(rightLeaf, leafStroke);

    // Orange bowl rim + semi-circle body
    final bowlStroke = Paint()
      ..color = const Color(0xFFF57C00)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final bowlFill = Paint()
      ..color = const Color(0xFFFFB74D).withValues(alpha: 0.28);

    final bowl = Path()
      ..moveTo(s * 0.18, s * 0.50)
      ..lineTo(s * 0.82, s * 0.50)
      ..arcToPoint(
        Offset(s * 0.18, s * 0.50),
        radius: Radius.circular(s * 0.33),
        clockwise: true,
      )
      ..close();
    canvas.drawPath(bowl, bowlFill);
    canvas.drawPath(bowl, bowlStroke);

    // Bowl base line
    canvas.drawLine(
      Offset(s * 0.38, s * 0.86),
      Offset(s * 0.62, s * 0.86),
      bowlStroke,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _RecipePotFlatPainter extends CustomPainter {
  const _RecipePotFlatPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final strokeWidth = s * 0.075;
    final stroke = Paint()
      ..color = const Color(0xFFF57C00)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()
      ..color = const Color(0xFFFFB74D).withValues(alpha: 0.28);

    // Steam lines
    for (final x in [0.36, 0.50, 0.64]) {
      canvas.drawLine(Offset(s * x, s * 0.16), Offset(s * x, s * 0.26), stroke);
    }

    // Pot lid & rim
    canvas.drawLine(
      Offset(s * 0.16, s * 0.38),
      Offset(s * 0.84, s * 0.38),
      stroke,
    );
    // Side handles
    canvas.drawLine(
      Offset(s * 0.14, s * 0.48),
      Offset(s * 0.24, s * 0.48),
      stroke,
    );
    canvas.drawLine(
      Offset(s * 0.76, s * 0.48),
      Offset(s * 0.86, s * 0.48),
      stroke,
    );

    // Pot body
    final potRect = RRect.fromRectAndCorners(
      Rect.fromLTWH(s * 0.24, s * 0.38, s * 0.52, s * 0.42),
      bottomLeft: Radius.circular(s * 0.10),
      bottomRight: Radius.circular(s * 0.10),
    );
    canvas.drawRRect(potRect, fill);
    canvas.drawRRect(potRect, stroke);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _MarketingGrowthFlatPainter extends CustomPainter {
  const _MarketingGrowthFlatPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final barPaint = Paint()..color = const Color(0xFF7C3AED);
    final barHeights = [0.24, 0.36, 0.50];
    final barXs = [0.22, 0.43, 0.64];
    for (var i = 0; i < 3; i++) {
      final h = s * barHeights[i];
      final r = RRect.fromRectAndRadius(
        Rect.fromLTWH(s * barXs[i], s * 0.82 - h, s * 0.14, h),
        Radius.circular(s * 0.04),
      );
      canvas.drawRRect(r, barPaint);
    }

    final arrowStroke = Paint()
      ..color = const Color(0xFF5B21B6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.075
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path()
      ..moveTo(s * 0.20, s * 0.48)
      ..lineTo(s * 0.76, s * 0.20);
    canvas.drawPath(path, arrowStroke);

    final head = Path()
      ..moveTo(s * 0.60, s * 0.18)
      ..lineTo(s * 0.78, s * 0.19)
      ..lineTo(s * 0.73, s * 0.36);
    canvas.drawPath(head, arrowStroke);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Complete scrollable All Modules page opened from Dashboard's View All Modules button.
class AdminAllModulesScreen extends StatefulWidget {
  final bool Function(AdminModuleItem item)? canAccess;
  final void Function(AdminModuleItem item)? onSelectModule;

  const AdminAllModulesScreen({super.key, this.canAccess, this.onSelectModule});

  @override
  State<AdminAllModulesScreen> createState() => _AdminAllModulesScreenState();
}

class _AdminAllModulesScreenState extends State<AdminAllModulesScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  late final List<AdminModuleItem> _catalog = buildAdminModuleCatalog();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final filtered = _catalog.where((item) {
      if (widget.canAccess != null && !widget.canAccess!(item)) {
        return false;
      }
      if (q.isEmpty) return true;
      return item.title.toLowerCase().contains(q) ||
          item.category.toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      backgroundColor: AdminModulesTheme.warmBackground,
      appBar: AppBar(
        backgroundColor: AdminModulesTheme.headerGreen,
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        elevation: 0,
        title: const Text(
          'All Modules',
          style: TextStyle(
            color: Colors.white,
            fontSize: 18.5,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: AdminModulesTheme.searchBorderGreen,
                    width: 1.2,
                  ),
                ),
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (val) => setState(() => _query = val),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AdminModulesTheme.darkGreenText,
                    fontWeight: FontWeight.w600,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Search modules...',
                    hintStyle: TextStyle(
                      color: AdminModulesTheme.mutedText.withValues(
                        alpha: 0.75,
                      ),
                      fontSize: 13.5,
                    ),
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      color: AdminModulesTheme.searchIconGreen,
                      size: 21,
                    ),
                    suffixIcon: _query.isNotEmpty
                        ? IconButton(
                            icon: const Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: AdminModulesTheme.mutedText,
                            ),
                            onPressed: () {
                              setState(() {
                                _query = '';
                                _searchCtrl.clear();
                              });
                            },
                          )
                        : null,
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
            ),
            Expanded(
              child: filtered.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'No modules matched your search.',
                          style: TextStyle(
                            color: AdminModulesTheme.mutedText,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                      itemCount: filtered.length,
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        crossAxisSpacing: 10,
                        mainAxisSpacing: 12,
                        childAspectRatio: adminModuleGridAspectRatio(context),
                      ),
                      itemBuilder: (context, index) {
                        final item = filtered[index];
                        return AdminModuleCard(
                          item: item,
                          onTap: () {
                            if (widget.onSelectModule != null) {
                              widget.onSelectModule!(item);
                            } else {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => item.destinationBuilder(),
                                ),
                              );
                            }
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
