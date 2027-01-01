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

class TrainerWorkoutPlansTab extends StatefulWidget {
  const TrainerWorkoutPlansTab({super.key});

  @override
  State<TrainerWorkoutPlansTab> createState() => _TrainerWorkoutPlansTabState();
}

class _TrainerWorkoutPlansTabState extends State<TrainerWorkoutPlansTab> {
  static const _teal = Color(BrandHex.staff);

  bool? _featureEnabled;
  // View State: 'library' or 'create'
  String _view = 'library';
  int _activeStep = 1;
  bool _isLoading = true;
  bool _isGridMode = true;

  // Template Library State
  List<dynamic> _templates = [];
  int _tplPage = 1;
  int _tplTotalPages = 1;
  String _searchQuery = '';
  String _levelFilter = '';

  // Form State
  final _formKey = GlobalKey<FormState>();
  String _templateName = '';
  String _selectedGoal = '';
  String _customGoal = '';
  String _experienceLevel = 'Beginner';
  String _duration = '4 Weeks';
  String _customDuration = '';
  int _totalDays = 30;
  List<String> _activeDays = [];
  bool _sameRoutineForAllDays = true;
  String _notes = '';
  String _description = '';
  Map<String, List<dynamic>> _routines = {};
  String _activeDayTab = 'Mon';

  // Master Data
  List<dynamic> _exercises = [];
  List<dynamic> _orgGoals = [];
  List<dynamic> _members = [];

  // Editing state
  dynamic _editingTemplate;

  final List<Map<String, String>> _dayOptions = [
    {'full': 'Monday', 'short': 'Mon'},
    {'full': 'Tuesday', 'short': 'Tue'},
    {'full': 'Wednesday', 'short': 'Wed'},
    {'full': 'Thursday', 'short': 'Thu'},
    {'full': 'Friday', 'short': 'Fri'},
    {'full': 'Saturday', 'short': 'Sat'},
    {'full': 'Sunday', 'short': 'Sun'},
  ];

  @override
  void initState() {
    super.initState();
    _checkFeature();
  }

  Future<void> _checkFeature() async {
    final features = await OrgFeaturesService.getFeatures();
    if (mounted) setState(() => _featureEnabled = features['defaultWorkoutPlans'] ?? true);
    if (_featureEnabled != false) _loadAllData();
  }

  Future<void> _loadAllData() async {
    setState(() => _isLoading = true);
    await Future.wait([
      _fetchTemplates(),
      _fetchExercises(),
      _fetchOrgGoals(),
      _fetchMembers(),
    ]);
    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _fetchTemplates() async {
    try {
      final queryParams = {
        'page': _tplPage.toString(),
        'limit': '9',
        if (_searchQuery.isNotEmpty) 'search': _searchQuery,
        if (_levelFilter.isNotEmpty) 'level': _levelFilter,
      };
      final res = await ApiService.get(ApiConstants.workoutTemplates, queryParams: queryParams);
      if (res.data['success'] == true) {
        final rawData = res.data['data'] ?? res.data['templates'] ?? [];
        setState(() {
          _templates = rawData is List ? rawData : [];
          _tplTotalPages = res.data['totalPages'] ??
              res.data['pagination']?['totalPages'] ?? 1;
        });
      } else if (res.data is List) {
        setState(() => _templates = res.data);
      }
    } catch (e) {
      debugPrint('Error fetching templates: $e');
    }
  }

  Future<void> _fetchExercises() async {
    try {
      final res = await ApiService.get(ApiConstants.gymExercises, queryParams: {'limit': '200'});
      setState(() {
        _exercises = res.data['data'] ?? res.data ?? [];
      });
    } catch (e) {
      debugPrint('Error fetching exercises: $e');
    }
  }

  Future<void> _fetchOrgGoals() async {
    try {
      dynamic res;
      try {
        res = await ApiService.get(ApiConstants.nutraPlanGoals);
      } catch (_) {
        res = await ApiService.get(ApiConstants.nutraPlanGoalsAdmin);
      }
      if (res.data['success'] == true) {
        final data = res.data['data'] ?? res.data['goals'] ?? [];
        if (data is List && data.isNotEmpty) {
          setState(() => _orgGoals = data);
          return;
        }
      }
    } catch (e) {
      debugPrint('Error fetching goals: $e');
    }
    // Default goals when API is unavailable
    setState(() => _orgGoals = [
      {'value': 'weight_loss', 'name': 'Weight Loss'},
      {'value': 'muscle_gain', 'name': 'Muscle Gain'},
      {'value': 'maintenance', 'name': 'Maintenance'},
      {'value': 'general_fitness', 'name': 'General Fitness'},
      {'value': 'endurance', 'name': 'Endurance'},
      {'value': 'body_recomposition', 'name': 'Body Recomposition'},
    ]);
  }

  Future<void> _fetchMembers() async {
    try {
      final res = await ApiService.get(ApiConstants.nutraTrainerClients);
      final rawData = res.data['data'] ?? res.data['clients'] ?? res.data;
      setState(() {
        _members = rawData is List ? rawData : [];
      });
    } catch (e) {
      debugPrint('Error fetching trainer clients: $e');
    }
  }

  void _resetForm() {
    setState(() {
      _templateName = '';
      _selectedGoal = '';
      _customGoal = '';
      _experienceLevel = 'Beginner';
      _duration = '4 Weeks';
      _customDuration = '';
      _totalDays = 30;
      _activeDays = [];
      _sameRoutineForAllDays = true;
      _notes = '';
      _description = '';
      _routines = {};
      _activeStep = 1;
      _editingTemplate = null;
      _view = 'library';
    });
  }

  void _startCreate() {
    _resetForm();
    setState(() {
      _view = 'create';
    });
  }

  Future<void> _editTemplate(dynamic template) async {
    dynamic fullTemplate = template;
    try {
      setState(() => _isLoading = true);
      final res = await ApiService.get(ApiConstants.workoutTemplateDetails(template['_id']));
      if (res.data['success'] == true) {
        fullTemplate = res.data['data'];
      }
    } catch (e) {
      debugPrint('Error fetching full template for edit: $e');
    } finally {
      setState(() => _isLoading = false);
    }

    setState(() {
      _editingTemplate = fullTemplate;
      _templateName = fullTemplate['name'] ?? '';
      _selectedGoal = fullTemplate['goal'] ?? '';

      bool isKnown = _orgGoals.any((g) => g['name'] == _selectedGoal);
      if (!isKnown && _selectedGoal.isNotEmpty) {
        _customGoal = _selectedGoal;
        _selectedGoal = 'Custom';
      }

      _experienceLevel = fullTemplate['level'] ?? 'Beginner';
      _duration = fullTemplate['duration'] ?? '4 Weeks';

      if (!['4 Weeks', '8 Weeks', '12 Weeks'].contains(_duration)) {
        _customDuration = _duration;
        _duration = 'Custom';
      }

      _totalDays = fullTemplate['totalDays'] ?? 30;
      _activeDays = List<String>.from(fullTemplate['activeDays'] ?? []);
      _sameRoutineForAllDays = fullTemplate['sameRoutineForAllDays'] ?? false;
      _description = fullTemplate['description'] ?? '';
      _notes = fullTemplate['notes'] ?? '';

      // Normalize routines
      final Map<String, dynamic> rawRoutines = fullTemplate['routines'] ?? {};
      _routines = {};

      if (_sameRoutineForAllDays) {
        List<dynamic> masterList = [];
        if (rawRoutines.containsKey('master')) {
          masterList = List<dynamic>.from(rawRoutines['master'] ?? []);
        } else {
          for (var v in rawRoutines.values) {
            if (v is List && v.isNotEmpty) {
              masterList = List<dynamic>.from(v);
              break;
            }
          }
        }
        _routines['master'] = masterList;
      } else {
        final dayOrder = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
        for (var day in dayOrder) {
          final dayNumber = (dayOrder.indexOf(day) + 1).toString();
          final shortKey = day.toLowerCase();

          List<dynamic> list = [];
          if (rawRoutines.containsKey(day)) {
            list = List<dynamic>.from(rawRoutines[day] ?? []);
          } else if (rawRoutines.containsKey(shortKey)) {
            list = List<dynamic>.from(rawRoutines[shortKey] ?? []);
          } else if (rawRoutines.containsKey(dayNumber)) {
            list = List<dynamic>.from(rawRoutines[dayNumber] ?? []);
          } else if (rawRoutines.containsKey(int.tryParse(dayNumber) ?? -1)) {
            list = List<dynamic>.from(rawRoutines[int.tryParse(dayNumber) ?? -1] ?? []);
          }

          if (list.isNotEmpty) {
            _routines[day] = list;
          }
        }
        rawRoutines.forEach((key, value) {
          final strKey = key.toString();
          if (!_routines.containsKey(strKey) && dayOrder.indexWhere((d) => d == strKey || d.toLowerCase() == strKey) == -1) {
            _routines[strKey] = List<dynamic>.from(value ?? []);
          }
        });
      }

      _activeDayTab = _sameRoutineForAllDays ? 'master' : (_activeDays.isNotEmpty ? _activeDays[0] : 'Mon');
      _view = 'create';
      _activeStep = 1;
    });
  }

  Future<void> _saveTemplate() async {
    final goal = _selectedGoal == 'Custom' ? _customGoal : _selectedGoal;
    final dur = _duration == 'Custom' ? _customDuration : _duration;

    final payload = {
      'name': _templateName,
      'goal': goal,
      'level': _experienceLevel,
      'duration': dur,
      'totalDays': _totalDays,
      'activeDays': _activeDays,
      'daysPerWeek': _activeDays.length,
      'notes': _notes,
      'description': _description,
      'sameRoutineForAllDays': _sameRoutineForAllDays,
      'routines': _routines,
    };

    try {
      setState(() => _isLoading = true);
      if (_editingTemplate != null && _editingTemplate['_id'] != null) {
        await ApiService.put(ApiConstants.workoutTemplateDetails(_editingTemplate['_id']), data: payload);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Template updated successfully'), backgroundColor: Colors.green));
      } else {
        await ApiService.post(ApiConstants.workoutTemplates, data: payload);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Template created successfully'), backgroundColor: Colors.green));
      }
      _resetForm();
      await _fetchTemplates();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error saving template: $e')));
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _deleteTemplate(dynamic template) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('Delete Template', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0f172a))),
        content: Text('Are you sure you want to delete "${template['name']}"?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel', style: TextStyle(color: Color(0xFF64748b)))),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        await ApiService.delete(ApiConstants.workoutTemplateDetails(template['_id']));
        setState(() {
          _templates.removeWhere((t) => t['_id'] == template['_id']);
        });
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Template deleted successfully!'), backgroundColor: Colors.green));
      } catch (e) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error deleting template: $e')));
      }
    }
  }

  int _getExerciseCount(Map<String, dynamic>? routines) {
    if (routines == null) return 0;
    int count = 0;
    routines.values.forEach((v) {
      if (v is List) count += v.length;
    });
    return count;
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    if (_featureEnabled == null) return const Center(child: CircularProgressIndicator(color: _teal));
    if (_featureEnabled == false) return _buildFeatureDisabled('Default Workout Plans');
    if (_isLoading && _templates.isEmpty) return const Center(child: CircularProgressIndicator(color: _teal));
    return _view == 'library' ? _buildLibraryView() : _buildCreateView();
  }

  Widget _buildFeatureDisabled(String name) {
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
            Text('$name Disabled', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFF1e293b))),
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

  Widget _buildLibraryView() {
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
                  const Text('Workout Templates', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Color(0xFF0f172a))),
                  const SizedBox(height: 2),
                  Text('${_templates.length} templates available for client assignment', style: const TextStyle(fontSize: 13, color: Color(0xFF64748b))),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFe2e8f0))),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: Icon(Icons.grid_view_rounded, size: 20, color: _isGridMode ? _teal : const Color(0xFF94a3b8)),
                          onPressed: () => setState(() => _isGridMode = true),
                        ),
                        IconButton(
                          icon: Icon(Icons.view_list_rounded, size: 20, color: !_isGridMode ? _teal : const Color(0xFF94a3b8)),
                          onPressed: () => setState(() => _isGridMode = false),
                        ),
                      ],
                    ),
                  ),
                  ElevatedButton.icon(
                    onPressed: _startCreate,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Create Plan', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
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
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), border: Border.all(color: const Color(0xFFe2e8f0))),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    onChanged: (v) {
                      setState(() => _searchQuery = v);
                      _fetchTemplates();
                    },
                    style: const TextStyle(fontSize: 14, color: Color(0xFF0f172a)),
                    decoration: const InputDecoration(
                      hintText: 'Search workout plans...',
                      hintStyle: TextStyle(color: Color(0xFF94a3b8), fontSize: 14),
                      prefixIcon: Icon(Icons.search_rounded, color: Color(0xFF94a3b8), size: 20),
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
                Container(width: 1, height: 28, color: const Color(0xFFe2e8f0), margin: const EdgeInsets.symmetric(horizontal: 12)),
                DropdownButton<String>(
                  value: _levelFilter.isEmpty ? null : _levelFilter,
                  underline: const SizedBox(),
                  icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Color(0xFF64748b)),
                  hint: const Text('All Levels', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF64748b))),
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF0f172a)),
                  items: ['Beginner', 'Intermediate', 'Advanced'].map((l) => DropdownMenuItem(value: l, child: Text(l))).toList(),
                  onChanged: (v) {
                    setState(() => _levelFilter = v ?? '');
                    _fetchTemplates();
                  },
                ),
                if (_searchQuery.isNotEmpty || _levelFilter.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: Colors.redAccent, size: 20),
                    tooltip: 'Clear Filters',
                    onPressed: () {
                      setState(() {
                        _searchQuery = '';
                        _levelFilter = '';
                      });
                      _fetchTemplates();
                    },
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 24),

          // Templates Grid/List
          _templates.isEmpty
              ? Container(
                  padding: const EdgeInsets.all(48),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(32), border: Border.all(color: const Color(0xFFe2e8f0))),
                  child: Center(
                    child: Column(
                      children: [
                        Icon(Icons.fitness_center_rounded, size: 64, color: Colors.grey.shade300),
                        const SizedBox(height: 16),
                        const Text('No Workout Templates Found', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF64748b))),
                        const SizedBox(height: 8),
                        const Text('Create your first professional workout template to assign to your clients.', style: TextStyle(fontSize: 13, color: Color(0xFF94a3b8)), textAlign: TextAlign.center),
                      ],
                    ),
                  ),
                )
              : _isGridMode
                  ? GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                        maxCrossAxisExtent: 380,
                        mainAxisExtent: 280,
                        crossAxisSpacing: 20,
                        mainAxisSpacing: 20,
                      ),
                      itemCount: _templates.length,
                      itemBuilder: (context, index) => _buildGridCard(_templates[index]),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _templates.length,
                      separatorBuilder: (c, i) => const SizedBox(height: 16),
                      itemBuilder: (context, index) => _buildListCard(_templates[index]),
                    ),
        ],
      ),
    );
  }

  Widget _buildGridCard(dynamic template) {
    final int exCount = _getExerciseCount(template['routines'] as Map<String, dynamic>? ?? {});
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: const Color(0xFFe2e8f0)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: const Color(BrandHex.staffTint), borderRadius: BorderRadius.circular(10)),
                child: Text((template['goal'] ?? 'General').toString().toUpperCase(), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: _teal)),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.edit_rounded, size: 18, color: Color(0xFF64748b)),
                    tooltip: 'Edit Plan',
                    constraints: const BoxConstraints(),
                    padding: const EdgeInsets.all(4),
                    onPressed: () => _editTemplate(template),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_rounded, size: 18, color: Colors.redAccent),
                    tooltip: 'Delete Plan',
                    constraints: const BoxConstraints(),
                    padding: const EdgeInsets.all(4),
                    onPressed: () => _deleteTemplate(template),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(template['name'] ?? 'Workout Plan', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF0f172a)), maxLines: 2, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 8),
                Text(template['description'] ?? 'Personalized client protocol', style: const TextStyle(fontSize: 12, color: Color(0xFF64748b)), maxLines: 2, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          const Divider(color: Color(0xFFf1f5f9)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8, runSpacing: 4,
            children: [
              _buildMetricBadge(Icons.timer_rounded, template['duration'] ?? '4 Weeks'),
              _buildMetricBadge(Icons.fitness_center_rounded, '$exCount Ex'),
              _buildMetricBadge(Icons.bar_chart_rounded, template['level'] ?? 'Beginner'),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _showPreviewModal(template),
                  style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 12), side: const BorderSide(color: Color(0xFFe2e8f0)), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                  child: const Text('Preview', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF475569))),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton(
                  onPressed: () => _showAssignModal(template),
                  style: ElevatedButton.styleFrom(backgroundColor: _teal, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), elevation: 0),
                  child: const Text('Assign', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildListCard(dynamic template) {
    final int exCount = _getExerciseCount(template['routines'] as Map<String, dynamic>? ?? {});
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFe2e8f0)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 60, height: 60,
                decoration: BoxDecoration(color: const Color(BrandHex.staffTint), borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(BrandHex.staffTintStrong))),
                child: const Icon(Icons.fitness_center_rounded, color: _teal, size: 28),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: const Color(BrandHex.staffTint), borderRadius: BorderRadius.circular(10)), child: Text((template['goal'] ?? 'General').toString().toUpperCase(), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: _teal))),
                    const SizedBox(height: 6),
                    Text(template['name'] ?? 'Workout Plan', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF0f172a))),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12, runSpacing: 6,
            children: [
              _buildMetricBadge(Icons.timer_rounded, template['duration'] ?? '4 Weeks'),
              _buildMetricBadge(Icons.fitness_center_rounded, '$exCount Exercises'),
              _buildMetricBadge(Icons.bar_chart_rounded, template['level'] ?? 'Beginner'),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(color: Color(0xFFf1f5f9)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10, runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  OutlinedButton(
                    onPressed: () => _showPreviewModal(template),
                    style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12), side: const BorderSide(color: Color(0xFFe2e8f0)), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                    child: const Text('Preview', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF475569))),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton(
                    onPressed: () => _showAssignModal(template),
                    style: ElevatedButton.styleFrom(backgroundColor: _teal, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), elevation: 0),
                    child: const Text('Assign', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(icon: const Icon(Icons.edit_rounded, color: Color(0xFF64748b)), tooltip: 'Edit', onPressed: () => _editTemplate(template)),
                  IconButton(icon: const Icon(Icons.delete_rounded, color: Colors.redAccent), tooltip: 'Delete', onPressed: () => _deleteTemplate(template)),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMetricBadge(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: const Color(0xFF94a3b8)),
        const SizedBox(width: 6),
        Text(text, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF475569))),
      ],
    );
  }

  // CREATE VIEW WIZARD
  Widget _buildCreateView() {
    return Column(
      children: [
        _buildWizardHeader(),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: _activeStep == 1 ? _buildStep1() : (_activeStep == 2 ? _buildStep2() : _buildStep3()),
          ),
        ),
        _buildWizardFooter(),
      ],
    );
  }

  Widget _buildWizardHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 24),
      decoration: BoxDecoration(color: Colors.white, border: Border(bottom: BorderSide(color: Colors.grey.shade100))),
      child: Row(
        children: [
          IconButton(onPressed: _resetForm, icon: const Icon(Icons.arrow_back_rounded, color: Color(0xFF0f172a))),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_editingTemplate != null ? 'Edit Workout Plan' : 'New Workout Plan', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 20, color: Color(0xFF0f172a))),
                const SizedBox(height: 2),
                const Text('Design custom master protocol for your clients', style: TextStyle(fontSize: 12, color: Color(0xFF64748b))),
              ],
            ),
          ),
          Row(
            children: [1, 2, 3].map((s) {
              bool active = _activeStep == s;
              bool done = _activeStep > s;
              return Container(
                margin: const EdgeInsets.only(left: 10),
                width: 32, height: 32,
                decoration: BoxDecoration(
                  color: active ? _teal : (done ? const Color(BrandHex.staffTint) : Colors.white),
                  border: Border.all(color: active || done ? _teal : const Color(0xFFe2e8f0), width: 2),
                  shape: BoxShape.circle,
                ),
                child: Center(child: done ? const Icon(Icons.check_rounded, size: 16, color: _teal) : Text('$s', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: active ? Colors.white : const Color(0xFF94a3b8)))),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildWizardFooter() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: Colors.grey.shade100))),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          if (_activeStep > 1)
            OutlinedButton.icon(
              onPressed: () => setState(() => _activeStep--),
              icon: const Icon(Icons.arrow_back_rounded, size: 16),
              label: const Text('Back'),
              style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14), side: const BorderSide(color: Color(0xFFe2e8f0)), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
            )
          else
            const SizedBox(),
          ElevatedButton.icon(
            onPressed: () {
              if (_activeStep == 1 && !_formKey.currentState!.validate()) return;
              if (_activeStep < 3) {
                setState(() => _activeStep++);
              } else {
                _saveTemplate();
              }
            },
            icon: Icon(_activeStep == 3 ? Icons.check_circle_rounded : Icons.arrow_forward_rounded, size: 18),
            label: Text(_activeStep == 3 ? 'Save & Publish Plan' : 'Proceed to Step ${_activeStep + 1}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
            style: ElevatedButton.styleFrom(backgroundColor: _teal, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)), elevation: 0),
          ),
        ],
      ),
    );
  }

  Widget _buildStep1() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildTextField('Plan Name', 'e.g. 12-Week Ultimate Transformation', (v) => _templateName = v, initial: _templateName),
          const SizedBox(height: 20),
          const Text('Primary Target Goal', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            isExpanded: true,
            value: (_selectedGoal.isEmpty || (!_orgGoals.any((g) => g['name'].toString() == _selectedGoal) && _selectedGoal != 'Custom')) ? null : _selectedGoal,
            style: const TextStyle(fontSize: 14, color: Color(0xFF0f172a), fontWeight: FontWeight.w600),
            icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Color(0xFF64748b)),
            items: [..._orgGoals.map((g) => DropdownMenuItem(value: g['name'].toString(), child: Text(g['name'].toString()))), const DropdownMenuItem(value: 'Custom', child: Text('Custom Goal'))],
            onChanged: (v) => setState(() => _selectedGoal = v ?? ''),
            decoration: _inputDecoration('Select Primary Goal'),
            validator: (v) => v == null || v.isEmpty ? 'Please select a goal' : null,
          ),
          if (_selectedGoal == 'Custom') ...[
            const SizedBox(height: 16),
            _buildTextField('Custom Goal Name', 'Enter your specific goal', (v) => _customGoal = v, initial: _customGoal),
          ],
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Experience Level', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      value: _experienceLevel,
                      style: const TextStyle(fontSize: 14, color: Color(0xFF0f172a), fontWeight: FontWeight.w600),
                      icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Color(0xFF64748b)),
                      items: ['Beginner', 'Intermediate', 'Advanced'].map((l) => DropdownMenuItem(value: l, child: Text(l))).toList(),
                      onChanged: (v) => setState(() => _experienceLevel = v ?? 'Beginner'),
                      decoration: _inputDecoration('Select Level'),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Plan Duration', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      value: _duration,
                      style: const TextStyle(fontSize: 14, color: Color(0xFF0f172a), fontWeight: FontWeight.w600),
                      icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Color(0xFF64748b)),
                      items: ['4 Weeks', '8 Weeks', '12 Weeks', 'Custom'].map((d) => DropdownMenuItem(value: d, child: Text(d))).toList(),
                      onChanged: (v) => setState(() => _duration = v ?? '4 Weeks'),
                      decoration: _inputDecoration('Select Duration'),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (_duration == 'Custom') ...[
            const SizedBox(height: 16),
            _buildTextField('Custom Duration', 'e.g. 6 Months', (v) => _customDuration = v, initial: _customDuration),
          ],
          const SizedBox(height: 20),
          _buildTextField('Validity Days (Total Span)', '30', (v) => _totalDays = int.tryParse(v) ?? 30, initial: _totalDays.toString(), isNumber: true),
          const SizedBox(height: 28),
          const Text('SELECT TRAINING DAYS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF94a3b8), letterSpacing: 1.0)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: _dayOptions.map((d) {
              bool selected = _activeDays.contains(d['short']);
              return FilterChip(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                label: Text(d['full']!, style: TextStyle(fontWeight: FontWeight.bold, color: selected ? _teal : const Color(0xFF475569))),
                selected: selected,
                onSelected: (v) {
                  setState(() {
                    if (v) {
                      _activeDays.add(d['short']!);
                    } else {
                      _activeDays.remove(d['short']!);
                    }
                  });
                },
                backgroundColor: Colors.white,
                selectedColor: const Color(BrandHex.staffTint),
                checkmarkColor: _teal,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: selected ? _teal : const Color(0xFFe2e8f0))),
              );
            }).toList(),
          ),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: const Color(0xFFf8fafc), borderRadius: BorderRadius.circular(24), border: Border.all(color: const Color(0xFFf1f5f9))),
            child: SwitchListTile(
              title: const Text('Same Routine for All Days', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF0f172a))),
              subtitle: const Text('Apply identical exercise sequences across all selected training days.', style: TextStyle(fontSize: 13, color: Color(0xFF64748b))),
              value: _sameRoutineForAllDays,
              onChanged: (v) => setState(() => _sameRoutineForAllDays = v),
              activeColor: _teal,
              contentPadding: EdgeInsets.zero,
            ),
          ),
          const SizedBox(height: 24),
          _buildTextField('Description', 'Provide a comprehensive overview of this workout plan...', (v) => _description = v, initial: _description, maxLines: 3),
          const SizedBox(height: 20),
          _buildTextField('Trainer Notes & Directives', 'Add nutrition tips, warm-up routines, or safety instructions...', (v) => _notes = v, initial: _notes, maxLines: 3),
        ],
      ),
    );
  }

  Widget _buildStep2() {
    List<String> daysToBuild = _sameRoutineForAllDays ? ['master'] : (_activeDays.isEmpty ? ['Mon'] : _activeDays);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: daysToBuild.map((dayKey) {
        String label = dayKey == 'master' ? 'Global Master Routine' : 'Day ${daysToBuild.indexOf(dayKey) + 1} • $dayKey';
        final exercises = _routines[dayKey] ?? [];

        return Container(
          margin: const EdgeInsets.only(bottom: 28),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(32), border: Border.all(color: const Color(0xFFe2e8f0)), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 10, offset: const Offset(0, 4))]),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(24),
                child: Row(
                  children: [
                    Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: const Color(BrandHex.staffTint), borderRadius: BorderRadius.circular(16)), child: const Icon(Icons.fitness_center_rounded, color: _teal, size: 24)),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(label, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: Color(0xFF0f172a))),
                          const SizedBox(height: 2),
                          Text(dayKey == 'master' ? 'Exercises applied to every scheduled workout day' : 'Exercises configured for this specific day', style: const TextStyle(fontSize: 12, color: Color(0xFF64748b))),
                        ],
                      ),
                    ),
                    Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), decoration: BoxDecoration(color: const Color(0xFFf8fafc), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFe2e8f0))), child: Text('${exercises.length} Exercises', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: _teal))),
                  ],
                ),
              ),
              const Divider(color: Color(0xFFf1f5f9), height: 1),
              if (exercises.isEmpty)
                Padding(padding: const EdgeInsets.all(36), child: Center(child: Text('No exercises added to this routine yet.', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.grey.shade400))))
              else
                ...exercises.asMap().entries.map((entry) => _buildExerciseRow(entry.value, entry.key, dayKey)),
              Padding(
                padding: const EdgeInsets.all(24),
                child: OutlinedButton.icon(
                  onPressed: () => _showExercisePicker(dayKey),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Add Exercise to Routine', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  style: OutlinedButton.styleFrom(minimumSize: const Size(double.infinity, 54), side: const BorderSide(color: _teal, width: 1.5), foregroundColor: _teal, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildExerciseRow(dynamic ex, int index, String targetDayKey) {
    String? gifUrl = ex['gifUrl'];
    if (gifUrl == null || gifUrl.isEmpty) {
      gifUrl = _getFallbackGif(ex['name'] ?? '');
    } else if (!gifUrl.startsWith('http')) {
      gifUrl = '${ApiConstants.baseUrl}$gifUrl';
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFf1f5f9)))),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 60, height: 60,
            decoration: BoxDecoration(color: const Color(0xFFf8fafc), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFe2e8f0))),
            child: gifUrl.isNotEmpty
                ? ClipRRect(borderRadius: BorderRadius.circular(16), child: Image.network(gifUrl, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.fitness_center_rounded, color: Color(0xFF94a3b8))))
                : const Icon(Icons.fitness_center_rounded, color: Color(0xFF94a3b8), size: 28),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(ex['name'] ?? 'Exercise', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF0f172a))),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  children: [
                    _buildMiniBadge(Icons.reorder_rounded, '${ex['sets'] ?? 3} Sets'),
                    _buildMiniBadge(Icons.repeat_rounded, '${ex['reps'] ?? 12} Reps'),
                    if (ex['weight']?.toString().isNotEmpty == true) _buildMiniBadge(Icons.fitness_center_rounded, '${ex['weight']} kg'),
                    if (ex['rest']?.toString().isNotEmpty == true) _buildMiniBadge(Icons.timer_outlined, ex['rest']),
                  ],
                ),
                if (ex['instructions']?.toString().isNotEmpty == true)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(ex['instructions'], maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: Color(0xFF64748b))),
                  ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
            tooltip: 'Remove',
            onPressed: () {
              setState(() {
                _routines[targetDayKey]!.removeAt(index);
              });
            },
          ),
        ],
      ),
    );
  }

  Widget _buildMiniBadge(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: const Color(BrandHex.staffTint), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(BrandHex.staffTintStrong))),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: _teal),
          const SizedBox(width: 6),
          Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF0f172a))),
        ],
      ),
    );
  }

  Widget _buildStep3() {
    int totalEx = 0;
    _routines.values.forEach((list) => totalEx += list.length);

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(32),
          decoration: BoxDecoration(color: const Color(BrandHex.staffTint), shape: BoxShape.circle, border: Border.all(color: const Color(BrandHex.staffTintStrong), width: 2)),
          child: const Icon(Icons.check_circle_rounded, size: 72, color: _teal),
        ),
        const SizedBox(height: 24),
        const Text('Ready to Publish Plan!', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: Color(0xFF0f172a))),
        const SizedBox(height: 8),
        const Text('Review your master protocol configuration before saving.', style: TextStyle(fontSize: 14, color: Color(0xFF64748b))),
        const SizedBox(height: 36),
        Container(
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(32), border: Border.all(color: const Color(0xFFe2e8f0)), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 10, offset: const Offset(0, 4))]),
          child: Column(
            children: [
              _summaryItem('Plan Name', _templateName, Icons.badge_rounded),
              const Divider(color: Color(0xFFf1f5f9), height: 1),
              _summaryItem('Primary Target', _selectedGoal == 'Custom' ? _customGoal : _selectedGoal, Icons.track_changes_rounded),
              const Divider(color: Color(0xFFf1f5f9), height: 1),
              _summaryItem('Experience Level', _experienceLevel, Icons.bar_chart_rounded),
              const Divider(color: Color(0xFFf1f5f9), height: 1),
              _summaryItem('Duration Span', _duration == 'Custom' ? _customDuration : _duration, Icons.calendar_month_rounded),
              const Divider(color: Color(0xFFf1f5f9), height: 1),
              _summaryItem('Training Days', '${_activeDays.length} days per week', Icons.event_repeat_rounded),
              const Divider(color: Color(0xFFf1f5f9), height: 1),
              _summaryItem('Total Exercises', '$totalEx exercises assigned', Icons.fitness_center_rounded),
            ],
          ),
        ),
      ],
    );
  }

  Widget _summaryItem(String label, String value, IconData icon) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Row(
        children: [
          Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: const Color(BrandHex.staffTint), borderRadius: BorderRadius.circular(16)), child: Icon(icon, size: 24, color: _teal)),
          const SizedBox(width: 20),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontSize: 12, color: Color(0xFF64748b), fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text(value, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Color(0xFF0f172a))),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTextField(String label, String hint, Function(String) onChanged, {String initial = '', bool isNumber = false, int maxLines = 1}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
        const SizedBox(height: 8),
        TextFormField(
          initialValue: initial,
          onChanged: onChanged,
          maxLines: maxLines,
          keyboardType: isNumber ? TextInputType.number : TextInputType.text,
          style: const TextStyle(fontSize: 14, color: Color(0xFF0f172a), fontWeight: FontWeight.w600),
          decoration: _inputDecoration(hint),
          validator: (v) => v == null || v.isEmpty ? 'This field is required' : null,
        ),
      ],
    );
  }

  InputDecoration _inputDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF94a3b8), fontSize: 14, fontWeight: FontWeight.normal),
      filled: true,
      fillColor: const Color(0xFFf8fafc),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: const BorderSide(color: Color(0xFFe2e8f0))),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: const BorderSide(color: _teal, width: 2)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
    );
  }

  String _getFallbackGif(String name) {
    if (name.isEmpty) return '';
    final words = name.split(RegExp(r'[\s_]+'));
    final formattedName = words.map((word) {
      if (word.contains('-')) {
        return word.split('-').map((p) => p.isNotEmpty ? p[0].toUpperCase() + p.substring(1).toLowerCase() : '').join('-');
      }
      return word.isNotEmpty ? word[0].toUpperCase() + word.substring(1).toLowerCase() : '';
    }).join('_').replaceAll('/', '_');
    final cleanBase = ApiConstants.baseUrl.endsWith('/') ? ApiConstants.baseUrl.substring(0, ApiConstants.baseUrl.length - 1) : ApiConstants.baseUrl;
    return '$cleanBase/exercise_gifs/${Uri.encodeComponent(formattedName)}.gif';
  }

  void _showPreviewModal(dynamic template) async {
    dynamic fullTemplate = template;
    try {
      setState(() => _isLoading = true);
      final res = await ApiService.get(ApiConstants.workoutTemplateDetails(template['_id']));
      if (res.data['success'] == true) {
        fullTemplate = res.data['data'];
      }
    } catch (_) {} finally {
      if (mounted) setState(() => _isLoading = false);
    }
    if (!mounted) return;
    showModalBottomSheet(context: context, isScrollControlled: true, backgroundColor: Colors.transparent, builder: (_) => _TemplatePreviewModal(template: fullTemplate, fallbackResolver: _getFallbackGif));
  }

  void _showExercisePicker(String targetDayKey) {
    showModalBottomSheet(context: context, isScrollControlled: true, backgroundColor: Colors.transparent, builder: (_) => _ExercisePicker(exercises: _exercises, onAdd: (ex) { setState(() { _routines[targetDayKey] ??= []; _routines[targetDayKey]!.add(ex); }); }));
  }

  void _showAssignModal(dynamic template) {
    showDialog(context: context, builder: (_) => _AssignModal(template: template, members: _members, onAssign: (memberIds) async { try { await ApiService.post(ApiConstants.workoutTemplateAssign(template['_id']), data: {'memberIds': memberIds}); await notifyWorkoutPlanAssigned(planName: (template['name'] ?? '').toString(), members: workoutMembersByIds(_members, memberIds.map((e) => e.toString()))); if (!context.mounted) return; ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Plan assigned successfully!'), backgroundColor: Colors.green)); Navigator.pop(context); } catch (e) { ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error assigning plan: $e'))); } }));
  }
}

class _ExercisePicker extends StatefulWidget {
  final List<dynamic> exercises;
  final Function(dynamic) onAdd;
  const _ExercisePicker({required this.exercises, required this.onAdd});

  @override
  State<_ExercisePicker> createState() => _ExercisePickerState();
}

class _ExercisePickerState extends State<_ExercisePicker> {
  static const _teal = Color(BrandHex.staff);
  bool _isCustom = false;
  String _search = '';
  String _selectedBodyPart = '';
  dynamic _selectedEx;
  final _picker = ImagePicker();
  File? _gifFile;
  bool _isUploading = false;
  String? _uploadedGifUrl;

  final _nameController = TextEditingController();
  final _setsController = TextEditingController(text: '3');
  final _repsController = TextEditingController(text: '12');
  final _weightController = TextEditingController(text: '');
  final _restController = TextEditingController(text: '60s');
  final _timeController = TextEditingController();
  final _videoController = TextEditingController();
  final _instructionsController = TextEditingController();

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

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    final filtered = widget.exercises.where((ex) {
      final matchSearch = ex['name'].toString().toLowerCase().contains(_search.toLowerCase());
      final matchPart = _selectedBodyPart.isEmpty || ex['bodyPart'] == _selectedBodyPart;
      return matchSearch && matchPart;
    }).toList();

    return Container(
      height: MediaQuery.of(context).size.height * 0.88,
      decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(32))),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFf1f5f9)))),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Select Exercise', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Color(0xFF0f172a))),
                IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded, color: Color(0xFF64748b))),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            child: Row(
              children: [
                Expanded(child: _buildTypeBtn('Library Exercises', !_isCustom)),
                const SizedBox(width: 12),
                Expanded(child: _buildTypeBtn('Custom Movement', _isCustom)),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: _isCustom ? _buildCustomForm() : _buildExistingPicker(filtered),
            ),
          ),
          _buildFooter(),
        ],
      ),
    );
  }

  Widget _buildTypeBtn(String label, bool active) {
    return GestureDetector(
      onTap: () => setState(() => _isCustom = label == 'Custom Movement'),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: active ? _teal : const Color(0xFFf8fafc),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: active ? _teal : const Color(0xFFe2e8f0)),
        ),
        child: Center(child: Text(label, style: TextStyle(color: active ? Colors.white : const Color(0xFF64748b), fontWeight: FontWeight.bold, fontSize: 13))),
      ),
    );
  }

  Widget _buildExistingPicker(List<dynamic> filtered) {
    return Column(
      children: [
        TextField(
          onChanged: (v) => setState(() => _search = v),
          style: const TextStyle(fontSize: 14, color: Color(0xFF0f172a)),
          decoration: InputDecoration(
            hintText: 'Search movement name...',
            hintStyle: const TextStyle(color: Color(0xFF94a3b8)),
            prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFF94a3b8)),
            filled: true,
            fillColor: const Color(0xFFf8fafc),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
          ),
        ),
        const SizedBox(height: 16),
        _buildBodyPartFilters(),
        const SizedBox(height: 24),
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: filtered.length,
          separatorBuilder: (c, i) => const Divider(color: Color(0xFFf1f5f9)),
          itemBuilder: (context, index) {
            final ex = filtered[index];
            bool selected = _selectedEx == ex;
            return ListTile(
              contentPadding: const EdgeInsets.symmetric(vertical: 4),
              leading: Container(width: 50, height: 50, decoration: BoxDecoration(color: const Color(0xFFf8fafc), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFe2e8f0))), child: const Icon(Icons.fitness_center_rounded, color: _teal)),
              title: Text(ex['name'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF0f172a))),
              subtitle: Text((ex['bodyPart'] ?? 'General').toString().toUpperCase(), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF94a3b8))),
              trailing: selected ? const Icon(Icons.check_circle_rounded, color: _teal, size: 24) : const Icon(Icons.circle_outlined, color: Color(0xFFcbd5e1), size: 24),
              onTap: () => setState(() => _selectedEx = ex),
            );
          },
        ),
      ],
    );
  }

  Widget _buildBodyPartFilters() {
    final parts = ['', 'Chest', 'Back', 'Legs', 'Shoulders', 'Arms', 'Core'];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: parts.map((p) {
          bool active = _selectedBodyPart.toLowerCase() == p.toLowerCase();
          return GestureDetector(
            onTap: () => setState(() => _selectedBodyPart = p),
            child: Container(
              margin: const EdgeInsets.only(right: 10),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              decoration: BoxDecoration(color: active ? const Color(BrandHex.staffTint) : Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: active ? _teal : const Color(0xFFe2e8f0))),
              child: Text(p.isEmpty ? 'All Groups' : p, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: active ? _teal : const Color(0xFF64748b))),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildCustomForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildField('Exercise Name', 'Enter movement name', _nameController),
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
      ],
    );
  }

  Widget _buildFooter() {
    if (_selectedEx == null && !_isCustom) return const SizedBox();
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: Color(0xFFf1f5f9)))),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(child: _buildField('Sets', '3', _setsController)),
              const SizedBox(width: 12),
              Expanded(child: _buildField('Reps', '12', _repsController)),
              const SizedBox(width: 12),
              Expanded(child: _buildField('Weight', 'kg', _weightController)),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: _buildField('Rest', '60s', _restController)),
              const SizedBox(width: 12),
              Expanded(child: _buildField('Time Span', 'e.g. 30m', _timeController)),
            ],
          ),
          const SizedBox(height: 16),
          _buildField('Video Link', 'YouTube/Vimeo Demo URL', _videoController),
          const SizedBox(height: 16),
          _buildField('Instructions', 'Key execution tips for the client...', _instructionsController),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: () {
              final exData = {
                'id': DateTime.now().millisecondsSinceEpoch.toString(),
                'name': _isCustom ? _nameController.text : _selectedEx['name'],
                'sets': _setsController.text,
                'reps': _repsController.text,
                'weight': _weightController.text,
                'rest': _restController.text,
                'time': _timeController.text,
                'video': _videoController.text,
                'instructions': _instructionsController.text,
                'gifUrl': _isCustom ? _uploadedGifUrl : _selectedEx['gifUrl'],
              };
              widget.onAdd(exData);
              Navigator.pop(context);
            },
            icon: const Icon(Icons.add_circle_rounded, size: 18),
            label: const Text('Add to Daily Routine', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
            style: ElevatedButton.styleFrom(backgroundColor: _teal, foregroundColor: Colors.white, minimumSize: const Size(double.infinity, 56), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)), elevation: 0),
          ),
        ],
      ),
    );
  }

  Widget _buildField(String label, String hint, TextEditingController ctrl) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF64748b))),
        const SizedBox(height: 6),
        TextField(controller: ctrl, style: const TextStyle(fontSize: 14, color: Color(0xFF0f172a), fontWeight: FontWeight.w600), decoration: InputDecoration(hintText: hint, hintStyle: const TextStyle(color: Color(0xFF94a3b8)), filled: true, fillColor: const Color(0xFFf8fafc), border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none), contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14))),
      ],
    );
  }
}

class _AssignModal extends StatefulWidget {
  final dynamic template;
  final List<dynamic> members;
  final Function(List<String>) onAssign;
  const _AssignModal({required this.template, required this.members, required this.onAssign});

  @override
  State<_AssignModal> createState() => _AssignModalState();
}

class _AssignModalState extends State<_AssignModal> {
  static const _teal = Color(BrandHex.staff);
  final List<String> _selectedIds = [];
  String _search = '';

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
        constraints: const BoxConstraints(maxHeight: 640),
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
                      const Text('Assign Workout Plan', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Color(0xFF0f172a))),
                      const SizedBox(height: 2),
                      Text(widget.template['name'] ?? 'Plan', style: const TextStyle(fontSize: 13, color: _teal, fontWeight: FontWeight.bold), overflow: TextOverflow.ellipsis),
                    ],
                  ),
                ),
                IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded, color: Color(0xFF64748b))),
              ],
            ),
            const SizedBox(height: 20),
            TextField(
              onChanged: (v) => setState(() => _search = v),
              style: const TextStyle(fontSize: 14, color: Color(0xFF0f172a)),
              decoration: InputDecoration(hintText: 'Search your clients...', hintStyle: const TextStyle(color: Color(0xFF94a3b8)), prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFF94a3b8)), filled: true, fillColor: const Color(0xFFf8fafc), border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none)),
            ),
            const SizedBox(height: 20),
            Expanded(
              child: filtered.isEmpty
                  ? const Center(child: Text('No clients found.', style: TextStyle(color: Color(0xFF94a3b8), fontWeight: FontWeight.bold)))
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
                Expanded(child: ElevatedButton(onPressed: _selectedIds.isEmpty ? null : () => widget.onAssign(_selectedIds), style: ElevatedButton.styleFrom(backgroundColor: _teal, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)), elevation: 0), child: Text('Assign (${_selectedIds.length})', style: const TextStyle(fontWeight: FontWeight.bold)))),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TemplatePreviewModal extends StatefulWidget {
  final dynamic template;
  final String Function(String) fallbackResolver;
  const _TemplatePreviewModal({required this.template, required this.fallbackResolver});

  @override
  State<_TemplatePreviewModal> createState() => _TemplatePreviewModalState();
}

class _TemplatePreviewModalState extends State<_TemplatePreviewModal> {
  static const _teal = Color(BrandHex.staff);

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    final routines = widget.template['routines'] ?? {};
    final dayOrder = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

    List<dynamic> resolveExercises(String dayLabel) {
      final dayNumber = (dayOrder.indexOf(dayLabel) + 1).toString();
      final shortKey = dayLabel.toLowerCase();
      if (routines.containsKey('master') && routines['master'] is List) return routines['master'];
      if (routines.containsKey(dayLabel) && routines[dayLabel] is List) return routines[dayLabel];
      if (routines.containsKey(shortKey) && routines[shortKey] is List) return routines[shortKey];
      if (routines.containsKey(dayNumber) && routines[dayNumber] is List) return routines[dayNumber];
      return [];
    }

    List<String> daysToShow = [];
    if (routines.containsKey('master') && (routines['master'] as List).isNotEmpty) {
      daysToShow = ['master'];
    } else {
      for (var day in dayOrder) {
        if (resolveExercises(day).isNotEmpty) daysToShow.add(day);
      }
    }

    return Container(
      height: MediaQuery.of(context).size.height * 0.9,
      decoration: const BoxDecoration(color: Color(0xFFf8fafc), borderRadius: BorderRadius.vertical(top: Radius.circular(32))),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(28),
            decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(32)), border: Border(bottom: BorderSide(color: Color(0xFFf1f5f9)))),
            child: Row(
              children: [
                Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: const Color(BrandHex.staffTint), borderRadius: BorderRadius.circular(16)), child: const Icon(Icons.fitness_center_rounded, color: _teal, size: 28)),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.template['name'] ?? 'Plan Preview', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Color(0xFF0f172a))),
                      const SizedBox(height: 2),
                      Text('${widget.template['goal']} • ${widget.template['level']}', style: const TextStyle(fontSize: 13, color: Color(0xFF64748b), fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
                IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded, color: Color(0xFF64748b))),
              ],
            ),
          ),
          Expanded(
            child: daysToShow.isEmpty
                ? const Center(child: Text('No active exercises found for this plan.', style: TextStyle(color: Color(0xFF64748b), fontWeight: FontWeight.bold)))
                : ListView.builder(
                    padding: const EdgeInsets.all(24),
                    itemCount: daysToShow.length,
                    itemBuilder: (context, dIdx) {
                      final dayKey = daysToShow[dIdx];
                      final List exercises = dayKey == 'master' ? routines['master'] : resolveExercises(dayKey);
                      final String dayLabel = dayKey == 'master' ? 'Global Daily Protocol' : 'Day $dayKey Protocol';

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), margin: const EdgeInsets.only(bottom: 16), decoration: BoxDecoration(color: const Color(BrandHex.staffTint), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(BrandHex.staffTintStrong))), child: Text(dayLabel.toUpperCase(), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: _teal, letterSpacing: 0.5))),
                          ...exercises.map((ex) => _buildExerciseCard(ex)),
                          const SizedBox(height: 20),
                        ],
                      );
                    },
                  ),
          ),
          Container(
            padding: const EdgeInsets.all(24),
            decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: Color(0xFFf1f5f9)))),
            child: ElevatedButton(onPressed: () => Navigator.pop(context), style: ElevatedButton.styleFrom(backgroundColor: _teal, foregroundColor: Colors.white, minimumSize: const Size(double.infinity, 56), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)), elevation: 0), child: const Text('Close Preview', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
          ),
        ],
      ),
    );
  }

  Widget _buildExerciseCard(dynamic ex) {
    String? gifUrl = ex['gifUrl'];
    if (gifUrl == null || gifUrl.isEmpty) {
      gifUrl = widget.fallbackResolver(ex['name'] ?? '');
    } else if (!gifUrl.startsWith('http')) {
      gifUrl = '${ApiConstants.baseUrl}$gifUrl';
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), border: Border.all(color: const Color(0xFFe2e8f0)), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 10, offset: const Offset(0, 4))]),
      child: Row(
        children: [
          Container(
            width: 64, height: 64,
            decoration: BoxDecoration(color: const Color(0xFFf8fafc), borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFFe2e8f0))),
            child: gifUrl.isNotEmpty
                ? ClipRRect(borderRadius: BorderRadius.circular(18), child: Image.network(gifUrl, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.fitness_center_rounded, color: Color(0xFF94a3b8))))
                : const Icon(Icons.fitness_center_rounded, color: Color(0xFF94a3b8), size: 28),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(ex['name'] ?? 'Exercise', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: Color(0xFF0f172a))),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: const Color(0xFFf1f5f9), borderRadius: BorderRadius.circular(8)), child: Text('${ex['sets'] ?? 3} Sets', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF475569)))),
                    Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: const Color(0xFFf1f5f9), borderRadius: BorderRadius.circular(8)), child: Text('${ex['reps'] ?? 12} Reps', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF475569)))),
                    if (ex['rest'] != null && ex['rest'].toString().isNotEmpty)
                      Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: const Color(BrandHex.staffTint), borderRadius: BorderRadius.circular(8)), child: Text('${ex['rest']} Rest', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: _teal))),
                  ],
                ),
                if (ex['instructions'] != null && ex['instructions'].toString().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(ex['instructions'].toString(), style: const TextStyle(fontSize: 12, color: Color(0xFF64748b))),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
