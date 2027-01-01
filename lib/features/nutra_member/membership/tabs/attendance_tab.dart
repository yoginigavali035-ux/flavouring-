import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/constants/api_constants.dart';
import '../../../../core/services/api_service.dart';
import '../membership_theme.dart';
import '../models/nutra_membership_model.dart';

enum _CalendarDayMark { present, absent }

class AttendanceTab extends StatefulWidget {
  final int refreshSignal;
  final MembershipAttendanceFetcher? onFetchAttendance;
  final DateTime? currentDateOverride;

  const AttendanceTab({
    super.key,
    this.refreshSignal = 0,
    this.onFetchAttendance,
    this.currentDateOverride,
  });

  @override
  State<AttendanceTab> createState() => _AttendanceTabState();
}

class _AttendanceTabState extends State<AttendanceTab> {
  static const List<String> _weekdayLabels = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  static const List<String> _shortMonths = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  bool _isLoading = true;
  String? _error;

  List<AttendanceRecordModel> _records = [];
  AttendanceStatsModel _stats = AttendanceStatsModel(
    present: 0,
    absent: 0,
    attendanceRate: 0.0,
  );
  Map<int, _CalendarDayMark> _dayMarks = {};

  late DateTime _selectedMonth;

  DateTime get _now => widget.currentDateOverride ?? DateTime.now();

  DateTime get _maxSelectableMonth => DateTime(_now.year, _now.month, 1);

  bool get _canGoNextMonth => _selectedMonth.isBefore(_maxSelectableMonth);

  @override
  void initState() {
    super.initState();
    _selectedMonth = DateTime(_now.year, _now.month, 1);
    _fetchAttendance();
  }

  @override
  void didUpdateWidget(covariant AttendanceTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.refreshSignal != oldWidget.refreshSignal) {
      // Preserve _selectedMonth and reload attendance for that month.
      _fetchAttendance();
    }
  }

  void _changeMonth(DateTime targetMonth) {
    final normalized = DateTime(targetMonth.year, targetMonth.month, 1);
    if (normalized.isAfter(_maxSelectableMonth)) return;
    setState(() => _selectedMonth = normalized);
    _fetchAttendance();
  }

  DateTime? _parseCalendarDate(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed.toLowerCase() == 'null') return null;
    final match = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})').firstMatch(trimmed);
    if (match != null) {
      final y = int.tryParse(match.group(1)!);
      final m = int.tryParse(match.group(2)!);
      final d = int.tryParse(match.group(3)!);
      if (y != null && m != null && d != null) {
        return DateTime(y, m, d);
      }
    }
    return MembershipTheme.parseDate(trimmed);
  }

  Map<int, _CalendarDayMark> _buildDayMarks(
    List<AttendanceRecordModel> records,
  ) {
    final marks = <int, _CalendarDayMark>{};
    for (final rec in records) {
      final d = _parseCalendarDate(rec.date);
      if (d == null) continue;
      if (d.year != _selectedMonth.year || d.month != _selectedMonth.month) {
        continue;
      }
      final st = rec.status.trim().toLowerCase();
      if (st == 'present') {
        marks[d.day] = _CalendarDayMark.present;
      } else if (st == 'absent') {
        marks[d.day] = _CalendarDayMark.absent;
      }
    }
    return marks;
  }

  Future<void> _fetchAttendance() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });

    final y = _selectedMonth.year;
    final m = _selectedMonth.month;

    try {
      Map<String, dynamic>? body;
      if (widget.onFetchAttendance != null) {
        body = await widget.onFetchAttendance!(y, m);
      } else {
        final mStr = m.toString().padLeft(2, '0');
        final res = await ApiService.get(
          '${ApiConstants.gymMyAttendance}?month=$mStr&year=$y',
        );
        if (res.data is Map) {
          body = Map<String, dynamic>.from(res.data as Map);
        }
      }

      if (!mounted) return;
      if (body == null || body['success'] == false) {
        setState(() => _error = 'Failed to load attendance records.');
        return;
      }

      final rawRecords =
          (body['attendance'] ?? body['data'] ?? <dynamic>[]) as List? ??
              <dynamic>[];
      final list = rawRecords
          .whereType<Map>()
          .map(
            (e) => AttendanceRecordModel.fromJson(Map<String, dynamic>.from(e)),
          )
          .toList();

      AttendanceStatsModel stats;
      if (body['stats'] is Map) {
        stats = AttendanceStatsModel.fromJson(
          Map<String, dynamic>.from(body['stats'] as Map),
        );
      } else {
        final presentCount =
            list.where((r) => r.status.toLowerCase() == 'present').length;
        final absentCount =
            list.where((r) => r.status.toLowerCase() == 'absent').length;
        final totalCount = presentCount + absentCount;
        final rate = totalCount > 0 ? (presentCount / totalCount) * 100 : 0.0;
        stats = AttendanceStatsModel(
          present: presentCount,
          absent: absentCount,
          totalWorkingDays: totalCount,
          attendanceRate: rate,
        );
      }

      setState(() {
        _records = list;
        _stats = stats;
        _dayMarks = _buildDayMarks(list);
        _error = null;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Failed to load attendance records.');
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _openMonthYearPicker() async {
    int dialogYear = _selectedMonth.year;
    final int maxYear = _maxSelectableMonth.year;
    final int maxMonth = _maxSelectableMonth.month;

    final DateTime? picked = await showDialog<DateTime>(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return Dialog(
              backgroundColor: MembershipTheme.warmWhite,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: const BorderSide(color: MembershipTheme.sageBorder),
              ),
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 24,
                vertical: 24,
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Select month',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: MembershipTheme.darkGreenText,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Close',
                          icon: const Icon(
                            Icons.close_rounded,
                            color: MembershipTheme.mutedText,
                          ),
                          onPressed: () => Navigator.of(ctx).pop(),
                          constraints: const BoxConstraints(
                            minWidth: 36,
                            minHeight: 36,
                          ),
                          padding: EdgeInsets.zero,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: MembershipTheme.paleSage.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          IconButton(
                            tooltip: 'Previous year',
                            onPressed: () =>
                                setDialogState(() => dialogYear -= 1),
                            icon: const Icon(
                              Icons.chevron_left_rounded,
                              color: MembershipTheme.darkGreenText,
                            ),
                          ),
                          Text(
                            '$dialogYear',
                            style: const TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w800,
                              color: MembershipTheme.darkGreenText,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Next year',
                            onPressed: dialogYear < maxYear
                                ? () => setDialogState(() => dialogYear += 1)
                                : null,
                            icon: Icon(
                              Icons.chevron_right_rounded,
                              color: dialogYear < maxYear
                                  ? MembershipTheme.darkGreenText
                                  : MembershipTheme.mutedText
                                      .withValues(alpha: 0.4),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    for (int row = 0; row < 4; row++) ...[
                      if (row > 0) const SizedBox(height: 8),
                      Row(
                        children: [
                          for (int col = 0; col < 3; col++) ...[
                            if (col > 0) const SizedBox(width: 8),
                            Expanded(
                              child: _monthPickerCell(
                                ctx: ctx,
                                year: dialogYear,
                                month: row * 3 + col + 1,
                                maxYear: maxYear,
                                maxMonth: maxMonth,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    if (picked != null && mounted) {
      _changeMonth(picked);
    }
  }

  Widget _monthPickerCell({
    required BuildContext ctx,
    required int year,
    required int month,
    required int maxYear,
    required int maxMonth,
  }) {
    final bool isFuture =
        year > maxYear || (year == maxYear && month > maxMonth);
    final bool isSelected =
        year == _selectedMonth.year && month == _selectedMonth.month;

    return InkWell(
      onTap: isFuture
          ? null
          : () => Navigator.of(ctx).pop(DateTime(year, month, 1)),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isSelected
              ? MembershipTheme.forestGreen
              : (isFuture ? Colors.transparent : Colors.white),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected
                ? MembershipTheme.forestGreen
                : (isFuture
                    ? Colors.transparent
                    : MembershipTheme.sageBorder),
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            _shortMonths[month - 1],
            maxLines: 1,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
              color: isSelected
                  ? Colors.white
                  : (isFuture
                      ? MembershipTheme.mutedText.withValues(alpha: 0.4)
                      : MembershipTheme.darkGreenText),
            ),
          ),
        ),
      ),
    );
  }

  String _formatTime(String timeStr) {
    if (timeStr.isEmpty || timeStr == 'null') return '—';
    final parsed = DateTime.tryParse(timeStr);
    if (parsed == null) return timeStr;
    int h = parsed.hour;
    final m = parsed.minute.toString().padLeft(2, '0');
    final ampm = h >= 12 ? 'PM' : 'AM';
    if (h > 12) h -= 12;
    if (h == 0) h = 12;
    return '${h.toString().padLeft(2, '0')}:$m $ampm';
  }

  @override
  Widget build(BuildContext context) {
    final workingDays = _stats.workingDays;
    final rateLabel = workingDays == 0
        ? '—'
        : '${(_stats.attendanceRate - _stats.attendanceRate.round()).abs() < 0.05 ? _stats.attendanceRate.round().toString() : _stats.attendanceRate.toStringAsFixed(1)}%';

    return RefreshIndicator(
      onRefresh: _fetchAttendance,
      color: MembershipTheme.forestGreen,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          // ── Attendance Calendar Card ──
          _buildCalendarCard(),
          const SizedBox(height: 14),

          // ── Compact 2x2 Summary Card ──
          Container(
            decoration: BoxDecoration(
              color: MembershipTheme.warmWhite,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: MembershipTheme.cardBorder),
            ),
            child: Column(
              children: [
                IntrinsicHeight(
                  child: Row(
                    children: [
                      Expanded(
                        child: _summaryCell(
                          label: 'Present',
                          value: '${_stats.present}',
                        ),
                      ),
                      const VerticalDivider(
                        width: 1,
                        thickness: 1,
                        color: MembershipTheme.paleSage,
                      ),
                      Expanded(
                        child: _summaryCell(
                          label: 'Absent',
                          value: '${_stats.absent}',
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(
                  height: 1,
                  thickness: 1,
                  color: MembershipTheme.paleSage,
                ),
                IntrinsicHeight(
                  child: Row(
                    children: [
                      Expanded(
                        child: _summaryCell(
                          label: 'Working days',
                          value: '$workingDays',
                        ),
                      ),
                      const VerticalDivider(
                        width: 1,
                        thickness: 1,
                        color: MembershipTheme.paleSage,
                      ),
                      Expanded(
                        child: _summaryCell(
                          label: 'Attendance rate',
                          value: rateLabel,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // ── Attendance log header ──
          const Row(
            children: [
              Icon(
                Icons.event_note_outlined,
                color: MembershipTheme.forestGreen,
                size: 20,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Attendance log',
                  style: TextStyle(
                    fontSize: 17.5,
                    fontWeight: FontWeight.w800,
                    color: MembershipTheme.darkGreenText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          if (_isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(
                child: CircularProgressIndicator(
                  color: MembershipTheme.forestGreen,
                ),
              ),
            )
          else if (_error != null)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: MembershipTheme.errorBg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: MembershipTheme.errorBorder),
              ),
              child: Column(
                children: [
                  Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: MembershipTheme.errorText,
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _fetchAttendance,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: MembershipTheme.darkGreenText,
                      backgroundColor: MembershipTheme.warmWhite,
                      side: const BorderSide(color: MembershipTheme.sageBorder),
                    ),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text(
                      'Retry',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            )
          else if (_records.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
              decoration: BoxDecoration(
                color: MembershipTheme.warmWhite,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: MembershipTheme.cardBorder),
              ),
              child: const Column(
                children: [
                  MembershipCalendarEmptyIllustration(size: 92),
                  SizedBox(height: 10),
                  Text(
                    'No attendance recorded',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: MembershipTheme.darkGreenText,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Choose another month to see earlier records.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13.5,
                      color: MembershipTheme.mutedText,
                    ),
                  ),
                ],
              ),
            )
          else
            for (int i = 0; i < _records.length; i++) ...[
              if (i > 0) const SizedBox(height: 10),
              _recordTile(_records[i]),
            ],
        ],
      ),
    );
  }

  Widget _buildCalendarCard() {
    final y = _selectedMonth.year;
    final m = _selectedMonth.month;
    final firstDay = DateTime(y, m, 1);
    final leadingEmpty = firstDay.weekday - 1;
    final daysInMonth = DateTime(y, m + 1, 0).day;
    final totalCells = ((leadingEmpty + daysInMonth + 6) ~/ 7) * 7;
    final weekCount = totalCells ~/ 7;
    final monthTitle = DateFormat('MMMM yyyy').format(_selectedMonth);

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(
        color: MembershipTheme.warmWhite,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: MembershipTheme.cardBorder),
      ),
      child: Column(
        children: [
          // Month Navigation & Picker Trigger
          Row(
            children: [
              IconButton(
                tooltip: 'Previous month',
                onPressed: () => _changeMonth(DateTime(y, m - 1, 1)),
                icon: const Icon(
                  Icons.chevron_left_rounded,
                  color: MembershipTheme.darkGreenText,
                ),
                constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
                padding: EdgeInsets.zero,
              ),
              Expanded(
                child: Semantics(
                  button: true,
                  label: 'Pick month and year',
                  child: InkWell(
                    onTap: _openMonthYearPicker,
                    borderRadius: BorderRadius.circular(10),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 8,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.calendar_today_outlined,
                            size: 16,
                            color: MembershipTheme.forestGreen,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              monthTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: MembershipTheme.darkGreenText,
                              ),
                            ),
                          ),
                          const SizedBox(width: 2),
                          const Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 20,
                            color: MembershipTheme.forestGreen,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Next month',
                onPressed: _canGoNextMonth
                    ? () => _changeMonth(DateTime(y, m + 1, 1))
                    : null,
                icon: Icon(
                  Icons.chevron_right_rounded,
                  color: _canGoNextMonth
                      ? MembershipTheme.darkGreenText
                      : MembershipTheme.mutedText.withValues(alpha: 0.35),
                ),
                constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
                padding: EdgeInsets.zero,
              ),
            ],
          ),
          const SizedBox(height: 6),

          // Weekday Headings (Mon .. Sun)
          Row(
            children: [
              for (final wd in _weekdayLabels)
                Expanded(
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        wd,
                        maxLines: 1,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: MembershipTheme.mutedText,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),

          // Dates Grid
          for (int w = 0; w < weekCount; w++) ...[
            if (w > 0) const SizedBox(height: 6),
            Row(
              children: [
                for (int col = 0; col < 7; col++)
                  Expanded(
                    child: _buildDayCell(
                      dayNumber: (w * 7 + col) - leadingEmpty + 1,
                      daysInMonth: daysInMonth,
                    ),
                  ),
              ],
            ),
          ],

          const SizedBox(height: 10),
          const Divider(height: 1, color: MembershipTheme.paleSage),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _legendDot(
                color: MembershipTheme.forestGreen,
                label: 'Present',
              ),
              const SizedBox(width: 20),
              _legendDot(
                color: MembershipTheme.errorText,
                label: 'Absent',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDayCell({
    required int dayNumber,
    required int daysInMonth,
  }) {
    if (dayNumber < 1 || dayNumber > daysInMonth) {
      return const SizedBox(height: 38);
    }

    final _CalendarDayMark? mark = _dayMarks[dayNumber];
    final bool isPresent = mark == _CalendarDayMark.present;
    final bool isAbsent = mark == _CalendarDayMark.absent;

    final Color bgColor = isPresent
        ? MembershipTheme.mintSelectedFill
        : (isAbsent ? MembershipTheme.errorBg : Colors.transparent);
    final Color? borderColor = isPresent
        ? MembershipTheme.forestGreen
        : (isAbsent ? MembershipTheme.errorBorder : null);
    final Color textColor = isAbsent
        ? MembershipTheme.errorText
        : (isPresent
            ? MembershipTheme.forestGreen
            : MembershipTheme.darkGreenText);

    return Semantics(
      container: true,
      excludeSemantics: true,
      label: isPresent
          ? 'Day $dayNumber, Present'
          : (isAbsent ? 'Day $dayNumber, Absent' : 'Day $dayNumber'),
      child: Center(
        child: Container(
          width: 34,
          height: 38,
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(10),
            border: borderColor != null ? Border.all(color: borderColor) : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '$dayNumber',
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight:
                        (isPresent || isAbsent) ? FontWeight.w800 : FontWeight.w600,
                    color: textColor,
                  ),
                ),
              ),
              if (isPresent || isAbsent) ...[
                const SizedBox(height: 2),
                Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    color: isPresent
                        ? MembershipTheme.forestGreen
                        : MembershipTheme.errorText,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _legendDot({required Color color, required String label}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: MembershipTheme.mutedText,
          ),
        ),
      ],
    );
  }

  Widget _summaryCell({required String label, required String value}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 13.5,
              color: MembershipTheme.mutedText,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: MembershipTheme.darkGreenText,
            ),
          ),
        ],
      ),
    );
  }

  Widget _recordTile(AttendanceRecordModel r) {
    final isPresent = r.status.toLowerCase() == 'present';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: MembershipTheme.warmWhite,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: MembershipTheme.cardBorder),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: isPresent
                  ? MembershipTheme.mintSelectedFill
                  : MembershipTheme.errorBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              isPresent ? Icons.how_to_reg_rounded : Icons.person_off_rounded,
              color: isPresent
                  ? MembershipTheme.forestGreen
                  : MembershipTheme.errorText,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  MembershipTheme.formatDate(r.date),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14.5,
                    color: MembershipTheme.darkGreenText,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'In: ${_formatTime(r.checkInTime)} · Out: ${_formatTime(r.checkOutTime)}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: MembershipTheme.mutedText,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: isPresent
                      ? MembershipTheme.mintSelectedFill
                      : MembershipTheme.errorBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  r.status,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: isPresent
                        ? MembershipTheme.forestGreen
                        : MembershipTheme.errorText,
                  ),
                ),
              ),
              if (r.totalHours != '—' && r.totalHours.trim().isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  '${r.totalHours} hrs',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: MembershipTheme.mutedText,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
