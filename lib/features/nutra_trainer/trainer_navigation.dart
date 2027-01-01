import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/providers/auth_provider.dart';
import '../auth/nutra_login_screen.dart';
import 'trainer_dashboard.dart';
import 'sessions/trainer_sessions_screen.dart';
import 'updates/trainer_updates_screen.dart';
import 'members/trainer_members_screen.dart';
import 'workouts/trainer_workout_tabs_screen.dart';
import 'meals/trainer_meal_tabs_screen.dart';
import 'renewal/trainer_renewal_requests_screen.dart';
import 'recipes/trainer_recipes_screen.dart';
import 'activity/trainer_activity_log_screen.dart';
import 'activity/trainer_monitoring_screen.dart';
import 'attendance/trainer_class_attendance_screen.dart';
import 'availability/trainer_availability_screen.dart';
import 'transformations/trainer_transformations_screen.dart';
import 'trainer_profile_screen.dart';
import 'trainer_organization_screen.dart';
import 'appointments/trainer_appointments_screen.dart';
import 'package:nutraite/core/extensions/string_extension.dart';
import '../../core/widgets/account_policy_links.dart';

class NutraTrainerDrawer extends StatelessWidget {
  final String currentRoute;

  const NutraTrainerDrawer({super.key, this.currentRoute = 'Dashboard'});

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    final auth = Provider.of<AuthProvider>(context);
    final user = auth.nutraUser;
    final name = user?['name'] ?? user?['fullName'] ?? user?['firstName'] ?? 'Coach';
    final email = user?['email'] ?? '';
    final phone = user?['phone'] ?? user?['mobile'] ?? '';
    final initial = name.isNotEmpty ? name[0].toUpperCase() : 'T';

    // Nav items derived from NutraTrainerNavigation.js
    final List<Map<String, dynamic>> menuItems = [
      {'title': 'Dashboard'.t,        'icon': Icons.grid_view_rounded,           'route': 'Dashboard'},
      {'title': 'My Members'.t,       'icon': Icons.group_rounded,               'route': 'Members'},
      {'title': 'Workout Plans',    'icon': Icons.fitness_center_rounded,      'route': 'WorkoutPlans'},
      {'title': 'Meal Plans',       'icon': Icons.restaurant_menu_rounded,     'route': 'MealPlans'},
      {'title': 'Recipe Maker',     'icon': Icons.blender_rounded,             'route': 'RecipeMaker'},
      {'title': 'Activity Log',     'icon': Icons.directions_run_rounded,      'route': 'ActivityLog'},
      {'title': 'Monitoring',       'icon': Icons.monitor_heart_rounded,       'route': 'Monitoring'},
      {'title': 'Class Attendance'.t, 'icon': Icons.event_available_rounded,     'route': 'ClassAttendance'},
      {'title': 'My Sessions',      'icon': Icons.videocam_rounded,            'route': 'Sessions'},
      {'title': 'Client Updates',   'icon': Icons.inbox_rounded,               'route': 'Updates'},
      {'title': 'Renewal Requests', 'icon': Icons.autorenew_rounded,           'route': 'RenewalRequests'},
      {'title': 'Availability',     'icon': Icons.access_time_rounded,         'route': 'Availability'},
      {'title': 'Transformations',  'icon': Icons.auto_awesome_rounded,        'route': 'Transformations'},
      {'title': 'Appointments',      'icon': Icons.event_note_rounded,          'route': 'Appointments'},
      {'title': 'My Profile',       'icon': Icons.person_rounded,              'route': 'Profile'},
      {'title': 'Organization'.t,     'icon': Icons.business_rounded,            'route': 'Organization'},
    ];

    return Drawer(
      backgroundColor: Colors.white,
      width: 280,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // --- Gradient Header ---
          Container(
            padding: const EdgeInsets.fromLTRB(20, 52, 20, 24),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(BrandHex.staff), Color(0xFF0f172a)],
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    // Glassy avatar
                    Container(
                      width: 52, height: 52,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.25),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white.withValues(alpha: 0.6), width: 2),
                      ),
                      child: Center(
                        child: Text(initial, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 22)),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(name,
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                          const SizedBox(height: 2),
                          if (email.isNotEmpty)
                            Text(email, style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 11), maxLines: 1, overflow: TextOverflow.ellipsis),
                          if (phone.isNotEmpty)
                            Text(phone, style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 11)),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                // Trainer badge
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.verified_user_rounded, color: Colors.white, size: 12),
                      SizedBox(width: 5),
                      Text('Nutra Trainer', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 0.5)),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // --- Navigation ---
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 12),
              itemCount: menuItems.length,
              itemBuilder: (context, index) {
                final item = menuItems[index];
                final isActive = currentRoute == item['route'];
                return _NavItem(
                  title: item['title'],
                  icon: item['icon'],
                  isActive: isActive,
                  onTap: () => _navigate(context, item['route'], item['title']),
                );
              },
            ),
          ),

          // --- Logout Footer ---
          Container(
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: Color(0xFFe2e8f0))),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const AccountPolicyLinks(),
                const SizedBox(height: 6),
                InkWell(
                  onTap: () async {
                    await Provider.of<AuthProvider>(context, listen: false).logout();
                    if (!context.mounted) return;
                    Navigator.pushAndRemoveUntil(
                      context,
                      MaterialPageRoute(builder: (_) => const NutraLoginScreen()),
                      (route) => false,
                    );
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFfff1f2),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFffe4e6)),
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.logout_rounded, color: Color(0xFFe11d48), size: 18),
                        SizedBox(width: 8),
                        Text('Logout', style: TextStyle(color: Color(0xFFe11d48), fontWeight: FontWeight.w600, fontSize: 14)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _navigate(BuildContext context, String route, String screenTitle) {
    Navigator.pop(context); // close drawer
    if (currentRoute == route) return;

    if (route == 'Dashboard') {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const TrainerDashboardScreen()),
        (r) => false,
      );
    } else if (route == 'Sessions') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const TrainerSessionsScreen()));
    } else if (route == 'Updates') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const TrainerUpdatesScreen()));
    } else if (route == 'RenewalRequests') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const TrainerRenewalRequestsScreen()));
    } else if (route == 'Members') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const TrainerMembersScreen()));
    } else if (route == 'WorkoutPlans') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const TrainerWorkoutTabsScreen()));
    } else if (route == 'MealPlans') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const TrainerMealTabsScreen()));
    } else if (route == 'RecipeMaker') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const TrainerRecipesScreen()));
    } else if (route == 'ActivityLog') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const TrainerActivityLogScreen()));
    } else if (route == 'Monitoring') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const TrainerMonitoringScreen()));
    } else if (route == 'ClassAttendance') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const TrainerClassAttendanceScreen()));
    } else if (route == 'Availability') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const TrainerAvailabilityScreen()));
    } else if (route == 'Transformations') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const TrainerTransformationsScreen()));
    } else if (route == 'Appointments') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const TrainerAppointmentsScreen()));
    } else if (route == 'Profile') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const TrainerProfileScreen()));
    } else if (route == 'Organization') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const TrainerOrganizationScreen()));
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => TrainerPlaceholderScreen(title: screenTitle, route: route)),
      );
    }
  }
}

class _NavItem extends StatelessWidget {
  final String title;
  final IconData icon;
  final bool isActive;
  final VoidCallback onTap;

  const _NavItem({required this.title, required this.icon, required this.isActive, required this.onTap});

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    return InkWell(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 14),
        decoration: BoxDecoration(
          color: isActive ? const Color(BrandHex.staffTint) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: isActive ? Border.all(color: const Color(BrandHex.staff).withValues(alpha: 0.2)) : null,
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: isActive ? const Color(BrandHex.staff) : const Color(0xFFf1f5f9),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 16, color: isActive ? Colors.white : const Color(0xFF64748b)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                  color: isActive ? const Color(BrandHex.staff) : const Color(0xFF475569),
                ),
              ),
            ),
            if (isActive)
              Container(
                width: 6, height: 6,
                decoration: const BoxDecoration(color: Color(BrandHex.staff), shape: BoxShape.circle),
              ),
          ],
        ),
      ),
    );
  }
}

class TrainerPlaceholderScreen extends StatelessWidget {
  final String title;
  final String route;

  const TrainerPlaceholderScreen({super.key, required this.title, required this.route});

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    return Scaffold(
      backgroundColor: const Color(0xFFf8fafc),
      drawer: NutraTrainerDrawer(currentRoute: route),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        iconTheme: const IconThemeData(color: Color(0xFF0f172a)),
        title: Text(title, style: const TextStyle(color: Color(0xFF0f172a), fontWeight: FontWeight.bold, fontSize: 18)),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: const Color(BrandHex.staffTint),
                  borderRadius: BorderRadius.circular(32),
                  border: Border.all(color: const Color(BrandHex.staffTintStrong)),
                ),
                child: const Icon(Icons.build_circle_rounded, size: 64, color: Color(BrandHex.staff)),
              ),
              const SizedBox(height: 24),
              Text(
                '$title Module',
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: Color(0xFF0f172a)),
              ),
              const SizedBox(height: 8),
              const Text(
                'This execution layer module is currently being optimized and integrated with live backend monitoring streams.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: Color(0xFF64748b)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
