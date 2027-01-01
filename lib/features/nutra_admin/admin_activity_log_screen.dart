import 'package:nutraite/core/brand/brand.dart';
import 'package:nutraite/core/providers/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'activity_monitoring/activity_monitoring_models.dart';
import 'activity_monitoring/activity_monitoring_service.dart';
import 'activity_monitoring/activity_monitoring_widgets.dart';
import 'admin_bottom_nav.dart';
import 'admin_monitoring_screen.dart';
import 'admin_navigation.dart';
import 'ui/admin_ui.dart';

/// Admin Activity Log & Water Intakes monitoring workspace.
class AdminActivityLogScreen extends StatefulWidget {
  const AdminActivityLogScreen({
    super.key,
    this.repository,
    this.initialTabIndex = 0,
  });

  final ActivityMonitoringRepository? repository;
  final int initialTabIndex;

  @override
  State<AdminActivityLogScreen> createState() => _AdminActivityLogScreenState();
}

class _AdminActivityLogScreenState extends State<AdminActivityLogScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late final ActivityMonitoringRepository _repository;

  final GlobalKey<_ActivityTabState> _activityKey =
      GlobalKey<_ActivityTabState>();
  final GlobalKey<_WaterTabState> _waterKey = GlobalKey<_WaterTabState>();

  @override
  void initState() {
    super.initState();
    _repository =
        widget.repository ?? const DefaultActivityMonitoringRepository();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTabIndex.clamp(0, 1),
    )..addListener(() {
        if (mounted) setState(() {});
      });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _refreshActiveTab() {
    if (_tabController.index == 0) {
      _activityKey.currentState?.refresh();
    } else {
      _waterKey.currentState?.refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    final isWaterTab = _tabController.index == 1;

    return Scaffold(
      backgroundColor: ActivityTheme.background,
      extendBody: false,
      bottomNavigationBar: const AdminBottomNav(activeIndex: 2),
      drawer: const NutraAdminDrawer(currentRoute: 'Activity Log'),
      floatingActionButton: isWaterTab
          ? FloatingActionButton(
              key: const ValueKey('quick_set_water_target_fab'),
              backgroundColor: ActivityTheme.primaryTeal,
              foregroundColor: Colors.white,
              tooltip: 'Set member water target',
              onPressed: () => _waterKey.currentState?.openQuickTargetPicker(),
              child: const Icon(Icons.add_rounded, size: 26),
            )
          : null,
      appBar: AdminHeader(
        title: 'Activity Log',
        refreshKey: const ValueKey('monitoring_refresh_btn'),
        onRefresh: _refreshActiveTab,
        tabs: adminTabBar(
          controller: _tabController,
          tabs: const [
            Tab(
              key: ValueKey('tab_activity_log'),
              icon: Icon(Icons.directions_run_rounded, size: 19),
              text: 'Activity Log',
            ),
            Tab(
              key: ValueKey('tab_water_intakes'),
              icon: Icon(Icons.water_drop_outlined, size: 19),
              text: 'Water Intakes',
            ),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _ActivityTab(key: _activityKey, repository: _repository),
          _WaterTab(key: _waterKey, repository: _repository),
        ],
      ),
    );
  }
}

// =============================================================================
// TAB 1: ACTIVITY LOG
// =============================================================================

class _ActivityTab extends StatefulWidget {
  const _ActivityTab({super.key, required this.repository});

  final ActivityMonitoringRepository repository;

  @override
  State<_ActivityTab> createState() => _ActivityTabState();
}

class _ActivityTabState extends State<_ActivityTab>
    with AutomaticKeepAliveClientMixin {
  final TextEditingController _searchCtrl = TextEditingController();

  bool _loading = true;
  String? _error;
  List<ActivityMemberRecord> _members = const <ActivityMemberRecord>[];

  /// Water records for the monitoring overview's Water Target (null = not
  /// available).
  List<WaterMemberRecord>? _water;
  bool _monitorOpen = true;
  String _search = '';
  String _memberFilter = 'All Members';
  bool _isGridView = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => refresh());
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> refresh() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait<Object?>([
        widget.repository.fetchActivityMonitoring(),
        widget.repository
            .fetchWaterMonitoring()
            .then<Object?>((w) => w)
            .catchError((Object _) => null),
      ]);
      if (!mounted) return;
      setState(() {
        _members = results[0] as List<ActivityMemberRecord>;
        _water = results[1] as List<WaterMemberRecord>?;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to load activity data: $e'),
          backgroundColor: ActivityTheme.red,
        ),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<ActivityMemberRecord> get _filteredMembers {
    return _members.where((m) {
      if (_memberFilter == 'Active Today' && !m.hasActivityToday) return false;
      return m.matchesQuery(_search);
    }).toList(growable: false);
  }

  void _openMemberActivitySheet(ActivityMemberRecord member) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: ActivityTheme.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                MemberProfileAvatar(
                  initial: member.initial,
                  imageUrl: member.profileImage,
                  radius: 24,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        member.name,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: ActivityTheme.primaryText,
                        ),
                      ),
                      Text(
                        member.email.isNotEmpty ? member.email : 'No email',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: ActivityTheme.secondaryText,
                        ),
                      ),
                      if (member.phone.isNotEmpty)
                        Text(
                          member.phone,
                          style: const TextStyle(
                            fontSize: 12,
                            color: ActivityTheme.secondaryText,
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: SummaryStatCard(
                    icon: Icons.directions_run_rounded,
                    iconColor: ActivityTheme.orange,
                    label: 'Steps',
                    value: formatCommaNumber(member.steps),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SummaryStatCard(
                    icon: Icons.fitness_center_rounded,
                    iconColor: ActivityTheme.primaryTeal,
                    label: 'Workout',
                    value: '${member.workoutMinutes} mins',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SummaryStatCard(
                    icon: Icons.local_fire_department_rounded,
                    iconColor: ActivityTheme.red,
                    label: 'Calories',
                    value: '${formatCommaNumber(member.caloriesBurned)} kcal',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: ActivityTheme.background,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: ActivityTheme.border),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.schedule_rounded,
                    size: 17,
                    color: ActivityTheme.secondaryText,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    formatActivityTimestamp(member.lastUpdate),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: ActivityTheme.primaryText,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final filtered = _filteredMembers;
    final summary = calculateActivitySummary(_members);

    return RefreshIndicator(
      color: ActivityTheme.darkGreen,
      onRefresh: refresh,
      child: ListView(
        key: const PageStorageKey<String>('admin_activity_tab_list'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          const MonitoringIntroCard(
            icon: Icons.directions_run_rounded,
            title: 'Activity Log',
            description:
                'Track steps, workout minutes, and calories added by members today.',
          ),
          const SizedBox(height: 14),
          MonitoringOverviewCard(
            expanded: _monitorOpen,
            loading: _loading && _members.isEmpty,
            members: _members.length,
            workoutMinutes: summary.totalWorkoutMinutes,
            caloriesBurned: summary.totalCaloriesBurned,
            waterTargetLiters: _water == null
                ? null
                : calculateWaterSummary(_water!).totalTargetLiters,
            onToggle: () => setState(() => _monitorOpen = !_monitorOpen),
            onOpenDetails: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const AdminMonitoringScreen()),
            ),
          ),
          const SizedBox(height: 16),
          SummarySectionHeader(
            filterButtonKey: const ValueKey('activity_member_filter'),
            selectedFilter: _memberFilter,
            filterOptions: const <String>['All Members', 'Active Today'],
            onFilterSelected: (val) => setState(() => _memberFilter = val),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: SummaryStatCard(
                  icon: Icons.directions_run_rounded,
                  iconColor: ActivityTheme.orange,
                  label: 'Total Steps',
                  value: formatCommaNumber(summary.totalSteps),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SummaryStatCard(
                  icon: Icons.fitness_center_rounded,
                  iconColor: ActivityTheme.primaryTeal,
                  label: 'Workout Minutes',
                  value: '${summary.totalWorkoutMinutes} mins',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SummaryStatCard(
                  icon: Icons.local_fire_department_rounded,
                  iconColor: ActivityTheme.red,
                  label: 'Calories Burned',
                  value: '${formatCommaNumber(summary.totalCaloriesBurned)} kcal',
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SearchAndLayoutControls(
            controller: _searchCtrl,
            searchQuery: _search,
            onSearchChanged: (v) => setState(() => _search = v),
            onClearSearch: () {
              _searchCtrl.clear();
              setState(() => _search = '');
            },
            isGridView: _isGridView,
            onLayoutChanged: (grid) => setState(() => _isGridView = grid),
            searchFieldKey: const ValueKey('activity_search_field'),
            listButtonKey: const ValueKey('activity_list_toggle'),
            gridButtonKey: const ValueKey('activity_grid_toggle'),
          ),
          const SizedBox(height: 14),
          if (_loading && _members.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(
                child: CircularProgressIndicator(color: ActivityTheme.darkGreen),
              ),
            )
          else if (_error != null && _members.isEmpty)
            MonitoringStateCard(
              icon: Icons.cloud_off_rounded,
              iconColor: ActivityTheme.red,
              title: 'Could Not Load Activity Data',
              message: _error!,
              actionLabel: 'Retry',
              onAction: refresh,
            )
          else if (filtered.isEmpty)
            MonitoringStateCard(
              icon: Icons.directions_run_outlined,
              title: _search.isNotEmpty
                  ? 'No matching members found'
                  : 'No activity records yet',
              message: _search.isNotEmpty
                  ? 'Try searching by a different name, email, or phone number.'
                  : 'Member daily activity updates will appear here.',
              actionLabel: _search.isNotEmpty ? 'Clear Search' : null,
              onAction: _search.isNotEmpty
                  ? () {
                      _searchCtrl.clear();
                      setState(() => _search = '');
                    }
                  : null,
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = !_isGridView
                    ? 1
                    : (constraints.maxWidth >= 600
                          ? 3
                          : (constraints.maxWidth >= 300 ? 2 : 1));
                if (columns == 1) {
                  return Column(
                    children: [
                      for (var i = 0; i < filtered.length; i++) ...[
                        _ActivityMemberCard(
                          member: filtered[i],
                          compact: false,
                          onTap: () => _openMemberActivitySheet(filtered[i]),
                        ),
                        if (i < filtered.length - 1) const SizedBox(height: 10),
                      ],
                    ],
                  );
                }

                final rows = (filtered.length + columns - 1) ~/ columns;
                return Column(
                  key: const ValueKey('activity_grid_layout'),
                  children: [
                    for (var r = 0; r < rows; r++) ...[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (var c = 0; c < columns; c++) ...[
                            if (c > 0) const SizedBox(width: 10),
                            Expanded(
                              child: (r * columns + c) < filtered.length
                                  ? _ActivityMemberCard(
                                      member: filtered[r * columns + c],
                                      compact: true,
                                      onTap: () => _openMemberActivitySheet(
                                        filtered[r * columns + c],
                                      ),
                                    )
                                  : const SizedBox.shrink(),
                            ),
                          ],
                        ],
                      ),
                      if (r < rows - 1) const SizedBox(height: 10),
                    ],
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}

class _ActivityMemberCard extends StatelessWidget {
  const _ActivityMemberCard({
    required this.member,
    required this.compact,
    required this.onTap,
  });

  final ActivityMemberRecord member;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final updateText = formatActivityTimestamp(member.lastUpdate);

    return Container(
      decoration: ActivityTheme.cardDecoration(radius: 16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: EdgeInsets.all(compact ? 12 : 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  MemberProfileAvatar(
                    initial: member.initial,
                    imageUrl: member.profileImage,
                    radius: compact ? 18 : 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          member.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: compact ? 14 : 15.5,
                            fontWeight: FontWeight.w800,
                            color: ActivityTheme.primaryText,
                          ),
                        ),
                        if (member.email.isNotEmpty)
                          Text(
                            member.email,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: ActivityTheme.secondaryText,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: ActivityTheme.secondaryText,
                    size: 20,
                  ),
                ],
              ),
              const SizedBox(height: 11),
              if (compact)
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    _metricItem(
                      Icons.directions_run_rounded,
                      ActivityTheme.orange,
                      'STEPS',
                      formatCommaNumber(member.steps),
                    ),
                    _metricItem(
                      Icons.fitness_center_rounded,
                      ActivityTheme.primaryTeal,
                      'WORKOUT',
                      '${member.workoutMinutes} mins',
                    ),
                    _metricItem(
                      Icons.local_fire_department_rounded,
                      ActivityTheme.red,
                      'CALORIES',
                      '${formatCommaNumber(member.caloriesBurned)} kcal',
                    ),
                  ],
                )
              else
                Row(
                  children: [
                    Expanded(
                      child: _metricItem(
                        Icons.directions_run_rounded,
                        ActivityTheme.orange,
                        'STEPS',
                        formatCommaNumber(member.steps),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _metricItem(
                        Icons.fitness_center_rounded,
                        ActivityTheme.primaryTeal,
                        'WORKOUT',
                        '${member.workoutMinutes} mins',
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _metricItem(
                        Icons.local_fire_department_rounded,
                        ActivityTheme.red,
                        'CALORIES',
                        '${formatCommaNumber(member.caloriesBurned)} kcal',
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: 8),
              Text(
                updateText,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: ActivityTheme.secondaryText,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _metricItem(IconData icon, Color color, String label, String value) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Icon(icon, size: 17, color: color),
        const SizedBox(width: 5),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                  color: ActivityTheme.secondaryText,
                  letterSpacing: 0.4,
                ),
              ),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: ActivityTheme.primaryText,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// =============================================================================
// TAB 2: WATER INTAKES
// =============================================================================

class _WaterTab extends StatefulWidget {
  const _WaterTab({super.key, required this.repository});

  final ActivityMonitoringRepository repository;

  @override
  State<_WaterTab> createState() => _WaterTabState();
}

class _WaterTabState extends State<_WaterTab> with AutomaticKeepAliveClientMixin {
  final TextEditingController _searchCtrl = TextEditingController();

  bool _loading = true;
  String? _error;
  List<WaterMemberRecord> _members = const <WaterMemberRecord>[];
  final Map<String, String> _targets = <String, String>{};
  String _search = '';
  String _memberFilter = 'All Members';
  bool _isGridView = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => refresh());
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> refresh() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await widget.repository.fetchWaterMonitoring();
      if (!mounted) return;
      final updatedTargets = <String, String>{};
      for (final m in list) {
        updatedTargets[m.memberId] = m.targetLiters.toStringAsFixed(1);
      }
      setState(() {
        _members = list;
        _targets
          ..clear()
          ..addAll(updatedTargets);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to load water data: $e'),
          backgroundColor: ActivityTheme.red,
        ),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<bool> _saveMemberTarget(String memberId, double liters) async {
    try {
      final glasses = litersToTargetGlasses(liters);
      await widget.repository.updateWaterTarget(
        memberId: memberId,
        targetGlasses: glasses,
      );
      if (!mounted) return true;
      await refresh();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Water target updated'),
            backgroundColor: ActivityTheme.darkGreen,
          ),
        );
      }
      return true;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to update target: $e'),
            backgroundColor: ActivityTheme.red,
          ),
        );
      }
      return false;
    }
  }

  void _openEditTargetSheet(WaterMemberRecord member) {
    final initial = _targets[member.memberId] ?? member.targetLiters.toStringAsFixed(1);
    showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => EditWaterTargetSheet(
        member: member,
        initialLiters: initial,
        onSave: (liters) => _saveMemberTarget(member.memberId, liters),
      ),
    );
  }

  void openQuickTargetPicker() {
    if (_members.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No members available to set targets.')),
      );
      return;
    }
    if (_members.length == 1) {
      _openEditTargetSheet(_members.first);
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Material(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
          child: SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: ActivityTheme.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Select Member to Update Water Target',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: ActivityTheme.primaryText,
                  ),
                ),
                const SizedBox(height: 10),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 320),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: _members.length,
                    separatorBuilder: (_, _) =>
                        const Divider(height: 1, color: ActivityTheme.border),
                    itemBuilder: (_, i) {
                      final m = _members[i];
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: MemberProfileAvatar(
                          initial: m.initial,
                          imageUrl: m.profileImage,
                          radius: 18,
                        ),
                        title: Text(
                          m.name,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: ActivityTheme.primaryText,
                          ),
                        ),
                        subtitle: Text(
                          '${m.todayLiters.toStringAsFixed(1)} / ${m.targetLiters.toStringAsFixed(1)} L',
                          style: const TextStyle(
                            fontSize: 12,
                            color: ActivityTheme.secondaryText,
                          ),
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () {
                          Navigator.of(ctx).pop();
                          _openEditTargetSheet(m);
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<WaterMemberRecord> get _filteredMembers {
    return _members.where((m) {
      if (_memberFilter == 'Target Reached' && !m.reachedTarget) return false;
      if (_memberFilter == 'Below Target' && m.reachedTarget) return false;
      return m.matchesQuery(_search);
    }).toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final filtered = _filteredMembers;
    final summary = calculateWaterSummary(_members);

    return RefreshIndicator(
      color: ActivityTheme.darkGreen,
      onRefresh: refresh,
      child: ListView(
        key: const PageStorageKey<String>('admin_water_tab_list'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          const MonitoringIntroCard(
            icon: Icons.water_drop_outlined,
            title: 'Water Targets',
            description:
                'Set daily water targets and monitor progress across all members.',
          ),
          const SizedBox(height: 16),
          SummarySectionHeader(
            filterButtonKey: const ValueKey('water_member_filter'),
            selectedFilter: _memberFilter,
            filterOptions: const <String>[
              'All Members',
              'Target Reached',
              'Below Target',
            ],
            onFilterSelected: (val) => setState(() => _memberFilter = val),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: SummaryStatCard(
                  icon: Icons.local_drink_outlined,
                  iconColor: ActivityTheme.waterBlue,
                  label: 'Total Intake',
                  value: '${summary.totalIntakeLiters.toStringAsFixed(1)} L',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SummaryStatCard(
                  icon: Icons.track_changes_rounded,
                  iconColor: ActivityTheme.darkGreen,
                  label: 'Total Target',
                  value: '${summary.totalTargetLiters.toStringAsFixed(1)} L',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SummaryStatCard(
                  icon: Icons.trending_up_rounded,
                  iconColor: ActivityTheme.progressPurple,
                  label: 'Average Progress',
                  value: '${summary.averageProgressPercent}%',
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SearchAndLayoutControls(
            controller: _searchCtrl,
            searchQuery: _search,
            onSearchChanged: (v) => setState(() => _search = v),
            onClearSearch: () {
              _searchCtrl.clear();
              setState(() => _search = '');
            },
            isGridView: _isGridView,
            onLayoutChanged: (grid) => setState(() => _isGridView = grid),
            searchFieldKey: const ValueKey('water_search_field'),
            listButtonKey: const ValueKey('water_list_toggle'),
            gridButtonKey: const ValueKey('water_grid_toggle'),
          ),
          const SizedBox(height: 14),
          if (_loading && _members.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(
                child: CircularProgressIndicator(color: ActivityTheme.darkGreen),
              ),
            )
          else if (_error != null && _members.isEmpty)
            MonitoringStateCard(
              icon: Icons.cloud_off_rounded,
              iconColor: ActivityTheme.red,
              title: 'Could Not Load Water Data',
              message: _error!,
              actionLabel: 'Retry',
              onAction: refresh,
            )
          else if (filtered.isEmpty)
            MonitoringStateCard(
              icon: Icons.water_drop_outlined,
              title: _search.isNotEmpty
                  ? 'No matching members found'
                  : 'No water intake records yet',
              message: _search.isNotEmpty
                  ? 'Try searching by a different name, email, or phone number.'
                  : 'Member water intake logs and daily targets will appear here.',
              actionLabel: _search.isNotEmpty ? 'Clear Search' : null,
              onAction: _search.isNotEmpty
                  ? () {
                      _searchCtrl.clear();
                      setState(() => _search = '');
                    }
                  : null,
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = !_isGridView
                    ? 1
                    : (constraints.maxWidth >= 600
                          ? 3
                          : (constraints.maxWidth >= 300 ? 2 : 1));
                if (columns == 1) {
                  return Column(
                    children: [
                      for (var i = 0; i < filtered.length; i++) ...[
                        _WaterMemberCard(
                          member: filtered[i],
                          compact: false,
                          onTap: () => _openEditTargetSheet(filtered[i]),
                        ),
                        if (i < filtered.length - 1) const SizedBox(height: 10),
                      ],
                    ],
                  );
                }

                final rows = (filtered.length + columns - 1) ~/ columns;
                return Column(
                  key: const ValueKey('water_grid_layout'),
                  children: [
                    for (var r = 0; r < rows; r++) ...[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (var c = 0; c < columns; c++) ...[
                            if (c > 0) const SizedBox(width: 10),
                            Expanded(
                              child: (r * columns + c) < filtered.length
                                  ? _WaterMemberCard(
                                      member: filtered[r * columns + c],
                                      compact: true,
                                      onTap: () => _openEditTargetSheet(
                                        filtered[r * columns + c],
                                      ),
                                    )
                                  : const SizedBox.shrink(),
                            ),
                          ],
                        ],
                      ),
                      if (r < rows - 1) const SizedBox(height: 10),
                    ],
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}

class _WaterMemberCard extends StatelessWidget {
  const _WaterMemberCard({
    required this.member,
    required this.compact,
    required this.onTap,
  });

  final WaterMemberRecord member;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final todayL = member.todayLiters.toStringAsFixed(1);
    final targetL = member.targetLiters.toStringAsFixed(1);
    final pct = member.progressPercent.clamp(0, 100);

    final Color pillBg = pct >= 100
        ? const Color(BrandHex.tint6)
        : (pct >= 60 ? const Color(BrandHex.tint1) : const Color(0xFFE0F4F8));
    final Color pillFg = pct >= 60 ? ActivityTheme.darkGreen : ActivityTheme.primaryTeal;

    final List<Color> barColors = pct >= 100
        ? const [Color(0xFF4CAF50), ActivityTheme.darkGreen]
        : (pct >= 60
              ? const [ActivityTheme.freshGreen, ActivityTheme.darkGreen]
              : const [ActivityTheme.primaryTeal, ActivityTheme.primaryTeal]);

    return Container(
      key: ValueKey<String>('water_card_${member.memberId}'),
      decoration: ActivityTheme.cardDecoration(radius: 16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: EdgeInsets.all(compact ? 12 : 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  MemberProfileAvatar(
                    initial: member.initial,
                    imageUrl: member.profileImage,
                    radius: compact ? 18 : 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          member.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: compact ? 13.5 : 15,
                            fontWeight: FontWeight.w800,
                            color: ActivityTheme.primaryText,
                          ),
                        ),
                        if (member.email.isNotEmpty)
                          Text(
                            member.email,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: ActivityTheme.secondaryText,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (!compact) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: pillBg,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        '$todayL / $targetL L',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: pillFg,
                        ),
                      ),
                    ),
                    const SizedBox(width: 2),
                    const Icon(
                      Icons.chevron_right_rounded,
                      size: 20,
                      color: ActivityTheme.secondaryText,
                    ),
                  ],
                ],
              ),
              if (compact) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: pillBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '$todayL / $targetL L',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: pillFg,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 11),
              Row(
                children: [
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final fraction = (pct / 100.0).clamp(0.0, 1.0);
                        return ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            height: 7,
                            color: const Color(BrandHex.tint5),
                            alignment: Alignment.centerLeft,
                            child: FractionallySizedBox(
                              widthFactor: fraction,
                              child: Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(6),
                                  gradient: LinearGradient(colors: barColors),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '$pct%',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: ActivityTheme.primaryText,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
