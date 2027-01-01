import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/providers/auth_provider.dart';
import '../auth/nutra_login_screen.dart';
import 'receptionist_dashboard.dart';
import 'receptionist_members_screen.dart';
import 'receptionist_enquiries_screen.dart';
import 'receptionist_renewal_requests_screen.dart';
import 'receptionist_followups_screen.dart';
import 'receptionist_organization_screen.dart';
import 'package:nutraite/core/extensions/string_extension.dart';
import '../../core/widgets/account_policy_links.dart';

class NutraReceptionistDrawer extends StatelessWidget {
  final String currentRoute;
  final Function(int)? onNavigate;

  const NutraReceptionistDrawer({Key? key, this.currentRoute = 'Dashboard', this.onNavigate}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    final user = Provider.of<AuthProvider>(context).nutraUser;
    final name = user?['name'] ?? user?['fullName'] ?? 'Receptionist';
    final email = user?['email'] ?? '';

    final List<Map<String, dynamic>> menuItems = [
      {'title': 'Dashboard'.t, 'icon': Icons.dashboard_outlined},
      {'title': 'Members'.t, 'icon': Icons.group_outlined},
      {'title': 'Renewal Requests', 'icon': Icons.autorenew_outlined},
      {'title': 'Enquiries', 'icon': Icons.question_answer_outlined},
      {'title': 'Follow-Ups', 'icon': Icons.calendar_today_outlined},
      {'title': 'Organization'.t, 'icon': Icons.business_outlined},
    ];

    return Drawer(
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
          Container(
            padding: const EdgeInsets.fromLTRB(24, 48, 24, 24),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0xFFe2e8f0))),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  backgroundColor: const Color(BrandHex.staffTint),
                  radius: 24,
                  child: Text(
                    name.isNotEmpty ? name.substring(0, 1).toUpperCase() : 'R',
                    style: const TextStyle(
                      color: Color(BrandHex.staff),
                      fontWeight: FontWeight.bold,
                      fontSize: 20,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1e293b),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        email,
                        style: const TextStyle(fontSize: 12, color: Color(0xFF64748b)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(BrandHex.staffTint),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(BrandHex.staffTintStrong)),
                        ),
                        child: const Text(
                          'Receptionist',
                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(BrandHex.staff), letterSpacing: 0.5),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Navigation Links
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 16),
              itemCount: menuItems.length,
              itemBuilder: (context, index) {
                final item = menuItems[index];
                final isActive = currentRoute == item['title'];

                return _buildNavItem(
                  context,
                  title: item['title'],
                  icon: item['icon'],
                  isActive: isActive,
                  onTap: () {
                    Navigator.pop(context);
                    if (isActive) return;

                    // Organization always pushes a new screen (not a tab)
                    if (item['title'] == 'Organization') {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const ReceptionistOrganizationScreen()),
                      );
                      return;
                    }

                    // If shell's onNavigate is provided, use tab switching
                    if (onNavigate != null) {
                      final tabIndex = {
                        'Members': 0,
                        'Renewal Requests': 1,
                        'Dashboard': 2,
                        'Enquiries': 3,
                        'Follow-Ups': 4,
                      }[item['title']];
                      if (tabIndex != null) onNavigate!(tabIndex);
                      return;
                    }

                    // Fallback: standard navigation
                    Widget screen;
                    switch (item['title']) {
                      case 'Dashboard':
                        screen = const ReceptionistDashboardScreen();
                        break;
                      case 'Members':
                        screen = const ReceptionistMembersScreen();
                        break;
                      case 'Renewal Requests':
                        screen = const ReceptionistRenewalRequestsScreen();
                        break;
                      case 'Enquiries':
                        screen = const ReceptionistEnquiriesScreen();
                        break;
                      case 'Follow-Ups':
                        screen = const ReceptionistFollowUpsScreen();
                        break;
                      default:
                        screen = const ReceptionistDashboardScreen();
                    }
                    Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(builder: (_) => screen),
                    );
                  },
                );
              },
            ),
          ),

          // Footer
          SafeArea(
            top: false,
            child: Container(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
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
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFfff1f2),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFffe4e6)),
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.logout, color: Color(0xFFe11d48), size: 20),
                        SizedBox(width: 8),
                        Text(
                          'Logout',
                          style: TextStyle(
                            color: Color(0xFFe11d48),
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          ), // SafeArea
        ],
      ),
    );
  }

  Widget _buildNavItem(BuildContext context, {
    required String title,
    required IconData icon,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: isActive ? const Color(0xFFf1f5f9) : Colors.transparent,
          border: Border(
            left: BorderSide(
              color: isActive ? const Color(BrandHex.staff) : Colors.transparent,
              width: 3,
            ),
          ),
        ),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 21),
        child: Row(
          children: [
            Icon(
              icon,
              size: 20,
              color: isActive ? const Color(BrandHex.staff) : const Color(0xFF64748b),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
                  color: isActive ? const Color(BrandHex.staff) : const Color(0xFF64748b),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
