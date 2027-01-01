import 'package:nutraite/core/brand/brand.dart';
import 'dart:async';
import 'dart:io';

import 'package:excel/excel.dart' hide Border;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:open_file/open_file.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import 'package:nutraite/core/extensions/string_extension.dart';
import 'package:nutraite/core/providers/auth_provider.dart';
import '../../core/constants/api_constants.dart';
import '../../core/services/api_service.dart';
import 'admin_bottom_nav.dart';
import 'admin_navigation.dart';

// ── Palette (Nutricare admin theme) ─────────────────────────────────────────

class _AttendancePalette {
  static const Color forestGreen = Color(BrandHex.primary);
  static const Color background = Color(0xFFF7F7F2);
  static const Color surface = Colors.white;
  static const Color sageBorder = Color(BrandHex.tint3);
  static const Color sageSoft = Color(BrandHex.tint1);
  static const Color mintPill = Color(BrandHex.tintFresh);
  static const Color darkText = Color(BrandHex.ink);
  static const Color mutedText = Color(BrandHex.inkSubtle);
  static const Color onlineText = Color(BrandHex.staffDeep);
  static const Color onlinePill = Color(BrandHex.staffTintSoft);
  static const Color neutralPill = Color(0xFFEFF1EE);
  static const Color neutralText = Color(0xFF4B5563);
  static const Color disabledBg = Color(0xFFE6E8E4);
  static const Color disabledText = Color(0xFF8A958E);
  static const Color danger = Color(0xFFB42318);
  static const Color dangerSoft = Color(0xFFFDECEA);
}

// ── Report logic (mirrors the web NutraAttendanceReports page) ─────────────

/// Query sent to `GET /api/nutra/admin/reports/attendance`. Dates are
/// inclusive `yyyy-MM-dd` strings, matched against the record's `date`.
class AttendanceReportQuery {
  const AttendanceReportQuery({
    required this.startDate,
    required this.endDate,
    this.orgId,
  });

  final String startDate;
  final String endDate;
  final String? orgId;

  Map<String, dynamic> toQueryParams() => <String, dynamic>{
    if (orgId != null && orgId!.isNotEmpty) 'orgId': orgId,
    'startDate': startDate,
    'endDate': endDate,
  };
}

typedef AttendanceReportFetcher =
    Future<List<dynamic>> Function(AttendanceReportQuery query);

/// Persists an exported workbook and returns its path (or null).
typedef AttendanceExportSaver =
    Future<String?> Function(List<int> bytes, String fileName);

final DateFormat _apiDate = DateFormat('yyyy-MM-dd');
final DateFormat _timeFormat = DateFormat('hh:mm a');

bool _hasValue(dynamic v) => v != null && v.toString().trim().isNotEmpty;

Map<String, dynamic>? _attendanceUser(Map record) {
  final user = record['userId'];
  return user is Map ? Map<String, dynamic>.from(user) : null;
}

DateTime? _parseLocal(dynamic v) {
  if (!_hasValue(v)) return null;
  final parsed = DateTime.tryParse(v.toString());
  return parsed?.toLocal();
}

/// Open shift: checked in, not yet checked out (web `!clockOut && clockIn`).
bool attendanceIsOpenShift(Map record) =>
    _hasValue(record['clockIn']) && !_hasValue(record['clockOut']);

/// Web `formatDuration`: decimal hours -> `Xh Ym Zs` (truncated, like moment).
String formatAttendanceHours(num hours) {
  if (hours.isNaN || hours <= 0) return '0h 0m 0s';
  final totalSeconds = (hours * 3600000 / 1000).floor();
  final h = totalSeconds ~/ 3600;
  final m = (totalSeconds ~/ 60) % 60;
  final s = totalSeconds % 60;
  return '${h}h ${m}m ${s}s';
}

/// Web `getWorkingHours`: stored hours when non-zero, a live duration for an
/// open shift, otherwise `0h 0m 0s`.
String attendanceDuration(Map record, DateTime now) {
  final raw = record['workingHours'];
  final hours = raw is num ? raw : num.tryParse(raw?.toString() ?? '');
  if (hours != null && hours != 0 && !hours.isNaN) {
    return formatAttendanceHours(hours);
  }
  if (attendanceIsOpenShift(record)) {
    final clockIn = _parseLocal(record['clockIn']);
    if (clockIn != null) {
      final elapsed = now.difference(clockIn);
      return formatAttendanceHours(
        elapsed.isNegative ? 0 : elapsed.inMilliseconds / 3600000,
      );
    }
  }
  return '0h 0m 0s';
}

/// Web search: case-insensitive match on the staff name or email. Like the
/// web, a record with neither a name nor an email never matches.
bool attendanceMatchesSearch(Map record, String query) {
  final q = query.trim().toLowerCase();
  final user = _attendanceUser(record);
  final name = user?['name'];
  final email = user?['email'];
  return (name is String && name.toLowerCase().contains(q)) ||
      (email is String && email.toLowerCase().contains(q));
}

List<Map<String, dynamic>> filterAttendanceRecords(
  List<Map<String, dynamic>> records,
  String query,
) => records.where((r) => attendanceMatchesSearch(r, query)).toList();

/// Status shown on a card: `Online` for an open shift, else the record status.
String attendanceStatusLabel(Map record) {
  if (attendanceIsOpenShift(record)) return 'Online';
  final raw = (record['status'] ?? '').toString().trim();
  switch (raw.toUpperCase()) {
    case '':
      return '—';
    case 'PRESENT':
      return 'Present';
    case 'ABSENT':
      return 'Absent';
    case 'ON_LEAVE':
      return 'On leave';
    case 'HALFDAY':
    case 'HALF_DAY':
      return 'Half day';
  }
  final words = raw.replaceAll('_', ' ').toLowerCase();
  return '${words[0].toUpperCase()}${words.substring(1)}';
}

String attendanceDateLabel(Map record) {
  final d = _parseLocal(record['date']);
  return d == null ? '—' : DateFormat('dd MMM yyyy').format(d);
}

String attendanceRangeLabel(DateTime start, DateTime end) {
  final full = DateFormat('dd MMM yyyy');
  if (DateUtils.isSameDay(start, end)) return full.format(start);
  if (start.year == end.year) {
    return '${DateFormat('dd MMM').format(start)} – ${full.format(end)}';
  }
  return '${full.format(start)} – ${full.format(end)}';
}

String attendanceExportFileName(DateTime start, DateTime end) =>
    'Attendance_${_apiDate.format(start)}_${_apiDate.format(end)}.xlsx';

const List<String> attendanceExportHeader = <String>[
  'Staff Member',
  'Email',
  'Mobile',
  'Date',
  'Check In',
  'Check Out',
  'Duration',
  'Status',
];

/// Rows of the existing Excel export (header first) for [records], in order.
List<List<String>> buildAttendanceExportRows(
  List<Map<String, dynamic>> records,
  DateTime now,
) {
  String time(dynamic v) {
    final t = _parseLocal(v);
    return t == null ? '' : _timeFormat.format(t);
  }

  return <List<String>>[
    attendanceExportHeader,
    for (final r in records)
      <String>[
        (_attendanceUser(r)?['name'] ?? '').toString(),
        (_attendanceUser(r)?['email'] ?? '').toString(),
        (_attendanceUser(r)?['mobile'] ?? '').toString(),
        _parseLocal(r['date']) == null
            ? ''
            : _apiDate.format(_parseLocal(r['date'])!),
        time(r['clockIn']),
        time(r['clockOut']),
        attendanceDuration(r, now),
        attendanceIsOpenShift(r) ? 'ONLINE' : (r['status'] ?? '').toString(),
      ],
  ];
}

/// Encodes export rows as an .xlsx workbook with a single `Attendance` sheet.
List<int> encodeAttendanceWorkbook(List<List<String>> rows) {
  final excel = Excel.createExcel();
  final defaultSheet = excel.getDefaultSheet();
  final sheet = excel['Attendance'];
  excel.setDefaultSheet('Attendance');
  if (defaultSheet != null && defaultSheet != 'Attendance') {
    excel.delete(defaultSheet);
  }
  for (final row in rows) {
    sheet.appendRow(row.map<CellValue?>((c) => TextCellValue(c)).toList());
  }
  final bytes = excel.encode();
  if (bytes == null) throw StateError('Could not encode attendance workbook');
  return bytes;
}

Future<List<dynamic>> _fetchAttendanceFromApi(
  AttendanceReportQuery query,
) async {
  final res = await ApiService.get(
    ApiConstants.nutraAttendanceReports,
    queryParams: query.toQueryParams(),
  );
  final body = res.data;
  if (body is Map) {
    final status = body['status'];
    final ok =
        status == null || status == true || (status is num && status != 0);
    final list = body['data'] ?? body['attendance'] ?? body['records'];
    if (ok && list is List) return list;
  }
  throw StateError('Unexpected attendance response');
}

Future<String?> _saveExportToDocuments(List<int> bytes, String fileName) async {
  final dir = await getApplicationDocumentsDirectory();
  final path = '${dir.path}/$fileName';
  await File(path).writeAsBytes(bytes, flush: true);
  return path;
}

String? _organizationIdOf(Map<String, dynamic>? user) {
  if (user == null) return null;
  final assigned = user['organizationAssigned'];
  final id = assigned is Map ? assigned['_id'] : assigned;
  final resolved = (id ?? user['organizationId'] ?? user['orgId'])?.toString();
  return (resolved == null || resolved.isEmpty) ? null : resolved;
}

// ── Screen ──────────────────────────────────────────────────────────────────

enum _ReportState { loading, error, ready }

class AdminAttendanceReportsScreen extends StatefulWidget {
  const AdminAttendanceReportsScreen({
    super.key,
    this.onFetch,
    this.onSaveExport,
    this.clock,
  });

  /// Test hooks; default to the live API, app documents folder and system time.
  final AttendanceReportFetcher? onFetch;
  final AttendanceExportSaver? onSaveExport;
  final DateTime Function()? clock;

  @override
  State<AdminAttendanceReportsScreen> createState() =>
      _AdminAttendanceReportsScreenState();
}

class _AdminAttendanceReportsScreenState
    extends State<AdminAttendanceReportsScreen> {
  final TextEditingController _searchCtrl = TextEditingController();

  _ReportState _state = _ReportState.loading;
  List<Map<String, dynamic>> _records = const [];
  String _search = '';
  late DateTime _startDate;
  late DateTime _endDate;
  bool _refreshing = false;
  bool _exporting = false;
  int _requestSeq = 0;

  /// Re-renders live durations for open shifts (same 30 s cadence as web).
  Timer? _liveTimer;

  DateTime _now() => (widget.clock ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    final now = _now();
    _startDate = DateTime(now.year, now.month, 1);
    _endDate = DateTime(now.year, now.month + 1, 0);
    _load();
    _liveTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted &&
          _state == _ReportState.ready &&
          _records.any(attendanceIsOpenShift)) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _liveTimer?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get _filtered =>
      filterAttendanceRecords(_records, _search);

  // ── data ─────────────────────────────────────────────────────

  /// Loads the report for the current dates. [keepVisible] keeps the current
  /// list on screen while refreshing; search text and dates are never reset.
  Future<void> _load({bool keepVisible = false}) async {
    final seq = ++_requestSeq;
    setState(() {
      if (keepVisible && _state == _ReportState.ready) {
        _refreshing = true;
      } else {
        _state = _ReportState.loading;
        _records = const [];
      }
    });

    final query = AttendanceReportQuery(
      startDate: _apiDate.format(_startDate),
      endDate: _apiDate.format(_endDate),
      orgId: _organizationIdOf(context.read<AuthProvider>().nutraUser),
    );

    try {
      final rows = await (widget.onFetch ?? _fetchAttendanceFromApi)(query);
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _records = rows
            .whereType<Map>()
            .map((m) => Map<String, dynamic>.from(m))
            .toList();
        _state = _ReportState.ready;
        _refreshing = false;
      });
    } catch (e) {
      debugPrint('[AttendanceReports] load failed: $e');
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _records = const [];
        _state = _ReportState.error;
        _refreshing = false;
      });
    }
  }

  void _setRange(DateTime start, DateTime end, {bool forceReload = false}) {
    final changed =
        !DateUtils.isSameDay(start, _startDate) ||
        !DateUtils.isSameDay(end, _endDate);
    if (!changed && !forceReload) return;
    setState(() {
      _startDate = DateUtils.dateOnly(start);
      _endDate = DateUtils.dateOnly(end);
    });
    _load(keepVisible: !changed);
  }

  Theme _pickerTheme(BuildContext ctx, Widget? child) => Theme(
    data: Theme.of(ctx).copyWith(
      colorScheme: Theme.of(ctx).colorScheme.copyWith(
        primary: _AttendancePalette.forestGreen,
        onPrimary: Colors.white,
        secondaryContainer: _AttendancePalette.sageSoft,
      ),
    ),
    child: child!,
  );

  Future<void> _pickRange() async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2101),
      initialDateRange: DateTimeRange(start: _startDate, end: _endDate),
      helpText: 'Select attendance dates',
      builder: _pickerTheme,
    );
    if (range != null && mounted) _setRange(range.start, range.end);
  }

  Future<void> _openFilters() async {
    final result = await showModalBottomSheet<DateTimeRange>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _AttendancePalette.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => _FiltersSheet(
        start: _startDate,
        end: _endDate,
        defaultRange: () {
          final now = _now();
          return DateTimeRange(
            start: DateTime(now.year, now.month, 1),
            end: DateTime(now.year, now.month + 1, 0),
          );
        },
        pickerTheme: _pickerTheme,
      ),
    );
    // Apply always re-runs the query, like the web report's filter button.
    if (result != null && mounted) {
      _setRange(result.start, result.end, forceReload: true);
    }
  }

  // ── export ───────────────────────────────────────────────────

  Future<void> _export() async {
    final rows = _filtered;
    if (_exporting || _state != _ReportState.ready || rows.isEmpty) return;
    setState(() => _exporting = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final fileName = attendanceExportFileName(_startDate, _endDate);
      final bytes = encodeAttendanceWorkbook(
        buildAttendanceExportRows(rows, _now()),
      );
      final path = await (widget.onSaveExport ?? _saveExportToDocuments)(
        bytes,
        fileName,
      );
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Saved $fileName (${rows.length} '
            '${rows.length == 1 ? 'record' : 'records'})',
          ),
          behavior: SnackBarBehavior.floating,
          action: path == null
              ? null
              : SnackBarAction(
                  label: 'Open',
                  onPressed: () => OpenFile.open(path),
                ),
        ),
      );
    } catch (e) {
      debugPrint('[AttendanceReports] export failed: $e');
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Export failed. Please try again.'),
          behavior: SnackBarBehavior.floating,
          backgroundColor: _AttendancePalette.danger,
        ),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _clearSearch() {
    _searchCtrl.clear();
    setState(() => _search = '');
  }

  // ── build ────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    final data = _filtered;
    final now = _now();
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      backgroundColor: _AttendancePalette.background,
      drawer: const NutraAdminDrawer(currentRoute: 'Attendance Reports'),
      bottomNavigationBar: const AdminBottomNav(activeIndex: 1),
      appBar: AppBar(
        backgroundColor: _AttendancePalette.forestGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: Builder(
          builder: (ctx) => IconButton(
            icon: const Icon(Icons.menu, color: Colors.white),
            tooltip: 'Menu',
            onPressed: () => Scaffold.of(ctx).openDrawer(),
          ),
        ),
        title: Text(
          'Attendance Reports'.t,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 19,
          ),
        ),
      ),
      body: RefreshIndicator(
        color: _AttendancePalette.forestGreen,
        onRefresh: () => _load(keepVisible: true),
        child: CustomScrollView(
          key: const ValueKey('attendance_scroll'),
          physics: const AlwaysScrollableScrollPhysics(),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
              sliver: SliverToBoxAdapter(child: _buildControls(data)),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(16, 4, 16, 24 + bottomInset),
              sliver: switch (_state) {
                _ReportState.loading => SliverToBoxAdapter(
                  child: _buildLoadingState(),
                ),
                _ReportState.error => SliverToBoxAdapter(
                  child: _buildErrorState(),
                ),
                _ReportState.ready when data.isEmpty => SliverToBoxAdapter(
                  child: _buildEmptyState(),
                ),
                _ReportState.ready => SliverList.separated(
                  itemCount: data.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (_, i) => _AttendanceCard(
                    record: data[i],
                    now: now,
                    key: ValueKey(
                      'attendance_card_${data[i]['_id'] ?? '${data[i]['date']}_$i'}',
                    ),
                  ),
                ),
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildControls(List<Map<String, dynamic>> data) {
    final canExport =
        _state == _ReportState.ready &&
        data.isNotEmpty &&
        !_exporting &&
        !_refreshing;
    final busy = _state == _ReportState.loading || _refreshing;

    final countText = switch (_state) {
      _ReportState.loading => 'Loading records…',
      _ReportState.error => 'Records unavailable',
      _ReportState.ready =>
        '${data.length} ${data.length == 1 ? 'record' : 'records'}',
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Staff attendance'.t,
                maxLines: 2,
                style: const TextStyle(
                  fontSize: 23,
                  fontWeight: FontWeight.w800,
                  color: _AttendancePalette.darkText,
                  letterSpacing: -0.3,
                  height: 1.15,
                ),
              ),
            ),
            const SizedBox(width: 12),
            FilledButton.icon(
              key: const ValueKey('attendance_export_button'),
              onPressed: canExport ? _export : null,
              icon: _exporting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.download_rounded, size: 20),
              label: const Text(
                'Export',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: _AttendancePalette.forestGreen,
                foregroundColor: Colors.white,
                disabledBackgroundColor: _AttendancePalette.disabledBg,
                disabledForegroundColor: _AttendancePalette.disabledText,
                minimumSize: const Size(0, 46),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        TextField(
          key: const ValueKey('attendance_search_field'),
          controller: _searchCtrl,
          onChanged: (v) => setState(() => _search = v),
          textInputAction: TextInputAction.search,
          style: const TextStyle(
            fontSize: 15,
            color: _AttendancePalette.darkText,
          ),
          decoration: InputDecoration(
            hintText: 'Search by name or email',
            hintStyle: const TextStyle(
              fontSize: 15,
              color: _AttendancePalette.mutedText,
            ),
            prefixIcon: const Icon(
              Icons.search_rounded,
              color: _AttendancePalette.mutedText,
            ),
            suffixIcon: _search.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear search',
                    icon: const Icon(
                      Icons.close_rounded,
                      size: 20,
                      color: _AttendancePalette.mutedText,
                    ),
                    onPressed: _clearSearch,
                  ),
            filled: true,
            fillColor: _AttendancePalette.surface,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 14,
            ),
            border: _outline(_AttendancePalette.sageBorder),
            enabledBorder: _outline(_AttendancePalette.sageBorder),
            focusedBorder: _outline(_AttendancePalette.forestGreen, 1.6),
          ),
        ),
        const SizedBox(height: 12),
        // Same height for both controls when the date label wraps.
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _OutlinedControl(
                  key: const ValueKey('attendance_date_range_button'),
                  icon: Icons.calendar_today_outlined,
                  // Keep each date intact; only the gap after "–" may wrap.
                  label: attendanceRangeLabel(
                    _startDate,
                    _endDate,
                  ).replaceAll(' ', ' ').replaceAll(' – ', ' – '),
                  semanticsLabel:
                      'Date range ${attendanceRangeLabel(_startDate, _endDate)}. '
                      'Change date range',
                  onTap: _pickRange,
                ),
              ),
              const SizedBox(width: 10),
              _OutlinedControl(
                key: const ValueKey('attendance_filters_button'),
                icon: Icons.filter_alt_outlined,
                label: 'Filters',
                onTap: _openFilters,
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: Text(
                countText,
                key: const ValueKey('attendance_record_count'),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: _AttendancePalette.mutedText,
                ),
              ),
            ),
            SizedBox(
              width: 48,
              height: 48,
              child: busy
                  ? const Center(
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: _AttendancePalette.forestGreen,
                        ),
                      ),
                    )
                  : IconButton(
                      key: const ValueKey('attendance_refresh_button'),
                      tooltip: 'Refresh',
                      onPressed: () => _load(keepVisible: true),
                      icon: const Icon(
                        Icons.refresh_rounded,
                        color: _AttendancePalette.forestGreen,
                      ),
                    ),
            ),
          ],
        ),
        const SizedBox(height: 4),
      ],
    );
  }

  OutlineInputBorder _outline(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: color, width: width),
      );

  Widget _stateCard({
    required Key key,
    required Widget icon,
    required String title,
    required String subtitle,
    List<Widget> actions = const [],
  }) {
    return Container(
      key: key,
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
      decoration: BoxDecoration(
        color: _AttendancePalette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _AttendancePalette.sageBorder),
      ),
      child: Column(
        children: [
          icon,
          const SizedBox(height: 18),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: _AttendancePalette.darkText,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 14.5,
              color: _AttendancePalette.mutedText,
              height: 1.35,
            ),
          ),
          if (actions.isNotEmpty) ...[const SizedBox(height: 20), ...actions],
        ],
      ),
    );
  }

  Widget _stateIcon(IconData icon, {Color? bg, Color? fg, IconData? badge}) {
    return SizedBox(
      width: 96,
      height: 96,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            decoration: BoxDecoration(
              color: bg ?? _AttendancePalette.sageSoft,
              shape: BoxShape.circle,
            ),
          ),
          Icon(icon, size: 44, color: fg ?? _AttendancePalette.forestGreen),
          if (badge != null)
            Positioned(
              right: 20,
              bottom: 20,
              child: Container(
                decoration: BoxDecoration(
                  color: bg ?? _AttendancePalette.sageSoft,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  badge,
                  size: 22,
                  color: fg ?? _AttendancePalette.forestGreen,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildLoadingState() => _stateCard(
    key: const ValueKey('attendance_loading_state'),
    icon: const SizedBox(
      width: 44,
      height: 44,
      child: CircularProgressIndicator(
        strokeWidth: 3,
        color: _AttendancePalette.forestGreen,
      ),
    ),
    title: 'Loading attendance',
    subtitle:
        'Fetching records for '
        '${attendanceRangeLabel(_startDate, _endDate)}.',
  );

  Widget _buildErrorState() => _stateCard(
    key: const ValueKey('attendance_error_state'),
    icon: _stateIcon(
      Icons.cloud_off_rounded,
      bg: _AttendancePalette.dangerSoft,
      fg: _AttendancePalette.danger,
    ),
    title: "Couldn't load attendance",
    subtitle:
        'Check your connection and try again. '
        'Your search and dates are kept.',
    actions: [
      FilledButton.icon(
        key: const ValueKey('attendance_retry_button'),
        onPressed: () => _load(),
        icon: const Icon(Icons.refresh_rounded, size: 20),
        label: const Text(
          'Try again',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
        style: FilledButton.styleFrom(
          backgroundColor: _AttendancePalette.forestGreen,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 22),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    ],
  );

  Widget _buildEmptyState() {
    final q = _search.trim();
    return _stateCard(
      key: const ValueKey('attendance_empty_state'),
      icon: _stateIcon(Icons.calendar_month_outlined, badge: Icons.schedule),
      title: 'No attendance records',
      subtitle: q.isEmpty
          ? 'Try a different date range.'
          : 'No staff match "$q" in this date range.',
      actions: [
        OutlinedButton(
          key: const ValueKey('attendance_change_range_button'),
          onPressed: _pickRange,
          style: OutlinedButton.styleFrom(
            foregroundColor: _AttendancePalette.forestGreen,
            side: const BorderSide(
              color: _AttendancePalette.forestGreen,
              width: 1.6,
            ),
            minimumSize: const Size(0, 48),
            padding: const EdgeInsets.symmetric(horizontal: 26),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: const Text(
            'Change date range',
            style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
          ),
        ),
        if (q.isNotEmpty) ...[
          const SizedBox(height: 6),
          TextButton(
            onPressed: _clearSearch,
            style: TextButton.styleFrom(
              foregroundColor: _AttendancePalette.forestGreen,
              minimumSize: const Size(0, 44),
            ),
            child: const Text(
              'Clear search',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ],
    );
  }
}

// ── Widgets ────────────────────────────────────────────────────────────────

class _OutlinedControl extends StatelessWidget {
  const _OutlinedControl({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.semanticsLabel,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticsLabel ?? label,
      excludeSemantics: true,
      child: Material(
        color: _AttendancePalette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: _AttendancePalette.sageBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 50),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 21, color: _AttendancePalette.darkText),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 2,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: _AttendancePalette.darkText,
                        height: 1.2,
                      ),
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
}

class _AttendanceCard extends StatelessWidget {
  const _AttendanceCard({super.key, required this.record, required this.now});

  final Map<String, dynamic> record;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final user = _attendanceUser(record);
    final name = (user?['name'] ?? '').toString().trim();
    final email = (user?['email'] ?? '').toString().trim();
    final isOpen = attendanceIsOpenShift(record);
    final clockIn = _parseLocal(record['clockIn']);
    final clockOut = _parseLocal(record['clockOut']);
    final status = attendanceStatusLabel(record);

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      decoration: BoxDecoration(
        color: _AttendancePalette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _AttendancePalette.sageBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name.isEmpty ? 'Unknown staff' : name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: _AttendancePalette.darkText,
                        height: 1.2,
                      ),
                    ),
                    if (email.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          color: _AttendancePalette.mutedText,
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(
                          Icons.calendar_today_outlined,
                          size: 16,
                          color: _AttendancePalette.mutedText,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            attendanceDateLabel(record),
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w500,
                              color: _AttendancePalette.mutedText,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              _StatusPill(label: status, isOpen: isOpen),
            ],
          ),
          const Padding(
            padding: EdgeInsets.only(top: 14, bottom: 12),
            child: Divider(
              height: 1,
              thickness: 1,
              color: _AttendancePalette.sageBorder,
            ),
          ),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Metric(
                  label: 'Check in',
                  value: clockIn == null
                      ? '--:--'
                      : _timeFormat.format(clockIn),
                ),
                const _MetricDivider(),
                _Metric(
                  label: 'Check out',
                  value: clockOut != null
                      ? _timeFormat.format(clockOut)
                      : (isOpen ? 'Online' : '--:--'),
                  valueColor: isOpen ? _AttendancePalette.onlineText : null,
                ),
                const _MetricDivider(),
                _Metric(
                  label: 'Duration',
                  value: attendanceDuration(record, now),
                  emphasized: true,
                  valueColor: isOpen ? _AttendancePalette.onlineText : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.isOpen});

  final String label;
  final bool isOpen;

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color fg) = isOpen
        ? (_AttendancePalette.onlinePill, _AttendancePalette.onlineText)
        : label == 'Present'
        ? (_AttendancePalette.mintPill, _AttendancePalette.forestGreen)
        : (_AttendancePalette.neutralPill, _AttendancePalette.neutralText);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: fg),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.label,
    required this.value,
    this.valueColor,
    this.emphasized = false,
  });

  final String label;
  final String value;
  final Color? valueColor;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13.5,
              color: _AttendancePalette.mutedText,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: TextStyle(
                fontSize: emphasized ? 17 : 16,
                fontWeight: emphasized ? FontWeight.w800 : FontWeight.w500,
                color:
                    valueColor ??
                    (emphasized
                        ? _AttendancePalette.forestGreen
                        : _AttendancePalette.darkText),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricDivider extends StatelessWidget {
  const _MetricDivider();

  @override
  Widget build(BuildContext context) => Container(
    width: 1,
    margin: const EdgeInsets.symmetric(horizontal: 10),
    color: _AttendancePalette.sageBorder,
  );
}

/// Bottom sheet with the web report's filter options: an inclusive
/// From / To shift-date range. Pops the chosen range on Apply.
class _FiltersSheet extends StatefulWidget {
  const _FiltersSheet({
    required this.start,
    required this.end,
    required this.defaultRange,
    required this.pickerTheme,
  });

  final DateTime start;
  final DateTime end;
  final DateTimeRange Function() defaultRange;
  final Widget Function(BuildContext, Widget?) pickerTheme;

  @override
  State<_FiltersSheet> createState() => _FiltersSheetState();
}

class _FiltersSheetState extends State<_FiltersSheet> {
  late DateTime _start = widget.start;
  late DateTime _end = widget.end;

  bool get _valid => !_start.isAfter(_end);

  Future<void> _pick({required bool isStart}) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: isStart ? _start : _end,
      firstDate: DateTime(2020),
      lastDate: DateTime(2101),
      helpText: isStart ? 'From date' : 'To date',
      builder: widget.pickerTheme,
    );
    if (picked == null || !mounted) return;
    setState(() => isStart ? _start = picked : _end = picked);
  }

  Widget _dateTile(String label, DateTime value, {required bool isStart}) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: _AttendancePalette.mutedText,
            ),
          ),
          const SizedBox(height: 6),
          _OutlinedControl(
            key: ValueKey(isStart ? 'filter_from_date' : 'filter_to_date'),
            icon: Icons.event_outlined,
            label: DateFormat('dd MMM yyyy').format(value),
            semanticsLabel:
                '$label ${DateFormat('dd MMM yyyy').format(value)}. Change',
            onTap: () => _pick(isStart: isStart),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: _AttendancePalette.sageBorder,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Filters',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: _AttendancePalette.darkText,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Show shifts dated from and to these days (inclusive).',
              style: TextStyle(
                fontSize: 14,
                color: _AttendancePalette.mutedText,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _dateTile('From', _start, isStart: true),
                const SizedBox(width: 12),
                _dateTile('To', _end, isStart: false),
              ],
            ),
            if (!_valid) ...[
              const SizedBox(height: 10),
              const Text(
                'From date must be on or before the To date.',
                key: ValueKey('filter_range_error'),
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: _AttendancePalette.danger,
                ),
              ),
            ],
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: const ValueKey('filter_reset_button'),
                    onPressed: () {
                      final range = widget.defaultRange();
                      setState(() {
                        _start = range.start;
                        _end = range.end;
                      });
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _AttendancePalette.forestGreen,
                      side: const BorderSide(
                        color: _AttendancePalette.sageBorder,
                      ),
                      minimumSize: const Size(0, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'This month',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    key: const ValueKey('filter_apply_button'),
                    onPressed: _valid
                        ? () => Navigator.of(
                            context,
                          ).pop(DateTimeRange(start: _start, end: _end))
                        : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: _AttendancePalette.forestGreen,
                      disabledBackgroundColor: _AttendancePalette.disabledBg,
                      minimumSize: const Size(0, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'Apply',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
