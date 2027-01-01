import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/extensions/string_extension.dart';
import '../../core/providers/auth_provider.dart';
import '../auth/nutra_login_screen.dart';
import 'admin_dashboard.dart';
import 'admin_enquiries_screen.dart';
import 'admin_members_screen.dart';
import 'admin_renewal_requests_screen.dart';
import 'admin_staff_management_screen.dart';
import 'admin_attendance_reports_screen.dart';
import 'admin_workout_plan_screen.dart';
import 'admin_meal_plans_screen.dart';
import 'admin_recipe_maker_screen.dart';
import 'admin_comprehensive_reports_screen.dart';
import 'admin_activity_log_screen.dart';
import 'admin_monitoring_screen.dart';
import 'admin_payments_screen.dart';
import 'admin_classes_screen.dart';
import 'admin_membership_plans_screen.dart';
import 'admin_products_screen.dart';
import 'admin_sessions_screen.dart';
import 'admin_advertisement_screen.dart';
import 'admin_challenges_screen.dart';
import 'admin_about_us_screen.dart';
import 'admin_organization_settings_screen.dart';
import 'admin_feedback_screen.dart';
import 'admin_marketing_screen.dart';
import '../../core/widgets/account_policy_links.dart';

class NutraAdminDrawer extends StatelessWidget {
  final String currentRoute;

  const NutraAdminDrawer({super.key, this.currentRoute = 'Dashboard'});

  // Clinic Theme Palette
  static const Color _forestGreen = Color(BrandHex.primary);
  static const Color _warmOffWhite = Color(0xFFF7F7F2);
  static const Color _headerAvatarBg = Color(BrandHex.tint10);
  static const Color _dividerColor = Color(BrandHex.tint10);
  static const Color _coralBg = Color(0xFFFCDCD5);
  static const Color _coralText = Color(0xFF991B1B);

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final user = auth.nutraUser;
    final rawName = (user?['name'] ?? user?['fullName'] ?? '').toString().trim();
    final name = rawName.isNotEmpty ? rawName : 'Admin User';
    final email = (user?['email'] ?? '').toString().trim();
    final initial = name.substring(0, 1).toUpperCase();

    final List<Map<String, dynamic>> allMenuItems = [
      {'title': 'Dashboard'.t, 'key': 'Dashboard', 'icon': Icons.grid_view_rounded, 'perm': 'dashboard'},
      {'title': 'Enquiries', 'key': 'Enquiries', 'icon': Icons.chat_bubble_outline_rounded, 'perm': 'enquiries'},
      {'title': 'Member Management'.t, 'key': 'Member Management', 'icon': Icons.group_outlined, 'perm': 'members'},
      {'title': 'Meal Plans', 'key': 'Meal Plans', 'icon': Icons.restaurant_menu_rounded, 'perm': 'meals'},
      {'title': 'Workout Plans', 'key': 'Workout Plans', 'icon': Icons.fitness_center_rounded, 'perm': 'workouts'},
      {'title': 'Recipe Maker', 'key': 'Recipe Maker', 'icon': Icons.blender_outlined, 'perm': 'recipes'},
      {'title': 'Renewal Requests', 'key': 'Renewal Requests', 'icon': Icons.autorenew_outlined, 'perm': 'renewal'},
      {'title': 'Staff Management', 'key': 'Staff Management', 'icon': Icons.badge_outlined, 'perm': 'staff'},
      {'title': 'Attendance Reports'.t, 'key': 'Attendance Reports', 'icon': Icons.calendar_month_outlined, 'perm': 'attendance'},
      {'title': 'Reports', 'key': 'Reports', 'icon': Icons.bar_chart_rounded, 'perm': 'reports'},
      {'title': 'Activity Log', 'key': 'Activity Log', 'icon': Icons.directions_run_rounded, 'perm': 'activity'},
      {'title': 'Monitoring', 'key': 'Monitoring', 'icon': Icons.monitor_heart_outlined, 'perm': 'monitoring'},
      {'title': 'Payments', 'key': 'Payments', 'icon': Icons.account_balance_wallet_outlined, 'perm': 'payments'},
      {'title': 'Classes', 'key': 'Classes', 'icon': Icons.calendar_today_outlined, 'perm': 'classes'},
      {'title': 'Membership Plans', 'key': 'Membership Plans', 'icon': Icons.card_membership_outlined, 'perm': 'membership_plans'},
      {'title': 'Products'.t, 'key': 'Products', 'icon': Icons.inventory_2_outlined, 'perm': 'products'},
      {'title': 'Sessions & Calendar', 'key': 'Sessions & Calendar', 'icon': Icons.event_note_outlined, 'perm': 'sessions'},
      {'title': 'Appointments', 'key': 'Appointments', 'icon': Icons.event_available_outlined, 'perm': 'appointments'},
      {'title': 'Advertisement Manager', 'key': 'Advertisement Manager', 'icon': Icons.campaign_outlined, 'perm': 'advertisements'},
      {'title': 'Challenges', 'key': 'Challenges', 'icon': Icons.emoji_events_outlined, 'perm': 'challenges'},
      {'title': 'About Us', 'key': 'About Us', 'icon': Icons.info_outline_rounded, 'perm': 'about_us'},
      {'title': 'Organization Settings'.t, 'key': 'Organization Settings', 'icon': Icons.settings_outlined, 'perm': 'settings'},
      {'title': 'Marketing & Promotions', 'key': 'Marketing & Promotions', 'icon': Icons.local_offer_outlined, 'perm': 'marketing'},
      {'title': 'Feedback & Complaints', 'key': 'Feedback & Complaints', 'icon': Icons.feedback_outlined, 'perm': 'feedback'},
    ];

    final role = (auth.currentRole ?? user?['role'] ?? '').toString().toLowerCase();
    final permissions = user?['permissions'];
    final menuItems = allMenuItems.where((item) {
      if (user == null || role.contains('admin')) return true;
      if (permissions is List) {
        if (permissions.contains('all') || permissions.contains('admin')) {
          return true;
        }
        return permissions.contains(item['perm']) ||
            permissions.contains(item['key']);
      }
      return true;
    }).toList();

    final screenWidth = MediaQuery.sizeOf(context).width;
    final drawerWidth = (screenWidth * 0.84).clamp(240.0, 380.0);

    return Drawer(
      width: drawerWidth,
      backgroundColor: _warmOffWhite,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeader(
            context: context,
            initial: initial,
            name: name,
            email: email,
          ),
          Expanded(
            child: Container(
              color: _warmOffWhite,
              child: Stack(
                children: [
                  Positioned(
                    right: -22,
                    bottom: -14,
                    child: IgnorePointer(
                      child: Opacity(
                        opacity: 0.07,
                        child: Image.asset(
                          Brand.logoAsset,
                          width: 210,
                          height: 210,
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) => Image.asset(
                            Brand.logoAsset,
                            width: 210,
                            height: 210,
                            fit: BoxFit.contain,
                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                          ),
                        ),
                      ),
                    ),
                  ),
                  ListView.separated(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                    itemCount: menuItems.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 4),
                    itemBuilder: (context, index) {
                      final item = menuItems[index];
                      final key = item['key'] as String;
                      final displayTitle = (item['title'] as String).t;
                      final isActive = currentRoute == key ||
                          currentRoute == item['title'] ||
                          currentRoute == displayTitle;

                      return _AdminNavItem(
                        title: displayTitle,
                        icon: item['icon'] as IconData,
                        isActive: isActive,
                        onTap: () {
                          Navigator.pop(context);
                          if (isActive) return;

                          final Widget screen = switch (key) {
                            'Dashboard' => const AdminDashboardScreen(),
                            'Enquiries' => const AdminEnquiriesScreen(),
                            'Member Management' => const AdminMembersScreen(),
                            'Renewal Requests' =>
                              const AdminRenewalRequestsScreen(),
                            'Staff Management' =>
                              const AdminStaffManagementScreen(),
                            'Attendance Reports' =>
                              const AdminAttendanceReportsScreen(),
                            'Workout Plans' => const AdminWorkoutPlanScreen(),
                            'Meal Plans' => const AdminMealPlansScreen(),
                            'Recipe Maker' => const AdminRecipeMakerScreen(),
                            'Reports' =>
                              const AdminComprehensiveReportsScreen(),
                            'Activity Log' => const AdminActivityLogScreen(),
                            'Monitoring' => const AdminMonitoringScreen(),
                            'Payments' => const AdminPaymentsScreen(),
                            'Classes' => const AdminClassesScreen(),
                            'Membership Plans' =>
                              const AdminMembershipPlansScreen(),
                            'Products' => const AdminProductsScreen(),
                            'Sessions & Calendar' =>
                              const AdminSessionsScreen(),
                            'Appointments' => const AdminAppointmentsScreen(),
                            'Advertisement Manager' =>
                              const AdminAdvertisementScreen(),
                            'Challenges' => const AdminChallengesScreen(),
                            'About Us' => const AdminAboutUsScreen(),
                            'Organization Settings' =>
                              const AdminOrganizationSettingsScreen(),
                            'Marketing & Promotions' =>
                              const AdminMarketingScreen(),
                            'Feedback & Complaints' =>
                              const AdminFeedbackScreen(),
                            _ => const AdminDashboardScreen(),
                          };

                          if (key == 'Dashboard') {
                            Navigator.popUntil(
                              context,
                              (route) => route.isFirst,
                            );
                          } else if (currentRoute == 'Dashboard') {
                            Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => screen),
                            );
                          } else {
                            Navigator.pushReplacement(
                              context,
                              MaterialPageRoute(builder: (_) => screen),
                            );
                          }
                        },
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
          _buildLogoutFooter(context),
        ],
      ),
    );
  }

  Widget _buildHeader({
    required BuildContext context,
    required String initial,
    required String name,
    required String email,
  }) {
    return Container(
      color: _forestGreen,
      child: SafeArea(
        bottom: false,
        minimum: const EdgeInsets.only(top: 12),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 6, 8, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const Expanded(
                    child: Text(
                      Brand.appName,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ),
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () => Navigator.of(context).pop(),
                      borderRadius: BorderRadius.circular(24),
                      child: Semantics(
                        button: true,
                        label: 'Close menu',
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            minWidth: 48,
                            minHeight: 48,
                          ),
                          child: const Center(
                            child: Icon(
                              Icons.close_rounded,
                              color: Colors.white,
                              size: 24,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 58,
                      height: 58,
                      decoration: const BoxDecoration(
                        color: _headerAvatarBg,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        initial,
                        style: const TextStyle(
                          color: _forestGreen,
                          fontWeight: FontWeight.w800,
                          fontSize: 24,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 18,
                              letterSpacing: -0.2,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (email.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              email,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.90),
                                fontSize: 13.5,
                                fontWeight: FontWeight.w400,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: _headerAvatarBg,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.manage_accounts_outlined,
                                color: _forestGreen,
                                size: 16,
                              ),
                              SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  'Clinic Admin',
                                  style: TextStyle(
                                    color: _forestGreen,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Image.asset(
                      Brand.logoAsset,
                      width: 32,
                      height: 32,
                      fit: BoxFit.contain,
                      color: Colors.white,
                      colorBlendMode: BlendMode.srcIn,
                      errorBuilder: (_, _, _) => Image.asset(
                        Brand.logoAsset,
                        width: 32,
                        height: 32,
                        fit: BoxFit.contain,
                        color: Colors.white,
                        colorBlendMode: BlendMode.srcIn,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLogoutFooter(BuildContext context) {
    return Container(
      color: _warmOffWhite,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            height: 1,
            margin: const EdgeInsets.symmetric(horizontal: 16),
            color: _dividerColor,
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: AccountPolicyLinks(),
          ),
          SafeArea(
            top: false,
            minimum: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () async {
                  CardPopEntrance.resetSession();
                  await Provider.of<AuthProvider>(
                    context,
                    listen: false,
                  ).logout();
                  if (!context.mounted) return;
                  Navigator.pushAndRemoveUntil(
                    context,
                    MaterialPageRoute(builder: (_) => const NutraLoginScreen()),
                    (route) => false,
                  );
                },
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 50),
                  padding: const EdgeInsets.symmetric(
                    vertical: 12,
                    horizontal: 16,
                  ),
                  decoration: BoxDecoration(
                    color: _coralBg,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.logout_rounded,
                        color: _coralText,
                        size: 22,
                      ),
                      SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          'Logout',
                          style: TextStyle(
                            color: _coralText,
                            fontWeight: FontWeight.w700,
                            fontSize: 17,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AdminNavItem extends StatelessWidget {
  final String title;
  final IconData icon;
  final bool isActive;
  final VoidCallback onTap;

  const _AdminNavItem({
    required this.title,
    required this.icon,
    required this.isActive,
    required this.onTap,
  });

  static const Color _forestGreen = Color(BrandHex.primary);
  static const Color _darkGreenText = Color(BrandHex.ink);
  static const Color _paleSage = Color(BrandHex.tint1);
  static const Color _selectedFill = Color(BrandHex.tintFresh);
  static const Color _selectedOutline = Color(0xFF1E7E34);
  static const Color _selectedDot = Color(0xFF16A34A);

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          constraints: const BoxConstraints(minHeight: 50),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: isActive ? _selectedFill : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isActive ? _selectedOutline : Colors.transparent,
              width: 1.4,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: isActive ? _forestGreen : _paleSage,
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: Icon(
                  icon,
                  size: 20,
                  color: isActive ? Colors.white : _forestGreen,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                    color: _darkGreenText,
                    height: 1.2,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
              if (isActive) ...[
                const SizedBox(width: 8),
                Container(
                  width: 8,
                  height: 8,
                  margin: const EdgeInsets.only(right: 6),
                  decoration: const BoxDecoration(
                    color: _selectedDot,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
