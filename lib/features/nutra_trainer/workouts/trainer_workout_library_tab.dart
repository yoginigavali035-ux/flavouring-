import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import 'dart:io';
import 'package:image_picker/image_picker.dart';
import 'package:dio/dio.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/services/org_features_service.dart';
import 'package:nutraite/core/extensions/string_extension.dart';
import 'package:nutraite/core/providers/auth_provider.dart';
import 'package:provider/provider.dart';
import 'package:nutraite/features/nutra_admin/workout_plans/workout_assign_notifier.dart';

class TrainerWorkoutLibraryTab extends StatefulWidget {
  final VoidCallback? onAssignRequested;
  const TrainerWorkoutLibraryTab({super.key, this.onAssignRequested});

  @override
  State<TrainerWorkoutLibraryTab> createState() => _TrainerWorkoutLibraryTabState();
}

class _TrainerWorkoutLibraryTabState extends State<TrainerWorkoutLibraryTab> {
  static const _teal = Color(BrandHex.staff);

  bool? _featureEnabled;
  bool _isLoading = true;
  List<dynamic> _exercises = [];
  String _searchQuery = '';
  String _selectedBodyPart = 'All';
  String _selectedEquipment = 'All';

  // Filters master lists
  List<String> _bodyParts = ['All', 'Chest', 'Back', 'Legs', 'Shoulders', 'Arms', 'Core', 'Cardio', 'Full Body'];
  List<String> _equipmentList = ['All', 'Barbell', 'Dumbbell', 'Body Only', 'Machine', 'Cable', 'Kettlebell', 'Band', 'Plate'];

  // Bulk Select Mode
  bool _bulkSelectMode = false;
  List<String> _selectedExerciseIds = [];

  // Clients Master for Assignment
  List<dynamic> _members = [];

  @override
  void initState() {
    super.initState();
    _checkFeature();
  }

  Future<void> _checkFeature() async {
    final features = await OrgFeaturesService.getFeatures();
    if (mounted) setState(() => _featureEnabled = features['exerciseLibrary'] ?? true);
    if (_featureEnabled != false) _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    await Future.wait([
      _fetchExercises(),
      _fetchMembers(),
    ]);
    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _fetchExercises() async {
    try {
      final res = await ApiService.get(ApiConstants.gymExercises, queryParams: {'limit': '200'});
      if (res.data['success'] == true || res.data is List) {
        setState(() {
          _exercises = res.data['data'] ?? res.data ?? [];
        });
      }
    } catch (e) {
      debugPrint('Error fetching exercises library: $e');
    }

    // Build dynamic filter lists from API data
    if (_exercises.isNotEmpty) {
      final parts = <String>{'All'};
      final equips = <String>{'All'};
      for (final ex in _exercises) {
        if (ex['bodyPart'] != null) parts.add(ex['bodyPart'].toString());
        if (ex['equipment'] != null) equips.add(ex['equipment'].toString());
      }
      _bodyParts = parts.toList();
      _equipmentList = equips.toList();
    }
  }

  Future<void> _fetchMembers() async {
    try {
      final res = await ApiService.get(ApiConstants.nutraTrainerClients);
      if (res.data['success'] == true && res.data['data'] is List) {
        setState(() => _members = List<dynamic>.from(res.data['data']));
      }
    } catch (_) {}
  }

  List<dynamic> get _filteredExercises {
    return _exercises.where((ex) {
      final matchesSearch = (ex['name'] ?? '').toString().toLowerCase().contains(_searchQuery.toLowerCase());
      final matchesPart = _selectedBodyPart == 'All' || (ex['bodyPart'] ?? '').toString().toLowerCase() == _selectedBodyPart.toLowerCase();
      final matchesEquip = _selectedEquipment == 'All' || (ex['equipment'] ?? '').toString().toLowerCase() == _selectedEquipment.toLowerCase();
      return matchesSearch && matchesPart && matchesEquip;
    }).toList();
  }

  void _toggleBulkSelectMode() {
    setState(() {
      _bulkSelectMode = !_bulkSelectMode;
      if (!_bulkSelectMode) _selectedExerciseIds.clear();
    });
  }

  void _selectAllFiltered() {
    setState(() {
      final ids = _filteredExercises.map((e) => e['_id'].toString()).toList();
      _selectedExerciseIds = ids;
    });
  }

  void _unselectAll() {
    setState(() {
      _selectedExerciseIds.clear();
    });
  }

  void _openCreateModal() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CreateExerciseModal(
        onCreated: (newEx) {
          setState(() {
            _exercises.insert(0, newEx);
          });
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Custom exercise created and added to library!'), backgroundColor: Colors.green));
        },
      ),
    );
  }

  void _openAssignModal() {
    if (_selectedExerciseIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select at least one exercise to assign.')));
      return;
    }

    final selectedExs = _exercises.where((e) => _selectedExerciseIds.contains(e['_id'].toString())).toList();

    showDialog(
      context: context,
      builder: (_) => _AssignBulkModal(
        exercises: selectedExs,
        members: _members,
        onAssign: (selectedMemberIds, templateName) async {
          final routines = {
            'master': selectedExs.map((ex) => {
              'id': ex['_id'],
              'name': ex['name'],
              'sets': ex['defaultSets']?.toString() ?? '3',
              'reps': ex['defaultReps']?.toString() ?? '12',
              'weight': '',
              'rest': ex['defaultRest']?.toString() ?? '60s',
              'video': ex['videoUrl'] ?? '',
              'instructions': ex['description'] ?? '',
              'gifUrl': ex['gifUrl'] ?? '',
            }).toList(),
          };

          final payload = {
            'name': templateName,
            'goal': 'Custom Assigned Workout',
            'level': 'Beginner',
            'duration': '1 Week',
            'daysPerWeek': 1,
            'notes': 'Generated from bulk-selected exercises',
            'sameRoutineForAllDays': true,
            'routines': routines,
            'assignedTo': selectedMemberIds,
          };

          try {
            setState(() => _isLoading = true);
            final res = await ApiService.post(ApiConstants.workoutTemplates, data: payload);
            final createdTmplId = res.data?['data']?['_id'] ?? 'tpl_${DateTime.now().millisecondsSinceEpoch}';

            for (var mId in selectedMemberIds) {
              await ApiService.post(ApiConstants.workoutTemplateAssign(createdTmplId), data: {'memberIds': [mId]});
            }
            await notifyWorkoutPlanAssigned(
              planName: templateName,
              members: workoutMembersByIds(_members, selectedMemberIds.map((e) => e.toString())),
            );

            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Workout successfully assigned to selected clients!'), backgroundColor: Colors.green));
              setState(() {
                _bulkSelectMode = false;
                _selectedExerciseIds.clear();
              });
            }
          } catch (e) {
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error assigning workout: $e')));
          } finally {
            if (mounted) setState(() => _isLoading = false);
          }
        },
      ),
    );
  }

  void _showExerciseDetailsModal(dynamic ex) {
    showDialog(
      context: context,
      builder: (_) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(32)),
        insetPadding: const EdgeInsets.all(20),
        child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(maxHeight: 640),
          padding: const EdgeInsets.all(28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 64, height: 64,
                    decoration: BoxDecoration(color: const Color(BrandHex.staffTint), borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(BrandHex.staffTintStrong))),
                    child: const Icon(Icons.fitness_center_rounded, color: _teal, size: 28),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(ex['name'] ?? 'Exercise', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Color(0xFF0f172a))),
                        const SizedBox(height: 2),
                        Text('${(ex['bodyPart'] ?? 'General').toString().toUpperCase()} • ${(ex['category'] ?? 'Strength').toString().toUpperCase()}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: _teal)),
                      ],
                    ),
                  ),
                  IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded, color: Color(0xFF64748b))),
                ],
              ),
              const SizedBox(height: 24),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (ex['gifUrl'] != null && ex['gifUrl'].toString().isNotEmpty) ...[
                        Container(
                          width: double.infinity,
                          height: 200,
                          decoration: BoxDecoration(color: const Color(0xFFf8fafc), borderRadius: BorderRadius.circular(24), border: Border.all(color: const Color(0xFFe2e8f0))),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(24),
                            child: Image.network(
                              ex['gifUrl'].toString().startsWith('http') ? ex['gifUrl'] : '${ApiConstants.baseUrl}${ex['gifUrl']}',
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => const Center(child: Icon(Icons.ondemand_video_rounded, size: 48, color: Color(0xFF94a3b8))),
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                      ],
                      Row(
                        children: [
                          Expanded(child: _buildParamBox('Target Muscle', ex['target'] ?? 'N/A')),
                          const SizedBox(width: 12),
                          Expanded(child: _buildParamBox('Equipment', ex['equipment'] ?? 'N/A')),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(child: _buildParamBox('Default Sets', '${ex['defaultSets'] ?? 3}')),
                          const SizedBox(width: 12),
                          Expanded(child: _buildParamBox('Default Reps', '${ex['defaultReps'] ?? '10-12'}')),
                        ],
                      ),
                      const SizedBox(height: 24),
                      const Text('EXECUTION GUIDE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF94a3b8), letterSpacing: 1.0)),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(color: const Color(0xFFf8fafc), borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFf1f5f9))),
                        child: Text(ex['description'] ?? 'Detailed execution instructions not specified.', style: const TextStyle(fontSize: 14, color: Color(0xFF334155), height: 1.5)),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildParamBox(String title, String val) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
      decoration: BoxDecoration(color: const Color(BrandHex.staffTint), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(BrandHex.staffTintStrong))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title.toUpperCase(), style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: _teal, letterSpacing: 0.5)),
          const SizedBox(height: 4),
          Text(val, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Color(0xFF0f172a))),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    if (_featureEnabled == null) return const Center(child: CircularProgressIndicator(color: _teal));
    if (_featureEnabled == false) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(color: const Color(0xFFf1f5f9), shape: BoxShape.circle),
                child: const Icon(Icons.lock_outline_rounded, size: 48, color: Color(0xFF94a3b8)),
              ),
              const SizedBox(height: 20),
              const Text('Exercise Library Disabled', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFF1e293b))),
              SizedBox(height: 8),
              Text('This feature has been disabled by your organization administrator.'.t,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: Color(0xFF64748b)),
              ),
            ],
          ),
        ),
      );
    }
    if (_isLoading && _exercises.isEmpty) {
      return const Center(child: CircularProgressIndicator(color: _teal));
    }

    final filtered = _filteredExercises;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header Bar
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Exercise Library', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Color(0xFF0f172a))),
                  const SizedBox(height: 2),
                  Text('${filtered.length} movements matching your criteria', style: const TextStyle(fontSize: 13, color: Color(0xFF64748b))),
                ],
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  OutlinedButton.icon(
                    onPressed: _toggleBulkSelectMode,
                    icon: Icon(_bulkSelectMode ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded, size: 18),
                    label: Text(_bulkSelectMode ? 'Exit Bulk Select' : 'Bulk Select', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      side: BorderSide(color: _bulkSelectMode ? _teal : const Color(0xFFe2e8f0), width: _bulkSelectMode ? 2 : 1),
                      foregroundColor: _bulkSelectMode ? _teal : const Color(0xFF475569),
                      backgroundColor: _bulkSelectMode ? const Color(BrandHex.staffTint) : Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    ),
                  ),
                  if (_bulkSelectMode && _selectedExerciseIds.isNotEmpty)
                    ElevatedButton.icon(
                      onPressed: _openAssignModal,
                      icon: const Icon(Icons.assignment_ind_rounded, size: 18),
                      label: Text('Assign (${_selectedExerciseIds.length})', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _teal,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        elevation: 0,
                      ),
                    ),
                  ElevatedButton.icon(
                    onPressed: _openCreateModal,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Add Exercise', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _teal,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      elevation: 0,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 24),

          // Filters Bar
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(28), border: Border.all(color: const Color(0xFFe2e8f0))),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        onChanged: (v) => setState(() => _searchQuery = v),
                        style: const TextStyle(fontSize: 14, color: Color(0xFF0f172a)),
                        decoration: const InputDecoration(
                          hintText: 'Search movements by name...',
                          hintStyle: TextStyle(color: Color(0xFF94a3b8), fontSize: 14),
                          prefixIcon: Icon(Icons.search_rounded, color: Color(0xFF94a3b8), size: 20),
                          border: InputBorder.none,
                        ),
                      ),
                    ),
                    if (_searchQuery.isNotEmpty || _selectedBodyPart != 'All' || _selectedEquipment != 'All')
                      TextButton.icon(
                        onPressed: () => setState(() {
                          _searchQuery = '';
                          _selectedBodyPart = 'All';
                          _selectedEquipment = 'All';
                        }),
                        icon: const Icon(Icons.refresh_rounded, size: 16),
                        label: const Text('Reset'),
                        style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
                      ),
                  ],
                ),
                const Divider(color: Color(0xFFf1f5f9), height: 16),
                Row(
                  children: [
                    const Text('Body Part:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF64748b))),
                    const SizedBox(width: 12),
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: _bodyParts.map((bp) {
                            bool active = _selectedBodyPart == bp;
                            return Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: Text(bp, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: active ? _teal : const Color(0xFF64748b))),
                                selected: active,
                                onSelected: (v) => setState(() => _selectedBodyPart = bp),
                                selectedColor: const Color(BrandHex.staffTint),
                                backgroundColor: const Color(0xFFf8fafc),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: active ? _teal : const Color(0xFFe2e8f0))),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Text('Equipment:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF64748b))),
                    const SizedBox(width: 12),
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: _equipmentList.map((eq) {
                            bool active = _selectedEquipment == eq;
                            return Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: Text(eq, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: active ? _teal : const Color(0xFF64748b))),
                                selected: active,
                                onSelected: (v) => setState(() => _selectedEquipment = eq),
                                selectedColor: const Color(BrandHex.staffTint),
                                backgroundColor: const Color(0xFFf8fafc),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: active ? _teal : const Color(0xFFe2e8f0))),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (_bulkSelectMode) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              decoration: BoxDecoration(color: const Color(BrandHex.staffTint), borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(BrandHex.staffTintStrong))),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('${_selectedExerciseIds.length} movements selected', style: const TextStyle(fontWeight: FontWeight.w900, color: _teal, fontSize: 14)),
                  Row(
                    children: [
                      TextButton(onPressed: _selectAllFiltered, child: const Text('Select Filtered', style: TextStyle(fontWeight: FontWeight.bold, color: _teal))),
                      const SizedBox(width: 8),
                      TextButton(onPressed: _unselectAll, child: const Text('Clear All', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF64748b)))),
                    ],
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 24),

          // Exercises List
          filtered.isEmpty
              ? Container(
                  padding: const EdgeInsets.all(48),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(32), border: Border.all(color: const Color(0xFFe2e8f0))),
                  child: Center(
                    child: Column(
                      children: [
                        Icon(Icons.fitness_center_rounded, size: 64, color: Colors.grey.shade300),
                        const SizedBox(height: 16),
                        Text(
                          _exercises.isEmpty ? 'Exercise Library Empty' : 'No Movements Match Criteria',
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF64748b)),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _exercises.isEmpty
                              ? 'The exercise library is empty. Add custom exercises using the + button above.'
                              : 'Try adjusting your search query or filters to discover exercises.',
                          style: const TextStyle(fontSize: 13, color: Color(0xFF94a3b8)),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: filtered.length,
                  separatorBuilder: (c, i) => const SizedBox(height: 16),
                  itemBuilder: (context, index) {
                    final ex = filtered[index];
                    final exId = ex['_id'].toString();
                    bool selected = _selectedExerciseIds.contains(exId);

                    return GestureDetector(
                      onTap: () {
                        if (_bulkSelectMode) {
                          setState(() {
                            if (selected) _selectedExerciseIds.remove(exId); else _selectedExerciseIds.add(exId);
                          });
                        } else {
                          _showExerciseDetailsModal(ex);
                        }
                      },
                      child: Container(
                        decoration: BoxDecoration(
                          color: selected ? const Color(BrandHex.staffTint) : Colors.white,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: selected ? _teal : const Color(0xFFe2e8f0), width: selected ? 2 : 1),
                          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 10, offset: const Offset(0, 4))],
                        ),
                        padding: const EdgeInsets.all(20),
                        child: Row(
                          children: [
                            if (_bulkSelectMode) ...[
                              Checkbox(value: selected, activeColor: _teal, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)), onChanged: (v) { setState(() { if (v == true) _selectedExerciseIds.add(exId); else _selectedExerciseIds.remove(exId); }); }),
                              const SizedBox(width: 12),
                            ],
                            Container(
                              width: 64, height: 64,
                              decoration: BoxDecoration(color: const Color(0xFFf8fafc), borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFFe2e8f0))),
                              child: ex['gifUrl'] != null && ex['gifUrl'].toString().isNotEmpty
                                  ? ClipRRect(
                                      borderRadius: BorderRadius.circular(18),
                                      child: Image.network(
                                        ex['gifUrl'].toString().startsWith('http') ? ex['gifUrl'] : '${ApiConstants.baseUrl}${ex['gifUrl']}',
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) => const Icon(Icons.fitness_center_rounded, color: _teal, size: 28),
                                      ),
                                    )
                                  : const Icon(Icons.fitness_center_rounded, color: _teal, size: 28),
                            ),
                            const SizedBox(width: 20),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: const Color(BrandHex.staffTint), borderRadius: BorderRadius.circular(10)), child: Text((ex['bodyPart'] ?? 'General').toString().toUpperCase(), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: _teal))),
                                      const SizedBox(width: 10),
                                      Expanded(child: Text(ex['name'] ?? 'Exercise', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF0f172a)), overflow: TextOverflow.ellipsis)),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 12, runSpacing: 6,
                                    children: [
                                      _buildMiniBadge(Icons.track_changes_rounded, ex['target'] ?? 'Target Muscle'),
                                      _buildMiniBadge(Icons.build_circle_outlined, ex['equipment'] ?? 'Equipment'),
                                      _buildMiniBadge(Icons.repeat_rounded, '${ex['defaultSets'] ?? 3}x${ex['defaultReps'] ?? 12}'),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            if (!_bulkSelectMode)
                              IconButton(icon: const Icon(Icons.arrow_forward_ios_rounded, size: 16, color: Color(0xFF94a3b8)), onPressed: () => _showExerciseDetailsModal(ex)),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ],
      ),
    );
  }

  Widget _buildMiniBadge(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: const Color(0xFF94a3b8)),
        const SizedBox(width: 4),
        Text(text, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF475569))),
      ],
    );
  }
}

class _CreateExerciseModal extends StatefulWidget {
  final Function(Map<String, dynamic>) onCreated;
  const _CreateExerciseModal({required this.onCreated});

  @override
  State<_CreateExerciseModal> createState() => _CreateExerciseModalState();
}

class _CreateExerciseModalState extends State<_CreateExerciseModal> {
  static const _teal = Color(BrandHex.staff);
  final _formKey = GlobalKey<FormState>();

  String _name = '';
  String _category = 'Strength';
  String _bodyPart = 'Chest';
  String _target = '';
  String _equipment = 'Barbell';
  String _description = '';
  String _sets = '3';
  String _reps = '12';
  String _rest = '60s';
  String _videoUrl = '';

  final _picker = ImagePicker();
  File? _gifFile;
  bool _isUploading = false;
  String? _uploadedGifUrl;
  bool _isSaving = false;

  Future<void> _pickGif() async {
    final pickedFile = await _picker.pickImage(source: ImageSource.gallery);
    if (pickedFile != null) {
      setState(() => _gifFile = File(pickedFile.path));
      _uploadGif();
    }
  }

  Future<void> _uploadGif() async {
    if (_gifFile == null) return;
    setState(() => _isUploading = true);
    try {
      final formData = FormData.fromMap({
        'files': await MultipartFile.fromFile(_gifFile!.path, filename: 'exercise.gif'),
      });
      final res = await ApiService.post(ApiConstants.fileUpload, data: formData);
      if (res.data['success'] == true && res.data['files'] != null && res.data['files'].length > 0) {
        setState(() {
          _uploadedGifUrl = res.data['files'][0]['url'];
        });
      }
    } catch (_) {} finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    _formKey.currentState!.save();

    final payload = {
      'name': _name,
      'category': _category,
      'bodyPart': _bodyPart,
      'target': _target,
      'equipment': _equipment,
      'description': _description,
      'defaultSets': int.tryParse(_sets) ?? 3,
      'defaultReps': _reps,
      'defaultRest': _rest,
      'videoUrl': _videoUrl,
      'gifUrl': _uploadedGifUrl ?? '/exercise_gifs/default.gif',
    };

    setState(() => _isSaving = true);
    try {
      final res = await ApiService.post(ApiConstants.gymExercises, data: payload);
      final newEx = res.data?['data'] ?? payload;
      widget.onCreated(newEx);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error creating exercise: $e')));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    return Container(
      height: MediaQuery.of(context).size.height * 0.9,
      decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(32))),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(28),
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFf1f5f9)))),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Create Custom Exercise', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Color(0xFF0f172a))),
                IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded, color: Color(0xFF64748b))),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(28),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildField('Exercise Name', 'e.g. Reverse Grip Lat Pulldown', (v) => _name = v!, isRequired: true),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(child: _buildDropdown('Body Part', ['Chest', 'Back', 'Legs', 'Shoulders', 'Arms', 'Core', 'Full Body'], _bodyPart, (v) => setState(() => _bodyPart = v!))),
                        const SizedBox(width: 16),
                        Expanded(child: _buildDropdown('Category', ['Strength', 'Hypertrophy', 'Isolation', 'Cardio', 'Power'], _category, (v) => setState(() => _category = v!))),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(child: _buildField('Target Muscle', 'e.g. Lower Lats', (v) => _target = v!, isRequired: true)),
                        const SizedBox(width: 16),
                        Expanded(child: _buildDropdown('Equipment', ['Barbell', 'Dumbbell', 'Machine', 'Cable', 'Body Only', 'Kettlebell'], _equipment, (v) => setState(() => _equipment = v!))),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(child: _buildField('Sets', '3', (v) => _sets = v!)),
                        const SizedBox(width: 12),
                        Expanded(child: _buildField('Reps', '12', (v) => _reps = v!)),
                        const SizedBox(width: 12),
                        Expanded(child: _buildField('Rest', '60s', (v) => _rest = v!)),
                      ],
                    ),
                    const SizedBox(height: 20),
                    _buildField('Video URL (Optional)', 'Paste YouTube link...', (v) => _videoUrl = v!),
                    const SizedBox(height: 20),
                    const Text('GIF Demonstration (Optional)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
                    const SizedBox(height: 8),
                    GestureDetector(
                      onTap: _pickGif,
                      child: Container(
                        width: double.infinity,
                        height: 140,
                        decoration: BoxDecoration(color: const Color(0xFFf8fafc), borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFe2e8f0), style: BorderStyle.solid)),
                        child: _gifFile != null
                            ? ClipRRect(borderRadius: BorderRadius.circular(20), child: Image.file(_gifFile!, fit: BoxFit.cover))
                            : Column(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(Icons.cloud_upload_rounded, color: Colors.grey.shade400, size: 36), const SizedBox(height: 8), const Text('Upload Demonstration GIF', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF64748b)))]),
                      ),
                    ),
                    const SizedBox(height: 20),
                    _buildField('Execution Instructions', 'Provide step-by-step form directives...', (v) => _description = v!, maxLines: 3),
                  ],
                ),
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.all(24),
            decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: Color(0xFFf1f5f9)))),
            child: Row(
              children: [
                Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(context), style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16), side: const BorderSide(color: Color(0xFFe2e8f0)), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))), child: const Text('Cancel', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF64748b))))),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _isSaving ? null : _save,
                    style: ElevatedButton.styleFrom(backgroundColor: _teal, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)), elevation: 0),
                    child: _isSaving ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) : const Text('Save Exercise', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildField(String label, String hint, void Function(String?) onSaved, {bool isRequired = false, int maxLines = 1}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
        const SizedBox(height: 8),
        TextFormField(
          onSaved: onSaved,
          maxLines: maxLines,
          style: const TextStyle(fontSize: 14, color: Color(0xFF0f172a), fontWeight: FontWeight.w600),
          decoration: InputDecoration(hintText: hint, hintStyle: const TextStyle(color: Color(0xFF94a3b8), fontWeight: FontWeight.normal), filled: true, fillColor: const Color(0xFFf8fafc), border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none), enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Color(0xFFe2e8f0))), focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: _teal, width: 2)), contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16)),
          validator: isRequired ? (v) => v == null || v.isEmpty ? 'This field is required' : null : null,
        ),
      ],
    );
  }

  Widget _buildDropdown(String label, List<String> items, String value, void Function(String?) onChanged) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          value: value,
          onChanged: onChanged,
          icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Color(0xFF64748b)),
          style: const TextStyle(fontSize: 14, color: Color(0xFF0f172a), fontWeight: FontWeight.w600),
          decoration: InputDecoration(filled: true, fillColor: const Color(0xFFf8fafc), border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none), enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Color(0xFFe2e8f0))), focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: _teal, width: 2)), contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16)),
          items: items.map((i) => DropdownMenuItem(value: i, child: Text(i))).toList(),
        ),
      ],
    );
  }
}

class _AssignBulkModal extends StatefulWidget {
  final List<dynamic> exercises;
  final List<dynamic> members;
  final Function(List<String>, String) onAssign;
  const _AssignBulkModal({required this.exercises, required this.members, required this.onAssign});

  @override
  State<_AssignBulkModal> createState() => _AssignBulkModalState();
}

class _AssignBulkModalState extends State<_AssignBulkModal> {
  static const _teal = Color(BrandHex.staff);
  final List<String> _selectedIds = [];
  String _search = '';
  String _templateName = 'Custom Plan - ${DateTime.now().month}/${DateTime.now().day}';

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    final filtered = widget.members.where((m) {
      return (m['name'] ?? m['fullName'] ?? '').toString().toLowerCase().contains(_search.toLowerCase());
    }).toList();

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(32)),
      insetPadding: const EdgeInsets.all(20),
      child: Container(
        width: double.infinity,
        constraints: const BoxConstraints(maxHeight: 680),
        padding: const EdgeInsets.all(28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Assign Bulk Workout', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Color(0xFF0f172a))),
                      const SizedBox(height: 2),
                      Text('${widget.exercises.length} exercises selected', style: const TextStyle(fontSize: 13, color: _teal, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
                IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded, color: Color(0xFF64748b))),
              ],
            ),
            const SizedBox(height: 20),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Workout Name', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF64748b))),
                const SizedBox(height: 6),
                TextField(
                  onChanged: (v) => _templateName = v,
                  controller: TextEditingController(text: _templateName),
                  style: const TextStyle(fontSize: 14, color: Color(0xFF0f172a), fontWeight: FontWeight.bold),
                  decoration: InputDecoration(filled: true, fillColor: const Color(0xFFf8fafc), border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none), contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14)),
                ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              onChanged: (v) => setState(() => _search = v),
              style: const TextStyle(fontSize: 14, color: Color(0xFF0f172a)),
              decoration: InputDecoration(hintText: 'Search your clients...', hintStyle: const TextStyle(color: Color(0xFF94a3b8)), prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFF94a3b8)), filled: true, fillColor: const Color(0xFFf8fafc), border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none)),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: filtered.isEmpty
                  ? Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      const Icon(Icons.people_outline_rounded, size: 40, color: Color(0xFFcbd5e1)),
                      const SizedBox(height: 8),
                      Text(
                        widget.members.isEmpty ? 'No clients assigned' : 'No clients match search',
                        style: const TextStyle(color: Color(0xFF94a3b8), fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                    ]))
                  : ListView.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (c, i) => const Divider(color: Color(0xFFf1f5f9)),
                      itemBuilder: (context, index) {
                        final m = filtered[index];
                        final mId = m['_id']?.toString() ?? m['id']?.toString() ?? '';
                        bool selected = _selectedIds.contains(mId);
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Container(width: 44, height: 44, decoration: BoxDecoration(color: const Color(BrandHex.staffTint), borderRadius: BorderRadius.circular(14)), child: Center(child: Text((m['name'] ?? 'C')[0].toUpperCase(), style: const TextStyle(fontWeight: FontWeight.bold, color: _teal, fontSize: 18)))),
                          title: Text(m['name'] ?? m['fullName'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0f172a))),
                          subtitle: Text(m['email'] ?? '', style: const TextStyle(fontSize: 12, color: Color(0xFF64748b))),
                          trailing: Checkbox(value: selected, activeColor: _teal, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)), onChanged: (v) { setState(() { if (v == true) _selectedIds.add(mId); else _selectedIds.remove(mId); }); }),
                          onTap: () { setState(() { if (selected) _selectedIds.remove(mId); else _selectedIds.add(mId); }); },
                        );
                      },
                    ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(context), style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16), side: const BorderSide(color: Color(0xFFe2e8f0)), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))), child: const Text('Cancel', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF64748b))))),
                const SizedBox(width: 12),
                Expanded(child: ElevatedButton(onPressed: _selectedIds.isEmpty ? null : () { widget.onAssign(_selectedIds, _templateName); Navigator.pop(context); }, style: ElevatedButton.styleFrom(backgroundColor: _teal, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)), elevation: 0), child: Text('Assign (${_selectedIds.length})', style: const TextStyle(fontWeight: FontWeight.bold)))),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
