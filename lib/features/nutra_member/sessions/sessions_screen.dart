import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/services/api_service.dart';
import '../../video_call/in_app_video_call_screen.dart';
import '../../video_call/video_call_links.dart';
import 'appointments_list_screen.dart';
import 'book_appointment_screen.dart';
import 'models/session_model.dart';
import 'sessions_theme.dart';

class SessionsScreen extends StatefulWidget {
  final SessionsListFetcher? onFetchSessions;
  final SessionJoinUrlFetcher? onJoinSession;
  final AppointmentUrlLauncher? onLaunchJoinUrl;
  final AppointmentProvidersFetcher? onFetchProviders;
  final SessionBookingSubmitter? onBookSession;
  final AppointmentsListFetcher? onFetchAppointments;
  final AppointmentCanceller? onCancelAppointment;
  final DateTime? currentTimeOverride;

  const SessionsScreen({
    super.key,
    this.onFetchSessions,
    this.onJoinSession,
    this.onLaunchJoinUrl,
    this.onFetchProviders,
    this.onBookSession,
    this.onFetchAppointments,
    this.onCancelAppointment,
    this.currentTimeOverride,
  });

  @override
  State<SessionsScreen> createState() => _SessionsScreenState();
}

class _SessionsScreenState extends State<SessionsScreen> {
  bool _isLoading = true;
  List<SessionModel> _sessions = [];
  String _error = '';
  String _activeTab = 'upcoming'; // 'upcoming' or 'past'
  final Set<String> _joiningIds = <String>{};
  late DateTime _now;
  Timer? _clockTimer;

  @override
  void initState() {
    super.initState();
    _now = widget.currentTimeOverride ?? DateTime.now();
    _fetchSessions();
    if (widget.currentTimeOverride == null) {
      _clockTimer = Timer.periodic(const Duration(seconds: 30), (_) {
        if (mounted) setState(() => _now = DateTime.now());
      });
    }
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    super.dispose();
  }

  Future<void> _fetchSessions() async {
    setState(() {
      _isLoading = true;
      _error = '';
    });
    try {
      List<dynamic> raw;
      if (widget.onFetchSessions != null) {
        raw = await widget.onFetchSessions!();
      } else {
        final res = await ApiService.get(ApiConstants.nutraMemberSessions);
        if (res.data is Map && res.data['success'] == false) {
          throw Exception(
            res.data['message']?.toString() ?? 'Failed to load sessions.',
          );
        }
        raw = (res.data is Map && res.data['data'] is List)
            ? res.data['data'] as List
            : <dynamic>[];
      }
      if (!mounted) return;
      setState(() {
        _sessions = raw
            .whereType<Map>()
            .map((e) => SessionModel.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = SessionsTheme.extractErrorMessage(
            e,
            fallback: 'Failed to load sessions. Please check your connection.',
          );
        });
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _statusValue(SessionModel s) {
    final st = s.status.trim().toUpperCase();
    return st == 'LIVE' ? 'ACTIVE' : st;
  }

  bool _isUpcoming(SessionModel s) {
    final st = _statusValue(s);
    final endTime = DateTime.tryParse(s.endTime);
    return ['SCHEDULED', 'CONFIRMED', 'ACTIVE'].contains(st) &&
        (endTime == null || endTime.isAfter(_now));
  }

  bool _isPast(SessionModel s) {
    final st = _statusValue(s);
    final endTime = DateTime.tryParse(s.endTime);
    return ['COMPLETED', 'CANCELLED', 'NO_SHOW'].contains(st) ||
        (endTime != null && endTime.isBefore(_now));
  }

  List<SessionModel> get _upcomingSessions {
    final list = _sessions.where(_isUpcoming).toList();
    list.sort((a, b) {
      final aActive = _statusValue(a) == 'ACTIVE';
      final bActive = _statusValue(b) == 'ACTIVE';
      if (aActive && !bActive) return -1;
      if (!aActive && bActive) return 1;
      final aTime = DateTime.tryParse(a.startTime) ?? DateTime(9999);
      final bTime = DateTime.tryParse(b.startTime) ?? DateTime(9999);
      return aTime.compareTo(bTime);
    });
    return list;
  }

  List<SessionModel> get _pastSessions {
    final list = _sessions.where(_isPast).toList();
    list.sort((a, b) {
      final aTime = DateTime.tryParse(a.startTime) ?? DateTime(0);
      final bTime = DateTime.tryParse(b.startTime) ?? DateTime(0);
      return bTime.compareTo(aTime);
    });
    return list;
  }

  int _calculateDurationMinutes(SessionModel s) {
    final start = DateTime.tryParse(s.startTime);
    if (start == null) return 0;
    DateTime? end;
    if (_statusValue(s) == 'COMPLETED' && s.endedAt != null) {
      end = DateTime.tryParse(s.endedAt!);
    }
    end ??= DateTime.tryParse(s.endTime);
    if (end == null) return 0;
    final diff = end.difference(start).inMinutes;
    return diff < 0 ? 0 : diff;
  }

  bool _isTimeToStart(SessionModel s) {
    final start = DateTime.tryParse(s.startTime);
    if (start == null) return false;
    return start.isBefore(_now.add(const Duration(minutes: 15)));
  }

  bool _canJoin(SessionModel s) {
    final st = _statusValue(s);
    return st == 'ACTIVE' && _isTimeToStart(s);
  }

  Future<void> _joinMeeting(SessionModel s) async {
    if (_joiningIds.contains(s.id)) return;
    setState(() => _joiningIds.add(s.id));

    String meetingUrl = '';
    try {
      if (widget.onJoinSession != null) {
        final rawUrl = (await widget.onJoinSession!(s.id)) ?? '';
        final candidate = rawUrl.trim().isNotEmpty
            ? rawUrl.trim()
            : s.meetingLink.trim();
        meetingUrl = resolveVideoCallUrl(candidate);
      } else {
        final res = await ApiService.post(
          ApiConstants.nutraTrainerSessionJoin,
          data: {'sessionId': s.id},
        );
        if (res.data is Map && res.data['success'] == true) {
          meetingUrl = resolveSessionVideoCallUrl(
            s.id,
            responseData: res.data,
            isAppointment: false,
          );
          if (meetingUrl.isEmpty && s.meetingLink.trim().isNotEmpty) {
            meetingUrl = resolveVideoCallUrl(s.meetingLink);
          }
        } else {
          final msg = (res.data is Map ? res.data['message'] : null)?.toString();
          throw Exception(
            (msg != null && msg.isNotEmpty)
                ? msg
                : 'Failed to join session room.',
          );
        }
      }
    } catch (e) {
      if (mounted) {
        _showSnack(
          SessionsTheme.extractErrorMessage(
            e,
            fallback: 'Error joining video call.',
          ),
          isError: true,
        );
      }
      return;
    } finally {
      if (mounted) setState(() => _joiningIds.remove(s.id));
    }

    if (!mounted) return;
    if (meetingUrl.isNotEmpty) {
      if (widget.onLaunchJoinUrl != null) {
        await widget.onLaunchJoinUrl!(meetingUrl);
        return;
      }
      final title = s.title.trim().isNotEmpty ? s.title.trim() : 'Video Call';
      if (isInAppVideoCallUrl(meetingUrl)) {
        await openInAppVideoCall(context, url: meetingUrl, title: title);
        if (mounted) await _fetchSessions();
        return;
      }
      final opened = await launchVideoCallUrl(
        context,
        url: meetingUrl,
        title: title,
      );
      if (!opened && mounted) {
        _showSnack('Could not open meeting link.', isError: true);
      }
    } else {
      _showSnack(
        'No meeting link available for "${s.title}" yet. The trainer will share one before the session.',
      );
    }
  }

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor:
              isError ? SessionsTheme.errorText : SessionsTheme.forestGreen,
          content: Text(msg),
        ),
      );
  }

  Future<void> _openBookAppointment() async {
    final result = await Navigator.of(context).push<dynamic>(
      MaterialPageRoute(
        builder: (_) => BookAppointmentScreen(
          onFetchProviders: widget.onFetchProviders,
          onBookSession: widget.onBookSession,
        ),
      ),
    );
    if (!mounted) return;
    if (result != null) {
      final statusMsg = result is String ? result : 'Request sent';
      _showSnack('Appointment status: $statusMsg');
      _fetchSessions();
    }
  }

  void _openMyAppointments() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AppointmentsListScreen(
          onFetchAppointments: widget.onFetchAppointments,
          onCancelAppointment: widget.onCancelAppointment,
          onJoinSession: widget.onJoinSession,
          onFetchProviders: widget.onFetchProviders,
          onBookSession: widget.onBookSession,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final upcoming = _upcomingSessions;
    final past = _pastSessions;
    final displaySessions = _activeTab == 'upcoming' ? upcoming : past;

    return Scaffold(
      backgroundColor: SessionsTheme.warmIvory,
      appBar: AppBar(
        backgroundColor: SessionsTheme.forestGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text(
          'My Sessions',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 19,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
            onPressed: _fetchSessions,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _fetchSessions,
        color: SessionsTheme.forestGreen,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
          children: [
            // Grouped action card: Request appointment
            Container(
              decoration: BoxDecoration(
                color: SessionsTheme.warmWhite,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: SessionsTheme.cardBorder),
              ),
              child: _actionRow(
                icon: Icons.calendar_today_outlined,
                iconBg: SessionsTheme.paleSage,
                iconColor: SessionsTheme.forestGreen,
                title: 'Request appointment',
                subtitle: 'Choose a specialist. They schedule the time.',
                onTap: _openBookAppointment,
                borderRadius: BorderRadius.circular(18),
              ),
            ),
            const SizedBox(height: 12),

            // My appointments row card
            Container(
              decoration: BoxDecoration(
                color: SessionsTheme.warmWhite,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: SessionsTheme.cardBorder),
              ),
              child: _actionRow(
                icon: Icons.event_note_outlined,
                iconBg: SessionsTheme.paleSage,
                iconColor: SessionsTheme.forestGreen,
                title: 'My appointments',
                subtitle: 'Bookings, requests and history',
                onTap: _openMyAppointments,
                borderRadius: BorderRadius.circular(18),
              ),
            ),
            const SizedBox(height: 22),

            const Text(
              'Group sessions & coaching',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: SessionsTheme.darkGreenText,
              ),
            ),
            const SizedBox(height: 12),

            if (_isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 42),
                child: Center(
                  child: CircularProgressIndicator(
                    color: SessionsTheme.forestGreen,
                  ),
                ),
              )
            else ...[
              // Segmented tabs: Upcoming & active | Past (readable at 360px + larger text)
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: SessionsTheme.warmWhite,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: SessionsTheme.cardBorder),
                ),
                child: Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: _segmentPill(
                        label: 'Upcoming & active',
                        count: upcoming.length,
                        selected: _activeTab == 'upcoming',
                        onTap: () => setState(() => _activeTab = 'upcoming'),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      flex: 2,
                      child: _segmentPill(
                        label: 'Past',
                        count: past.length,
                        selected: _activeTab == 'past',
                        onTap: () => setState(() => _activeTab = 'past'),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              if (_error.isNotEmpty)
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: SessionsTheme.errorBg,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: SessionsTheme.errorBorder),
                  ),
                  child: Column(
                    children: [
                      Text(
                        _error,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: SessionsTheme.errorText,
                        ),
                      ),
                      const SizedBox(height: 10),
                      ElevatedButton.icon(
                        onPressed: _fetchSessions,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: SessionsTheme.forestGreen,
                          foregroundColor: Colors.white,
                          elevation: 0,
                        ),
                        icon: const Icon(Icons.refresh_rounded, size: 17),
                        label: const Text('Retry'),
                      ),
                    ],
                  ),
                )
              else if (displaySessions.isEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 28,
                    horizontal: 20,
                  ),
                  decoration: BoxDecoration(
                    color: SessionsTheme.warmWhite,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: SessionsTheme.cardBorder),
                  ),
                  child: Column(
                    children: [
                      const SessionsEmptyVideoIllustration(size: 76),
                      const SizedBox(height: 12),
                      Text(
                        _activeTab == 'upcoming'
                            ? 'No upcoming sessions'
                            : 'No past sessions',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: SessionsTheme.darkGreenText,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _activeTab == 'upcoming'
                            ? 'Your scheduled sessions will appear here.'
                            : 'Completed and cancelled sessions will appear here.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: SessionsTheme.mutedText,
                        ),
                      ),
                    ],
                  ),
                )
              else
                ...displaySessions.map(_sessionCard),
            ],
          ],
        ),
      ),
    );
  }

  Widget _actionRow({
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    required BorderRadius borderRadius,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: borderRadius,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: iconColor, size: 21),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      color: SessionsTheme.darkGreenText,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    softWrap: true,
                    style: const TextStyle(
                      fontSize: 13,
                      color: SessionsTheme.mutedText,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(
              Icons.chevron_right_rounded,
              color: SessionsTheme.mutedText,
              size: 22,
            ),
          ],
        ),
      ),
    );
  }

  Widget _segmentPill({
    required String label,
    required int count,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
        decoration: BoxDecoration(
          color:
              selected ? SessionsTheme.mintSelectedFill : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected
                      ? SessionsTheme.forestGreen
                      : SessionsTheme.mutedText,
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: selected
                      ? SessionsTheme.warmWhite
                      : SessionsTheme.paleSage,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: selected
                        ? SessionsTheme.forestGreen
                        : SessionsTheme.mutedText,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sessionCard(SessionModel s) {
    String status = _statusValue(s);
    final endTime = DateTime.tryParse(s.endTime);
    if (!['COMPLETED', 'CANCELLED', 'NO_SHOW'].contains(status) &&
        endTime != null &&
        endTime.isBefore(_now)) {
      status = 'COMPLETED';
    }

    final isActive = status == 'ACTIVE';
    final canJoin = _canJoin(s);
    final duration = _calculateDurationMinutes(s);
    final statusBg = SessionsTheme.statusBg(status);
    final statusFg = SessionsTheme.statusFg(status);
    final statusLabel = SessionsTheme.formatBookingStatus(status);

    final startDt = DateTime.tryParse(s.startTime);
    final datePart =
        startDt != null ? '${startDt.day}/${startDt.month}/${startDt.year}' : '';
    final timePart = startDt != null
        ? '${startDt.hour.toString().padLeft(2, '0')}:${startDt.minute.toString().padLeft(2, '0')}'
        : s.timeString;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: SessionsTheme.warmWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isActive ? SessionsTheme.forestGreen : SessionsTheme.cardBorder,
        ),
      ),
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
                    Row(
                      children: [
                        if (isActive) ...[
                          _PulsingDot(),
                          const SizedBox(width: 6),
                        ],
                        Expanded(
                          child: Text(
                            s.title,
                            softWrap: true,
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: SessionsTheme.darkGreenText,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      s.trainer,
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: SessionsTheme.forestGreen,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 10,
                      runSpacing: 4,
                      children: [
                        if (datePart.isNotEmpty || timePart.isNotEmpty)
                          Text(
                            '$datePart $timePart'.trim(),
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: SessionsTheme.mutedText,
                            ),
                          ),
                        if (duration > 0)
                          Text(
                            '$duration min',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: SessionsTheme.mutedText,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: statusFg,
                  ),
                ),
              ),
            ],
          ),
          if (['SCHEDULED', 'CONFIRMED', 'ACTIVE'].contains(status)) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: Builder(
                builder: (_) {
                  final isJoining = _joiningIds.contains(s.id);
                  return ElevatedButton.icon(
                    onPressed:
                        (canJoin && !isJoining) ? () => _joinMeeting(s) : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: SessionsTheme.forestGreen,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: SessionsTheme.paleSage,
                      disabledForegroundColor: SessionsTheme.mutedText,
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      elevation: 0,
                    ),
                    icon: isJoining
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Icon(
                            canJoin
                                ? Icons.play_circle_outline_rounded
                                : Icons.schedule_rounded,
                            size: 17,
                          ),
                    label: Text(
                      isJoining
                          ? 'Joining...'
                          : (canJoin ? 'Join Meeting' : 'Waiting for Host'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PulsingDot extends StatefulWidget {
  @override
  State<_PulsingDot> createState() => _PulsingDotState();
}

class _PulsingDotState extends State<_PulsingDot>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _anim = Tween<double>(begin: 0.4, end: 1.0).animate(_ctrl);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _anim,
      child: Container(
        width: 8,
        height: 8,
        decoration: const BoxDecoration(
          color: SessionsTheme.forestGreen,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}
