import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/services/api_service.dart';
import '../trainer_navigation.dart';
import 'package:nutraite/core/extensions/string_extension.dart';
import 'package:nutraite/core/providers/auth_provider.dart';
import 'package:provider/provider.dart';

class TrainerMonitoringScreen extends StatefulWidget {
  const TrainerMonitoringScreen({super.key});

  @override
  State<TrainerMonitoringScreen> createState() => _TrainerMonitoringScreenState();
}

class _TrainerMonitoringScreenState extends State<TrainerMonitoringScreen> {
  static const _teal = Color(BrandHex.staff);
  static const _tealLight = Color(BrandHex.staffTint);
  static const _orange = Color(0xFFea580c);
  static const _slateDeep = Color(0xFF0f172a);
  static const _slateLight = Color(0xFFf8fafc);
  static const _borderCol = Color(0xFFe2e8f0);

  bool _isLoading = true;
  bool _isMemberLoading = false;
  List<dynamic> _members = [];
  String _searchQuery = '';
  dynamic _selectedMember;
  String _detailTab = 'overview';
  Map<String, dynamic>? _monitoringData;

  @override
  void initState() {
    super.initState();
    _fetchClients();
  }

  Future<void> _fetchClients() async {
    setState(() => _isLoading = true);
    try {
      debugPrint('Fetching trainer client list...');
      final res = await ApiService.get(ApiConstants.nutraTrainerClients);
      debugPrint('Trainer clients response status: ${res.statusCode}');

      if (res.data?['success'] == true && res.data?['data'] is List) {
        final List data = res.data['data'];
        setState(() {
          _members = data;
        });

        if (data.isNotEmpty) {
          _selectMember(data[0]);
        }
      }
    } catch (e) {
      debugPrint('Error fetching clients: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to load clients: $e'), backgroundColor: Colors.redAccent),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _selectMember(dynamic client) async {
    setState(() {
      _selectedMember = client;
      _isMemberLoading = true;
      _detailTab = 'overview';
      _monitoringData = null;
    });

    final clientId = client['memberId'] ?? client['_id'] ?? client['id'] ?? '';
    if (clientId.toString().isEmpty) {
      setState(() => _isMemberLoading = false);
      return;
    }

    try {
      debugPrint('Fetching monitoring review for client: $clientId');
      final res = await ApiService.get(ApiConstants.nutraTrainerMemberMonitoring(clientId.toString()));
      debugPrint('Monitoring detail status: ${res.statusCode}');

      if (res.data?['success'] == true && res.data?['data'] is Map) {
        setState(() {
          _monitoringData = Map<String, dynamic>.from(res.data['data']);
        });
      }
    } catch (e) {
      debugPrint('Error fetching member monitoring data: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to load member monitoring: $e'.t), backgroundColor: Colors.redAccent),
        );
      }
    } finally {
      if (mounted) setState(() => _isMemberLoading = false);
    }
  }

  String _formatDate(dynamic value) {
    if (value == null) return 'N/A';
    final dateStr = value.toString();
    if (dateStr.isEmpty) return 'N/A';
    try {
      final date = DateTime.tryParse(dateStr);
      if (date == null) return 'N/A';
      final months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
      return '${date.day} ${months[date.month - 1]}, ${date.year}';
    } catch (_) {
      return 'N/A';
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    final filtered = _members.where((m) {
      final name = (m['name'] ?? m['fullName'] ?? '').toString().toLowerCase();
      final email = (m['email'] ?? '').toString().toLowerCase();
      final goal = (m['goal'] ?? m['fitnessGoals'] ?? '').toString().toLowerCase();
      final query = _searchQuery.toLowerCase();
      return name.contains(query) || email.contains(query) || goal.contains(query);
    }).toList();

    return Scaffold(
      backgroundColor: _slateLight,
      drawer: const NutraTrainerDrawer(currentRoute: 'Monitoring'),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        iconTheme: IconThemeData(color: _slateDeep),
        title: Text('Member Review'.t, style: TextStyle(color: _slateDeep, fontWeight: FontWeight.bold, fontSize: 18)),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () {
              if (_selectedMember != null) {
                _selectMember(_selectedMember);
              } else {
                _fetchClients();
              }
            },
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: _teal))
          : _selectedMember == null
              ? _buildDirectoryView(filtered)
              : _buildDetailedReviewView(filtered),
    );
  }

  Widget _buildDirectoryView(List<dynamic> list) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16.0),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: _borderCol),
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
        Expanded(
          child: list.isEmpty
              ? _buildEmptyDirectoryState()
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (_, i) => _buildMemberRowCard(list[i]),
                ),
        ),
      ],
    );
  }

  Widget _buildEmptyDirectoryState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.people_outline_rounded, size: 64, color: Colors.grey.shade300),
            SizedBox(height: 16),
            Text('No Members Found'.t,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF64748b)),
            ),
            const SizedBox(height: 8),
            const Text(
              'Verify the search filters or check with your admin on assigned client directory rosters.',
              style: TextStyle(fontSize: 13, color: Color(0xFF94a3b8)),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMemberRowCard(dynamic item) {
    final String name = item['name'] ?? item['fullName'] ?? 'Member';
    final String goal = item['goal'] ?? item['fitnessGoals'] ?? 'General Fitness';
    final String status = item['status'] ?? 'Active';
    final String initial = name.isNotEmpty ? name[0].toUpperCase() : 'M';
    final String pic = item['profilePicture'] ?? '';

    return InkWell(
      onTap: () => _selectMember(item),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _borderCol),
        ),
        child: Row(
          children: [
            Container(
              width: 48, height: 48,
              decoration: BoxDecoration(
                color: _slateLight,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: _borderCol),
              ),
              child: pic.isNotEmpty
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(15),
                      child: Image.network(pic, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Center(child: Text(initial, style: const TextStyle(fontWeight: FontWeight.bold, color: _teal)))),
                    )
                  : Center(child: Text(initial, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: _teal))),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: _slateDeep)),
                  const SizedBox(height: 2),
                  Text(goal, style: const TextStyle(fontSize: 11, color: Color(0xFF64748b))),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: _tealLight,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(BrandHex.staffTintStrong)),
                  ),
                  child: Text(status.toUpperCase(), style: const TextStyle(color: _teal, fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: 0.5)),
                ),
                const SizedBox(height: 6),
                const Icon(Icons.chevron_right_rounded, color: Color(0xFF94a3b8), size: 18),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailedReviewView(List<dynamic> list) {
    final member = _monitoringData?['member'] ?? _selectedMember;
    final summary = _monitoringData?['summary'] ?? {};
    final String name = member['name'] ?? member['fullName'] ?? 'Member';
    final String email = member['email'] ?? 'No email logged';
    final String goal = member['goal'] ?? member['fitnessGoals'] ?? 'General Fitness';
    final String membership = member['membershipPlan'] ?? 'Membership';
    final String status = member['status'] ?? 'Active';
    final String pic = member['profilePicture'] ?? '';
    final String initial = name.isNotEmpty ? name[0].toUpperCase() : 'M';

    return Column(
      children: [
        // Member Details Bar
        Container(
          width: double.infinity,
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(bottom: BorderSide(color: _borderCol)),
          ),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
          child: Column(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 56, height: 56,
                    decoration: BoxDecoration(
                      color: _slateLight,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: _borderCol),
                    ),
                    child: pic.isNotEmpty
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(17),
                            child: Image.network(pic, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Center(child: Text(initial, style: const TextStyle(fontWeight: FontWeight.bold, color: _teal)))),
                          )
                        : Center(child: Text(initial, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 20, color: _teal))),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: _slateDeep)),
                        const SizedBox(height: 2),
                        Text(email, style: const TextStyle(fontSize: 12, color: Color(0xFF64748b))),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6, runSpacing: 4,
                          children: [
                            _buildHeaderBadge(membership, const Color(0xFFeff6ff), const Color(0xFF2563eb)),
                            _buildHeaderBadge(goal, const Color(0xFFf1f5f9), const Color(0xFF475569)),
                            _buildHeaderBadge(status, _tealLight, _teal),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => setState(() => _selectedMember = null),
                      icon: const Icon(Icons.swap_horiz_rounded, size: 16),
                      label: const Text('Change Client', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF475569),
                        side: const BorderSide(color: _borderCol),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        // Tabs Row
        Container(
          height: 52,
          color: Colors.white,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            children: [
              _buildTabButton('overview', 'Overview'),
              const SizedBox(width: 8),
              _buildTabButton('meal', 'Meal Logs'),
              const SizedBox(width: 8),
              _buildTabButton('workout', 'Workout Logs'),
              const SizedBox(width: 8),
              _buildTabButton('water', 'Water Intake'),
              const SizedBox(width: 8),
              _buildTabButton('activity', 'Activity Log'),
            ],
          ),
        ),

        // Tab Content area
        Expanded(
          child: _isMemberLoading
              ? const Center(child: CircularProgressIndicator(color: _teal))
              : _monitoringData == null
                  ? _buildEmptyState('No monitoring data found')
                  : SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
                      child: _buildActiveTabContent(summary),
                    ),
        ),
      ],
    );
  }

  Widget _buildHeaderBadge(String label, Color bg, Color text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(label.toUpperCase(), style: TextStyle(color: text, fontSize: 9, fontWeight: FontWeight.bold, letterSpacing: 0.5)),
    );
  }

  Widget _buildTabButton(String tabId, String label) {
    final active = _detailTab == tabId;
    return InkWell(
      onTap: () => setState(() => _detailTab = tabId),
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        decoration: BoxDecoration(
          color: active ? _teal : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: active ? _teal : _borderCol),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: active ? Colors.white : const Color(0xFF64748b), letterSpacing: 0.5),
        ),
      ),
    );
  }

  Widget _buildEmptyState(String msg) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.analytics_outlined, size: 56, color: Colors.grey.shade300),
            const SizedBox(height: 12),
            Text(msg, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF64748b))),
          ],
        ),
      ),
    );
  }

  Widget _buildActiveTabContent(dynamic summary) {
    switch (_detailTab) {
      case 'overview':
        return _buildOverviewContent(summary);
      case 'meal':
        return _buildMealContent();
      case 'workout':
        return _buildWorkoutContent();
      case 'water':
        return _buildWaterContent(summary);
      case 'activity':
        return _buildActivityContent();
      default:
        return const SizedBox();
    }
  }

  // ── OVERVIEW TAB ──
  Widget _buildOverviewContent(dynamic summary) {
    final plans = _monitoringData?['currentPlans'] ?? {};
    final mealPlan = plans['mealPlan'];
    final workoutPlan = plans['workoutPlan'];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('TODAY SNAPSHOT', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF64748b), letterSpacing: 0.5)),
        const SizedBox(height: 10),
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 2,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 1.45,
          children: [
            _buildStatCard('Meal Calories', '${summary['mealCaloriesToday'] ?? 0} kcal', 'Consumed today', Icons.restaurant_menu_rounded, _orange),
            _buildStatCard('Workout Duration', '${summary['workoutMinutesToday'] ?? 0} mins', 'Timer duration', Icons.timer_rounded, _teal),
            _buildStatCard('Daily Steps', '${summary['stepsToday'] ?? 0}', 'Latest steps sync', Icons.directions_run_rounded, Colors.blue),
            _buildStatCard('Water Target', '${summary['waterTargetGlasses'] ?? 8} glasses', 'Daily target log', Icons.local_drink, Colors.lightBlue),
          ],
        ),
        const SizedBox(height: 24),
        const Text('CURRENT PLANS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF64748b), letterSpacing: 0.5)),
        const SizedBox(height: 10),
        _buildOverviewPlanCard(
          'Food Plan',
          mealPlan?['name'] ?? 'No Active Food Plan',
          mealPlan != null ? '${mealPlan['calories']} kcal target' : 'No target set',
          Icons.restaurant_rounded,
          const Color(0xFFfff7ed),
          _orange,
        ),
        const SizedBox(height: 12),
        _buildOverviewPlanCard(
          'Workout Plan',
          workoutPlan?['name'] ?? 'No Active Workout Plan',
          workoutPlan != null
              ? '${workoutPlan['daysPerWeek'] ?? 0} days/week • ${workoutPlan['goal'] ?? 'Workout'}'
              : 'No template assigned',
          Icons.fitness_center_rounded,
          const Color(BrandHex.staffTint),
          _teal,
        ),
      ],
    );
  }

  Widget _buildStatCard(String title, String value, String desc, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _borderCol),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(title, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF94a3b8))),
              Icon(icon, color: color.withOpacity(0.8), size: 16),
            ],
          ),
          const Spacer(),
          Text(value, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: _slateDeep)),
          const SizedBox(height: 2),
          Text(desc, style: const TextStyle(fontSize: 9, color: Color(0xFF94a3b8))),
        ],
      ),
    );
  }

  Widget _buildOverviewPlanCard(String type, String title, String sub, IconData icon, Color bg, Color iconCol) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _borderCol),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
            child: Icon(icon, color: iconCol, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(type.toUpperCase(), style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: iconCol, letterSpacing: 0.5)),
                const SizedBox(height: 2),
                Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: _slateDeep), maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(sub, style: const TextStyle(fontSize: 11, color: Color(0xFF64748b))),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── MEAL TAB ──
  Widget _buildMealContent() {
    final List logs = _monitoringData?['mealLogs'] ?? [];

    if (logs.isEmpty) return _buildEmptyState('No food records logged for this member');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('MEAL LOG ENTRIES', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF64748b), letterSpacing: 0.5)),
        const SizedBox(height: 12),
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: logs.length,
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemBuilder: (_, i) {
            final meal = logs[i];
            final String name = meal['name'] ?? 'Food Name';
            final String type = meal['mealType'] ?? 'Food';
            final int calories = int.tryParse(meal['calories']?.toString() ?? '0') ?? 0;
            final String status = meal['checkStatus'] ?? 'assigned';
            final String subText = meal['alternativeFoodName']?.toString().isNotEmpty == true
                ? 'Alt: ${meal['alternativeFoodName']}'
                : (meal['referenceLink']?.toString().isNotEmpty == true ? meal['referenceLink'] : 'Planned Food');

            final isChecked = status.toLowerCase() == 'checked' || status.toLowerCase() == 'completed';

            return Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: _borderCol),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: _slateDeep)),
                        const SizedBox(height: 2),
                        Text(subText, style: const TextStyle(fontSize: 11, color: Color(0xFF64748b))),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            _buildSmallLabel(type.toUpperCase(), const Color(0xFFf1f5f9), const Color(0xFF475569)),
                            const SizedBox(width: 6),
                            _buildSmallLabel(
                              status.toUpperCase(),
                              isChecked ? const Color(BrandHex.staffTintStrong) : const Color(0xFFffedd5),
                              isChecked ? _teal : _orange,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('$calories', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: _slateDeep)),
                      const Text('kcal', style: TextStyle(fontSize: 9, color: Color(0xFF94a3b8), fontWeight: FontWeight.bold)),
                      const SizedBox(height: 6),
                      Text(_formatDate(meal['date']), style: const TextStyle(fontSize: 9, color: Color(0xFF94a3b8))),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildSmallLabel(String text, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: Text(text, style: TextStyle(color: fg, fontSize: 8, fontWeight: FontWeight.w900, letterSpacing: 0.5)),
    );
  }

  // ── WORKOUT TAB ──
  Widget _buildWorkoutContent() {
    final List timeline = _monitoringData?['activityTimeline'] ?? [];
    final List history = _monitoringData?['workoutHistory'] ?? [];
    final workoutPlan = _monitoringData?['currentPlans']?['workoutPlan'];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Active plan summary
        const Text('ACTIVE WORKOUT PLAN', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF64748b), letterSpacing: 0.5)),
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _borderCol),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(workoutPlan?['name'] ?? 'No Active Workout Plan', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: _slateDeep)),
              const SizedBox(height: 4),
              Text('Goal/Focus: ${workoutPlan?['goal'] ?? 'General Training'}', style: const TextStyle(fontSize: 12, color: Color(0xFF64748b))),
              if (workoutPlan != null) ...[
                const Divider(color: _borderCol, height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _buildPlanStat('Days/Week', '${workoutPlan['daysPerWeek'] ?? 0} days'),
                    _buildPlanStat('Duration', '${workoutPlan['duration'] ?? 'N/A'} weeks'),
                  ],
                ),
              ],
            ],
          ),
        ),

        // Workout Completion Activity Timeline
        const SizedBox(height: 24),
        const Text('WORKOUT ACTIVITY TIMELINE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF64748b), letterSpacing: 0.5)),
        const SizedBox(height: 10),
        timeline.isEmpty
            ? _buildEmptyState('No daily workout entries found')
            : ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: timeline.length,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (_, i) {
                  final entry = timeline[i];
                  final String date = _formatDate(entry['date']);
                  final int duration = int.tryParse(entry['workoutMinutes']?.toString() ?? '0') ?? 0;
                  final String completed = entry['workoutCompleted'] ?? 'No';
                  final String mood = entry['mood'] ?? 'Normal';

                  final isDone = completed.toLowerCase() == 'yes';

                  return Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: _borderCol),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(date, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: _slateDeep)),
                            const SizedBox(height: 2),
                            Text('Mood: $mood', style: const TextStyle(fontSize: 11, color: Color(0xFF64748b))),
                          ],
                        ),
                        Row(
                          children: [
                            Text('$duration mins', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: _slateDeep)),
                            const SizedBox(width: 12),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: isDone ? const Color(BrandHex.staffTint) : const Color(0xFFfef2f2),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                isDone ? 'COMPLETED' : 'PENDING',
                                style: TextStyle(color: isDone ? _teal : Colors.red, fontSize: 8, fontWeight: FontWeight.w900, letterSpacing: 0.5),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),

        // Detailed Exercise History Timer Logs
        const SizedBox(height: 24),
        const Text('EXERCISE PERFORMANCE HISTORY (TIMER LOGS)', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF64748b), letterSpacing: 0.5)),
        const SizedBox(height: 10),
        history.isEmpty
            ? _buildEmptyState('No detailed timer logs found')
            : ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: history.length,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (_, i) {
                  final session = history[i];
                  final String workoutName = session['workoutName'] ?? 'Workout Session';
                  final String completedAt = _formatDate(session['completedAt'] ?? session['createdAt']);
                  final List exercises = session['exercises'] ?? [];

                  return Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: _borderCol),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(14.0),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(workoutName, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: _slateDeep)),
                              ),
                              Text(completedAt, style: const TextStyle(fontSize: 9, color: Color(0xFF94a3b8), fontWeight: FontWeight.bold)),
                            ],
                          ),
                        ),
                        const Divider(color: _borderCol, height: 1),
                        ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: exercises.length,
                          separatorBuilder: (_, __) => const Divider(color: _slateLight, height: 1),
                          itemBuilder: (_, index) {
                            final ex = exercises[index];
                            final String exName = ex['name'] ?? 'Exercise';
                            final int duration = int.tryParse(ex['duration']?.toString() ?? '0') ?? 0;
                            final String durStr = duration > 0
                                ? '${duration ~/ 60}m ${duration % 60}s'
                                : '${session['duration'] ?? 0}m';

                            return Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 10),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(exName, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
                                  ),
                                  Text(durStr, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: _teal)),
                                ],
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  );
                },
              ),
      ],
    );
  }

  Widget _buildPlanStat(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 9, color: Color(0xFF94a3b8), fontWeight: FontWeight.bold, letterSpacing: 0.5)),
        const SizedBox(height: 2),
        Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: _slateDeep)),
      ],
    );
  }

  // ── WATER TAB ──
  Widget _buildWaterContent(dynamic summary) {
    final int target = int.tryParse(summary['waterTargetGlasses']?.toString() ?? '8') ?? 8;
    final double litres = target * 0.25;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('WATER INTAKE TARGET', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF64748b), letterSpacing: 0.5)),
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: _borderCol),
          ),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: const BoxDecoration(color: Color(0xFFf0f9ff), shape: BoxShape.circle),
                child: const Icon(Icons.local_drink, color: Colors.blueAccent, size: 40),
              ),
              const SizedBox(height: 16),
              const Text('Daily Goal Target', style: TextStyle(fontSize: 12, color: Color(0xFF94a3b8), fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Text('$target Glasses', style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w900, color: _slateDeep)),
              const SizedBox(height: 4),
              Text('Equivalent to roughly ${litres.toStringAsFixed(2)} Litres', style: const TextStyle(fontSize: 12, color: Color(0xFF64748b))),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _borderCol),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('LAST UPDATE LOG', style: TextStyle(fontSize: 10, color: Color(0xFF94a3b8), fontWeight: FontWeight.bold, letterSpacing: 0.5)),
              const SizedBox(height: 6),
              Text(
                summary['lastUpdate'] != null
                    ? DateTime.tryParse(summary['lastUpdate'].toString())?.toLocal().toString() ?? summary['lastUpdate'].toString()
                    : 'No updates synced for today',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: _slateDeep),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ── ACTIVITY TAB ──
  Widget _buildActivityContent() {
    final List timeline = _monitoringData?['activityTimeline'] ?? [];

    if (timeline.isEmpty) return _buildEmptyState('No activity log updates recorded');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('DAILY ACTIVITY LOG TIMELINE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF64748b), letterSpacing: 0.5)),
        const SizedBox(height: 12),
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: timeline.length,
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemBuilder: (_, i) {
            final entry = timeline[i];
            final String date = _formatDate(entry['date']);
            final String mood = entry['mood'] ?? 'Good';
            final int steps = int.tryParse(entry['steps']?.toString() ?? '0') ?? 0;
            final int workout = int.tryParse(entry['workoutMinutes']?.toString() ?? '0') ?? 0;
            final int cal = int.tryParse(entry['caloriesBurned']?.toString() ?? '0') ?? 0;
            final String diet = entry['dietAdherence'] ?? '0%';

            return Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: _borderCol),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(date, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: _slateDeep)),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(color: _tealLight, borderRadius: BorderRadius.circular(8)),
                        child: Text('DIET: $diet', style: const TextStyle(color: _teal, fontSize: 8, fontWeight: FontWeight.w900, letterSpacing: 0.5)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text('Mood Status: $mood', style: const TextStyle(fontSize: 11, color: Color(0xFF64748b))),
                  const Divider(color: _borderCol, height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _buildActivityStatItem('STEPS', '$steps', Icons.directions_run_rounded, Colors.orange),
                      _buildActivityStatItem('WORKOUT', '$workout m', Icons.timer_rounded, _teal),
                      _buildActivityStatItem('BURN', '$cal kcal', Icons.local_fire_department_rounded, Colors.redAccent),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildActivityStatItem(String label, String value, IconData icon, Color color) {
    return Row(
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 4),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(fontSize: 8, color: Color(0xFF94a3b8), fontWeight: FontWeight.bold, letterSpacing: 0.5)),
            Text(value, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: _slateDeep)),
          ],
        ),
      ],
    );
  }
}
