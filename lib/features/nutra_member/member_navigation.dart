import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants/api_constants.dart';
import '../../core/extensions/string_extension.dart';
import '../../core/providers/auth_provider.dart';
import '../auth/nutra_login_screen.dart';
import 'member_dashboard.dart';
import 'member_profile_screen.dart';
import 'water_tracker_screen.dart';
import 'assessment_form_screen.dart';
import 'workouts/workout_plan_screen.dart';
import 'nutrition/nutrition_screen.dart';
import 'classes/classes_screen.dart';
import 'store/store_screen.dart';
import 'membership/membership_screen.dart';
import 'health/health_screen.dart';
import 'sessions/sessions_screen.dart';
import 'sessions/appointments_list_screen.dart';
import 'updates/transformations_screen.dart';
import 'feedback/feedback_screen.dart';
import 'rewards/rewards_screen.dart';
import 'about/about_us_screen.dart';
import '../app_updates/app_update_service.dart' show kApkUpdatesEnabled;
import '../app_updates/app_updates_page.dart';
import '../../core/widgets/account_policy_links.dart';

class MemberAvatarHelper {
  static String? extractRawPhoto(Map<String, dynamic>? data) {
    if (data == null) return null;
    final nestedUser = data['user'] is Map ? data['user'] as Map : null;
    final candidates = [
      data['profilePicture'],
      data['profilePhoto'],
      data['avatar'],
      data['image'],
      data['photo'],
      nestedUser?['profilePicture'],
      nestedUser?['profilePhoto'],
      nestedUser?['avatar'],
      nestedUser?['image'],
      nestedUser?['photo'],
    ];
    for (final raw in candidates) {
      if (raw == null) continue;
      final str = raw.toString().trim();
      if (str.isNotEmpty && str.toLowerCase() != 'null') {
        return str;
      }
    }
    return null;
  }

  static String? resolvePhotoUrl(String? raw, {int cacheVersion = 0}) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed.toLowerCase() == 'null') return null;

    String resolved;
    if (trimmed.startsWith('http://') ||
        trimmed.startsWith('https://') ||
        trimmed.startsWith('data:')) {
      resolved = trimmed;
    } else {
      final base = ApiConstants.imageBaseUrl.replaceAll(RegExp(r'/+$'), '');
      final cleaned = trimmed.replaceAll(RegExp(r'^/+'), '');
      resolved = '$base/$cleaned';
    }

    if (cacheVersion > 0 && !resolved.startsWith('data:')) {
      final sep = resolved.contains('?') ? '&' : '?';
      return '$resolved${sep}v=$cacheVersion';
    }
    return resolved;
  }
}

class NutraMemberDrawer extends StatefulWidget {
  final String currentRoute;

  const NutraMemberDrawer({
    super.key,
    this.currentRoute = 'Dashboard',
  });

  @override
  State<NutraMemberDrawer> createState() => _NutraMemberDrawerState();
}

class _NutraMemberDrawerState extends State<NutraMemberDrawer> {
  // Clinic Theme Palette
  static const Color _forestGreen = Color(BrandHex.primary);
  static const Color _warmWhite = Color(0xFFFAF9F5);
  static const Color _headerAvatarBg = Color(BrandHex.tint10);
  static const Color _dividerColor = Color(BrandHex.tint10);
  static const Color _coralBg = Color(0xFFFCDCD5);
  static const Color _coralText = Color(0xFF991B1B);

  late String _activeRoute;

  static const List<_DrawerMenuItem> _menuItems = [
    _DrawerMenuItem(
      title: 'Dashboard',
      route: 'Dashboard',
      icon: Icons.grid_view_rounded,
    ),
    _DrawerMenuItem(
      title: 'Profile',
      route: 'Profile',
      icon: Icons.person_outline_rounded,
    ),
    _DrawerMenuItem(
      title: 'Hydration & Activity',
      route: 'Hydration',
      icon: Icons.water_drop_rounded,
      isHydrationActivity: true,
    ),
    _DrawerMenuItem(
      title: 'Assessment Form',
      route: 'Assessment',
      icon: Icons.assignment_turned_in_outlined,
    ),
    _DrawerMenuItem(
      title: 'Workouts',
      route: 'Workouts',
      icon: Icons.fitness_center_rounded,
    ),
    _DrawerMenuItem(
      title: 'Nutrition',
      route: 'Nutrition',
      icon: Icons.eco_rounded,
    ),
    _DrawerMenuItem(
      title: 'Classes',
      route: 'Classes',
      icon: Icons.calendar_month_outlined,
    ),
    _DrawerMenuItem(
      title: 'Store',
      route: 'Store',
      icon: Icons.shopping_bag_outlined,
    ),
    _DrawerMenuItem(
      title: 'Membership & Attendance',
      route: 'Membership',
      icon: Icons.badge_outlined,
    ),
    _DrawerMenuItem(
      title: 'My Health',
      route: 'Health',
      icon: Icons.favorite_border_rounded,
    ),
    _DrawerMenuItem(
      title: 'My Sessions',
      route: 'Sessions',
      icon: Icons.videocam_outlined,
    ),
    _DrawerMenuItem(
      title: 'Appointments',
      route: 'Appointments',
      icon: Icons.event_available_outlined,
    ),
    _DrawerMenuItem(
      title: 'Recent Updates',
      route: 'Updates',
      icon: Icons.history_rounded,
    ),
    _DrawerMenuItem(
      title: 'Feedback & Complaint',
      route: 'Feedback',
      icon: Icons.chat_bubble_outline_rounded,
    ),
    _DrawerMenuItem(
      title: 'Rewards & Milestones',
      route: 'Rewards',
      icon: Icons.emoji_events_outlined,
    ),
    _DrawerMenuItem(
      title: 'About Us',
      route: 'AboutUs',
      icon: Icons.info_outline_rounded,
    ),
    if (kApkUpdatesEnabled)
      _DrawerMenuItem(
        title: 'App Updates',
        route: 'AppUpdates',
        icon: Icons.file_download_outlined,
      ),
  ];

  @override
  void initState() {
    super.initState();
    _activeRoute = widget.currentRoute;
  }

  @override
  void didUpdateWidget(covariant NutraMemberDrawer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentRoute != widget.currentRoute) {
      _activeRoute = widget.currentRoute;
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final user = auth.nutraUser;
    final rawName = (user?['name'] ?? user?['fullName'] ?? '').toString().trim();
    final name = rawName.isNotEmpty ? rawName : 'Member';
    final email = (user?['email'] ?? '').toString().trim();
    final phone = (user?['phone'] ?? user?['mobile'] ?? '').toString().trim();
    final contactLine = email.isNotEmpty ? email : phone;
    final initial = name.substring(0, 1).toUpperCase();
    final roleLabel = 'Nutra ${'Member'.t}';
    final rawPhoto = MemberAvatarHelper.extractRawPhoto(user);
    final photoUrl = MemberAvatarHelper.resolvePhotoUrl(
      rawPhoto,
      cacheVersion: auth.avatarVersion,
    );

    final screenWidth = MediaQuery.sizeOf(context).width;
    final drawerWidth = (screenWidth * 0.84).clamp(240.0, 380.0);

    return Drawer(
      width: drawerWidth,
      backgroundColor: _warmWhite,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeader(
            context: context,
            initial: initial,
            name: name,
            contactLine: contactLine,
            roleLabel: roleLabel,
            photoUrl: photoUrl,
          ),
          Expanded(
            child: Container(
              color: _warmWhite,
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                itemCount: _menuItems.length,
                separatorBuilder: (_, _) => const SizedBox(height: 4),
                itemBuilder: (context, index) {
                  final item = _menuItems[index];
                  final isActive = _activeRoute == item.route;
                  return _NavItem(
                    item: item,
                    isActive: isActive,
                    onTap: () => _handleItemTap(context, item.route),
                  );
                },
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
    required String contactLine,
    required String roleLabel,
    String? photoUrl,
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
              // Title & Close button row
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
              // Avatar + Name + Email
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
                      clipBehavior: Clip.antiAlias,
                      alignment: Alignment.center,
                      child: photoUrl != null && photoUrl.isNotEmpty
                          ? Image.network(
                              photoUrl,
                              width: 58,
                              height: 58,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => Center(
                                child: Text(
                                  initial,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: _forestGreen,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 24,
                                  ),
                                ),
                              ),
                            )
                          : Center(
                              child: Text(
                                initial,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: _forestGreen,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 24,
                                ),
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
                          if (contactLine.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              contactLine,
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
              // Role badge + lower-right clinic logo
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
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.eco_outlined,
                                color: _forestGreen,
                                size: 16,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  roleLabel,
                                  style: const TextStyle(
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
                    _HeaderCornerLogo(),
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
      color: _warmWhite,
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
                onTap: () => _handleLogout(context),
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

  Future<void> _handleLogout(BuildContext context) async {
    await Provider.of<AuthProvider>(context, listen: false).logout();
    if (!context.mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const NutraLoginScreen()),
      (route) => false,
    );
  }

  void _handleItemTap(BuildContext context, String route) {
    final bool isCurrent = widget.currentRoute == route;
    if (!isCurrent && mounted) {
      setState(() => _activeRoute = route);
    }

    final navigator = Navigator.of(context);
    navigator.pop(); // Close drawer
    if (isCurrent) return;

    if (route == 'Dashboard') {
      navigator.pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const MemberDashboardScreen()),
        (r) => false,
      );
      return;
    }

    final Widget screen = switch (route) {
      'Profile' => const MemberProfileScreen(),
      'Hydration' => const WaterTrackerScreen(),
      'Assessment' => const AssessmentFormScreen(),
      'Workouts' => const WorkoutPlanScreen(),
      'Nutrition' => const NutritionScreen(),
      'Classes' => const ClassesScreen(),
      'Store' => const StoreScreen(),
      'Membership' => const MembershipScreen(),
      'Health' => const HealthScreen(),
      'Sessions' => const SessionsScreen(),
      'Appointments' => const AppointmentsListScreen(),
      'Updates' => const TransformationsScreen(),
      'Feedback' => const FeedbackScreen(),
      'Rewards' => const RewardsScreen(),
      'AboutUs' => const AboutUsScreen(),
      'AppUpdates' => const AppUpdatesPage(),
      _ => const MemberDashboardScreen(),
    };

    navigator.push(
      MaterialPageRoute(builder: (_) => screen),
    ).then((_) {
      if (mounted) {
        setState(() => _activeRoute = widget.currentRoute);
      }
    });
  }
}

class _HeaderCornerLogo extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Image.asset(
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
    );
  }
}

class _DrawerMenuItem {
  final String title;
  final String route;
  final IconData icon;
  final bool isHydrationActivity;

  const _DrawerMenuItem({
    required this.title,
    required this.route,
    required this.icon,
    this.isHydrationActivity = false,
  });
}

class _NavItem extends StatelessWidget {
  final _DrawerMenuItem item;
  final bool isActive;
  final VoidCallback onTap;

  const _NavItem({
    required this.item,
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
                child: _buildTileIcon(),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  item.title,
                  style: const TextStyle(
                    fontSize: 17,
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

  Widget _buildTileIcon() {
    final Color fg = isActive ? Colors.white : _forestGreen;
    final Color cutout = isActive ? _forestGreen : _paleSage;
    if (item.isHydrationActivity) {
      return SizedBox(
        width: 22,
        height: 22,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Icon(Icons.water_drop_rounded, size: 22, color: fg),
            Positioned(
              bottom: 3,
              child: Icon(Icons.directions_run_rounded, size: 11, color: cutout),
            ),
          ],
        ),
      );
    }
    return Icon(item.icon, size: 20, color: fg);
  }
}
