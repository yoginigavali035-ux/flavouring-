import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../ui/admin_panels.dart';
import '../ui/admin_ui.dart';
import 'calendar_api.dart';
import 'calendar_logic.dart';

// ── Colours per category ────────────────────────────────────────────────────

const _apptFg = Color(BrandHex.staffDeep);
const _apptBg = Color(BrandHex.staffTintSoft);
const _doneBg = Color(0xFFEDEFEC);

Color categoryColor(CalendarCategory c) => switch (c) {
  CalendarCategory.session => AdminTokens.olive,
  CalendarCategory.appointment => _apptFg,
  CalendarCategory.completed => AdminTokens.muted,
  CalendarCategory.cancelled => AdminTokens.error,
};

Color categorySoft(CalendarCategory c) => switch (c) {
  CalendarCategory.session => AdminTokens.oliveSoft,
  CalendarCategory.appointment => _apptBg,
  CalendarCategory.completed => _doneBg,
  CalendarCategory.cancelled => AdminTokens.errorSoft,
};

/// Calendar tab of Sessions & Calendar: Month / Week / Day views over the
/// real sessions and appointments.
class CalendarTab extends StatefulWidget {
  const CalendarTab({
    super.key,
    this.api = const CalendarApi(),
    this.reload,
    this.clock = DateTime.now,
  });

  final CalendarApi api;

  /// Bumped by the screen's refresh button / tab switch.
  final ValueListenable<int>? reload;

  /// Injectable for tests.
  final DateTime Function() clock;

  @override
  State<CalendarTab> createState() => _CalendarTabState();
}

class _CalendarTabState extends State<CalendarTab> {
  CalendarView _view = CalendarView.month;
  late DateTime _focus = dayOnly(widget.clock());
  int _dir = 0;
  CalendarLoad? _data;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    widget.reload?.addListener(_load);
    _load();
  }

  @override
  void didUpdateWidget(CalendarTab old) {
    super.didUpdateWidget(old);
    if (old.reload != widget.reload) {
      old.reload?.removeListener(_load);
      widget.reload?.addListener(_load);
    }
  }

  @override
  void dispose() {
    widget.reload?.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    try {
      final d = await widget.api.load();
      if (!mounted) return;
      setState(() {
        _data = d;
        _failed = d.errors.length == 2;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<CalendarEvent> get _events => _data?.events ?? const [];
  DateTime get _now => widget.clock();

  void _shift(int dir) => setState(() {
    _dir = dir;
    _focus = shiftPeriod(_view, _focus, dir);
  });

  void _today() => setState(() {
    final t = dayOnly(_now);
    _dir = t.isBefore(_focus) ? -1 : 1;
    _focus = t;
  });

  void _select(DateTime d) => setState(() {
    if (_view == CalendarView.month &&
        (d.month != _focus.month || d.year != _focus.year)) {
      _dir = d.isBefore(_focus) ? -1 : 1;
    }
    _focus = dayOnly(d);
  });

  void _setView(CalendarView v) => setState(() {
    _dir = 0;
    _view = v;
  });

  String get _periodKey => switch (_view) {
    CalendarView.month => '${_focus.year}-${_focus.month}',
    CalendarView.week => weekStart(_focus).toIso8601String(),
    CalendarView.day => _focus.toIso8601String(),
  };

  // ── Build ───────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[_controls()];
    if (_loading && _data == null) {
      children.add(
        const Padding(
          padding: EdgeInsets.all(48),
          child: Center(
            child: CircularProgressIndicator(color: AdminTokens.olive),
          ),
        ),
      );
    } else if (_failed) {
      children.add(_errorCard());
    } else {
      if (_loading) {
        children.add(
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: LinearProgressIndicator(
              minHeight: 2,
              color: AdminTokens.olive,
              backgroundColor: AdminTokens.oliveSoft,
            ),
          ),
        );
      }
      final errs = _data?.errors ?? const [];
      if (errs.isNotEmpty) children.add(_partialBanner(errs.single));
      children.add(const SizedBox(height: 12));
      children.add(_animatedBody());
      final unscheduled = _data?.unscheduled ?? 0;
      if (unscheduled > 0) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              '$unscheduled appointment request${unscheduled == 1 ? '' : 's'} without a date ${unscheduled == 1 ? 'is' : 'are'} not shown on the calendar.',
              key: const ValueKey('cal_unscheduled'),
              style: const TextStyle(fontSize: 12, color: AdminTokens.sub),
            ),
          ),
        );
      }
    }

    return RefreshIndicator(
      color: AdminTokens.olive,
      onRefresh: _load,
      child: ListView(
        key: const ValueKey('cal_list'),
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 100),
        children: children,
      ),
    );
  }

  Widget _animatedBody() {
    final reduce = adminReduceMotion(context);
    final dir = _dir;
    return AnimatedSwitcher(
      duration: reduce ? Duration.zero : const Duration(milliseconds: 260),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.topCenter,
        children: [...previous, ?current],
      ),
      transitionBuilder: (child, a) {
        final incoming = child.key == ValueKey('$_view|$_periodKey');
        final dx = dir == 0 ? 0.0 : (incoming ? 0.12 * dir : -0.12 * dir);
        return FadeTransition(
          opacity: a,
          child: SlideTransition(
            position: Tween(
              begin: Offset(dx, dir == 0 ? 0.02 : 0),
              end: Offset.zero,
            ).animate(a),
            child: child,
          ),
        );
      },
      child: KeyedSubtree(
        key: ValueKey('$_view|$_periodKey'),
        child: switch (_view) {
          CalendarView.month => _monthBody(),
          CalendarView.week => _weekBody(),
          CalendarView.day => _dayBody(),
        },
      ),
    );
  }

  // ── Controls card ───────────────────────────────────────────────────────

  Widget _controls() {
    Widget arrow(IconData i, String key, String tip, VoidCallback onTap) =>
        AdminPressScale(
          child: Material(
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: const BorderSide(color: AdminTokens.border),
            ),
            child: InkWell(
              key: ValueKey(key),
              borderRadius: BorderRadius.circular(10),
              onTap: onTap,
              child: SizedBox(
                width: 44,
                height: 44,
                child: Icon(i, color: AdminTokens.text, semanticLabel: tip),
              ),
            ),
          ),
        );
    final prevLabel = switch (_view) {
      CalendarView.month => 'Previous month',
      CalendarView.week => 'Previous week',
      CalendarView.day => 'Previous day',
    };
    final nextLabel = prevLabel.replaceFirst('Previous', 'Next');
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: AdminTokens.cardDecoration(),
      child: Column(
        children: [
          Row(
            children: [
              arrow(
                Icons.chevron_left_rounded,
                'cal_prev',
                prevLabel,
                () => _shift(-1),
              ),
              const SizedBox(width: 8),
              AdminPressScale(
                child: OutlinedButton(
                  key: const ValueKey('cal_today'),
                  style:
                      adminSecondaryButtonStyle(
                        foreground: AdminTokens.olive,
                      ).copyWith(
                        backgroundColor: const WidgetStatePropertyAll(
                          AdminTokens.oliveSoft,
                        ),
                        side: const WidgetStatePropertyAll(
                          BorderSide(color: Colors.transparent),
                        ),
                        padding: const WidgetStatePropertyAll(
                          EdgeInsets.symmetric(horizontal: 14),
                        ),
                      ),
                  onPressed: _today,
                  child: const Text(
                    'Today',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AnimatedSwitcher(
                  duration: adminDuration(context, 200),
                  child: FittedBox(
                    key: ValueKey('${_view}_$_focus'),
                    fit: BoxFit.scaleDown,
                    child: Text(
                      periodTitle(_view, _focus),
                      key: const ValueKey('cal_title'),
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: AdminTokens.text,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              arrow(
                Icons.chevron_right_rounded,
                'cal_next',
                nextLabel,
                () => _shift(1),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _segmented(),
        ],
      ),
    );
  }

  Widget _segmented() {
    Widget opt(CalendarView v, String label) {
      final sel = _view == v;
      return Expanded(
        child: Semantics(
          selected: sel,
          button: true,
          label: '$label view',
          excludeSemantics: true,
          child: GestureDetector(
            key: ValueKey('cal_view_${v.name}'),
            behavior: HitTestBehavior.opaque,
            onTap: () => _setView(v),
            child: AnimatedContainer(
              duration: adminDuration(context, 220),
              curve: Curves.easeOutCubic,
              height: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: sel ? AdminTokens.olive : Colors.transparent,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: sel ? FontWeight.w800 : FontWeight.w600,
                  color: sel ? Colors.white : AdminTokens.text,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AdminTokens.background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          opt(CalendarView.month, 'Month'),
          opt(CalendarView.week, 'Week'),
          opt(CalendarView.day, 'Day'),
        ],
      ),
    );
  }

  // ── Month ───────────────────────────────────────────────────────────────

  Widget _monthBody() {
    final days = monthGrid(_focus);
    final now = _now;
    const names = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          key: const ValueKey('cal_month_grid'),
          padding: const EdgeInsets.fromLTRB(8, 10, 8, 10),
          decoration: AdminTokens.cardDecoration(),
          child: Column(
            children: [
              Row(
                children: [
                  for (final n in names)
                    Expanded(
                      child: Center(
                        child: Text(
                          n,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AdminTokens.sub,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              for (var w = 0; w < days.length; w += 7)
                Row(
                  children: [
                    for (final d in days.sublist(w, w + 7))
                      Expanded(
                        child: _dayCell(
                          d,
                          inMonth: d.month == _focus.month,
                          today: sameDay(d, now),
                        ),
                      ),
                  ],
                ),
              const SizedBox(height: 8),
              const Divider(height: 1, color: AdminTokens.border),
              const SizedBox(height: 10),
              _legend(),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _selectedSection(),
      ],
    );
  }

  Widget _dayCell(DateTime d, {required bool inMonth, required bool today}) {
    final sel = sameDay(d, _focus);
    final evs = eventsOn(_events, d);
    final now = _now;
    final dots = evs
        .take(3)
        .map((e) => categoryColor(categoryOf(e, now)))
        .toList();
    final label =
        '${DateFormat('EEEE d MMMM').format(d)}, ${evs.isEmpty ? 'no events' : '${evs.length} event${evs.length == 1 ? '' : 's'}'}';
    return Padding(
      padding: const EdgeInsets.all(2),
      child: Semantics(
        button: true,
        selected: sel,
        label: label,
        excludeSemantics: true,
        child: InkWell(
          key: ValueKey('cal_day_${DateFormat('yyyy-MM-dd').format(d)}'),
          borderRadius: BorderRadius.circular(10),
          onTap: () => _select(d),
          child: AnimatedContainer(
            duration: adminDuration(context, 200),
            curve: Curves.easeOutCubic,
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              color: sel
                  ? AdminTokens.olive
                  : (today ? AdminTokens.oliveSoft : Colors.transparent),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: today && !sel
                    ? AdminTokens.olive.withValues(alpha: 0.4)
                    : Colors.transparent,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${d.day}',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: sel || today
                        ? FontWeight.w800
                        : FontWeight.w600,
                    color: sel
                        ? Colors.white
                        : (inMonth ? AdminTokens.text : AdminTokens.muted),
                  ),
                ),
                const SizedBox(height: 4),
                SizedBox(
                  height: 6,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (final c in dots)
                        Container(
                          width: 6,
                          height: 6,
                          margin: const EdgeInsets.symmetric(horizontal: 1),
                          decoration: BoxDecoration(
                            color: sel ? Colors.white : c,
                            shape: BoxShape.circle,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _legend() {
    Widget item(CalendarCategory c, String l) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            color: categoryColor(c),
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 5),
        Text(
          l,
          style: const TextStyle(
            fontSize: 12,
            color: AdminTokens.sub,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 14,
      runSpacing: 6,
      children: [
        item(CalendarCategory.session, 'Sessions'),
        item(CalendarCategory.appointment, 'Appointments'),
        item(CalendarCategory.completed, 'Completed'),
        item(CalendarCategory.cancelled, 'Cancelled'),
      ],
    );
  }

  Widget _selectedSection() {
    final evs = eventsOn(_events, _focus);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Scheduled Events – ${DateFormat('d MMM yyyy').format(_focus)} (${evs.length})',
          key: const ValueKey('cal_selected_title'),
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: AdminTokens.text,
          ),
        ),
        const SizedBox(height: 10),
        ..._eventList(evs),
      ],
    );
  }

  List<Widget> _eventList(List<CalendarEvent> evs) {
    if (evs.isEmpty) return [_emptyDay()];
    return [
      for (var i = 0; i < evs.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: AdminEntrance(
            index: i,
            child: CalendarEventCard(
              event: evs[i],
              now: _now,
              onTap: () => _openEvent(evs[i]),
            ),
          ),
        ),
    ];
  }

  Widget _emptyDay() => AdminEntrance(
    index: 0,
    child: Container(
      key: const ValueKey('cal_empty_day'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
      decoration: AdminTokens.cardDecoration(),
      child: const Column(
        children: [
          AdminIconBox(Icons.event_busy_rounded, size: 52),
          SizedBox(height: 12),
          Text(
            'No events scheduled for this date.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
              color: AdminTokens.text,
            ),
          ),
          SizedBox(height: 4),
          Text(
            'No sessions or appointments on this day.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: AdminTokens.sub),
          ),
        ],
      ),
    ),
  );

  // ── Week ────────────────────────────────────────────────────────────────

  Widget _weekBody() {
    final days = weekDays(_focus);
    final now = _now;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          key: const ValueKey('cal_week_strip'),
          padding: const EdgeInsets.all(6),
          decoration: AdminTokens.cardDecoration(),
          child: Row(
            children: [
              for (final d in days)
                Expanded(child: _stripDay(d, today: sameDay(d, now))),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          key: const ValueKey('cal_week_agenda'),
          decoration: AdminTokens.cardDecoration(),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < days.length; i++) ...[
                if (i > 0) const Divider(height: 1, color: AdminTokens.border),
                _agendaRow(days[i], today: sameDay(days[i], now)),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _stripDay(DateTime d, {required bool today}) {
    final sel = sameDay(d, _focus);
    final evs = eventsOn(_events, d);
    final now = _now;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Semantics(
        button: true,
        selected: sel,
        label: '${DateFormat('EEEE d MMMM').format(d)}, ${evs.length} events',
        excludeSemantics: true,
        child: InkWell(
          key: ValueKey('cal_strip_${DateFormat('yyyy-MM-dd').format(d)}'),
          borderRadius: BorderRadius.circular(12),
          onTap: () => _select(d),
          child: AnimatedContainer(
            duration: adminDuration(context, 200),
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: sel
                  ? AdminTokens.olive
                  : (today ? AdminTokens.oliveSoft : Colors.transparent),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    DateFormat('EEE').format(d),
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: sel ? Colors.white70 : AdminTokens.sub,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${d.day}',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: sel ? Colors.white : AdminTokens.text,
                  ),
                ),
                const SizedBox(height: 3),
                SizedBox(
                  height: 6,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (final e in evs.take(3))
                        Container(
                          width: 5,
                          height: 5,
                          margin: const EdgeInsets.symmetric(horizontal: 1),
                          decoration: BoxDecoration(
                            color: sel
                                ? Colors.white
                                : categoryColor(categoryOf(e, now)),
                            shape: BoxShape.circle,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _agendaRow(DateTime d, {required bool today}) {
    final evs = eventsOn(_events, d);
    final sel = sameDay(d, _focus);
    return AnimatedContainer(
      key: ValueKey('cal_agenda_${DateFormat('yyyy-MM-dd').format(d)}'),
      duration: adminDuration(context, 200),
      color: sel ? AdminTokens.oliveSoft.withValues(alpha: 0.45) : Colors.white,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: () => _select(d),
              child: Container(
                width: 58,
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: const BoxDecoration(
                  border: Border(right: BorderSide(color: AdminTokens.border)),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      DateFormat('EEE').format(d),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AdminTokens.sub,
                      ),
                    ),
                    Text(
                      DateFormat('dd').format(d),
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: today ? AdminTokens.olive : AdminTokens.text,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: evs.isEmpty
                    ? const Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: EdgeInsets.only(left: 6),
                          child: Text(
                            'No events',
                            style: TextStyle(
                              fontSize: 13,
                              color: AdminTokens.muted,
                            ),
                          ),
                        ),
                      )
                    : Column(
                        children: [
                          for (var i = 0; i < evs.length; i++)
                            Padding(
                              padding: EdgeInsets.only(
                                bottom: i == evs.length - 1 ? 0 : 6,
                              ),
                              child: CalendarEventCard(
                                event: evs[i],
                                now: _now,
                                compact: true,
                                onTap: () => _openEvent(evs[i]),
                              ),
                            ),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Day ─────────────────────────────────────────────────────────────────

  Widget _dayBody() {
    final evs = eventsOn(_events, _focus);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(width: 3, height: 18, color: AdminTokens.olive),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Total Events: ${evs.length}',
                key: const ValueKey('cal_day_total'),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AdminTokens.text,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ..._eventList(evs),
      ],
    );
  }

  // ── States ──────────────────────────────────────────────────────────────

  Widget _errorCard() => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Container(
      key: const ValueKey('cal_error'),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
      decoration: AdminTokens.cardDecoration(),
      child: Column(
        children: [
          const AdminIconBox(
            Icons.cloud_off_rounded,
            size: 56,
            color: AdminTokens.error,
            bg: AdminTokens.errorSoft,
          ),
          const SizedBox(height: 12),
          const Text(
            'Could not load the calendar',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AdminTokens.text,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Check your connection and try again.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: AdminTokens.sub),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            key: const ValueKey('cal_retry'),
            style: adminPrimaryButtonStyle(),
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Retry'),
          ),
        ],
      ),
    ),
  );

  Widget _partialBanner(String what) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Container(
      key: const ValueKey('cal_partial_error'),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AdminTokens.warningSoft,
        borderRadius: BorderRadius.circular(AdminTokens.fieldRadius),
        border: Border.all(color: AdminTokens.warning.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.info_outline_rounded,
            color: AdminTokens.warning,
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Some $what could not be loaded. Pull down or tap refresh to retry.',
              style: const TextStyle(fontSize: 12.5, color: AdminTokens.text),
            ),
          ),
        ],
      ),
    ),
  );

  void _openEvent(CalendarEvent e) =>
      showCalendarEventDetails(context, e, now: _now);
}

// ── Event card ───────────────────────────────────────────────────────────────

class CalendarEventCard extends StatelessWidget {
  const CalendarEventCard({
    super.key,
    required this.event,
    required this.now,
    required this.onTap,
    this.compact = false,
  });
  final CalendarEvent event;
  final DateTime now;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final cat = categoryOf(event, now);
    final fg = categoryColor(cat);
    final soft = categorySoft(cat);
    final kindLabel = event.isSession ? 'Session' : 'Appointment';
    final icon = event.isSession
        ? Icons.video_camera_front_outlined
        : Icons.event_available_outlined;

    Widget line(IconData i, String label) => Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Row(
        children: [
          Icon(i, size: 15, color: AdminTokens.sub),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                color: AdminTokens.sub,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );

    if (compact) {
      return Material(
        color: soft.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          key: ValueKey('cal_event_${event.id}'),
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: fg, width: 3)),
            ),
            child: Row(
              children: [
                Icon(icon, size: 18, color: fg),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        event.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: AdminTokens.text,
                        ),
                      ),
                      Text(
                        timeRange(event),
                        style: const TextStyle(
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
        ),
      );
    }

    return Container(
      decoration: AdminTokens.cardDecoration(),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: ValueKey('cal_event_${event.id}'),
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: fg, width: 4)),
            ),
            padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AdminIconBox(icon, size: 40, color: fg, bg: soft),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        event.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AdminTokens.text,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          CalendarPill(
                            label: kindLabel,
                            fg: event.isSession ? AdminTokens.olive : _apptFg,
                            bg: event.isSession
                                ? AdminTokens.oliveSoft
                                : _apptBg,
                          ),
                          CalendarPill(
                            label: statusLabel(event, now),
                            fg: fg,
                            bg: soft,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      line(Icons.schedule_rounded, timeRange(event)),
                      if (event.member.isNotEmpty)
                        line(
                          Icons.person_outline_rounded,
                          'Member: ${event.member}',
                        ),
                      if (event.trainer.isNotEmpty)
                        line(Icons.badge_outlined, 'Trainer: ${event.trainer}'),
                    ],
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Icon(
                    Icons.chevron_right_rounded,
                    color: AdminTokens.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class CalendarPill extends StatelessWidget {
  const CalendarPill({
    super.key,
    required this.label,
    required this.fg,
    required this.bg,
  });
  final String label;
  final Color fg, bg;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      label,
      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: fg),
    ),
  );
}

// ── Event details ────────────────────────────────────────────────────────────

Future<void> showCalendarEventDetails(
  BuildContext context,
  CalendarEvent e, {
  required DateTime now,
}) {
  final cat = categoryOf(e, now);
  return showAdminPanel<void>(
    context,
    label: 'Close event details',
    builder: (wide) => Builder(
      builder: (ctx) {
        Widget row(IconData i, String label, Widget value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(i, size: 20, color: AdminTokens.olive),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AdminTokens.sub,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    value,
                  ],
                ),
              ),
            ],
          ),
        );
        Text val(String t) => Text(
          t,
          style: const TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
            color: AdminTokens.text,
          ),
        );
        final members = e.members;
        final duration = e.end?.difference(e.start).inMinutes;
        return AdminPanelSurface(
          wide: wide,
          maxWidth: 520,
          child: Column(
            key: const ValueKey('cal_event_details'),
            mainAxisSize: MainAxisSize.min,
            children: [
              AdminPanelHeader(
                icon: Icons.event_note_rounded,
                title: 'Event Details',
                handle: !wide,
                onClose: () => Navigator.pop(ctx),
              ),
              const Divider(height: 1, color: AdminTokens.border),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: categorySoft(cat).withValues(alpha: 0.7),
                          borderRadius: BorderRadius.circular(
                            AdminTokens.fieldRadius,
                          ),
                          border: Border(
                            left: BorderSide(
                              color: categoryColor(cat),
                              width: 4,
                            ),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              e.title,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: AdminTokens.text,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                CalendarPill(
                                  label: e.isSession
                                      ? 'Session'
                                      : 'Appointment',
                                  fg: e.isSession ? AdminTokens.olive : _apptFg,
                                  bg: Colors.white,
                                ),
                                CalendarPill(
                                  label: statusLabel(e, now),
                                  fg: categoryColor(cat),
                                  bg: Colors.white,
                                ),
                                if (e.type.isNotEmpty)
                                  CalendarPill(
                                    label: e.type,
                                    fg: AdminTokens.sub,
                                    bg: Colors.white,
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 4),
                      row(
                        Icons.calendar_today_outlined,
                        'Date',
                        val(DateFormat('EEE, d MMM yyyy').format(e.start)),
                      ),
                      const Divider(height: 1, color: AdminTokens.border),
                      row(
                        Icons.schedule_rounded,
                        'Time',
                        val(
                          duration != null && duration > 0
                              ? '${timeRange(e)}  ·  $duration min'
                              : timeRange(e),
                        ),
                      ),
                      const Divider(height: 1, color: AdminTokens.border),
                      row(
                        Icons.badge_outlined,
                        'Trainer',
                        val(e.trainer.isEmpty ? 'Unassigned' : e.trainer),
                      ),
                      const Divider(height: 1, color: AdminTokens.border),
                      row(
                        Icons.groups_outlined,
                        members.length > 1
                            ? 'Members (${members.length})'
                            : 'Member',
                        members.isEmpty
                            ? val(e.member == 'Global' ? 'All members' : '—')
                            : Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  for (final m in members)
                                    CalendarPill(
                                      label: m,
                                      fg: AdminTokens.text,
                                      bg: AdminTokens.background,
                                    ),
                                ],
                              ),
                      ),
                      if (e.notes.isNotEmpty) ...[
                        const Divider(height: 1, color: AdminTokens.border),
                        row(
                          Icons.notes_rounded,
                          'Notes',
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AdminTokens.background,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              e.notes,
                              style: const TextStyle(
                                fontSize: 13.5,
                                color: AdminTokens.text,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 6, 18, 14),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      key: const ValueKey('cal_event_close'),
                      style: adminPrimaryButtonStyle(),
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Close'),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}
