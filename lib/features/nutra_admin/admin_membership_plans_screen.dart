import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/providers/auth_provider.dart';
import 'admin_bottom_nav.dart';
import 'admin_navigation.dart';
import 'membership_plans/plan_form.dart';
import 'membership_plans/plans_api.dart';
import 'membership_plans/plans_logic.dart';
import 'membership_plans/plans_widgets.dart';
import 'ui/admin_panels.dart';
import 'ui/admin_ui.dart';

/// Admin → Membership Plans. Same endpoints and payloads as before; styled
/// with the shared admin tokens (Patients-module palette).
class AdminMembershipPlansScreen extends StatefulWidget {
  const AdminMembershipPlansScreen({super.key, this.api = const MembershipPlansApi()});

  final MembershipPlansApi api;

  @override
  State<AdminMembershipPlansScreen> createState() => _AdminMembershipPlansScreenState();
}

class _AdminMembershipPlansScreenState extends State<AdminMembershipPlansScreen> {
  final _search = TextEditingController();
  List<Map<String, dynamic>> _plans = [];
  bool _loading = true;
  String? _error;
  String _status = 'All';
  String _cycle = 'All';
  bool _filtersOpen = false;
  final Set<String> _toggling = {};
  String? _highlightId;
  Timer? _highlightTimer;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    _highlightTimer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final plans = await widget.api.fetchPlans();
      if (!mounted) return;
      setState(() => _plans = plans);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = planErrorMessage(e, fallback: 'Failed to load membership plans.'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _flash(String id) {
    _highlightTimer?.cancel();
    setState(() => _highlightId = id);
    _highlightTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _highlightId = null);
    });
  }

  Future<void> _openForm([Map<String, dynamic>? plan]) async {
    final saved = await showPlanForm(context, api: widget.api, existing: plan);
    if (!saved || !mounted) return;
    showAdminSnack(context, plan == null ? 'Plan created successfully' : 'Plan updated successfully');
    await _load();
    if (plan != null && mounted) _flash(planId(plan));
  }

  Future<void> _toggle(Map<String, dynamic> plan) async {
    final id = planId(plan);
    if (_toggling.contains(id)) return;
    final wasActive = planActive(plan);
    setState(() => _toggling.add(id));
    try {
      await widget.api.togglePlan(id);
      if (!mounted) return;
      showAdminSnack(context, wasActive ? '${planName(plan)} deactivated' : '${planName(plan)} activated');
      await _load();
      if (mounted) _flash(id);
    } catch (e) {
      if (mounted) showAdminSnack(context, planErrorMessage(e, fallback: 'Failed to update plan status'), error: true);
    } finally {
      if (mounted) setState(() => _toggling.remove(id));
    }
  }

  Future<void> _delete(Map<String, dynamic> plan) async {
    final ok = await confirmDeletePlan(context, planName(plan));
    if (!ok || !mounted) return;
    try {
      await widget.api.deletePlan(planId(plan));
      if (!mounted) return;
      showAdminSnack(context, 'Plan deleted successfully');
      await _load();
    } catch (e) {
      if (mounted) showAdminSnack(context, planErrorMessage(e, fallback: 'Failed to delete plan'), error: true);
    }
  }

  void _view(Map<String, dynamic> plan) => showPlanDetails(context, plan, onEdit: () => _openForm(plan));

  List<Map<String, dynamic>> get _visible => filterPlans(_plans, query: _search.text, status: _status, cycle: _cycle);

  void _clearFilters() => setState(() {
    _search.clear();
    _status = 'All';
    _cycle = 'All';
  });

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 900;
    return Scaffold(
      backgroundColor: AdminTokens.background,
      drawer: const NutraAdminDrawer(currentRoute: 'Membership Plans'),
      bottomNavigationBar: wide ? null : const AdminBottomNav(activeIndex: -1),
      appBar: AdminHeader(
        title: 'Membership Plans',
        refreshKey: const ValueKey('plans_refresh'),
        refreshTooltip: 'Refresh plans',
        onRefresh: _load,
      ),
      body: Stack(
        children: [
          RefreshIndicator(
            color: AdminTokens.olive,
            onRefresh: _load,
            child: ListView(
              key: const ValueKey('plans_list'),
              padding: EdgeInsets.fromLTRB(wide ? 28 : 14, wide ? 22 : 14, wide ? 28 : 14, 96),
              children: [
                _intro(wide),
                const SizedBox(height: 12),
                if (wide) _wideFilters() else _mobileFilters(),
                if (_loading && _plans.isNotEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 10),
                    child: LinearProgressIndicator(color: AdminTokens.olive, backgroundColor: AdminTokens.oliveSoft, minHeight: 2),
                  ),
                if (_error != null && _plans.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(_error!, style: const TextStyle(color: AdminTokens.error, fontSize: 12.5)),
                  ),
                const SizedBox(height: 12),
                _content(width),
              ],
            ),
          ),
          if (!wide && _plans.isNotEmpty)
            Positioned(
              right: 16,
              bottom: 16,
              child: AdminPressScale(
                child: FloatingActionButton.extended(
                  key: const ValueKey('plans_fab'),
                  heroTag: 'plans-fab',
                  backgroundColor: AdminTokens.olive,
                  foregroundColor: Colors.white,
                  elevation: 2,
                  onPressed: () => _openForm(),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Add Plan', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ── Sections ───────────────────────────────────────────────────────────────

  Widget _intro(bool wide) {
    final active = _plans.where(planActive).length;
    final subtitle = _loading && _plans.isEmpty
        ? 'Loading plans…'
        : '${_plans.length} plan${_plans.length == 1 ? '' : 's'} configured · $active active';
    return Container(
      key: const ValueKey('plans_intro'),
      padding: const EdgeInsets.all(14),
      decoration: AdminTokens.cardDecoration(),
      child: Row(
        children: [
          const AdminIconBox(Icons.card_membership_rounded, size: 48),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Membership Plans', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AdminTokens.text)),
                const SizedBox(height: 2),
                Text(
                  wide ? 'Manage membership packages and pricing  ·  $subtitle' : subtitle,
                  key: const ValueKey('plans_count'),
                  style: const TextStyle(fontSize: 12.5, color: AdminTokens.sub),
                ),
              ],
            ),
          ),
          if (wide)
            AdminPressScale(
              child: FilledButton.icon(
                key: const ValueKey('plans_add_btn'),
                style: adminPrimaryButtonStyle(),
                onPressed: () => _openForm(),
                icon: const Icon(Icons.add_rounded, size: 20),
                label: const Text('Add Plan'),
              ),
            ),
        ],
      ),
    );
  }

  Widget _searchField() => TextField(
    key: const ValueKey('plans_search'),
    controller: _search,
    onChanged: (_) => setState(() {}),
    textInputAction: TextInputAction.search,
    style: const TextStyle(fontSize: 14, color: AdminTokens.text),
    decoration: adminInput(
      hint: 'Search plan by name or ID…',
      icon: Icons.search_rounded,
      suffix: _search.text.isEmpty
          ? null
          : IconButton(
              tooltip: 'Clear search',
              icon: const Icon(Icons.close_rounded, size: 18, color: AdminTokens.sub),
              onPressed: () => setState(_search.clear),
            ),
    ),
  );

  List<AdminOption<String>> get _statusOptions => [
    for (final s in kPlanStatusFilters) AdminOption(s, s == 'All' ? 'All Status' : s),
  ];

  List<AdminOption<String>> get _cycleOptions => [
    const AdminOption('All', 'All Billing Cycles'),
    for (final c in kBillingCycles) AdminOption(c, c),
  ];

  Widget _wideFilters() => Row(
    children: [
      Expanded(flex: 5, child: _searchField()),
      const SizedBox(width: 12),
      Expanded(
        flex: 2,
        child: AdminSelectField<String>(
          key: const ValueKey('plans_status_filter'),
          value: _status,
          options: _statusOptions,
          onChanged: (v) => setState(() => _status = v),
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        flex: 2,
        child: AdminSelectField<String>(
          key: const ValueKey('plans_cycle_filter'),
          value: _cycle,
          options: _cycleOptions,
          onChanged: (v) => setState(() => _cycle = v),
        ),
      ),
    ],
  );

  Widget _mobileFilters() {
    final activeFilters = (_status != 'All' ? 1 : 0) + (_cycle != 'All' ? 1 : 0);
    return Column(
      children: [
        Row(
          children: [
            Expanded(child: _searchField()),
            const SizedBox(width: 8),
            Badge(
              isLabelVisible: activeFilters > 0,
              label: Text('$activeFilters'),
              backgroundColor: AdminTokens.olive,
              child: AdminPressScale(
                child: Material(
                  color: _filtersOpen ? AdminTokens.olive : AdminTokens.oliveSoft,
                  borderRadius: BorderRadius.circular(AdminTokens.fieldRadius),
                  child: InkWell(
                    key: const ValueKey('plans_filter_btn'),
                    borderRadius: BorderRadius.circular(AdminTokens.fieldRadius),
                    onTap: () => setState(() => _filtersOpen = !_filtersOpen),
                    child: SizedBox(
                      width: 46,
                      height: 46,
                      child: Icon(
                        Icons.filter_alt_outlined,
                        semanticLabel: 'Filters',
                        color: _filtersOpen ? Colors.white : AdminTokens.olive,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        AdminAnimatedSize(
          child: !_filtersOpen
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Container(
                    key: const ValueKey('plans_filter_panel'),
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: AdminTokens.cardDecoration(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const AdminFieldLabel('Status'),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final s in kPlanStatusFilters) _statusChip(s),
                          ],
                        ),
                        const SizedBox(height: 12),
                        const AdminFieldLabel('Billing Cycle'),
                        AdminSelectField<String>(
                          key: const ValueKey('plans_cycle_filter'),
                          value: _cycle,
                          dense: true,
                          fill: AdminTokens.background,
                          options: _cycleOptions,
                          onChanged: (v) => setState(() => _cycle = v),
                        ),
                      ],
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _statusChip(String s) {
    final selected = _status == s;
    final count = s == 'All'
        ? _plans.length
        : _plans.where((p) => planActive(p) == (s == 'Active')).length;
    return ChoiceChip(
      key: ValueKey('plans_status_$s'),
      label: Text('$s ($count)'),
      selected: selected,
      showCheckmark: false,
      onSelected: (_) => setState(() => _status = s),
      backgroundColor: Colors.white,
      selectedColor: AdminTokens.olive,
      side: BorderSide(color: selected ? AdminTokens.olive : AdminTokens.border),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      labelStyle: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
        color: selected ? Colors.white : AdminTokens.text,
      ),
    );
  }

  Widget _content(double width) {
    if (_loading && _plans.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(48),
        child: Center(child: CircularProgressIndicator(color: AdminTokens.olive)),
      );
    }
    if (_error != null && _plans.isEmpty) {
      return _stateCard(
        key: 'plans_error',
        icon: Icons.cloud_off_rounded,
        title: 'Could not load plans',
        message: _error!,
        action: FilledButton.icon(
          key: const ValueKey('plans_retry'),
          style: adminPrimaryButtonStyle(),
          onPressed: _load,
          icon: const Icon(Icons.refresh_rounded, size: 18),
          label: const Text('Retry'),
        ),
        danger: true,
      );
    }
    if (_plans.isEmpty) {
      return _stateCard(
        key: 'plans_empty',
        icon: Icons.card_membership_outlined,
        title: 'No membership plans yet',
        message: 'Create your first membership package to offer it to members.',
        action: FilledButton.icon(
          key: const ValueKey('plans_empty_add'),
          style: adminPrimaryButtonStyle(),
          onPressed: () => _openForm(),
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('Add Plan'),
        ),
      );
    }
    final visible = _visible;
    if (visible.isEmpty) {
      return _stateCard(
        key: 'plans_no_match',
        icon: Icons.search_off_rounded,
        title: 'No plans match',
        message: 'Try a different name or ID, or clear the filters.',
        action: OutlinedButton(
          key: const ValueKey('plans_clear_filters'),
          style: adminSecondaryButtonStyle(foreground: AdminTokens.olive),
          onPressed: _clearFilters,
          child: const Text('Clear filters'),
        ),
      );
    }
    if (width >= 1100) {
      return PlanTable(
        plans: visible,
        onView: _view,
        onEdit: _openForm,
        onToggle: _toggle,
        onDelete: _delete,
        togglingIds: _toggling,
        highlightId: _highlightId,
      );
    }
    final cards = [
      for (var i = 0; i < visible.length; i++)
        AdminEntrance(
          key: ValueKey('plan_entry_${planId(visible[i])}'),
          index: i,
          child: PlanCard(
            plan: visible[i],
            onView: () => _view(visible[i]),
            onEdit: () => _openForm(visible[i]),
            onToggle: () => _toggle(visible[i]),
            onDelete: () => _delete(visible[i]),
            toggling: _toggling.contains(planId(visible[i])),
            highlight: planId(visible[i]) == _highlightId,
          ),
        ),
    ];
    if (width < 640) {
      return Column(
        children: [for (final c in cards) Padding(padding: const EdgeInsets.only(bottom: 12), child: c)],
      );
    }
    // Two equal-height columns on tablets / small desktops.
    return Column(
      children: [
        for (var i = 0; i < cards.length; i += 2)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: cards[i]),
                  const SizedBox(width: 14),
                  Expanded(child: i + 1 < cards.length ? cards[i + 1] : const SizedBox()),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _stateCard({
    required String key,
    required IconData icon,
    required String title,
    required String message,
    Widget? action,
    bool danger = false,
  }) => Container(
    key: ValueKey(key),
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 36),
    decoration: AdminTokens.cardDecoration(),
    child: Column(
      children: [
        AdminIconBox(
          icon,
          size: 60,
          color: danger ? AdminTokens.error : AdminTokens.olive,
          bg: danger ? AdminTokens.errorSoft : AdminTokens.oliveSoft,
        ),
        const SizedBox(height: 14),
        Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AdminTokens.text)),
        const SizedBox(height: 6),
        Text(message, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: AdminTokens.sub, height: 1.4)),
        if (action != null) ...[const SizedBox(height: 16), action],
      ],
    ),
  );
}
