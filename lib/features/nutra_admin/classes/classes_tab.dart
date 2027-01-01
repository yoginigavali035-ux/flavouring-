import 'package:flutter/material.dart';

import 'class_form.dart';
import 'classes_api.dart';
import 'classes_logic.dart';
import 'classes_ui.dart';

/// Classes management: list / grid / table, search, filter, add, edit,
/// view, enroll and delete.
class ClassesTab extends StatefulWidget {
  const ClassesTab({super.key, required this.api, required this.reload});
  final ClassesApi api;

  /// Bumped by the header refresh button and after any change, so both tabs
  /// reload.
  final ValueNotifier<int> reload;

  @override
  State<ClassesTab> createState() => _ClassesTabState();
}

class _ClassesTabState extends State<ClassesTab> {
  List<Map<String, dynamic>> _classes = [];
  bool _loading = true;
  String? _error;
  String _query = '';
  String _statusFilter = 'All';
  bool _gridView = true;
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    widget.reload.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    widget.reload.removeListener(_load);
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await widget.api.fetchClasses();
      if (mounted) setState(() => _classes = list);
    } catch (e) {
      if (mounted) setState(() => _error = classesErrorMessage(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _changed() => widget.reload.value++;

  List<Map<String, dynamic>> get _visible {
    final q = _query.trim().toLowerCase();
    return _classes.where((c) {
      if (_statusFilter != 'All' && (c['status'] ?? 'Active') != _statusFilter) return false;
      if (q.isEmpty) return true;
      return '${c['className'] ?? ''} ${c['trainerName'] ?? ''}'.toLowerCase().contains(q);
    }).toList();
  }

  // ── Actions ───────────────────────────────────────────────────────────────

  Future<void> _openForm([Map<String, dynamic>? existing]) async {
    final saved = await showClassForm(context, api: widget.api, existing: existing);
    if (saved) _changed();
  }

  Future<void> _delete(Map<String, dynamic> c) async {
    final ok = await confirmCl(
      context,
      title: 'Delete class?',
      message: '"${c['className']}" and its schedule will be removed. This cannot be undone.',
      confirm: 'Delete',
      destructive: true,
    );
    if (!ok || !mounted) return;
    try {
      await widget.api.deleteClass(c['_id'].toString());
      if (!mounted) return;
      showClSnack(context, 'Class deleted');
      _changed();
    } catch (e) {
      if (mounted) showClSnack(context, classesErrorMessage(e), error: true);
    }
  }

  Future<void> _enroll(Map<String, dynamic> c) async {
    final enrolled = await showEnrollPicker(context, api: widget.api, cls: c);
    if (enrolled) _changed();
  }

  Future<void> _view(Map<String, dynamic> c) async {
    final action = await showClassDetails(context, c);
    if (!mounted || action == null) return;
    switch (action) {
      case 'edit':
        await _openForm(c);
      case 'enroll':
        await _enroll(c);
      case 'delete':
        await _delete(c);
    }
  }

  void _onMenu(String v, Map<String, dynamic> c) {
    switch (v) {
      case 'view':
        _view(c);
      case 'edit':
        _openForm(c);
      case 'enroll':
        _enroll(c);
      case 'delete':
        _delete(c);
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  Widget _filterButton() => PopupMenuButton<String>(
    key: const ValueKey('classes-filter'),
    tooltip: 'Filter by status',
    initialValue: _statusFilter,
    color: Colors.white,
    onSelected: (v) => setState(() => _statusFilter = v),
    itemBuilder: (_) => [
      for (final s in const ['All', 'Active', 'Inactive', 'Paused'])
        PopupMenuItem(value: s, child: Text(s == 'All' ? 'All statuses' : s)),
    ],
    child: Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: _statusFilter == 'All' ? Colors.white : CL.tealSoft,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _statusFilter == 'All' ? CL.border : CL.teal),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.filter_list, color: CL.teal, size: 20),
        if (_statusFilter != 'All') ...[
          const SizedBox(width: 6),
          Flexible(child: Text(_statusFilter, overflow: TextOverflow.ellipsis, style: const TextStyle(color: CL.teal, fontWeight: FontWeight.w700, fontSize: 12.5))),
        ],
      ]),
    ),
  );

  Widget _searchField() => ClSearchField(
    controller: _search,
    hint: 'Search class by name or trainer…',
    onChanged: (v) => setState(() => _query = v),
  );

  Widget _noMatches() => ClEmptyState(
    icon: Icons.search_off,
    title: 'No classes match',
    message: 'Try a different name, trainer or status.',
    action: ClOutlineButton(
      label: 'Clear filters',
      color: CL.teal,
      onPressed: () => setState(() {
        _search.clear();
        _query = '';
        _statusFilter = 'All';
      }),
    ),
  );

  Widget _empty() => ClEmptyState(
    icon: Icons.event_note_outlined,
    title: 'No classes available',
    message: 'Create your first class to get started.',
    action: ClPrimaryButton(
      key: const ValueKey('add-first-class'),
      label: 'Add First Class',
      icon: Icons.add,
      onPressed: () => _openForm(),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth >= CL.wide;
      Widget body;
      if (_loading && _classes.isEmpty) {
        body = const Center(child: Padding(padding: EdgeInsets.all(48), child: CircularProgressIndicator(color: CL.teal)));
      } else if (_error != null && _classes.isEmpty) {
        body = ClErrorState(message: _error!, onRetry: _load);
      } else if (_classes.isEmpty) {
        body = _empty();
      } else {
        final v = _visible;
        body = v.isEmpty ? _noMatches() : (wide ? _wideBody(v, box.maxWidth) : _mobileList(v));
      }
      return Stack(
        children: [
          RefreshIndicator(
            color: CL.teal,
            onRefresh: _load,
            child: ListView(
              padding: EdgeInsets.fromLTRB(wide ? 28 : 14, wide ? 24 : 16, wide ? 28 : 14, 96),
              children: [
                if (wide) _wideHeader() else ..._mobileHeader(),
                if (_loading && _classes.isNotEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: LinearProgressIndicator(color: CL.teal, backgroundColor: CL.tealSoft, minHeight: 2),
                  ),
                if (_error != null && _classes.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(_error!, style: const TextStyle(color: CL.error, fontSize: 12.5)),
                  ),
                const SizedBox(height: 12),
                body,
              ],
            ),
          ),
          if (_classes.isNotEmpty && !wide)
            Positioned(
              right: 16,
              bottom: 16,
              child: FloatingActionButton.extended(
                key: const ValueKey('classes-fab'),
                heroTag: 'classes-fab',
                backgroundColor: CL.teal,
                foregroundColor: Colors.white,
                elevation: 2,
                onPressed: () => _openForm(),
                icon: const Icon(Icons.add),
                label: const Text('Add Class', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
        ],
      );
    });
  }

  List<Widget> _mobileHeader() => [
    ClIntroCard(
      icon: Icons.event_note_outlined,
      title: 'Manage Classes',
      subtitle: 'Create and manage fitness classes, trainers and schedules.',
      action: ClPrimaryButton(label: 'Add Class', icon: Icons.add, onPressed: () => _openForm()),
    ),
    const SizedBox(height: 18),
    ClSectionTitle('All Classes (${_visible.length})', trailing: _filterButton()),
    const SizedBox(height: 10),
    _searchField(),
  ];

  Widget _wideHeader() => Column(children: [
    Row(children: [
      const Expanded(child: ClSectionTitle('All Classes', subtitle: 'Active fitness classes and schedules')),
      _viewToggle(),
      const SizedBox(width: 12),
      ClPrimaryButton(label: 'Add Class', icon: Icons.add, onPressed: () => _openForm()),
    ]),
    const SizedBox(height: 16),
    Row(children: [
      Expanded(child: _searchField()),
      const SizedBox(width: 10),
      _filterButton(),
    ]),
  ]);

  Widget _viewToggle() => Container(
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: CL.border),
    ),
    padding: const EdgeInsets.all(3),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      for (final g in const [true, false])
        Tooltip(
          message: g ? 'Grid view' : 'List view',
          child: InkWell(
            key: ValueKey(g ? 'view-grid' : 'view-list'),
            borderRadius: BorderRadius.circular(8),
            onTap: () => setState(() => _gridView = g),
            child: AnimatedContainer(
              duration: clDuration(context, 160),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: _gridView == g ? CL.tealSoft : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(g ? Icons.grid_view_rounded : Icons.view_list_rounded,
                  size: 20, color: _gridView == g ? CL.teal : CL.muted),
            ),
          ),
        ),
    ]),
  );

  Widget _card(Map<String, dynamic> c) =>
      ClassCard(cls: c, onView: () => _view(c), onEdit: () => _openForm(c), onMenu: (a) => _onMenu(a, c));

  Widget _mobileList(List<Map<String, dynamic>> v) => Column(children: [
    for (final c in v) Padding(padding: const EdgeInsets.only(bottom: 12), child: _card(c)),
  ]);

  Widget _wideBody(List<Map<String, dynamic>> v, double width) {
    if (!_gridView) {
      return ClassTable(classes: v, onView: _view, onEdit: _openForm, onMenu: _onMenu);
    }
    final inner = width - 56;
    final cols = ((inner + 16) / 376).floor().clamp(1, 4);
    final cardW = (inner - 16 * (cols - 1)) / cols;
    return Wrap(
      spacing: 16,
      runSpacing: 16,
      children: [for (final c in v) SizedBox(width: cardW, child: _card(c))],
    );
  }
}

// ── Shared bits ─────────────────────────────────────────────────────────────

String classTimeLabel(Map c) {
  final s = c['schedule'] is Map ? c['schedule'] as Map : const {};
  final st = (s['startTime'] ?? '').toString();
  final en = (s['endTime'] ?? '').toString();
  if (st.isEmpty && en.isEmpty) return 'Time not set';
  return en.isEmpty ? st : '$st – $en';
}

int classDuration(Map c) => asInt(c['schedule'] is Map ? c['schedule']['duration'] : null);

class _MenuRow extends StatelessWidget {
  const _MenuRow(this.icon, this.label, {this.color = CL.text});
  final IconData icon;
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => Row(children: [
    Icon(icon, size: 19, color: color == CL.text ? CL.teal : color),
    const SizedBox(width: 10),
    Text(label, style: TextStyle(color: color, fontSize: 14)),
  ]);
}

Widget _moreMenu(ValueChanged<String> onMenu, {Key? key}) => PopupMenuButton<String>(
  key: key,
  tooltip: 'More actions',
  color: Colors.white,
  icon: const Icon(Icons.more_vert, color: CL.sub),
  onSelected: onMenu,
  itemBuilder: (_) => const [
    PopupMenuItem(value: 'view', child: _MenuRow(Icons.visibility_outlined, 'View details')),
    PopupMenuItem(value: 'edit', child: _MenuRow(Icons.edit_outlined, 'Edit class')),
    PopupMenuItem(value: 'enroll', child: _MenuRow(Icons.person_add_alt_1_outlined, 'Enroll member')),
    PopupMenuItem(value: 'delete', child: _MenuRow(Icons.delete_outline, 'Delete', color: CL.error)),
  ],
);

// ── Class card ──────────────────────────────────────────────────────────────

class ClassCard extends StatelessWidget {
  const ClassCard({super.key, required this.cls, required this.onView, required this.onEdit, required this.onMenu});
  final Map<String, dynamic> cls;
  final VoidCallback onView, onEdit;
  final ValueChanged<String> onMenu;

  @override
  Widget build(BuildContext context) {
    final name = (cls['className'] ?? 'Class').toString();
    final cap = asInt(cls['totalCapacity']);
    final enrolled = asInt(cls['enrolledMembers']);
    final avail = (cap - enrolled).clamp(0, cap);
    final days = classDays(cls);
    final dur = classDuration(cls);
    final fill = cap == 0 ? 0.0 : (enrolled / cap).clamp(0.0, 1.0);
    const meta = TextStyle(fontSize: 12.5, color: CL.sub);
    const bold = TextStyle(fontWeight: FontWeight.w700, color: CL.text);

    return ClCard(
      key: ValueKey('class-card-${cls['_id']}'),
      onTap: onView,
      padding: const EdgeInsets.fromLTRB(14, 14, 6, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClIconCircle(classIcon(name), size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Flexible(
                        child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: CL.text)),
                      ),
                      const SizedBox(width: 8),
                      ClStatusPill(cls['status']?.toString()),
                    ]),
                    const SizedBox(height: 4),
                    Row(children: [
                      const Icon(Icons.person_outline, size: 15, color: CL.muted),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text((cls['trainerName'] ?? 'No trainer').toString(),
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: meta),
                      ),
                    ]),
                    const SizedBox(height: 3),
                    Row(children: [
                      const Icon(Icons.access_time, size: 15, color: CL.muted),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text('${classTimeLabel(cls)}${dur > 0 ? '  ·  $dur min' : ''}',
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: meta),
                      ),
                    ]),
                  ],
                ),
              ),
              _moreMenu(onMenu, key: ValueKey('class-menu-${cls['_id']}')),
            ],
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [for (final d in days.isEmpty ? const ['No days set'] : days) ClDayChip(d, dense: true)],
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text.rich(
                TextSpan(children: [
                  const TextSpan(text: 'Capacity: '),
                  TextSpan(text: '$cap', style: bold),
                  const TextSpan(text: '  |  Enrolled: '),
                  TextSpan(text: '$enrolled', style: bold),
                  const TextSpan(text: '  |  Available: '),
                  TextSpan(
                    text: '$avail',
                    style: TextStyle(fontWeight: FontWeight.w700, color: avail == 0 ? CL.error : CL.success),
                  ),
                ]),
                style: meta,
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: fill,
                  minHeight: 5,
                  backgroundColor: CL.bg,
                  color: fill >= 1 ? CL.error : (fill >= 0.8 ? CL.warning : CL.teal),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 8),
          const Padding(padding: EdgeInsets.only(right: 8), child: Divider(height: 1, color: CL.border)),
          Row(children: [
            TextButton.icon(
              key: ValueKey('class-view-${cls['_id']}'),
              onPressed: onView,
              style: TextButton.styleFrom(foregroundColor: CL.sub),
              icon: const Icon(Icons.visibility_outlined, size: 18),
              label: const Text('View'),
            ),
            TextButton.icon(
              key: ValueKey('class-edit-${cls['_id']}'),
              onPressed: onEdit,
              style: TextButton.styleFrom(foregroundColor: CL.teal),
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: const Text('Edit'),
            ),
          ]),
        ],
      ),
    );
  }
}

// ── Desktop table ───────────────────────────────────────────────────────────

class ClassTable extends StatelessWidget {
  const ClassTable({super.key, required this.classes, required this.onView, required this.onEdit, required this.onMenu});
  final List<Map<String, dynamic>> classes;
  final ValueChanged<Map<String, dynamic>> onView, onEdit;
  final void Function(String, Map<String, dynamic>) onMenu;

  static const _flex = [3, 2, 3, 3, 2, 2, 2];
  static const _heads = ['Class Name', 'Trainer', 'Time', 'Days', 'Capacity', 'Status', 'Actions'];

  @override
  Widget build(BuildContext context) {
    const cell = TextStyle(fontSize: 13, color: CL.sub);
    Widget row(List<Widget> cells, {bool head = false}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: head ? CL.bg : Colors.white,
        border: const Border(bottom: BorderSide(color: CL.border)),
      ),
      child: Row(children: [
        for (var i = 0; i < cells.length; i++) Expanded(flex: _flex[i], child: cells[i]),
      ]),
    );
    return ClCard(
      key: const ValueKey('classes-table'),
      padding: EdgeInsets.zero,
      child: Column(children: [
        row([
          for (final h in _heads)
            Text(h, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: CL.text, letterSpacing: 0.2)),
        ], head: true),
        for (final c in classes)
          InkWell(
            onTap: () => onView(c),
            child: row([
              Row(children: [
                ClIconCircle(classIcon(c['className']?.toString()), size: 32),
                const SizedBox(width: 10),
                Flexible(
                  child: Text('${c['className'] ?? ''}', overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700, color: CL.text, fontSize: 13.5)),
                ),
              ]),
              Text('${c['trainerName'] ?? '—'}', overflow: TextOverflow.ellipsis, style: cell),
              Text('${classTimeLabel(c)}\n${classDuration(c)} min', style: cell),
              Text(daysLabel(classDays(c)), maxLines: 2, overflow: TextOverflow.ellipsis, style: cell),
              Text('${asInt(c['enrolledMembers'])} / ${asInt(c['totalCapacity'])}', style: cell),
              Align(alignment: Alignment.centerLeft, child: ClStatusPill(c['status']?.toString())),
              Row(children: [
                IconButton(
                  tooltip: 'Edit',
                  onPressed: () => onEdit(c),
                  icon: const Icon(Icons.edit_outlined, color: CL.teal, size: 20),
                ),
                _moreMenu((a) => onMenu(a, c)),
              ]),
            ]),
          ),
      ]),
    );
  }
}

// ── Details ─────────────────────────────────────────────────────────────────

/// Shows a class's details and members. Resolves to `edit` / `enroll` /
/// `delete` when the user picks an action, otherwise null.
Future<String?> showClassDetails(BuildContext context, Map<String, dynamic> c) {
  final wide = MediaQuery.sizeOf(context).width >= 720;
  Widget content(BuildContext ctx) {
    final members = (c['membersList'] as List? ?? const []).whereType<Map>().toList();
    final cap = asInt(c['totalCapacity']);
    final enrolled = asInt(c['enrolledMembers']);
    Widget info(IconData i, String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(i, size: 18, color: CL.teal),
        const SizedBox(width: 10),
        SizedBox(width: 92, child: Text(label, style: const TextStyle(color: CL.muted, fontSize: 13))),
        Expanded(
          child: Text(value, style: const TextStyle(color: CL.text, fontSize: 13.5, fontWeight: FontWeight.w600)),
        ),
      ]),
    );
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        ClIconCircle(classIcon(c['className']?.toString()), size: 48),
        const SizedBox(width: 12),
        Expanded(
          child: Text('${c['className'] ?? 'Class'}',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: CL.text)),
        ),
        ClStatusPill(c['status']?.toString()),
      ]),
      const SizedBox(height: 14),
      info(Icons.person_outline, 'Trainer', '${c['trainerName'] ?? '—'}'),
      info(Icons.access_time, 'Time', '${classTimeLabel(c)} (${classDuration(c)} min)'),
      info(Icons.calendar_today_outlined, 'Days', daysLabel(classDays(c))),
      info(Icons.groups_outlined, 'Capacity',
          '$enrolled enrolled of $cap  ·  ${(cap - enrolled).clamp(0, cap)} available'),
      if ('${c['description'] ?? ''}'.trim().isNotEmpty) info(Icons.notes, 'Description', '${c['description']}'),
      const SizedBox(height: 12),
      Text('Enrolled Members (${members.length})',
          style: const TextStyle(fontWeight: FontWeight.w800, color: CL.text, fontSize: 14.5)),
      const SizedBox(height: 8),
      if (members.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Text('No members enrolled yet.', style: TextStyle(color: CL.muted)),
        )
      else
        for (final m in members)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(children: [
              ClAvatar('${m['memberName'] ?? '?'}', size: 32),
              const SizedBox(width: 10),
              Expanded(
                child: Text('${m['memberName'] ?? 'Member'}', style: const TextStyle(color: CL.text, fontSize: 13.5)),
              ),
            ]),
          ),
      const SizedBox(height: 16),
      Row(children: [
        IconButton(
          key: const ValueKey('details-delete'),
          tooltip: 'Delete class',
          onPressed: () => Navigator.pop(ctx, 'delete'),
          icon: const Icon(Icons.delete_outline, color: CL.error),
        ),
        const Spacer(),
        Flexible(
          child: ClOutlineButton(
            label: 'Enroll',
            icon: Icons.person_add_alt_1_outlined,
            color: CL.teal,
            onPressed: enrolled >= cap && cap > 0 ? null : () => Navigator.pop(ctx, 'enroll'),
          ),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: ClPrimaryButton(
            key: const ValueKey('details-edit'),
            label: 'Edit',
            icon: Icons.edit_outlined,
            onPressed: () => Navigator.pop(ctx, 'edit'),
          ),
        ),
      ]),
    ]);
  }

  if (wide) {
    return showDialog<String>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560, maxHeight: 640),
          child: SingleChildScrollView(padding: const EdgeInsets.all(24), child: content(ctx)),
        ),
      ),
    );
  }
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (ctx) => ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.85),
      child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(18, 0, 18, 18), child: content(ctx)),
    ),
  );
}

// ── Enroll picker ───────────────────────────────────────────────────────────

/// Picks a member from `/nutra/admin/members` and enrolls them.
Future<bool> showEnrollPicker(BuildContext context, {required ClassesApi api, required Map<String, dynamic> cls}) async {
  final r = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 560),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (_) => _EnrollSheet(api: api, cls: cls),
  );
  return r ?? false;
}

class _EnrollSheet extends StatefulWidget {
  const _EnrollSheet({required this.api, required this.cls});
  final ClassesApi api;
  final Map<String, dynamic> cls;
  @override
  State<_EnrollSheet> createState() => _EnrollSheetState();
}

class _EnrollSheetState extends State<_EnrollSheet> {
  List<Map<String, dynamic>> _members = [];
  bool _loading = true;
  String? _error;
  String _q = '';
  String? _busyId;
  final _search = TextEditingController();

  static String _id(Map m) => '${m['_id'] ?? m['id']}';
  static String _name(Map m) => '${m['name'] ?? m['fullName'] ?? 'Member'}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final m = await widget.api.fetchMembers();
      if (mounted) setState(() => _members = m);
    } catch (e) {
      if (mounted) setState(() => _error = classesErrorMessage(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _enroll(Map<String, dynamic> m) async {
    final id = _id(m);
    final name = _name(m);
    setState(() => _busyId = id);
    try {
      await widget.api.enrollMember(widget.cls['_id'].toString(), memberId: id, memberName: name);
      if (!mounted) return;
      showClSnack(context, '$name enrolled in ${widget.cls['className']}');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _busyId = null);
        showClSnack(context, classesErrorMessage(e), error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cap = asInt(widget.cls['totalCapacity']);
    final enrolled = asInt(widget.cls['enrolledMembers']);
    final full = cap > 0 && enrolled >= cap;
    final ids = {
      for (final m in (widget.cls['membersList'] as List? ?? const []).whereType<Map>()) '${m['memberId']}',
    };
    final q = _q.trim().toLowerCase();
    final list = _members.where((m) {
      if (ids.contains(_id(m))) return false;
      if (q.isEmpty) return true;
      return '${m['name'] ?? ''} ${m['email'] ?? ''} ${m['phone'] ?? ''}'.toLowerCase().contains(q);
    }).toList();

    Widget body;
    if (full) {
      body = const ClEmptyState(
        icon: Icons.event_busy,
        title: 'Class is full',
        message: 'Increase the capacity to enroll more members.',
      );
    } else if (_loading) {
      body = const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator(color: CL.teal)));
    } else if (_error != null) {
      body = ClErrorState(message: _error!, onRetry: _load);
    } else if (list.isEmpty) {
      body = ClEmptyState(
        icon: Icons.person_search_outlined,
        title: q.isEmpty ? 'No members to enroll' : 'No members match',
        message: q.isEmpty ? 'Every member is already enrolled in this class.' : 'Try another name, email or phone.',
      );
    } else {
      body = ListView.separated(
        shrinkWrap: true,
        itemCount: list.length,
        separatorBuilder: (_, _) => const Divider(height: 1, color: CL.border),
        itemBuilder: (_, i) {
          final m = list[i];
          final id = _id(m);
          final name = _name(m);
          final sub = [m['email'], m['phone']].where((e) => e != null && '$e'.isNotEmpty).join('  ·  ');
          return ListTile(
            key: ValueKey('enroll-$id'),
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            leading: ClAvatar(name),
            title: Text(name, style: const TextStyle(color: CL.text, fontWeight: FontWeight.w600, fontSize: 14)),
            subtitle: sub.isEmpty
                ? null
                : Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: CL.muted, fontSize: 12)),
            trailing: _busyId == id
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: CL.teal))
                : const Icon(Icons.add_circle_outline, color: CL.teal),
            onTap: _busyId == null ? () => _enroll(m) : null,
          );
        },
      );
    }

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Enroll in ${widget.cls['className']}',
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: CL.text)),
            const SizedBox(height: 2),
            Text('$enrolled of $cap seats filled', style: const TextStyle(color: CL.sub, fontSize: 12.5)),
            const SizedBox(height: 12),
            if (!full) ...[
              ClSearchField(controller: _search, hint: 'Search members…', onChanged: (v) => setState(() => _q = v)),
              const SizedBox(height: 8),
            ],
            Flexible(child: body),
          ]),
        ),
      ),
    );
  }
}
