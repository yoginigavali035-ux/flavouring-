import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';

import 'workout_assign_notifier.dart';
import 'workout_plan_models.dart';
import 'workout_plans_api.dart';
import 'workout_ui.dart';

class _Patient {
  _Patient(this.raw)
      : id = workoutId(raw),
        name = workoutText(raw['name']).isNotEmpty
            ? workoutText(raw['name'])
            : (workoutText(raw['fullName']).isNotEmpty ? workoutText(raw['fullName']) : 'Unnamed patient'),
        email = workoutText(raw['email']),
        phone = workoutText(raw['phone'] ?? raw['mobileNumber'] ?? raw['phoneNumber']),
        status = workoutText(raw['status']);
  final Map<String, dynamic> raw;
  final String id;
  final String name;
  final String email;
  final String phone;
  final String status;
}

/// "Assign template": pick patients and assign this template to them.
/// Pops `true` after a successful assignment.
class WorkoutPlanAssignScreen extends StatefulWidget {
  const WorkoutPlanAssignScreen({
    super.key,
    required this.templateId,
    required this.templateName,
    this.assignedIds = const [],
    this.api = const WorkoutPlansApi(),
  });

  final String templateId;
  final String templateName;

  /// Patients already on this template (labelled, still selectable).
  final List<String> assignedIds;
  final WorkoutPlansApi api;

  @override
  State<WorkoutPlanAssignScreen> createState() => _WorkoutPlanAssignScreenState();
}

class _WorkoutPlanAssignScreenState extends State<WorkoutPlanAssignScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  List<_Patient> _patients = const [];
  final Set<String> _selected = <String>{};
  String _query = '';
  bool _loading = true;
  bool _assigning = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final raw = await widget.api.fetchMembers();
      final seen = <String>{};
      final list = raw.map(_Patient.new).where((p) => p.id.isNotEmpty && seen.add(p.id)).toList();
      if (!mounted) return;
      setState(() {
        _patients = list;
        _selected.retainWhere(seen.contains);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = workoutErrorMessage(e, 'Could not load patients.'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<_Patient> get _visible {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _patients;
    return _patients
        .where((p) => [p.name, p.email, p.phone].any((v) => v.toLowerCase().contains(q)))
        .toList();
  }

  Future<void> _assign() async {
    if (_selected.isEmpty || _assigning) return;
    setState(() => _assigning = true);
    try {
      await widget.api.assignTemplate(widget.templateId, _selected.toList());
      // Let the assigned patients know (best effort; never undoes the assign).
      await notifyWorkoutPlanAssigned(
        planName: widget.templateName,
        members: _patients.where((p) => _selected.contains(p.id)).map((p) => p.raw),
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _assigning = false);
      showWorkoutSnack(context, workoutErrorMessage(e, 'Failed to assign template'), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    final n = _selected.length;
    return Scaffold(
      backgroundColor: WorkoutPalette.background,
      appBar: workoutAppBar(title: 'Assign template'),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.templateName,
                  key: const ValueKey('assign_template_name'),
                  style: const TextStyle(
                    fontSize: 23,
                    fontWeight: FontWeight.w800,
                    color: WorkoutPalette.darkText,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const ValueKey('assign_search_field'),
                  controller: _searchCtrl,
                  onChanged: (v) => setState(() => _query = v),
                  decoration: workoutInputDecoration(
                    hint: 'Search patients',
                    prefixIcon: const Icon(Icons.search_rounded, color: WorkoutPalette.mutedText),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear search',
                            icon: const Icon(Icons.close_rounded, size: 20),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _query = '');
                            },
                          ),
                  ),
                ),
                if (n > 0) ...[
                  const SizedBox(height: 8),
                  Text(
                    '$n selected',
                    key: const ValueKey('assign_selected_count'),
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: WorkoutPalette.forestGreen,
                    ),
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: _loading && _patients.isEmpty
                ? const Center(child: CircularProgressIndicator(color: WorkoutPalette.forestGreen))
                : _error != null && _patients.isEmpty
                    ? ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          WorkoutStateCard(
                            icon: Icons.cloud_off_rounded,
                            title: "Couldn't load patients",
                            message: _error!,
                            actionLabel: 'Try again',
                            onAction: _load,
                            isError: true,
                          ),
                        ],
                      )
                    : visible.isEmpty
                        ? ListView(
                            padding: const EdgeInsets.all(16),
                            children: [
                              WorkoutStateCard(
                                icon: Icons.person_search_outlined,
                                title: _patients.isEmpty ? 'No patients yet' : 'No patients match',
                                message: _patients.isEmpty
                                    ? 'Patients added to this clinic will appear here.'
                                    : 'Try a different name or email.',
                              ),
                            ],
                          )
                        : ListView.separated(
                            key: const ValueKey('assign_patient_list'),
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                            itemCount: visible.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 10),
                            itemBuilder: (_, i) => _patientTile(visible[i]),
                          ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              decoration: const BoxDecoration(
                color: WorkoutPalette.surface,
                border: Border(top: BorderSide(color: WorkoutPalette.sageBorder)),
              ),
              child: Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: OutlinedButton(
                      onPressed: _assigning ? null : () => Navigator.of(context).pop(false),
                      style: workoutOutlinedStyle(minHeight: 52, foreground: WorkoutPalette.darkText),
                      child: const Text('Cancel', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 3,
                    child: FilledButton(
                      key: const ValueKey('assign_submit_button'),
                      onPressed: n > 0 && !_assigning ? _assign : null,
                      style: workoutFilledStyle(minHeight: 52),
                      child: _assigning
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                'Assign to $n ${n == 1 ? 'patient' : 'patients'}',
                                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _patientTile(_Patient p) {
    final checked = _selected.contains(p.id);
    final onPlan = widget.assignedIds.contains(p.id);
    final active = p.status.toLowerCase() == 'active';
    return Material(
      color: checked ? const Color(BrandHex.tintPale) : WorkoutPalette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: checked ? WorkoutPalette.forestGreen : WorkoutPalette.sageBorder,
          width: checked ? 1.4 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('assign_patient_${p.id}'),
        onTap: () => setState(() => checked ? _selected.remove(p.id) : _selected.add(p.id)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 10, 14, 10),
          child: Row(
            children: [
              Checkbox(
                value: checked,
                activeColor: WorkoutPalette.forestGreen,
                onChanged: (v) => setState(() => v == true ? _selected.add(p.id) : _selected.remove(p.id)),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.name,
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: WorkoutPalette.darkText,
                      ),
                    ),
                    if (p.email.isNotEmpty)
                      Text(
                        p.email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14, color: WorkoutPalette.mutedText),
                      ),
                    if (onPlan)
                      const Padding(
                        padding: EdgeInsets.only(top: 2),
                        child: Text(
                          'Already on this plan',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: WorkoutPalette.forestGreen,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (p.status.isNotEmpty) ...[
                const SizedBox(width: 8),
                WorkoutPill(
                  p.status,
                  background: active ? WorkoutPalette.mint : WorkoutPalette.neutralPill,
                  foreground: active ? WorkoutPalette.forestGreen : WorkoutPalette.mutedText,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
