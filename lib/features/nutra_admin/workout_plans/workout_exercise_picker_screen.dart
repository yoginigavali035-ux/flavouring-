import 'package:flutter/material.dart';

import 'workout_exercise_fields.dart';
import 'workout_plan_models.dart';
import 'workout_plans_api.dart';
import 'workout_ui.dart';

const String _all = '';

/// "Add exercise" (web exercise drawer): Select Existing or Add Custom, then
/// sets/reps/weight, rest, time, video and instructions. Pops the exercise.
class WorkoutExercisePickerScreen extends StatefulWidget {
  const WorkoutExercisePickerScreen({
    super.key,
    required this.catalogue,
    required this.targetLabel,
    this.mediaPicker,
  });

  final WorkoutCatalogue catalogue;

  /// e.g. "master routine" or "Monday".
  final String targetLabel;
  final ExerciseMediaPicker? mediaPicker;

  @override
  State<WorkoutExercisePickerScreen> createState() => _WorkoutExercisePickerScreenState();
}

class _WorkoutExercisePickerScreenState extends State<WorkoutExercisePickerScreen> {
  bool _custom = false;
  String _bodyPart = _all;
  String _equipment = _all;
  String _query = '';
  Map<String, dynamic>? _selected;
  WorkoutExercise _draft = WorkoutExercise(name: '');
  final TextEditingController _customName = TextEditingController();
  final TextEditingController _search = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    widget.catalogue.addListener(_onCatalogue);
    widget.catalogue.loadExercises();
  }

  @override
  void dispose() {
    widget.catalogue.removeListener(_onCatalogue);
    _customName.dispose();
    _search.dispose();
    super.dispose();
  }

  void _onCatalogue() {
    if (mounted) setState(() {});
  }

  List<String> _distinct(Iterable<Map<String, dynamic>> list, String key) {
    final set = <String>{};
    for (final ex in list) {
      final v = workoutText(ex[key]);
      if (v.isNotEmpty) set.add(v);
    }
    return set.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }

  List<Map<String, dynamic>> get _filtered {
    final q = _query.trim().toLowerCase();
    return widget.catalogue.exercises.where((ex) {
      if (_bodyPart.isNotEmpty && workoutText(ex['bodyPart']) != _bodyPart) return false;
      if (_equipment.isNotEmpty && workoutText(ex['equipment']) != _equipment) return false;
      if (q.isNotEmpty && !workoutText(ex['name']).toLowerCase().contains(q)) return false;
      return true;
    }).toList();
  }

  void _select(Map<String, dynamic> ex) => setState(() {
        _selected = ex;
        _draft = WorkoutExercise.fromCatalogue(ex);
        _error = null;
      });

  void _setMode(bool custom) => setState(() {
        if (_custom == custom) return;
        _custom = custom;
        _selected = null;
        _error = null;
        _draft = WorkoutExercise(name: custom ? _customName.text : '');
      });

  bool get _ready => _custom ? _customName.text.trim().isNotEmpty : _selected != null;

  void _submit() {
    if (_custom) _draft.name = _customName.text.trim();
    if (_draft.name.trim().isEmpty) {
      setState(() => _error = 'Please select or enter an exercise name');
      return;
    }
    Navigator.of(context).pop(_draft);
  }

  @override
  Widget build(BuildContext context) {
    final showConfig = _custom || _selected != null;
    return Scaffold(
      backgroundColor: WorkoutPalette.background,
      appBar: workoutAppBar(title: 'Add exercise'),
      body: ListView(
        key: const ValueKey('exercise_picker_list'),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          _modeToggle(),
          const SizedBox(height: 14),
          if (_custom) ..._customSection() else ..._existingSection(),
          if (showConfig) ...[
            const SizedBox(height: 18),
            const Text('Sets & reps', style: _h2),
            const SizedBox(height: 4),
            const Text(
              'Add one row for each set the patient should perform.',
              style: TextStyle(fontSize: 13.5, color: WorkoutPalette.mutedText),
            ),
            const SizedBox(height: 10),
            WorkoutSetRowsEditor(
              key: ValueKey('rows_${_draft.id}'),
              rows: _draft.sets,
              onChanged: () => setState(() {}),
              keyPrefix: 'picker_',
            ),
            const SizedBox(height: 8),
            WorkoutExerciseDetailFields(
              key: ValueKey('details_${_draft.id}'),
              exercise: _draft,
              onChanged: () {},
              keyPrefix: 'picker_',
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: WorkoutPalette.danger, fontWeight: FontWeight.w700)),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: const BoxDecoration(
            color: WorkoutPalette.surface,
            border: Border(top: BorderSide(color: WorkoutPalette.sageBorder)),
          ),
          child: FilledButton.icon(
            key: const ValueKey('picker_add_button'),
            onPressed: _ready ? _submit : null,
            style: workoutFilledStyle(minHeight: 52),
            icon: const Icon(Icons.add_rounded),
            label: Text(
              'Add to ${widget.targetLabel}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ),
    );
  }

  Widget _modeToggle() => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: WorkoutPalette.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: WorkoutPalette.sageBorder),
        ),
        child: Row(
          children: [
            for (final custom in [false, true])
              Expanded(
                child: Material(
                  color: _custom == custom ? WorkoutPalette.forestGreen : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => _setMode(custom),
                    child: SizedBox(
                      height: 44,
                      child: Center(
                        child: Text(
                          custom ? 'Add custom' : 'Select existing',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: _custom == custom ? Colors.white : WorkoutPalette.darkText,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );

  List<Widget> _customSection() => [
        const WorkoutFieldLabel('Custom exercise name'),
        TextField(
          key: const ValueKey('custom_exercise_name_field'),
          controller: _customName,
          textCapitalization: TextCapitalization.words,
          onChanged: (_) => setState(() => _error = null),
          decoration: workoutInputDecoration(hint: 'Enter exercise name…'),
        ),
        const SizedBox(height: 12),
        const WorkoutFieldLabel('Demonstration GIF'),
        WorkoutMediaUploadField(
          url: _draft.gifUrl,
          picker: widget.mediaPicker,
          api: widget.catalogue.api,
          onUploaded: (url) => setState(() => _draft.gifUrl = url),
        ),
      ];

  List<Widget> _existingSection() {
    final cat = widget.catalogue;
    if (_selected != null) {
      final ex = _selected!;
      final meta = [workoutText(ex['bodyPart']), workoutText(ex['equipment'])]
          .where((s) => s.isNotEmpty)
          .join(' • ');
      return [
        WorkoutCard(
          key: const ValueKey('picker_selected_card'),
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              WorkoutExerciseThumb(exercise: ex, size: 72),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(workoutText(ex['name']), style: _h2),
                    if (meta.isNotEmpty)
                      Text(meta, style: const TextStyle(color: WorkoutPalette.mutedText)),
                  ],
                ),
              ),
              TextButton(
                onPressed: () => setState(() => _selected = null),
                style: TextButton.styleFrom(foregroundColor: WorkoutPalette.forestGreen),
                child: const Text('Change', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ),
      ];
    }

    final bodyParts = _distinct(cat.exercises, 'bodyPart');
    final equipment = _distinct(
      cat.exercises.where((e) => _bodyPart.isEmpty || workoutText(e['bodyPart']) == _bodyPart),
      'equipment',
    );
    final results = _filtered;
    return [
      Row(
        children: [
          Expanded(
            child: WorkoutSelectField(
              title: 'Body part',
              value: _bodyPart,
              options: [
                const WorkoutSelectOption(_all, 'All body parts'),
                for (final b in bodyParts) WorkoutSelectOption(b, _cap(b)),
              ],
              onChanged: (v) => setState(() {
                _bodyPart = v;
                _equipment = _all;
              }),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: WorkoutSelectField(
              title: 'Equipment',
              value: _equipment,
              options: [
                const WorkoutSelectOption(_all, 'All equipment'),
                for (final e in equipment) WorkoutSelectOption(e, _cap(e)),
              ],
              onChanged: (v) => setState(() => _equipment = v),
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      TextField(
        key: const ValueKey('picker_search_field'),
        controller: _search,
        onChanged: (v) => setState(() => _query = v),
        decoration: workoutInputDecoration(
          hint: 'Search exercises',
          prefixIcon: const Icon(Icons.search_rounded, color: WorkoutPalette.mutedText),
        ),
      ),
      const SizedBox(height: 12),
      if (cat.exercisesLoading && cat.exercises.isEmpty)
        const Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator(color: WorkoutPalette.forestGreen)),
        )
      else if (cat.exercisesError != null && cat.exercises.isEmpty)
        WorkoutStateCard(
          icon: Icons.cloud_off_rounded,
          title: "Couldn't load exercises",
          message: cat.exercisesError!,
          actionLabel: 'Try again',
          onAction: () => cat.loadExercises(force: true),
          isError: true,
        )
      else if (results.isEmpty)
        const WorkoutStateCard(
          icon: Icons.search_off_rounded,
          title: 'No exercises match',
          message: 'Try another body part, equipment or search term.',
        )
      else ...[
        Text(
          '${results.length} ${results.length == 1 ? 'exercise' : 'exercises'}',
          style: const TextStyle(fontWeight: FontWeight.w700, color: WorkoutPalette.mutedText),
        ),
        const SizedBox(height: 8),
        // Keep the page light: show the first 100 matches; filters narrow it.
        for (final ex in results.take(100)) ...[
          _resultTile(ex),
          const SizedBox(height: 8),
        ],
        if (results.length > 100)
          const Text(
            'Showing the first 100 matches — refine the search to see more.',
            style: TextStyle(color: WorkoutPalette.mutedText),
          ),
      ],
    ];
  }

  Widget _resultTile(Map<String, dynamic> ex) {
    final meta = [workoutText(ex['bodyPart']), workoutText(ex['equipment'])]
        .where((s) => s.isNotEmpty)
        .map(_cap)
        .join(' • ');
    return Material(
      color: WorkoutPalette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: WorkoutPalette.sageBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('picker_result_${workoutText(ex['name'])}'),
        onTap: () => _select(ex),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              WorkoutExerciseThumb(exercise: ex, size: 52),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _cap(workoutText(ex['name'])),
                      style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: WorkoutPalette.darkText),
                    ),
                    if (meta.isNotEmpty)
                      Text(meta, style: const TextStyle(fontSize: 13.5, color: WorkoutPalette.mutedText)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: WorkoutPalette.mutedText),
            ],
          ),
        ),
      ),
    );
  }

  static String _cap(String s) => s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

  static const TextStyle _h2 = TextStyle(
    fontSize: 17,
    fontWeight: FontWeight.w800,
    color: WorkoutPalette.darkText,
  );
}
