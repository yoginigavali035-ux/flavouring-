import 'package:nutraite/core/brand/brand.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/providers/auth_provider.dart';
import '../../nutra_member/sessions/sessions_theme.dart';
import '../../video_call/in_app_video_call_screen.dart';
import '../../video_call/video_call_links.dart';
import '../trainer_navigation.dart';
import '../trainer_bottom_nav.dart';
import 'package:nutraite/core/extensions/string_extension.dart';

class TrainerSessionsScreen extends StatefulWidget {
  const TrainerSessionsScreen({super.key});

  @override
  State<TrainerSessionsScreen> createState() => _TrainerSessionsScreenState();
}

class _TrainerSessionsScreenState extends State<TrainerSessionsScreen> {
  static const _teal = Color(BrandHex.staff);
  static const _tealLight = Color(BrandHex.staffTint);

  bool _isLoading = true;
  String _searchQuery = '';
  List<dynamic> _sessions = [];
  List<dynamic> _clientsList = [];
  bool _isFetchingClients = false;

  // Active tab: 0 = Upcoming & Active, 1 = Past Sessions
  int _activeTab = 0;

  // Live clock — updated every 30 s so status recalculates
  DateTime _currentTime = DateTime.now();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _fetchSessions();
    _fetchClients();
    // Refresh current time every 30 s — same as web's setInterval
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
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final u = auth.nutraUser;
    final userId =
        u?['_id'] ??
        u?['id'] ??
        u?['userId'] ??
        u?['accountId'] ??
        u?['staffId'] ??
        u?['trainerId'] ??
        u?['user']?['_id'] ??
        u?['user']?['id'];

    if (userId != null) {
      try {
        final res = await ApiService.get(
          ApiConstants.nutraTrainerSessionList(userId.toString()),
        );
        if (res.data['success'] == true && res.data['data'] is List) {
          _sessions = List<dynamic>.from(res.data['data']);
        } else if (res.data['data'] is List) {
          _sessions = List<dynamic>.from(res.data['data']);
        }
      } catch (e) {
        debugPrint('Sessions fetch error: $e');
      }
    }
    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _fetchClients() async {
    setState(() => _isFetchingClients = true);
    try {
      final res = await ApiService.get(ApiConstants.nutraTrainerClients);
      if (res.data['success'] == true && res.data['data'] is List) {
        _clientsList = List<dynamic>.from(res.data['data']);
      }
    } catch (_) {}
    if (mounted) setState(() => _isFetchingClients = false);
  }

  Future<void> _handleDelete(String id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'Delete Session',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content: const Text(
          'Are you sure you want to cancel and remove this coaching session?',
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('No', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            child: const Text('Yes, Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isLoading = true);
    try {
      final res = await ApiService.delete(
        ApiConstants.nutraTrainerSessionDelete(id),
      );
      if (res.data['success'] == true && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Session deleted successfully'),
            backgroundColor: Colors.green,
          ),
        );
        _fetchSessions();
      }
    } catch (_) {
      setState(() {
        _sessions.removeWhere((s) => s['id'] == id || s['_id'] == id);
        _isLoading = false;
      });
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Session removed.'),
            backgroundColor: Colors.green,
          ),
        );
    }
  }

  Future<void> _handleStartMeeting(dynamic session) async {
    final sessionId = (session['id'] ?? session['_id'] ?? '').toString().trim();
    if (sessionId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Invalid session ID'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    setState(() => _isLoading = true);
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
        setState(() => _isLoading = false);
        final title = (session['title'] ?? 'Video Call').toString();
        if (isInAppVideoCallUrl(url)) {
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
            backgroundColor: Colors.redAccent,
            action: SnackBarAction(
              label: 'Retry',
              textColor: Colors.white,
              onPressed: () => _handleStartMeeting(session),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ── Status helpers (mirror web logic exactly) ─────────────────────────────

  /// Recalculate status based on current time — same as web's renderSessionCard
  String _effectiveStatus(dynamic session) {
    String raw = (session['status'] ?? '').toString().toUpperCase();
    final endTime = DateTime.tryParse(session['endTime']?.toString() ?? '');
    final startTime = DateTime.tryParse(session['startTime']?.toString() ?? '');

    // Past their end time → COMPLETED (unless explicitly cancelled / no-show)
    if (endTime != null &&
        endTime.isBefore(_currentTime) &&
        raw != 'CANCELLED' &&
        raw != 'NO_SHOW') {
      return 'COMPLETED';
    }

    // ACTIVE but not yet within the 15-min window → show as SCHEDULED
    if (raw == 'ACTIVE') {
      final isNearStart =
          startTime != null &&
          startTime.isBefore(_currentTime.add(const Duration(minutes: 15)));
      if (!isNearStart) return 'SCHEDULED';
    }

    return raw;
  }

  /// True when startTime is within 15 min from now (join window)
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

    // ACTIVE floats to top, then sort by startTime ascending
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

    // Newest first
    list.sort((a, b) {
      final aTime =
          DateTime.tryParse(a['startTime']?.toString() ?? '') ?? DateTime(0);
      final bTime =
          DateTime.tryParse(b['startTime']?.toString() ?? '') ?? DateTime(0);
      return bTime.compareTo(aTime);
    });
    return list;
  }

  // ── Counters for header pills ─────────────────────────────────────────────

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
                      color: Color(0xFF0f172a),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.close_rounded,
                      color: Color(0xFF64748b),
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
                  color: const Color(0xFFf8fafc),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFFe2e8f0)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      session['title']?.toString() ?? 'Session',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0f172a),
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
                            '${session['timeString'] ?? ''}${dur > 0 ? '  •  $dur min${status == 'COMPLETED' ? ' (actual)' : ''}' : ''}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF64748b),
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
              SizedBox(height: 16),
              Text(
                'ASSIGNED MEMBERS'.t,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF94a3b8),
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
                              border: Border.all(
                                color: const Color(0xFFf1f5f9),
                              ),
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
                                    m.trim(),
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF475569),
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
                        side: const BorderSide(color: Color(0xFFe2e8f0)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: const Text(
                        'Close',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF64748b),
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

    final auth = Provider.of<AuthProvider>(context, listen: false);
    final u = auth.nutraUser;
    final trainerId = (u?['_id'] ?? u?['id'] ?? u?['accountId'] ?? '')
        .toString();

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
                    onSurface: Color(0xFF0f172a),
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
                    onSurface: Color(0xFF0f172a),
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
                  backgroundColor: Colors.orange,
                ),
              );
              return;
            }
            if (startTime == null || endTime == null) {
              ScaffoldMessenger.of(ctx).showSnackBar(
                const SnackBar(
                  content: Text('Please select both start and end times'),
                  backgroundColor: Colors.orange,
                ),
              );
              return;
            }
            if (endTime!.isBefore(startTime!)) {
              ScaffoldMessenger.of(ctx).showSnackBar(
                const SnackBar(
                  content: Text('End time must be after start time'),
                  backgroundColor: Colors.red,
                ),
              );
              return;
            }
            if (selectedMemberIds.isEmpty) {
              ScaffoldMessenger.of(ctx).showSnackBar(
                SnackBar(
                  content: Text('Please select at least one member'.t),
                  backgroundColor: Colors.orange,
                ),
              );
              return;
            }

            final payload = {
              'title': titleCtrl.text.trim(),
              'type': selectedType,
              'trainerId': trainerId,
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
                    backgroundColor: Colors.green,
                  ),
                );
                Navigator.pop(ctx);
                _fetchSessions();
              } else if (ctx.mounted) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  SnackBar(
                    content: Text(
                      res.data['message'] ?? 'Failed to save session',
                    ),
                    backgroundColor: Colors.red,
                  ),
                );
              }
            } catch (_) {
              if (ctx.mounted)
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Trainer is already booked during this time window.',
                    ),
                    backgroundColor: Colors.red,
                  ),
                );
            } finally {
              setModalState(() => _isLoading = false);
            }
          }

          return Container(
            padding: EdgeInsets.only(
              left: 24,
              right: 24,
              top: 28,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 28,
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
                      Row(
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
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isEdit ? 'Edit Session' : 'Schedule Session',
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF0f172a),
                                ),
                              ),
                              const Text(
                                'Set up individual or group call',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF64748b),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.close_rounded,
                          color: Color(0xFF64748b),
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
                      color: Color(0xFF0f172a),
                    ),
                    decoration: _modalInputDecoration('Enter session topic...'),
                  ),
                  const SizedBox(height: 20),

                  // Type
                  _modalLabel('SESSION TYPE'),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFf8fafc),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFe2e8f0)),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: selectedType,
                        isExpanded: true,
                        icon: const Icon(
                          Icons.arrow_drop_down_rounded,
                          color: _teal,
                        ),
                        onChanged: (val) => setModalState(
                          () => selectedType = val ?? 'Consultation',
                        ),
                        items:
                            ['Consultation', 'Assessment', 'Check-in', 'Other']
                                .map(
                                  (t) => DropdownMenuItem(
                                    value: t,
                                    child: Text(
                                      t,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF0f172a),
                                      ),
                                    ),
                                  ),
                                )
                                .toList(),
                      ),
                    ),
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
                              color: Colors.redAccent,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Container(
                    height: 190,
                    decoration: BoxDecoration(
                      color: const Color(0xFFf8fafc),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFe2e8f0)),
                    ),
                    child: _isFetchingClients
                        ? const Center(
                            child: CircularProgressIndicator(color: _teal),
                          )
                        : _clientsList.isEmpty
                        ? Center(
                            child: Text(
                              'No members found'.t,
                              style: TextStyle(
                                color: Color(0xFF94a3b8),
                                fontSize: 13,
                              ),
                            ),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.all(8),
                            itemCount: _clientsList.length,
                            itemBuilder: (context, idx) {
                              final client = _clientsList[idx];
                              final uid =
                                  (client['user']?['_id'] ??
                                          client['id'] ??
                                          client['_id'] ??
                                          '')
                                      .toString();
                              final name = (client['name'] ?? 'Member')
                                  .toString();
                              final isSelected = selectedMemberIds.contains(
                                uid,
                              );
                              return InkWell(
                                onTap: () => setModalState(() {
                                  if (isSelected)
                                    selectedMemberIds.remove(uid);
                                  else
                                    selectedMemberIds.add(uid);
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
                                          ? const Color(BrandHex.staffTintStrong)
                                          : const Color(0xFFf1f5f9),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      CircleAvatar(
                                        radius: 14,
                                        backgroundColor: isSelected
                                            ? _teal
                                            : const Color(0xFFf1f5f9),
                                        child: Text(
                                          name.isNotEmpty
                                              ? name[0].toUpperCase()
                                              : 'M',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: isSelected
                                                ? Colors.white
                                                : const Color(0xFF64748b),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Text(
                                          name,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.bold,
                                            color: Color(0xFF334155),
                                          ),
                                        ),
                                      ),
                                      Icon(
                                        isSelected
                                            ? Icons.check_circle_rounded
                                            : Icons.radio_button_off_rounded,
                                        color: isSelected
                                            ? _teal
                                            : const Color(0xFFcbd5e1),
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
                        backgroundColor: const Color(0xFF0f172a),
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

    return Scaffold(
      backgroundColor: const Color(0xFFf8fafc),
      drawer: const NutraTrainerDrawer(currentRoute: 'Sessions'),
      bottomNavigationBar: const TrainerBottomNav(activeIndex: 2),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        iconTheme: const IconThemeData(color: Color(0xFF0f172a)),
        title: const Text(
          'Coaching Sessions',
          style: TextStyle(
            color: Color(0xFF0f172a),
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: Color(0xFF64748b)),
            onPressed: () {
              setState(() => _isLoading = true);
              _fetchSessions();
            },
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: _teal))
          : RefreshIndicator(
              onRefresh: _fetchSessions,
              color: _teal,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // ── Header banner ──────────────────────────────────────
                    Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(BrandHex.staff), Color(0xFF0f172a)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(28),
                        boxShadow: [
                          BoxShadow(
                            color: _teal.withOpacity(0.22),
                            blurRadius: 20,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.12),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: Colors.white.withOpacity(0.1),
                                  ),
                                ),
                                child: const Icon(
                                  Icons.videocam_rounded,
                                  color: Colors.white,
                                  size: 22,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'My Coaching Sessions',
                                      style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w900,
                                        color: Colors.white,
                                        letterSpacing: -0.3,
                                      ),
                                    ),
                                    SizedBox(height: 2),
                                    Text(
                                      'Manage consultations & member meetings'
                                          .t,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Colors.white70,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              // Counters
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  _counterPill(
                                    'UPCOMING',
                                    _upcomingCount.toString(),
                                    const Color(0xFFfbbf24),
                                  ),
                                  const SizedBox(height: 6),
                                  _counterPill(
                                    'FINISHED',
                                    _finishedCount.toString(),
                                    const Color(0xFF34d399),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 20),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              onPressed: () => _showCreateOrEditSessionModal(),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: _teal,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                              ),
                              icon: const Icon(
                                Icons.calendar_month_rounded,
                                size: 18,
                                color: _teal,
                              ),
                              label: const Text(
                                'Schedule New Session',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.3,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    // ── Search ──────────────────────────────────────────────
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: const Color(0xFFe2e8f0)),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.search_rounded,
                            color: Color(0xFF94a3b8),
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              onChanged: (v) =>
                                  setState(() => _searchQuery = v),
                              style: const TextStyle(
                                fontSize: 14,
                                color: Color(0xFF0f172a),
                              ),
                              decoration: const InputDecoration(
                                hintText: 'Search by title or member...',
                                hintStyle: TextStyle(
                                  color: Color(0xFF94a3b8),
                                  fontSize: 13,
                                ),
                                border: InputBorder.none,
                              ),
                            ),
                          ),
                          if (_searchQuery.isNotEmpty)
                            IconButton(
                              icon: const Icon(
                                Icons.close_rounded,
                                color: Color(0xFF94a3b8),
                                size: 16,
                              ),
                              onPressed: () =>
                                  setState(() => _searchQuery = ''),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    // ── Tabs: Upcoming & Active | Past Sessions ─────────────
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFf1f5f9),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: const Color(0xFFe2e8f0)),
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
                          _tabBtn(
                            1,
                            Icons.history_rounded,
                            'Past Sessions',
                            past.length,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    // ── Session list ────────────────────────────────────────
                    if (activeList.isEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 56),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(28),
                          border: Border.all(color: const Color(0xFFe2e8f0)),
                        ),
                        child: Center(
                          child: Column(
                            children: [
                              Icon(
                                _activeTab == 0
                                    ? Icons.calendar_today_rounded
                                    : Icons.history_rounded,
                                size: 48,
                                color: const Color(0xFFcbd5e1),
                              ),
                              const SizedBox(height: 14),
                              Text(
                                _activeTab == 0
                                    ? (_searchQuery.isNotEmpty
                                          ? 'No sessions match your search.'
                                          : 'No upcoming sessions.')
                                    : (_searchQuery.isNotEmpty
                                          ? 'No sessions match your search.'
                                          : 'No past sessions yet.'),
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF94a3b8),
                                ),
                              ),
                              if (_activeTab == 0 && _searchQuery.isEmpty) ...[
                                const SizedBox(height: 8),
                                const Text(
                                  'Tap "Schedule New Session" to get started.',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFFcbd5e1),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      )
                    else
                      Column(
                        children: activeList
                            .map((s) => _buildSessionCard(s, currentUserId))
                            .toList(),
                      ),

                    const SizedBox(height: 32),
                  ],
                ),
              ),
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

    // Colors
    Color badgeFg, badgeBg;
    if (isActive) {
      badgeFg = _teal;
      badgeBg = _tealLight;
    } else if (isScheduled) {
      badgeFg = Colors.amber.shade700;
      badgeBg = const Color(0xFFfef3c7);
    } else if (isCompleted) {
      badgeFg = Colors.green.shade700;
      badgeBg = const Color(0xFFd1fae5);
    } else {
      badgeFg = Colors.red.shade600;
      badgeBg = const Color(0xFFfee2e2);
    }

    final dur = _durationMinutes(s);

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isActive ? _teal.withOpacity(0.35) : const Color(0xFFe2e8f0),
          width: isActive ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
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
                    color: const Color(0xFFf8fafc),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFf1f5f9)),
                  ),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.schedule_rounded,
                        color: Color(0xFF64748b),
                        size: 18,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        s['timeString']?.toString().split(',')[0] ?? '',
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 12,
                          color: Color(0xFF0f172a),
                        ),
                      ),
                      if ((s['timeString']?.toString() ?? '').contains(','))
                        Text(
                          s['timeString'].toString().split(',')[1].trim(),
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
                                color: Color(0xFF0f172a),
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
                            Icons.person_outline_rounded,
                            s['member']?.toString() ?? 'Member',
                            const Color(0xFF64748b),
                          ),
                          _infoBadge(
                            Icons.connect_without_contact_rounded,
                            s['type']?.toString() ?? 'Call',
                            _teal,
                          ),
                          if (dur > 0)
                            _infoBadge(
                              Icons.timer_outlined,
                              '$dur min${isCompleted ? ' (actual)' : ''}',
                              const Color(0xFF64748b),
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
            const Divider(color: Color(0xFFf1f5f9), height: 1),
            const SizedBox(height: 12),
            // Actions
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Left: View + Edit + Delete
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _actionBtn(
                      Icons.visibility_outlined,
                      'View',
                      _teal,
                      () => _showSessionDetailModal(s),
                    ),
                    const SizedBox(width: 2),
                    if (isScheduled)
                      _actionBtn(
                        Icons.edit_outlined,
                        'Edit',
                        _teal,
                        () => _showCreateOrEditSessionModal(s),
                      ),
                    const SizedBox(width: 2),
                    _actionBtn(
                      Icons.delete_outline_rounded,
                      'Delete',
                      Colors.redAccent,
                      () => _handleDelete(sessionId),
                    ),
                  ],
                ),
                // Right: Join/Start button
                if (isScheduled || isActive)
                  ElevatedButton.icon(
                    onPressed: canStart ? () => _handleStartMeeting(s) : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isActive
                          ? _teal
                          : (canStart
                                ? const Color(0xFF0f172a)
                                : const Color(0xFFe2e8f0)),
                      foregroundColor: (isActive || canStart)
                          ? Colors.white
                          : const Color(0xFF94a3b8),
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
            // 15-min hint when not yet in window
            if (isScheduled && !timeToStart)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      size: 12,
                      color: Color(0xFFa0aec0),
                    ),
                    const SizedBox(width: 4),
                    const Expanded(
                      child: Text(
                        'Start button activates 15 minutes before scheduled time.',
                        style: TextStyle(
                          fontSize: 10,
                          color: Color(0xFFa0aec0),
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
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(
            color: active ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
            border: active ? Border.all(color: const Color(0xFFe2e8f0)) : null,
            boxShadow: active
                ? [
                    const BoxShadow(
                      color: Color(0x0A000000),
                      blurRadius: 6,
                      offset: Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 15,
                color: active ? _teal : const Color(0xFF94a3b8),
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  color: active ? _teal : const Color(0xFF64748b),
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
                    color: active ? _tealLight : const Color(0xFFe2e8f0),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '$count',
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w900,
                      color: active ? _teal : const Color(0xFF64748b),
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

  Widget _counterPill(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.08),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 8,
              fontWeight: FontWeight.w900,
              color: color,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w900,
              color: color,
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
          f = Colors.amber.shade700;
          b = const Color(0xFFfef3c7);
          break;
        case 'COMPLETED':
          f = Colors.green.shade700;
          b = const Color(0xFFd1fae5);
          break;
        default:
          f = Colors.red.shade600;
          b = const Color(0xFFfee2e2);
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
        color: const Color(0xFFf1f5f9),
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
        color: Color(0xFF64748b),
        letterSpacing: 0.5,
      ),
    );
  }

  InputDecoration _modalInputDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF94a3b8)),
      filled: true,
      fillColor: const Color(0xFFf8fafc),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Color(0xFFe2e8f0)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: _teal, width: 2),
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
          color: const Color(0xFFf8fafc),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFe2e8f0)),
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
                  color: isEmpty
                      ? const Color(0xFF94a3b8)
                      : const Color(0xFF0f172a),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
