import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../nutra_meal_plans/widgets/meal_ui_controls.dart';
import 'reports_api.dart';
import 'reports_calc.dart';
import 'reports_ui.dart';

/// Add or edit one numeric body-composition log for a member.
/// Pops `true` after a successful save.
class BodyLogFormScreen extends StatefulWidget {
  const BodyLogFormScreen({
    super.key,
    required this.api,
    required this.members,
    this.memberId,
    this.existing,
  });
  final ReportsApi api;
  final List<Map<String, dynamic>> members;
  final String? memberId;

  /// Entry being edited (from the history API); null = new log.
  final Map<String, dynamic>? existing;

  @override
  State<BodyLogFormScreen> createState() => _BodyLogFormScreenState();
}

String memberIdOf(Map m) => (m['_id'] ?? m['id'] ?? '').toString();
String memberNameOf(Map m) =>
    (m['name'] ?? m['fullName'] ?? 'Member').toString();

class _BodyLogFormScreenState extends State<BodyLogFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final Map<String, TextEditingController> _ctrls = {
    for (final m in [...kCoreMetrics, ...kCircumferences])
      m.key: TextEditingController(),
  };
  String? _memberId;
  late DateTime _date;
  String? _beforePath;
  String? _afterPath;
  bool _saving = false;
  String? _memberError;

  bool get _editing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    _memberId = widget.memberId;
    final e = widget.existing;
    _date = parseDate(e?['recordedAt']) ?? DateTime.now();
    if (e != null) {
      for (final m in kCoreMetrics) {
        final v = toDoubleOrNull(e[m.key]);
        if (v != null) _ctrls[m.key]!.text = formatMetric(v);
      }
      final meas = e['measurements'] is Map
          ? e['measurements'] as Map
          : const {};
      for (final m in kCircumferences) {
        final v = toDoubleOrNull(meas[m.key]);
        if (v != null) _ctrls[m.key]!.text = formatMetric(v);
      }
    }
  }

  @override
  void dispose() {
    for (final c in _ctrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date.isAfter(now) ? now : _date,
      firstDate: DateTime(2015),
      lastDate: now,
      helpText: 'Recorded date',
      builder: (ctx, child) => Theme(
        data: Theme.of(
          ctx,
        ).copyWith(colorScheme: const ColorScheme.light(primary: RC.greenDark)),
        child: child!,
      ),
    );
    if (picked != null) setState(() => _date = picked);
  }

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
    if (picked != null) {
      setState(() {
        _memberId = picked;
        _memberError = null;
      });
    }
  }

  Future<void> _pickPhoto(bool before) async {
    final path = await widget.api.pickPhoto();
    if (path == null || !mounted) return;
    setState(() => before ? _beforePath = path : _afterPath = path);
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    final okFields = _formKey.currentState?.validate() ?? false;
    final memberOk = _memberId != null && _memberId!.isNotEmpty;
    setState(() => _memberError = memberOk ? null : 'Select a member');
    if (!okFields || !memberOk) return;

    final fields = <String, num>{};
    for (final m in kCoreMetrics) {
      final v = double.tryParse(_ctrls[m.key]!.text.trim());
      if (v != null) fields[m.key] = v;
    }
    final measurements = <String, num>{};
    for (final m in kCircumferences) {
      final v = double.tryParse(_ctrls[m.key]!.text.trim());
      if (v != null) measurements[m.key] = v;
    }
    if (fields.isEmpty &&
        measurements.isEmpty &&
        _beforePath == null &&
        _afterPath == null) {
      showReportSnack(context, 'Enter at least one measurement', error: true);
      return;
    }

    setState(() => _saving = true);
    try {
      await widget.api.saveBodyLog(
        _memberId!,
        compositionId: _editing
            ? (widget.existing!['_id'] ?? widget.existing!['id'])?.toString()
            : null,
        recordedAt: _date,
        fields: fields,
        measurements: measurements,
        beforePhotoPath: _beforePath,
        afterPhotoPath: _afterPath,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showReportSnack(context, reportErrorMessage(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final member = widget.members
        .where((m) => memberIdOf(m) == _memberId)
        .toList();
    final memberLabel = member.isEmpty ? null : memberNameOf(member.first);
    return Scaffold(
      backgroundColor: RC.bg,
      appBar: AppBar(
        backgroundColor: RC.header,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(
          _editing ? 'Edit Numeric Log' : 'Add Numeric Log',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            _section('Member & date', Icons.person_outline_rounded, [
              _label('Member *'),
              Material(
                color: RC.card,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  key: const ValueKey('log_member_select'),
                  borderRadius: BorderRadius.circular(14),
                  onTap: widget.memberId != null && _editing
                      ? null
                      : _pickMember,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: _memberError != null ? RC.red : RC.border,
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.person_rounded,
                          color: RC.green,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            memberLabel ?? 'Select member',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: memberLabel == null ? RC.muted : RC.text,
                            ),
                          ),
                        ),
                        const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          color: RC.green,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (_memberError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6, left: 12),
                  child: Text(
                    _memberError!,
                    style: const TextStyle(color: RC.red, fontSize: 12),
                  ),
                ),
              const SizedBox(height: 12),
              _label('Recorded date'),
              Material(
                color: RC.card,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  key: const ValueKey('log_date'),
                  borderRadius: BorderRadius.circular(14),
                  onTap: _pickDate,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: RC.border),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.event_rounded,
                          color: RC.green,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            DateFormat('d MMMM yyyy').format(_date),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: RC.text,
                            ),
                          ),
                        ),
                        const Icon(
                          Icons.edit_calendar_outlined,
                          color: RC.muted,
                          size: 20,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ]),
            _section('Core metrics', Icons.monitor_weight_outlined, [
              _grid(kCoreMetrics),
            ]),
            _section('Circumference (cm)', Icons.straighten_rounded, [
              _grid(kCircumferences),
            ]),
            _section('Progress photos', Icons.photo_camera_outlined, [
              Row(
                children: [
                  Expanded(
                    child: _photoBox(
                      'Before',
                      _beforePath,
                      widget.existing?['beforePhotoUrl'],
                      true,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _photoBox(
                      'After',
                      _afterPath,
                      widget.existing?['afterPhotoUrl'],
                      false,
                    ),
                  ),
                ],
              ),
            ]),
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text(
                'All measurements are optional. Previous logs are kept as history.',
                style: TextStyle(color: RC.muted, fontSize: 12.5),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: ElevatedButton(
            key: const ValueKey('log_save'),
            onPressed: _saving ? null : _save,
            style: RC.primaryButton(),
            child: _saving
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Colors.white,
                    ),
                  )
                : Text(_editing ? 'Update log' : 'Save log'),
          ),
        ),
      ),
    );
  }

  Widget _section(String title, IconData icon, List<Widget> children) =>
      Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: RC.card,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: RC.border),
          boxShadow: RC.shadow,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, color: RC.green, size: 21),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      color: RC.text,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      );

  Widget _label(String t) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      t,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: RC.text,
      ),
    ),
  );

  Widget _grid(List<BodyMetric> metrics) => LayoutBuilder(
    builder: (context, c) {
      final cols = c.maxWidth >= 520 ? 3 : 2;
      const gap = 10.0;
      final w = (c.maxWidth - gap * (cols - 1)) / cols;
      return Wrap(
        spacing: gap,
        runSpacing: 10,
        children: [
          for (final m in metrics)
            SizedBox(
              width: w,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${m.label} (${m.unit})',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: RC.muted,
                    ),
                  ),
                  const SizedBox(height: 5),
                  TextFormField(
                    key: ValueKey('log_field_${m.key}'),
                    controller: _ctrls[m.key],
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                    ],
                    validator: (v) => validateMetric(v ?? '', m),
                    decoration: RC.input('—'),
                  ),
                ],
              ),
            ),
        ],
      );
    },
  );

  Widget _photoBox(
    String label,
    String? localPath,
    dynamic existingUrl,
    bool before,
  ) {
    final remote = (existingUrl ?? '').toString();
    Widget preview;
    if (localPath != null && !kIsWeb) {
      preview = Image.file(File(localPath), fit: BoxFit.cover);
    } else if (remote.isNotEmpty) {
      preview = Image.network(
        ReportsApi.resolveFileUrl(remote),
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) =>
            const Icon(Icons.broken_image_outlined, color: RC.muted),
      );
    } else {
      preview = Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.add_a_photo_outlined, color: RC.green, size: 28),
          const SizedBox(height: 6),
          Text(
            '$label photo',
            style: const TextStyle(
              color: RC.muted,
              fontWeight: FontWeight.w600,
              fontSize: 12.5,
            ),
          ),
        ],
      );
    }
    return Material(
      color: RC.bg,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('log_photo_${before ? 'before' : 'after'}'),
        onTap: () => _pickPhoto(before),
        child: Container(
          height: 120,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: RC.border),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              preview,
              if (localPath != null || remote.isNotEmpty)
                Positioned(
                  left: 6,
                  bottom: 6,
                  child: Pill(
                    localPath != null ? '$label · new' : label,
                    color: RC.greenDark,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
