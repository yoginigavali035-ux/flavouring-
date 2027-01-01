import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';

import '../../../core/services/device_downloads.dart';
import '../../nutra_meal_plans/widgets/meal_ui_controls.dart';
import 'body_log_form_screen.dart';
import 'reports_api.dart';
import 'reports_calc.dart';
import 'reports_ui.dart';

const int kMaxPdfBytes = 10 * 1024 * 1024; // backend multer limit

/// Body Composition: Numeric Logs (per-member history, add/edit/delete) and
/// PDF Reports (upload with progress, view, download, delete).
class BodyCompTab extends StatefulWidget {
  const BodyCompTab({super.key, required this.api, this.onLogsChanged});
  final ReportsApi api;

  /// Called after a log is added/edited/deleted (Progress tab refreshes).
  final VoidCallback? onLogsChanged;

  @override
  State<BodyCompTab> createState() => BodyCompTabState();
}

class BodyCompTabState extends State<BodyCompTab>
    with AutomaticKeepAliveClientMixin {
  static const int pageSize = 15;
  static const int maxParallelHistory = 4;

  String _sub = 'numeric';
  Loadable<List<Map<String, dynamic>>> _members = const Loadable.idle();
  final Map<String, Loadable<List<Map<String, dynamic>>>> _history = {};
  final List<String> _historyQueue = [];
  int _historyRunning = 0;
  final Set<String> _expanded = {};
  final _searchCtrl = TextEditingController();
  String _query = '';
  int _visible = pageSize;

  /// PDF view: expanded member cards and the optional upload-date filter.
  final Set<String> _pdfExpanded = {};
  DateTime? _pdfDate;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> refresh() async {
    setState(() {
      _members = Loadable.loading(_members.data);
      _history.clear();
      _historyQueue.clear();
    });
    try {
      final list = await widget.api.fetchMembers();
      if (!mounted) return;
      setState(() => _members = Loadable.ready(list));
    } catch (e) {
      if (!mounted) return;
      setState(
        () => _members = Loadable.failed(reportErrorMessage(e), _members.data),
      );
    }
  }

  // ── History loading (lazy, max 4 in flight) ──────────────────────────────

  void _ensureHistory(String id) {
    if (id.isEmpty || _history.containsKey(id)) return;
    _history[id] = const Loadable.loading();
    _historyQueue.add(id);
    _pump();
  }

  void _pump() {
    while (_historyRunning < maxParallelHistory && _historyQueue.isNotEmpty) {
      final id = _historyQueue.removeAt(0);
      _historyRunning++;
      unawaited(
        _loadHistory(id).whenComplete(() {
          _historyRunning--;
          if (mounted) _pump();
        }),
      );
    }
  }

  Future<void> _loadHistory(String id) async {
    try {
      final list = await widget.api.fetchBodyHistory(id);
      if (!mounted) return;
      setState(() => _history[id] = Loadable.ready(sortByRecorded(list)));
    } catch (e) {
      if (!mounted) return;
      setState(() => _history[id] = Loadable.failed(reportErrorMessage(e)));
    }
  }

  void _reloadHistory(String id) {
    _history.remove(id);
    setState(() => _ensureHistory(id));
  }

  // ── Actions ──────────────────────────────────────────────────────────────

  Future<void> _openForm({
    String? memberId,
    Map<String, dynamic>? existing,
  }) async {
    final members = _members.data ?? const [];
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => BodyLogFormScreen(
          api: widget.api,
          members: members,
          memberId: memberId,
          existing: existing,
        ),
      ),
    );
    if (saved == true && mounted) {
      showReportSnack(
        context,
        existing == null ? 'Numeric log saved' : 'Numeric log updated',
      );
      if (memberId != null) {
        _reloadHistory(memberId);
        _expanded.add(memberId);
      } else {
        setState(() {
          _history.clear();
          _historyQueue.clear();
        });
      }
      widget.onLogsChanged?.call();
    }
  }

  Future<void> _deleteLog(String memberId, Map<String, dynamic> entry) async {
    final ok = await confirmDestructive(
      context,
      title: 'Delete this log?',
      message:
          'The log from ${fmtDate(entry['recordedAt'])} will be removed permanently.',
    );
    if (!ok || !mounted) return;
    try {
      await widget.api.deleteBodyLog(
        memberId,
        (entry['_id'] ?? entry['id']).toString(),
      );
      if (!mounted) return;
      showReportSnack(context, 'Log deleted');
      _reloadHistory(memberId);
      widget.onLogsChanged?.call();
    } catch (e) {
      if (mounted) showReportSnack(context, reportErrorMessage(e), error: true);
    }
  }

  List<Map<String, dynamic>> _filtered(List<Map<String, dynamic>> members) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return members;
    return members
        .where(
          (m) => [
            m['name'],
            m['fullName'],
            m['email'],
            m['phone'],
          ].any((v) => (v ?? '').toString().toLowerCase().contains(q)),
        )
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final members = _members.data;
    final header = <Widget>[
      ChoiceStrip<String>(
        keyPrefix: 'bodycomp_sub',
        expand: true,
        options: const [
          ('numeric', 'Numeric Logs', Icons.show_chart_rounded),
          ('pdf', 'PDF Reports', Icons.picture_as_pdf_outlined),
        ],
        selected: _sub,
        onSelected: (v) => setState(() {
          _sub = v;
          _visible = pageSize;
        }),
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: TextField(
              key: const ValueKey('bodycomp_search'),
              controller: _searchCtrl,
              onChanged: (v) => setState(() {
                _query = v;
                _visible = pageSize;
              }),
              decoration: RC.input(
                _sub == 'pdf'
                    ? 'Search member, email, report or date…'
                    : 'Search member by name or email…',
                icon: Icons.search_rounded,
                suffix: _query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.close_rounded, size: 20),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _query = '');
                        },
                      ),
              ),
            ),
          ),
          if (_sub == 'pdf') ...[const SizedBox(width: 8), _pdfDateButton()],
        ],
      ),
      const SizedBox(height: 12),
      ElevatedButton.icon(
        key: ValueKey(
          _sub == 'numeric' ? 'bodycomp_add_log' : 'bodycomp_upload_pdf',
        ),
        onPressed: members == null
            ? null
            : (_sub == 'numeric' ? () => _openForm() : () => _openUpload()),
        style: ElevatedButton.styleFrom(
          backgroundColor: RC.greenSoft,
          foregroundColor: RC.greenDark,
          elevation: 0,
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: RC.green.withValues(alpha: 0.3)),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
        ),
        icon: Icon(
          _sub == 'numeric' ? Icons.add_rounded : Icons.upload_file_rounded,
        ),
        label: Text(
          _sub == 'numeric' ? 'Add Numeric Log' : 'Upload PDF Report',
        ),
      ),
      const SizedBox(height: 14),
    ];

    List<Widget> body;
    if (members == null) {
      body = [
        if (_members.error != null)
          ReportError(message: _members.error!, onRetry: refresh)
        else
          const ReportLoading(label: 'Loading members…'),
      ];
    } else if (_sub == 'numeric') {
      body = _numericList(_filtered(members));
    } else {
      body = _pdfList(members);
    }

    return RefreshIndicator(
      color: RC.green,
      onRefresh: refresh,
      child: ListView(
        key: const PageStorageKey('bodycomp_list'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
        children: [
          ...header,
          if (_members.error != null && members != null)
            ReportError(message: _members.error!, onRetry: refresh),
          ...body,
        ],
      ),
    );
  }

  // ── Numeric logs ─────────────────────────────────────────────────────────

  List<Widget> _numericList(List<Map<String, dynamic>> members) {
    if (members.isEmpty) {
      return [
        ReportEmpty(
          message: _query.isEmpty
              ? 'No members yet.'
              : 'No members match "$_query".',
          icon: Icons.search_off_rounded,
        ),
      ];
    }
    final shown = members.take(_visible).toList();
    return [
      SectionTitle(
        'Members',
        trailing: Pill('${members.length}', color: RC.green),
      ),
      for (final m in shown) _memberLogCard(m),
      if (members.length > shown.length)
        Center(
          child: TextButton.icon(
            key: const ValueKey('bodycomp_load_more'),
            onPressed: () => setState(() => _visible += pageSize),
            icon: const Icon(Icons.expand_more_rounded),
            label: Text(
              'Show more (${members.length - shown.length} remaining)',
            ),
          ),
        ),
    ];
  }

  Widget _memberLogCard(Map<String, dynamic> m) {
    final id = memberIdOf(m);
    final name = memberNameOf(m);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_history.containsKey(id)) {
        setState(() => _ensureHistory(id));
      }
    });
    final h = _history[id];
    final list = h?.data ?? const <Map<String, dynamic>>[];
    final open = _expanded.contains(id);
    String meta;
    if (h == null || h.loading) {
      meta = 'Loading entries…';
    } else if (h.error != null) {
      meta = "Couldn't load entries";
    } else {
      meta =
          '${list.length} ${list.length == 1 ? 'entry' : 'entries'}'
          '${list.isEmpty ? '' : ' · Last ${fmtDate(list.last['recordedAt'])}'}';
    }
    return Container(
      key: ValueKey('member_log_card_$id'),
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: RC.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: RC.border),
        boxShadow: RC.shadow,
      ),
      child: Column(
        children: [
          InkWell(
            key: ValueKey('member_log_toggle_$id'),
            borderRadius: BorderRadius.circular(16),
            onTap: () =>
                setState(() => open ? _expanded.remove(id) : _expanded.add(id)),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 6, 12),
              child: Row(
                children: [
                  Avatar(name, size: 42),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: RC.text,
                            fontSize: 14.5,
                          ),
                        ),
                        if ((m['email'] ?? '').toString().isNotEmpty)
                          Text(
                            m['email'].toString(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: RC.muted,
                              fontSize: 12,
                            ),
                          ),
                        Text(
                          meta,
                          style: TextStyle(
                            color: h?.error != null ? RC.red : RC.green,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: ValueKey('member_add_log_$id'),
                    tooltip: 'Add log for $name',
                    onPressed: () => _openForm(memberId: id),
                    icon: const Icon(
                      Icons.add_circle_outline_rounded,
                      color: RC.greenDark,
                    ),
                  ),
                  Icon(
                    open
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    color: RC.muted,
                  ),
                ],
              ),
            ),
          ),
          if (open) ...[
            const Divider(height: 1, color: RC.border),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: h == null || h.loading
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: Center(
                        child: CircularProgressIndicator(
                          color: RC.green,
                          strokeWidth: 2.5,
                        ),
                      ),
                    )
                  : h.error != null
                  ? Row(
                      children: [
                        Expanded(
                          child: Text(
                            h.error!,
                            style: const TextStyle(
                              color: RC.red,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => _reloadHistory(id),
                          child: const Text('Retry'),
                        ),
                      ],
                    )
                  : list.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(8),
                      child: Text(
                        'No logs recorded yet.',
                        style: TextStyle(color: RC.muted),
                      ),
                    )
                  : Column(
                      children: [
                        for (final e in list.reversed) _entryTile(id, e),
                      ],
                    ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _entryTile(String memberId, Map<String, dynamic> e) {
    final meas = e['measurements'] is Map ? e['measurements'] as Map : const {};
    final chips = <String>[
      for (final m in kCoreMetrics)
        if (toDoubleOrNull(e[m.key]) != null)
          '${m.label} ${formatMetric(toDoubleOrNull(e[m.key]))} ${m.unit}',
      for (final m in kCircumferences)
        if (toDoubleOrNull(meas[m.key]) != null)
          '${m.label} ${formatMetric(toDoubleOrNull(meas[m.key]))} cm',
    ];
    final eid = (e['_id'] ?? e['id'] ?? '').toString();
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 10),
      decoration: BoxDecoration(
        color: RC.bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.event_rounded, size: 16, color: RC.green),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${fmtDate(e['recordedAt'])}${(e['recordedBy'] ?? '').toString().isEmpty ? '' : ' · by ${e['recordedBy']}'}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: RC.text,
                    fontSize: 13,
                  ),
                ),
              ),
              IconButton(
                key: ValueKey('log_edit_$eid'),
                tooltip: 'Edit log',
                visualDensity: VisualDensity.compact,
                onPressed: () => _openForm(memberId: memberId, existing: e),
                icon: const Icon(
                  Icons.edit_outlined,
                  size: 19,
                  color: RC.greenDark,
                ),
              ),
              IconButton(
                key: ValueKey('log_delete_$eid'),
                tooltip: 'Delete log',
                visualDensity: VisualDensity.compact,
                onPressed: () => _deleteLog(memberId, e),
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  size: 19,
                  color: RC.red,
                ),
              ),
            ],
          ),
          if (chips.isEmpty)
            const Text(
              'Photos only',
              style: TextStyle(color: RC.muted, fontSize: 12),
            )
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [for (final c in chips) Pill(c, color: RC.greenDark)],
            ),
        ],
      ),
    );
  }

  // ── PDF reports ──────────────────────────────────────────────────────────

  List<Map<String, dynamic>> _reportsOf(Map m) =>
      (m['bodyCompositionReports'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList()
        ..sort(
          (a, b) => (parseDate(b['uploadedAt']) ?? DateTime(0)).compareTo(
            parseDate(a['uploadedAt']) ?? DateTime(0),
          ),
        );

  Widget _pdfDateButton() {
    final d = _pdfDate;
    return Material(
      color: d == null ? RC.card : RC.greenDark,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        key: const ValueKey('pdf_date_filter'),
        borderRadius: BorderRadius.circular(14),
        onTap: () async {
          if (d != null) {
            setState(() => _pdfDate = null);
            showReportSnack(context, 'Date filter cleared');
            return;
          }
          final now = DateTime.now();
          final picked = await showDatePicker(
            context: context,
            initialDate: now,
            firstDate: DateTime(2020),
            lastDate: now,
            helpText: 'Reports uploaded on',
            builder: (ctx, child) => Theme(
              data: Theme.of(ctx).copyWith(
                colorScheme: const ColorScheme.light(primary: RC.greenDark),
              ),
              child: child!,
            ),
          );
          if (picked == null || !mounted) return;
          setState(() {
            _pdfDate = picked;
            _visible = pageSize;
          });
          showReportSnack(
            context,
            'Showing reports uploaded on ${DateFormat('d MMM yyyy').format(picked)}',
          );
        },
        child: Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: d == null ? RC.border : RC.greenDark),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                d == null ? Icons.event_rounded : Icons.close_rounded,
                size: 19,
                color: d == null ? RC.muted : Colors.white,
              ),
              if (d != null) ...[
                const SizedBox(width: 6),
                Text(
                  DateFormat('d MMM').format(d),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static bool _reportDateMatches(Map r, String q) {
    final d = parseDate(r['uploadedAt']);
    if (d == null) return false;
    return [
      DateFormat('dd/MM/yyyy').format(d),
      DateFormat('d MMM yyyy').format(d).toLowerCase(),
      DateFormat('yyyy-MM-dd').format(d),
    ].any((s) => s.contains(q));
  }

  /// Same rules as the web page: a member match shows all their reports;
  /// otherwise only reports whose name or upload date match. With no
  /// search/date, every member is listed (including those with 0 reports).
  List<(Map<String, dynamic>, List<Map<String, dynamic>>)> _pdfRows(
    List<Map<String, dynamic>> members,
  ) {
    final q = _query.trim().toLowerCase();
    final date = _pdfDate;
    final out = <(Map<String, dynamic>, List<Map<String, dynamic>>)>[];
    for (final m in members) {
      var reports = _reportsOf(m);
      if (date != null) {
        reports = reports.where((r) {
          final d = parseDate(r['uploadedAt']);
          return d != null && DateUtils.isSameDay(d, date);
        }).toList();
      }
      if (q.isNotEmpty) {
        final memberHit = [
          m['name'],
          m['fullName'],
          m['email'],
        ].any((v) => (v ?? '').toString().toLowerCase().contains(q));
        if (!memberHit) {
          reports = reports.where((r) {
            final name = (r['name'] ?? r['reportName'] ?? '')
                .toString()
                .toLowerCase();
            return name.contains(q) || _reportDateMatches(r, q);
          }).toList();
        } else if (date == null) {
          // Member matched by name/email: show them even with 0 reports.
          out.add((m, reports));
          continue;
        }
      }
      if ((q.isNotEmpty || date != null) && reports.isEmpty) continue;
      out.add((m, reports));
    }
    return out;
  }

  List<Widget> _pdfList(List<Map<String, dynamic>> members) {
    final rows = _pdfRows(members);
    final filtering = _query.trim().isNotEmpty || _pdfDate != null;
    if (rows.isEmpty) {
      return [
        ReportEmpty(
          icon: Icons.picture_as_pdf_outlined,
          message: members.isEmpty
              ? 'No members yet.'
              : 'No PDF reports match your search or date.',
          action: filtering
              ? TextButton(
                  key: const ValueKey('pdf_clear_filters'),
                  onPressed: () {
                    _searchCtrl.clear();
                    setState(() {
                      _query = '';
                      _pdfDate = null;
                    });
                  },
                  child: const Text('Clear filters'),
                )
              : null,
        ),
      ];
    }
    final total = rows.fold<int>(0, (s, r) => s + r.$2.length);
    final withReports = rows.where((r) => r.$2.isNotEmpty).length;
    final shown = rows.take(_visible).toList();
    return [
      SectionTitle(
        'Members',
        trailing: Pill(
          '${rows.length} members · $total ${total == 1 ? 'report' : 'reports'}',
          color: RC.green,
        ),
      ),
      if (!filtering && total == 0)
        const Padding(
          padding: EdgeInsets.only(bottom: 10),
          child: Text(
            'No PDF reports have been uploaded yet. Use "Upload PDF Report" to add one.',
            style: TextStyle(color: RC.muted, fontSize: 12.5),
          ),
        )
      else
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(
            '$withReports of ${rows.length} members have reports. Tap a member to see them.',
            style: const TextStyle(color: RC.muted, fontSize: 12.5),
          ),
        ),
      for (final r in shown) _pdfMemberCard(r.$1, r.$2, autoOpen: filtering),
      if (rows.length > shown.length)
        Center(
          child: TextButton.icon(
            key: const ValueKey('bodycomp_load_more'),
            onPressed: () => setState(() => _visible += pageSize),
            icon: const Icon(Icons.expand_more_rounded),
            label: Text('Show more (${rows.length - shown.length} remaining)'),
          ),
        ),
    ];
  }

  Widget _pdfMemberCard(
    Map<String, dynamic> m,
    List<Map<String, dynamic>> reports, {
    bool autoOpen = false,
  }) {
    final id = memberIdOf(m);
    final open =
        _pdfExpanded.contains(id) ||
        (autoOpen &&
            reports.isNotEmpty &&
            !_pdfExpanded.contains('closed:$id'));
    final email = (m['email'] ?? '').toString();
    return Container(
      key: ValueKey('pdf_member_$id'),
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: RC.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: open ? RC.green.withValues(alpha: 0.4) : RC.border,
        ),
        boxShadow: RC.shadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            key: ValueKey('pdf_member_toggle_$id'),
            borderRadius: BorderRadius.circular(16),
            onTap: () => setState(() {
              if (open) {
                _pdfExpanded
                  ..remove(id)
                  ..add('closed:$id');
              } else {
                _pdfExpanded
                  ..remove('closed:$id')
                  ..add(id);
              }
            }),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
              child: Row(
                children: [
                  Avatar(memberNameOf(m)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          memberNameOf(m),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: RC.text,
                          ),
                        ),
                        if (email.isNotEmpty)
                          Text(
                            email,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: RC.muted,
                              fontSize: 12,
                            ),
                          ),
                        const SizedBox(height: 4),
                        Pill(
                          '${reports.length} PDF ${reports.length == 1 ? 'report' : 'reports'}',
                          color: reports.isEmpty ? RC.muted : RC.red,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: ValueKey('pdf_upload_for_$id'),
                    tooltip: 'Upload report for ${memberNameOf(m)}',
                    onPressed: () => _openUpload(memberId: id),
                    icon: const Icon(
                      Icons.upload_file_rounded,
                      color: RC.greenDark,
                    ),
                  ),
                  Icon(
                    open
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: RC.muted,
                  ),
                ],
              ),
            ),
          ),
          if (open)
            Container(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Divider(height: 1, color: RC.border),
                  const SizedBox(height: 8),
                  const Text(
                    'UPLOADED PDF REPORTS',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                      color: RC.muted,
                    ),
                  ),
                  if (reports.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 10),
                      child: Text(
                        'No PDF reports uploaded for this member yet.',
                        style: TextStyle(
                          color: RC.muted,
                          fontSize: 12.5,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    )
                  else
                    for (final r in reports) _reportRow(m, r),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _reportRow(Map<String, dynamic> member, Map<String, dynamic> r) {
    final rid = (r['_id'] ?? r['id'] ?? '').toString();
    final name = (r['name'] ?? r['reportName'] ?? 'Body Composition Report')
        .toString();
    final url = (r['pdfUrl'] ?? r['url'] ?? '').toString();
    final rawStatus = (r['status'] ?? '').toString().trim();
    final statusLabel = rawStatus.isEmpty
        ? (url.isNotEmpty ? 'Uploaded' : 'Pending')
        : rawStatus;
    return Container(
      key: ValueKey('pdf_row_$rid'),
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
      decoration: BoxDecoration(
        color: RC.bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: RC.border.withValues(alpha: 0.6)),
      ),
      child: Row(
        children: [
          const Icon(Icons.picture_as_pdf_rounded, color: RC.red, size: 26),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: RC.text,
                    fontSize: 13.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Uploaded ${fmtDate(r['uploadedAt'])}',
                  style: const TextStyle(color: RC.muted, fontSize: 11.5),
                ),
                const SizedBox(height: 4),
                Pill(
                  statusLabel,
                  color: statusLabel.toLowerCase() == 'pending'
                      ? RC.orange
                      : RC.teal,
                ),
              ],
            ),
          ),
          IconButton(
            key: ValueKey('pdf_view_$rid'),
            tooltip: 'View PDF',
            visualDensity: VisualDensity.compact,
            onPressed: url.isEmpty
                ? null
                : () => _openPdfViewer(member, name, url, r['uploadedAt'], statusLabel),
            icon: const Icon(
              Icons.visibility_outlined,
              size: 20,
              color: RC.greenDark,
            ),
          ),
          IconButton(
            key: ValueKey('pdf_download_$rid'),
            tooltip: 'Download PDF',
            visualDensity: VisualDensity.compact,
            onPressed: url.isEmpty ? null : () => _download(member, name, url),
            icon: const Icon(
              Icons.download_rounded,
              size: 20,
              color: RC.greenDark,
            ),
          ),
          IconButton(
            key: ValueKey('pdf_delete_$rid'),
            tooltip: 'Delete PDF',
            visualDensity: VisualDensity.compact,
            onPressed: () => _deletePdf(member, rid, name),
            icon: const Icon(
              Icons.delete_outline_rounded,
              size: 20,
              color: RC.red,
            ),
          ),
        ],
      ),
    );
  }

  void _openPdfViewer(
    Map<String, dynamic> member,
    String reportName,
    String url,
    dynamic uploadedAt,
    String status,
  ) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BodyCompPdfViewerScreen(
          api: widget.api,
          memberName: memberNameOf(member),
          memberEmail: (member['email'] ?? '').toString(),
          reportName: reportName,
          uploadedAtLabel: fmtDate(uploadedAt),
          status: status,
          pdfUrl: url,
        ),
      ),
    );
  }

  Future<void> _download(
    Map<String, dynamic> member,
    String name,
    String url,
  ) async {
    showReportSnack(context, 'Downloading…');
    try {
      final saved = await widget.api.downloadPdf(
        url,
        '$name - ${memberNameOf(member)}',
      );
      if (!mounted) return;
      showReportSnack(
        context,
        'Saved to ${saved.location}: ${saved.fileName}',
        action: SnackBarAction(
          label: 'Open',
          textColor: Colors.white,
          onPressed: () => DeviceDownloads.open(saved),
        ),
      );
    } catch (e) {
      if (mounted) showReportSnack(context, reportErrorMessage(e), error: true);
    }
  }

  void _replaceReports(String memberId, List<Map<String, dynamic>> reports) {
    final list = _members.data;
    if (list == null) return;
    setState(() {
      _members = Loadable.ready([
        for (final m in list)
          memberIdOf(m) == memberId
              ? {...m, 'bodyCompositionReports': reports}
              : m,
      ]);
    });
  }

  Future<void> _deletePdf(
    Map<String, dynamic> member,
    String reportId,
    String name,
  ) async {
    final ok = await confirmDestructive(
      context,
      title: 'Delete PDF report?',
      message:
          '"$name" will be removed from ${memberNameOf(member)}\'s reports.',
    );
    if (!ok || !mounted) return;
    try {
      final updated = await widget.api.deletePdfReport(
        memberIdOf(member),
        reportId,
      );
      if (!mounted) return;
      _replaceReports(memberIdOf(member), updated);
      showReportSnack(context, 'Report deleted');
    } catch (e) {
      if (mounted) showReportSnack(context, reportErrorMessage(e), error: true);
    }
  }

  Future<void> _openUpload({String? memberId}) async {
    final members = _members.data ?? const [];
    final isDesktop = MediaQuery.sizeOf(context).width >= 700;
    final (String, List<Map<String, dynamic>>)? result;

    if (isDesktop) {
      result = await showDialog<(String, List<Map<String, dynamic>>)>(
        context: context,
        builder: (_) => Dialog(
          backgroundColor: RC.bg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 500),
            child: _PdfUploadSheet(
              api: widget.api,
              members: members,
              memberId: memberId,
            ),
          ),
        ),
      );
    } else {
      result =
          await showModalBottomSheet<(String, List<Map<String, dynamic>>)>(
            context: context,
            isScrollControlled: true,
            isDismissible: true,
            backgroundColor: RC.bg,
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
            ),
            builder: (_) => _PdfUploadSheet(
              api: widget.api,
              members: members,
              memberId: memberId,
            ),
          );
    }

    if (result != null && mounted) {
      _pdfExpanded.add(result.$1);
      _pdfExpanded.remove('closed:${result.$1}');
      _replaceReports(result.$1, result.$2);
      showReportSnack(context, 'PDF report uploaded successfully');
    }
  }
}

/// Mobile- and desktop-friendly in-app PDF previewer showing member details,
/// zoomable PDF pages, Download PDF, and Open Externally fallback.
class BodyCompPdfViewerScreen extends StatefulWidget {
  const BodyCompPdfViewerScreen({
    super.key,
    required this.api,
    required this.memberName,
    required this.memberEmail,
    required this.reportName,
    required this.uploadedAtLabel,
    required this.status,
    required this.pdfUrl,
  });

  final ReportsApi api;
  final String memberName;
  final String memberEmail;
  final String reportName;
  final String uploadedAtLabel;
  final String status;
  final String pdfUrl;

  @override
  State<BodyCompPdfViewerScreen> createState() =>
      _BodyCompPdfViewerScreenState();
}

class _BodyCompPdfViewerScreenState extends State<BodyCompPdfViewerScreen> {
  bool _loading = true;
  bool _downloading = false;
  String? _error;
  Uint8List? _pdfBytes;
  List<Uint8List> _pages = const [];

  @override
  void initState() {
    super.initState();
    _loadPdf();
  }

  Future<void> _loadPdf() async {
    setState(() {
      _loading = true;
      _error = null;
      _pages = const [];
    });
    try {
      final bytes = await widget.api.fetchPdfBytes(widget.pdfUrl);
      List<Uint8List> rendered = const [];
      try {
        final info = await Printing.info().timeout(
          const Duration(seconds: 3),
          onTimeout: () => PrintingInfo.unavailable,
        );
        if (info.canRaster) {
          final pages = <Uint8List>[];
          await for (final page in Printing.raster(
            bytes,
            dpi: 150,
          ).timeout(const Duration(seconds: 10))) {
            pages.add(await page.toPng());
          }
          rendered = pages;
        }
      } catch (_) {
        // Fallback summary still displays metadata & Download / Open buttons.
      }
      if (!mounted) return;
      setState(() {
        _pdfBytes = bytes;
        _pages = rendered;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = reportErrorMessage(e);
        _loading = false;
      });
    }
  }

  Future<void> _downloadOriginal() async {
    if (_downloading) return;
    setState(() => _downloading = true);
    try {
      final bytes = _pdfBytes ?? await widget.api.fetchPdfBytes(widget.pdfUrl);
      final saved = await widget.api.saveFile(
        bytes,
        DeviceDownloads.safeFileName('${widget.reportName} - ${widget.memberName}'),
        mimeType: 'application/pdf',
      );
      if (!mounted) return;
      showReportSnack(
        context,
        'Saved to ${saved.location}: ${saved.fileName}',
        action: SnackBarAction(
          label: 'Open',
          textColor: Colors.white,
          onPressed: () => DeviceDownloads.open(saved),
        ),
      );
    } catch (e) {
      if (mounted) showReportSnack(context, reportErrorMessage(e), error: true);
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  Future<void> _openExternally() async {
    try {
      await widget.api.openPdf(widget.pdfUrl);
    } catch (e) {
      if (mounted) showReportSnack(context, reportErrorMessage(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: RC.bg,
      appBar: AppBar(
        backgroundColor: RC.header,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(
          widget.reportName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            key: const ValueKey('viewer_download_pdf_btn'),
            tooltip: 'Download PDF',
            onPressed: _downloading ? null : _downloadOriginal,
            icon: _downloading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.download_rounded),
          ),
          IconButton(
            key: const ValueKey('viewer_open_external_btn'),
            tooltip: 'Open in external app',
            onPressed: _openExternally,
            icon: const Icon(Icons.open_in_new_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(bottom: BorderSide(color: RC.border)),
            ),
            child: Row(
              children: [
                Avatar(widget.memberName),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.memberName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: RC.text,
                          fontSize: 14.5,
                        ),
                      ),
                      Text(
                        '${widget.memberEmail.isNotEmpty ? '${widget.memberEmail} · ' : ''}Uploaded ${widget.uploadedAtLabel}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: RC.muted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Pill(widget.status, color: RC.teal),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const ReportLoading(label: 'Loading PDF preview…')
                : _error != null
                    ? Padding(
                        padding: const EdgeInsets.all(16),
                        child: ReportError(
                          message: _error!,
                          onRetry: _loadPdf,
                        ),
                      )
                    : _pages.isNotEmpty
                        ? InteractiveViewer(
                            minScale: 0.8,
                            maxScale: 4.0,
                            child: ListView.separated(
                              padding: const EdgeInsets.all(16),
                              itemCount: _pages.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 12),
                              itemBuilder: (_, i) => Container(
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: RC.border),
                                  boxShadow: RC.shadow,
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: Image.memory(
                                  _pages[i],
                                  fit: BoxFit.contain,
                                ),
                              ),
                            ),
                          )
                        : Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Container(
                                padding: const EdgeInsets.all(22),
                                decoration: BoxDecoration(
                                  color: RC.card,
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(color: RC.border),
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.picture_as_pdf_rounded,
                                      size: 48,
                                      color: RC.red,
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      widget.reportName,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 16,
                                        color: RC.text,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      'PDF ready (${((_pdfBytes?.length ?? 0) / 1024).toStringAsFixed(0)} KB).',
                                      style: const TextStyle(
                                        color: RC.muted,
                                        fontSize: 13,
                                      ),
                                    ),
                                    const SizedBox(height: 16),
                                    ElevatedButton.icon(
                                      onPressed:
                                          _downloading ? null : _downloadOriginal,
                                      style: RC.primaryButton(),
                                      icon: const Icon(Icons.download_rounded),
                                      label: const Text('Download PDF'),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
          ),
        ],
      ),
    );
  }
}

/// Opens the body-composition PDF upload form for one [member] (used by the
/// Patient Profile). Resolves to the member's updated report list, or null
/// when cancelled.
Future<List<Map<String, dynamic>>?> showBodyCompPdfUploadSheet(
  BuildContext context, {
  required ReportsApi api,
  required Map<String, dynamic> member,
}) async {
  final sheet = _PdfUploadSheet(
    api: api,
    members: [member],
    memberId: memberIdOf(member),
  );
  final (String, List<Map<String, dynamic>>)? result;
  if (MediaQuery.sizeOf(context).width >= 700) {
    result = await showDialog<(String, List<Map<String, dynamic>>)>(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: RC.bg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 500), child: sheet),
      ),
    );
  } else {
    result = await showModalBottomSheet<(String, List<Map<String, dynamic>>)>(
      context: context,
      isScrollControlled: true,
      backgroundColor: RC.bg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (_) => sheet,
    );
  }
  return result?.$2;
}

class _PdfUploadSheet extends StatefulWidget {
  const _PdfUploadSheet({
    required this.api,
    required this.members,
    this.memberId,
  });
  final ReportsApi api;
  final List<Map<String, dynamic>> members;
  final String? memberId;
  @override
  State<_PdfUploadSheet> createState() => _PdfUploadSheetState();
}

class _PdfUploadSheetState extends State<_PdfUploadSheet> {
  final _nameCtrl = TextEditingController();
  String? _memberId;
  PickedPdf? _file;
  /// The server stamps the upload time itself, so this is shown read-only.
  final DateTime _uploadDate = DateTime.now();
  double? _progress;
  String? _error;

  @override
  void initState() {
    super.initState();
    _memberId = widget.memberId;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  bool get _uploading => _progress != null;

  Future<void> _pickMember() async {
    final picked = await showMealSelectSheet(
      context,
      title: 'Select member',
      selected: _memberId ?? '',
      searchable: true,
      options: [
        for (final m in widget.members)
          MealSelectOption(
            memberIdOf(m),
            memberNameOf(m),
            subtitle: (m['email'] ?? '').toString(),
          ),
      ],
    );
    if (picked != null) setState(() => _memberId = picked);
  }


  Future<void> _pickFile() async {
    try {
      final f = await widget.api.pickPdf();
      if (f == null || !mounted) return;
      String? err;
      if (!f.name.toLowerCase().endsWith('.pdf')) {
        err = 'Only PDF files can be uploaded';
      } else if (f.size <= 0) {
        err = 'Selected PDF file is empty';
      } else if (f.size > kMaxPdfBytes) {
        err = 'File is ${(f.size / 1048576).toStringAsFixed(1)} MB; max 10 MB';
      } else if (f.bytes != null &&
          f.bytes!.length >= 4 &&
          !(f.bytes![0] == 0x25 &&
              f.bytes![1] == 0x50 &&
              f.bytes![2] == 0x44 &&
              f.bytes![3] == 0x46)) {
        err = 'Invalid PDF file content';
      }
      setState(() {
        _file = err == null ? f : null;
        _error = err;
        if (err == null && _nameCtrl.text.trim().isEmpty) {
          _nameCtrl.text = f.name.replaceAll(
            RegExp(r'\.pdf$', caseSensitive: false),
            '',
          );
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = reportErrorMessage(e));
    }
  }

  Future<void> _upload() async {
    if (_memberId == null || _memberId!.isEmpty) {
      return setState(() => _error = 'Select a member');
    }
    if (_file == null) return setState(() => _error = 'Choose a PDF file');
    if (_nameCtrl.text.trim().isEmpty) {
      return setState(() => _error = 'Enter a report name');
    }
    setState(() {
      _error = null;
      _progress = 0;
    });
    try {
      final updated = await widget.api.uploadPdfReport(
        _memberId!,
        reportName: _nameCtrl.text.trim(),
        file: _file!,
        uploadedAt: _uploadDate,
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
      );
      if (!mounted) return;
      Navigator.of(context).pop((_memberId!, updated));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _progress = null;
        _error = reportErrorMessage(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final member = widget.members
        .where((m) => memberIdOf(m) == _memberId)
        .toList();
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          18,
          14,
          18,
          18 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Upload PDF Report',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: RC.text,
              ),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              key: const ValueKey('pdf_member_select'),
              onPressed: _uploading ? null : _pickMember,
              style: OutlinedButton.styleFrom(
                backgroundColor: RC.card,
                foregroundColor: RC.text,
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 14,
                ),
                side: const BorderSide(color: RC.border),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const Icon(Icons.person_rounded, color: RC.green),
              label: Text(
                member.isEmpty ? 'Select member' : memberNameOf(member.first),
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: member.isEmpty ? RC.muted : RC.text,
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('pdf_report_name'),
              controller: _nameCtrl,
              enabled: !_uploading,
              decoration: RC.input(
                'Report name, e.g. InBody scan – Dec',
                icon: Icons.title_rounded,
              ),
            ),
            const SizedBox(height: 10),
            Container(
              key: const ValueKey('pdf_upload_date'),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: RC.bg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: RC.border),
              ),
              child: Row(
                children: [
                  const Icon(Icons.calendar_today_rounded, color: RC.green, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Upload Date: ${DateFormat('dd/MM/yyyy').format(_uploadDate)}',
                          style: const TextStyle(fontWeight: FontWeight.w700, color: RC.text),
                        ),
                        const Text(
                          'Recorded automatically when the file is uploaded',
                          style: TextStyle(color: RC.muted, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              key: const ValueKey('pdf_pick_file'),
              onPressed: _uploading ? null : _pickFile,
              style: OutlinedButton.styleFrom(
                backgroundColor: RC.card,
                foregroundColor: RC.greenDark,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 14,
                ),
                side: BorderSide(color: _file == null ? RC.border : RC.green),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: Icon(
                _file == null
                    ? Icons.attach_file_rounded
                    : Icons.picture_as_pdf_rounded,
                color: _file == null ? RC.green : RC.red,
              ),
              label: Text(
                _file == null
                    ? 'Choose PDF (max 10 MB)'
                    : '${_file!.name} · ${(_file!.size / 1024).toStringAsFixed(0)} KB',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  _error!,
                  key: const ValueKey('pdf_error'),
                  style: const TextStyle(color: RC.red),
                ),
              ),
            if (_uploading) ...[
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  key: const ValueKey('pdf_progress'),
                  value: _progress == 0 ? null : _progress,
                  minHeight: 8,
                  color: RC.green,
                  backgroundColor: RC.greenSoft,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Uploading… ${((_progress ?? 0) * 100).toStringAsFixed(0)}%',
                style: const TextStyle(color: RC.muted, fontSize: 12.5),
              ),
            ],
            const SizedBox(height: 16),
            ElevatedButton.icon(
              key: const ValueKey('pdf_upload_submit'),
              onPressed: _uploading ? null : _upload,
              style: RC.primaryButton(),
              icon: const Icon(Icons.cloud_upload_outlined),
              label: const Text('Upload report'),
            ),
          ],
        ),
      ),
    );
  }
}
