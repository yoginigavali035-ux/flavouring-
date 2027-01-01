import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import 'receptionist_dashboard.dart';
import 'receptionist_members_screen.dart';
import 'receptionist_renewal_requests_screen.dart';
import 'receptionist_enquiries_screen.dart';
import 'receptionist_followups_screen.dart';
import 'receptionist_bottom_nav.dart';

// Index map:
// 0 = Members | 1 = Renewals | 2 = Dashboard (center) | 3 = Enquiries | 4 = Follow-Ups

class ReceptionistShellScreen extends StatefulWidget {
  const ReceptionistShellScreen({Key? key}) : super(key: key);

  @override
  State<ReceptionistShellScreen> createState() => _ReceptionistShellScreenState();
}

class _ReceptionistShellScreenState extends State<ReceptionistShellScreen> {
  int _currentIndex = 2; // Start on Dashboard
  late final List<Widget?> _screens = List<Widget?>.filled(5, null);

  Widget _buildTab(int index) {
    switch (index) {
      case 0:
        return ReceptionistMembersScreen(onNavigate: _navigate);
      case 1:
        return ReceptionistRenewalRequestsScreen(onNavigate: _navigate);
      case 2:
        return ReceptionistDashboardScreen(onNavigate: _navigate);
      case 3:
        return ReceptionistEnquiriesScreen(onNavigate: _navigate);
      case 4:
        return ReceptionistFollowUpsScreen(onNavigate: _navigate);
      default:
        return ReceptionistDashboardScreen(onNavigate: _navigate);
    }
  }

  void _navigate(int index) {
    if (_currentIndex == index) return;
    setState(() {
      _screens[index] ??= _buildTab(index);
      _currentIndex = index;
    });
  }

  @override
  void initState() {
    super.initState();
    _screens[_currentIndex] = _buildTab(_currentIndex);
  }

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: () async {
        if (_currentIndex != 2) {
          // If not on Dashboard, go to Dashboard instead of closing app
          setState(() => _currentIndex = 2);
          return false; // Prevent popping
        }
        final shouldExit = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Exit App'),
            content: const Text('Are you sure you want to exit?'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(BrandHex.staff)),
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Exit', style: TextStyle(color: Colors.white)),
              ),
            ],
          ),
        );
        return shouldExit ?? false;
      },
      child: Scaffold(
        body: IndexedStack(
          index: _currentIndex,
          children: _screens
              .map((w) => w ?? const SizedBox.shrink())
              .toList(growable: false),
        ),
        extendBody: false,
        bottomNavigationBar: ReceptionistBottomNav(
          activeIndex: _currentIndex,
          onTap: _navigate,
        ),
      ),
    );
  }
}

