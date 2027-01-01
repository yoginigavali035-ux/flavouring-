import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../ui/admin_ui.dart';
import 'classes_api.dart';
import 'classes_logic.dart';
import 'classes_ui.dart';

/// Opens the Add / Edit Class form. Mobile → bottom sheet; wide → centred
/// modal over a blurred backdrop. Resolves `true` when the class was saved.
Future<bool> showClassForm(
  BuildContext context, {
  required ClassesApi api,
  Map<String, dynamic>? existing,
}) async {
  final wide = MediaQuery.sizeOf(context).width >= 720;
  final form = ClassForm(api: api, existing: existing, wide: wide);
  if (!wide) {
    final r = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => form,
    );
    return r ?? false;
  }
  final r = await showGeneralDialog<bool>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close class form',
    barrierColor: Colors.black.withValues(alpha: 0.28),
    transitionDuration: clDuration(context, 200),
    pageBuilder: (c, _, _) => BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
      child: Center(child: form),
    ),
    transitionBuilder: (c, a, _, child) {
      final t = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: t,
        child: ScaleTransition(scale: Tween(begin: 0.96, end: 1.0).animate(t), child: child),
      );
    },
  );
  return r ?? false;
}

class ClassForm extends StatefulWidget {
  const ClassForm({super.key, required this.api, this.existing, this.wide = false});
  final ClassesApi api;
  final Map<String, dynamic>? existing;
  final bool wide;

  @override
  State<ClassForm> createState() => _ClassFormState();
}

class _ClassFormState extends State<ClassForm> {
  String? _className;
  String? _trainerName;
  String? _trainerId;
  String _start = '';
  String _end = '';
  final _duration = TextEditingController();
  final _capacity = TextEditingController();
  final _description = TextEditingController();
  List<String> _days = [];
  String _status = 'Active';

  List<Map<String, dynamic>> _trainers = [];
  bool _trainersLoading = true;
  String? _trainersError;

  Map<String, String> _errors = {};
  bool _saving = false;
  String? _saveError;

  bool get _editing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      final s = e['schedule'] is Map ? e['schedule'] as Map : const {};
      _className = (e['className'] ?? '').toString().trim().isEmpty ? null : e['className'].toString();
      _trainerName = (e['trainerName'] ?? '').toString().trim().isEmpty ? null : e['trainerName'].toString();
      _trainerId = e['trainerId']?.toString();
      _start = (s['startTime'] ?? '').toString();
      _end = (s['endTime'] ?? '').toString();
      _duration.text = s['duration'] == null ? '' : '${asInt(s['duration'])}';
      _days = classDays(e);
      _capacity.text = e['totalCapacity'] == null ? '' : '${asInt(e['totalCapacity'])}';
      _description.text = (e['description'] ?? '').toString();
      _status = (e['status'] ?? 'Active').toString();
    }
    _loadTrainers();
  }

  @override
  void dispose() {
    _duration.dispose();
    _capacity.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _loadTrainers() async {
    setState(() {
      _trainersLoading = true;
      _trainersError = null;
    });
    try {
      final t = await widget.api.fetchTrainers();
      if (!mounted) return;
      setState(() => _trainers = t);
    } catch (e) {
      if (mounted) setState(() => _trainersError = classesErrorMessage(e));
    } finally {
      if (mounted) setState(() => _trainersLoading = false);
    }
  }

  static String _trainerLabel(Map t) =>
      (t['name'] ?? t['fullName'] ?? '').toString().trim();

  List<String> get _trainerNames {
    final names = <String>[];
    for (final t in _trainers) {
      final n = _trainerLabel(t);
      if (n.isNotEmpty && !names.contains(n)) names.add(n);
    }
    if (_trainerName != null && !names.contains(_trainerName)) names.insert(0, _trainerName!);
    return names;
  }

  List<String> get _classNames => [
    if (_className != null && !kClassOptions.contains(_className)) _className!,
    ...kClassOptions,
  ];

  void _clearError(String key) {
    if (_errors.containsKey(key)) setState(() => _errors = {..._errors}..remove(key));
  }

  Future<void> _pickTime(bool start) async {
    TimeOfDay? oneHourAfterStart() {
      final s = parseClassTime(_start);
      if (s == null) return null;
      final m = (s.hour * 60 + s.minute + 60).clamp(0, 23 * 60 + 59);
      return TimeOfDay(hour: m ~/ 60, minute: m % 60);
    }

    final current = parseClassTime(start ? _start : _end) ??
        (start ? const TimeOfDay(hour: 6, minute: 0) : (oneHourAfterStart() ?? const TimeOfDay(hour: 7, minute: 0)));
    final picked = await showTimePicker(
      context: context,
      initialTime: current,
      builder: (c, child) => Theme(
        data: Theme.of(c).copyWith(colorScheme: Theme.of(c).colorScheme.copyWith(primary: CL.teal)),
        child: child!,
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (start) {
        _start = formatClassTime(picked);
        _errors = {..._errors}..remove('start');
      } else {
        _end = formatClassTime(picked);
        _errors = {..._errors}..remove('end');
      }
      final d = durationMinutes(parseClassTime(_start), parseClassTime(_end));
      if (d != null) {
        _duration.text = '$d';
        _errors.remove('duration');
      }
    });
  }

  Future<void> _submit() async {
    final errors = validateClassForm(
      className: _className ?? '',
      trainerName: _trainerName ?? '',
      startTime: _start,
      endTime: _end,
      duration: _duration.text,
      days: _days,
      capacity: _capacity.text,
      enrolled: asInt(widget.existing?['enrolledMembers']),
    );
    setState(() {
      _errors = errors;
      _saveError = null;
    });
    if (errors.isNotEmpty) return;

    final payload = <String, dynamic>{
      'className': _className,
      'trainerName': _trainerName,
      // Only send a real ObjectId; otherwise the backend assigns one as before.
      if (_trainerId != null && RegExp(r'^[a-fA-F0-9]{24}$').hasMatch(_trainerId!)) 'trainerId': _trainerId,
      'schedule': {
        'startTime': _start,
        'endTime': _end,
        'duration': int.parse(_duration.text.trim()),
        'days': _days,
      },
      'totalCapacity': int.parse(_capacity.text.trim()),
      'description': _description.text.trim(),
      if (_editing) 'status': _status,
    };

    setState(() => _saving = true);
    try {
      if (_editing) {
        await widget.api.updateClass(widget.existing!['_id'].toString(), payload);
      } else {
        await widget.api.createClass(payload);
      }
      if (!mounted) return;
      showClSnack(context, _editing ? 'Class updated' : 'Class added');
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _saveError = classesErrorMessage(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ── Fields ────────────────────────────────────────────────────────────────

  Widget _dropdown({
    required String key,
    required String hint,
    required IconData icon,
    required String? value,
    required List<String> items,
    required ValueChanged<String?>? onChanged,
  }) => AdminSelectField<String>(
    key: ValueKey('field-$key'),
    value: value,
    hint: hint,
    icon: icon,
    error: _errors[key],
    options: [for (final i in items) AdminOption(i, i)],
    onChanged: onChanged == null ? null : (v) => onChanged(v),
  );

  Widget _classField() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const ClFieldLabel('Class Name', required: true),
      _dropdown(
        key: 'className',
        hint: 'Select class',
        icon: Icons.fitness_center,
        value: _className,
        items: _classNames,
        onChanged: (v) {
          setState(() => _className = v);
          _clearError('className');
        },
      ),
    ],
  );

  Widget _trainerField() {
    Widget body;
    if (_trainersLoading) {
      body = InputDecorator(
        decoration: clInput(icon: Icons.person_outline),
        child: const Row(children: [
          SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: CL.teal)),
          SizedBox(width: 10),
          Flexible(child: Text('Loading trainers…', overflow: TextOverflow.ellipsis, style: TextStyle(color: CL.muted, fontSize: 13.5))),
        ]),
      );
    } else if (_trainersError != null && _trainerNames.isEmpty) {
      body = InputDecorator(
        decoration: clInput(icon: Icons.person_outline, error: _errors['trainer']),
        child: Row(children: [
          const Expanded(child: Text('Could not load trainers', style: TextStyle(color: CL.error, fontSize: 13))),
          GestureDetector(
            onTap: _loadTrainers,
            child: const Text('Retry', style: TextStyle(color: CL.teal, fontWeight: FontWeight.w700)),
          ),
        ]),
      );
    } else if (_trainerNames.isEmpty) {
      body = InputDecorator(
        decoration: clInput(icon: Icons.person_outline, error: _errors['trainer']),
        child: const Text('No trainers found. Add a trainer first.', style: TextStyle(color: CL.muted, fontSize: 13)),
      );
    } else {
      body = _dropdown(
        key: 'trainer',
        hint: 'Select trainer',
        icon: Icons.person_outline,
        value: _trainerName,
        items: _trainerNames,
        onChanged: (v) {
          final t = _trainers.where((t) => _trainerLabel(t) == v).firstOrNull;
          setState(() {
            _trainerName = v;
            _trainerId = (t?['id'] ?? t?['_id'])?.toString() ?? _trainerId;
          });
          _clearError('trainer');
        },
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [const ClFieldLabel('Trainer Name', required: true), body],
    );
  }

  Widget _timeField(bool start) {
    final value = start ? _start : _end;
    final key = start ? 'start' : 'end';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClFieldLabel(start ? 'Start Time' : 'End Time', required: true),
        InkWell(
          key: ValueKey('field-$key'),
          borderRadius: BorderRadius.circular(10),
          onTap: () => _pickTime(start),
          child: InputDecorator(
            decoration: clInput(icon: Icons.access_time, error: _errors[key]),
            child: Text(
              value.isEmpty ? 'Select time' : value,
              style: TextStyle(fontSize: 14, color: value.isEmpty ? CL.muted : CL.text),
            ),
          ),
        ),
      ],
    );
  }

  Widget _numberField(String key, String label, String hint, IconData icon, TextEditingController c, {String? helper}) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      ClFieldLabel(label, required: true),
      TextField(
        key: ValueKey('field-$key'),
        controller: c,
        keyboardType: TextInputType.number,
        style: const TextStyle(fontSize: 14, color: CL.text),
        onChanged: (_) => _clearError(key),
        decoration: clInput(hint: hint, icon: icon, error: _errors[key]).copyWith(
          helperText: helper,
          helperStyle: const TextStyle(color: CL.muted, fontSize: 11.5),
        ),
      ),
    ],
  );

  Widget _daysField() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const ClFieldLabel('Days', required: true),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final d in [...kWeekDays, kDaily])
            ClDayChip(
              d,
              key: ValueKey('day-$d'),
              selected: _days.contains(d),
              onTap: () {
                setState(() => _days = toggleDay(_days, d));
                _clearError('days');
              },
            ),
        ],
      ),
      if (_errors['days'] != null)
        Padding(
          padding: const EdgeInsets.only(top: 6, left: 4),
          child: Text(_errors['days']!, style: const TextStyle(color: CL.error, fontSize: 12)),
        ),
    ],
  );

  Widget _statusField() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const ClFieldLabel('Status'),
      Wrap(
        spacing: 8,
        children: [
          for (final s in const ['Active', 'Inactive', 'Paused'])
            ClDayChip(s, key: ValueKey('status-$s'), selected: _status == s, onTap: () => setState(() => _status = s)),
        ],
      ),
    ],
  );

  Widget _descriptionField() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const ClFieldLabel('Description'),
      TextField(
        key: const ValueKey('field-description'),
        controller: _description,
        minLines: 3,
        maxLines: 5,
        maxLength: 500,
        style: const TextStyle(fontSize: 14, color: CL.text),
        decoration: clInput(hint: 'Short description of the class (optional)'),
      ),
    ],
  );

  Widget _pair(Widget a, Widget b) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [Expanded(child: a), const SizedBox(width: 14), Expanded(child: b)],
  );

  List<Widget> _fields(bool twoCol) {
    const gap = SizedBox(height: 16);
    final duration = _numberField('duration', 'Duration (min)', 'e.g. 60', Icons.timer_outlined, _duration,
        helper: 'Auto-calculated from times, editable');
    final capacity = _numberField('capacity', 'Total Capacity', 'e.g. 20', Icons.groups_outlined, _capacity);
    if (twoCol) {
      return [
        _pair(_classField(), _trainerField()),
        gap,
        _pair(_timeField(true), _timeField(false)),
        gap,
        _pair(duration, capacity),
        gap,
        _daysField(),
        if (_editing) ...[gap, _statusField()],
        gap,
        _descriptionField(),
      ];
    }
    return [
      _classField(),
      gap,
      _trainerField(),
      gap,
      _pair(_timeField(true), _timeField(false)),
      gap,
      duration,
      gap,
      _daysField(),
      gap,
      capacity,
      if (_editing) ...[gap, _statusField()],
      gap,
      _descriptionField(),
    ];
  }

  Widget _header() => Row(
    children: [
      const ClIconCircle(Icons.calendar_month_outlined, size: 42),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_editing ? 'Edit Class' : 'Add New Class',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: CL.text)),
            const SizedBox(height: 2),
            Text(_editing ? 'Update the class schedule and details' : 'Create a class schedule for members',
                style: const TextStyle(fontSize: 12.5, color: CL.sub)),
          ],
        ),
      ),
      IconButton(
        tooltip: 'Close',
        onPressed: _saving ? null : () => Navigator.of(context).pop(false),
        icon: const Icon(Icons.close, color: CL.sub),
      ),
    ],
  );

  Widget _footer() => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (_saveError != null)
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: CL.errorSoft, borderRadius: BorderRadius.circular(10)),
          child: Row(children: [
            const Icon(Icons.error_outline, color: CL.error, size: 18),
            const SizedBox(width: 8),
            Expanded(child: Text(_saveError!, style: const TextStyle(color: CL.error, fontSize: 12.5))),
          ]),
        ),
      if (_errors.isNotEmpty)
        const Padding(
          padding: EdgeInsets.only(bottom: 8),
          child: Text('Please fix the highlighted fields.', style: TextStyle(color: CL.error, fontSize: 12.5)),
        ),
      Row(
        children: [
          Expanded(
            child: ClOutlineButton(
              label: 'Cancel',
              onPressed: _saving ? null : () => Navigator.of(context).pop(false),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: ClPrimaryButton(
              key: const ValueKey('class-form-submit'),
              label: _editing ? 'Save Changes' : 'Add Class',
              icon: _editing ? Icons.check : Icons.add,
              busy: _saving,
              expand: true,
              onPressed: _submit,
            ),
          ),
        ],
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    if (widget.wide) {
      return Material(
        color: Colors.transparent,
        child: Container(
          width: 720,
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.9),
          margin: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: CL.border),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(padding: const EdgeInsets.fromLTRB(24, 20, 16, 12), child: _header()),
              const Divider(height: 1, color: CL.border),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: _fields(true)),
                ),
              ),
              const Divider(height: 1, color: CL.border),
              Padding(padding: const EdgeInsets.fromLTRB(24, 14, 24, 18), child: _footer()),
            ],
          ),
        ),
      );
    }
    final insets = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: insets),
      child: Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.92),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              margin: const EdgeInsets.only(top: 10),
              width: 42,
              height: 4.5,
              decoration: BoxDecoration(color: CL.border, borderRadius: BorderRadius.circular(4)),
            ),
            Padding(padding: const EdgeInsets.fromLTRB(18, 12, 8, 8), child: _header()),
            const Divider(height: 1, color: CL.border),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: _fields(false)),
              ),
            ),
            const Divider(height: 1, color: CL.border),
            SafeArea(
              top: false,
              child: Padding(padding: const EdgeInsets.fromLTRB(18, 12, 18, 14), child: _footer()),
            ),
          ],
        ),
      ),
    );
  }
}
