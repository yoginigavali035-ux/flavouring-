import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';

import 'workout_exercise_fields.dart';
import 'workout_exercise_picker_screen.dart';
import 'workout_plan_models.dart';
import 'workout_plans_api.dart';
import 'workout_ui.dart';

/// Result of the editor: what happened when it closed.
enum WorkoutEditorResult { saved, draftSaved }

const Map<String, String> _dayLong = {
  'Mon': 'Monday', 'Tue': 'Tuesday', 'Wed': 'Wednesday', 'Thu': 'Thursday',
  'Fri': 'Friday', 'Sat': 'Saturday', 'Sun': 'Sunday',
};

/// One three-step form for creating and editing workout templates:
/// 1. Plan details, 2. Exercise builder, 3. Review and save.
class WorkoutPlanEditorScreen extends StatefulWidget {
  const WorkoutPlanEditorScreen({
    super.key,
    required this.catalogue,
    this.templateId,
    this.initialDraft,
    this.draftId,
    this.draftStore = const WorkoutDraftStore(),
    this.mediaPicker,
  });

  final WorkoutCatalogue catalogue;

  /// Edit this saved template (loaded in full by ID).
  final String? templateId;

  /// Resume this locally saved draft instead.
  final WorkoutTemplateDraft? initialDraft;
  final String? draftId;
  final WorkoutDraftStore draftStore;
  final ExerciseMediaPicker? mediaPicker;

  @override
  State<WorkoutPlanEditorScreen> createState() => _WorkoutPlanEditorScreenState();
}

class _WorkoutPlanEditorScreenState extends State<WorkoutPlanEditorScreen> {
  WorkoutTemplateDraft? _draft;
  String? _loadError;
  int _step = 1;
  String _routineKey = kMasterRoutineKey;
  bool _saving = false;
  bool _dirty = false;
  bool _showIssues = false;
  final Set<String> _expanded = <String>{};

  final _name = TextEditingController();
  final _customGoal = TextEditingController();
  final _notes = TextEditingController();
  final _description = TextEditingController();
  final _validity = TextEditingController();

  WorkoutCatalogue get _cat => widget.catalogue;
  bool get _isEdit => (_draft?.templateId ?? widget.templateId) != null;

  @override
  void initState() {
    super.initState();
    _cat.addListener(_onCatalogue);
    _cat.loadExercises();
    _load();
  }

  @override
  void dispose() {
    _cat.removeListener(_onCatalogue);
    for (final c in [_name, _customGoal, _notes, _description, _validity]) {
      c.dispose();
    }
    super.dispose();
  }

  void _onCatalogue() {
    final d = _draft;
    // A goal kept as custom because goals were unavailable becomes the
    // listed option once goals load (same text, so the saved value is kept).
    if (d != null && d.goal == kCustomGoalKey && _cat.goals.any((g) => g.name == d.customGoal.trim())) {
      d.goal = d.customGoal.trim();
      d.customGoal = '';
      _customGoal.text = '';
    }
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    setState(() => _loadError = null);
    await _cat.loadGoals();
    WorkoutTemplateDraft draft;
    if (widget.initialDraft != null) {
      draft = widget.initialDraft!;
    } else if (widget.templateId != null) {
      try {
        final full = await _cat.api.fetchTemplate(widget.templateId!);
        draft = WorkoutTemplateDraft.fromTemplate(full, _cat.goals);
        draft.templateId ??= widget.templateId;
      } catch (e) {
        if (!mounted) return;
        setState(() => _loadError = workoutErrorMessage(e, 'Could not load this template.'));
        return;
      }
    } else {
      draft = WorkoutTemplateDraft();
    }
    if (!mounted) return;
    _name.text = draft.name;
    _customGoal.text = draft.customGoal;
    _notes.text = draft.notes;
    _description.text = draft.description;
    _validity.text = draft.validityDays;
    setState(() {
      _draft = draft;
      _routineKey = draft.sameRoutine
          ? kMasterRoutineKey
          : (draft.activeDays.isNotEmpty ? draft.activeDays.first : kMasterRoutineKey);
    });
    _onCatalogue();
  }

  void _changed(VoidCallback fn) => setState(() {
        fn();
        _dirty = true;
      });

  // ── navigation ─────────────────────────────────────────────

  void _goToStep(int step) {
    final d = _draft!;
    if (step > 1) {
      final issues = d.validate();
      if (issues.isNotEmpty) {
        setState(() {
          _showIssues = true;
          _step = 1;
        });
        showWorkoutSnack(context, issues.first.message, error: true);
        return;
      }
    }
    setState(() {
      _step = step;
      if (step == 2) {
        if (d.sameRoutine) {
          _routineKey = kMasterRoutineKey;
        } else if (!d.activeDays.contains(_routineKey)) {
          _routineKey = d.activeDays.first;
        }
      }
    });
  }

  Future<bool> _confirmLeave() async {
    if (!_dirty || _saving) return true;
    return confirmWorkoutAction(
      context,
      title: 'Leave without saving?',
      message: 'Your changes will be lost unless you save the template or a draft.',
      confirmLabel: 'Leave',
    );
  }

  Future<void> _back() async {
    if (_step > 1 && _draft != null) {
      setState(() => _step -= 1);
      return;
    }
    if (await _confirmLeave() && mounted) Navigator.of(context).pop();
  }

  // ── save ───────────────────────────────────────────────────

  Future<void> _saveDraft() async {
    final d = _draft;
    if (d == null || _saving) return;
    setState(() => _saving = true);
    try {
      await widget.draftStore.save(d, draftId: widget.draftId);
      if (!mounted) return;
      Navigator.of(context).pop(WorkoutEditorResult.draftSaved);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      showWorkoutSnack(context, 'Could not save the draft on this device.', error: true);
    }
  }

  Future<void> _save() async {
    final d = _draft;
    if (d == null || _saving) return;
    final issues = d.validate();
    if (issues.isNotEmpty) {
      setState(() {
        _showIssues = true;
        _step = 1;
      });
      showWorkoutSnack(context, issues.first.message, error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      final payload = d.toPayload();
      if (d.templateId != null) {
        await _cat.api.updateTemplate(d.templateId!, payload);
      } else {
        final created = await _cat.api.createTemplate(payload);
        final id = workoutId(created);
        if (id.isNotEmpty) d.templateId = id;
      }
      if (widget.draftId != null) await widget.draftStore.remove(widget.draftId!);
      if (!mounted) return;
      Navigator.of(context).pop(WorkoutEditorResult.saved);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showWorkoutSnack(
        context,
        workoutErrorMessage(e, d.templateId != null ? 'Failed to update template' : 'Failed to save template'),
        error: true,
      );
    }
  }

  // ── build ──────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final d = _draft;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        backgroundColor: WorkoutPalette.background,
        appBar: workoutAppBar(
          title: _isEdit ? 'Edit template' : 'Create template',
          leading: IconButton(
            tooltip: 'Back',
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: _back,
          ),
        ),
        body: d == null
            ? Center(
                child: _loadError == null
                    ? const CircularProgressIndicator(color: WorkoutPalette.forestGreen)
                    : Padding(
                        padding: const EdgeInsets.all(16),
                        child: WorkoutStateCard(
                          icon: Icons.cloud_off_rounded,
                          title: "Couldn't load this template",
                          message: _loadError!,
                          actionLabel: 'Try again',
                          onAction: _load,
                          isError: true,
                        ),
                      ),
              )
            : Column(
                children: [
                  _stepper(),
                  Expanded(
                    child: switch (_step) {
                      1 => _step1(d),
                      2 => _step2(d),
                      _ => _step3(d),
                    },
                  ),
                  _footer(d),
                ],
              ),
      ),
    );
  }

  Widget _stepper() => Padding(
        padding: const EdgeInsets.fromLTRB(40, 14, 40, 4),
        child: Column(
          children: [
            Row(
              children: [
                for (var i = 1; i <= 3; i++) ...[
                  if (i > 1)
                    Expanded(
                      child: Container(
                        height: 2,
                        color: _step >= i ? WorkoutPalette.forestGreen : WorkoutPalette.sageBorder,
                      ),
                    ),
                  Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _step >= i ? WorkoutPalette.forestGreen : WorkoutPalette.surface,
                      border: Border.all(
                        color: _step >= i ? WorkoutPalette.forestGreen : WorkoutPalette.sageBorder,
                        width: 2,
                      ),
                    ),
                    child: _step > i ? const Icon(Icons.check_rounded, size: 15, color: Colors.white) : null,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Step $_step of 3',
              key: const ValueKey('editor_step_label'),
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: WorkoutPalette.darkText),
            ),
          ],
        ),
      );

  Widget _heading(String title, String subtitle) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w800, color: WorkoutPalette.darkText)),
          const SizedBox(height: 2),
          Text(subtitle, style: const TextStyle(fontSize: 14.5, color: WorkoutPalette.mutedText)),
          const SizedBox(height: 14),
        ],
      );

  // ── step 1: plan details ──────────────────────────────────

  Widget _step1(WorkoutTemplateDraft d) {
    final issues = _showIssues ? d.validate() : const <WorkoutFormIssue>[];
    String? issue(String text) =>
        issues.any((i) => i.message.contains(text)) ? issues.firstWhere((i) => i.message.contains(text)).message : null;

    final goalOptions = <WorkoutSelectOption>[
      for (final g in _cat.goals) WorkoutSelectOption(g.name, g.name),
      if (d.goal.isNotEmpty && d.goal != kCustomGoalKey && !_cat.goals.any((g) => g.name == d.goal))
        WorkoutSelectOption(d.goal, d.goal),
      const WorkoutSelectOption(kCustomGoalKey, 'Other / Custom'),
    ];
    final levelOptions = <WorkoutSelectOption>[
      for (final l in kWorkoutLevels) WorkoutSelectOption(l, l),
      if (!kWorkoutLevels.contains(d.level)) WorkoutSelectOption(d.level, d.level),
    ];

    final goalField = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const WorkoutFieldLabel('Goal type'),
        WorkoutSelectField(
          key: const ValueKey('editor_goal_select'),
          title: 'Goal type',
          value: d.goal,
          placeholder: 'Select goal',
          options: goalOptions,
          errorText: issue('goal'),
          onChanged: (v) => _changed(() => d.goal = v),
        ),
      ],
    );
    final levelField = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const WorkoutFieldLabel('Experience level'),
        WorkoutSelectField(
          key: const ValueKey('editor_level_select'),
          title: 'Experience level',
          value: d.level,
          options: levelOptions,
          onChanged: (v) => _changed(() => d.level = v),
        ),
      ],
    );

    return ListView(
      key: const ValueKey('editor_step1'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        _heading('Plan details', 'Set the basic details for your training plan.'),
        WorkoutCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const WorkoutFieldLabel('Template name'),
              TextField(
                key: const ValueKey('editor_name_field'),
                controller: _name,
                textCapitalization: TextCapitalization.words,
                onChanged: (v) => _changed(() => d.name = v),
                decoration: workoutInputDecoration(
                  hint: 'e.g. Chest Training Plan',
                  errorText: issue('template name'),
                ),
              ),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (context, c) => c.maxWidth < 340
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [goalField, const SizedBox(height: 14), levelField],
                      )
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: goalField),
                          const SizedBox(width: 12),
                          Expanded(child: levelField),
                        ],
                      ),
              ),
              if (_cat.goalsError != null) ...[
                const SizedBox(height: 6),
                Text(
                  "Couldn't load your clinic's goals. Choose Other / Custom or retry.",
                  style: const TextStyle(fontSize: 13, color: WorkoutPalette.danger),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => _cat.loadGoals(force: true),
                    child: const Text('Retry goals'),
                  ),
                ),
              ],
              if (d.goal == kCustomGoalKey) ...[
                const SizedBox(height: 10),
                TextField(
                  key: const ValueKey('editor_custom_goal_field'),
                  controller: _customGoal,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (v) => _changed(() => d.customGoal = v),
                  decoration: workoutInputDecoration(hint: 'Enter custom goal'),
                ),
              ],
              const SizedBox(height: 14),
              const WorkoutFieldLabel('Short note'),
              TextField(
                key: const ValueKey('editor_note_field'),
                controller: _notes,
                onChanged: (v) => _changed(() => d.notes = v),
                decoration: workoutInputDecoration(hint: 'Quick summary or tip…'),
              ),
              const SizedBox(height: 14),
              const WorkoutFieldLabel('Plan description'),
              TextField(
                key: const ValueKey('editor_description_field'),
                controller: _description,
                minLines: 2,
                maxLines: 6,
                textCapitalization: TextCapitalization.sentences,
                onChanged: (v) => _changed(() => d.description = v),
                decoration: workoutInputDecoration(hint: 'Detailed overview…'),
              ),
              const SizedBox(height: 14),
              const WorkoutFieldLabel('Validity (days)'),
              TextField(
                key: const ValueKey('editor_validity_field'),
                controller: _validity,
                keyboardType: TextInputType.number,
                onChanged: (v) => _changed(() => d.validityDays = v),
                decoration: workoutInputDecoration(hint: '30', errorText: issue('Validity')),
              ),
              const SizedBox(height: 4),
              const Text(
                'How many days this plan stays active on a patient profile.',
                style: TextStyle(fontSize: 12.5, color: WorkoutPalette.mutedText),
              ),
              const SizedBox(height: 16),
              WorkoutCard(
                color: const Color(BrandHex.tintPale),
                borderColor: const Color(BrandHex.tint2),
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Active training days',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: WorkoutPalette.forestGreen),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final day in kWorkoutDays) _dayChip(d, day),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '${d.activeDays.length} active ${d.activeDays.length == 1 ? 'day' : 'days'} per week',
                      key: const ValueKey('editor_active_day_count'),
                      style: const TextStyle(fontSize: 14, color: WorkoutPalette.mutedText),
                    ),
                    if (issue('training day') != null) ...[
                      const SizedBox(height: 4),
                      Text(issue('training day')!, style: const TextStyle(color: WorkoutPalette.danger, fontSize: 13)),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 8),
              // Own Material so the tile's ink is not hidden by the card.
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile(
                key: const ValueKey('same_routine_switch'),
                contentPadding: EdgeInsets.zero,
                value: d.sameRoutine,
                activeThumbColor: Colors.white,
                activeTrackColor: WorkoutPalette.forestGreen,
                title: const Text(
                  'Same routine for all days',
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600, color: WorkoutPalette.darkText),
                ),
                subtitle: const Text('Apply the same exercises to every selected day'),
                onChanged: (v) => _changed(() => d.setSameRoutine(v)),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _dayChip(WorkoutTemplateDraft d, String day) {
    final on = d.activeDays.contains(day);
    return Semantics(
      selected: on,
      button: true,
      label: '${_dayLong[day]}, ${on ? 'selected' : 'not selected'}',
      excludeSemantics: true,
      child: Material(
        color: on ? WorkoutPalette.forestGreen : WorkoutPalette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: on ? WorkoutPalette.forestGreen : WorkoutPalette.sageBorder),
        ),
        child: InkWell(
          key: ValueKey('day_chip_$day'),
          borderRadius: BorderRadius.circular(12),
          onTap: () => _changed(() => d.toggleDay(day)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 44),
            // Size to the label (a Center here would stretch to the row width).
            child: Align(
              widthFactor: 1,
              heightFactor: 1,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Text(
                  day,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: on ? Colors.white : WorkoutPalette.darkText,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ── step 2: exercise builder ──────────────────────────────

  Future<void> _addExercise(WorkoutTemplateDraft d) async {
    final label = _routineKey == kMasterRoutineKey ? 'master routine' : (_dayLong[_routineKey] ?? _routineKey);
    final ex = await Navigator.of(context).push<WorkoutExercise>(
      MaterialPageRoute(
        builder: (_) => WorkoutExercisePickerScreen(
          catalogue: _cat,
          targetLabel: label,
          mediaPicker: widget.mediaPicker,
        ),
      ),
    );
    if (ex == null || !mounted) return;
    _changed(() => d.routine(_routineKey).add(ex));
  }

  Future<void> _clearRoutine(WorkoutTemplateDraft d) async {
    final list = d.routine(_routineKey);
    if (list.isEmpty) return;
    final label = _routineKey == kMasterRoutineKey ? 'the master routine' : (_dayLong[_routineKey] ?? _routineKey);
    final ok = await confirmWorkoutAction(
      context,
      title: 'Remove all exercises?',
      message: 'This removes every exercise from $label.',
      confirmLabel: 'Remove',
    );
    if (ok && mounted) _changed(() => list.clear());
  }

  Widget _step2(WorkoutTemplateDraft d) {
    final list = d.routine(_routineKey);
    final title = d.sameRoutine ? 'Master routine · All active days' : '${_dayLong[_routineKey] ?? _routineKey} routine';
    return ListView(
      key: const ValueKey('editor_step2'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        _heading(
          'Exercise builder',
          d.sameRoutine
              ? 'Build the master routine for all active training days.'
              : 'Build a separate routine for each training day.',
        ),
        if (!d.sameRoutine) ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final day in d.activeDays)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      key: ValueKey('builder_day_$day'),
                      label: Text('$day · ${d.routine(day).length}'),
                      selected: _routineKey == day,
                      showCheckmark: false,
                      selectedColor: WorkoutPalette.forestGreen,
                      backgroundColor: WorkoutPalette.surface,
                      side: BorderSide(
                        color: _routineKey == day ? WorkoutPalette.forestGreen : WorkoutPalette.sageBorder,
                      ),
                      labelStyle: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: _routineKey == day ? Colors.white : WorkoutPalette.darkText,
                      ),
                      onSelected: (_) => setState(() => _routineKey = day),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        WorkoutCard(
          color: const Color(BrandHex.tint9),
          borderColor: const Color(BrandHex.tint8),
          padding: const EdgeInsets.fromLTRB(14, 6, 4, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  key: const ValueKey('builder_routine_title'),
                  style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: WorkoutPalette.forestGreen),
                ),
              ),
              IconButton(
                key: const ValueKey('builder_clear_routine'),
                tooltip: 'Remove all exercises from this routine',
                onPressed: list.isEmpty ? null : () => _clearRoutine(d),
                icon: const Icon(Icons.delete_outline_rounded, color: WorkoutPalette.forestGreen),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (list.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 18),
            child: Text(
              'No exercises yet. Tap "Add exercise" to build this routine.',
              textAlign: TextAlign.center,
              style: TextStyle(color: WorkoutPalette.mutedText, fontSize: 14.5),
            ),
          )
        else
          ReorderableListView(
            key: ValueKey('builder_list_$_routineKey'),
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            onReorderItem: (from, to) => _changed(() => list.insert(to, list.removeAt(from))),
            children: [
              for (var i = 0; i < list.length; i++)
                Padding(
                  key: ValueKey('builder_ex_${list[i].id}'),
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _BuilderExerciseCard(
                    exercise: list[i],
                    index: i,
                    expanded: _expanded.contains(list[i].id),
                    onToggle: () => setState(() {
                      final id = list[i].id;
                      _expanded.contains(id) ? _expanded.remove(id) : _expanded.add(id);
                    }),
                    onChanged: () => _changed(() {}),
                    onDelete: () => _changed(() => list.removeAt(i)),
                  ),
                ),
            ],
          ),
        const SizedBox(height: 6),
        OutlinedButton.icon(
          key: const ValueKey('builder_add_exercise_button'),
          onPressed: () => _addExercise(d),
          style: workoutOutlinedStyle(minHeight: 52).copyWith(
            side: const WidgetStatePropertyAll(BorderSide(color: WorkoutPalette.forestGreen, width: 1.4)),
          ),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Add exercise', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }

  // ── step 3: review ────────────────────────────────────────

  Widget _step3(WorkoutTemplateDraft d) {
    final total = countRoutineExercises(d.payloadRoutines());
    return ListView(
      key: const ValueKey('editor_step3'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        _heading('Review template', 'Confirm the details and save your template.'),
        WorkoutCard(
          padding: const EdgeInsets.fromLTRB(16, 22, 16, 18),
          child: Column(
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(color: WorkoutPalette.sageSoft, borderRadius: BorderRadius.circular(18)),
                child: const Icon(Icons.check_circle_outline_rounded, size: 40, color: WorkoutPalette.forestGreen),
              ),
              const SizedBox(height: 14),
              const Text('Template ready',
                  style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800, color: WorkoutPalette.darkText)),
              const SizedBox(height: 4),
              Text(
                d.name.trim().isEmpty ? 'Untitled plan' : d.name.trim(),
                key: const ValueKey('review_name'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 17, color: WorkoutPalette.darkText),
              ),
              const SizedBox(height: 10),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (d.goalValue.isNotEmpty) WorkoutPill(d.goalValue),
                  WorkoutPill(d.level, background: WorkoutPalette.neutralPill, foreground: WorkoutPalette.darkText),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(child: _reviewStat('Duration', d.duration)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _reviewStat(
                      'Structure',
                      '${d.activeDays.length} ${d.activeDays.length == 1 ? 'day' : 'days'}',
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: _reviewStat('Exercises', '$total', key: const ValueKey('review_exercise_total'))),
                ],
              ),
              const Divider(height: 28, color: WorkoutPalette.sageBorder),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text('Active training days',
                    style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600, color: WorkoutPalette.darkText)),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final day in d.activeDays)
                      WorkoutPill(day, background: WorkoutPalette.forestGreen, foreground: Colors.white),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        const Text(
          'Drafts are saved on this device and can be resumed from Workout Plans.',
          style: TextStyle(fontSize: 12.5, color: WorkoutPalette.mutedText),
        ),
      ],
    );
  }

  Widget _reviewStat(String label, String value, {Key? key}) => Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
        decoration: BoxDecoration(color: WorkoutPalette.neutralPill, borderRadius: BorderRadius.circular(12)),
        child: Column(
          children: [
            Text(label.toUpperCase(),
                style: const TextStyle(fontSize: 11.5, letterSpacing: 0.8, color: WorkoutPalette.mutedText)),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value,
                  key: key,
                  style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: WorkoutPalette.darkText)),
            ),
          ],
        ),
      );

  // ── footer ────────────────────────────────────────────────

  Widget _footer(WorkoutTemplateDraft d) {
    final Widget content;
    if (_step == 1) {
      content = FilledButton(
        key: const ValueKey('editor_next_button'),
        onPressed: () => _goToStep(2),
        style: workoutFilledStyle(minHeight: 52),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(child: Text('Next: Exercise builder', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
            SizedBox(width: 8),
            Icon(Icons.arrow_forward_rounded),
          ],
        ),
      );
    } else if (_step == 2) {
      content = Row(
        children: [
          Expanded(
            flex: 2,
            child: OutlinedButton(
              key: const ValueKey('builder_back_button'),
              onPressed: () => setState(() => _step = 1),
              style: workoutOutlinedStyle(minHeight: 52, foreground: WorkoutPalette.darkText),
              child: const Text('Back', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: FilledButton(
              key: const ValueKey('builder_next_button'),
              onPressed: () => _goToStep(3),
              style: workoutFilledStyle(minHeight: 52),
              child: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  children: [
                    Text('Next: Review', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    SizedBox(width: 8),
                    Icon(Icons.arrow_forward_rounded),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    } else {
      content = Row(
        children: [
          Expanded(
            child: OutlinedButton(
              key: const ValueKey('review_save_draft_button'),
              onPressed: _saving ? null : _saveDraft,
              style: workoutOutlinedStyle(minHeight: 52, foreground: WorkoutPalette.darkText),
              child: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('Save as draft', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton(
              key: const ValueKey('review_save_button'),
              onPressed: _saving ? null : _save,
              style: workoutFilledStyle(minHeight: 52),
              child: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        d.templateId != null ? 'Save changes' : 'Save template',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                    ),
            ),
          ),
        ],
      );
    }
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        decoration: const BoxDecoration(
          color: WorkoutPalette.surface,
          border: Border(top: BorderSide(color: WorkoutPalette.sageBorder)),
        ),
        child: content,
      ),
    );
  }
}

class _BuilderExerciseCard extends StatelessWidget {
  const _BuilderExerciseCard({
    required this.exercise,
    required this.index,
    required this.expanded,
    required this.onToggle,
    required this.onChanged,
    required this.onDelete,
  });

  final WorkoutExercise exercise;
  final int index;
  final bool expanded;
  final VoidCallback onToggle;
  final VoidCallback onChanged;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final ex = exercise;
    final summary = [
      '${ex.sets.length} ${ex.sets.length == 1 ? 'set' : 'sets'}',
      '${ex.firstReps} reps',
      if (ex.rest.trim().isNotEmpty) 'Rest ${ex.rest.trim()}',
    ].join(' • ');
    return WorkoutCard(
      padding: const EdgeInsets.fromLTRB(4, 6, 6, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ReorderableDragStartListener(
                index: index,
                child: const Padding(
                  padding: EdgeInsets.all(8),
                  child: Icon(Icons.drag_indicator_rounded, color: WorkoutPalette.mutedText),
                ),
              ),
              WorkoutExerciseThumb(exercise: ex.toJson(), size: 44),
              const SizedBox(width: 10),
              Expanded(
                child: InkWell(
                  onTap: onToggle,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ex.name,
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: WorkoutPalette.darkText),
                        ),
                        Text(summary, style: const TextStyle(fontSize: 13, color: WorkoutPalette.mutedText)),
                      ],
                    ),
                  ),
                ),
              ),
              IconButton(
                key: ValueKey('builder_toggle_${ex.id}'),
                tooltip: expanded ? 'Collapse' : 'Edit sets and details',
                onPressed: onToggle,
                icon: Icon(expanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded),
              ),
              IconButton(
                key: ValueKey('builder_delete_${ex.id}'),
                tooltip: 'Remove ${ex.name}',
                onPressed: onDelete,
                icon: const Icon(Icons.delete_outline_rounded, color: WorkoutPalette.mutedText),
              ),
            ],
          ),
          if (expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 4, 4, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Divider(color: WorkoutPalette.sageBorder),
                  WorkoutSetRowsEditor(
                    key: ValueKey('rows_${ex.id}'),
                    rows: ex.sets,
                    onChanged: onChanged,
                    keyPrefix: 'b${index}_',
                  ),
                  WorkoutExerciseDetailFields(
                    key: ValueKey('details_${ex.id}'),
                    exercise: ex,
                    onChanged: onChanged,
                    keyPrefix: 'b${index}_',
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
