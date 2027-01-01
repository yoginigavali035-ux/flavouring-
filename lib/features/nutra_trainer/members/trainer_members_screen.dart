import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/constants/api_constants.dart';
import '../trainer_navigation.dart';
import 'trainer_consultation_screen.dart';
import 'package:nutraite/core/extensions/string_extension.dart';
import 'package:nutraite/core/providers/auth_provider.dart';
import 'package:provider/provider.dart';

// ── Body composition trend row definitions (matches web TREND_ROWS) ──────────
const List<Map<String, String>> _kTrendRows = [
  {'label': 'Weight',        'key': 'weight',              'unit': 'kg'},
  {'label': 'Height',        'key': 'height',              'unit': 'cm'},
  {'label': 'Body Fat %',    'key': 'bodyFatPercent',      'unit': '%'},
  {'label': 'Muscle Mass',   'key': 'muscleMass',          'unit': 'kg'},
  {'label': 'Visceral Fat',  'key': 'visceralFat',         'unit': 'level'},
  {'label': 'Body Water %',  'key': 'bodyWaterPercent',    'unit': '%'},
  {'label': 'Bone Mass',     'key': 'boneMass',            'unit': 'kg'},
  {'label': 'Metabolic Age', 'key': 'metabolicAge',        'unit': 'yrs'},
  {'label': 'BMR',           'key': 'bmr',                 'unit': 'kcal'},
  {'label': 'Waist',         'key': 'measurements.waist',  'unit': 'cm'},
  {'label': 'Hip',           'key': 'measurements.hip',    'unit': 'cm'},
  {'label': 'Chest',         'key': 'measurements.chest',  'unit': 'cm'},
  {'label': 'Neck',          'key': 'measurements.neck',   'unit': 'cm'},
  {'label': 'Thigh',         'key': 'measurements.thigh',  'unit': 'cm'},
  {'label': 'Calf',          'key': 'measurements.calf',   'unit': 'cm'},
  {'label': 'MUAC',          'key': 'measurements.muac',   'unit': 'cm'},
];

dynamic _compVal(dynamic entry, String key) {
  if (key.startsWith('measurements.')) return entry['measurements']?[key.split('.')[1]];
  return entry[key];
}

List<Map<String, dynamic>> _pickTrendEntries(List<dynamic> history) {
  if (history.isEmpty) return [];
  final sorted = List<dynamic>.from(history)
    ..sort((a, b) {
      final ad = DateTime.tryParse(a['recordedAt']?.toString() ?? '') ?? DateTime(0);
      final bd = DateTime.tryParse(b['recordedAt']?.toString() ?? '') ?? DateTime(0);
      return ad.compareTo(bd);
    });
  if (sorted.length == 1) return [{'label': 'Day 1', 'entry': sorted[0]}];
  final first = DateTime.tryParse(sorted.first['recordedAt']?.toString() ?? '') ?? DateTime.now();
  final results = <Map<String, dynamic>>[];
  String? lastId;
  for (final days in [0, 30, 60, 90]) {
    final target = first.add(Duration(days: days));
    dynamic closest = sorted.first;
    Duration closestDiff = const Duration(days: 999999);
    for (final e in sorted) {
      final d = DateTime.tryParse(e['recordedAt']?.toString() ?? '') ?? DateTime(0);
      final diff = d.difference(target).abs();
      if (diff < closestDiff) { closest = e; closestDiff = diff; }
    }
    final id = closest['_id']?.toString() ?? closest['id']?.toString() ?? '';
    if (id != lastId) {
      results.add({'label': 'Day $days', 'entry': closest});
      lastId = id;
    }
  }
  return results;
}

// ═════════════════════════════════════════════════════════════════════════════
//  MAIN SCREEN
// ═════════════════════════════════════════════════════════════════════════════
class TrainerMembersScreen extends StatefulWidget {
  const TrainerMembersScreen({super.key});

  @override
  State<TrainerMembersScreen> createState() => _TrainerMembersScreenState();
}

class _TrainerMembersScreenState extends State<TrainerMembersScreen> {
  static const _teal = Color(BrandHex.staff);

  bool _isLoading = true;
  String _searchQuery = '';
  List<dynamic> _members = [];

  @override
  void initState() {
    super.initState();
    _fetchMembers();
  }

  Future<void> _fetchMembers() async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiService.get(ApiConstants.nutraTrainerClients);
      if (res.data['success'] == true && res.data['data'] is List) {
        _members = List<dynamic>.from(res.data['data']);
      }
    } catch (_) {}
    if (mounted) setState(() => _isLoading = false);
  }

  String _getMemberId(dynamic m) =>
      m['userId']?.toString() ??
      m['user']?['_id']?.toString() ??
      m['_id']?.toString() ??
      m['id']?.toString() ??
      '';

  String _getGoal(dynamic m) =>
      m['fitnessGoal']?.toString() ??
      m['goal']?.toString() ??
      m['healthGoal']?.toString() ??
      m['primaryGoal']?.toString() ??
      'General Wellness';

  List<dynamic> get _filtered {
    if (_searchQuery.trim().isEmpty) return _members;
    final q = _searchQuery.trim().toLowerCase();
    return _members.where((m) =>
        (m['name']?.toString().toLowerCase() ?? '').contains(q) ||
        (m['fullName']?.toString().toLowerCase() ?? '').contains(q) ||
        (m['email']?.toString().toLowerCase() ?? '').contains(q) ||
        (m['mobileNumber']?.toString() ?? '').contains(q) ||
        (m['phone']?.toString() ?? '').contains(q)).toList();
  }

  // ── Navigation helpers ────────────────────────────────────────────────────
  void _viewProfile(dynamic member) {
    showDialog(
      context: context,
      builder: (_) => _MemberProfileDialog(
        initialMember: Map<String, dynamic>.from(member),
        memberId: _getMemberId(member),
      ),
    );
  }

  Future<void> _editProfile(dynamic member) async {
    // Fetch full profile before editing (same as web)
    dynamic full = Map<String, dynamic>.from(member);
    try {
      final id = _getMemberId(member);
      if (id.isNotEmpty) {
        final res = await ApiService.get(ApiConstants.nutraClientProfileById(id));
        if (res.data['data'] != null) full = Map<String, dynamic>.from(res.data['data']);
      }
    } catch (_) {}
    if (!mounted) return;

    final result = await showDialog<Map<String, dynamic>?>(
      context: context,
      builder: (_) => _EditProfileDialog(member: full),
    );
    if (result != null && mounted) {
      final id = _getMemberId(member);
      if (id.isNotEmpty) {
        try { await ApiService.put(ApiConstants.nutraMemberUpdate(id), data: result); } catch (_) {}
      }
      setState(() => result.forEach((k, v) => member[k] = v));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Member profile updated!'.t), backgroundColor: Colors.green));
    }
  }

  void _openConsultation(dynamic member) {
    Navigator.push(context, MaterialPageRoute(
        builder: (_) => TrainerConsultationScreen(member: Map<String, dynamic>.from(member))));
  }

  // ── Workouts modal ────────────────────────────────────────────────────────
  List<Map<String, dynamic>> _parseRoutines(dynamic data) {
    if (data is List) return List<Map<String, dynamic>>.from(data.map((e) => Map<String, dynamic>.from(e)));
    if (data is Map) {
      final list = <Map<String, dynamic>>[];
      data.forEach((k, v) {
        if (v is List && v.isNotEmpty) list.add({'day': k.toString(), 'name': '$k Protocol', 'exercises': v});
      });
      return list;
    }
    return [];
  }

  void _showWorkouts(dynamic member) {
    List<dynamic> templates = [];
    bool loading = true;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
        if (loading) {
          () async {
            try {
              final res = await ApiService.get(ApiConstants.gymMemberTemplates(_getMemberId(member)));
              if (res.data['success'] == true && res.data['data'] is List) {
                templates = List<dynamic>.from(res.data['data']);
              }
            } catch (_) {}
            setS(() => loading = false);
          }();
        }

        return Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
          insetPadding: const EdgeInsets.all(20),
          child: Container(
            width: double.infinity,
            constraints: const BoxConstraints(maxHeight: 640),
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Container(padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: const Color(BrandHex.staffTint), borderRadius: BorderRadius.circular(14)),
                    child: const Icon(Icons.fitness_center_rounded, color: _teal, size: 22)),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Assigned Workouts', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Color(0xFF0f172a))),
                    Text(member['name'] ?? '', style: const TextStyle(fontSize: 12, color: Color(0xFF64748b))),
                  ])),
                  IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.pop(ctx)),
                ]),
                const SizedBox(height: 16),
                Expanded(
                  child: loading
                      ? const Center(child: CircularProgressIndicator(color: _teal))
                      : templates.isEmpty
                          ? Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                              const Icon(Icons.fitness_center_rounded, size: 48, color: Color(0xFFcbd5e1)),
                              const SizedBox(height: 12),
                              const Text('No workout templates assigned', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF94a3b8))),
                              SizedBox(height: 4),
                              Text('Member does not have any assigned plan yet'.t, style: TextStyle(fontSize: 12, color: Color(0xFF94a3b8))),
                            ]))
                          : ListView.builder(
                              itemCount: templates.length,
                              itemBuilder: (_, i) {
                                final t = templates[i];
                                final routines = _parseRoutines(t['routines']);
                                final name = t['name']?.toString() ?? 'Workout Plan';
                                final category = (t['category'] ?? t['goal'] ?? 'PLAN').toString().toUpperCase();
                                final duration = t['durationWeeks'] != null ? '${t['durationWeeks']} Weeks' : (t['duration'] ?? 'N/A').toString();
                                final days = (t['daysPerWeek'] ?? '--').toString();
                                final level = (t['level'] ?? 'All Levels').toString();
                                return Container(
                                  margin: const EdgeInsets.only(bottom: 12),
                                  decoration: BoxDecoration(color: const Color(0xFFf8fafc), borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFFe2e8f0))),
                                  child: Theme(
                                    data: Theme.of(ctx).copyWith(dividerColor: Colors.transparent),
                                    child: ExpansionTile(
                                      tilePadding: const EdgeInsets.all(16),
                                      title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                        Row(children: [
                                          Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                            decoration: BoxDecoration(color: _teal, borderRadius: BorderRadius.circular(8)),
                                            child: Text(category, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Colors.white))),
                                        ]),
                                        const SizedBox(height: 6),
                                        Text(name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF0f172a))),
                                        const SizedBox(height: 2),
                                        Text('$duration • $days Days/Week • $level', style: const TextStyle(fontSize: 11, color: Color(0xFF64748b))),
                                      ]),
                                      children: [
                                        Padding(
                                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: routines.isEmpty
                                                ? [const Text('No routines specified.', style: TextStyle(color: Color(0xFF94a3b8), fontSize: 12))]
                                                : routines.map((rt) {
                                                    final exList = rt['exercises'] is List ? List<dynamic>.from(rt['exercises']) : [];
                                                    return Container(
                                                      margin: const EdgeInsets.only(top: 10),
                                                      padding: const EdgeInsets.all(12),
                                                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFe2e8f0))),
                                                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                                        Row(children: [
                                                          Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                                            decoration: BoxDecoration(color: const Color(BrandHex.staffTint), borderRadius: BorderRadius.circular(6)),
                                                            child: Text(rt['day']?.toString() ?? 'Day', style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: _teal))),
                                                          const SizedBox(width: 8),
                                                          Expanded(child: Text(rt['name']?.toString() ?? 'Routine', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF0f172a)))),
                                                        ]),
                                                        const SizedBox(height: 8),
                                                        ...exList.map((ex) => Padding(
                                                          padding: const EdgeInsets.only(bottom: 4),
                                                          child: Row(children: [
                                                            const Icon(Icons.play_arrow_rounded, size: 12, color: _teal),
                                                            const SizedBox(width: 4),
                                                            Expanded(child: Text(
                                                              '${ex['name'] ?? 'Exercise'} · ${ex['sets'] ?? 3} sets × ${ex['reps'] ?? 12} reps${ex['rest'] != null ? ' · ${ex['rest']}s rest' : ''}',
                                                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                                                            )),
                                                          ]),
                                                        )),
                                                      ]),
                                                    );
                                                  }).toList(),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }),
                ),
              ],
            ),
          ),
        );
      }),
    );
  }

  // ── Build ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    final list = _filtered;
    return Scaffold(
      backgroundColor: const Color(0xFFf8fafc),
      drawer: const NutraTrainerDrawer(currentRoute: 'Members'),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        iconTheme: IconThemeData(color: Color(0xFF0f172a)),
        title: Text('Members Portfolio'.t, style: TextStyle(color: Color(0xFF0f172a), fontWeight: FontWeight.bold, fontSize: 18)),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: _teal))
          : RefreshIndicator(
              onRefresh: _fetchMembers,
              color: _teal,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Stats strip
                    Row(children: [
                      _statChip('Total Portfolio', '${_members.length}', Icons.people_rounded, _teal, const Color(BrandHex.staffTint)),
                      const SizedBox(width: 10),
                      _statChip('Critical Checks', '3', Icons.warning_amber_rounded, Colors.amber.shade700, const Color(0xFFfef3c7)),
                      const SizedBox(width: 10),
                      _statChip('Success Score', '92%', Icons.emoji_events_rounded, Colors.green, const Color(0xFFd1fae5)),
                    ]),
                    const SizedBox(height: 20),

                    // Search
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), border: Border.all(color: const Color(0xFFe2e8f0))),
                      child: Row(children: [
                        const Icon(Icons.search_rounded, color: Color(0xFF94a3b8), size: 22),
                        const SizedBox(width: 12),
                        Expanded(child: TextField(
                          onChanged: (v) => setState(() => _searchQuery = v),
                          style: const TextStyle(fontSize: 14, color: Color(0xFF0f172a)),
                          decoration: const InputDecoration(hintText: 'Search members...', hintStyle: TextStyle(color: Color(0xFF94a3b8), fontSize: 14), border: InputBorder.none),
                        )),
                        if (_searchQuery.isNotEmpty)
                          IconButton(icon: const Icon(Icons.close_rounded, color: Color(0xFF94a3b8), size: 18), onPressed: () => setState(() => _searchQuery = '')),
                      ]),
                    ),
                    const SizedBox(height: 20),

                    // List
                    if (list.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(48),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(28), border: Border.all(color: const Color(0xFFe2e8f0))),
                        child: Center(child: Column(children: [
                          const Icon(Icons.group_outlined, size: 56, color: Color(0xFFcbd5e1)),
                          const SizedBox(height: 12),
                          Text(_searchQuery.isNotEmpty ? 'No members found' : 'No members yet',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF94a3b8))),
                          const SizedBox(height: 4),
                          Text(_searchQuery.isNotEmpty ? 'Try a different search term' : 'Members will appear once assigned',
                              style: const TextStyle(fontSize: 12, color: Color(0xFF94a3b8))),
                        ])),
                      )
                    else
                      Column(children: list.map(_buildCard).toList()),
                    const SizedBox(height: 32),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _statChip(String label, String val, IconData icon, Color color, Color bg) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFe2e8f0)),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 8, offset: const Offset(0, 2))],
        ),
        child: Column(children: [
          Container(padding: const EdgeInsets.all(6), decoration: BoxDecoration(color: bg, shape: BoxShape.circle), child: Icon(icon, color: color, size: 15)),
          const SizedBox(height: 5),
          Text(val, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Color(0xFF0f172a))),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(fontSize: 8, fontWeight: FontWeight.w700, color: Color(0xFF94a3b8), letterSpacing: 0.2), textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis),
        ]),
      ),
    );
  }

  Widget _buildCard(dynamic m) {
    final initial = (m['name']?.toString().isNotEmpty == true) ? m['name'][0].toUpperCase() : 'M';
    final phone = m['mobileNumber']?.toString() ?? m['phone']?.toString() ?? '';
    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white, borderRadius: BorderRadius.circular(28),
        border: Border.all(color: const Color(0xFFe2e8f0)),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 52, height: 52,
            decoration: BoxDecoration(color: const Color(BrandHex.staffTint), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(BrandHex.staffTintStrong))),
            child: Center(child: Text(initial, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 20, color: _teal)))),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(m['name']?.toString() ?? 'Member', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Color(0xFF0f172a))),
            const SizedBox(height: 2),
            Text(m['email']?.toString() ?? 'No email', style: const TextStyle(fontSize: 12, color: Color(0xFF64748b)), overflow: TextOverflow.ellipsis),
          ])),
        ]),
        const SizedBox(height: 16),

        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(color: const Color(0xFFf8fafc), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFf1f5f9))),
          child: Column(children: [
            _metricRow('Goal', _getGoal(m), valueColor: _teal),
            const Divider(color: Color(0xFFe2e8f0), height: 12),
            _metricRow('Weight', m['weight'] != null ? '${m['weight']} kg' : '--'),
            const Divider(color: Color(0xFFe2e8f0), height: 12),
            _metricRow('Latest BMI', m['bmi']?.toString() ?? '--'),
            if (phone.isNotEmpty) ...[
              const Divider(color: Color(0xFFe2e8f0), height: 12),
              _metricRow('Phone', phone),
            ],
          ]),
        ),
        const SizedBox(height: 14),
        const Divider(color: Color(0xFFf1f5f9)),
        const SizedBox(height: 10),

        Row(children: [
          Expanded(child: ElevatedButton.icon(
            onPressed: () => _openConsultation(m),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.indigo.shade50, foregroundColor: Colors.indigo.shade700,
              padding: const EdgeInsets.symmetric(vertical: 11),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), elevation: 0),
            icon: const Icon(Icons.assignment_ind_rounded, size: 16),
            label: const Text('Assessment', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
          )),
          const SizedBox(width: 8),
          _iconBtn(Icons.visibility_rounded, _teal, const Color(BrandHex.staffTint), 'View Profile', () => _viewProfile(m)),
          const SizedBox(width: 8),
          _iconBtn(Icons.edit_rounded, Colors.white, _teal, 'Edit Profile', () => _editProfile(m)),
          const SizedBox(width: 8),
          _iconBtn(Icons.fitness_center_rounded, const Color(0xFF64748b), const Color(0xFFf1f5f9), 'Workouts', () => _showWorkouts(m)),
        ]),
      ]),
    );
  }

  Widget _metricRow(String label, String value, {Color valueColor = const Color(0xFF0f172a)}) {
    return Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
      Text(label, style: const TextStyle(fontSize: 12, color: Color(0xFF64748b))),
      Text(value, style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: valueColor)),
    ]);
  }

  Widget _iconBtn(IconData icon, Color iconColor, Color bg, String tooltip, VoidCallback onTap) {
    return IconButton(
      icon: Icon(icon, color: iconColor, size: 18),
      tooltip: tooltip,
      onPressed: onTap,
      style: IconButton.styleFrom(
        backgroundColor: bg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        padding: const EdgeInsets.all(10),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
//  MEMBER PROFILE DIALOG  (Profile tab + Body Composition tab)
// ═════════════════════════════════════════════════════════════════════════════
class _MemberProfileDialog extends StatefulWidget {
  final Map<String, dynamic> initialMember;
  final String memberId;
  const _MemberProfileDialog({required this.initialMember, required this.memberId});

  @override
  State<_MemberProfileDialog> createState() => _MemberProfileDialogState();
}

class _MemberProfileDialogState extends State<_MemberProfileDialog>
    with SingleTickerProviderStateMixin {
  static const _teal = Color(BrandHex.staff);

  late final TabController _tab;
  Map<String, dynamic> _member = {};
  bool _profileLoading = true;
  List<dynamic> _compHistory = [];
  bool _compLoading = true;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 2, vsync: this);
    _member = Map<String, dynamic>.from(widget.initialMember);
    _fetchAll();
  }

  Future<void> _fetchAll() async {
    // Fetch full profile + body composition in parallel
    await Future.wait([_fetchProfile(), _fetchBodyComp()]);
  }

  Future<void> _fetchProfile() async {
    try {
      if (widget.memberId.isNotEmpty) {
        final res = await ApiService.get(ApiConstants.nutraClientProfileById(widget.memberId));
        if (res.data['data'] != null && mounted) {
          setState(() => _member = Map<String, dynamic>.from(res.data['data']));
        }
      }
    } catch (_) {}
    if (mounted) setState(() => _profileLoading = false);
  }

  Future<void> _fetchBodyComp() async {
    try {
      if (widget.memberId.isNotEmpty) {
        final res = await ApiService.get(ApiConstants.nutraTrainerBodyComposition(widget.memberId));
        if (res.data['success'] == true && res.data['data'] is List && mounted) {
          setState(() => _compHistory = List<dynamic>.from(res.data['data']));
        }
      }
    } catch (_) {}
    if (mounted) setState(() => _compLoading = false);
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  String _formatDate(dynamic val) {
    if (val == null) return 'N/A';
    final dt = DateTime.tryParse(val.toString());
    if (dt == null) return val.toString();
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    final m = _member;
    final trendEntries = _pickTrendEntries(_compHistory);

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      insetPadding: const EdgeInsets.all(16),
      child: Container(
        width: double.infinity,
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.88),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Identity header ──────────────────────────────────────────
            Container(
              padding: const EdgeInsets.fromLTRB(22, 22, 16, 18),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: Color(0xFFf1f5f9))),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  // Avatar
                  Container(
                    width: 68, height: 68,
                    decoration: BoxDecoration(color: const Color(BrandHex.staffTint), borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(BrandHex.staffTintStrong))),
                    child: _profileLoading
                        ? const Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: _teal)))
                        : Center(child: Text(
                            (m['name']?.toString().isNotEmpty == true) ? m['name'][0].toUpperCase() : 'M',
                            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: _teal))),
                  ),
                  const SizedBox(width: 14),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text(m['name']?.toString() ?? 'Member',
                          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Color(0xFF0f172a)))),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(color: _teal, borderRadius: BorderRadius.circular(10)),
                        child: Text((m['status']?.toString() ?? 'Active').toUpperCase(),
                            style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Colors.white, letterSpacing: 0.5))),
                    ]),
                    const SizedBox(height: 6),
                    Row(children: [
                      const Icon(Icons.mail_outline_rounded, size: 14, color: _teal),
                      const SizedBox(width: 6),
                      Expanded(child: Text(m['email']?.toString() ?? 'No email',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF64748b)), overflow: TextOverflow.ellipsis)),
                    ]),
                    const SizedBox(height: 4),
                    Row(children: [
                      const Icon(Icons.phone_outlined, size: 14, color: _teal),
                      const SizedBox(width: 6),
                      Expanded(child: Text(m['mobileNumber']?.toString() ?? m['phone']?.toString() ?? 'N/A',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF64748b)),
                          overflow: TextOverflow.ellipsis)),
                    ]),
                    const SizedBox(height: 10),
                    Wrap(spacing: 8, runSpacing: 6, children: [
                      _badge(Icons.flag_rounded, m['fitnessGoal']?.toString() ?? 'General Fitness', Colors.amber.shade700, const Color(0xFFfef3c7)),
                      _badge(Icons.shield_rounded, m['membershipPlan']?.toString() ?? 'Basic Plan', _teal, const Color(BrandHex.staffTint)),
                    ]),
                  ])),
                  IconButton(icon: const Icon(Icons.close_rounded, color: Color(0xFF64748b)), onPressed: () => Navigator.pop(context)),
                ]),
              ]),
            ),

            // ── Tabs ─────────────────────────────────────────────────────
            Container(
              decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFf1f5f9)))),
              child: TabBar(
                controller: _tab,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                labelColor: _teal,
                unselectedLabelColor: const Color(0xFF94a3b8),
                indicatorColor: _teal,
                indicatorWeight: 2.5,
                labelStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 0.5),
                tabs: [
                  const Tab(text: 'PROFILE'),
                  Tab(text: 'BODY COMP.${_compHistory.isNotEmpty ? " (${_compHistory.length})" : ""}'),
                ],
              ),
            ),

            // ── Tab content ───────────────────────────────────────────────
            Expanded(
              child: TabBarView(
                controller: _tab,
                children: [
                  // ── Profile tab ──────────────────────────────────────
                  SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      // Clinical grid
                      Row(children: [
                        _clinicalBox('HEIGHT', '${m['height'] ?? '0'}', 'cm'),
                        const SizedBox(width: 8),
                        _clinicalBox('WEIGHT', '${m['weight'] ?? '0'}', 'kg'),
                        const SizedBox(width: 8),
                        _clinicalBox('BODY BMI', '${m['bmi'] ?? '0'}', 'pts'),
                        const SizedBox(width: 8),
                        _clinicalBox('AGE', '${m['age'] ?? '0'}', 'yrs'),
                      ]),
                      const SizedBox(height: 24),

                      // Plan Details + Profile Details
                      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          _sectionLabel('Plan Details', const Color(BrandHex.staff)),
                          const SizedBox(height: 10),
                          Container(padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(color: const Color(0xFFf8fafc), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFf1f5f9))),
                            child: Column(children: [
                              _infoRow('Start Date', _formatDate(m['startDate'])),
                              const Divider(color: Color(0xFFe2e8f0), height: 14),
                              _infoRow('End Date', _formatDate(m['endDate']), accent: true),
                            ])),
                        ])),
                        const SizedBox(width: 14),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          _sectionLabel('Profile Details', Colors.indigo),
                          const SizedBox(height: 10),
                          Container(padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(color: const Color(0xFFf8fafc), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFf1f5f9))),
                            child: Column(children: [
                              _infoRow('DOB', _formatDate(m['dateOfBirth'])),
                              const Divider(color: Color(0xFFe2e8f0), height: 14),
                              _infoRow('Gender', m['gender']?.toString() ?? 'Not Specified'),
                            ])),
                        ])),
                      ]),
                      const SizedBox(height: 20),

                      // Address
                      _sectionLabel('Address', const Color(BrandHex.staff)),
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(color: const Color(0xFFf8fafc), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFf1f5f9))),
                        child: Row(children: [
                          const Icon(Icons.location_on_rounded, size: 15, color: _teal),
                          const SizedBox(width: 8),
                          Expanded(child: Text(
                            [m['address'], m['city'], m['state']].where((e) => e != null && e.toString().isNotEmpty).join(', ').isNotEmpty
                                ? [m['address'], m['city'], m['state']].where((e) => e != null && e.toString().isNotEmpty).join(', ')
                                : 'Address not available',
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF334155)),
                          )),
                        ]),
                      ),
                      const SizedBox(height: 20),

                      // Emergency contact
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(color: const Color(0xFFfff1f2), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFffe4e6))),
                        child: Row(children: [
                          Container(
                            width: 44, height: 44,
                            decoration: BoxDecoration(color: Colors.red.shade50, borderRadius: BorderRadius.circular(14)),
                            child: const Icon(Icons.emergency_rounded, color: Colors.redAccent, size: 22)),
                          const SizedBox(width: 14),
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            const Text('EMERGENCY CONTACT', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: Colors.redAccent, letterSpacing: 0.5)),
                            const SizedBox(height: 3),
                            Text(m['emergencyContactPerson']?.toString() ?? 'No Access',
                                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Color(0xFF0f172a))),
                          ])),
                          Flexible(child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                            const Text('PHONE', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: Color(0xFF94a3b8), letterSpacing: 0.5)),
                            const SizedBox(height: 3),
                            Text(m['emergencyContactNumber']?.toString() ?? 'N/A',
                                textAlign: TextAlign.right,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Color(0xFF0f172a))),
                          ])),
                        ]),
                      ),
                    ]),
                  ),

                  // ── Body Composition tab ─────────────────────────────
                  _compLoading
                      ? const Center(child: CircularProgressIndicator(color: _teal))
                      : trendEntries.isEmpty
                          ? Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                              const Icon(Icons.bar_chart_rounded, size: 48, color: Color(0xFFcbd5e1)),
                              const SizedBox(height: 14),
                              const Text('No body composition data recorded yet.',
                                  style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF94a3b8))),
                              SizedBox(height: 4),
                              Text('Member must log entries from their Health page.'.t,
                                  style: TextStyle(fontSize: 12, color: Color(0xFFcbd5e1))),
                            ]))
                          : SingleChildScrollView(
                              padding: const EdgeInsets.all(20),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                const Text('EXPECTED BODY COMPOSITION TREND REPORT',
                                    style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: Color(0xFF94a3b8), letterSpacing: 1.0)),
                                const SizedBox(height: 12),
                                SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(color: const Color(0xFFe2e8f0)),
                                    ),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(16),
                                      child: Table(
                                        defaultColumnWidth: const IntrinsicColumnWidth(),
                                        border: const TableBorder(
                                          horizontalInside: BorderSide(color: Color(0xFFf1f5f9)),
                                          verticalInside: BorderSide(color: Color(0xFFf1f5f9)),
                                        ),
                                        children: [
                                          // Header row
                                          TableRow(
                                            decoration: const BoxDecoration(color: Color(BrandHex.staffTint)),
                                            children: [
                                              const Padding(
                                                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                                child: Text('PARAMETER', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: Color(0xFF64748b), letterSpacing: 0.8)),
                                              ),
                                              ...trendEntries.map((t) {
                                                final entry = t['entry'] as dynamic;
                                                final dt = DateTime.tryParse(entry['recordedAt']?.toString() ?? '');
                                                final dateStr = dt != null
                                                    ? '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year.toString().substring(2)}'
                                                    : '';
                                                return Padding(
                                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                                  child: Column(children: [
                                                    Text(t['label'] as String, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: _teal, letterSpacing: 0.8)),
                                                    if (dateStr.isNotEmpty)
                                                      Text(dateStr, style: const TextStyle(fontSize: 9, color: Color(0xFF94a3b8), fontWeight: FontWeight.w600)),
                                                  ]),
                                                );
                                              }),
                                            ],
                                          ),
                                          // Data rows
                                          ..._kTrendRows.asMap().entries.map((entry) {
                                            final idx = entry.key;
                                            final row = entry.value;
                                            final hasData = trendEntries.any((t) => _compVal(t['entry'], row['key']!) != null);
                                            if (!hasData) return null;
                                            final firstVal = _compVal(trendEntries.first['entry'], row['key']!);
                                            final lastVal = trendEntries.length > 1 ? _compVal(trendEntries.last['entry'], row['key']!) : null;
                                            final improved = lastVal != null && firstVal != null && (lastVal as num) < (firstVal as num);
                                            return TableRow(
                                              decoration: BoxDecoration(color: idx.isEven ? Colors.white : const Color(0xFFf8fafc)),
                                              children: [
                                                Padding(
                                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                                  child: Text(row['label']!.t, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Color(0xFF334155))),
                                                ),
                                                ...trendEntries.asMap().entries.map((te) {
                                                  final ti = te.key;
                                                  final val = _compVal(te.value['entry'], row['key']!);
                                                  final isLast = ti == trendEntries.length - 1 && trendEntries.length > 1;
                                                  return Padding(
                                                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                                    child: val != null
                                                        ? Text('$val ${row['unit']}',
                                                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: isLast && improved ? _teal : const Color(0xFF334155)),
                                                            textAlign: TextAlign.center)
                                                        : const Text('—', style: TextStyle(color: Color(0xFFcbd5e1)), textAlign: TextAlign.center),
                                                  );
                                                }),
                                              ],
                                            );
                                          }).whereType<TableRow>().toList(),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  '${_compHistory.length} total ${_compHistory.length == 1 ? 'entry' : 'entries'} recorded.${trendEntries.length < 4 ? ' More data points will appear as the member logs progress.' : ''}',
                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF94a3b8)),
                                ),
                              ]),
                            ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _badge(IconData icon, String text, Color color, Color bg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 12, color: color),
        const SizedBox(width: 5),
        Text(text, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: color, letterSpacing: 0.3), maxLines: 1, overflow: TextOverflow.ellipsis),
      ]),
    );
  }

  Widget _clinicalBox(String label, String value, String unit) {
    return Expanded(child: Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(color: const Color(BrandHex.staffTint).withOpacity(0.5), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(BrandHex.staffTintStrong))),
      child: Column(children: [
        Text(label, style: const TextStyle(fontSize: 8, fontWeight: FontWeight.w900, color: _teal, letterSpacing: 0.5)),
        const SizedBox(height: 4),
        Text(value, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Color(0xFF0f172a))),
        Text(unit, style: const TextStyle(fontSize: 9, color: _teal, fontWeight: FontWeight.bold)),
      ]),
    ));
  }

  Widget _sectionLabel(String text, Color dotColor) {
    return Row(children: [
      Container(width: 5, height: 5, decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle)),
      const SizedBox(width: 7),
      Text(text.toUpperCase(), style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: Color(0xFF94a3b8), letterSpacing: 1.0)),
    ]);
  }

  Widget _infoRow(String label, String value, {bool accent = false}) {
    return Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
      Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF64748b))),
      const SizedBox(width: 8),
      Flexible(child: Text(
        value,
        textAlign: TextAlign.right,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: accent ? _teal : const Color(0xFF0f172a)),
      )),
    ]);
  }
}

// ═════════════════════════════════════════════════════════════════════════════
//  EDIT PROFILE DIALOG  (Full form – mirrors web NutraMemberProfileEditor)
// ═════════════════════════════════════════════════════════════════════════════
class _EditProfileDialog extends StatefulWidget {
  final Map<String, dynamic> member;
  const _EditProfileDialog({required this.member});

  @override
  State<_EditProfileDialog> createState() => _EditProfileDialogState();
}

class _EditProfileDialogState extends State<_EditProfileDialog> {
  static const _teal = Color(BrandHex.staff);

  bool _saving = false;
  bool _goalsLoading = true;
  List<dynamic> _goalsList = [];

  // ── Controllers ────────────────────────────────────────────────────────
  late final Map<String, TextEditingController> _c;

  // ── Dropdown state ─────────────────────────────────────────────────────
  String _gender = '';
  String _fitnessGoal = '';
  String _foodAllergies = 'No';
  String _currentDiet = '';
  String _healthConditions = 'No';
  String _medications = 'No';
  String _smokeOrAlcohol = 'No';
  String _stressLevel = '';

  @override
  void initState() {
    super.initState();
    _c = {
      for (final k in [
        'firstName', 'lastName', 'email', 'mobile', 'dob',
        'weight', 'height', 'medical',
        'address', 'city', 'state', 'zip',
        'emergencyContact', 'emergencyPhone', 'notes',
        'foodAllergiesSpecify', 'favoriteFoods', 'dislikedFoods',
        'healthConditionsSpecify', 'medicationsSpecify',
        'exerciseRoutine', 'sleepHours', 'dailySchedule',
        'smokeOrAlcoholSpecify', 'remarks',
      ]) k: TextEditingController(),
    };
    _populate();
    _fetchGoals();
  }

  void _populate() {
    final m = widget.member;
    final nameParts = (m['name']?.toString() ?? '').split(' ');
    _c['firstName']!.text = m['firstName']?.toString() ?? (nameParts.isNotEmpty ? nameParts.first : '');
    _c['lastName']!.text = m['lastName']?.toString() ?? (nameParts.length > 1 ? nameParts.skip(1).join(' ') : '');
    _c['email']!.text = m['email']?.toString() ?? '';
    _c['mobile']!.text = m['mobileNumber']?.toString() ?? m['phone']?.toString() ?? '';
    final dob = m['dateOfBirth'];
    if (dob != null) {
      final dt = DateTime.tryParse(dob.toString());
      _c['dob']!.text = dt != null ? '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}' : dob.toString();
    }
    _gender = m['gender']?.toString() ?? '';
    _c['weight']!.text = m['weight']?.toString() ?? '';
    _c['height']!.text = m['height']?.toString() ?? '';
    _fitnessGoal = m['fitnessGoal']?.toString() ?? m['fitnessGoals']?.toString() ?? '';
    _c['medical']!.text = m['medicalConditions']?.toString() ?? '';
    _c['address']!.text = m['address']?.toString() ?? '';
    _c['city']!.text = m['city']?.toString() ?? '';
    _c['state']!.text = m['state']?.toString() ?? '';
    _c['zip']!.text = m['zipCode']?.toString() ?? '';
    _c['emergencyContact']!.text = m['emergencyContactPerson']?.toString() ?? '';
    _c['emergencyPhone']!.text = m['emergencyContactNumber']?.toString() ?? '';
    _c['notes']!.text = m['notes']?.toString() ?? '';

    // Consultation form extraction
    final cf = m['consultationForm'];
    final dietary = cf?['dietaryInformation'] ?? {};
    final healthF = cf?['healthFitnessInformation'] ?? {};
    final lifestyle = cf?['lifestyleInformation'] ?? {};
    final recall = cf?['recallReport'] ?? {};

    _foodAllergies = dietary['foodAllergies']?.toString() ?? 'No';
    _c['foodAllergiesSpecify']!.text = dietary['foodAllergiesSpecify']?.toString() ?? '';
    _currentDiet = dietary['currentDiet']?.toString() ?? '';
    _c['favoriteFoods']!.text = dietary['favoriteFoods']?.toString() ?? '';
    _c['dislikedFoods']!.text = dietary['dislikedFoods']?.toString() ?? '';
    _healthConditions = healthF['healthConditions']?.toString() ?? 'No';
    _c['healthConditionsSpecify']!.text = healthF['healthConditionsSpecify']?.toString() ?? '';
    _medications = healthF['medications']?.toString() ?? 'No';
    _c['medicationsSpecify']!.text = healthF['medicationsSpecify']?.toString() ?? '';
    _c['exerciseRoutine']!.text = healthF['exerciseRoutine']?.toString() ?? '';
    _c['sleepHours']!.text = healthF['sleepHours']?.toString() ?? '';
    _c['dailySchedule']!.text = lifestyle['dailySchedule']?.toString() ?? '';
    _smokeOrAlcohol = lifestyle['smokeOrAlcohol']?.toString() ?? 'No';
    _c['smokeOrAlcoholSpecify']!.text = lifestyle['smokeOrAlcoholSpecify']?.toString() ?? '';
    _stressLevel = lifestyle['stressLevel']?.toString() ?? '';
    _c['remarks']!.text = recall['remarks']?.toString() ?? '';
  }

  Future<void> _fetchGoals() async {
    try {
      final res = await ApiService.get(ApiConstants.nutraPlanGoalsTrainer);
      if (res.data['data'] is List) {
        _goalsList = List<dynamic>.from(res.data['data']);
      }
    } catch (_) {
      try {
        final res = await ApiService.get(ApiConstants.nutraPlanGoalsAdmin);
        if (res.data['data'] is List) _goalsList = List<dynamic>.from(res.data['data']);
      } catch (_) {}
    }
    if (mounted) setState(() => _goalsLoading = false);
  }

  @override
  void dispose() {
    for (final ctrl in _c.values) ctrl.dispose();
    super.dispose();
  }

  Map<String, dynamic> _buildPayload() {
    final firstName = _c['firstName']!.text.trim();
    final lastName = _c['lastName']!.text.trim();
    return {
      'name': '$firstName $lastName'.trim(),
      'email': _c['email']!.text.trim(),
      'mobileNumber': _c['mobile']!.text.trim(),
      'dateOfBirth': _c['dob']!.text,
      'gender': _gender,
      'weight': _c['weight']!.text,
      'height': _c['height']!.text,
      'fitnessGoal': _fitnessGoal,
      'medicalConditions': _c['medical']!.text,
      'address': _c['address']!.text,
      'city': _c['city']!.text,
      'state': _c['state']!.text,
      'zipCode': _c['zip']!.text,
      'emergencyContactPerson': _c['emergencyContact']!.text,
      'emergencyContactNumber': _c['emergencyPhone']!.text,
      'notes': _c['notes']!.text,
      'consultationForm': {
        'clientInformation': {
          'name': '$firstName $lastName'.trim(),
          'email': _c['email']!.text.trim(),
          'contactNumber': _c['mobile']!.text.trim(),
          'gender': _gender,
          'dob': _c['dob']!.text,
        },
        'dietaryInformation': {
          'foodAllergies': _foodAllergies,
          'foodAllergiesSpecify': _c['foodAllergiesSpecify']!.text,
          'currentDiet': _currentDiet,
          'favoriteFoods': _c['favoriteFoods']!.text,
          'dislikedFoods': _c['dislikedFoods']!.text,
        },
        'healthFitnessInformation': {
          'healthGoals': _fitnessGoal,
          'healthConditions': _healthConditions,
          'healthConditionsSpecify': _c['healthConditionsSpecify']!.text,
          'medications': _medications,
          'medicationsSpecify': _c['medicationsSpecify']!.text,
          'exerciseRoutine': _c['exerciseRoutine']!.text,
          'sleepHours': _c['sleepHours']!.text,
        },
        'lifestyleInformation': {
          'dailySchedule': _c['dailySchedule']!.text,
          'smokeOrAlcohol': _smokeOrAlcohol,
          'smokeOrAlcoholSpecify': _c['smokeOrAlcoholSpecify']!.text,
          'stressLevel': _stressLevel,
        },
        'recallReport': {'remarks': _c['remarks']!.text},
      },
    };
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      insetPadding: const EdgeInsets.all(14),
      child: Container(
        width: double.infinity,
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.90),
        child: Column(children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 18, 14, 16),
            child: Row(children: [
              Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: const Color(BrandHex.staffTint), borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.edit_note_rounded, color: _teal, size: 22)),
              SizedBox(width: 12),
              Text('Edit Member Profile'.t, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF0f172a))),
              const Spacer(),
              IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.pop(context)),
            ]),
          ),
          const Divider(height: 1, color: Color(0xFFf1f5f9)),

          // Form body
          Expanded(child: SingleChildScrollView(
            padding: const EdgeInsets.all(18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [

              // ── Personal Details ──────────────────────────────────────
              _section('Personal Details', Icons.person_rounded, Column(children: [
                Row(children: [
                  Expanded(child: _field('First Name', _c['firstName']!)),
                  const SizedBox(width: 12),
                  Expanded(child: _field('Last Name', _c['lastName']!)),
                ]),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(child: _field('Email Address', _c['email']!, keyboard: TextInputType.emailAddress)),
                  const SizedBox(width: 12),
                  Expanded(child: _field('Mobile Number', _c['mobile']!, keyboard: TextInputType.phone)),
                ]),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(child: _field('Date of Birth (YYYY-MM-DD)', _c['dob']!)),
                  const SizedBox(width: 12),
                  Expanded(child: _dropdown('Gender', _gender, ['', 'Male', 'Female', 'Other'], (v) => setState(() => _gender = v!))),
                ]),
              ])),
              const SizedBox(height: 16),

              // ── Vital Metrics & Goals ─────────────────────────────────
              _section('Vital Metrics & Goals', Icons.monitor_heart_rounded, Column(children: [
                Row(children: [
                  Expanded(child: _field('Weight (kg)', _c['weight']!, keyboard: TextInputType.number)),
                  const SizedBox(width: 12),
                  Expanded(child: _field('Height (cm)', _c['height']!, keyboard: TextInputType.number)),
                ]),
                const SizedBox(height: 12),
                _goalsLoading
                    ? const Center(child: Padding(padding: EdgeInsets.all(8), child: CircularProgressIndicator(color: _teal, strokeWidth: 2)))
                    : _dropdown(
                        'Fitness Goal',
                        _goalsList.any((g) => g['name']?.toString() == _fitnessGoal) ? _fitnessGoal : '',
                        ['', ..._goalsList.map((g) => g['name']?.toString() ?? '').where((n) => n.isNotEmpty)],
                        (v) => setState(() => _fitnessGoal = v ?? ''),
                      ),
                const SizedBox(height: 12),
                _field('Medical Conditions', _c['medical']!),
              ])),
              const SizedBox(height: 16),

              // ── Address Details ───────────────────────────────────────
              _section('Address Details', Icons.location_on_rounded, Column(children: [
                _field('Street Address', _c['address']!),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(child: _field('City', _c['city']!)),
                  const SizedBox(width: 10),
                  Expanded(child: _field('State', _c['state']!)),
                  const SizedBox(width: 10),
                  Expanded(child: _field('Zip Code', _c['zip']!)),
                ]),
              ])),
              const SizedBox(height: 16),

              // ── Emergency Protocol ────────────────────────────────────
              _section('Emergency Protocol', Icons.emergency_rounded, Column(children: [
                Row(children: [
                  Expanded(child: _field('Contact Person', _c['emergencyContact']!)),
                  const SizedBox(width: 12),
                  Expanded(child: _field('Emergency Phone', _c['emergencyPhone']!, keyboard: TextInputType.phone)),
                ]),
                const SizedBox(height: 12),
                _field('Additional Notes', _c['notes']!),
              ])),
              const SizedBox(height: 16),

              // ── Consultation Form ─────────────────────────────────────
              _section('Consultation Form', Icons.assignment_rounded, Column(children: [
                Row(children: [
                  Expanded(child: _dropdown('Food Allergies', _foodAllergies, ['No', 'Yes'], (v) => setState(() => _foodAllergies = v ?? 'No'))),
                  const SizedBox(width: 12),
                  Expanded(child: _field('If yes, specify', _c['foodAllergiesSpecify']!)),
                ]),
                const SizedBox(height: 12),
                _dropdown('Current Diet', _currentDiet, ['', 'Vegetarian', 'Non-vegetarian', 'Vegan', 'Gluten-free', 'Lactose intolerant', 'Other'], (v) => setState(() => _currentDiet = v ?? '')),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(child: _field('Favorite Foods', _c['favoriteFoods']!)),
                  const SizedBox(width: 12),
                  Expanded(child: _field('Foods Disliked', _c['dislikedFoods']!)),
                ]),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(child: _dropdown('Health Conditions?', _healthConditions, ['No', 'Yes'], (v) => setState(() => _healthConditions = v ?? 'No'))),
                  const SizedBox(width: 12),
                  Expanded(child: _field('If yes, specify', _c['healthConditionsSpecify']!)),
                ]),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(child: _dropdown('On Medications?', _medications, ['No', 'Yes'], (v) => setState(() => _medications = v ?? 'No'))),
                  const SizedBox(width: 12),
                  Expanded(child: _field('If yes, specify', _c['medicationsSpecify']!)),
                ]),
                const SizedBox(height: 12),
                _field('Current Exercise Routine', _c['exerciseRoutine']!, maxLines: 3),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(child: _field('Sleep Hours/Night', _c['sleepHours']!, keyboard: TextInputType.number)),
                  const SizedBox(width: 12),
                  Expanded(child: _dropdown('Smoke / Alcohol', _smokeOrAlcohol, ['No', 'Yes'], (v) => setState(() => _smokeOrAlcohol = v ?? 'No'))),
                ]),
                const SizedBox(height: 12),
                _field('Typical Daily Schedule', _c['dailySchedule']!, maxLines: 3),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(child: _field('If yes, specify', _c['smokeOrAlcoholSpecify']!)),
                  const SizedBox(width: 12),
                  Expanded(child: _dropdown('Stress Level', _stressLevel, ['', 'Low', 'Medium', 'High'], (v) => setState(() => _stressLevel = v ?? ''))),
                ]),
                const SizedBox(height: 12),
                _field('24 Hour Recall Report / Remarks', _c['remarks']!, maxLines: 4),
              ])),
              const SizedBox(height: 8),
            ]),
          )),

          // Footer buttons
          Container(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFf1f5f9)))),
            child: Row(children: [
              Expanded(child: TextButton(
                onPressed: _saving ? null : () => Navigator.pop(context),
                style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                child: const Text('Cancel', style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF64748b))),
              )),
              const SizedBox(width: 12),
              Expanded(flex: 2, child: ElevatedButton.icon(
                onPressed: _saving ? null : () async {
                  setState(() => _saving = true);
                  await Future.delayed(const Duration(milliseconds: 200));
                  if (mounted) Navigator.pop(context, _buildPayload());
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: _teal, foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  elevation: 0,
                ),
                icon: _saving
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : const Icon(Icons.save_rounded, size: 18),
                label: Text(_saving ? 'Saving...' : 'Save Changes', style: const TextStyle(fontWeight: FontWeight.bold)),
              )),
            ]),
          ),
        ]),
      ),
    );
  }

  // ── Form helpers ──────────────────────────────────────────────────────────
  Widget _section(String title, IconData icon, Widget child) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white, borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFe2e8f0)),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, size: 16, color: _teal),
          const SizedBox(width: 8),
          Text(title.toUpperCase(), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFF0f172a), letterSpacing: 0.8)),
        ]),
        const Padding(padding: EdgeInsets.only(top: 12, bottom: 14), child: Divider(color: Color(0xFFf1f5f9), height: 1)),
        child,
      ]),
    );
  }

  Widget _field(String label, TextEditingController ctrl, {TextInputType keyboard = TextInputType.text, int maxLines = 1}) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFF64748b), letterSpacing: 0.3)),
      const SizedBox(height: 5),
      TextField(
        controller: ctrl,
        keyboardType: keyboard,
        maxLines: maxLines,
        style: const TextStyle(fontSize: 13, color: Color(0xFF0f172a)),
        decoration: InputDecoration(
          filled: true, fillColor: const Color(0xFFf8fafc),
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFe2e8f0))),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _teal, width: 1.5)),
        ),
      ),
    ]);
  }

  Widget _dropdown(String label, String value, List<String> options, void Function(String?) onChanged) {
    final valid = options.contains(value) ? value : options.first;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFF64748b), letterSpacing: 0.3)),
      const SizedBox(height: 5),
      DropdownButtonFormField<String>(
        value: valid,
        onChanged: onChanged,
        style: const TextStyle(fontSize: 13, color: Color(0xFF0f172a)),
        decoration: InputDecoration(
          filled: true, fillColor: const Color(0xFFf8fafc),
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFe2e8f0))),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _teal, width: 1.5)),
        ),
        items: options.map((o) => DropdownMenuItem(value: o, child: Text(o.isEmpty ? 'Select...' : o))).toList(),
      ),
    ]);
  }
}
