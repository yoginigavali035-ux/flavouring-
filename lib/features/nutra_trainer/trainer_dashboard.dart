import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/services/api_service.dart';
import '../../core/constants/api_constants.dart';
import '../../core/providers/auth_provider.dart';
import 'trainer_navigation.dart';
import 'trainer_bottom_nav.dart';
import 'sessions/trainer_sessions_screen.dart';
import 'updates/trainer_updates_screen.dart';
import 'members/trainer_members_screen.dart';
import 'availability/trainer_availability_screen.dart';
import 'workouts/trainer_workout_tabs_screen.dart';
import 'meals/trainer_meal_tabs_screen.dart';
import 'transformations/trainer_transformations_screen.dart';
import 'activity/trainer_activity_log_screen.dart';
import 'activity/trainer_monitoring_screen.dart';
import '../nutra_member/notifications/notifications_screen.dart';
import '../nutra_member/notifications/dashboard_notification_popup.dart';
import 'package:nutraite/core/extensions/string_extension.dart';

class TrainerDashboardScreen extends StatefulWidget {
  const TrainerDashboardScreen({super.key});

  @override
  State<TrainerDashboardScreen> createState() => _TrainerDashboardScreenState();
}

class _TrainerDashboardScreenState extends State<TrainerDashboardScreen> {
  // ── Green theme matching member dashboard ─────────────────────────────────
  static const _green      = Color(BrandHex.accentDeep);
  static const _greenLight = Color(BrandHex.tintLeaf);
  static const _greenDark  = Color(0xFF3a5020);
  static const _greenDeep  = Color(0xFF1e2d10);
  static const _bgPage     = Color(0xFFF5F8F2);
  static const _border     = Color(BrandHex.tint8);

  bool _isLoading = true;
  bool _isAttendanceLoading = false;
  String _searchQuery = '';

  Map<String, dynamic> _stats = {
    'assignedClients': '0',
    'todaySessions': '0',
    'upcomingSessions': '0',
    'completedSessions': '0',
  };

  List<dynamic> _clients = [];
  List<dynamic> _updates = [];
  Map<String, dynamic>? _attendance;
  int _unreadNotifications = 0;

  @override
  void initState() {
    super.initState();
    _fetchAll();
  }

  Future<void> _fetchAll() async {
    setState(() => _isLoading = true);
    await Future.wait([_fetchDashboard(), _fetchAttendance(), _fetchUnreadNotifications()]);
    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _fetchUnreadNotifications() async {
    try {
      final res = await ApiService.get(ApiConstants.notificationsUnreadCount);
      if (res.data['success'] == true && mounted) {
        setState(() => _unreadNotifications = (res.data['data']?['count'] as num?)?.toInt() ?? 0);
      }
    } catch (_) {}
  }

  Future<void> _fetchDashboard() async {
    try {
      final res = await ApiService.get(ApiConstants.nutraTrainerDashboard);
      if (res.data['success'] == true && res.data['data'] != null) {
        final data = res.data['data'];
        if (mounted) {
          setState(() {
            if (data['stats'] != null) {
              _stats = Map<String, dynamic>.from(data['stats']);
            }
            if (data['clients'] is List) {
              _clients = List<dynamic>.from(data['clients']);
            }
            if (data['criticalUpdates'] is List) {
              _updates = List<dynamic>.from(data['criticalUpdates']);
            }
          });
        }
      }
    } catch (_) {}
  }

  Future<void> _fetchAttendance() async {
    try {
      final res = await ApiService.get(ApiConstants.nutraStaffAttendanceStatus);
      final ok = res.data['status'] == 1 || res.data['status'] == true;
      if (ok && mounted) {
        final data = res.data['data'];
        setState(() {
          _attendance = data != null ? Map<String, dynamic>.from(data) : null;
        });
      }
    } catch (_) {}
  }

  Future<void> _handleClockInOut(bool isClockIn, String? orgId) async {
    if (_isAttendanceLoading) return;
    setState(() => _isAttendanceLoading = true);
    try {
      final endpoint = isClockIn
          ? ApiConstants.nutraStaffCheckIn(orgId ?? '')
          : ApiConstants.nutraStaffCheckOut;
      final res = await ApiService.post(endpoint);
      final ok = res.data['status'] == 1 || res.data['status'] == true;
      if (ok && mounted) {
        final data = res.data['data'];
        setState(() {
          _attendance = data != null ? Map<String, dynamic>.from(data) : null;
        });
        _snack(isClockIn ? 'Checked in successfully!' : 'Checked out successfully!');
      } else if (mounted) {
        final msg = res.data['message']?.toString()
            ?? (isClockIn ? 'Check-in failed' : 'Check-out failed');
        _snack(msg, isError: true);
      }
    } catch (e) {
      if (mounted) {
        String msg = isClockIn ? 'Check-in failed' : 'Check-out failed';
        try {
          final resp = (e as dynamic).response?.data;
          if (resp is Map && resp['message'] != null) {
            msg = resp['message'].toString();
          }
        } catch (_) {}
        _snack(msg, isError: true);
      }
    } finally {
      if (mounted) setState(() => _isAttendanceLoading = false);
    }
  }

  void _snack(String msg, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: isError ? Colors.red : _green,
    ));
  }

  String _formatWorkingHours(dynamic hours) {
    if (hours == null) return '0h 0m';
    final total = (double.tryParse(hours.toString()) ?? 0) * 60;
    final h = total ~/ 60;
    final m = total.toInt() % 60;
    return '${h}h ${m}m';
  }

  String _formatClockTime(dynamic raw) {
    final dt = DateTime.tryParse(raw.toString());
    if (dt == null) return '';
    final local = dt.toLocal();
    final h = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final m = local.minute.toString().padLeft(2, '0');
    final suffix = local.hour >= 12 ? 'PM' : 'AM';
    return '$h:$m $suffix';
  }

  List<dynamic> get _filteredClients {
    if (_searchQuery.trim().isEmpty) return _clients;
    final q = _searchQuery.trim().toLowerCase();
    return _clients.where((c) =>
        (c['name']?.toString().toLowerCase() ?? '').contains(q)).toList();
  }

  List<dynamic> get _filteredUpdates {
    if (_searchQuery.trim().isEmpty) return _updates;
    final q = _searchQuery.trim().toLowerCase();
    return _updates.where((u) =>
        (u['client']?.toString().toLowerCase() ?? '').contains(q) ||
        (u['update']?.toString().toLowerCase() ?? '').contains(q)).toList();
  }

  bool get _isSearching => _searchQuery.trim().isNotEmpty;
  int get _totalResults => _filteredClients.length + _filteredUpdates.length;

  void _push(Widget screen) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => screen));

  String get _greeting {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good Morning';
    if (h < 17) return 'Good Afternoon';
    return 'Good Evening';
  }

  String _weekday(int w) => ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][w - 1];
  String _month(int m) => ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][m - 1];

  // ── build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    final auth = Provider.of<AuthProvider>(context);
    final user = auth.nutraUser;
    final name = (user?['name'] ?? user?['fullName'] ?? user?['firstName'] ?? 'Coach').toString();
    final firstName = name.split(' ').first;
    final initials = name.trim().split(' ')
        .map((w) => w.isNotEmpty ? w[0] : '').take(2).join().toUpperCase();
    final orgId = user?['organizationAssigned']?.toString();

    final hasClockIn  = _attendance?['clockIn'] != null;
    final hasClockOut = _attendance?['clockOut'] != null;

    final now = DateTime.now();
    final dateStr = '${_weekday(now.weekday)}, ${_month(now.month)} ${now.day}';

    return DashboardNotificationHost(
      roleOverride: 'trainer',
      onUnreadCountChanged: (count) {
        if (mounted && _unreadNotifications != count) {
          setState(() => _unreadNotifications = count);
        }
      },
      child: Scaffold(
        backgroundColor: _bgPage,
        drawer: const NutraTrainerDrawer(currentRoute: 'Dashboard'),
        bottomNavigationBar: const TrainerBottomNav(activeIndex: -1),
      body: RefreshIndicator(
              onRefresh: _fetchAll,
              color: _green,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  // ── Gradient header (matches member dashboard) ───────────
                  _buildSliverHeader(name, firstName, initials, dateStr),

                  // ── Body ─────────────────────────────────────────────────
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 40),
                    sliver: SliverList(
                      delegate: SliverChildListDelegate([

                        // 1. Welcome + Attendance row
                        _buildWelcomeCard(firstName, orgId, hasClockIn, hasClockOut),
                        const SizedBox(height: 14),

                        // 2. Search bar + result count
                        _buildSearchBar(),
                        const SizedBox(height: 20),

                        // 3. Stats grid (2×2)
                        _buildStatsGrid(),
                        const SizedBox(height: 24),

                        // 4. Members card (2-col grid inside)
                        _buildMembersCard(),
                        const SizedBox(height: 20),

                        // 5. Three action cards
                        _buildThreeActionCards(),
                        const SizedBox(height: 20),

                        // 6. Recent Updates (sidebar card on web)
                        _buildRecentUpdatesCard(),
                        const SizedBox(height: 16),

                        // 7. Tool cards (website sidebar style)
                        _buildToolCard(
                          icon: Icons.water_drop_rounded,
                          iconBg: const Color(0xFFEFF6FF),
                          iconColor: const Color(0xFF3B82F6),
                          tag: 'HYDRATION',
                          title: 'Water Intakes',
                          subtitle: 'Track member hydration progress.',
                          onTap: () => _push(const TrainerMonitoringScreen()),
                        ),
                        const SizedBox(height: 12),
                        _buildToolCard(
                          icon: Icons.directions_run_rounded,
                          iconBg: const Color(0xFFECFDF5),
                          iconColor: const Color(0xFF059669),
                          tag: 'DAILY',
                          title: 'Activity Log',
                          subtitle: 'Steps and calories of your members.',
                          onTap: () => _push(const TrainerActivityLogScreen()),
                        ),
                        const SizedBox(height: 12),
                        _buildToolCard(
                          icon: Icons.fitness_center_rounded,
                          iconBg: _greenLight,
                          iconColor: _green,
                          tag: 'PLANS',
                          title: 'Workout Plans',
                          subtitle: 'Create customized exercise regimens.',
                          onTap: () => _push(const TrainerWorkoutTabsScreen()),
                        ),
                        const SizedBox(height: 12),
                        _buildToolCard(
                          icon: Icons.restaurant_menu_rounded,
                          iconBg: const Color(0xFFFFF7ED),
                          iconColor: const Color(0xFFF59E0B),
                          tag: 'NUTRITION',
                          title: 'Meal Plans & Recipes',
                          subtitle: 'Build nutrition schedules and food guides.',
                          onTap: () => _push(const TrainerMealTabsScreen()),
                        ),
                        const SizedBox(height: 12),
                        _buildToolCard(
                          icon: Icons.monitor_heart_rounded,
                          iconBg: const Color(0xFFFDF2F8),
                          iconColor: const Color(0xFFEC4899),
                          tag: 'LIVE',
                          title: 'Monitoring',
                          subtitle: 'Review real-time water and activity logs.',
                          onTap: () => _push(const TrainerMonitoringScreen()),
                        ),
                      ]),
                    ),
                  ),
                ],
              ),
            ),
      ),
    );
  }

  // ── Sliver gradient header ────────────────────────────────────────────────

  Widget _buildSliverHeader(String name, String firstName, String initials, String dateStr) {
    return SliverAppBar(
      expandedHeight: 180,
      floating: false,
      pinned: true,
      backgroundColor: _greenDeep,
      iconTheme: const IconThemeData(color: Colors.white),
      actions: [
        Stack(clipBehavior: Clip.none, children: [
          IconButton(
            icon: const Icon(Icons.notifications_none_rounded, color: Colors.white70),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const NotificationsScreen(
                drawer: NutraTrainerDrawer(currentRoute: 'Notifications'),
                headerColors: [Color(0xFF1e2d10), Color(BrandHex.accentDeep)],
              )),
            ).then((_) => _fetchAll()),
          ),
          if (_unreadNotifications > 0)
            Positioned(
              right: 6, top: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                constraints: const BoxConstraints(minWidth: 16),
                decoration: BoxDecoration(
                  color: const Color(0xFFe11d48),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: _greenDeep, width: 1.5),
                ),
                child: Text(
                  _unreadNotifications > 99 ? '99+' : '$_unreadNotifications',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w800),
                ),
              ),
            ),
        ]),
        IconButton(
          icon: Icon(Icons.refresh_rounded, color: Colors.white70),
          onPressed: _fetchAll,
        ),
      ],
      title: Text('Trainer Dashboard'.t,
        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
      ),
      flexibleSpace: FlexibleSpaceBar(
        collapseMode: CollapseMode.parallax,
        background: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF1e2d10), Color(0xFF3a5020), Color(BrandHex.accentDeep)],
            ),
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 52, 20, 16),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text(_greeting,
                            style: const TextStyle(
                                fontSize: 12, color: Color(0xFFa3c47a),
                                fontWeight: FontWeight.w600, letterSpacing: 0.3)),
                        const SizedBox(height: 4),
                        Text(name,
                            style: const TextStyle(
                                fontSize: 22, fontWeight: FontWeight.w900, color: Colors.white),
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: const Text('Active Trainer',
                                  style: TextStyle(fontSize: 10, color: Colors.white,
                                      fontWeight: FontWeight.w600)),
                            ),
                            const SizedBox(width: 8),
                            Text(dateStr,
                                style: const TextStyle(fontSize: 11, color: Color(0xFFa3c47a))),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Container(
                    width: 52, height: 52,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withValues(alpha: 0.15),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.3), width: 2),
                    ),
                    child: Center(
                      child: Text(initials.isEmpty ? 'T' : initials,
                          style: const TextStyle(
                              fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ── Welcome + Attendance card ─────────────────────────────────────────────

  Widget _buildWelcomeCard(String firstName, String? orgId, bool hasClockIn, bool hasClockOut) {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Welcome, $firstName',
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: _greenDeep)),
                    SizedBox(height: 4),
                    Text('Manage members and track sessions.'.t,
                        style: TextStyle(fontSize: 12, color: Color(0xFF64748b))),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Action row: Slots | Sessions | Attendance
          Row(
            children: [
              // Slots
              _actionTile(
                icon: Icons.calendar_month_rounded,
                tag: 'SLOTS',
                label: 'Manage',
                bg: const Color(0xFFF8FAFC),
                border: const Color(0xFFE2E8F0),
                iconColor: const Color(0xFF64748b),
                labelColor: _greenDeep,
                onTap: () => _push(const TrainerAvailabilityScreen()),
              ),
              const SizedBox(width: 10),
              // Sessions
              _actionTile(
                icon: Icons.videocam_rounded,
                tag: 'SESSIONS',
                label: 'Open',
                bg: _green,
                iconColor: Colors.white,
                labelColor: Colors.white,
                tagColor: const Color(0xFFc5dfa0),
                onTap: () => _push(const TrainerSessionsScreen()),
              ),
              const SizedBox(width: 10),
              // Attendance
              Expanded(
                flex: 2,
                child: _buildAttendanceTile(hasClockIn, hasClockOut, orgId),
              ),
            ],
          ),

          if (hasClockIn && !hasClockOut && _attendance?['clockIn'] != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: _greenLight,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _border),
              ),
              child: Row(
                children: [
                  Icon(Icons.schedule_rounded, color: _green, size: 14),
                  const SizedBox(width: 8),
                  Text(
                    'Clocked in at ${_formatClockTime(_attendance!['clockIn'])}',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: _greenDark),
                  ),
                ],
              ),
            ),
          ],
          if (hasClockOut && _attendance?['workingHours'] != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.check_circle_rounded, color: Color(0xFF64748B), size: 14),
                  const SizedBox(width: 8),
                  Text(
                    'Shift ended  •  ${_formatWorkingHours(_attendance!['workingHours'])} worked',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _actionTile({
    required IconData icon,
    required String tag,
    required String label,
    required Color bg,
    Color border = Colors.transparent,
    required Color iconColor,
    required Color labelColor,
    Color? tagColor,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: border),
          ),
          child: Column(
            children: [
              Icon(icon, color: iconColor, size: 18),
              const SizedBox(height: 5),
              Text(tag,
                  style: TextStyle(
                      fontSize: 8, fontWeight: FontWeight.bold,
                      color: tagColor ?? labelColor.withValues(alpha: 0.55),
                      letterSpacing: 0.6)),
              Text(label,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: labelColor)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAttendanceTile(bool hasClockIn, bool hasClockOut, String? orgId) {
    if (hasClockOut) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
        decoration: BoxDecoration(
          color: const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(14),
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.verified_rounded, color: Color(0xFF64748B), size: 16),
            SizedBox(width: 6),
            Text('Shift Ended',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
          ],
        ),
      );
    }

    if (hasClockIn) {
      // Show clock-in time + Clock Out button
      return Row(
        children: [
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                children: [
                  const Icon(Icons.schedule_rounded, color: Color(0xFF64748b), size: 16),
                  const SizedBox(height: 4),
                  const Text('STATUS', style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: Color(0xFF94a3b8), letterSpacing: 0.6)),
                  Text(
                    _formatClockTime(_attendance?['clockIn']),
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: _greenDeep),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: GestureDetector(
              onTap: _isAttendanceLoading ? null : () => _handleClockInOut(false, orgId),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                  color: Colors.deepOrange,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [BoxShadow(color: Colors.deepOrange.withValues(alpha: 0.3), blurRadius: 8, offset: const Offset(0, 3))],
                ),
                child: Column(
                  children: [
                    if (_isAttendanceLoading)
                      const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    else ...[
                      const Icon(Icons.logout_rounded, color: Colors.white, size: 16),
                      const SizedBox(height: 4),
                      const Text('SHIFT', style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: Color(0xFFfed7aa), letterSpacing: 0.6)),
                      const Text('Out', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white)),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    }

    // Clock In state
    return GestureDetector(
      onTap: _isAttendanceLoading ? null : () => _handleClockInOut(true, orgId),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _border),
          boxShadow: [BoxShadow(color: _green.withValues(alpha: 0.1), blurRadius: 6, offset: const Offset(0, 2))],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (_isAttendanceLoading)
              const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Color(0xFF059669), strokeWidth: 2))
            else ...[
              const Icon(Icons.login_rounded, color: Color(0xFF059669), size: 16),
              SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('ATTENDANCE'.t,
                      style: TextStyle(fontSize: 7, fontWeight: FontWeight.bold, color: Color(0xFF94a3b8), letterSpacing: 0.6)),
                  Text('Clock In',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: _greenDark)),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ── Search bar ────────────────────────────────────────────────────────────

  Widget _buildSearchBar() {
    return _card(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.search_rounded, color: Color(0xFF94a3b8), size: 18),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  onChanged: (v) => setState(() => _searchQuery = v),
                  style: TextStyle(fontSize: 14, color: _greenDeep),
                  decoration: const InputDecoration(
                    hintText: 'Search by member name or update content...',
                    hintStyle: TextStyle(color: Color(0xFFa0aec0), fontSize: 13),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ),
              if (_searchQuery.isNotEmpty)
                GestureDetector(
                  onTap: () => setState(() => _searchQuery = ''),
                  child: const Icon(Icons.close_rounded, color: Color(0xFFa0aec0), size: 16),
                ),
            ],
          ),
          if (_isSearching) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Container(width: 6, height: 6,
                    decoration: BoxDecoration(color: _green, shape: BoxShape.circle)),
                const SizedBox(width: 8),
                Text(
                  'Showing $_totalResults results for "$_searchQuery"',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: _greenDark),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // ── Stats grid (2×2) ─────────────────────────────────────────────────────

  Widget _buildStatsGrid() {
    final items = [
      _StatItem('Assigned Members', _stats['assignedClients']?.toString() ?? '0',
          Icons.people_rounded, _green, _greenLight, 'Currently active portfolio'),
      _StatItem('Today Sessions', _stats['todaySessions']?.toString() ?? '0',
          Icons.today_rounded, _greenDark, const Color(0xFFd4edaa), 'Scheduled for today'),
      _StatItem('Upcoming Sessions', _stats['upcomingSessions']?.toString() ?? '0',
          Icons.schedule_rounded, const Color(0xFFD97706), const Color(0xFFFEF3C7), 'From tomorrow onward'),
      _StatItem('Completed', _stats['completedSessions']?.toString() ?? '0',
          Icons.military_tech_rounded, const Color(0xFF059669), const Color(0xFFD1FAE5), 'Finished so far'),
    ];
    return Column(
      children: [
        Row(children: [
          Expanded(child: _statCard(items[0])),
          const SizedBox(width: 12),
          Expanded(child: _statCard(items[1])),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: _statCard(items[2])),
          const SizedBox(width: 12),
          Expanded(child: _statCard(items[3])),
        ]),
      ],
    );
  }

  Widget _statCard(_StatItem s) {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: s.iconBg, borderRadius: BorderRadius.circular(10)),
                child: Icon(s.icon, color: s.iconColor, size: 18),
              ),
              Text('Live',
                  style: TextStyle(
                      fontSize: 9, fontWeight: FontWeight.bold,
                      color: _green.withValues(alpha: 0.7), letterSpacing: 0.5)),
            ],
          ),
          const SizedBox(height: 12),
          Text(s.label.toUpperCase(),
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold,
                  color: _greenDark.withValues(alpha: 0.7), letterSpacing: 0.4)),
          const SizedBox(height: 4),
          if (_isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 4),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(color: _green, strokeWidth: 2.2),
              ),
            )
          else
            Text(s.value,
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: _greenDeep)),
          const SizedBox(height: 3),
          Text(s.sub,
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10, color: Color(0xFF94A3B8))),
        ],
      ),
    );
  }

  // ── Members card (2-col grid) ─────────────────────────────────────────────

  Widget _buildMembersCard() {
    final list = _filteredClients;
    return _card(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Padding(
            padding: EdgeInsets.fromLTRB(20, 18, 16, 16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Your Members'.t,
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: _greenDeep)),
                      SizedBox(height: 3),
                      Text('Quick view of your assigned members.'.t,
                          style: TextStyle(fontSize: 12, color: Color(0xFF64748b))),
                    ],
                  ),
                ),
                GestureDetector(
                  onTap: () => _push(const TrainerMembersScreen()),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: _greenLight,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('View All',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: _greenDark)),
                        const SizedBox(width: 4),
                        Icon(Icons.arrow_outward_rounded, size: 12, color: _greenDark),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          const Divider(height: 1, color: Color(BrandHex.tintLeaf)),

          // 2-column grid of member tiles
          Padding(
            padding: const EdgeInsets.all(16),
            child: _isLoading && list.isEmpty
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 28),
                    child: Center(
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(color: _green, strokeWidth: 2.2),
                      ),
                    ),
                  )
                : list.isEmpty
                ? Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 32),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFE2E8F0), style: BorderStyle.solid),
                    ),
                    child: Center(
                      child: Text(
                        _isSearching ? 'No matches found.' : 'No members found.',
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold,
                            color: Color(0xFF94a3b8), letterSpacing: 0.5),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childAspectRatio: 1.8,
                    ),
                    itemCount: list.length,
                    itemBuilder: (_, i) {
                      final c = list[i];
                      final initial = c['name']?.toString().isNotEmpty == true
                          ? c['name'][0].toUpperCase() : 'M';
                      return GestureDetector(
                        onTap: () => _push(const TrainerMembersScreen()),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: _border),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 38, height: 38,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [_green, _greenDark],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Center(
                                  child: Text(initial,
                                      style: const TextStyle(color: Colors.white,
                                          fontWeight: FontWeight.bold, fontSize: 15)),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(c['name']?.toString() ?? 'Member',
                                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: _greenDeep),
                                        maxLines: 1, overflow: TextOverflow.ellipsis),
                                    Text('BMI ${c['bmi'] ?? 'N/A'}',
                                        style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold,
                                            color: Color(0xFF94a3b8), letterSpacing: 0.4)),
                                    const SizedBox(height: 2),
                                    Text((c['goal']?.toString() ?? 'ON TRACK').toUpperCase(),
                                        style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold,
                                            color: _green, letterSpacing: 0.4)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  // ── Three action cards ────────────────────────────────────────────────────

  Widget _buildThreeActionCards() {
    return Column(
      children: [
        // Workout Planning — green gradient (website: teal full card)
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF3a5020), Color(BrandHex.accentDeep)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(18),
            boxShadow: [BoxShadow(color: _green.withValues(alpha: 0.25), blurRadius: 12, offset: const Offset(0, 5))],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.fitness_center_rounded, color: Colors.white, size: 22),
              ),
              const SizedBox(height: 12),
              const Text('Workout Planning',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white)),
              SizedBox(height: 6),
              Text('Create and review plans for your members.'.t,
                  style: TextStyle(fontSize: 12, color: Color(0xFFc5dfa0), height: 1.4)),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => _push(const TrainerMembersScreen()),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: _green,
                    padding: EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    elevation: 0,
                  ),
                  child: Text('Open Members'.t,
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Session Planning + Transformations
        Row(
          children: [
            Expanded(
              child: _card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.calendar_today_rounded, color: _green, size: 22),
                    const SizedBox(height: 12),
                    Text('Session Planning',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: _greenDeep)),
                    const SizedBox(height: 4),
                    const Text('Manage your slots and session lists.',
                        style: TextStyle(fontSize: 11, color: Color(0xFF64748B), height: 1.3)),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => _push(const TrainerAvailabilityScreen()),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: _greenDark,
                              side: BorderSide(color: _border),
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                            ),
                            child: const Text('Slots',
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: () => _push(const TrainerSessionsScreen()),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _green,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                              elevation: 0,
                            ),
                            child: const Text('Open',
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: _greenLight,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: _border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.auto_awesome_rounded, color: _greenDark, size: 22),
                    const SizedBox(height: 12),
                    Text('Transformations',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: _greenDeep)),
                    SizedBox(height: 4),
                    Text('Upload and share member success stories.'.t,
                        style: TextStyle(fontSize: 11, color: Color(0xFF64748B), height: 1.3)),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () => _push(const TrainerTransformationsScreen()),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _green,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                          elevation: 0,
                        ),
                        child: const Text('Manage Stories',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ── Recent Updates card (website sidebar style) ───────────────────────────

  Widget _buildRecentUpdatesCard() {
    final list = _filteredUpdates;
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: _greenLight,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _border),
                ),
                child: Icon(Icons.list_alt_rounded, size: 16, color: _green),
              ),
              SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Recent Updates',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: _greenDeep)),
                  Text('Latest notes from members.'.t,
                      style: TextStyle(fontSize: 11, color: Color(0xFF64748b))),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),

          if (_isLoading && list.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(color: _green, strokeWidth: 2.2),
                ),
              ),
            )
          else if (list.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 28),
              decoration: BoxDecoration(
                color: _greenLight.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Center(
                child: Text(
                  _isSearching ? 'No updates match your search.' : 'No recent updates.',
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold,
                      color: Color(0xFF94a3b8), letterSpacing: 0.4),
                ),
              ),
            )
          else
            ...list.map((u) => Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _border),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 36, height: 36,
                    decoration: BoxDecoration(
                        color: _greenLight, borderRadius: BorderRadius.circular(10)),
                    child: Center(
                        child: Text(u['mood']?.toString() ?? '💬',
                            style: const TextStyle(fontSize: 18))),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: Text(u['client']?.toString() ?? 'Member',
                                  style: TextStyle(fontWeight: FontWeight.bold,
                                      fontSize: 13, color: _greenDeep),
                                  overflow: TextOverflow.ellipsis),
                            ),
                            Text(u['time']?.toString() ?? '',
                                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold,
                                    color: Color(0xFF94a3b8))),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(u['update']?.toString() ?? '',
                            style: const TextStyle(fontSize: 12, height: 1.4,
                                color: Color(0xFF475569))),
                      ],
                    ),
                  ),
                ],
              ),
            )),

          const SizedBox(height: 4),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => _push(const TrainerUpdatesScreen()),
              style: ElevatedButton.styleFrom(
                backgroundColor: _green,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                elevation: 0,
              ),
              child: const Text('View All',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
            ),
          ),
        ],
      ),
    );
  }

  // ── Tool card (website sidebar card style) ────────────────────────────────

  Widget _buildToolCard({
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String tag,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: _card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(10)),
                  child: Icon(icon, color: iconColor, size: 20),
                ),
                Text(tag,
                    style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold,
                        color: Color(0xFF94a3b8), letterSpacing: 0.6)),
              ],
            ),
            const SizedBox(height: 14),
            Text(title,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: _greenDeep)),
            const SizedBox(height: 4),
            Text(subtitle, style: const TextStyle(fontSize: 12, color: Color(0xFF64748b))),
          ],
        ),
      ),
    );
  }

  // ── Shared card wrapper ───────────────────────────────────────────────────

  Widget _card({required Widget child, EdgeInsetsGeometry? padding}) {
    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border),
        boxShadow: [
          BoxShadow(color: _green.withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, 4)),
        ],
      ),
      child: child,
    );
  }
}

// ── Data models ───────────────────────────────────────────────────────────────

class _StatItem {
  final String label, value, sub;
  final IconData icon;
  final Color iconColor, iconBg;
  const _StatItem(this.label, this.value, this.icon, this.iconColor, this.iconBg, this.sub);
}
