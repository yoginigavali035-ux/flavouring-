import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/providers/auth_provider.dart';
import 'admin_navigation.dart';
import 'workout_plans/workout_exercise_fields.dart';
import 'workout_plans/workout_library_tab.dart';
import 'workout_plans/workout_plan_assign_screen.dart';
import 'workout_plans/workout_plan_editor_screen.dart';
import 'workout_plans/workout_plan_models.dart';
import 'workout_plans/workout_plan_view_screen.dart';
import 'workout_plans/workout_plans_api.dart';
import 'workout_plans/workout_ui.dart';

/// Admin → Workout Plans: workout templates and the workout library.
class AdminWorkoutPlanScreen extends StatefulWidget {
  const AdminWorkoutPlanScreen({
    super.key,
    this.initialTab = 0,
    this.draftStore = const WorkoutDraftStore(),
    this.mediaPicker,
  });

  /// 0 = Workout Plans, 1 = Workout Library.
  final int initialTab;
  final WorkoutDraftStore draftStore;
  final ExerciseMediaPicker? mediaPicker;

  @override
  State<AdminWorkoutPlanScreen> createState() => _AdminWorkoutPlanScreenState();
}

class _AdminWorkoutPlanScreenState extends State<AdminWorkoutPlanScreen> {
  final WorkoutCatalogue _catalogue = WorkoutCatalogue();
  late int _tab = widget.initialTab.clamp(0, 1);

  @override
  void initState() {
    super.initState();
    _catalogue.loadGoals();
  }

  @override
  void dispose() {
    _catalogue.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    return Scaffold(
      backgroundColor: WorkoutPalette.background,
      drawer: const NutraAdminDrawer(currentRoute: 'Workout Plans'),
      appBar: workoutAppBar(
        title: 'Workout Templates',
        leading: Builder(
          builder: (ctx) => IconButton(
            tooltip: 'Menu',
            icon: const Icon(Icons.menu, color: Colors.white),
            onPressed: () => Scaffold.of(ctx).openDrawer(),
          ),
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: _tabSwitch(),
          ),
          Expanded(
            child: IndexedStack(
              index: _tab,
              children: [
                _PlansTab(
                  catalogue: _catalogue,
                  draftStore: widget.draftStore,
                  mediaPicker: widget.mediaPicker,
                ),
                _tab == 1 || _catalogue.exercisesLoaded
                    ? WorkoutLibraryTab(catalogue: _catalogue, mediaPicker: widget.mediaPicker)
                    : const SizedBox.shrink(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _tabSwitch() => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: WorkoutPalette.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: WorkoutPalette.sageBorder),
        ),
        child: Row(
          children: [
            _tabButton(0, Icons.fitness_center_rounded, 'Workout Plans'),
            _tabButton(1, Icons.menu_book_outlined, 'Workout Library'),
          ],
        ),
      );

  Widget _tabButton(int index, IconData icon, String label) {
    final on = _tab == index;
    return Expanded(
      child: Semantics(
        selected: on,
        button: true,
        child: Material(
          color: on ? WorkoutPalette.forestGreen : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            key: ValueKey('workout_tab_$index'),
            borderRadius: BorderRadius.circular(10),
            onTap: () => setState(() => _tab = index),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 46),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, size: 20, color: on ? Colors.white : WorkoutPalette.darkText),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: on ? Colors.white : WorkoutPalette.darkText,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Workout Plans tab ───────────────────────────────────────────────────────

class _PlansTab extends StatefulWidget {
  const _PlansTab({required this.catalogue, required this.draftStore, this.mediaPicker});
  final WorkoutCatalogue catalogue;
  final WorkoutDraftStore draftStore;
  final ExerciseMediaPicker? mediaPicker;

  @override
  State<_PlansTab> createState() => _PlansTabState();
}

class _PlansTabState extends State<_PlansTab> {
  static const int _pageSize = 20;

  final TextEditingController _searchCtrl = TextEditingController();
  final ScrollController _scroll = ScrollController();
  Timer? _debounce;

  List<WorkoutTemplateSummary> _items = const [];
  List<WorkoutDraftEntry> _drafts = const [];
  int _page = 1;
  int _totalPages = 1;
  int _total = 0;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  String _search = '';
  String _level = '';
  bool _grid = true;
  int _requestSeq = 0;

  WorkoutPlansApi get _api => widget.catalogue.api;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _reload();
    _loadDrafts();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scroll.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 400) _loadMore();
  }

  Future<void> _loadDrafts() async {
    final drafts = await widget.draftStore.load();
    if (mounted) setState(() => _drafts = drafts);
  }

  Future<void> _reload() async {
    final seq = ++_requestSeq;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await _api.fetchTemplates(page: 1, limit: _pageSize, search: _search, level: _level);
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _items = page.items.map(WorkoutTemplateSummary.new).toList();
        _page = page.page;
        _totalPages = page.totalPages;
        _total = page.total;
      });
    } catch (e) {
      if (!mounted || seq != _requestSeq) return;
      setState(() => _error = workoutErrorMessage(e, 'Failed to load workout templates. Please try again.'));
    } finally {
      if (mounted && seq == _requestSeq) setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || _page >= _totalPages) return;
    final seq = _requestSeq;
    setState(() => _loadingMore = true);
    try {
      final page = await _api.fetchTemplates(page: _page + 1, limit: _pageSize, search: _search, level: _level);
      if (!mounted || seq != _requestSeq) return;
      final ids = _items.map((t) => t.id).toSet();
      setState(() {
        _items = [..._items, ...page.items.map(WorkoutTemplateSummary.new).where((t) => !ids.contains(t.id))];
        _page = page.page;
        _totalPages = page.totalPages;
        _total = page.total;
      });
    } catch (e) {
      if (mounted) showWorkoutSnack(context, workoutErrorMessage(e, 'Could not load more templates.'), error: true);
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _onSearch(String value) {
    setState(() => _search = value);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _reload);
  }

  // ── actions ────────────────────────────────────────────────

  /// A snackbar from the list would otherwise sit over the next screen's
  /// footer buttons.
  void _clearSnack() => ScaffoldMessenger.of(context).hideCurrentSnackBar();

  Future<void> _openEditor({String? templateId, WorkoutDraftEntry? draft}) async {
    _clearSnack();
    final result = await Navigator.of(context).push<WorkoutEditorResult>(
      MaterialPageRoute(
        builder: (_) => WorkoutPlanEditorScreen(
          catalogue: widget.catalogue,
          templateId: draft == null ? templateId : null,
          initialDraft: draft?.draft,
          draftId: draft?.draftId,
          draftStore: widget.draftStore,
          mediaPicker: widget.mediaPicker,
        ),
      ),
    );
    if (!mounted) return;
    if (result == WorkoutEditorResult.saved) {
      showWorkoutSnack(context, templateId != null || draft?.draft.templateId != null
          ? 'Template updated successfully'
          : 'Template saved successfully');
      await _reload();
    } else if (result == WorkoutEditorResult.draftSaved) {
      showWorkoutSnack(context, 'Draft saved on this device');
    }
    await _loadDrafts();
  }

  Future<void> _view(WorkoutTemplateSummary t) {
    _clearSnack();
    return Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => WorkoutPlanViewScreen(templateId: t.id, initial: t.raw, api: _api)),
    );
  }

  Future<void> _assign(WorkoutTemplateSummary t) async {
    _clearSnack();
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => WorkoutPlanAssignScreen(
          templateId: t.id,
          templateName: t.name,
          assignedIds: t.assignedTo,
          api: _api,
        ),
      ),
    );
    if (ok == true && mounted) {
      showWorkoutSnack(context, 'Template assigned successfully!');
      await _reload();
    }
  }

  Future<void> _delete(WorkoutTemplateSummary t) async {
    final ok = await confirmWorkoutAction(
      context,
      title: 'Delete template?',
      message: '"${t.name}" will be removed from the library.',
      confirmLabel: 'Delete',
    );
    if (!ok || !mounted) return;
    try {
      await _api.deleteTemplate(t.id);
      if (!mounted) return;
      showWorkoutSnack(context, 'Template deleted successfully!');
      await _reload();
    } catch (e) {
      if (mounted) showWorkoutSnack(context, workoutErrorMessage(e, 'Failed to delete template. Please try again.'), error: true);
    }
  }

  Future<void> _discardDraft(WorkoutDraftEntry d) async {
    final ok = await confirmWorkoutAction(
      context,
      title: 'Discard draft?',
      message: 'This draft is stored only on this device and will be deleted.',
      confirmLabel: 'Discard',
    );
    if (!ok) return;
    await widget.draftStore.remove(d.draftId);
    await _loadDrafts();
  }

  // ── build ──────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: WorkoutPalette.forestGreen,
      onRefresh: () async {
        await Future.wait([_reload(), _loadDrafts()]);
      },
      child: CustomScrollView(
        key: const ValueKey('plans_scroll'),
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            sliver: SliverToBoxAdapter(child: _controls()),
          ),
          if (_drafts.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              sliver: SliverToBoxAdapter(child: _draftsSection()),
            ),
          ..._results(),
        ],
      ),
    );
  }

  Widget _controls() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Wraps the button below the count on narrow screens / large text.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Text(
                _loading && _items.isEmpty ? 'Templates' : '$_total ${_total == 1 ? 'template' : 'templates'}',
                key: const ValueKey('plans_count'),
                style: const TextStyle(fontSize: 17, color: WorkoutPalette.darkText),
              ),
              FilledButton.icon(
                key: const ValueKey('plans_create_button'),
                onPressed: () => _openEditor(),
                style: workoutFilledStyle(minHeight: 46),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Create template', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('plans_search_field'),
            controller: _searchCtrl,
            onChanged: _onSearch,
            textInputAction: TextInputAction.search,
            decoration: workoutInputDecoration(
              hint: 'Search templates',
              prefixIcon: const Icon(Icons.search_rounded, color: WorkoutPalette.mutedText),
              suffixIcon: _search.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(Icons.close_rounded, size: 20),
                      onPressed: () {
                        _searchCtrl.clear();
                        _onSearch('');
                      },
                    ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: WorkoutSelectField(
                  key: const ValueKey('plans_level_select'),
                  title: 'Experience level',
                  value: _level,
                  options: [
                    const WorkoutSelectOption('', 'All levels'),
                    for (final l in kWorkoutLevels) WorkoutSelectOption(l, l),
                  ],
                  onChanged: (v) {
                    setState(() => _level = v);
                    _reload();
                  },
                ),
              ),
              const SizedBox(width: 10),
              _viewToggle(),
            ],
          ),
          const SizedBox(height: 8),
        ],
      );

  Widget _viewToggle() => Container(
        decoration: BoxDecoration(
          color: WorkoutPalette.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: WorkoutPalette.sageBorder),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final grid in [true, false])
              Semantics(
                selected: _grid == grid,
                child: IconButton(
                  key: ValueKey(grid ? 'plans_grid_button' : 'plans_list_button'),
                  tooltip: grid ? 'Grid view' : 'List view',
                  onPressed: () => setState(() => _grid = grid),
                  style: IconButton.styleFrom(
                    backgroundColor: _grid == grid ? WorkoutPalette.sageSoft : Colors.transparent,
                    foregroundColor: _grid == grid ? WorkoutPalette.forestGreen : WorkoutPalette.mutedText,
                  ),
                  icon: Icon(grid ? Icons.grid_view_rounded : Icons.view_list_rounded),
                ),
              ),
          ],
        ),
      );

  Widget _draftsSection() => WorkoutCard(
        key: const ValueKey('plans_drafts_section'),
        color: const Color(0xFFFFFBEB),
        borderColor: const Color(0xFFF3E3B5),
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Drafts on this device (${_drafts.length})',
              style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: WorkoutPalette.darkText),
            ),
            for (final d in _drafts)
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          d.draft.name.trim().isEmpty ? 'Untitled draft' : d.draft.name.trim(),
                          style: const TextStyle(fontWeight: FontWeight.w700, color: WorkoutPalette.darkText),
                        ),
                        Text(
                          '${d.draft.templateId != null ? 'Edits to a saved plan' : 'New plan'} · '
                          '${DateFormat('d MMM, h:mm a').format(d.savedAt)}',
                          style: const TextStyle(fontSize: 12.5, color: WorkoutPalette.mutedText),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    key: ValueKey('draft_resume_${d.draftId}'),
                    onPressed: () => _openEditor(draft: d),
                    style: TextButton.styleFrom(foregroundColor: WorkoutPalette.forestGreen),
                    child: const Text('Resume', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                  IconButton(
                    tooltip: 'Discard draft',
                    onPressed: () => _discardDraft(d),
                    icon: const Icon(Icons.delete_outline_rounded, color: WorkoutPalette.mutedText),
                  ),
                ],
              ),
          ],
        ),
      );

  List<Widget> _results() {
    if (_loading && _items.isEmpty) {
      return const [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(child: CircularProgressIndicator(color: WorkoutPalette.forestGreen)),
        ),
      ];
    }
    if (_error != null && _items.isEmpty) {
      return [
        SliverPadding(
          padding: const EdgeInsets.all(16),
          sliver: SliverToBoxAdapter(
            child: WorkoutStateCard(
              icon: Icons.cloud_off_rounded,
              title: "Couldn't load templates",
              message: _error!,
              actionLabel: 'Try again',
              onAction: _reload,
              isError: true,
            ),
          ),
        ),
      ];
    }
    if (_items.isEmpty) {
      final filtered = _search.isNotEmpty || _level.isNotEmpty;
      return [
        SliverPadding(
          padding: const EdgeInsets.all(16),
          sliver: SliverToBoxAdapter(
            child: WorkoutStateCard(
              icon: Icons.fitness_center_rounded,
              title: filtered ? 'No templates match' : 'No templates yet',
              message: filtered
                  ? 'Try another search term or level.'
                  : 'Create a workout template to reuse with your patients.',
              actionLabel: filtered ? null : 'Create template',
              onAction: filtered ? null : () => _openEditor(),
            ),
          ),
        ),
      ];
    }
    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
        sliver: SliverLayoutBuilder(
          builder: (context, constraints) {
            final columns = _grid && constraints.crossAxisExtent >= 700 ? 2 : 1;
            final rows = (_items.length / columns).ceil();
            return SliverList.builder(
              itemCount: rows,
              itemBuilder: (_, r) {
                final cells = [
                  for (var c = 0; c < columns; c++)
                    if (r * columns + c < _items.length) _templateItem(_items[r * columns + c]),
                ];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: columns == 1
                      ? cells.first
                      : IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(child: cells[0]),
                              const SizedBox(width: 12),
                              Expanded(child: cells.length > 1 ? cells[1] : const SizedBox()),
                            ],
                          ),
                        ),
                );
              },
            );
          },
        ),
      ),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
          child: _loadingMore
              ? const Center(child: CircularProgressIndicator(color: WorkoutPalette.forestGreen))
              : (_page < _totalPages
                  ? OutlinedButton(
                      onPressed: _loadMore,
                      style: workoutOutlinedStyle(),
                      child: const Text('Load more', style: TextStyle(fontWeight: FontWeight.w700)),
                    )
                  : const SizedBox.shrink()),
        ),
      ),
    ];
  }

  Widget _templateItem(WorkoutTemplateSummary t) => _grid
      ? _TemplateCard(
          template: t,
          onView: () => _view(t),
          onAssign: () => _assign(t),
          onEdit: () => _openEditor(templateId: t.id),
          onDelete: () => _delete(t),
        )
      : _TemplateRow(
          template: t,
          onView: () => _view(t),
          onAssign: () => _assign(t),
          onEdit: () => _openEditor(templateId: t.id),
          onDelete: () => _delete(t),
        );
}

class _InfoItem extends StatelessWidget {
  const _InfoItem(this.icon, this.text);
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 19, color: WorkoutPalette.mutedText),
          const SizedBox(width: 6),
          Flexible(
            child: Text(text, style: const TextStyle(fontSize: 15, color: WorkoutPalette.darkText)),
          ),
        ],
      );
}

class _TemplateCard extends StatelessWidget {
  const _TemplateCard({
    required this.template,
    required this.onView,
    required this.onAssign,
    required this.onEdit,
    required this.onDelete,
  });
  final WorkoutTemplateSummary template;
  final VoidCallback onView;
  final VoidCallback onAssign;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final t = template;
    final info = [
      _InfoItem(Icons.signal_cellular_alt_rounded, t.level.isEmpty ? '—' : t.level),
      _InfoItem(Icons.calendar_today_outlined, t.duration.isEmpty ? '—' : t.duration),
      _InfoItem(Icons.fitness_center_rounded, '${t.exerciseCount} ${t.exerciseCount == 1 ? 'exercise' : 'exercises'}'),
      _InfoItem(Icons.people_outline_rounded, 'Used by ${t.usedBy}'),
    ];
    return WorkoutCard(
      key: ValueKey('template_card_${t.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (t.goal.isNotEmpty) Align(alignment: Alignment.centerLeft, child: WorkoutPill(t.goal)),
          const SizedBox(height: 8),
          Text(
            t.name,
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: WorkoutPalette.darkText),
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < info.length; i += 2) ...[
            Row(
              children: [
                Expanded(child: Align(alignment: Alignment.centerLeft, child: info[i])),
                const SizedBox(width: 8),
                Expanded(child: Align(alignment: Alignment.centerLeft, child: info[i + 1])),
              ],
            ),
            const SizedBox(height: 6),
          ],
          const SizedBox(height: 8),
          TextButton.icon(
            key: ValueKey('template_view_${t.id}'),
            onPressed: onView,
            style: TextButton.styleFrom(
              backgroundColor: WorkoutPalette.sageSoft,
              foregroundColor: WorkoutPalette.darkText,
              minimumSize: const Size(0, 46),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            icon: const Icon(Icons.visibility_outlined),
            label: const Text('View workout plan', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  key: ValueKey('template_assign_${t.id}'),
                  onPressed: onAssign,
                  style: workoutFilledStyle(minHeight: 48),
                  child: const Text('Assign', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(width: 10),
              _SquareIconButton(
                key: ValueKey('template_edit_${t.id}'),
                icon: Icons.edit_outlined,
                tooltip: 'Edit ${t.name}',
                onPressed: onEdit,
              ),
              const SizedBox(width: 10),
              _SquareIconButton(
                key: ValueKey('template_delete_${t.id}'),
                icon: Icons.delete_outline_rounded,
                tooltip: 'Delete ${t.name}',
                onPressed: onDelete,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TemplateRow extends StatelessWidget {
  const _TemplateRow({
    required this.template,
    required this.onView,
    required this.onAssign,
    required this.onEdit,
    required this.onDelete,
  });
  final WorkoutTemplateSummary template;
  final VoidCallback onView;
  final VoidCallback onAssign;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final t = template;
    final line1 = [t.goal, t.level, t.duration].where((s) => s.isNotEmpty).join(' • ');
    return WorkoutCard(
      key: ValueKey('template_row_${t.id}'),
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(t.name, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: WorkoutPalette.darkText)),
          if (line1.isNotEmpty)
            Text(line1, style: const TextStyle(fontSize: 13.5, color: WorkoutPalette.mutedText)),
          Text(
            '${t.exerciseCount} ${t.exerciseCount == 1 ? 'exercise' : 'exercises'} • Used by ${t.usedBy}',
            style: const TextStyle(fontSize: 13.5, color: WorkoutPalette.mutedText),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              IconButton(
                key: ValueKey('template_view_${t.id}'),
                tooltip: 'View workout plan',
                onPressed: onView,
                icon: const Icon(Icons.visibility_outlined, color: WorkoutPalette.darkText),
              ),
              IconButton(
                key: ValueKey('template_assign_${t.id}'),
                tooltip: 'Assign',
                onPressed: onAssign,
                icon: const Icon(Icons.person_add_alt_1_outlined, color: WorkoutPalette.forestGreen),
              ),
              IconButton(
                key: ValueKey('template_edit_${t.id}'),
                tooltip: 'Edit ${t.name}',
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined, color: WorkoutPalette.darkText),
              ),
              IconButton(
                key: ValueKey('template_delete_${t.id}'),
                tooltip: 'Delete ${t.name}',
                onPressed: onDelete,
                icon: const Icon(Icons.delete_outline_rounded, color: WorkoutPalette.danger),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SquareIconButton extends StatelessWidget {
  const _SquareIconButton({super.key, required this.icon, required this.tooltip, required this.onPressed});
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 48,
        height: 48,
        child: IconButton(
          tooltip: tooltip,
          onPressed: onPressed,
          style: IconButton.styleFrom(
            backgroundColor: WorkoutPalette.surface,
            side: const BorderSide(color: WorkoutPalette.sageBorder),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          icon: Icon(icon, color: WorkoutPalette.darkText),
        ),
      );
}
