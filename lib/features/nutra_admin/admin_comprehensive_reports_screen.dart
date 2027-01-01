import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:nutraite/core/providers/auth_provider.dart';

import 'admin_bottom_nav.dart';
import 'admin_members_screen.dart';
import 'ui/admin_ui.dart';
import 'admin_navigation.dart';
import 'reports/body_comp_tab.dart';
import 'reports/monthly_report_tab.dart';
import 'reports/plan_report_tab.dart';
import 'reports/progress_report_tab.dart';
import 'reports/reports_api.dart';
import 'reports/revenue_report_tab.dart';
import 'reports/reports_ui.dart';

/// Admin Reports: Plan Report, Revenue, Monthly, Body Comp, Progress.
/// Each tab owns its data and filters, so changing one never reloads others.
class AdminComprehensiveReportsScreen extends StatefulWidget {
  const AdminComprehensiveReportsScreen({
    super.key,
    this.api = const ReportsApi(),
    this.initialTab = 0,
    this.clock,
    this.openMemberProfile,
  });

  final ReportsApi api;
  final int initialTab;

  /// Opens a member's Patient Profile. Defaults to the existing Members
  /// screen with that member's profile opened (override in tests).
  final void Function(BuildContext context, String memberId)? openMemberProfile;

  /// Clock override for tests (Monthly tab's "current month").
  final DateTime Function()? clock;

  @override
  State<AdminComprehensiveReportsScreen> createState() =>
      _AdminComprehensiveReportsScreenState();
}

class _AdminComprehensiveReportsScreenState
    extends State<AdminComprehensiveReportsScreen>
    with SingleTickerProviderStateMixin {
  static const _tabs = [
    'Plan Report',
    'Revenue',
    'Monthly',
    'Body Comp',
    'Progress',
  ];

  late final TabController _tab = TabController(
    length: _tabs.length,
    vsync: this,
    initialIndex: widget.initialTab.clamp(0, _tabs.length - 1),
  );

  final _planKey = GlobalKey<PlanReportTabState>();
  final _revenueKey = GlobalKey<RevenueReportTabState>();
  final _monthlyKey = GlobalKey<MonthlyReportTabState>();
  final _bodyKey = GlobalKey<BodyCompTabState>();
  final _progressKey = GlobalKey<ProgressReportTabState>();

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  Future<void> _refreshCurrent() async {
    switch (_tab.index) {
      case 0:
        await _planKey.currentState?.refresh();
      case 1:
        await _revenueKey.currentState?.refresh();
      case 2:
        await _monthlyKey.currentState?.refresh();
      case 3:
        await _bodyKey.currentState?.refresh();
      case 4:
        await _progressKey.currentState?.refresh();
    }
  }

  void _openMemberProfile(String memberId) {
    if (memberId.isEmpty) {
      showReportSnack(
        context,
        'This record is not linked to a member profile.',
        error: true,
      );
      return;
    }
    final custom = widget.openMemberProfile;
    if (custom != null) {
      custom(context, memberId);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AdminMembersScreen(openMemberId: memberId),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    return ReportsNav(
      openTab: (i) => _tab.animateTo(i.clamp(0, _tabs.length - 1)),
      openMemberProfile: _openMemberProfile,
      child: _scaffold(),
    );
  }

  Widget _scaffold() {
    return Scaffold(
      backgroundColor: RC.bg,
      drawer: const NutraAdminDrawer(currentRoute: 'Reports'),
      body: Column(
        children: [
          _header(),
          Expanded(
            child: TabBarView(
              controller: _tab,
              children: [
                PlanReportTab(
                  key: _planKey,
                  api: widget.api,
                  now: widget.clock,
                ),
                RevenueReportTab(key: _revenueKey, api: widget.api),
                MonthlyReportTab(
                  key: _monthlyKey,
                  api: widget.api,
                  now: widget.clock,
                ),
                BodyCompTab(
                  key: _bodyKey,
                  api: widget.api,
                  onLogsChanged: () => _progressKey.currentState?.refresh(),
                ),
                ProgressReportTab(key: _progressKey, api: widget.api),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: const AdminBottomNav(activeIndex: -1),
    );
  }

  Widget _header() {
    return AdminHeader(
      title: 'Reports',
      refreshKey: const ValueKey('reports_refresh'),
      refreshTooltip: 'Refresh this report',
      onRefresh: _refreshCurrent,
      tabs: adminTabBar(
        controller: _tab,
        scrollable: true,
        tabs: [
          for (var i = 0; i < _tabs.length; i++)
            Tab(key: ValueKey('reports_tab_$i'), text: _tabs[i]),
        ],
      ),
    );
  }
}
