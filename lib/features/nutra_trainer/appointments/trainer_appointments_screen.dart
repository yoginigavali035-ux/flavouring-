import 'package:nutraite/core/brand/brand.dart';
import 'package:nutraite/core/extensions/string_extension.dart';
import 'package:nutraite/core/providers/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/constants/api_constants.dart';
import '../../../../core/services/api_service.dart';
import '../../nutra_member/sessions/appointment_provider_helpers.dart';
import '../../nutra_member/sessions/sessions_theme.dart';
import '../../video_call/in_app_video_call_screen.dart';
import '../../video_call/video_call_links.dart';
import '../trainer_navigation.dart';

class TrainerAppointmentsScreen extends StatefulWidget {
  final ProviderAppointmentsFetcher? onFetchAppointments;
  final ProviderAppointmentActionHandler? onAction;
  final SessionJoinUrlFetcher? onJoinSession;
  final AppointmentUrlLauncher? onLaunchJoinUrl;
  final DateTime? initialDateOverride;
  final TimeOfDay? initialStartTimeOverride;
  final TimeOfDay? initialEndTimeOverride;
  final int initialTab;

  const TrainerAppointmentsScreen({
    super.key,
    this.onFetchAppointments,
    this.onAction,
    this.onJoinSession,
    this.onLaunchJoinUrl,
    this.initialDateOverride,
    this.initialStartTimeOverride,
    this.initialEndTimeOverride,
    this.initialTab = 0,
  });

  @override
  State<TrainerAppointmentsScreen> createState() =>
      _TrainerAppointmentsScreenState();
}

class _TrainerAppointmentsScreenState extends State<TrainerAppointmentsScreen> {
  static const _teal = Color(BrandHex.staff);
  static const _tealLight = Color(BrandHex.staffTint);

  bool _isLoading = false;
  int _tab = 0; // 0=Pending, 1=Booked, 2=History
  List<dynamic> _requests = [];
  final Set<String> _actioningIds = <String>{};
  final Set<String> _joiningIds = <String>{};

  late PartitionedProviderAppointments _grouped = partitionProviderAppointments(
    _requests,
  );

  List<dynamic> get _pending => _grouped.pending;
  List<dynamic> get _booked => _grouped.booked;
  List<dynamic> get _history => _grouped.history;

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab.clamp(0, 2);
    _fetchAppointments();
  }

  void _syncGroups() {
    _grouped = partitionProviderAppointments(_requests);
  }

  // ── API calls ────────────────────────────────────────────────────────────

  Future<void> _fetchAppointments() async {
    setState(() => _isLoading = true);
    try {
      if (widget.onFetchAppointments != null) {
        _requests = List<dynamic>.from(await widget.onFetchAppointments!());
      } else {
        final res = await ApiService.get(
          ApiConstants.nutraProviderAppointments,
        );
        if (res.data is Map && res.data['data'] is List) {
          _requests = List<dynamic>.from(res.data['data'] as List);
        }
      }
      _syncGroups();
    } catch (e) {
      debugPrint('Appointments fetch error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to load appointment requests.'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _submitAction(String id, Map<String, dynamic> payload) async {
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

  /// Opens "Accept & Schedule Session" when date/time is missing, matching web.
  Future<void> _acceptAndSchedule(dynamic req) async {
    final id = (req['_id'] ?? req['id'] ?? '').toString();
    if (id.isEmpty || _actioningIds.contains(id)) return;

    setState(() => _actioningIds.add(id));
    bool succeeded = false;
    try {
      final existingStart = (req['startTime'] ?? '').toString().trim();
      final existingEnd = (req['endTime'] ?? '').toString().trim();

      if (existingStart.isEmpty || existingEnd.isEmpty) {
        succeeded = await showAcceptAndScheduleSessionDialog(
          context: context,
          request: req,
          accentColor: _teal,
          initialDateOverride: widget.initialDateOverride,
          initialStartTimeOverride: widget.initialStartTimeOverride,
          initialEndTimeOverride: widget.initialEndTimeOverride,
          onConfirm: (startIso, endIso) => _submitAction(id, {
            'status': 'ACCEPTED',
            'startTime': startIso,
            'endTime': endIso,
          }),
        );
      } else {
        await _submitAction(id, {
          'status': 'ACCEPTED',
          'startTime': existingStart,
          'endTime': existingEnd,
        });
        succeeded = true;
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
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _actioningIds.remove(id));
    }

    if (succeeded && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Appointment request accepted and scheduled!'),
          backgroundColor: Colors.green,
        ),
      );
      await _fetchAppointments();
    }
  }

  /// Reject with optional reason dialog — matches web's rejection & history flow.
  Future<void> _promptReject(dynamic req) async {
    final id = (req['_id'] ?? req['id'] ?? '').toString();
    if (id.isEmpty || _actioningIds.contains(id)) return;

    setState(() => _actioningIds.add(id));
    bool rejected = false;
    try {
      rejected = await showRejectAppointmentDialog(
        context: context,
        defaultReason: 'Rejected by trainer',
        accentColor: _teal,
        onReject: (reason) => _submitAction(id, {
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
          backgroundColor: Colors.redAccent,
        ),
      );
      await _fetchAppointments();
    }
  }

  /// Join call — POST /nutra/session/join then open shared appointment URL.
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

      if (!mounted) return;
      if (widget.onLaunchJoinUrl != null) {
        await widget.onLaunchJoinUrl!(url);
        return;
      }
      if (isInAppVideoCallUrl(url)) {
        setState(() => _joiningIds.remove(id));
        await openInAppVideoCall(context, url: url, title: 'Video Call');
        if (mounted) await _fetchAppointments();
        return;
      }
      final launched = await launchVideoCallUrl(
        context,
        url: url,
        title: 'Video Call',
      );
      if (launched) return;
      throw Exception('Video meeting URL not available yet.');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              SessionsTheme.extractErrorMessage(
                e,
                fallback: 'Error joining video room.',
              ),
            ),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _joiningIds.remove(id));
    }
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  /// Extract member name exactly as web — `r.member` is a pre-formatted string
  String _memberName(dynamic req) {
    final raw = req['member'];
    if (raw is String && raw.isNotEmpty) return raw;
    if (raw is Map) {
      return raw['name']?.toString() ?? raw['fullName']?.toString() ?? 'Member';
    }
    return req['memberName']?.toString() ??
        req['user']?['name']?.toString() ??
        'Member';
  }

  /// Format date — shows confirmed range if endTime is present.
  String _formatDt(dynamic req) => formatConfirmedAppointmentRange(req);

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    final pending = _pending;
    final booked = _booked;
    final history = _history;

    return Scaffold(
      backgroundColor: const Color(0xFFf8fafc),
      drawer: const NutraTrainerDrawer(currentRoute: 'Appointments'),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
        iconTheme: const IconThemeData(color: Color(0xFF0f172a)),
        title: const Text(
          'Trainer Appointments',
          style: TextStyle(
            color: Color(0xFF0f172a),
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: ElevatedButton(
              onPressed: _isLoading ? null : _fetchAppointments,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0f172a),
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                _isLoading ? 'Loading…' : 'Refresh',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.5,
                ),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header description ──────────────────────────────────────
          Container(
            color: Colors.white,
            padding: EdgeInsets.fromLTRB(20, 12, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Manage your incoming member appointment requests, reviews, and decisions.'
                      .t,
                  style: TextStyle(
                    fontSize: 12,
                    color: Color(0xFF64748b),
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),

                // ── Tab strip — Pending | Booked Appointments | History ─────
                Row(
                  children: [
                    _tabChip(0, 'Pending Requests', pending.length),
                    const SizedBox(width: 8),
                    _tabChip(1, 'Booked Appointments', booked.length),
                    const SizedBox(width: 8),
                    _tabChip(2, 'History', history.length),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFe2e8f0)),

          // ── Content ─────────────────────────────────────────────────
          Expanded(
            child: _isLoading
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const CircularProgressIndicator(color: _teal),
                        const SizedBox(height: 14),
                        const Text(
                          'Retrieving Requests...',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF94a3b8),
                            letterSpacing: 1.0,
                          ),
                        ),
                      ],
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: _fetchAppointments,
                    color: _teal,
                    child: _tab == 0
                        ? _buildPending(pending)
                        : _tab == 1
                        ? _buildBooked(booked)
                        : _buildHistory(history),
                  ),
          ),
        ],
      ),
    );
  }

  // ── Tab chip ──────────────────────────────────────────────────────────────

  Widget _tabChip(int idx, String label, int count) {
    final active = _tab == idx;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _tab = idx),
        borderRadius: BorderRadius.circular(10),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: active ? _teal : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: active ? _teal : const Color(0xFFe2e8f0)),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w900,
                  color: active ? Colors.white : const Color(0xFF64748b),
                  letterSpacing: 0.4,
                ),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 3),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: active
                      ? Colors.white.withValues(alpha: 0.25)
                      : _teal.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                    color: active ? Colors.white : _teal,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Pending tab ───────────────────────────────────────────────────────────

  Widget _buildPending(List<dynamic> list) {
    if (list.isEmpty) {
      return _emptyState(
        Icons.inbox_outlined,
        'Clean Slate',
        'No pending appointment requests to review.',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      physics: const AlwaysScrollableScrollPhysics(),
      itemCount: list.length,
      separatorBuilder: (_, _) => const SizedBox(height: 14),
      itemBuilder: (_, i) {
        final req = list[i];
        final id = req['_id']?.toString() ?? req['id']?.toString() ?? '';
        final name = _memberName(req);
        final title = req['title']?.toString() ?? 'Appointment';
        final dateStr = _formatDt(req);
        final notes = req['notes']?.toString() ?? '';

        return _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Member row
              Row(
                children: [
                  _avatar(name),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0f172a),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF64748b),
                          ),
                        ),
                      ],
                    ),
                  ),
                  _badge(
                    'REQUESTED',
                    Colors.amber.shade700,
                    const Color(0xFFfef3c7),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Date / Time
              _dtRow(dateStr),

              // Notes
              if (notes.isNotEmpty) ...[
                const SizedBox(height: 8),
                _notesBox(notes),
              ],
              const SizedBox(height: 16),

              // Actions — Reject | Accept
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: (id.isNotEmpty && !_actioningIds.contains(id))
                          ? () => _promptReject(req)
                          : null,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.redAccent,
                        side: const BorderSide(color: Color(0xFFfecaca)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      child: const Text(
                        'Reject',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 12,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: (id.isNotEmpty && !_actioningIds.contains(id))
                          ? () => _acceptAndSchedule(req)
                          : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _teal,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        elevation: 0,
                      ),
                      child: const Text(
                        'Accept',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 12,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  // ── Booked tab ────────────────────────────────────────────────────────────

  Widget _buildBooked(List<dynamic> list) {
    if (list.isEmpty) {
      return _emptyState(
        Icons.calendar_today_outlined,
        'No Bookings',
        'No scheduled or booked appointments found.',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      physics: const AlwaysScrollableScrollPhysics(),
      itemCount: list.length,
      separatorBuilder: (_, _) => const SizedBox(height: 14),
      itemBuilder: (_, i) {
        final req = list[i];
        final id = req['_id']?.toString() ?? req['id']?.toString() ?? '';
        final name = _memberName(req);
        final title = req['title']?.toString() ?? 'Appointment';
        final dateStr = _formatDt(req);
        final status = (req['status'] ?? '').toString();
        final notes = req['notes']?.toString() ?? '';
        final isActive = isProviderAppointmentJoinEligible(status);
        final isJoining = _joiningIds.contains(id);
        final isExpired = status.toUpperCase() == 'EXPIRED';

        // Badge color — exact match to web
        Color badgeFg, badgeBg;
        if (isActive) {
          badgeFg = _teal;
          badgeBg = _tealLight;
        } else if (isExpired) {
          badgeFg = Colors.red.shade600;
          badgeBg = const Color(0xFFfee2e2);
        } else {
          badgeFg = Colors.amber.shade700;
          badgeBg = const Color(0xFFfef3c7);
        }

        return _card(
          activeBorder: isActive,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Member row
              Row(
                children: [
                  _avatar(name),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0f172a),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF64748b),
                          ),
                        ),
                      ],
                    ),
                  ),
                  _badge(status, badgeFg, badgeBg),
                ],
              ),
              const SizedBox(height: 10),

              _dtRow(dateStr),

              if (notes.isNotEmpty) ...[
                const SizedBox(height: 8),
                _notesBox(notes),
              ],
              const SizedBox(height: 14),

              // Join Call button — matches web availability & opens shared room
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: (isActive && !isJoining && id.isNotEmpty)
                      ? () => _joinCall(id)
                      : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isActive ? _teal : const Color(0xFFe2e8f0),
                    foregroundColor: isActive
                        ? Colors.white
                        : const Color(0xFF94a3b8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 12),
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
                      : const Icon(Icons.videocam_rounded, size: 18),
                  label: Text(
                    isJoining ? 'Joining...' : 'Join Call',
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 12,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
              ),
              if (!isActive)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Center(
                    child: Text(
                      isExpired
                          ? 'This appointment has expired.'
                          : 'Call room is not yet active.',
                      style: const TextStyle(
                        fontSize: 10,
                        color: Color(0xFF94a3b8),
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  // ── History tab ───────────────────────────────────────────────────────────

  Widget _buildHistory(List<dynamic> list) {
    if (list.isEmpty) {
      return _emptyState(
        Icons.history_rounded,
        'History Empty',
        'No appointment history records found.',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      physics: const AlwaysScrollableScrollPhysics(),
      itemCount: list.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, i) {
        final req = list[i];
        final name = _memberName(req);
        final title = req['title']?.toString() ?? 'Appointment';
        final dateStr = formatConfirmedAppointmentRange(
          req,
          fallback: 'No time scheduled',
        );
        final status = (req['status'] ?? '').toString();
        final notes = req['notes']?.toString() ?? '';
        final reason = (req['cancellationReason'] ?? '').toString().trim();

        // Badge — web: ACCEPTED/SCHEDULED/ACTIVE=green, others=red
        final isPositive =
            status == 'ACCEPTED' ||
            status == 'SCHEDULED' ||
            status == 'ACTIVE' ||
            status == 'COMPLETED';
        final badgeFg = isPositive
            ? Colors.green.shade700
            : Colors.red.shade600;
        final badgeBg = isPositive
            ? const Color(0xFFd1fae5)
            : const Color(0xFFfee2e2);

        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFf1f5f9)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.015),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              _avatar(name, size: 42),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0f172a),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF64748b),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(
                          Icons.access_time_rounded,
                          size: 11,
                          color: Color(0xFF94a3b8),
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            dateStr,
                            style: const TextStyle(
                              fontSize: 10,
                              color: Color(0xFF94a3b8),
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    if (notes.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        notes,
                        style: const TextStyle(
                          fontSize: 10,
                          color: Color(0xFF94a3b8),
                          fontStyle: FontStyle.italic,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                    if (reason.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        'Reason: $reason',
                        style: const TextStyle(
                          fontSize: 10,
                          color: Color(0xFFB91C1C),
                          fontStyle: FontStyle.italic,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              _badge(status, badgeFg, badgeBg),
            ],
          ),
        );
      },
    );
  }

  // ── Shared small widgets ──────────────────────────────────────────────────

  Widget _card({required Widget child, bool activeBorder = false}) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: activeBorder
              ? _teal.withValues(alpha: 0.35)
              : const Color(0xFFe2e8f0),
          width: activeBorder ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _avatar(String name, {double size = 44}) {
    final initial = name.isNotEmpty ? name[0].toUpperCase() : 'M';
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: _tealLight,
        borderRadius: BorderRadius.circular(size * 0.35),
        border: Border.all(color: const Color(BrandHex.staffTintStrong)),
      ),
      child: Center(
        child: Text(
          initial,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: size * 0.38,
            color: _teal,
          ),
        ),
      ),
    );
  }

  Widget _badge(String label, Color fg, Color bg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w900,
          color: fg,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  Widget _dtRow(String dateStr) {
    return Row(
      children: [
        const Icon(Icons.access_time_rounded, size: 13, color: _teal),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            dateStr,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: Color(0xFF334155),
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _notesBox(String notes) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFf8fafc),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        '"$notes"',
        style: const TextStyle(
          fontSize: 12,
          fontStyle: FontStyle.italic,
          color: Color(0xFF64748b),
        ),
      ),
    );
  }

  Widget _emptyState(IconData icon, String title, String sub) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        SizedBox(height: MediaQuery.of(context).size.height * 0.25),
        Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              children: [
                Icon(icon, size: 52, color: const Color(0xFFcbd5e1)),
                const SizedBox(height: 14),
                Text(
                  title.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF94a3b8),
                    letterSpacing: 1.0,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  sub,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFF94a3b8),
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
