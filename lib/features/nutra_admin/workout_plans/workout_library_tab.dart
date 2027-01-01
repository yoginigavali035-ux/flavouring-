import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../nutra_member/workouts/exercise_media.dart';
import 'workout_custom_exercise_screen.dart';
import 'workout_exercise_fields.dart';
import 'workout_plan_models.dart';
import 'workout_plans_api.dart';
import 'workout_ui.dart';

String _cap(String s) => s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

/// Workout Library: the organization's exercises with search, body-part and
/// equipment filters, details, and Create Custom Exercise.
class WorkoutLibraryTab extends StatefulWidget {
  const WorkoutLibraryTab({super.key, required this.catalogue, this.mediaPicker});
  final WorkoutCatalogue catalogue;
  final ExerciseMediaPicker? mediaPicker;

  @override
  State<WorkoutLibraryTab> createState() => _WorkoutLibraryTabState();
}

class _WorkoutLibraryTabState extends State<WorkoutLibraryTab> {
  final TextEditingController _search = TextEditingController();
  String _query = '';
  String _bodyPart = '';
  String _equipment = '';

  WorkoutCatalogue get _cat => widget.catalogue;

  @override
  void initState() {
    super.initState();
    _cat.addListener(_changed);
    _cat.loadExercises();
  }

  @override
  void dispose() {
    _cat.removeListener(_changed);
    _search.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  List<String> _distinct(String key) {
    final set = <String>{};
    for (final ex in _cat.exercises) {
      final v = workoutText(ex[key]);
      if (v.isNotEmpty) set.add(v);
    }
    return set.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }

  List<Map<String, dynamic>> get _filtered {
    final q = _query.trim().toLowerCase();
    return _cat.exercises.where((ex) {
      if (q.isNotEmpty && !workoutText(ex['name']).toLowerCase().contains(q)) return false;
      if (_bodyPart.isNotEmpty && workoutText(ex['bodyPart']) != _bodyPart) return false;
      if (_equipment.isNotEmpty && workoutText(ex['equipment']) != _equipment) return false;
      return true;
    }).toList();
  }

  Future<void> _create() async {
    final created = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(
        builder: (_) => WorkoutCustomExerciseScreen(api: _cat.api, mediaPicker: widget.mediaPicker),
      ),
    );
    if (created == null || !mounted) return;
    _cat.addExercise(created);
    showWorkoutSnack(context, 'Custom exercise created and added to the library.');
  }

  @override
  Widget build(BuildContext context) {
    final results = _filtered;
    final hasFilter = _query.isNotEmpty || _bodyPart.isNotEmpty || _equipment.isNotEmpty;
    return RefreshIndicator(
      color: WorkoutPalette.forestGreen,
      onRefresh: () => _cat.loadExercises(force: true),
      child: CustomScrollView(
        key: const ValueKey('library_scroll'),
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      Text(
                        _cat.exercisesLoaded
                            ? (hasFilter
                                ? '${results.length} of ${_cat.exercises.length} exercises'
                                : '${_cat.exercises.length} exercises')
                            : 'Exercise library',
                        key: const ValueKey('library_count'),
                        style: const TextStyle(fontSize: 17, color: WorkoutPalette.darkText),
                      ),
                      FilledButton.icon(
                        key: const ValueKey('library_create_button'),
                        onPressed: _create,
                        style: workoutFilledStyle(minHeight: 46),
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Custom exercise', style: TextStyle(fontWeight: FontWeight.w700)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const ValueKey('library_search_field'),
                    controller: _search,
                    onChanged: (v) => setState(() => _query = v),
                    decoration: workoutInputDecoration(
                      hint: 'Search exercises',
                      prefixIcon: const Icon(Icons.search_rounded, color: WorkoutPalette.mutedText),
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear search',
                              icon: const Icon(Icons.close_rounded, size: 20),
                              onPressed: () {
                                _search.clear();
                                setState(() => _query = '');
                              },
                            ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: WorkoutSelectField(
                          key: const ValueKey('library_body_part_select'),
                          title: 'Body part',
                          value: _bodyPart,
                          options: [
                            const WorkoutSelectOption('', 'All body parts'),
                            for (final b in _distinct('bodyPart')) WorkoutSelectOption(b, _cap(b)),
                          ],
                          onChanged: (v) => setState(() => _bodyPart = v),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: WorkoutSelectField(
                          key: const ValueKey('library_equipment_select'),
                          title: 'Equipment',
                          value: _equipment,
                          options: [
                            const WorkoutSelectOption('', 'All equipment'),
                            for (final e in _distinct('equipment')) WorkoutSelectOption(e, _cap(e)),
                          ],
                          onChanged: (v) => setState(() => _equipment = v),
                        ),
                      ),
                    ],
                  ),
                  if (hasFilter)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: () {
                          _search.clear();
                          setState(() {
                            _query = '';
                            _bodyPart = '';
                            _equipment = '';
                          });
                        },
                        style: TextButton.styleFrom(foregroundColor: WorkoutPalette.forestGreen),
                        child: const Text('Clear filters', style: TextStyle(fontWeight: FontWeight.w700)),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (_cat.exercisesLoading && _cat.exercises.isEmpty)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: CircularProgressIndicator(color: WorkoutPalette.forestGreen)),
            )
          else if (_cat.exercisesError != null && _cat.exercises.isEmpty)
            SliverPadding(
              padding: const EdgeInsets.all(16),
              sliver: SliverToBoxAdapter(
                child: WorkoutStateCard(
                  icon: Icons.cloud_off_rounded,
                  title: "Couldn't load exercises",
                  message: _cat.exercisesError!,
                  actionLabel: 'Try again',
                  onAction: () => _cat.loadExercises(force: true),
                  isError: true,
                ),
              ),
            )
          else if (results.isEmpty)
            SliverPadding(
              padding: const EdgeInsets.all(16),
              sliver: SliverToBoxAdapter(
                child: WorkoutStateCard(
                  icon: Icons.search_off_rounded,
                  title: hasFilter ? 'No exercises match' : 'No exercises yet',
                  message: hasFilter
                      ? 'Try another search, body part or equipment.'
                      : 'Create a custom exercise to start your library.',
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              sliver: SliverList.separated(
                itemCount: results.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (_, i) => _LibraryExerciseTile(exercise: results[i]),
              ),
            ),
        ],
      ),
    );
  }
}

class _LibraryExerciseTile extends StatelessWidget {
  const _LibraryExerciseTile({required this.exercise});
  final Map<String, dynamic> exercise;

  @override
  Widget build(BuildContext context) {
    final ex = exercise;
    final sets = workoutText(ex['defaultSets']);
    final reps = workoutText(ex['defaultReps']);
    final meta = [workoutText(ex['bodyPart']), workoutText(ex['category'])]
        .where((s) => s.isNotEmpty)
        .map(_cap)
        .join(' • ');
    return Material(
      color: WorkoutPalette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: WorkoutPalette.sageBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('library_tile_${workoutText(ex['name'])}'),
        onTap: () => _showExerciseDetails(context, ex),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              WorkoutExerciseThumb(exercise: ex, size: 64),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _cap(workoutText(ex['name'])),
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: WorkoutPalette.darkText),
                    ),
                    if (meta.isNotEmpty)
                      Text(meta, style: const TextStyle(fontSize: 13.5, color: WorkoutPalette.forestGreen)),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 12,
                      runSpacing: 2,
                      children: [
                        _meta(Icons.adjust_rounded, 'Target', workoutText(ex['target'])),
                        _meta(Icons.fitness_center_rounded, 'Equipment', workoutText(ex['equipment'])),
                        if (sets.isNotEmpty && reps.isNotEmpty)
                          _meta(Icons.repeat_rounded, 'Sets × reps', '$sets×$reps'),
                      ],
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

  Widget _meta(IconData icon, String label, String value) => Semantics(
        label: '$label: ${value.isEmpty ? 'not set' : value}',
        excludeSemantics: true,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: WorkoutPalette.mutedText),
            const SizedBox(width: 4),
            Text(
              value.isEmpty ? '—' : _cap(value),
              style: const TextStyle(fontSize: 13, color: WorkoutPalette.mutedText),
            ),
          ],
        ),
      );
}

void _showExerciseDetails(BuildContext context, Map<String, dynamic> ex) {
  final video = workoutText(ex['videoUrl']);
  final secondary = ex['secondaryMuscles'] is List
      ? (ex['secondaryMuscles'] as List).map(workoutText).where((s) => s.isNotEmpty).toList()
      : const <String>[];
  final steps = ex['instructions'] is List
      ? (ex['instructions'] as List).map(workoutText).where((s) => s.isNotEmpty).toList()
      : workoutText(ex['instructions']).split('\n').where((s) => s.trim().isNotEmpty).toList();
  final description = workoutText(ex['description']);

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: WorkoutPalette.background,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      minChildSize: 0.5,
      builder: (_, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(color: WorkoutPalette.sageBorder, borderRadius: BorderRadius.circular(2)),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            _cap(workoutText(ex['name'])),
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: WorkoutPalette.darkText),
          ),
          const SizedBox(height: 12),
          AspectRatio(
            aspectRatio: 4 / 3,
            child: Container(
              decoration: BoxDecoration(
                color: WorkoutPalette.sageSoft,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: WorkoutPalette.sageBorder),
              ),
              clipBehavior: Clip.antiAlias,
              child: ExerciseMediaImage(
                url: resolveExerciseMediaUrl(ex),
                boxSize: 320,
                placeholder: const Center(
                  child: Icon(Icons.fitness_center_rounded, size: 48, color: WorkoutPalette.forestGreen),
                ),
              ),
            ),
          ),
          if (video.isNotEmpty) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () async {
                final uri = Uri.tryParse(video);
                if (uri != null) await launchUrl(uri, mode: LaunchMode.externalApplication);
              },
              style: workoutOutlinedStyle(),
              icon: const Icon(Icons.play_circle_outline_rounded),
              label: const Text('Watch video', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ],
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final entry in {
                'Body part': workoutText(ex['bodyPart']),
                'Category': workoutText(ex['category']),
                'Target muscle': workoutText(ex['target']),
                'Equipment': workoutText(ex['equipment']),
                'Muscle group': workoutText(ex['muscleGroup']),
                'Default sets': workoutText(ex['defaultSets']),
                'Default reps': workoutText(ex['defaultReps']),
                'Default rest': workoutText(ex['defaultRest']),
              }.entries)
                if (entry.value.isNotEmpty)
                  SizedBox(
                    width: 160,
                    child: WorkoutCard(
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(entry.key, style: const TextStyle(fontSize: 12.5, color: WorkoutPalette.mutedText)),
                          Text(
                            _cap(entry.value),
                            style: const TextStyle(fontWeight: FontWeight.w700, color: WorkoutPalette.darkText),
                          ),
                        ],
                      ),
                    ),
                  ),
            ],
          ),
          if (secondary.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text('Secondary muscles', style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [for (final m in secondary) WorkoutPill(_cap(m))]),
          ],
          if (steps.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text('Instructions', style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            for (var i = 0; i < steps.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text('${i + 1}. ${steps[i]}', style: const TextStyle(height: 1.35)),
              ),
          ],
          if (description.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text('Description', style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text(description, style: const TextStyle(height: 1.35)),
          ],
        ],
      ),
    ),
  );
}
