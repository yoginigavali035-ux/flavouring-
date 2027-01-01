import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';

import 'workout_plan_models.dart';
import 'workout_plans_api.dart';
import 'workout_ui.dart';

/// "View workout plan": full template details with exercises per day.
class WorkoutPlanViewScreen extends StatefulWidget {
  const WorkoutPlanViewScreen({
    super.key,
    required this.templateId,
    this.initial,
    this.api = const WorkoutPlansApi(),
  });

  final String templateId;
  final Map<String, dynamic>? initial;
  final WorkoutPlansApi api;

  @override
  State<WorkoutPlanViewScreen> createState() => _WorkoutPlanViewScreenState();
}

class _WorkoutPlanViewScreenState extends State<WorkoutPlanViewScreen> {
  WorkoutTemplateSummary? _template;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    if (widget.initial != null) _template = WorkoutTemplateSummary(widget.initial!);
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final full = await widget.api.fetchTemplate(widget.templateId);
      if (!mounted) return;
      setState(() => _template = WorkoutTemplateSummary(full));
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = workoutErrorMessage(e, 'Could not load this template.'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = _template;
    return Scaffold(
      backgroundColor: WorkoutPalette.background,
      appBar: workoutAppBar(title: 'View workout plan'),
      body: t == null
          ? Center(
              child: _loading
                  ? const CircularProgressIndicator(color: WorkoutPalette.forestGreen)
                  : Padding(
                      padding: const EdgeInsets.all(16),
                      child: WorkoutStateCard(
                        icon: Icons.cloud_off_rounded,
                        title: "Couldn't load this plan",
                        message: _error ?? 'Please try again.',
                        actionLabel: 'Try again',
                        onAction: _load,
                        isError: true,
                      ),
                    ),
            )
          : RefreshIndicator(
              color: WorkoutPalette.forestGreen,
              onRefresh: _load,
              child: _buildBody(t),
            ),
    );
  }

  Widget _buildBody(WorkoutTemplateSummary t) {
    final days = t.exercisesByDay();
    final subtitle = [t.goal, t.level].where((s) => s.isNotEmpty).join(' • ');
    return ListView(
      key: const ValueKey('workout_view_list'),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 32),
      children: [
        Text(
          t.name,
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            color: WorkoutPalette.darkText,
            height: 1.15,
          ),
        ),
        if (subtitle.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(subtitle, style: const TextStyle(fontSize: 15.5, color: WorkoutPalette.mutedText)),
        ],
        if (_loading) ...[
          const SizedBox(height: 10),
          const LinearProgressIndicator(color: WorkoutPalette.forestGreen, minHeight: 2),
        ],
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(_error!, style: const TextStyle(color: WorkoutPalette.danger)),
        ],
        const SizedBox(height: 16),
        _statGrid([
          WorkoutStatTile(
            icon: Icons.calendar_today_outlined,
            label: 'Duration',
            value: t.duration.isEmpty ? '—' : t.duration,
          ),
          WorkoutStatTile(
            icon: Icons.signal_cellular_alt_rounded,
            label: 'Level',
            value: t.level.isEmpty ? '—' : t.level,
          ),
          WorkoutStatTile(
            icon: Icons.event_outlined,
            label: 'Total days',
            value: t.totalDays == null ? '—' : '${t.totalDays}',
          ),
          WorkoutStatTile(
            icon: Icons.fitness_center_rounded,
            label: 'Exercises',
            value: '${t.exerciseCount}',
          ),
        ]),
        if (t.description.isNotEmpty) ...[
          const SizedBox(height: 14),
          WorkoutCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Description', style: _sectionTitle),
                const SizedBox(height: 6),
                Text(t.description, style: _bodyText),
              ],
            ),
          ),
        ],
        if (t.notes.isNotEmpty) ...[
          const SizedBox(height: 12),
          WorkoutCard(
            color: const Color(BrandHex.tint9),
            borderColor: const Color(BrandHex.tint8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Notes', style: _sectionTitle),
                const SizedBox(height: 6),
                Text(t.notes, style: _bodyText),
              ],
            ),
          ),
        ],
        const SizedBox(height: 18),
        if (days.isEmpty)
          const WorkoutStateCard(
            icon: Icons.event_busy_outlined,
            title: 'No training days',
            message: 'No active days are configured for this template.',
          )
        else
          for (final entry in days) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: WorkoutPalette.neutralPill,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                _dayLong(entry.key),
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: WorkoutPalette.darkText,
                ),
              ),
            ),
            const SizedBox(height: 10),
            if (entry.value.isEmpty)
              const Padding(
                padding: EdgeInsets.only(bottom: 16),
                child: Text('No exercises for this day.', style: TextStyle(color: WorkoutPalette.mutedText)),
              )
            else ...[
              for (final ex in entry.value) ...[
                _ViewExerciseCard(exercise: ex),
                const SizedBox(height: 10),
              ],
              const SizedBox(height: 8),
            ],
          ],
      ],
    );
  }

  Widget _statGrid(List<Widget> tiles) => LayoutBuilder(
        builder: (context, c) {
          final wide = c.maxWidth >= 640;
          if (wide) {
            return Row(
              children: [
                for (var i = 0; i < tiles.length; i++) ...[
                  if (i > 0) const SizedBox(width: 10),
                  Expanded(child: tiles[i]),
                ],
              ],
            );
          }
          return Column(
            children: [
              for (var i = 0; i < tiles.length; i += 2) ...[
                if (i > 0) const SizedBox(height: 10),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: tiles[i]),
                      const SizedBox(width: 10),
                      Expanded(child: i + 1 < tiles.length ? tiles[i + 1] : const SizedBox()),
                    ],
                  ),
                ),
              ],
            ],
          );
        },
      );

  static String _dayLong(String short) => const {
        'Mon': 'Monday', 'Tue': 'Tuesday', 'Wed': 'Wednesday', 'Thu': 'Thursday',
        'Fri': 'Friday', 'Sat': 'Saturday', 'Sun': 'Sunday',
      }[short] ??
      short;

  static const TextStyle _sectionTitle = TextStyle(
    fontSize: 17,
    fontWeight: FontWeight.w800,
    color: WorkoutPalette.darkText,
  );
  static const TextStyle _bodyText = TextStyle(
    fontSize: 15,
    height: 1.4,
    color: WorkoutPalette.darkText,
  );
}

class _ViewExerciseCard extends StatelessWidget {
  const _ViewExerciseCard({required this.exercise});
  final WorkoutExercise exercise;

  @override
  Widget build(BuildContext context) {
    final sets = exercise.sets;
    final uniform = sets.every((s) => s.reps == sets.first.reps && s.weight == sets.first.weight);
    final setsLabel = '${sets.length} ${sets.length == 1 ? 'set' : 'sets'}';
    return WorkoutCard(
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          WorkoutExerciseThumb(exercise: exercise.toJson(), size: 72),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  exercise.name.isEmpty ? 'Exercise' : exercise.name,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: WorkoutPalette.darkText,
                  ),
                ),
                const SizedBox(height: 4),
                if (uniform)
                  Text(
                    '$setsLabel • ${exercise.firstReps} reps'
                    '${sets.first.weight.isNotEmpty ? ' • ${sets.first.weight} kg' : ''}',
                    style: const TextStyle(fontSize: 14, color: WorkoutPalette.mutedText),
                  )
                else ...[
                  Text(setsLabel, style: const TextStyle(fontSize: 14, color: WorkoutPalette.mutedText)),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (var i = 0; i < sets.length; i++)
                        WorkoutPill(
                          'S${sets[i].set.isEmpty ? i + 1 : sets[i].set}: ${sets[i].reps} reps'
                          '${sets[i].weight.isNotEmpty ? ' • ${sets[i].weight} kg' : ''}',
                          background: WorkoutPalette.neutralPill,
                          foreground: WorkoutPalette.darkText,
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (exercise.rest.isNotEmpty) ...[
            const SizedBox(width: 8),
            Text(
              'Rest ${exercise.rest}',
              style: const TextStyle(fontSize: 13.5, color: WorkoutPalette.mutedText),
            ),
          ],
        ],
      ),
    );
  }
}
