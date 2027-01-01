import 'package:nutraite/core/brand/brand.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';

import '../../core/constants/api_constants.dart';
import '../../core/services/api_service.dart';
import '../../core/providers/auth_provider.dart';
import '../nutra_member/sessions/appointment_provider_helpers.dart';
import '../nutra_member/sessions/sessions_theme.dart';
import '../video_call/in_app_video_call_screen.dart';
import '../video_call/video_call_links.dart';
import 'admin_navigation.dart';
import 'calendar/calendar_api.dart';
import 'calendar/calendar_tab.dart';
import 'ui/admin_ui.dart';
import 'package:nutraite/core/extensions/string_extension.dart';

// Shared admin palette (Patients module): forest green primary, sage surfaces.
const _teal = AdminTokens.olive;
const _tealLight = AdminTokens.oliveSoft;
const _red = AdminTokens.error;
const _amber = AdminTokens.warning;

class AdminSessionsScreen extends StatefulWidget {
  const AdminSessionsScreen({
    super.key,
    this.calendarApi = const CalendarApi(),
    this.initialTab = 0,
  });

  /// Data source for the Calendar tab (overridable in tests).
  final CalendarApi calendarApi;
  final int initialTab;

  @override
  State<AdminSessionsScreen> createState() => _AdminSessionsScreenState();
}

class _AdminSessionsScreenState extends State<AdminSessionsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tab;
  final _sessionsKey = GlobalKey<_SessionsTabState>();
  final _appointmentsKey = GlobalKey<_AppointmentsTabState>();
  final _calendarReload = ValueNotifier<int>(0);
  int _lastTab = 0;

  @override
  void initState() {
    super.initState();
    final safeInitial = widget.initialTab.clamp(0, 2);
    _lastTab = safeInitial;
    _tab = TabController(length: 3, vsync: this, initialIndex: safeInitial);
    _tab.addListener(() {
      // Re-read events when returning to the calendar, so sessions scheduled
      // or appointments accepted in the other tabs show up.
      if (_tab.index == 2 && _lastTab != 2) _calendarReload.value++;
      _lastTab = _tab.index;
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tab.dispose();
    _calendarReload.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    return Scaffold(
      backgroundColor: AdminTokens.background,
      appBar: AppBar(
        title: const Text(
          'Sessions & Calendar',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        backgroundColor: AdminTokens.olive,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            tooltip: 'Refresh',
            onPressed: () {
              if (_tab.index == 2) {
                _calendarReload.value++;
              } else if (_tab.index == 0) {
                _sessionsKey.currentState?._fetchSessions();
                _sessionsKey.currentState?._fetchEntities();
              } else {
                _appointmentsKey.currentState?._fetchRequests();
              }
            },
          ),
        ],
        bottom: TabBar(
          controller: _tab,
          indicatorColor: Colors.white,
          indicatorWeight: 3,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white60,
          labelStyle: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 13,
          ),
          tabs: const [
            Tab(
              icon: Icon(Icons.video_camera_front_outlined, size: 18),
              text: 'Sessions',
            ),
            Tab(
              icon: Icon(Icons.event_available_outlined, size: 18),
              text: 'Appointments',
            ),
            Tab(
              icon: Icon(Icons.calendar_month_outlined, size: 18),
              text: 'Calendar',
            ),
          ],
        ),
      ),
      drawer: const NutraAdminDrawer(currentRoute: 'Sessions & Calendar'),
      floatingActionButton: _tab.index == 0
          ? FloatingActionButton.extended(
              backgroundColor: _teal,
              icon: const Icon(
                Icons.calendar_month_rounded,
                color: Colors.white,
              ),
              label: const Text(
                'Schedule New',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
              onPressed: () =>
                  _sessionsKey.currentState?._showCreateOrEditSessionModal(),
            )
          : null,
      body: TabBarView(
        controller: _tab,
        children: [
          _SessionsTab(key: _sessionsKey),
          _AppointmentsTab(key: _appointmentsKey),
          CalendarTab(api: widget.calendarApi, reload: _calendarReload),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Sessions tab
// ─────────────────────────────────────────────────────────────────────────────
class _SessionsTab extends StatefulWidget {
  const _SessionsTab({super.key});

  @override
  State<_SessionsTab> createState() => _SessionsTabState();
}

class _SessionsTabState extends State<_SessionsTab> {
  bool _isLoading = true;
  String _searchQuery = '';
  List<dynamic> _sessions = [];
  List<dynamic> _trainers = [];
  List<dynamic> _members = [];
  bool _isFetchingEntities = false;
  final Set<String> _joiningSessionIds = <String>{};

  // Active tab: 0 = Upcoming & Active, 1 = Past Sessions
  int _activeTab = 0;

  // Live clock — updated every 30s so status recalculates
  DateTime _currentTime = DateTime.now();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _fetchSessions();
    _fetchEntities();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() => _currentTime = DateTime.now());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  // ── API ──────────────────────────────────────────────────────────────────

  Future<void> _fetchSessions() async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiService.get(ApiConstants.nutraAdminSessions);
      if (res.data['data'] is List) {
        _sessions = List<dynamic>.from(res.data['data']);
      }
    } catch (e) {
      debugPrint('Admin sessions fetch error: $e');
    }
    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _fetchEntities() async {
    setState(() => _isFetchingEntities = true);
    try {
      final results = await Future.wait([
        ApiService.get(ApiConstants.nutraTrainers),
        ApiService.get(ApiConstants.nutraAdminMembers),
      ]);
      if (results[0].data['data'] is List) {
        _trainers = List<dynamic>.from(results[0].data['data']);
      }
      if (results[1].data['data'] is List) {
        _members = List<dynamic>.from(results[1].data['data']);
      }
    } catch (e) {
      debugPrint('Trainers/members fetch error: $e');
    }
    if (mounted) setState(() => _isFetchingEntities = false);
  }

  Future<void> _handleDelete(String id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: _red, size: 22),
            SizedBox(width: 8),
            Text(
              'Delete Session?',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: const Text(
          'Are you sure you want to delete this session? This action cannot be undone.',
          style: TextStyle(fontSize: 14, color: AdminTokens.sub),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text(
              'Cancel',
              style: TextStyle(color: AdminTokens.sub),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _red,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Delete',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      final res = await ApiService.delete(
        ApiConstants.nutraTrainerSessionDelete(id),
      );
      if (res.data['success'] == true && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Session deleted successfully'),
            backgroundColor: _teal,
          ),
        );
        _fetchSessions();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to delete session'),
            backgroundColor: _red,
          ),
        );
      }
      debugPrint('Delete session error: $e');
    }
  }

  Future<void> _handleStartMeeting(dynamic session) async {
    final sessionId = (session['id'] ?? session['_id'] ?? '').toString().trim();
    if (sessionId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Invalid session ID'),
          backgroundColor: _red,
        ),
      );
      return;
    }
    if (_joiningSessionIds.contains(sessionId)) return;
    setState(() => _joiningSessionIds.add(sessionId));

    try {
      final res = await ApiService.post(
        ApiConstants.nutraTrainerSessionJoin,
        data: {'sessionId': sessionId},
      );
      if (res.data is Map && res.data['success'] == true) {
        final url = resolveSessionVideoCallUrl(
          sessionId,
          responseData: res.data,
          isAppointment: false,
        );
        if (url.isEmpty) {
          throw Exception('No meeting URL returned from server');
        }
        if (!mounted) return;
        setState(() => _joiningSessionIds.remove(sessionId));
        final title = (session['title'] ?? 'Video Call').toString();
        if (isInAppVideoCallUrl(url)) {
          // Nutricare call room: open inside the app with the current
          // admin session (no browser, no second login).
          await openInAppVideoCall(context, url: url, title: title);
          if (mounted) _fetchSessions();
          return;
        }
        final opened = await launchVideoCallUrl(
          context,
          url: url,
          title: title,
        );
        if (opened) {
          if (mounted) _fetchSessions();
        } else {
          throw Exception('Could not open meeting URL');
        }
      } else {
        final msg = res.data is Map ? res.data['message']?.toString() : null;
        throw Exception(
          (msg != null && msg.isNotEmpty) ? msg : 'Failed to join session',
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Could not launch meeting room: ${SessionsTheme.extractErrorMessage(e, fallback: 'Unable to join call')}',
            ),
            backgroundColor: _red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _joiningSessionIds.remove(sessionId));
    }
  }

  // ── Status helpers (mirror web logic exactly) ─────────────────────────────

  String _effectiveStatus(dynamic session) {
    String raw = (session['status'] ?? '').toString().toUpperCase();
    final endTime = DateTime.tryParse(session['endTime']?.toString() ?? '');
    final startTime = DateTime.tryParse(session['startTime']?.toString() ?? '');

    if (endTime != null &&
        endTime.isBefore(_currentTime) &&
        raw != 'CANCELLED' &&
        raw != 'NO_SHOW') {
      return 'COMPLETED';
    }

    if (raw == 'ACTIVE') {
      final isNearStart =
          startTime != null &&
          startTime.isBefore(_currentTime.add(const Duration(minutes: 15)));
      if (!isNearStart) return 'SCHEDULED';
    }

    return raw;
  }

  bool _isTimeToStart(dynamic session) {
    final startTime = DateTime.tryParse(session['startTime']?.toString() ?? '');
    if (startTime == null) return false;
    return startTime.isBefore(_currentTime.add(const Duration(minutes: 15)));
  }

  int _durationMinutes(dynamic session) {
    final start = DateTime.tryParse(session['startTime']?.toString() ?? '');
    if (start == null) return 0;
    DateTime? end;
    final status = _effectiveStatus(session);
    if (status == 'COMPLETED' && session['endedAt'] != null) {
      end = DateTime.tryParse(session['endedAt'].toString());
    }
    end ??= DateTime.tryParse(session['endTime']?.toString() ?? '');
    if (end == null) return 0;
    return end.difference(start).inMinutes.clamp(0, 9999);
  }

  // ── Filtered + sorted lists ───────────────────────────────────────────────

  List<dynamic> get _filteredSessions {
    if (_searchQuery.trim().isEmpty) return _sessions;
    final q = _searchQuery.trim().toLowerCase();
    return _sessions
        .where(
          (s) =>
              (s['title']?.toString().toLowerCase() ?? '').contains(q) ||
              (s['trainer']?.toString().toLowerCase() ?? '').contains(q) ||
              (s['member']?.toString().toLowerCase() ?? '').contains(q),
        )
        .toList();
  }

  List<dynamic> get _upcomingSessions {
    final list = _filteredSessions.where((s) {
      final status = _effectiveStatus(s);
      return status == 'SCHEDULED' ||
          status == 'CONFIRMED' ||
          status == 'ACTIVE';
    }).toList();

    list.sort((a, b) {
      final aStatus = _effectiveStatus(a);
      final bStatus = _effectiveStatus(b);
      if (aStatus == 'ACTIVE' && bStatus != 'ACTIVE') return -1;
      if (bStatus == 'ACTIVE' && aStatus != 'ACTIVE') return 1;
      final aTime =
          DateTime.tryParse(a['startTime']?.toString() ?? '') ?? DateTime(0);
      final bTime =
          DateTime.tryParse(b['startTime']?.toString() ?? '') ?? DateTime(0);
      return aTime.compareTo(bTime);
    });
    return list;
  }

  List<dynamic> get _pastSessions {
    final list = _filteredSessions.where((s) {
      final status = _effectiveStatus(s);
      return status == 'COMPLETED' ||
          status == 'CANCELLED' ||
          status == 'NO_SHOW';
    }).toList();

    list.sort((a, b) {
      final aTime =
          DateTime.tryParse(a['startTime']?.toString() ?? '') ?? DateTime(0);
      final bTime =
          DateTime.tryParse(b['startTime']?.toString() ?? '') ?? DateTime(0);
      return bTime.compareTo(aTime);
    });
    return list;
  }

  int get _upcomingCount => _sessions.where((s) {
    final st = _effectiveStatus(s);
    return st == 'SCHEDULED' || st == 'CONFIRMED' || st == 'ACTIVE';
  }).length;

  int get _finishedCount =>
      _sessions.where((s) => _effectiveStatus(s) == 'COMPLETED').length;

  // ── Modals ────────────────────────────────────────────────────────────────

  void _showSessionDetailModal(dynamic session) {
    final status = _effectiveStatus(session);
    final dur = _durationMinutes(session);
    final canJoin =
        status == 'SCHEDULED' || status == 'CONFIRMED' || status == 'ACTIVE';

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        insetPadding: const EdgeInsets.all(20),
        child: Container(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Session Details',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: AdminTokens.text,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.close_rounded,
                      color: AdminTokens.sub,
                    ),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AdminTokens.background,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AdminTokens.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      session['title']?.toString() ?? 'Session',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AdminTokens.text,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(
                          Icons.access_time_rounded,
                          size: 14,
                          color: _teal,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '${session['timeString'] ?? session['time'] ?? ''}${dur > 0 ? '  •  $dur min${status == 'COMPLETED' ? ' (actual)' : ''}' : ''}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AdminTokens.sub,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(
                          Icons.videocam_rounded,
                          size: 14,
                          color: _teal,
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: _tealLight,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            session['type']?.toString().toUpperCase() ??
                                'COACHING',
                            style: const TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                              color: _teal,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _statusChip(status),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'ASSIGNED TRAINER',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  color: AdminTokens.muted,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: AdminTokens.background),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: const BoxDecoration(
                        color: _tealLight,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.person_rounded,
                        color: _teal,
                        size: 16,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        session['trainer']?.toString().isNotEmpty == true
                            ? session['trainer'].toString()
                            : 'Unassigned',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: AdminTokens.sub,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: 16),
              Text(
                'ASSIGNED MEMBERS'.t,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  color: AdminTokens.muted,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 180),
                child: SingleChildScrollView(
                  child: Column(
                    children: (session['member']?.toString().split(',') ?? [])
                        .map<Widget>((m) {
                          if (m.trim().isEmpty) return const SizedBox.shrink();
                          return Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              border: Border.all(color: AdminTokens.background),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: const BoxDecoration(
                                    color: AdminTokens.background,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.groups_rounded,
                                    color: AdminTokens.sub,
                                    size: 16,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    m.trim(),
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                      color: AdminTokens.sub,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          );
                        })
                        .toList(),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  if (canJoin) ...[
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _handleStartMeeting(session);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _teal,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        icon: const Icon(Icons.video_call_rounded),
                        label: Text(
                          status == 'ACTIVE' ? 'Join Meeting' : 'Start Meeting',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        side: const BorderSide(color: AdminTokens.border),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: const Text(
                        'Close',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: AdminTokens.sub,
                        ),
                      ),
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

  void _showCreateOrEditSessionModal([dynamic session]) {
    final bool isEdit = session != null;
    final titleCtrl = TextEditingController(
      text: isEdit ? session['title']?.toString() : 'Nutrition Consultation',
    );
    String selectedType = isEdit
        ? (session['type']?.toString() ?? 'Consultation')
        : 'Consultation';
    String selectedTrainerId = isEdit
        ? (session['trainerId']?.toString() ?? '')
        : '';
    DateTime? startTime = isEdit && session['startTime'] != null
        ? DateTime.tryParse(session['startTime'].toString())
        : null;
    DateTime? endTime = isEdit && session['endTime'] != null
        ? DateTime.tryParse(session['endTime'].toString())
        : null;
    List<String> selectedMemberIds = [];
    if (isEdit && session['memberIds'] is List) {
      selectedMemberIds = List<String>.from(
        session['memberIds'].map((id) => id.toString()),
      );
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          Future<DateTime?> pickDateTime(DateTime? initial) async {
            final date = await showDatePicker(
              context: ctx,
              initialDate: initial ?? DateTime.now(),
              firstDate: DateTime.now().subtract(const Duration(days: 30)),
              lastDate: DateTime.now().add(const Duration(days: 365)),
              builder: (c, child) => Theme(
                data: ThemeData.light().copyWith(
                  colorScheme: const ColorScheme.light(
                    primary: _teal,
                    onPrimary: Colors.white,
                    onSurface: AdminTokens.text,
                  ),
                ),
                child: child!,
              ),
            );
            if (date == null || !ctx.mounted) return null;
            final time = await showTimePicker(
              context: ctx,
              initialTime: TimeOfDay.fromDateTime(initial ?? DateTime.now()),
              builder: (c, child) => Theme(
                data: ThemeData.light().copyWith(
                  colorScheme: const ColorScheme.light(
                    primary: _teal,
                    onPrimary: Colors.white,
                    onSurface: AdminTokens.text,
                  ),
                ),
                child: child!,
              ),
            );
            if (time == null) return null;
            return DateTime(
              date.year,
              date.month,
              date.day,
              time.hour,
              time.minute,
            );
          }

          Future<void> saveSession() async {
            if (titleCtrl.text.trim().isEmpty) {
              ScaffoldMessenger.of(ctx).showSnackBar(
                const SnackBar(
                  content: Text('Please enter a session title'),
                  backgroundColor: _amber,
                ),
              );
              return;
            }
            if (startTime == null || endTime == null) {
              ScaffoldMessenger.of(ctx).showSnackBar(
                const SnackBar(
                  content: Text('Please select both start and end times'),
                  backgroundColor: _amber,
                ),
              );
              return;
            }
            if (endTime!.isBefore(startTime!) ||
                endTime!.isAtSameMomentAs(startTime!)) {
              ScaffoldMessenger.of(ctx).showSnackBar(
                const SnackBar(
                  content: Text('End time must be after start time'),
                  backgroundColor: _red,
                ),
              );
              return;
            }

            final payload = {
              'title': titleCtrl.text.trim(),
              'type': selectedType,
              'trainerId': selectedTrainerId,
              'memberIds': selectedMemberIds,
              'startTime': startTime!.toIso8601String(),
              'endTime': endTime!.toIso8601String(),
            };

            setModalState(() => _isLoading = true);
            try {
              final res = isEdit
                  ? await ApiService.put(
                      ApiConstants.nutraSessionUpdate(
                        session['id']?.toString() ??
                            session['_id']?.toString() ??
                            '',
                      ),
                      data: payload,
                    )
                  : await ApiService.post(
                      ApiConstants.nutraSessionBook,
                      data: payload,
                    );

              if (res.data['success'] == true && ctx.mounted) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  SnackBar(
                    content: Text(
                      isEdit ? 'Session updated!' : 'Session scheduled!',
                    ),
                    backgroundColor: _teal,
                  ),
                );
                Navigator.pop(ctx);
                _fetchSessions();
              } else if (ctx.mounted) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  SnackBar(
                    content: Text(
                      res.data['message']?.toString() ??
                          'Failed to save session',
                    ),
                    backgroundColor: _red,
                  ),
                );
              }
            } catch (e) {
              if (ctx.mounted) {
                final msg = e.toString().contains('409')
                    ? 'This trainer already has another session during that time. Please choose a different slot.'
                    : 'Failed to save session.';
                ScaffoldMessenger.of(ctx).showSnackBar(
                  SnackBar(content: Text(msg), backgroundColor: _red),
                );
              }
            } finally {
              if (ctx.mounted) setModalState(() => _isLoading = false);
            }
          }

          return Container(
            padding: EdgeInsets.only(
              left: 24,
              right: 24,
              top: 28,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 28,
            ),
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.9,
            ),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: const BoxDecoration(
                                color: _tealLight,
                                borderRadius: BorderRadius.all(
                                  Radius.circular(12),
                                ),
                              ),
                              child: const Icon(
                                Icons.calendar_today_rounded,
                                color: _teal,
                                size: 24,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    isEdit
                                        ? 'Edit Session'
                                        : 'Schedule New Session',
                                    style: const TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold,
                                      color: AdminTokens.text,
                                    ),
                                  ),
                                  const Text(
                                    'Set up individual or group coaching call',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: AdminTokens.sub,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.close_rounded,
                          color: AdminTokens.sub,
                        ),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // Title
                  _modalLabel('SESSION TITLE'),
                  const SizedBox(height: 8),
                  TextField(
                    controller: titleCtrl,
                    style: const TextStyle(
                      fontSize: 14,
                      color: AdminTokens.text,
                    ),
                    decoration: _modalInputDecoration('Enter session topic...'),
                  ),
                  const SizedBox(height: 20),

                  // Type + Trainer
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _modalLabel('SESSION TYPE'),
                            const SizedBox(height: 8),
                            AdminSelectField<String>(
                              key: const ValueKey('session_type_dropdown'),
                              value: selectedType,
                              fill: AdminTokens.background,
                              options: const [
                                AdminOption(
                                  'Consultation',
                                  'Consultation',
                                  icon: Icons.forum_outlined,
                                ),
                                AdminOption(
                                  'Assessment',
                                  'Assessment',
                                  icon: Icons.assignment_outlined,
                                ),
                                AdminOption(
                                  'Check-in',
                                  'Check-in',
                                  icon: Icons.how_to_reg_outlined,
                                ),
                                AdminOption(
                                  'Other',
                                  'Other',
                                  icon: Icons.more_horiz_rounded,
                                ),
                              ],
                              onChanged: (val) =>
                                  setModalState(() => selectedType = val),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _modalLabel('ASSIGN TRAINER'),
                            const SizedBox(height: 8),
                            AdminSelectField<String>(
                              key: const ValueKey('session_trainer_dropdown'),
                              value: selectedTrainerId.isEmpty
                                  ? null
                                  : selectedTrainerId,
                              hint: 'Select Trainer',
                              fill: AdminTokens.background,
                              options: [
                                for (final t in _trainers)
                                  AdminOption(
                                    (t['user']?['_id'] ??
                                            t['id'] ??
                                            t['_id'] ??
                                            '')
                                        .toString(),
                                    t['name']?.toString() ?? 'Trainer',
                                    icon: Icons.person_outline_rounded,
                                  ),
                              ],
                              onChanged: (val) =>
                                  setModalState(() => selectedTrainerId = val),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Start Time
                  _modalLabel('START TIME'),
                  const SizedBox(height: 8),
                  _datetimeTile(
                    icon: Icons.calendar_month_rounded,
                    text: startTime == null
                        ? 'Choose start date & time'
                        : DateFormat(
                            'EEE, MMM d, yyyy  –  hh:mm a',
                          ).format(startTime!),
                    isEmpty: startTime == null,
                    onTap: () async {
                      final p = await pickDateTime(startTime);
                      if (p != null) setModalState(() => startTime = p);
                    },
                  ),
                  const SizedBox(height: 20),

                  // End Time
                  _modalLabel('END TIME'),
                  const SizedBox(height: 8),
                  _datetimeTile(
                    icon: Icons.access_time_rounded,
                    text: endTime == null
                        ? 'Choose end date & time'
                        : DateFormat(
                            'EEE, MMM d, yyyy  –  hh:mm a',
                          ).format(endTime!),
                    isEmpty: endTime == null,
                    onTap: () async {
                      final p = await pickDateTime(endTime);
                      if (p != null) setModalState(() => endTime = p);
                    },
                  ),
                  const SizedBox(height: 20),

                  // Members
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _modalLabel(
                        'ASSIGN MEMBERS (${selectedMemberIds.length})',
                      ),
                      if (selectedMemberIds.isNotEmpty)
                        TextButton(
                          onPressed: () =>
                              setModalState(() => selectedMemberIds.clear()),
                          child: const Text(
                            'Clear All',
                            style: TextStyle(
                              fontSize: 11,
                              color: _red,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                    ],
                  ),
                  SizedBox(height: 4),
                  Text(
                    'If multiple members are selected, this becomes a Group Coaching session.'
                        .t,
                    style: TextStyle(fontSize: 11, color: AdminTokens.warning),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    height: 190,
                    decoration: BoxDecoration(
                      color: AdminTokens.background,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AdminTokens.border),
                    ),
                    child: _isFetchingEntities
                        ? const Center(
                            child: CircularProgressIndicator(color: _teal),
                          )
                        : _members.isEmpty
                        ? Center(
                            child: Text(
                              'No members found'.t,
                              style: TextStyle(
                                color: AdminTokens.muted,
                                fontSize: 13,
                              ),
                            ),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.all(8),
                            itemCount: _members.length,
                            itemBuilder: (context, idx) {
                              final member = _members[idx];
                              final uid =
                                  (member['user']?['_id'] ??
                                          member['id'] ??
                                          member['_id'] ??
                                          '')
                                      .toString();
                              final name = (member['name'] ?? 'Member')
                                  .toString();
                              final phone =
                                  (member['mobileNumber'] ??
                                          member['phone'] ??
                                          '')
                                      .toString();
                              final isSelected = selectedMemberIds.contains(
                                uid,
                              );
                              return InkWell(
                                onTap: () => setModalState(() {
                                  if (isSelected) {
                                    selectedMemberIds.remove(uid);
                                  } else {
                                    selectedMemberIds.add(uid);
                                  }
                                }),
                                child: Container(
                                  margin: const EdgeInsets.only(bottom: 6),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? _tealLight
                                        : Colors.white,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: isSelected
                                          ? AdminTokens.oliveSoft
                                          : AdminTokens.background,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      CircleAvatar(
                                        radius: 14,
                                        backgroundColor: isSelected
                                            ? _teal
                                            : AdminTokens.background,
                                        child: Text(
                                          name.isNotEmpty
                                              ? name[0].toUpperCase()
                                              : 'M',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: isSelected
                                                ? Colors.white
                                                : AdminTokens.sub,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              name,
                                              style: const TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.bold,
                                                color: AdminTokens.sub,
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            if (phone.isNotEmpty)
                                              Text(
                                                phone,
                                                style: const TextStyle(
                                                  fontSize: 10,
                                                  color: AdminTokens.muted,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                      Icon(
                                        isSelected
                                            ? Icons.check_circle_rounded
                                            : Icons.radio_button_off_rounded,
                                        color: isSelected
                                            ? _teal
                                            : AdminTokens.muted,
                                        size: 20,
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                  const SizedBox(height: 28),

                  // Save
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: saveSession,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _teal,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 18),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                      icon: const Icon(
                        Icons.check_circle_outline_rounded,
                        size: 20,
                      ),
                      label: Text(
                        isEdit ? 'Update Session' : 'Schedule Session',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final u = auth.nutraUser;
    final currentUserId = (u?['_id'] ?? u?['id'] ?? '').toString();

    final upcoming = _upcomingSessions;
    final past = _pastSessions;
    final activeList = _activeTab == 0 ? upcoming : past;

    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: _teal));
    }

    return RefreshIndicator(
      onRefresh: () async {
        await _fetchSessions();
        await _fetchEntities();
      },
      color: _teal,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 100),
        children: [
          // Header card
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AdminTokens.border),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AdminTokens.oliveSoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.event_note_rounded,
                    color: _teal,
                    size: 26,
                  ),
                ),
                SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Organization Sessions'.t,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: AdminTokens.text,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Manage all member consultations and trainer schedules.'
                            .t,
                        style: TextStyle(
                          color: AdminTokens.muted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                Column(
                  children: [
                    _counterPill(
                      'UPCOMING',
                      _upcomingCount.toString(),
                      _teal,
                      _tealLight,
                    ),
                    const SizedBox(height: 6),
                    _counterPill(
                      'FINISHED',
                      _finishedCount.toString(),
                      AdminTokens.text,
                      AdminTokens.background,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Search
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AdminTokens.border),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.search_rounded,
                  color: AdminTokens.muted,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    onChanged: (v) => setState(() => _searchQuery = v),
                    style: const TextStyle(
                      fontSize: 14,
                      color: AdminTokens.text,
                    ),
                    decoration: const InputDecoration(
                      hintText: 'Search by title, trainer or member...',
                      hintStyle: TextStyle(
                        color: AdminTokens.muted,
                        fontSize: 13,
                      ),
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
                if (_searchQuery.isNotEmpty)
                  IconButton(
                    icon: const Icon(
                      Icons.close_rounded,
                      color: AdminTokens.muted,
                      size: 16,
                    ),
                    onPressed: () => setState(() => _searchQuery = ''),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Tabs
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AdminTokens.border),
            ),
            child: Row(
              children: [
                _tabBtn(
                  0,
                  Icons.calendar_today_rounded,
                  'Upcoming & Active',
                  upcoming.length,
                ),
                const SizedBox(width: 4),
                _tabBtn(1, Icons.history_rounded, 'Past Sessions', past.length),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Session list
          if (activeList.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 56),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AdminTokens.border),
              ),
              child: Center(
                child: Column(
                  children: [
                    Icon(
                      _activeTab == 0
                          ? Icons.calendar_today_rounded
                          : Icons.history_rounded,
                      size: 48,
                      color: AdminTokens.muted,
                    ),
                    const SizedBox(height: 14),
                    Text(
                      _activeTab == 0
                          ? (_searchQuery.isNotEmpty
                                ? 'No sessions match your search.'
                                : 'No Upcoming Sessions')
                          : (_searchQuery.isNotEmpty
                                ? 'No sessions match your search.'
                                : 'No Past Sessions'),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: AdminTokens.muted,
                      ),
                    ),
                    if (_activeTab == 0 && _searchQuery.isEmpty) ...[
                      const SizedBox(height: 8),
                      const Text(
                        'Tap "Schedule New" to get started.',
                        style: TextStyle(
                          fontSize: 12,
                          color: AdminTokens.muted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            )
          else
            ...activeList.map(
              (s) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _buildSessionCard(s, currentUserId),
              ),
            ),
        ],
      ),
    );
  }

  // ── Session card ─────────────────────────────────────────────────────────

  Widget _buildSessionCard(dynamic s, String currentUserId) {
    final status = _effectiveStatus(s);
    final isActive = status == 'ACTIVE';
    final isCompleted = status == 'COMPLETED';
    final isScheduled = status == 'SCHEDULED' || status == 'CONFIRMED';

    final timeToStart = _isTimeToStart(s);
    final sessionId = (s['id'] ?? s['_id'] ?? '').toString();
    final createdBy = (s['createdBy'] ?? '').toString();
    final trainerField = (s['trainerId'] ?? '').toString();
    final isCreatorOrTrainer =
        currentUserId.isNotEmpty &&
        (currentUserId == createdBy || currentUserId == trainerField);
    final canStart =
        isCreatorOrTrainer && timeToStart && (isScheduled || isActive);

    Color badgeFg, badgeBg;
    if (isActive) {
      badgeFg = _teal;
      badgeBg = _tealLight;
    } else if (isScheduled) {
      badgeFg = AdminTokens.warning;
      badgeBg = AdminTokens.warningSoft;
    } else if (isCompleted) {
      badgeFg = AdminTokens.success;
      badgeBg = AdminTokens.oliveSoft;
    } else {
      badgeFg = _red;
      badgeBg = AdminTokens.errorSoft;
    }

    final dur = _durationMinutes(s);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isActive ? AdminTokens.oliveSoft : AdminTokens.border,
          width: isActive ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Time block
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: AdminTokens.background,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AdminTokens.background),
                  ),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.schedule_rounded,
                        color: AdminTokens.sub,
                        size: 18,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        (s['timeString'] ?? s['time'])?.toString().split(
                              ',',
                            )[0] ??
                            '',
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 12,
                          color: AdminTokens.text,
                        ),
                      ),
                      if (((s['timeString'] ?? s['time'])?.toString() ?? '')
                          .contains(','))
                        Text(
                          (s['timeString'] ?? s['time'])
                              .toString()
                              .split(',')[1]
                              .trim(),
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 10,
                            color: _teal,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                // Info
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (isActive) ...[
                            Container(
                              width: 7,
                              height: 7,
                              decoration: const BoxDecoration(
                                color: _teal,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                          ],
                          Expanded(
                            child: Text(
                              s['title']?.toString() ?? 'Session',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: AdminTokens.text,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          _infoBadge(
                            Icons.connect_without_contact_rounded,
                            s['type']?.toString() ?? 'Call',
                            _teal,
                          ),
                          _infoBadge(
                            Icons.person_outline_rounded,
                            s['trainer']?.toString().isNotEmpty == true
                                ? s['trainer'].toString()
                                : 'Unassigned',
                            AdminTokens.sub,
                          ),
                          _infoBadge(
                            Icons.groups_outlined,
                            s['member']?.toString() ?? 'Member',
                            AdminTokens.sub,
                          ),
                          if (dur > 0)
                            _infoBadge(
                              Icons.timer_outlined,
                              '$dur min${isCompleted ? ' (actual)' : ''}',
                              AdminTokens.sub,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _statusChip(status, fg: badgeFg, bg: badgeBg),
              ],
            ),
            const SizedBox(height: 14),
            const Divider(color: AdminTokens.background, height: 1),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _actionBtn(
                      Icons.visibility_outlined,
                      'View',
                      _teal,
                      () => _showSessionDetailModal(s),
                    ),
                    if (currentUserId.isNotEmpty &&
                        currentUserId == createdBy) ...[
                      const SizedBox(width: 2),
                      _actionBtn(
                        Icons.edit_outlined,
                        'Edit',
                        const Color(BrandHex.staffDeep),
                        () => _showCreateOrEditSessionModal(s),
                      ),
                    ],
                    const SizedBox(width: 2),
                    _actionBtn(
                      Icons.delete_outline_rounded,
                      'Delete',
                      _red,
                      () => _handleDelete(sessionId),
                    ),
                  ],
                ),
                if (isScheduled || isActive)
                  ElevatedButton.icon(
                    onPressed:
                        (canStart && !_joiningSessionIds.contains(sessionId))
                        ? () => _handleStartMeeting(s)
                        : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isActive
                          ? _teal
                          : (canStart ? AdminTokens.text : AdminTokens.border),
                      foregroundColor: (isActive || canStart)
                          ? Colors.white
                          : AdminTokens.muted,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 0,
                    ),
                    icon: Icon(
                      isActive
                          ? Icons.play_circle_rounded
                          : Icons.videocam_rounded,
                      size: 16,
                    ),
                    label: Text(
                      isActive ? 'Join' : (canStart ? 'Start' : 'Soon'),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ),
              ],
            ),
            if (isScheduled && !timeToStart)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      size: 12,
                      color: AdminTokens.muted,
                    ),
                    const SizedBox(width: 4),
                    const Expanded(
                      child: Text(
                        'Start button activates 15 minutes before scheduled time.',
                        style: TextStyle(
                          fontSize: 10,
                          color: AdminTokens.muted,
                        ),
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

  // ── Small helpers ─────────────────────────────────────────────────────────

  Widget _tabBtn(int idx, IconData icon, String label, int count) {
    final active = _activeTab == idx;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _activeTab = idx),
        borderRadius: BorderRadius.circular(10),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(
            color: active ? AdminTokens.background : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: active ? Border.all(color: AdminTokens.border) : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 15, color: active ? _teal : AdminTokens.muted),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  color: active ? _teal : AdminTokens.sub,
                ),
              ),
              if (count > 0) ...[
                const SizedBox(width: 5),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: active ? _tealLight : AdminTokens.border,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '$count',
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w900,
                      color: active ? _teal : AdminTokens.sub,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _counterPill(String label, String value, Color fg, Color bg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 8,
              fontWeight: FontWeight.w900,
              color: fg,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w900,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusChip(String status, {Color? fg, Color? bg}) {
    Color f = fg ?? _teal;
    Color b = bg ?? _tealLight;
    if (fg == null) {
      switch (status) {
        case 'ACTIVE':
          f = _teal;
          b = _tealLight;
          break;
        case 'SCHEDULED':
        case 'CONFIRMED':
          f = AdminTokens.warning;
          b = AdminTokens.warningSoft;
          break;
        case 'COMPLETED':
          f = AdminTokens.success;
          b = AdminTokens.oliveSoft;
          break;
        default:
          f = _red;
          b = AdminTokens.errorSoft;
      }
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: b,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        status,
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w900,
          color: f,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  Widget _infoBadge(IconData icon, String text, Color color) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 160),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AdminTokens.background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                color: color,
              ),
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
            ),
          ),
        ],
      ),
    );
  }

  Widget _actionBtn(
    IconData icon,
    String tooltip,
    Color color,
    VoidCallback onTap,
  ) {
    return IconButton(
      icon: Icon(icon, color: color, size: 19),
      tooltip: tooltip,
      onPressed: onTap,
      constraints: const BoxConstraints(),
      padding: const EdgeInsets.all(8),
    );
  }

  Widget _modalLabel(String text) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w800,
        color: AdminTokens.sub,
        letterSpacing: 0.5,
      ),
    );
  }

  InputDecoration _modalInputDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: AdminTokens.muted),
      filled: true,
      fillColor: AdminTokens.background,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AdminTokens.fieldRadius),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AdminTokens.fieldRadius),
        borderSide: const BorderSide(color: AdminTokens.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AdminTokens.fieldRadius),
        borderSide: const BorderSide(color: _teal, width: 1.5),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    );
  }

  Widget _datetimeTile({
    required IconData icon,
    required String text,
    required bool isEmpty,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: AdminTokens.background,
          borderRadius: BorderRadius.circular(AdminTokens.fieldRadius),
          border: Border.all(color: AdminTokens.border),
        ),
        child: Row(
          children: [
            Icon(icon, color: _teal, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: isEmpty ? AdminTokens.muted : AdminTokens.text,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Appointments tab
// ─────────────────────────────────────────────────────────────────────────────
class _AppointmentsTab extends StatefulWidget {
  final Future<List<dynamic>> Function()? loadRequests;
  final ProviderAppointmentActionHandler? onAction;
  final SessionJoinUrlFetcher? onJoinSession;
  final AppointmentUrlLauncher? onLaunchJoinUrl;
  final DateTime? initialDateOverride;
  final TimeOfDay? initialStartTimeOverride;
  final TimeOfDay? initialEndTimeOverride;
  final int initialTab;

  const _AppointmentsTab({
    super.key,
    this.loadRequests,
    this.onAction,
    this.onJoinSession,
    this.onLaunchJoinUrl,
    this.initialDateOverride,
    this.initialStartTimeOverride,
    this.initialEndTimeOverride,
    this.initialTab = 0,
  });

  @override
  State<_AppointmentsTab> createState() => _AppointmentsTabState();
}

class _AppointmentsTabState extends State<_AppointmentsTab> {
  bool _isLoading = true;
  List<dynamic> _requests = [];
  final Set<String> _actioningIds = <String>{};
  final Set<String> _joiningIds = <String>{};

  // 0 = Pending, 1 = Booked, 2 = History
  int _viewTab = 0;

  @override
  void initState() {
    super.initState();
    _viewTab = widget.initialTab.clamp(0, 2);
    _fetchRequests();
  }

  // ── API ──────────────────────────────────────────────────────────────────

  Future<void> _fetchRequests() async {
    setState(() => _isLoading = true);
    try {
      if (widget.loadRequests != null) {
        _requests = List<dynamic>.from(await widget.loadRequests!());
      } else {
        final res = await ApiService.get(
          ApiConstants.nutraProviderAppointments,
        );
        if (res.data is Map &&
            res.data['success'] == true &&
            res.data['data'] is List) {
          _requests = List<dynamic>.from(res.data['data'] as List);
        }
      }
    } catch (e) {
      debugPrint('Appointments fetch error: $e');
    }
    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _performAction(String id, Map<String, dynamic> payload) async {
    if (widget.onAction != null) {
      await widget.onAction!(id, payload);
      return;
    }
    final res = await ApiService.post(
      ApiConstants.nutraAppointmentAction(id),
      data: payload,
    );
    final ok =
        (res.data is Map && res.data['success'] == true) ||
        (res.statusCode == 200 &&
            !(res.data is Map && res.data['success'] == false));
    if (!ok) {
      final msg = res.data is Map ? res.data['message']?.toString() : null;
      throw Exception(
        (msg != null && msg.trim().isNotEmpty)
            ? msg.trim()
            : 'Request failed. Please try again.',
      );
    }
  }

  Future<void> _handleAccept(dynamic request) async {
    final id = (request['id'] ?? request['_id'] ?? '').toString();
    if (id.isEmpty || _actioningIds.contains(id)) return;

    setState(() => _actioningIds.add(id));
    bool accepted = false;
    try {
      final existingStart = (request['startTime'] ?? '').toString().trim();
      final existingEnd = (request['endTime'] ?? '').toString().trim();

      if (existingStart.isEmpty || existingEnd.isEmpty) {
        accepted = await showAcceptAndScheduleSessionDialog(
          context: context,
          request: request,
          accentColor: AdminTokens.olive,
          initialDateOverride: widget.initialDateOverride,
          initialStartTimeOverride: widget.initialStartTimeOverride,
          initialEndTimeOverride: widget.initialEndTimeOverride,
          onConfirm: (startIso, endIso) => _performAction(id, {
            'status': 'ACCEPTED',
            'startTime': startIso,
            'endTime': endIso,
          }),
        );
      } else {
        await _performAction(id, {
          'status': 'ACCEPTED',
          'startTime': existingStart,
          'endTime': existingEnd,
        });
        accepted = true;
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              SessionsTheme.extractErrorMessage(
                e,
                fallback: 'Failed to accept request.',
              ),
            ),
            backgroundColor: _red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _actioningIds.remove(id));
    }

    if (accepted && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Appointment request accepted and scheduled!'),
          backgroundColor: AdminTokens.olive,
        ),
      );
      await _fetchRequests();
    }
  }

  Future<void> _confirmReject(String id) async {
    if (id.isEmpty || _actioningIds.contains(id)) return;

    setState(() => _actioningIds.add(id));
    bool rejected = false;
    try {
      rejected = await showRejectAppointmentDialog(
        context: context,
        defaultReason: 'Rejected by admin',
        accentColor: AdminTokens.olive,
        onReject: (reason) => _performAction(id, {
          'status': 'REJECTED',
          'cancellationReason': reason,
        }),
      );
    } finally {
      if (mounted) setState(() => _actioningIds.remove(id));
    }

    if (rejected && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Appointment request rejected.'),
          backgroundColor: AdminTokens.olive,
        ),
      );
      await _fetchRequests();
    }
  }

  Future<void> _joinCall(String id) async {
    if (id.isEmpty || _joiningIds.contains(id)) return;
    setState(() => _joiningIds.add(id));

    try {
      String url = '';
      if (widget.onJoinSession != null) {
        final rawUrl = (await widget.onJoinSession!(id)) ?? '';
        url = resolveSessionVideoCallUrl(
          id,
          responseData: rawUrl.trim().isEmpty ? null : {'url': rawUrl.trim()},
          isAppointment: true,
        );
      } else {
        final res = await ApiService.post(
          ApiConstants.nutraTrainerSessionJoin,
          data: {'sessionId': id},
        );
        if (res.data is Map && res.data['success'] == true) {
          url = resolveSessionVideoCallUrl(
            id,
            responseData: res.data,
            isAppointment: true,
          );
        } else {
          final msg = res.data is Map ? res.data['message']?.toString() : null;
          throw Exception(
            (msg != null && msg.isNotEmpty)
                ? msg
                : 'Failed to start appointment room.',
          );
        }
      }

      assert(() {
        debugPrint(
          '[VideoCall] admin join $id -> "$url" inApp=${isInAppVideoCallUrl(url)}',
        );
        return true;
      }());
      if (!mounted) return;
      if (widget.onLaunchJoinUrl != null) {
        await widget.onLaunchJoinUrl!(url);
        return;
      }
      if (isInAppVideoCallUrl(url)) {
        // Nutricare call room: open inside the app with the current admin
        // session (no browser, no second login), then refresh statuses.
        setState(() => _joiningIds.remove(id));
        await openInAppVideoCall(context, url: url, title: 'Video Call');
        if (mounted) await _fetchRequests();
        return;
      }
      final opened = await launchVideoCallUrl(
        context,
        url: url,
        title: 'Video Call',
      );
      if (opened) return;
      throw Exception('Could not open meeting link.');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Error joining video room: ${SessionsTheme.extractErrorMessage(e, fallback: 'Unable to join call')}',
            ),
            backgroundColor: _red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _joiningIds.remove(id));
    }
  }

  // ── Filtered lists ───────────────────────────────────────────────────────

  PartitionedProviderAppointments get _grouped =>
      partitionProviderAppointments(_requests);

  List<dynamic> get _pendingRequests => _grouped.pending;

  List<dynamic> get _bookedRequests => _grouped.booked;

  List<dynamic> get _historyRequests => _grouped.history;

  // ── Build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: AdminTokens.olive),
      );
    }

    final pending = _pendingRequests;
    final booked = _bookedRequests;
    final history = _historyRequests;
    final activeList = _viewTab == 0
        ? pending
        : (_viewTab == 1 ? booked : history);

    return Container(
      color: AdminTokens.background,
      child: RefreshIndicator(
        onRefresh: _fetchRequests,
        color: AdminTokens.olive,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
          children: [
            // Header card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: AdminTokens.cardDecoration(),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AdminTokens.oliveSoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.event_available_rounded,
                      color: AdminTokens.olive,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Appointment Requests',
                          style: TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                            color: AdminTokens.text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Manage incoming member appointment requests, reviews, and decisions.'
                              .t,
                          style: const TextStyle(
                            color: AdminTokens.sub,
                            fontSize: 12.5,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Sub-tabs
            Container(
              padding: const EdgeInsets.all(4),
              decoration: AdminTokens.cardDecoration(),
              child: Row(
                children: [
                  _subTabBtn(0, 'Pending', pending.length),
                  const SizedBox(width: 4),
                  _subTabBtn(1, 'Booked', booked.length),
                  const SizedBox(width: 4),
                  _subTabBtn(2, 'History', history.length),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // List
            if (activeList.isEmpty)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 52,
                ),
                decoration: AdminTokens.cardDecoration(),
                child: Center(
                  child: Column(
                    children: [
                      Icon(
                        Icons.event_busy_rounded,
                        size: 46,
                        color: AdminTokens.muted.withValues(alpha: 0.7),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        _viewTab == 0
                            ? 'No pending appointment requests to review.'
                            : (_viewTab == 1
                                  ? 'No scheduled/booked appointments found.'
                                  : 'No appointment history records found.'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: AdminTokens.sub,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              ...activeList.map(
                (r) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _buildRequestCard(r),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _subTabBtn(int idx, String label, int count) {
    final isSelected = _viewTab == idx;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _viewTab = idx),
        borderRadius: BorderRadius.circular(10),
        child: AnimatedContainer(
          duration: adminDuration(context, 160),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          decoration: BoxDecoration(
            color: isSelected ? AdminTokens.oliveSoft : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Center(
            child: Text(
              '$label ($count)',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                color: isSelected ? AdminTokens.olive : AdminTokens.sub,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRequestCard(dynamic r) {
    final id = (r['id'] ?? r['_id'] ?? '').toString();
    final member = (r['member'] ?? 'Member').toString();
    final title = (r['title'] ?? '').toString();
    final notes = (r['notes'] ?? '').toString();
    final status = (r['status'] ?? '').toString();

    final dateText = formatConfirmedAppointmentRange(
      r,
      fallback: _viewTab == 2 ? 'No time scheduled' : 'Pending Schedule',
    );
    final isActioning = _actioningIds.contains(id);
    final isJoining = _joiningIds.contains(id);
    final reason = (r['cancellationReason'] ?? '').toString().trim();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AdminTokens.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      member,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: AdminTokens.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      title.isEmpty ? 'Appointment' : title,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AdminTokens.sub,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (_viewTab == 1) _bookedStatusChip(status),
              if (_viewTab == 2) _decisionChip(status),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(
                Icons.access_time_rounded,
                size: 15,
                color: AdminTokens.sub,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  dateText,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AdminTokens.sub,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          if (notes.isNotEmpty) ...[
            const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.notes_rounded,
                  size: 14,
                  color: AdminTokens.muted,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    notes,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AdminTokens.sub,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (_viewTab == 2 && reason.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Reason: $reason',
              style: const TextStyle(
                fontSize: 12,
                color: AdminTokens.error,
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
          if (_viewTab == 0 || _viewTab == 1) const SizedBox(height: 12),
          if (_viewTab == 0)
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: (id.isNotEmpty && !isActioning)
                        ? () => _handleAccept(r)
                        : null,
                    icon: const Icon(Icons.check_rounded, size: 16),
                    label: const Text(
                      'Accept',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: AdminTokens.oliveSoft,
                      foregroundColor: AdminTokens.olive,
                      elevation: 0,
                      minimumSize: const Size(0, AdminTokens.buttonHeight),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                          AdminTokens.fieldRadius,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: (id.isNotEmpty && !isActioning)
                        ? () => _confirmReject(id)
                        : null,
                    icon: const Icon(Icons.close_rounded, size: 16),
                    label: const Text(
                      'Reject',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: AdminTokens.errorSoft,
                      foregroundColor: AdminTokens.error,
                      elevation: 0,
                      minimumSize: const Size(0, AdminTokens.buttonHeight),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                          AdminTokens.fieldRadius,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            )
          else if (_viewTab == 1)
            SizedBox(
              width: double.infinity,
              child: Builder(
                builder: (_) {
                  final canJoin = isProviderAppointmentJoinEligible(status);
                  return FilledButton.icon(
                    onPressed: (canJoin && !isJoining && id.isNotEmpty)
                        ? () => _joinCall(id)
                        : null,
                    icon: isJoining
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.video_call_rounded, size: 19),
                    label: Text(
                      isJoining
                          ? 'Joining...'
                          : (canJoin
                                ? 'Join Call'
                                : 'Call room is not yet active'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                    style: adminPrimaryButtonStyle().copyWith(
                      backgroundColor: WidgetStateProperty.all(
                        canJoin ? AdminTokens.olive : const Color(BrandHex.tint1),
                      ),
                      foregroundColor: WidgetStateProperty.all(
                        canJoin ? Colors.white : AdminTokens.muted,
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

  Widget _bookedStatusChip(String status) {
    final upper = status.toUpperCase();
    final Color fg;
    final Color bg;
    if (upper == 'ACTIVE') {
      fg = AdminTokens.success;
      bg = AdminTokens.successSoft;
    } else if (upper == 'EXPIRED') {
      fg = AdminTokens.error;
      bg = AdminTokens.errorSoft;
    } else if (upper == 'COMPLETED') {
      fg = AdminTokens.success;
      bg = AdminTokens.successSoft;
    } else {
      fg = AdminTokens.warning;
      bg = AdminTokens.warningSoft;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: fg.withValues(alpha: 0.25)),
      ),
      child: Text(
        upper,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: fg,
          letterSpacing: 0.4,
        ),
      ),
    );
  }

  Widget _decisionChip(String status) {
    final upper = status.toUpperCase();
    final isPositive =
        upper == 'ACCEPTED' ||
        upper == 'SCHEDULED' ||
        upper == 'ACTIVE' ||
        upper == 'COMPLETED';
    final fg = isPositive ? AdminTokens.success : AdminTokens.error;
    final bg = isPositive ? AdminTokens.successSoft : AdminTokens.errorSoft;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: fg.withValues(alpha: 0.25)),
      ),
      child: Text(
        upper,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: fg,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

/// Standalone Appointments screen opened directly from the admin sidebar.
class AdminAppointmentsScreen extends StatefulWidget {
  final Future<List<dynamic>> Function()? loadRequests;
  final ProviderAppointmentActionHandler? onAction;
  final SessionJoinUrlFetcher? onJoinSession;
  final AppointmentUrlLauncher? onLaunchJoinUrl;
  final DateTime? initialDateOverride;
  final TimeOfDay? initialStartTimeOverride;
  final TimeOfDay? initialEndTimeOverride;
  final int initialTab;

  const AdminAppointmentsScreen({
    super.key,
    this.loadRequests,
    this.onAction,
    this.onJoinSession,
    this.onLaunchJoinUrl,
    this.initialDateOverride,
    this.initialStartTimeOverride,
    this.initialEndTimeOverride,
    this.initialTab = 0,
  });

  @override
  State<AdminAppointmentsScreen> createState() =>
      _AdminAppointmentsScreenState();
}

class _AdminAppointmentsScreenState extends State<AdminAppointmentsScreen> {
  final _appointmentsKey = GlobalKey<_AppointmentsTabState>();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AdminTokens.background,
      drawer: const NutraAdminDrawer(currentRoute: 'Appointments'),
      appBar: AdminHeader(
        title: 'Appointments',
        onRefresh: () => _appointmentsKey.currentState?._fetchRequests(),
      ),
      body: _AppointmentsTab(
        key: _appointmentsKey,
        loadRequests: widget.loadRequests,
        onAction: widget.onAction,
        onJoinSession: widget.onJoinSession,
        onLaunchJoinUrl: widget.onLaunchJoinUrl,
        initialDateOverride: widget.initialDateOverride,
        initialStartTimeOverride: widget.initialStartTimeOverride,
        initialEndTimeOverride: widget.initialEndTimeOverride,
        initialTab: widget.initialTab,
      ),
    );
  }
}
