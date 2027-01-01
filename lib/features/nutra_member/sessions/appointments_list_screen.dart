import 'package:flutter/material.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/services/api_service.dart';
import '../../video_call/in_app_video_call_screen.dart';
import '../../video_call/video_call_links.dart';
import 'book_appointment_screen.dart';
import 'sessions_theme.dart';

class AppointmentModel {
  final String id;
  final String title;
  final String startTime;
  final String endTime;
  final String status;
  final String notes;
  final String cancellationReason;
  final String trainer;
  final String meetingUrl;

  AppointmentModel({
    required this.id,
    required this.title,
    required this.startTime,
    this.endTime = '',
    required this.status,
    required this.notes,
    this.cancellationReason = '',
    required this.trainer,
    this.meetingUrl = '',
  });

  factory AppointmentModel.fromJson(Map<String, dynamic> json) {
    final rawTrainer = json['trainer'];
    String trainerName = '';
    if (rawTrainer is Map) {
      trainerName = (rawTrainer['name'] ?? rawTrainer['fullName'] ?? '')
          .toString()
          .trim();
    } else if (rawTrainer != null && rawTrainer.toString() != 'null') {
      trainerName = rawTrainer.toString().trim();
    } else if (json['trainerName'] != null) {
      trainerName = json['trainerName'].toString().trim();
    }

    return AppointmentModel(
      id: (json['_id'] ?? json['id'] ?? '').toString(),
      title: (json['title'] ?? 'Consultation').toString(),
      startTime: (json['startTime'] ?? json['scheduledAt'] ?? '').toString(),
      endTime: (json['endTime'] ?? '').toString(),
      status: (json['status'] ?? 'REQUESTED').toString().toUpperCase(),
      notes: (json['notes'] ?? json['note'] ?? '').toString(),
      cancellationReason: (json['cancellationReason'] ?? '').toString().trim(),
      trainer: trainerName,
      meetingUrl: (json['meetingUrl'] ?? '').toString().trim(),
    );
  }
}

typedef AppointmentUrlLauncher = Future<void> Function(String url);

class AppointmentsListScreen extends StatefulWidget {
  final int initialTab;
  final AppointmentsListFetcher? onFetchAppointments;
  final AppointmentCanceller? onCancelAppointment;
  final SessionJoinUrlFetcher? onJoinSession;
  final AppointmentUrlLauncher? onLaunchJoinUrl;
  final AppointmentProvidersFetcher? onFetchProviders;
  final SessionBookingSubmitter? onBookSession;
  final String? memberId;

  const AppointmentsListScreen({
    super.key,
    this.initialTab = 0,
    this.onFetchAppointments,
    this.onCancelAppointment,
    this.onJoinSession,
    this.onLaunchJoinUrl,
    this.onFetchProviders,
    this.onBookSession,
    this.memberId,
  });

  @override
  State<AppointmentsListScreen> createState() => _AppointmentsListScreenState();
}

class _AppointmentsListScreenState extends State<AppointmentsListScreen> {
  static const List<String> _tabs = ['Scheduled', 'Requests', 'History'];

  late int _activeTab;
  bool _isLoading = true;
  List<AppointmentModel> _appointments = [];
  final Set<String> _cancellingIds = <String>{};
  final Set<String> _joiningIds = <String>{};
  String _error = '';
  String? _statusNotice;

  @override
  void initState() {
    super.initState();
    _activeTab = widget.initialTab.clamp(0, _tabs.length - 1);
    _fetchAppointments();
  }

  Future<void> _fetchAppointments() async {
    setState(() {
      _isLoading = true;
      _error = '';
    });
    try {
      List<dynamic> raw;
      if (widget.onFetchAppointments != null) {
        raw = await widget.onFetchAppointments!();
      } else {
        final res = await ApiService.get(ApiConstants.nutraMemberAppointments);
        if (res.data is Map && res.data['success'] == false) {
          throw Exception(
            res.data['message']?.toString() ??
                'Unable to load your appointments.',
          );
        }
        raw = (res.data is Map && res.data['data'] is List)
            ? res.data['data'] as List
            : <dynamic>[];
      }

      if (!mounted) return;
      setState(() {
        _appointments = raw
            .whereType<Map>()
            .map((e) => AppointmentModel.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = SessionsTheme.extractErrorMessage(
            e,
            fallback: 'Unable to load your appointments. Please try again.',
          );
        });
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<AppointmentModel> get _scheduled => _appointments
      .where(
        (a) => const [
          'ACCEPTED',
          'SCHEDULED',
          'ACTIVE',
          'CONFIRMED',
        ].contains(a.status.toUpperCase()),
      )
      .toList();

  List<AppointmentModel> get _requests => _appointments
      .where(
        (a) => const [
          'REQUESTED',
          'PENDING',
          'REQUEST_SENT',
        ].contains(a.status.toUpperCase()),
      )
      .toList();

  List<AppointmentModel> get _history => _appointments
      .where(
        (a) => const [
          'REJECTED',
          'CANCELLED',
          'COMPLETED',
          'EXPIRED',
        ].contains(a.status.toUpperCase()),
      )
      .toList();

  bool _isJoinEligible(AppointmentModel a) {
    // Matches web (`NutraMemberAppointmentsList.jsx`) and backend `joinSession`.
    return const [
      'ACTIVE',
      'ACCEPTED',
      'SCHEDULED',
      'CONFIRMED',
    ].contains(a.status.toUpperCase());
  }

  Future<void> _openBookAppointment() async {
    final int preservedTab = _activeTab;
    final result = await Navigator.of(context).push<dynamic>(
      MaterialPageRoute(
        builder: (_) => BookAppointmentScreen(
          onFetchProviders: widget.onFetchProviders,
          onBookSession: widget.onBookSession,
          memberId: widget.memberId,
        ),
      ),
    );
    if (!mounted) return;
    setState(() {
      _activeTab = result != null ? 1 : preservedTab;
      if (result != null) {
        _statusNotice = result is String ? result : 'Request sent';
      }
    });
    await _fetchAppointments();
  }

  Future<void> _joinCall(AppointmentModel a) async {
    if (_joiningIds.contains(a.id)) return;
    setState(() => _joiningIds.add(a.id));

    String url = '';
    try {
      if (widget.onJoinSession != null) {
        final rawUrl = (await widget.onJoinSession!(a.id)) ?? '';
        url = resolveSessionVideoCallUrl(
          a.id,
          responseData: rawUrl.trim().isEmpty ? null : {'url': rawUrl.trim()},
          isAppointment: true,
        );
      } else {
        final res = await ApiService.post(
          ApiConstants.nutraTrainerSessionJoin,
          data: {'sessionId': a.id},
        );
        if (res.data is Map && res.data['success'] == true) {
          url = resolveSessionVideoCallUrl(
            a.id,
            responseData: res.data,
            isAppointment: true,
          );
        } else {
          final msg = (res.data is Map ? res.data['message'] : null)
              ?.toString();
          _snack(
            msg != null && msg.isNotEmpty
                ? msg
                : 'Failed to start meeting room.',
            isError: true,
          );
          return;
        }
      }
    } catch (e) {
      _snack(
        SessionsTheme.extractErrorMessage(
          e,
          fallback: 'Error joining video call.',
        ),
        isError: true,
      );
      return;
    } finally {
      if (mounted) setState(() => _joiningIds.remove(a.id));
    }

    if (!mounted) return;
    if (url.isNotEmpty) {
      if (widget.onLaunchJoinUrl != null) {
        await widget.onLaunchJoinUrl!(url);
        return;
      }
      final title = a.title.trim().isNotEmpty ? a.title.trim() : 'Video Call';
      if (isInAppVideoCallUrl(url)) {
        if (mounted) setState(() => _joiningIds.remove(a.id));
        await openInAppVideoCall(context, url: url, title: title);
        if (mounted) await _fetchAppointments();
        return;
      }
      final opened = await launchVideoCallUrl(context, url: url, title: title);
      if (opened) return;
    }
    _snack('Could not open meeting link.', isError: true);
  }

  Future<void> _cancelRequest(AppointmentModel a) async {
    if (_cancellingIds.contains(a.id)) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: SessionsTheme.warmWhite,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text(
          'Cancel request',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 17,
            color: SessionsTheme.darkGreenText,
          ),
        ),
        content: const Text(
          'Are you sure you want to cancel this appointment request?',
          style: TextStyle(color: SessionsTheme.mutedText),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            style: TextButton.styleFrom(
              foregroundColor: SessionsTheme.darkGreenText,
            ),
            child: const Text('Keep request'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(
              foregroundColor: SessionsTheme.errorText,
            ),
            child: const Text(
              'Yes, cancel',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || _cancellingIds.contains(a.id)) return;

    setState(() => _cancellingIds.add(a.id));
    try {
      if (widget.onCancelAppointment != null) {
        await widget.onCancelAppointment!(a.id);
      } else {
        await ApiService.delete(ApiConstants.nutraTrainerSessionDelete(a.id));
      }
      if (!mounted) return;
      _snack('Request cancelled.');
      await _fetchAppointments();
    } catch (e) {
      if (!mounted) return;
      _snack(
        SessionsTheme.extractErrorMessage(
          e,
          fallback: 'Failed to cancel request.',
        ),
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _cancellingIds.remove(a.id));
    }
  }

  void _snack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: isError
              ? SessionsTheme.errorText
              : SessionsTheme.forestGreen,
          content: Text(msg),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final scheduledList = _scheduled;
    final requestsList = _requests;
    final historyList = _history;

    return Scaffold(
      backgroundColor: SessionsTheme.warmIvory,
      appBar: AppBar(
        backgroundColor: SessionsTheme.forestGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        leadingWidth: 112,
        leading: InkWell(
          onTap: () => Navigator.of(context).pop(),
          child: const Padding(
            padding: EdgeInsets.only(left: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.arrow_back_ios_new_rounded,
                  color: Colors.white,
                  size: 17,
                ),
                SizedBox(width: 4),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'My Sessions',
                      maxLines: 1,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        decoration: TextDecoration.underline,
                        decorationColor: Colors.white70,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            'My appointments',
            maxLines: 1,
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 18.5,
            ),
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
            onPressed: _fetchAppointments,
          ),
        ],
      ),
      body: Column(
        children: [
          // Persistent "Request appointment" action above the tabs
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _openBookAppointment,
                style: OutlinedButton.styleFrom(
                  backgroundColor: SessionsTheme.warmWhite,
                  foregroundColor: SessionsTheme.forestGreen,
                  side: const BorderSide(
                    color: SessionsTheme.forestGreen,
                    width: 1.2,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.add_rounded, size: 20),
                label: const Text(
                  'Request appointment',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ),

          // 3-tab segmented switcher with live Requests count badge
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: SessionsTheme.warmWhite,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: SessionsTheme.cardBorder),
              ),
              child: Row(
                children: List.generate(_tabs.length, (i) {
                  final selected = _activeTab == i;
                  final bool isRequestsTab = i == 1;
                  return Expanded(
                    child: InkWell(
                      onTap: () => setState(() => _activeTab = i),
                      borderRadius: BorderRadius.circular(10),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: selected
                              ? SessionsTheme.mintSelectedFill
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _tabs[i],
                                maxLines: 1,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: selected
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                  color: selected
                                      ? SessionsTheme.forestGreen
                                      : SessionsTheme.mutedText,
                                ),
                              ),
                              if (isRequestsTab) ...[
                                const SizedBox(width: 5),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? SessionsTheme.forestGreen
                                        : SessionsTheme.mutedText.withValues(
                                            alpha: 0.7,
                                          ),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    '${requestsList.length}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),

          if (_statusNotice != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: SessionsTheme.mintSelectedFill,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: SessionsTheme.sageBorder),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.check_circle_outline_rounded,
                      color: SessionsTheme.forestGreen,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Status: $_statusNotice',
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: SessionsTheme.forestGreen,
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: () => setState(() => _statusNotice = null),
                      child: const Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: SessionsTheme.forestGreen,
                      ),
                    ),
                  ],
                ),
              ),
            ),

          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(
                      color: SessionsTheme.forestGreen,
                    ),
                  )
                : _error.isNotEmpty
                ? _buildErrorState()
                : RefreshIndicator(
                    onRefresh: _fetchAppointments,
                    color: SessionsTheme.forestGreen,
                    child: _buildTabBody(
                      scheduledList: scheduledList,
                      requestsList: requestsList,
                      historyList: historyList,
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: SessionsTheme.warmWhite,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: SessionsTheme.errorBorder),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _error,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: SessionsTheme.errorText,
                ),
              ),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: _fetchAppointments,
                style: ElevatedButton.styleFrom(
                  backgroundColor: SessionsTheme.forestGreen,
                  foregroundColor: Colors.white,
                  elevation: 0,
                ),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTabBody({
    required List<AppointmentModel> scheduledList,
    required List<AppointmentModel> requestsList,
    required List<AppointmentModel> historyList,
  }) {
    if (_activeTab == 0) {
      if (scheduledList.isEmpty && requestsList.isEmpty) {
        return _buildEmptyForActiveTab();
      }
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 36),
        children: [
          if (scheduledList.isEmpty)
            _buildEmptyScheduledCard()
          else
            for (int i = 0; i < scheduledList.length; i++) ...[
              if (i > 0) const SizedBox(height: 12),
              _scheduledCard(scheduledList[i]),
            ],
          const SizedBox(height: 20),
          _pendingRequestsSection(requestsList),
        ],
      );
    }

    if (_activeTab == 1) {
      if (requestsList.isEmpty) return _buildEmptyForActiveTab();
      return ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
        itemCount: requestsList.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (_, i) => _requestTabCard(requestsList[i]),
      );
    }

    if (historyList.isEmpty) return _buildEmptyForActiveTab();
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
      itemCount: historyList.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (_, i) => _historyCard(historyList[i]),
    );
  }

  Widget _buildEmptyScheduledCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      decoration: BoxDecoration(
        color: SessionsTheme.warmWhite,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: SessionsTheme.cardBorder),
      ),
      child: Column(
        children: [
          const SessionsEmptyCalendarIllustration(size: 74),
          const SizedBox(height: 12),
          const Text(
            'No scheduled appointments',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 17.5,
              fontWeight: FontWeight.w800,
              color: SessionsTheme.darkGreenText,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Choose a specialist to book a time.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13.5, color: SessionsTheme.mutedText),
          ),
          const SizedBox(height: 14),
          ElevatedButton.icon(
            onPressed: _openBookAppointment,
            style: ElevatedButton.styleFrom(
              backgroundColor: SessionsTheme.forestGreen,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: const Icon(Icons.calendar_today_outlined, size: 17),
            label: const Text(
              'Book appointment',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyForActiveTab() {
    String title;
    String subtitle;
    bool showBookButton = false;

    if (_activeTab == 0) {
      title = 'No scheduled appointments';
      subtitle = 'Choose a specialist to book a time.';
      showBookButton = true;
    } else if (_activeTab == 1) {
      title = 'No pending requests';
      subtitle = 'Appointment requests awaiting review will appear here.';
    } else {
      title = 'No past appointments';
      subtitle = 'Completed and cancelled appointments will appear here.';
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 40, 20, 36),
      children: [
        Column(
          children: [
            const SessionsEmptyCalendarIllustration(size: 88),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 18.5,
                fontWeight: FontWeight.w800,
                color: SessionsTheme.darkGreenText,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14,
                color: SessionsTheme.mutedText,
              ),
            ),
            if (showBookButton) ...[
              const SizedBox(height: 18),
              ElevatedButton.icon(
                onPressed: _openBookAppointment,
                style: ElevatedButton.styleFrom(
                  backgroundColor: SessionsTheme.forestGreen,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 13,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.calendar_today_outlined, size: 18),
                label: const Text(
                  'Book appointment',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _scheduledCard(AppointmentModel a) {
    final bool canJoin = _isJoinEligible(a);
    final bool isJoining = _joiningIds.contains(a.id);
    final String statusLabel = SessionsTheme.formatBookingStatus(a.status);
    final String dateOnly = SessionsTheme.formatDateOnly(a.startTime);
    final String startOnly = SessionsTheme.formatTimeOnly(a.startTime);
    final String endOnly = SessionsTheme.formatTimeOnly(a.endTime);
    final String timeOnly = (startOnly.isNotEmpty && endOnly.isNotEmpty)
        ? '$startOnly – $endOnly'
        : startOnly;
    final String notesText = a.notes.trim().isNotEmpty
        ? a.notes.trim()
        : 'No notes added';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: SessionsTheme.warmWhite,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: SessionsTheme.cardBorder),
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
                    Text(
                      a.title,
                      softWrap: true,
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: SessionsTheme.darkGreenText,
                      ),
                    ),
                    if (a.trainer.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        a.trainer,
                        softWrap: true,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: SessionsTheme.forestGreen,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: SessionsTheme.statusBg(a.status),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: SessionsTheme.statusFg(a.status),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.calendar_today_outlined,
                    size: 14,
                    color: SessionsTheme.mutedText,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    dateOnly.isNotEmpty ? dateOnly : 'Date pending',
                    style: const TextStyle(
                      fontSize: 13,
                      color: SessionsTheme.darkGreenText,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              if (timeOnly.isNotEmpty) ...[
                Container(
                  width: 1,
                  height: 13,
                  color: SessionsTheme.sageBorder,
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.access_time_rounded,
                      size: 15,
                      color: SessionsTheme.mutedText,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      timeOnly,
                      style: const TextStyle(
                        fontSize: 13,
                        color: SessionsTheme.darkGreenText,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5EE),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Notes / focus',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: SessionsTheme.darkGreenText,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  notesText,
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
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: (canJoin && !isJoining) ? () => _joinCall(a) : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: SessionsTheme.forestGreen,
                foregroundColor: Colors.white,
                disabledBackgroundColor: SessionsTheme.paleSage,
                disabledForegroundColor: SessionsTheme.mutedText,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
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
                  : const Icon(Icons.videocam_outlined, size: 19),
              label: Text(
                canJoin ? 'Join call' : 'Waiting for start time',
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _pendingRequestsSection(List<AppointmentModel> requests) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Flexible(
              child: Text(
                'Pending requests',
                softWrap: true,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: SessionsTheme.darkGreenText,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: SessionsTheme.mintSelectedFill,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${requests.length}',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: SessionsTheme.forestGreen,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (requests.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(
              color: SessionsTheme.warmWhite,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: SessionsTheme.cardBorder),
            ),
            child: const Text(
              'No pending appointment requests.',
              style: TextStyle(
                fontSize: 13,
                color: SessionsTheme.mutedText,
                fontWeight: FontWeight.w500,
              ),
            ),
          )
        else
          for (int i = 0; i < requests.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            _pendingPreviewCard(requests[i]),
          ],
      ],
    );
  }

  Widget _pendingPreviewCard(AppointmentModel r) {
    final bool cancelling = _cancellingIds.contains(r.id);
    final String timeStr = r.startTime.trim().isNotEmpty
        ? SessionsTheme.formatDateTime(r.startTime)
        : 'Date and time pending';
    final String specialist = r.trainer.isNotEmpty ? r.trainer : 'Trainer';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: SessionsTheme.warmWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: SessionsTheme.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            r.title,
            softWrap: true,
            style: const TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w800,
              color: SessionsTheme.darkGreenText,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            specialist,
            softWrap: true,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: SessionsTheme.forestGreen,
            ),
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (ctx, constraints) => Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.spaceBetween,
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: constraints.maxWidth),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.calendar_today_outlined,
                        size: 14,
                        color: SessionsTheme.mutedText,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          timeStr,
                          softWrap: true,
                          style: const TextStyle(
                            fontSize: 13,
                            color: SessionsTheme.darkGreenText,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                OutlinedButton(
                  onPressed: cancelling ? null : () => _cancelRequest(r),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: SessionsTheme.errorText,
                    side: const BorderSide(color: SessionsTheme.errorBorder),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: Text(
                    cancelling ? 'Cancelling...' : 'Cancel request',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _requestTabCard(AppointmentModel r) {
    final bool cancelling = _cancellingIds.contains(r.id);
    final String timeStr = r.startTime.trim().isNotEmpty
        ? SessionsTheme.formatDateTime(r.startTime)
        : 'Date and time pending';
    final String specialist = r.trainer.isNotEmpty ? r.trainer : 'Trainer';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: SessionsTheme.warmWhite,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: SessionsTheme.cardBorder),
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
                    Text(
                      r.title,
                      softWrap: true,
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: SessionsTheme.darkGreenText,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      specialist,
                      softWrap: true,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: SessionsTheme.forestGreen,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: SessionsTheme.statusBg(r.status),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  SessionsTheme.formatBookingStatus(r.status),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: SessionsTheme.statusFg(r.status),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'Date & time',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: SessionsTheme.darkGreenText,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              const Icon(
                Icons.calendar_today_outlined,
                size: 14,
                color: SessionsTheme.mutedText,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  timeStr,
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: SessionsTheme.darkGreenText,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          if (r.notes.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5EE),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                r.notes.trim(),
                style: const TextStyle(
                  fontSize: 13,
                  color: SessionsTheme.mutedText,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton(
              onPressed: cancelling ? null : () => _cancelRequest(r),
              style: OutlinedButton.styleFrom(
                foregroundColor: SessionsTheme.errorText,
                side: const BorderSide(color: SessionsTheme.errorBorder),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(
                cancelling ? 'Cancelling...' : 'Cancel request',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _historyCard(AppointmentModel a) {
    final String statusLabel = SessionsTheme.formatBookingStatus(a.status);
    final String timeStr = a.startTime.trim().isNotEmpty
        ? SessionsTheme.formatDateTime(a.startTime)
        : 'No time scheduled';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: SessionsTheme.warmWhite,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: SessionsTheme.cardBorder),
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
                    Text(
                      a.title,
                      softWrap: true,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: SessionsTheme.darkGreenText,
                      ),
                    ),
                    if (a.trainer.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        a.trainer,
                        softWrap: true,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: SessionsTheme.forestGreen,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: SessionsTheme.statusBg(a.status),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: SessionsTheme.statusFg(a.status),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(
                Icons.calendar_today_outlined,
                size: 14,
                color: SessionsTheme.mutedText,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  timeStr,
                  style: const TextStyle(
                    fontSize: 13,
                    color: SessionsTheme.mutedText,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          if (a.cancellationReason.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Reason: ${a.cancellationReason}',
              style: const TextStyle(
                fontSize: 12.5,
                color: SessionsTheme.mutedText,
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
