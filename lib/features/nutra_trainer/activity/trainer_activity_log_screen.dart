import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/services/api_service.dart';
import '../trainer_navigation.dart';

class TrainerActivityLogScreen extends StatefulWidget {
  const TrainerActivityLogScreen({super.key});

  @override
  State<TrainerActivityLogScreen> createState() => _TrainerActivityLogScreenState();
}

class _TrainerActivityLogScreenState extends State<TrainerActivityLogScreen> {
  static const _orange = Color(0xFFea580c);
  static const _teal = Color(BrandHex.staff);
  static const _slateDeep = Color(0xFF0f172a);

  bool _isLoading = true;
  List<dynamic> _members = [];
  String _searchQuery = '';

  // Aggregated Summary values
  int _totalSteps = 0;
  int _totalWorkoutMinutes = 0;
  int _totalCaloriesBurned = 0;

  @override
  void initState() {
    super.initState();
    _fetchActivityMonitoring();
  }

  Future<void> _fetchActivityMonitoring() async {
    setState(() => _isLoading = true);
    try {
      debugPrint('Fetching trainer daily activity monitoring...');
      final res = await ApiService.get(ApiConstants.nutraTrainerActivityMonitoring);
      debugPrint('Activity monitoring response status: ${res.statusCode}');
      
      if (res.data?['success'] == true && res.data?['data'] is List) {
        final List data = res.data['data'];
        setState(() {
          _members = data;
          _calculateSummary(data);
        });
      }
    } catch (e) {
      debugPrint('Error fetching activity monitoring: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to load activity log: $e'), backgroundColor: Colors.redAccent),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _calculateSummary(List data) {
    int steps = 0;
    int workout = 0;
    int calories = 0;

    for (var m in data) {
      steps += int.tryParse(m['steps']?.toString() ?? '0') ?? 0;
      workout += int.tryParse(m['workoutMinutes']?.toString() ?? '0') ?? 0;
      calories += int.tryParse(m['caloriesBurned']?.toString() ?? '0') ?? 0;
    }

    _totalSteps = steps;
    _totalWorkoutMinutes = workout;
    _totalCaloriesBurned = calories;
  }

  void _openEditModal(dynamic member) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _EditActivityLogSheet(
        member: member,
        onSuccess: () {
          Navigator.pop(context);
          _fetchActivityMonitoring();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _members.where((m) {
      final name = (m['name'] ?? '').toString().toLowerCase();
      final email = (m['email'] ?? '').toString().toLowerCase();
      final query = _searchQuery.toLowerCase();
      return name.contains(query) || email.contains(query);
    }).toList();

    return Scaffold(
      backgroundColor: const Color(0xFFf8fafc),
      drawer: const NutraTrainerDrawer(currentRoute: 'ActivityLog'),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        iconTheme: const IconThemeData(color: _slateDeep),
        title: const Text('Activity Log', style: TextStyle(color: _slateDeep, fontWeight: FontWeight.bold, fontSize: 18)),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _fetchActivityMonitoring,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: _orange))
          : Column(
              children: [
                // Quick Search Bar
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFe2e8f0)),
                      boxShadow: [
                        BoxShadow(color: Colors.black.withOpacity(0.01), blurRadius: 8, offset: const Offset(0, 2))
                      ],
                    ),
                    child: TextField(
                      onChanged: (v) => setState(() => _searchQuery = v),
                      style: const TextStyle(fontSize: 14, color: _slateDeep),
                      decoration: const InputDecoration(
                        hintText: 'Search assigned members...',
                        hintStyle: TextStyle(color: Color(0xFF94a3b8)),
                        border: InputBorder.none,
                        prefixIcon: Icon(Icons.search_rounded, color: Color(0xFF94a3b8), size: 20),
                        prefixIconConstraints: BoxConstraints(minWidth: 32, minHeight: 20),
                      ),
                    ),
                  ),
                ),

                // Aggregated Today Summary Banner
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFea580c), Color(0xFF9a3412)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: [
                        BoxShadow(color: _orange.withOpacity(0.2), blurRadius: 10, offset: const Offset(0, 4))
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('TODAY SUMMARY', style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 0.5)),
                            Icon(Icons.query_stats_rounded, color: Colors.white30, size: 20),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _buildSummaryItem('Total Steps', _totalSteps.toLocaleString(), Icons.directions_run_rounded),
                            _buildSummaryDivider(),
                            _buildSummaryItem('Total Workout', '$_totalWorkoutMinutes min', Icons.timer_rounded),
                            _buildSummaryDivider(),
                            _buildSummaryItem('Total Burn', '$_totalCaloriesBurned kcal', Icons.local_fire_department_rounded),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),

                // Members Daily List Feed
                Expanded(
                  child: filtered.isEmpty
                      ? _buildEmptyState()
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                          itemCount: filtered.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 16),
                          itemBuilder: (_, i) => _buildMemberCard(filtered[i]),
                        ),
                ),
              ],
            ),
    );
  }

  Widget _buildSummaryItem(String label, String value, IconData icon) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, color: Colors.white70, size: 16),
          const SizedBox(height: 4),
          Text(value, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w900), maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(color: Colors.white60, fontSize: 9, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Widget _buildSummaryDivider() {
    return Container(
      width: 1,
      height: 32,
      color: Colors.white12,
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.directions_run_rounded, size: 64, color: Colors.grey.shade300),
            const SizedBox(height: 16),
            Text(
              _searchQuery.isEmpty ? 'No Assigned Members' : 'No Members Found',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF64748b)),
            ),
            const SizedBox(height: 8),
            Text(
              _searchQuery.isEmpty
                  ? 'Active members assigned to your trainer care stream will appear here to log daily activity.'
                  : 'Try checking your search keywords or spelling.',
              style: const TextStyle(fontSize: 13, color: Color(0xFF94a3b8)),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMemberCard(dynamic member) {
    final String lastUpdate = member['lastUpdate'] ?? '';
    String timeText = 'No updates today';
    if (lastUpdate.isNotEmpty) {
      try {
        final parsed = DateTime.tryParse(lastUpdate);
        if (parsed != null) {
          timeText = 'Updated ${parsed.hour.toString().padLeft(2, '0')}:${parsed.minute.toString().padLeft(2, '0')}';
        }
      } catch (_) {}
    }

    final int steps = int.tryParse(member['steps']?.toString() ?? '0') ?? 0;
    final int workout = int.tryParse(member['workoutMinutes']?.toString() ?? '0') ?? 0;
    final int calories = int.tryParse(member['caloriesBurned']?.toString() ?? '0') ?? 0;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFe2e8f0)),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.01), blurRadius: 10, offset: const Offset(0, 4))
        ],
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header info
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(member['name'] ?? 'Member', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: _slateDeep), maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 2),
                    Text(member['email'] ?? 'No email logged', style: const TextStyle(fontSize: 11, color: Color(0xFF94a3b8)), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                onPressed: () => _openEditModal(member),
                icon: const Icon(Icons.mode_edit_outline_outlined, size: 14),
                label: const Text('Log', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFfff7ed),
                  foregroundColor: _orange,
                  elevation: 0,
                  shadowColor: Colors.transparent,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: Color(0xFFffedd5))),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(timeText, style: const TextStyle(fontSize: 10, color: Color(0xFF94a3b8), fontWeight: FontWeight.bold)),
          const Divider(color: Color(0xFFf1f5f9), height: 20),

          // Daily stats rows
          Row(
            children: [
              _buildStatBox('STEPS', steps.toLocaleString(), Icons.directions_run_rounded, Colors.orange),
              const SizedBox(width: 8),
              _buildStatBox('WORKOUT', '$workout mins', Icons.timer_rounded, _teal),
              const SizedBox(width: 8),
              _buildStatBox('CALORIES', '$calories kcal', Icons.local_fire_department_rounded, Colors.redAccent),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatBox(String label, String value, IconData icon, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: const Color(0xFFf8fafc),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFe2e8f0)),
        ),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 12, color: color),
                const SizedBox(width: 4),
                Text(label, style: const TextStyle(fontSize: 9, color: Color(0xFF94a3b8), fontWeight: FontWeight.bold, letterSpacing: 0.5)),
              ],
            ),
            const SizedBox(height: 4),
            Text(value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: _slateDeep), maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        ),
      ),
    );
  }
}

// ── Edit Activity Log Sheet ──
class _EditActivityLogSheet extends StatefulWidget {
  final dynamic member;
  final VoidCallback onSuccess;

  const _EditActivityLogSheet({required this.member, required this.onSuccess});

  @override
  State<_EditActivityLogSheet> createState() => _EditActivityLogSheetState();
}

class _EditActivityLogSheetState extends State<_EditActivityLogSheet> {
  final _formKey = GlobalKey<FormState>();
  static const _orange = Color(0xFFea580c);
  static const _slateDeep = Color(0xFF0f172a);
  bool _isSaving = false;

  late TextEditingController _stepsController;
  late TextEditingController _workoutController;
  late TextEditingController _calController;

  @override
  void initState() {
    super.initState();
    final m = widget.member;
    _stepsController = TextEditingController(text: (m['steps'] ?? 0).toString());
    _workoutController = TextEditingController(text: (m['workoutMinutes'] ?? 0).toString());
    _calController = TextEditingController(text: (m['caloriesBurned'] ?? 0).toString());
  }

  @override
  void dispose() {
    _stepsController.dispose();
    _workoutController.dispose();
    _calController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    
    setState(() => _isSaving = true);
    
    final payload = {
      'memberId': widget.member['memberId'],
      'steps': int.tryParse(_stepsController.text.trim()) ?? 0,
      'workoutMinutes': int.tryParse(_workoutController.text.trim()) ?? 0,
      'caloriesBurned': int.tryParse(_calController.text.trim()) ?? 0,
    };

    try {
      debugPrint('Submitting updated activity log: $payload');
      final res = await ApiService.post(ApiConstants.nutraTrainerUpdateActivity, data: payload);
      debugPrint('Update activity status: ${res.statusCode}, success: ${res.data?['success']}');

      if (res.data?['success'] == true || res.statusCode == 200 || res.statusCode == 201) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Activity log updated successfully!'), backgroundColor: Colors.green),
          );
        }
        widget.onSuccess();
      }
    } catch (e) {
      debugPrint('Error updating activity log: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to update activity: $e'), backgroundColor: Colors.redAccent),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.72 + MediaQuery.of(context).viewInsets.bottom,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        children: [
          Container(
            width: 36, height: 4,
            margin: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(color: const Color(0xFFe2e8f0), borderRadius: BorderRadius.circular(2)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Edit Activity Log', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: _slateDeep)),
                      const SizedBox(height: 2),
                      Text('Enter stats for ${widget.member['name'] ?? 'Member'} today', style: const TextStyle(fontSize: 11, color: Color(0xFF94a3b8))),
                    ],
                  ),
                ),
                IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded, color: Color(0xFF64748b))),
              ],
            ),
          ),
          Expanded(
            child: Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
                children: [
                  _buildInputLabel('Daily Steps'),
                  TextFormField(
                    controller: _stepsController,
                    keyboardType: TextInputType.number,
                    validator: (v) => v!.trim().isEmpty ? 'Steps cannot be empty' : null,
                    decoration: _inputDecoration('e.g. 8000', Icons.directions_run_rounded, Colors.orange),
                  ),
                  const SizedBox(height: 18),

                  _buildInputLabel('Workout Duration (Mins)'),
                  TextFormField(
                    controller: _workoutController,
                    keyboardType: TextInputType.number,
                    validator: (v) => v!.trim().isEmpty ? 'Workout duration cannot be empty' : null,
                    decoration: _inputDecoration('e.g. 45', Icons.timer_rounded, Color(BrandHex.staff)),
                  ),
                  const SizedBox(height: 18),

                  _buildInputLabel('Calories Burned (kcal)'),
                  TextFormField(
                    controller: _calController,
                    keyboardType: TextInputType.number,
                    validator: (v) => v!.trim().isEmpty ? 'Calories burned cannot be empty' : null,
                    decoration: _inputDecoration('e.g. 350', Icons.local_fire_department_rounded, Colors.redAccent),
                  ),
                  const SizedBox(height: 32),

                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(context),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Color(0xFFe2e8f0)),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          child: const Text('Cancel', style: TextStyle(color: Color(0xFF64748b), fontWeight: FontWeight.bold)),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: ElevatedButton(
                          onPressed: _isSaving ? null : _save,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _orange,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            elevation: 0,
                          ),
                          child: _isSaving
                              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                              : const Text('Save Log Changes', style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInputLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6.0),
      child: Text(text, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF64748b))),
    );
  }

  InputDecoration _inputDecoration(String hint, IconData icon, Color iconColor) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF94a3b8), fontSize: 13),
      filled: true,
      fillColor: const Color(0xFFf8fafc),
      prefixIcon: Icon(icon, color: iconColor, size: 20),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFe2e8f0)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFe2e8f0)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _orange),
      ),
    );
  }
}

// Helper extension to format integers with commas
extension IntFormatting on int {
  String toLocaleString() {
    final str = toString();
    if (str.length <= 3) return str;
    final buffer = StringBuffer();
    int count = 0;
    for (int i = str.length - 1; i >= 0; i--) {
      if (count == 3) {
        buffer.write(',');
        count = 0;
      }
      buffer.write(str[i]);
      count++;
    }
    return buffer.toString().split('').reversed.join('');
  }
}
