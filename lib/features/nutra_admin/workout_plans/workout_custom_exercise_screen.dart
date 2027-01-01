import 'package:flutter/material.dart';

import 'workout_exercise_fields.dart';
import 'workout_plans_api.dart';
import 'workout_ui.dart';

/// Body for `POST /gym/exercises` (web `handleCreateExercise`).
Map<String, dynamic> buildCustomExercisePayload({
  required String name,
  required String category,
  required String muscleGroup,
  required String bodyPart,
  required String target,
  required String equipment,
  required String description,
  required String instructions,
  required String secondaryMuscles,
  required String videoUrl,
  required String gifUrl,
  required String sets,
  required String reps,
  required String rest,
}) =>
    <String, dynamic>{
      'name': name.trim(),
      'category': category.trim(),
      'muscleGroup': muscleGroup.trim(),
      'bodyPart': bodyPart.trim(),
      'target': target.trim(),
      'equipment': equipment.trim(),
      'description': description.trim(),
      'instructions': instructions.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList(),
      'secondaryMuscles': secondaryMuscles.split(',').map((m) => m.trim()).where((m) => m.isNotEmpty).toList(),
      'videoUrl': videoUrl.trim(),
      'gifUrl': gifUrl,
      'defaultSets': sets.trim(),
      'defaultReps': reps.trim(),
      'defaultRest': rest.trim(),
    };

/// Create Custom Exercise. Pops the created exercise.
class WorkoutCustomExerciseScreen extends StatefulWidget {
  const WorkoutCustomExerciseScreen({super.key, this.api = const WorkoutPlansApi(), this.mediaPicker});
  final WorkoutPlansApi api;
  final ExerciseMediaPicker? mediaPicker;

  @override
  State<WorkoutCustomExerciseScreen> createState() => _WorkoutCustomExerciseScreenState();
}

class _WorkoutCustomExerciseScreenState extends State<WorkoutCustomExerciseScreen> {
  final _c = <String, TextEditingController>{
    for (final k in const [
      'name', 'bodyPart', 'category', 'target', 'equipment', 'muscleGroup',
      'secondaryMuscles', 'instructions', 'description', 'videoUrl',
    ])
      k: TextEditingController(),
    'sets': TextEditingController(text: '3'),
    'reps': TextEditingController(text: '10-12'),
    'rest': TextEditingController(text: '60s'),
  };
  String _gifUrl = '';
  bool _saving = false;
  bool _nameError = false;

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  String _v(String k) => _c[k]!.text;

  Future<void> _save() async {
    if (_saving) return;
    if (_v('name').trim().isEmpty) {
      setState(() => _nameError = true);
      showWorkoutSnack(context, 'Exercise name is required', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      final created = await widget.api.createExercise(buildCustomExercisePayload(
        name: _v('name'),
        category: _v('category'),
        muscleGroup: _v('muscleGroup'),
        bodyPart: _v('bodyPart'),
        target: _v('target'),
        equipment: _v('equipment'),
        description: _v('description'),
        instructions: _v('instructions'),
        secondaryMuscles: _v('secondaryMuscles'),
        videoUrl: _v('videoUrl'),
        gifUrl: _gifUrl,
        sets: _v('sets'),
        reps: _v('reps'),
        rest: _v('rest'),
      ));
      if (!mounted) return;
      Navigator.of(context).pop(created);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showWorkoutSnack(context, workoutErrorMessage(e, 'Failed to create exercise'), error: true);
    }
  }

  Widget _field(String key, String label, String hint, {int lines = 1, TextInputType? keyboard}) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            WorkoutFieldLabel(label),
            TextField(
              key: ValueKey('custom_ex_$key'),
              controller: _c[key],
              minLines: lines,
              maxLines: lines == 1 ? 1 : lines + 3,
              keyboardType: keyboard,
              onChanged: key == 'name' && _nameError ? (_) => setState(() => _nameError = false) : null,
              decoration: workoutInputDecoration(
                hint: hint,
                errorText: key == 'name' && _nameError ? 'Exercise name is required' : null,
              ),
            ),
          ],
        ),
      );

  Widget _pair(Widget a, Widget b) => LayoutBuilder(
        builder: (context, c) => c.maxWidth < 360
            ? Column(children: [a, b])
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [Expanded(child: a), const SizedBox(width: 10), Expanded(child: b)],
              ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: WorkoutPalette.background,
        appBar: workoutAppBar(title: 'Create custom exercise'),
        body: ListView(
          key: const ValueKey('custom_exercise_form'),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            WorkoutCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _field('name', 'Exercise name *', 'e.g. Reverse Grip Bench Press'),
                  _pair(
                    _field('bodyPart', 'Body part', 'e.g. Chest'),
                    _field('category', 'Category', 'e.g. Strength'),
                  ),
                  _pair(
                    _field('target', 'Target muscle', 'e.g. Triceps'),
                    _field('equipment', 'Equipment', 'e.g. Barbell'),
                  ),
                  _pair(
                    _field('muscleGroup', 'Muscle group', 'e.g. Chest'),
                    _field('secondaryMuscles', 'Secondary muscles', 'Comma separated'),
                  ),
                  _field('instructions', 'Instructions', 'Enter each step on a new line…', lines: 3),
                  Row(
                    children: [
                      Expanded(child: _field('sets', 'Sets', '3', keyboard: TextInputType.number)),
                      const SizedBox(width: 10),
                      Expanded(child: _field('reps', 'Reps', '10-12')),
                      const SizedBox(width: 10),
                      Expanded(child: _field('rest', 'Rest', '60s')),
                    ],
                  ),
                  _field('description', 'Description', 'Brief summary…', lines: 2),
                  _field('videoUrl', 'Video link', 'Paste YouTube link or video URL…', keyboard: TextInputType.url),
                  const WorkoutFieldLabel('Demonstration GIF'),
                  WorkoutMediaUploadField(
                    url: _gifUrl,
                    api: widget.api,
                    picker: widget.mediaPicker,
                    onUploaded: (url) => setState(() => _gifUrl = url),
                  ),
                ],
              ),
            ),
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
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _saving ? null : () => Navigator.of(context).pop(),
                    style: workoutOutlinedStyle(minHeight: 52, foreground: WorkoutPalette.darkText),
                    child: const Text('Cancel', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    key: const ValueKey('custom_ex_save_button'),
                    onPressed: _saving ? null : _save,
                    style: workoutFilledStyle(minHeight: 52),
                    child: _saving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text('Save exercise', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}
