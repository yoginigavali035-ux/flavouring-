import 'package:flutter/material.dart';

import '../meal_plans_helpers.dart';
import '../meal_plans_theme.dart';

typedef AssignPlanSubmitHandler = Future<void> Function(
  String planId,
  List<String> memberIds,
);

/// Searchable bottom sheet for assigning a meal plan to one or more members.
class AssignPlanBottomSheet extends StatefulWidget {
  final Map<String, dynamic> plan;
  final List<dynamic> members;
  final List<dynamic> assignedPlans;
  final AssignPlanSubmitHandler onSubmit;

  const AssignPlanBottomSheet({
    super.key,
    required this.plan,
    required this.members,
    required this.assignedPlans,
    required this.onSubmit,
  });

  @override
  State<AssignPlanBottomSheet> createState() => _AssignPlanBottomSheetState();
}

class _AssignPlanBottomSheetState extends State<AssignPlanBottomSheet> {
  final Set<String> _selectedIds = <String>{};
  String _search = '';
  bool _submitting = false;

  Set<String> get _alreadyAssignedMemberUserIds {
    final out = <String>{};
    for (final ap in widget.assignedPlans) {
      if (ap is! Map) continue;
      final client = ap['member'] ?? ap['clientId'];
      String cid = '';
      if (client is Map) {
        cid = (client['_id'] ?? client['id'] ?? '').toString().trim();
      } else if (client != null) {
        cid = client.toString().trim();
      }
      if (cid.isNotEmpty) out.add(cid);
    }
    return out;
  }

  List<Map<String, dynamic>> get _filteredMembers {
    final q = _search.trim().toLowerCase();
    final list = widget.members
        .whereType<Map>()
        .map((m) => Map<String, dynamic>.from(m))
        .toList();
    if (q.isEmpty) return list;
    return list.where((m) {
      final name = resolveMemberName(m).toLowerCase();
      final email = resolveMemberEmail(m).toLowerCase();
      return name.contains(q) || email.contains(q);
    }).toList();
  }

  Future<void> _handleSubmit() async {
    if (_submitting) return;
    if (_selectedIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select at least one member'),
          backgroundColor: MealPlansTheme.danger,
        ),
      );
      return;
    }

    final planId = (widget.plan['id'] ?? widget.plan['_id'] ?? '').toString();
    setState(() => _submitting = true);
    try {
      await widget.onSubmit(planId, _selectedIds.toList());
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to assign plan: $e'),
            backgroundColor: MealPlansTheme.danger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredMembers;
    final alreadyIds = _alreadyAssignedMemberUserIds;
    final planName = (widget.plan['name'] ?? 'Meal Plan').toString();

    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SafeArea(
        child: FractionallySizedBox(
          heightFactor: 0.90,
          child: Column(
            children: [
              const SizedBox(height: 8),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: MealPlansTheme.sageBorder,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Assign Meal Plan',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: MealPlansTheme.darkText,
                            ),
                          ),
                          Text(
                            planName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: MealPlansTheme.mutedText,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.of(context).pop(false),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: TextField(
                  onChanged: (v) => setState(() => _search = v),
                  decoration: MealPlansTheme.inputDecoration(
                    hintText: 'Search members by name or email',
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      color: MealPlansTheme.mutedText,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '${filtered.length} member${filtered.length == 1 ? '' : 's'}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: MealPlansTheme.mutedText,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: MealPlansTheme.paleSage,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${_selectedIds.length} selected',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: MealPlansTheme.forestGreen,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            Expanded(
              child: filtered.isEmpty
                  ? const Center(
                      child: Text(
                        'No members found',
                        style: TextStyle(color: MealPlansTheme.mutedText),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 6),
                      itemBuilder: (_, i) {
                        final m = filtered[i];
                        final id = resolveMemberIdentity(m);
                        final name = resolveMemberName(m);
                        final email = resolveMemberEmail(m);
                        final isSelected = _selectedIds.contains(id);
                        final alreadyAssigned = alreadyIds.contains(id);

                        return Material(
                          color: isSelected
                              ? MealPlansTheme.paleSage
                              : MealPlansTheme.cardWhite,
                          borderRadius: BorderRadius.circular(12),
                          child: CheckboxListTile(
                            value: isSelected,
                            activeColor: MealPlansTheme.forestGreen,
                            controlAffinity: ListTileControlAffinity.leading,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(
                                color: isSelected
                                    ? MealPlansTheme.forestGreen
                                    : MealPlansTheme.sageBorder,
                              ),
                            ),
                            onChanged: id.isEmpty
                                ? null
                                : (checked) {
                                    setState(() {
                                      if (checked == true) {
                                        _selectedIds.add(id);
                                      } else {
                                        _selectedIds.remove(id);
                                      }
                                    });
                                  },
                            title: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    name,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: MealPlansTheme.darkText,
                                    ),
                                  ),
                                ),
                                if (alreadyAssigned)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: MealPlansTheme.otherBg,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: const Text(
                                      'Assigned',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: MealPlansTheme.otherFg,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            subtitle: email.isNotEmpty
                                ? Text(
                                    email,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: MealPlansTheme.mutedText,
                                    ),
                                  )
                                : null,
                          ),
                        );
                      },
                    ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              decoration: const BoxDecoration(
                color: MealPlansTheme.cardWhite,
                border: Border(
                  top: BorderSide(color: MealPlansTheme.sageBorder),
                ),
              ),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _submitting ? null : _handleSubmit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: MealPlansTheme.forestGreen,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _submitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          'Assign to ${_selectedIds.length} member${_selectedIds.length == 1 ? '' : 's'}',
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
    );
  }
}
