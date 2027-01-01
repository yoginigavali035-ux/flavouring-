import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../nutra_admin/ui/admin_ui.dart';
import 'sessions_theme.dart';

typedef ProviderAppointmentsFetcher = Future<List<dynamic>> Function();
typedef ProviderAppointmentActionHandler =
    Future<void> Function(String appointmentId, Map<String, dynamic> payload);
typedef AppointmentUrlLauncher = Future<void> Function(String url);

/// Grouped views matching web `NutraTrainerAppointments` and
/// `NutraAdminAppointments` status buckets.
class PartitionedProviderAppointments {
  final List<dynamic> pending;
  final List<dynamic> booked;
  final List<dynamic> history;

  const PartitionedProviderAppointments({
    required this.pending,
    required this.booked,
    required this.history,
  });
}

/// Groups provider appointment records into Pending, Booked, and History.
PartitionedProviderAppointments partitionProviderAppointments(
  List<dynamic> requests,
) {
  final pending = <dynamic>[];
  final booked = <dynamic>[];
  final history = <dynamic>[];

  for (final r in requests) {
    final status = (r['status'] ?? '').toString().toUpperCase().trim();
    if (status == 'REQUESTED' ||
        status == 'PENDING' ||
        status == 'REQUEST_SENT') {
      pending.add(r);
    } else if (status == 'ACCEPTED' ||
        status == 'SCHEDULED' ||
        status == 'ACTIVE' ||
        status == 'CONFIRMED') {
      booked.add(r);
    } else if (status == 'REJECTED' ||
        status == 'CANCELLED' ||
        status == 'COMPLETED' ||
        status == 'EXPIRED') {
      history.add(r);
    }
  }

  return PartitionedProviderAppointments(
    pending: pending,
    booked: booked,
    history: history,
  );
}

/// Matches web (`NutraTrainerAppointments` & `NutraAdminAppointments`):
/// Join Call is enabled when an appointment is ACCEPTED, SCHEDULED, CONFIRMED,
/// or ACTIVE, and never for REQUESTED, REJECTED, CANCELLED, COMPLETED, or EXPIRED.
bool isProviderAppointmentJoinEligible(String rawStatus) {
  final s = rawStatus.trim().toUpperCase();
  return s == 'ACTIVE' ||
      s == 'ACCEPTED' ||
      s == 'SCHEDULED' ||
      s == 'CONFIRMED';
}

/// Formats an appointment's confirmed date and start-to-end range cleanly.
String formatConfirmedAppointmentRange(
  dynamic req, {
  String fallback = 'Pending Schedule',
}) {
  final startRaw = (req['startTime'] ?? req['scheduledAt'] ?? req['date'] ?? '')
      .toString()
      .trim();
  if (startRaw.isEmpty) return fallback;

  final startParsed = DateTime.tryParse(startRaw);
  if (startParsed == null) return startRaw;
  final startLocal = startParsed.isUtc ? startParsed.toLocal() : startParsed;

  final endRaw = (req['endTime'] ?? '').toString().trim();
  final endParsed = endRaw.isEmpty ? null : DateTime.tryParse(endRaw);
  final endLocal = endParsed == null
      ? null
      : (endParsed.isUtc ? endParsed.toLocal() : endParsed);

  final datePart = DateFormat('d MMM yyyy').format(startLocal);
  final startTimePart = DateFormat('h:mm a').format(startLocal);
  if (endLocal != null && endLocal.isAfter(startLocal)) {
    final sameDay =
        startLocal.year == endLocal.year &&
        startLocal.month == endLocal.month &&
        startLocal.day == endLocal.day;
    final endTimePart = DateFormat('h:mm a').format(endLocal);
    return sameDay
        ? '$datePart · $startTimePart – $endTimePart'
        : '$datePart · $startTimePart – ${DateFormat('d MMM yyyy · h:mm a').format(endLocal)}';
  }
  return '$datePart · $startTimePart';
}

/// Opens the "Accept & Schedule Session" dialog matching the web modal.
///
/// The dialog remains open during submission so that repeated taps are blocked
/// and form values are preserved if the API call fails. Returns `true` only
/// when `onConfirm` completes successfully.
Future<bool> showAcceptAndScheduleSessionDialog({
  required BuildContext context,
  required dynamic request,
  required Color accentColor,
  required Future<void> Function(String startIso, String endIso) onConfirm,
  DateTime? initialDateOverride,
  TimeOfDay? initialStartTimeOverride,
  TimeOfDay? initialEndTimeOverride,
}) async {
  DateTime? selectedDate = initialDateOverride ?? DateTime.now();
  TimeOfDay? startTime =
      initialStartTimeOverride ?? const TimeOfDay(hour: 10, minute: 0);
  TimeOfDay? endTime =
      initialEndTimeOverride ?? const TimeOfDay(hour: 10, minute: 30);

  // If the request already carries valid timestamps, seed the pickers cleanly.
  final existingStart = DateTime.tryParse('${request['startTime'] ?? ''}');
  final existingEnd = DateTime.tryParse('${request['endTime'] ?? ''}');
  if (existingStart != null) {
    final localStart = existingStart.toLocal();
    selectedDate = DateTime(localStart.year, localStart.month, localStart.day);
    startTime = TimeOfDay(hour: localStart.hour, minute: localStart.minute);
    if (existingEnd != null) {
      final localEnd = existingEnd.toLocal();
      endTime = TimeOfDay(hour: localEnd.hour, minute: localEnd.minute);
    }
  }

  final memberName = (request['member'] ?? request['memberName'] ?? 'Member')
      .toString();
  final title = (request['title'] ?? 'Appointment').toString();
  final notes = (request['notes'] ?? '').toString().trim();

  final confirmed = await showDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (dialogCtx) {
      bool isSubmitting = false;
      String? errorText;

      return StatefulBuilder(
        builder: (ctx, setDialogState) {
          final dateLabel = selectedDate == null
              ? 'Select Date *'
              : DateFormat('dd MMM yyyy').format(selectedDate!);
          final startLabel = startTime == null
              ? 'Start Time *'
              : startTime!.format(ctx);
          final endLabel = endTime == null
              ? 'End Time *'
              : endTime!.format(ctx);

          Future<void> pickDate() async {
            if (isSubmitting) return;
            final now = DateTime.now();
            final picked = await showDatePicker(
              context: ctx,
              initialDate: selectedDate ?? now,
              firstDate: DateTime(now.year - 1),
              lastDate: DateTime(now.year + 2),
              builder: (context, child) =>
                  _schedulePickerTheme(context, accentColor, child),
            );
            if (picked != null && ctx.mounted) {
              setDialogState(() {
                selectedDate = picked;
                errorText = null;
              });
            }
          }

          Future<void> pickTime({required bool isStart}) async {
            if (isSubmitting) return;
            final picked = await showTimePicker(
              context: ctx,
              initialTime: isStart
                  ? (startTime ?? const TimeOfDay(hour: 10, minute: 0))
                  : (endTime ?? const TimeOfDay(hour: 10, minute: 30)),
              builder: (context, child) =>
                  _schedulePickerTheme(context, accentColor, child),
            );
            if (picked != null && ctx.mounted) {
              setDialogState(() {
                if (isStart) {
                  startTime = picked;
                } else {
                  endTime = picked;
                }
                errorText = null;
              });
            }
          }

          Future<void> handleSubmit() async {
            if (isSubmitting) return;
            if (selectedDate == null || startTime == null || endTime == null) {
              setDialogState(() {
                errorText = 'Please fill in all date and time fields.';
              });
              return;
            }
            final startDt = DateTime(
              selectedDate!.year,
              selectedDate!.month,
              selectedDate!.day,
              startTime!.hour,
              startTime!.minute,
            );
            final endDt = DateTime(
              selectedDate!.year,
              selectedDate!.month,
              selectedDate!.day,
              endTime!.hour,
              endTime!.minute,
            );
            if (!endDt.isAfter(startDt)) {
              setDialogState(() {
                errorText = 'End time must be after start time.';
              });
              return;
            }

            setDialogState(() {
              isSubmitting = true;
              errorText = null;
            });

            try {
              await onConfirm(
                startDt.toUtc().toIso8601String(),
                endDt.toUtc().toIso8601String(),
              );
              if (dialogCtx.mounted) Navigator.of(dialogCtx).pop(true);
            } catch (e) {
              if (!dialogCtx.mounted) return;
              final rawMsg = SessionsTheme.extractErrorMessage(
                e,
                fallback: 'Failed to accept request. Please try again.',
              );
              setDialogState(() {
                isSubmitting = false;
                errorText = rawMsg;
              });
            }
          }

          return _ScheduleDialogFrame(
            accent: accentColor,
            body: [
              _ScheduleInfoCard(
                accent: accentColor,
                memberName: memberName,
                title: title,
                notes: notes,
              ),
              const SizedBox(height: 16),
              _ScheduleFieldLabel('Session Date', accent: accentColor),
              _SchedulePickerField(
                key: const ValueKey('schedule_date_button'),
                accent: accentColor,
                icon: Icons.calendar_month_rounded,
                value: dateLabel,
                selected: selectedDate != null,
                semanticsLabel: 'Date: $dateLabel',
                onTap: isSubmitting ? null : pickDate,
              ),
              const SizedBox(height: 14),
              _ScheduleTimeRow(
                accent: accentColor,
                start: _SchedulePickerField(
                  key: const ValueKey('schedule_start_button'),
                  accent: accentColor,
                  icon: Icons.schedule_rounded,
                  value: startLabel,
                  selected: startTime != null,
                  semanticsLabel: 'Start: $startLabel',
                  onTap: isSubmitting ? null : () => pickTime(isStart: true),
                ),
                end: _SchedulePickerField(
                  key: const ValueKey('schedule_end_button'),
                  accent: accentColor,
                  icon: Icons.schedule_rounded,
                  value: endLabel,
                  selected: endTime != null,
                  semanticsLabel: 'End: $endLabel',
                  onTap: isSubmitting ? null : () => pickTime(isStart: false),
                ),
              ),
              if (errorText != null) ...[
                const SizedBox(height: 14),
                Container(
                  key: const ValueKey('schedule_error'),
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AdminTokens.errorSoft,
                    borderRadius: BorderRadius.circular(
                      AdminTokens.fieldRadius,
                    ),
                    border: Border.all(color: const Color(0xFFF3C7C2)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.error_outline_rounded,
                        size: 18,
                        color: AdminTokens.error,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          errorText!,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AdminTokens.error,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
            cancel: OutlinedButton(
              key: const ValueKey('cancel_schedule_button'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AdminTokens.sub,
                side: const BorderSide(color: AdminTokens.border),
                backgroundColor: Colors.white,
                minimumSize: const Size(0, AdminTokens.buttonHeight + 4),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: isSubmitting
                  ? null
                  : () => Navigator.of(dialogCtx).pop(false),
              child: const Text(
                'Cancel',
                textAlign: TextAlign.center,
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            confirm: ElevatedButton(
              key: const ValueKey('confirm_schedule_button'),
              style: ElevatedButton.styleFrom(
                backgroundColor: accentColor,
                foregroundColor: Colors.white,
                disabledBackgroundColor: accentColor.withValues(alpha: 0.55),
                disabledForegroundColor: Colors.white,
                elevation: 0,
                minimumSize: const Size(0, AdminTokens.buttonHeight + 4),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: isSubmitting ? null : handleSubmit,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isSubmitting) ...[
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Flexible(
                    child: Text(
                      isSubmitting ? 'Scheduling...' : 'Confirm & Schedule',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );

  return confirmed == true;
}

/// Light tint of [accent] for icon containers and selected fields.
Color _scheduleSoft(Color accent) =>
    Color.alphaBlend(accent.withValues(alpha: 0.12), Colors.white);

/// Soft accent border used by cards and fields.
Color _scheduleBorder(Color accent) =>
    Color.alphaBlend(accent.withValues(alpha: 0.28), Colors.white);

/// Date / time pickers in the dialog's accent (no default Material purple).
Widget _schedulePickerTheme(BuildContext context, Color accent, Widget? child) {
  final base = Theme.of(context);
  final soft = _scheduleSoft(accent);
  return Theme(
    data: base.copyWith(
      colorScheme: base.colorScheme.copyWith(
        primary: accent,
        onPrimary: Colors.white,
        primaryContainer: soft,
        onPrimaryContainer: AdminTokens.text,
        secondary: accent,
        tertiary: accent,
        surface: Colors.white,
        onSurface: AdminTokens.text,
        surfaceTint: Colors.transparent,
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: accent,
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: AdminTokens.background,
        surfaceTintColor: Colors.transparent,
        headerBackgroundColor: accent,
        headerForegroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        // Selected day: light accent background with dark, readable text.
        dayBackgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? soft : null,
        ),
        dayForegroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? AdminTokens.muted
              : (states.contains(WidgetState.selected)
                    ? accent
                    : AdminTokens.text),
        ),
        dayShape: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? CircleBorder(side: BorderSide(color: accent, width: 1.5))
              : const CircleBorder(),
        ),
        todayForegroundColor: WidgetStateProperty.resolveWith(
          (states) => accent,
        ),
        todayBackgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? soft : null,
        ),
        todayBorder: BorderSide(color: accent, width: 1.2),
        yearForegroundColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? accent : AdminTokens.text,
        ),
        yearBackgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? soft : null,
        ),
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: AdminTokens.background,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        dialBackgroundColor: soft,
        dialHandColor: accent,
        dialTextColor: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? Colors.white
              : AdminTokens.text,
        ),
        hourMinuteColor: WidgetStateColor.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? soft : Colors.white,
        ),
        hourMinuteTextColor: WidgetStateColor.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? accent : AdminTokens.text,
        ),
        dayPeriodColor: WidgetStateColor.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? soft : Colors.white,
        ),
        dayPeriodTextColor: WidgetStateColor.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? accent : AdminTokens.sub,
        ),
        dayPeriodBorderSide: BorderSide(color: _scheduleBorder(accent)),
        entryModeIconColor: accent,
      ),
    ),
    child: child ?? const SizedBox.shrink(),
  );
}

/// Cream dialog shell shared by the Accept & Schedule and Reject popups:
/// scrollable header + form, and actions that always stay
/// on screen.
class _ScheduleDialogFrame extends StatelessWidget {
  const _ScheduleDialogFrame({
    required this.accent,
    required this.body,
    required this.cancel,
    required this.confirm,
    this.title = 'Accept & Schedule Session',
    this.icon = Icons.event_available_rounded,
    this.iconColor,
    this.iconBackground,
    this.scrollKey = const ValueKey('schedule_dialog_scroll'),
  });

  final Color accent;
  final List<Widget> body;
  final Widget cancel;
  final Widget confirm;
  final String title;
  final IconData icon;
  final Color? iconColor;
  final Color? iconBackground;
  final Key scrollKey;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return Dialog(
      backgroundColor: AdminTokens.background,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shadowColor: Colors.black26,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: _scheduleBorder(accent)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                key: scrollKey,
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Title scrolls with the form; only the actions are pinned,
                    // so they stay reachable on small screens with large text.
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: iconBackground ?? _scheduleSoft(accent),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              icon,
                              color: iconColor ?? accent,
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              title,
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: accent,
                                height: 1.2,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    ...body,
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
              // Side by side normally; stacked (Confirm on top) with very
              // large text so neither label is squeezed.
              child: scale > 1.6
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [confirm, const SizedBox(height: 10), cancel],
                    )
                  : Row(
                      children: [
                        Expanded(child: cancel),
                        const SizedBox(width: 12),
                        Expanded(flex: 2, child: confirm),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ScheduleInfoCard extends StatelessWidget {
  const _ScheduleInfoCard({
    required this.accent,
    required this.memberName,
    required this.title,
    required this.notes,
  });

  final Color accent;
  final String memberName;
  final String title;
  final String notes;

  @override
  Widget build(BuildContext context) {
    Widget row(
      IconData icon,
      String label,
      String value, {
      bool italic = false,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 17, color: accent),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '$label: ',
                    style: const TextStyle(
                      color: AdminTokens.sub,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  TextSpan(
                    text: value,
                    style: TextStyle(
                      color: italic ? AdminTokens.sub : AdminTokens.text,
                      fontWeight: italic ? FontWeight.w500 : FontWeight.w700,
                      fontStyle: italic ? FontStyle.italic : FontStyle.normal,
                    ),
                  ),
                ],
              ),
              style: const TextStyle(fontSize: 13.5, height: 1.3),
            ),
          ),
        ],
      ),
    );

    return Container(
      key: const ValueKey('schedule_member_card'),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _scheduleBorder(accent)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          row(Icons.person_outline_rounded, 'Member', memberName),
          row(Icons.event_note_outlined, 'Title', title),
          if (notes.isNotEmpty)
            row(
              Icons.sticky_note_2_outlined,
              'Notes',
              '"$notes"',
              italic: true,
            ),
        ],
      ),
    );
  }
}

class _ScheduleFieldLabel extends StatelessWidget {
  const _ScheduleFieldLabel(this.text, {required this.accent});
  final String text;
  final Color accent;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6, left: 2),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
        color: accent,
      ),
    ),
  );
}

/// Start / End time controls: side by side, stacked when space is tight.
class _ScheduleTimeRow extends StatelessWidget {
  const _ScheduleTimeRow({
    required this.accent,
    required this.start,
    required this.end,
  });

  final Color accent;
  final Widget start;
  final Widget end;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final sideBySide = c.maxWidth / 2 - 6 >= 120 * scale;
        final startCol = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _ScheduleFieldLabel('Start Time', accent: accent),
            start,
          ],
        );
        final endCol = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _ScheduleFieldLabel('End Time', accent: accent),
            end,
          ],
        );
        if (!sideBySide) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [startCol, const SizedBox(height: 14), endCol],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: startCol),
            const SizedBox(width: 12),
            Expanded(child: endCol),
          ],
        );
      },
    );
  }
}

/// Tappable field showing a date or time with an accent icon.
class _SchedulePickerField extends StatelessWidget {
  const _SchedulePickerField({
    super.key,
    required this.accent,
    required this.icon,
    required this.value,
    required this.selected,
    required this.semanticsLabel,
    required this.onTap,
  });

  final Color accent;
  final IconData icon;
  final String value;
  final bool selected;
  final String semanticsLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: semanticsLabel,
      excludeSemantics: true,
      child: Material(
        color: selected ? _scheduleSoft(accent) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            constraints: const BoxConstraints(minHeight: 50),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: enabled
                    ? accent.withValues(alpha: 0.55)
                    : AdminTokens.border,
                width: 1.3,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 19,
                  color: enabled ? accent : AdminTokens.muted,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    value,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: enabled ? AdminTokens.text : AdminTokens.muted,
                    ),
                  ),
                ),
                Icon(
                  Icons.expand_more_rounded,
                  size: 20,
                  color: enabled ? accent : AdminTokens.muted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Prompts for an optional rejection reason and runs `onReject` while keeping
/// the dialog open on API failure so the user can retry without losing input.
///
/// An empty reason sends [defaultReason] (same as the web). On failure the
/// typed reason is kept, the error shows inline and in a snackbar, and the
/// user can retry.
Future<bool> showRejectAppointmentDialog({
  required BuildContext context,
  required String defaultReason,
  required Future<void> Function(String reason) onReject,
  Color accentColor = AdminTokens.olive,
}) async {
  final rejected = await showDialog<bool>(
    context: context,
    builder: (dialogCtx) => _RejectAppointmentDialog(
      defaultReason: defaultReason,
      onReject: onReject,
      accent: accentColor,
    ),
  );
  return rejected == true;
}

class _RejectAppointmentDialog extends StatefulWidget {
  final String defaultReason;
  final Future<void> Function(String reason) onReject;

  const _RejectAppointmentDialog({
    required this.defaultReason,
    required this.onReject,
    required this.accent,
  });

  final Color accent;

  @override
  State<_RejectAppointmentDialog> createState() =>
      _RejectAppointmentDialogState();
}

class _RejectAppointmentDialogState extends State<_RejectAppointmentDialog> {
  final TextEditingController _controller = TextEditingController();
  bool _isSubmitting = false;
  String? _errorText;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _handleReject() async {
    if (_isSubmitting) return;
    setState(() {
      _isSubmitting = true;
      _errorText = null;
    });
    try {
      final reason = _controller.text.trim().isEmpty
          ? widget.defaultReason
          : _controller.text.trim();
      await widget.onReject(reason);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      final rawMsg = e.toString().replaceFirst('Exception: ', '').trim();
      final message = rawMsg.isNotEmpty ? rawMsg : 'Failed to reject request.';
      setState(() {
        _isSubmitting = false;
        _errorText = message;
      });
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(message), backgroundColor: AdminTokens.error),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = widget.accent;
    OutlineInputBorder border(Color c, double w) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: c, width: w),
    );
    const danger = Color(0xFFDC2626);

    return _ScheduleDialogFrame(
      accent: accent,
      title: 'Reject Appointment',
      icon: Icons.warning_amber_rounded,
      iconColor: AdminTokens.error,
      iconBackground: AdminTokens.errorSoft,
      scrollKey: const ValueKey('reject_dialog_scroll'),
      body: [
        const Text(
          'Are you sure you want to reject this appointment request?',
          key: ValueKey('reject_message'),
          style: TextStyle(
            fontSize: 14,
            height: 1.35,
            fontWeight: FontWeight.w600,
            color: AdminTokens.text,
          ),
        ),
        const SizedBox(height: 16),
        _ScheduleFieldLabel('Reason for rejection (optional)', accent: accent),
        TextField(
          key: const ValueKey('reject_reason_field'),
          controller: _controller,
          enabled: !_isSubmitting,
          minLines: 3,
          maxLines: 6,
          keyboardType: TextInputType.multiline,
          textCapitalization: TextCapitalization.sentences,
          cursorColor: accent,
          style: const TextStyle(fontSize: 14, color: AdminTokens.text),
          decoration: InputDecoration(
            hintText: 'e.g. Schedule conflict',
            hintStyle: const TextStyle(color: AdminTokens.muted),
            filled: true,
            fillColor: Colors.white,
            contentPadding: const EdgeInsets.all(14),
            border: border(_scheduleBorder(accent), 1.2),
            enabledBorder: border(_scheduleBorder(accent), 1.2),
            disabledBorder: border(AdminTokens.border, 1.2),
            focusedBorder: border(accent, 1.8),
          ),
        ),
        if (_errorText != null) ...[
          const SizedBox(height: 12),
          Container(
            key: const ValueKey('reject_error'),
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AdminTokens.errorSoft,
              borderRadius: BorderRadius.circular(AdminTokens.fieldRadius),
              border: Border.all(color: const Color(0xFFF3C7C2)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  size: 18,
                  color: AdminTokens.error,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _errorText!,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AdminTokens.error,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
      cancel: OutlinedButton(
        key: const ValueKey('reject_cancel_button'),
        style: OutlinedButton.styleFrom(
          foregroundColor: AdminTokens.sub,
          side: const BorderSide(color: AdminTokens.border),
          backgroundColor: Colors.white,
          minimumSize: const Size(0, AdminTokens.buttonHeight + 4),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        onPressed: _isSubmitting
            ? null
            : () => Navigator.of(context).pop(false),
        child: const Text(
          'Cancel',
          textAlign: TextAlign.center,
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      confirm: ElevatedButton(
        key: const ValueKey('reject_confirm_button'),
        style: ElevatedButton.styleFrom(
          backgroundColor: danger,
          foregroundColor: Colors.white,
          disabledBackgroundColor: danger.withValues(alpha: 0.55),
          disabledForegroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size(0, AdminTokens.buttonHeight + 4),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        onPressed: _isSubmitting ? null : _handleReject,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_isSubmitting) ...[
              const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Text(
                _isSubmitting ? 'Rejecting...' : 'Reject',
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
