import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/api_constants.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/services/api_service.dart';
import 'ui/admin_ui.dart';
import 'admin_navigation.dart';
import 'monitoring/monitoring_logic.dart';
import 'monitoring/monitoring_member_detail_screen.dart';

/// Admin Workout & Daily Activity Monitoring screen matching the web
/// `NutraAdminMonitoring` feature (`/nutraadmin/monitoring`).
///
/// The list shows every member; tapping one highlights it, refreshes the
/// summary cards for that member and opens [MonitoringMemberDetailScreen]
/// with their Logged Workouts and Daily Activity.
class AdminMonitoringScreen extends StatefulWidget {
  final Future<List<Map<String, dynamic>>> Function()? loadMembers;
  final Future<Map<String, dynamic>?> Function(String memberId)?
  loadMemberMonitoring;

  const AdminMonitoringScreen({
    super.key,
    this.loadMembers,
    this.loadMemberMonitoring,
  });

  @override
  State<AdminMonitoringScreen> createState() => _AdminMonitoringScreenState();
}

class _AdminMonitoringScreenState extends State<AdminMonitoringScreen> {
  static const Color _forestGreen = AdminTokens.olive;
  static const Color _warmOffWhite = AdminTokens.background;
  static const Color _sageBorder = AdminTokens.border;
  static const Color _sageSurface = AdminTokens.oliveSoft;
  static const Color _mutedText = AdminTokens.sub;
  static const Color _inkText = AdminTokens.text;

  final TextEditingController _searchController = TextEditingController();

  bool _loading = true;
  bool _memberLoading = false;
  String? _error;
  String _searchQuery = '';

  List<Map<String, dynamic>> _members = const [];
  Map<String, dynamic>? _selectedMember;
  Map<String, dynamic>? _monitoring;

  /// Bumped per selection so a slow response for a previously selected
  /// member never replaces the current member's data.
  int _selection = 0;

  @override
  void initState() {
    super.initState();
    _fetchMembers();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _memberKey(Map<String, dynamic>? m) => monitoringMemberKey(m);

  String _memberName(Map<String, dynamic>? m) => monitoringMemberName(m);

  Future<void> _fetchMembers() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final List<Map<String, dynamic>> members;
      if (widget.loadMembers != null) {
        members = await widget.loadMembers!();
      } else {
        final res = await ApiService.get(
          ApiConstants.nutraAdminActivityMonitoring,
        );
        final raw = res.data is Map ? res.data['data'] : null;
        members = raw is List
            ? raw
                  .whereType<Map>()
                  .map((e) => Map<String, dynamic>.from(e))
                  .toList()
            : <Map<String, dynamic>>[];
      }

      if (!mounted) return;
      // Keep the current selection across refreshes when it still exists.
      final keep = _memberKey(_selectedMember);
      final next = members.firstWhere(
        (m) => keep.isNotEmpty && _memberKey(m) == keep,
        orElse: () => members.isNotEmpty ? members.first : <String, dynamic>{},
      );
      setState(() {
        _members = members;
        _loading = false;
      });

      if (next.isNotEmpty) {
        await _selectMember(next);
      } else {
        setState(() {
          _selection++;
          _selectedMember = null;
          _monitoring = null;
          _memberLoading = false;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Failed to load monitoring members. Pull to refresh.';
      });
    }
  }

  /// One member's monitoring payload; throws with a readable message.
  Future<Map<String, dynamic>> _fetchMonitoring(String memberId) async {
    if (widget.loadMemberMonitoring != null) {
      final data = await widget.loadMemberMonitoring!(memberId);
      if (data == null) {
        throw Exception('No monitoring data was returned for this member.');
      }
      return data;
    }
    try {
      final res = await ApiService.get(
        ApiConstants.nutraAdminMemberMonitoring(memberId),
      );
      final body = res.data;
      if (body is Map && body['success'] == true && body['data'] is Map) {
        return Map<String, dynamic>.from(body['data'] as Map);
      }
      final msg = body is Map ? (body['message'] ?? '').toString().trim() : '';
      throw Exception(
        msg.isEmpty ? 'Failed to load member monitoring details.' : msg,
      );
    } on DioException catch (e) {
      final data = e.response?.data;
      final msg = data is Map ? (data['message'] ?? '').toString().trim() : '';
      throw Exception(
        msg.isEmpty ? 'Failed to load member monitoring details.' : msg,
      );
    }
  }

  /// Highlights [member] and loads their summary. Returns the request so the
  /// detail page can reuse it instead of fetching twice.
  Future<Map<String, dynamic>>? _selectMember(Map<String, dynamic> member) {
    final memberId = _memberKey(member);
    final selection = ++_selection;
    setState(() {
      _selectedMember = member;
      _monitoring = null;
      _memberLoading = memberId.isNotEmpty;
    });
    if (memberId.isEmpty) return null;

    final request = _fetchMonitoring(memberId);
    request.then(
      (data) {
        if (!mounted || selection != _selection) return;
        setState(() {
          _monitoring = monitoringBelongsTo(data, memberId) ? data : null;
          _memberLoading = false;
        });
      },
      onError: (Object _) {
        if (!mounted || selection != _selection) return;
        setState(() => _memberLoading = false);
      },
    );
    return request;
  }

  Future<void> _openMember(Map<String, dynamic> member) async {
    final request = _selectMember(member);
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MonitoringMemberDetailScreen(
          member: member,
          load: _fetchMonitoring,
          initialRequest: request,
        ),
      ),
    );
  }

  List<Map<String, dynamic>> get _filteredMembers {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return _members;
    return _members.where((m) {
      final name = _memberName(m).toLowerCase();
      final email = (m['email'] ?? '').toString().toLowerCase();
      return name.contains(q) || email.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    final summary = (_monitoring?['summary'] is Map)
        ? Map<String, dynamic>.from(_monitoring!['summary'] as Map)
        : const <String, dynamic>{};

    return Scaffold(
      backgroundColor: _warmOffWhite,
      drawer: const NutraAdminDrawer(currentRoute: 'Monitoring'),
      appBar: AdminHeader(
        title: 'Monitoring',
        refreshTooltip: 'Refresh monitoring',
        onRefresh: _fetchMembers,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _forestGreen))
          : _error != null && _members.isEmpty
          ? _buildErrorState()
          : RefreshIndicator(
              color: _forestGreen,
              onRefresh: _fetchMembers,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                children: [
                  _buildHeroCard(summary),
                  const SizedBox(height: 16),
                  _buildMemberPickerSection(),
                ],
              ),
            ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.monitor_heart_outlined,
              size: 48,
              color: _mutedText,
            ),
            const SizedBox(height: 12),
            Text(
              _error ?? 'Something went wrong',
              textAlign: TextAlign.center,
              style: const TextStyle(color: _mutedText, fontSize: 14),
            ),
            const SizedBox(height: 14),
            ElevatedButton.icon(
              onPressed: _fetchMembers,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Retry'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _forestGreen,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeroCard(Map<String, dynamic> summary) {
    // Show "—" rather than invented numbers when a value is missing.
    String orDash(dynamic v, String unit) =>
        (v == null || _memberLoading) ? '—' : '$v$unit';
    final workoutMins = orDash(summary['workoutMinutesToday'], ' m');
    final calories = orDash(summary['caloriesBurnedToday'], '');
    final waterTarget = orDash(summary['waterTargetGlasses'], ' gl');

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _sageBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.monitor_heart_outlined, color: _forestGreen, size: 20),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Workout & Activity Monitoring',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: _inkText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Review logged exercises, durations, sets, reps, and daily activity across members.',
            style: TextStyle(fontSize: 12, color: _mutedText),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: _statTile('Members', '${_members.length}')),
              const SizedBox(width: 8),
              Expanded(child: _statTile('Workout', workoutMins)),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: _statTile('Calories', calories)),
              const SizedBox(width: 8),
              Expanded(child: _statTile('Water Target', waterTarget)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statTile(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: _warmOffWhite,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _sageBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: _mutedText,
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: _forestGreen,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMemberPickerSection() {
    final filtered = _filteredMembers;
    final selectedKey = _memberKey(_selectedMember);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _sageBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _searchController,
            onChanged: (v) => setState(() => _searchQuery = v),
            decoration: InputDecoration(
              hintText: 'Search member...',
              prefixIcon: const Icon(Icons.search_rounded, color: _forestGreen),
              suffixIcon: _searchQuery.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _searchQuery = '');
                      },
                    ),
              filled: true,
              fillColor: _warmOffWhite,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: _sageBorder),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: _sageBorder),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: _forestGreen, width: 1.5),
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (filtered.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: Text(
                  'No members found.',
                  style: TextStyle(color: _mutedText, fontSize: 13),
                ),
              ),
            )
          else
            // Every member, scrolling with the page (no nested scroll box).
            ListView.separated(
              key: const ValueKey('monitoring_member_list'),
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              itemCount: filtered.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final m = filtered[index];
                final name = _memberName(m);
                final email = (m['email'] ?? '').toString();
                final isSelected = _memberKey(m) == selectedKey;
                return InkWell(
                  key: ValueKey('monitoring_member_${_memberKey(m)}'),
                  onTap: () => _openMember(m),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected ? _sageSurface : Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isSelected ? _forestGreen : _sageBorder,
                        width: isSelected ? 1.5 : 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 18,
                          backgroundColor: isSelected
                              ? _forestGreen
                              : _sageSurface,
                          child: Text(
                            name[0].toUpperCase(),
                            style: TextStyle(
                              color: isSelected ? Colors.white : _forestGreen,
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                  color: _inkText,
                                ),
                              ),
                              if (email.isNotEmpty)
                                Text(
                                  email,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: _mutedText,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Icon(
                          isSelected
                              ? Icons.check_circle_rounded
                              : Icons.chevron_right_rounded,
                          color: isSelected ? _forestGreen : _mutedText,
                          size: 22,
                        ),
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
}
