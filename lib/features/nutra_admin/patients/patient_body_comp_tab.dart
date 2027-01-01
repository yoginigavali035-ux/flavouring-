import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/device_downloads.dart';
import '../admin_patients_helper.dart';
import '../reports/body_comp_tab.dart' show BodyCompPdfViewerScreen, showBodyCompPdfUploadSheet;
import '../reports/body_log_form_screen.dart' show memberIdOf, memberNameOf;
import '../reports/reports_api.dart';
import '../reports/reports_ui.dart' show confirmDestructive, showReportSnack;

/// Metrics shown for a body-composition log (same list and order as the web
/// Patient Profile's `COMP_TREND_ROWS`).
const List<Map<String, String>> kPatientCompRows = [
  {'label': 'Weight', 'key': 'weight', 'unit': 'kg'},
  {'label': 'Height', 'key': 'height', 'unit': 'cm'},
  {'label': 'Body Fat %', 'key': 'bodyFatPercent', 'unit': '%'},
  {'label': 'Muscle Mass', 'key': 'muscleMass', 'unit': 'kg'},
  {'label': 'Visceral Fat', 'key': 'visceralFat', 'unit': 'level'},
  {'label': 'Body Water %', 'key': 'bodyWaterPercent', 'unit': '%'},
  {'label': 'Bone Mass', 'key': 'boneMass', 'unit': 'kg'},
  {'label': 'Metabolic Age', 'key': 'metabolicAge', 'unit': 'yrs'},
  {'label': 'BMR', 'key': 'bmr', 'unit': 'kcal'},
  {'label': 'Waist', 'key': 'measurements.waist', 'unit': 'cm'},
  {'label': 'Hip', 'key': 'measurements.hip', 'unit': 'cm'},
  {'label': 'Chest', 'key': 'measurements.chest', 'unit': 'cm'},
  {'label': 'Neck', 'key': 'measurements.neck', 'unit': 'cm'},
  {'label': 'Thigh', 'key': 'measurements.thigh', 'unit': 'cm'},
  {'label': 'Calf', 'key': 'measurements.calf', 'unit': 'cm'},
  {'label': 'MUAC', 'key': 'measurements.muac', 'unit': 'cm'},
];

/// Value of [key] in a log; `measurements.x` reads the nested map. Null when
/// missing or blank.
dynamic patientCompValue(Map entry, String key) {
  final v = key.startsWith('measurements.')
      ? (entry['measurements'] is Map ? entry['measurements'][key.split('.')[1]] : null)
      : entry[key];
  if (v == null || v.toString().trim().isEmpty) return null;
  return v;
}

DateTime? _date(dynamic v) => v == null ? null : DateTime.tryParse(v.toString())?.toLocal();

String _fmtDate(dynamic v) {
  final d = _date(v);
  return d == null ? 'Date not recorded' : DateFormat('dd MMM yyyy').format(d);
}

const _teal = Color(BrandHex.staffDeep);
const _tealSoft = Color(BrandHex.staffTintSoft);
const _pdfRed = Color(0xFFDC2626);
const _pdfRedSoft = Color(0xFFFDECEA);

/// Data access for the tab. Reuses the Reports module's calls; tests override.
class PatientBodyCompApi extends ReportsApi {
  const PatientBodyCompApi();

  /// PDF reports come with the member record (`GET /api/nutra/members/:id`).
  Future<List<Map<String, dynamic>>> fetchReports(String memberId) async {
    final res = await ApiService.get(ApiConstants.nutraMemberDetail(memberId));
    final d = res.data;
    if (d is Map && d['success'] == false) {
      throw FormatException((d['message'] ?? 'Request failed').toString());
    }
    final data = d is Map ? d['data'] : null;
    final list = data is Map ? data['bodyCompositionReports'] : null;
    return list is List ? list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : [];
  }
}

/// Patient Profile → Body Composition: Numeric Logs and PDF Reports, with
/// upload / view / download / delete, matching the web profile.
class PatientBodyCompTab extends StatefulWidget {
  const PatientBodyCompTab({
    super.key,
    required this.member,
    required this.history,
    required this.reports,
    this.api = const PatientBodyCompApi(),
    this.trendBuilder,
  });

  final Map<String, dynamic> member;

  /// Logs already loaded by the profile (refreshed on pull-down).
  final List<dynamic> history;

  /// `member.bodyCompositionReports`.
  final List<dynamic> reports;
  final PatientBodyCompApi api;

  /// Optional trend table shown above the logs.
  final Widget Function(List<dynamic> history)? trendBuilder;

  @override
  State<PatientBodyCompTab> createState() => _PatientBodyCompTabState();
}

class _PatientBodyCompTabState extends State<PatientBodyCompTab> {
  late List<Map<String, dynamic>> _history = _maps(widget.history);
  late List<Map<String, dynamic>> _reports = _maps(widget.reports);
  int _sub = 0; // 0 numeric, 1 pdf
  String? _error;
  final Set<String> _busy = {};

  static List<Map<String, dynamic>> _maps(List l) =>
      l.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();

  String get _memberId => memberIdOf(widget.member);

  List<Map<String, dynamic>> get _sortedHistory => [..._history]
    ..sort((a, b) => (_date(b['recordedAt']) ?? DateTime(0)).compareTo(_date(a['recordedAt']) ?? DateTime(0)));

  List<Map<String, dynamic>> get _sortedReports => [..._reports]
    ..sort((a, b) => (_date(b['uploadedAt']) ?? DateTime(0)).compareTo(_date(a['uploadedAt']) ?? DateTime(0)));

  Future<void> _refresh() async {
    try {
      final r = await Future.wait([widget.api.fetchBodyHistory(_memberId), widget.api.fetchReports(_memberId)]);
      if (!mounted) return;
      setState(() {
        _history = r[0];
        _reports = r[1];
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = reportErrorMessage(e));
    }
  }

  Future<void> _upload() async {
    final updated = await showBodyCompPdfUploadSheet(context, api: widget.api, member: widget.member);
    if (updated == null || !mounted) return;
    setState(() {
      _reports = updated;
      _sub = 1;
    });
    showReportSnack(context, 'PDF report uploaded successfully');
  }

  Future<void> _deleteLog(Map<String, dynamic> e) async {
    final id = (e['_id'] ?? e['id'] ?? '').toString();
    if (id.isEmpty) return;
    final ok = await confirmDestructive(
      context,
      title: 'Delete body composition log?',
      message: 'The entry from ${_fmtDate(e['recordedAt'])} will be removed permanently.',
    );
    if (!ok || !mounted) return;
    setState(() => _busy.add(id));
    try {
      await widget.api.deleteBodyLog(_memberId, id);
      if (!mounted) return;
      setState(() => _history.removeWhere((h) => (h['_id'] ?? h['id']).toString() == id));
      showReportSnack(context, 'Body composition log deleted');
    } catch (err) {
      if (mounted) showReportSnack(context, reportErrorMessage(err), error: true);
    } finally {
      if (mounted) setState(() => _busy.remove(id));
    }
  }

  String _reportName(Map r) {
    final n = (r['reportName'] ?? r['name'] ?? '').toString().trim();
    return n.isEmpty ? 'Body Composition Report' : n;
  }

  void _view(Map<String, dynamic> r) {
    final url = (r['pdfUrl'] ?? '').toString();
    if (url.isEmpty) {
      showReportSnack(context, 'This report has no file attached', error: true);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BodyCompPdfViewerScreen(
          api: widget.api,
          memberName: memberNameOf(widget.member),
          memberEmail: (widget.member['email'] ?? '').toString(),
          reportName: _reportName(r),
          uploadedAtLabel: _fmtDate(r['uploadedAt']),
          status: 'Uploaded',
          pdfUrl: url,
        ),
      ),
    );
  }

  Future<void> _download(Map<String, dynamic> r) async {
    final url = (r['pdfUrl'] ?? '').toString();
    if (url.isEmpty) return;
    showReportSnack(context, 'Downloading…');
    try {
      final saved = await widget.api.downloadPdf(url, '${_reportName(r)} - ${memberNameOf(widget.member)}');
      if (!mounted) return;
      showReportSnack(
        context,
        'Saved to ${saved.location}: ${saved.fileName}',
        action: SnackBarAction(label: 'Open', textColor: Colors.white, onPressed: () => DeviceDownloads.open(saved)),
      );
    } catch (e) {
      if (mounted) showReportSnack(context, reportErrorMessage(e), error: true);
    }
  }

  Future<void> _deleteReport(Map<String, dynamic> r) async {
    final id = (r['_id'] ?? r['id'] ?? '').toString();
    if (id.isEmpty) return;
    final ok = await confirmDestructive(
      context,
      title: 'Delete PDF report?',
      message: '"${_reportName(r)}" will be removed from ${memberNameOf(widget.member)}\'s reports.',
    );
    if (!ok || !mounted) return;
    setState(() => _busy.add(id));
    try {
      final updated = await widget.api.deletePdfReport(_memberId, id);
      if (!mounted) return;
      setState(() => _reports = updated);
      showReportSnack(context, 'Report deleted');
    } catch (e) {
      if (mounted) showReportSnack(context, reportErrorMessage(e), error: true);
    } finally {
      if (mounted) setState(() => _busy.remove(id));
    }
  }

  // ── UI ─────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _actionBar(),
        Expanded(
          child: RefreshIndicator(
            color: AdminPatientsPalette.forestGreen,
            onRefresh: _refresh,
            child: ListView(
              key: PageStorageKey('bc_list_$_sub'),
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
              children: [
                if (_error != null) _errorBanner(),
                if (_sub == 0) ..._numeric() else ..._pdfs(),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _actionBar() => Container(
    color: Colors.white,
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: AdminPatientsPalette.sageSoft,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Expanded(child: _segment(0, 'Numeric Logs (${_history.length})', Icons.bar_chart_rounded, const Key('bc_sub_numeric'))),
              const SizedBox(width: 4),
              Expanded(child: _segment(1, 'PDF Reports (${_reports.length})', Icons.picture_as_pdf_outlined, const Key('bc_sub_pdf'))),
            ],
          ),
        ),
        const SizedBox(height: 10),
        ElevatedButton.icon(
          key: const Key('bc_upload_btn'),
          style: ElevatedButton.styleFrom(
            backgroundColor: _teal,
            foregroundColor: Colors.white,
            elevation: 0,
            minimumSize: const Size(0, 46),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
          ),
          onPressed: _upload,
          icon: const Icon(Icons.upload_file_rounded, size: 19),
          label: const Text('Upload PDF Report'),
        ),
      ],
    ),
  );

  Widget _segment(int index, String label, IconData icon, Key key) {
    final sel = _sub == index;
    return Semantics(
      selected: sel,
      button: true,
      child: Material(
        color: sel ? _teal : Colors.transparent,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          key: key,
          borderRadius: BorderRadius.circular(9),
          onTap: () => setState(() => _sub = index),
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            alignment: Alignment.center,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 16, color: sel ? Colors.white : AdminPatientsPalette.mutedText),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: sel ? Colors.white : AdminPatientsPalette.darkText,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _errorBanner() => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
    decoration: BoxDecoration(
      color: _pdfRedSoft,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: AdminPatientsPalette.danger.withValues(alpha: 0.25)),
    ),
    child: Row(
      children: [
        const Icon(Icons.error_outline_rounded, size: 18, color: AdminPatientsPalette.danger),
        const SizedBox(width: 8),
        Expanded(child: Text(_error!, style: const TextStyle(fontSize: 12.5, color: AdminPatientsPalette.danger))),
        TextButton(onPressed: _refresh, child: const Text('Retry')),
      ],
    ),
  );

  Widget _empty({required Key key, required IconData icon, required String title, required String body, Widget? action}) =>
      Container(
        key: key,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AdminPatientsPalette.sageBorder),
        ),
        child: Column(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: const BoxDecoration(color: AdminPatientsPalette.sageSoft, shape: BoxShape.circle),
              child: Icon(icon, size: 28, color: AdminPatientsPalette.forestGreen),
            ),
            const SizedBox(height: 14),
            Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AdminPatientsPalette.darkText)),
            const SizedBox(height: 6),
            Text(body, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12.5, color: AdminPatientsPalette.mutedText, height: 1.4)),
            if (action != null) ...[const SizedBox(height: 16), action],
          ],
        ),
      );

  // Numeric logs ───────────────────────────────────────────────────────────────

  List<Widget> _numeric() {
    if (_history.isEmpty) {
      return [
        _empty(
          key: const Key('bc_empty_numeric'),
          icon: Icons.bar_chart_rounded,
          title: 'No numeric body composition data recorded yet.',
          body: 'Entries logged by the patient from their Health page will appear here.',
        ),
      ];
    }
    return [
      if (widget.trendBuilder != null) ...[widget.trendBuilder!(_history), const SizedBox(height: 14)],
      for (final e in _sortedHistory) _logCard(e),
    ];
  }

  Widget _logCard(Map<String, dynamic> e) {
    final id = (e['_id'] ?? e['id'] ?? '').toString();
    final by = (e['recordedBy'] ?? '').toString().trim();
    final tiles = [
      for (final row in kPatientCompRows)
        if (patientCompValue(e, row['key']!) != null) (row['label']!, '${patientCompValue(e, row['key']!)}', row['unit']!),
    ];
    final before = (e['beforePhotoUrl'] ?? '').toString();
    final after = (e['afterPhotoUrl'] ?? '').toString();

    return Container(
      key: Key('bc_log_card_$id'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AdminPatientsPalette.sageBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.event_note_rounded, size: 18, color: AdminPatientsPalette.forestGreen),
              const SizedBox(width: 8),
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(_fmtDate(e['recordedAt']), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AdminPatientsPalette.darkText)),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: AdminPatientsPalette.sageSoft, borderRadius: BorderRadius.circular(20)),
                      child: Text(
                        'Logged by ${by.isEmpty ? 'member' : by}',
                        style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AdminPatientsPalette.forestGreen),
                      ),
                    ),
                  ],
                ),
              ),
              if (_busy.contains(id))
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                )
              else
                IconButton(
                  key: Key('bc_log_delete_$id'),
                  tooltip: 'Delete entry',
                  onPressed: () => _deleteLog(e),
                  icon: const Icon(Icons.delete_outline_rounded, color: AdminPatientsPalette.danger),
                ),
            ],
          ),
          const Divider(height: 18, color: AdminPatientsPalette.sageBorder),
          if (tiles.isEmpty)
            const Text('No measurements in this entry.', style: TextStyle(fontSize: 12.5, color: AdminPatientsPalette.mutedText))
          else
            LayoutBuilder(
              builder: (context, box) {
                final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
                final cols = (box.maxWidth / (104 * scale)).floor().clamp(1, 5);
                final w = (box.maxWidth - 8 * (cols - 1)) / cols;
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final (label, value, unit) in tiles)
                      Container(
                        width: w,
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                        decoration: BoxDecoration(
                          color: AdminPatientsPalette.background,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AdminPatientsPalette.sageBorder),
                        ),
                        child: Column(
                          children: [
                            Text(
                              label.toUpperCase(),
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 9.5, letterSpacing: 0.5, fontWeight: FontWeight.w800, color: AdminPatientsPalette.mutedText),
                            ),
                            const SizedBox(height: 4),
                            Text.rich(
                              TextSpan(
                                text: value,
                                children: [
                                  TextSpan(
                                    text: ' $unit',
                                    style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: AdminPatientsPalette.mutedText),
                                  ),
                                ],
                              ),
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AdminPatientsPalette.darkText),
                            ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
          if (before.isNotEmpty || after.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text('PROGRESS PHOTOS', style: TextStyle(fontSize: 10.5, letterSpacing: 0.8, fontWeight: FontWeight.w800, color: AdminPatientsPalette.mutedText)),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: _photo('Before', before)),
                const SizedBox(width: 10),
                Expanded(child: _photo('After', after)),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _photo(String label, String url) {
    final box = Container(
      height: 130,
      decoration: BoxDecoration(
        color: AdminPatientsPalette.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AdminPatientsPalette.sageBorder),
      ),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      child: url.isEmpty
          ? Text('No ${label.toLowerCase()} photo', style: const TextStyle(fontSize: 11.5, color: AdminPatientsPalette.mutedText))
          : Image.network(
              ReportsApi.resolveFileUrl(url),
              fit: BoxFit.cover,
              width: double.infinity,
              height: double.infinity,
              errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined, color: AdminPatientsPalette.mutedText),
            ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('$label Photo', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AdminPatientsPalette.mutedText)),
        const SizedBox(height: 4),
        url.isEmpty
            ? box
            : InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () async {
                  try {
                    await widget.api.openPdf(url); // opens any file URL externally
                  } catch (e) {
                    if (mounted) showReportSnack(context, reportErrorMessage(e), error: true);
                  }
                },
                child: box,
              ),
      ],
    );
  }

  // PDF reports ────────────────────────────────────────────────────────────────

  List<Widget> _pdfs() {
    if (_reports.isEmpty) {
      return [
        _empty(
          key: const Key('bc_empty_pdf'),
          icon: Icons.picture_as_pdf_outlined,
          title: 'No PDF reports uploaded yet for this patient.',
          body: 'Upload PDF body composition reports to track overall progress.',
          action: OutlinedButton.icon(
            key: const Key('bc_upload_first'),
            style: OutlinedButton.styleFrom(
              foregroundColor: _teal,
              side: const BorderSide(color: _teal),
              minimumSize: const Size(0, 44),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: _upload,
            icon: const Icon(Icons.upload_file_rounded, size: 18),
            label: const Text('Upload First PDF Report', style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ),
      ];
    }
    return [for (final r in _sortedReports) _reportCard(r)];
  }

  Widget _reportCard(Map<String, dynamic> r) {
    final id = (r['_id'] ?? r['id'] ?? '').toString();
    final hasFile = (r['pdfUrl'] ?? '').toString().isNotEmpty;
    final busy = _busy.contains(id);
    ButtonStyle style(Color fg, Color bg) => TextButton.styleFrom(
      foregroundColor: fg,
      backgroundColor: bg,
      minimumSize: const Size(0, 40),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
    );

    return Container(
      key: Key('bc_pdf_card_$id'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AdminPatientsPalette.sageBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: _pdfRedSoft, borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.picture_as_pdf_rounded, color: _pdfRed, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_reportName(r), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AdminPatientsPalette.darkText)),
                    const SizedBox(height: 3),
                    Text('Uploaded ${_fmtDate(r['uploadedAt'])}', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AdminPatientsPalette.mutedText)),
                  ],
                ),
              ),
            ],
          ),
          const Divider(height: 20, color: AdminPatientsPalette.sageBorder),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton.icon(
                key: Key('bc_pdf_view_$id'),
                style: style(_teal, _tealSoft),
                onPressed: hasFile ? () => _view(r) : null,
                icon: const Icon(Icons.visibility_outlined, size: 17),
                label: const Text('View PDF'),
              ),
              TextButton.icon(
                key: Key('bc_pdf_download_$id'),
                style: style(AdminPatientsPalette.forestGreen, AdminPatientsPalette.sageSoft),
                onPressed: hasFile ? () => _download(r) : null,
                icon: const Icon(Icons.download_rounded, size: 17),
                label: const Text('Download'),
              ),
              if (busy)
                const Padding(
                  padding: EdgeInsets.all(10),
                  child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                )
              else
                IconButton(
                  key: Key('bc_pdf_delete_$id'),
                  tooltip: 'Delete PDF report',
                  onPressed: () => _deleteReport(r),
                  icon: const Icon(Icons.delete_outline_rounded, color: AdminPatientsPalette.danger),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
