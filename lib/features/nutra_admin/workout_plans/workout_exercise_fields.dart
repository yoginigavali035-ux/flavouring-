import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import 'workout_plan_models.dart';
import 'workout_plans_api.dart';
import 'workout_ui.dart';

class PickedExerciseMedia {
  const PickedExerciseMedia({this.path = '', required this.name, required this.sizeBytes, this.bytes});
  final String path;
  final String name;
  final int sizeBytes;

  /// In-memory content (used instead of [path] when set).
  final List<int>? bytes;
}

typedef ExerciseMediaPicker = Future<PickedExerciseMedia?> Function();

Future<PickedExerciseMedia?> pickExerciseMediaFile() async {
  final files = await FilePicker.pickFiles(
    type: FileType.custom,
    allowedExtensions: kExerciseMediaExtensions,
  );
  if (files.isEmpty) return null;
  final f = files.single;
  final path = f.path;
  if (path == null || path.isEmpty) return null;
  return PickedExerciseMedia(path: path, name: f.name, sizeBytes: await f.xFile.length());
}

/// Per-set reps and weight (kg) rows with Add set / remove.
class WorkoutSetRowsEditor extends StatefulWidget {
  const WorkoutSetRowsEditor({super.key, required this.rows, required this.onChanged, this.keyPrefix = ''});
  final List<WorkoutSetRow> rows;
  final VoidCallback onChanged;
  final String keyPrefix;

  @override
  State<WorkoutSetRowsEditor> createState() => _WorkoutSetRowsEditorState();
}

class _WorkoutSetRowsEditorState extends State<WorkoutSetRowsEditor> {
  final Map<WorkoutSetRow, List<TextEditingController>> _ctrls = {};

  List<TextEditingController> _for(WorkoutSetRow row) => _ctrls.putIfAbsent(
        row,
        () => [
          TextEditingController(text: row.set),
          TextEditingController(text: row.reps),
          TextEditingController(text: row.weight),
        ],
      );

  @override
  void dispose() {
    for (final list in _ctrls.values) {
      for (final c in list) {
        c.dispose();
      }
    }
    super.dispose();
  }

  void _add() {
    final last = widget.rows.isNotEmpty ? widget.rows.last : null;
    setState(() => widget.rows.add(WorkoutSetRow(
          set: '${widget.rows.length + 1}',
          reps: last?.reps ?? '10-12',
          weight: last?.weight ?? '',
        )));
    widget.onChanged();
  }

  void _remove(WorkoutSetRow row) {
    if (widget.rows.length <= 1) return;
    setState(() {
      widget.rows.remove(row);
      final c = _ctrls.remove(row);
      if (c != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          for (final x in c) {
            x.dispose();
          }
        });
      }
    });
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.keyPrefix;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < widget.rows.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              SizedBox(
                width: 56,
                child: _cell(
                  label: i == 0 ? 'Set' : null,
                  key: ValueKey('${p}set_no_$i'),
                  ctrl: _for(widget.rows[i])[0],
                  keyboard: TextInputType.number,
                  onChanged: (v) => widget.rows[i].set = v,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _cell(
                  label: i == 0 ? 'Reps/set' : null,
                  key: ValueKey('${p}set_reps_$i'),
                  ctrl: _for(widget.rows[i])[1],
                  hint: '10-12',
                  onChanged: (v) => widget.rows[i].reps = v,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _cell(
                  label: i == 0 ? 'Weight (kg)' : null,
                  key: ValueKey('${p}set_weight_$i'),
                  ctrl: _for(widget.rows[i])[2],
                  hint: 'kg',
                  keyboard: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (v) => widget.rows[i].weight = v,
                ),
              ),
              SizedBox(
                width: 44,
                height: 48,
                child: widget.rows.length > 1
                    ? IconButton(
                        tooltip: 'Remove set ${i + 1}',
                        icon: const Icon(Icons.close_rounded, color: WorkoutPalette.mutedText),
                        onPressed: () => _remove(widget.rows[i]),
                      )
                    : null,
              ),
            ],
          ),
        ],
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: ValueKey('${p}add_set_button'),
            onPressed: _add,
            style: TextButton.styleFrom(foregroundColor: WorkoutPalette.forestGreen),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add set', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ),
      ],
    );
  }

  Widget _cell({
    String? label,
    required Key key,
    required TextEditingController ctrl,
    required ValueChanged<String> onChanged,
    String? hint,
    TextInputType? keyboard,
  }) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (label != null) WorkoutFieldLabel(label),
          TextField(
            key: key,
            controller: ctrl,
            keyboardType: keyboard,
            onChanged: (v) {
              onChanged(v);
              widget.onChanged();
            },
            decoration: workoutInputDecoration(hint: hint, dense: true),
          ),
        ],
      );
}

/// Rest, optional time, video URL and instructions for one exercise.
class WorkoutExerciseDetailFields extends StatefulWidget {
  const WorkoutExerciseDetailFields({super.key, required this.exercise, required this.onChanged, this.keyPrefix = ''});
  final WorkoutExercise exercise;
  final VoidCallback onChanged;
  final String keyPrefix;

  @override
  State<WorkoutExerciseDetailFields> createState() => _WorkoutExerciseDetailFieldsState();
}

class _WorkoutExerciseDetailFieldsState extends State<WorkoutExerciseDetailFields> {
  late final TextEditingController _rest = TextEditingController(text: widget.exercise.rest);
  late final TextEditingController _time = TextEditingController(text: widget.exercise.time);
  late final TextEditingController _video = TextEditingController(text: widget.exercise.video);
  late final TextEditingController _instructions =
      TextEditingController(text: widget.exercise.instructions);

  @override
  void dispose() {
    _rest.dispose();
    _time.dispose();
    _video.dispose();
    _instructions.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ex = widget.exercise;
    final p = widget.keyPrefix;
    void changed() => widget.onChanged();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const WorkoutFieldLabel('Rest'),
                  TextField(
                    key: ValueKey('${p}rest_field'),
                    controller: _rest,
                    onChanged: (v) {
                      ex.rest = v;
                      changed();
                    },
                    decoration: workoutInputDecoration(hint: '60s', dense: true),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const WorkoutFieldLabel('Time (optional)'),
                  TextField(
                    key: ValueKey('${p}time_field'),
                    controller: _time,
                    onChanged: (v) {
                      ex.time = v;
                      changed();
                    },
                    decoration: workoutInputDecoration(hint: 'e.g. 30s', dense: true),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        const WorkoutFieldLabel('Video URL'),
        TextField(
          key: ValueKey('${p}video_field'),
          controller: _video,
          keyboardType: TextInputType.url,
          onChanged: (v) {
            ex.video = v;
            changed();
          },
          decoration: workoutInputDecoration(
            hint: 'https://youtube.com/…',
            prefixIcon: const Icon(Icons.link_rounded, color: WorkoutPalette.mutedText),
            dense: true,
          ),
        ),
        const SizedBox(height: 12),
        const WorkoutFieldLabel('Instructions'),
        TextField(
          key: ValueKey('${p}instructions_field'),
          controller: _instructions,
          minLines: 2,
          maxLines: 6,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (v) {
            ex.instructions = v;
            changed();
          },
          decoration: workoutInputDecoration(hint: 'Add any specific cues or notes…'),
        ),
      ],
    );
  }
}

/// Upload field for a demonstration GIF / image (max 5 MB, like the web).
class WorkoutMediaUploadField extends StatefulWidget {
  const WorkoutMediaUploadField({
    super.key,
    required this.url,
    required this.onUploaded,
    this.picker,
    this.api = const WorkoutPlansApi(),
    this.label = 'Upload GIF',
  });
  final String url;
  final ValueChanged<String> onUploaded;
  final ExerciseMediaPicker? picker;
  final WorkoutPlansApi api;
  final String label;

  @override
  State<WorkoutMediaUploadField> createState() => _WorkoutMediaUploadFieldState();
}

class _WorkoutMediaUploadFieldState extends State<WorkoutMediaUploadField> {
  bool _uploading = false;
  String? _error;

  Future<void> _pick() async {
    if (_uploading) return;
    PickedExerciseMedia? file;
    try {
      file = await (widget.picker ?? pickExerciseMediaFile)();
    } catch (_) {
      setState(() => _error = 'Could not open the file picker.');
      return;
    }
    if (file == null || !mounted) return;
    final invalid = validateExerciseMedia(filename: file.name, sizeBytes: file.sizeBytes);
    if (invalid != null) {
      setState(() => _error = invalid);
      return;
    }
    setState(() {
      _uploading = true;
      _error = null;
    });
    try {
      final url = await widget.api.uploadMedia(path: file.path, bytes: file.bytes, filename: file.name);
      if (!mounted) return;
      widget.onUploaded(url);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = workoutErrorMessage(e, 'Upload failed. Please try again.'));
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  key: const ValueKey('media_upload_button'),
                  onPressed: _uploading ? null : _pick,
                  style: workoutOutlinedStyle(),
                  icon: _uploading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: WorkoutPalette.forestGreen),
                        )
                      : const Icon(Icons.upload_rounded),
                  label: Text(
                    _uploading ? 'Uploading…' : (widget.url.isEmpty ? widget.label : 'Change GIF'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              if (widget.url.isNotEmpty) ...[
                const SizedBox(width: 10),
                WorkoutExerciseThumb(exercise: {'gifUrl': widget.url}, size: 52),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Text(
            _error ?? 'GIF, PNG or JPG. Max size 5MB.',
            key: const ValueKey('media_upload_message'),
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: _error == null ? FontWeight.w500 : FontWeight.w700,
              color: _error == null ? WorkoutPalette.mutedText : WorkoutPalette.danger,
            ),
          ),
        ],
      );
}
