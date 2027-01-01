import 'package:nutraite/core/extensions/string_extension.dart';
import 'package:nutraite/core/providers/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/constants/api_constants.dart';
import '../../core/services/api_service.dart';
import 'admin_navigation.dart';
import 'ui/admin_ui.dart';

String _statusLabel(String status) {
  if (status.isEmpty) return 'Draft';
  return status[0].toUpperCase() + status.substring(1);
}

Color _statusColor(String status) {
  switch (status.toLowerCase()) {
    case 'active':
      return AdminTokens.success;
    case 'paused':
      return AdminTokens.warning;
    case 'ended':
      return AdminTokens.error;
    default:
      return AdminTokens.sub;
  }
}

Color _statusBg(String status) {
  switch (status.toLowerCase()) {
    case 'active':
      return AdminTokens.successSoft;
    case 'paused':
      return AdminTokens.warningSoft;
    case 'ended':
      return AdminTokens.errorSoft;
    default:
      return AdminTokens.background;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Main screen
// ─────────────────────────────────────────────────────────────────────────────
class AdminChallengesScreen extends StatefulWidget {
  const AdminChallengesScreen({super.key});

  @override
  State<AdminChallengesScreen> createState() => _AdminChallengesScreenState();
}

class _AdminChallengesScreenState extends State<AdminChallengesScreen> {
  bool _isLoading = true;
  List<dynamic> _challenges = [];
  String _filter = 'all'; // all | active | completed

  @override
  void initState() {
    super.initState();
    _fetchChallenges();
  }

  Future<void> _fetchChallenges() async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiService.get(ApiConstants.gymChallenges);
      if (res.data['success'] == true && res.data['data'] is List) {
        _challenges = List<dynamic>.from(res.data['data']);
      }
    } catch (e) {
      debugPrint('Challenges fetch error: $e');
      if (mounted) _snack('Failed to fetch challenges', error: true);
    }
    if (mounted) setState(() => _isLoading = false);
  }

  void _snack(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: error ? AdminTokens.error : AdminTokens.olive,
      ),
    );
  }

  List<dynamic> get _filtered {
    return _challenges.where((c) {
      final status = (c['status'] ?? '').toString().toLowerCase();
      if (_filter == 'active') return status == 'active';
      if (_filter == 'completed') {
        return status == 'ended' || status == 'completed';
      }
      return true;
    }).toList();
  }

  Future<void> _confirmDelete(dynamic challenge) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AdminTokens.border),
        ),
        title: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AdminTokens.errorSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.warning_amber_rounded,
                color: AdminTokens.error,
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Delete Challenge?',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: AdminTokens.text,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          'Are you sure you want to delete "${challenge['title'] ?? 'this challenge'}"? This action cannot be undone.',
          style: const TextStyle(
            fontSize: 14,
            color: AdminTokens.sub,
            height: 1.4,
          ),
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.pop(ctx, false),
            style: adminSecondaryButtonStyle(foreground: AdminTokens.sub),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AdminTokens.error,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, AdminTokens.buttonHeight),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AdminTokens.fieldRadius),
              ),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      final res = await ApiService.delete(
        ApiConstants.gymChallengeDelete((challenge['_id'] ?? '').toString()),
      );
      if (res.data['success'] == true) {
        _snack('Challenge deleted successfully!');
        _fetchChallenges();
      }
    } catch (e) {
      debugPrint('Delete challenge error: $e');
      _snack('Failed to delete challenge', error: true);
    }
  }

  void _openForm([dynamic challenge]) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _ChallengeFormSheet(
        challenge: challenge,
        onSuccess: (msg) {
          _snack(msg);
          _fetchChallenges();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    return Scaffold(
      backgroundColor: AdminTokens.background,
      appBar: AdminHeader(
        title: 'Challenges Management',
        onRefresh: _fetchChallenges,
      ),
      drawer: const NutraAdminDrawer(currentRoute: 'Challenges'),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AdminTokens.olive,
        foregroundColor: Colors.white,
        shape: const StadiumBorder(),
        icon: const Icon(Icons.add_rounded, size: 20),
        label: const Text(
          'Create Challenge',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        ),
        onPressed: () => _openForm(),
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AdminTokens.olive),
            )
          : RefreshIndicator(
              color: AdminTokens.olive,
              onRefresh: _fetchChallenges,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
                children: [
                  // Header card
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: AdminTokens.cardDecoration(),
                    child: Row(
                      children: [
                        Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            color: AdminTokens.oliveSoft,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.emoji_events_rounded,
                            color: AdminTokens.olive,
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Challenges Management',
                                style: TextStyle(
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w800,
                                  color: AdminTokens.text,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Create and manage gym challenges for members.'
                                    .t,
                                style: const TextStyle(
                                  color: AdminTokens.sub,
                                  fontSize: 12.5,
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Filters
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: AdminTokens.cardDecoration(),
                    child: Row(
                      children: [
                        _filterBtn('all', 'All', _challenges.length),
                        const SizedBox(width: 4),
                        _filterBtn(
                          'active',
                          'Active',
                          _challenges
                              .where(
                                (c) =>
                                    (c['status'] ?? '')
                                        .toString()
                                        .toLowerCase() ==
                                    'active',
                              )
                              .length,
                        ),
                        const SizedBox(width: 4),
                        _filterBtn(
                          'completed',
                          'Completed',
                          _challenges
                              .where(
                                (c) => ['ended', 'completed'].contains(
                                  (c['status'] ?? '').toString().toLowerCase(),
                                ),
                              )
                              .length,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  if (_filtered.isEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 48,
                      ),
                      decoration: AdminTokens.cardDecoration(),
                      child: Center(
                        child: Column(
                          children: [
                            Icon(
                              Icons.emoji_events_outlined,
                              size: 46,
                              color: AdminTokens.muted.withValues(alpha: 0.7),
                            ),
                            const SizedBox(height: 14),
                            const Text(
                              'No Challenges Found',
                              style: TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w800,
                                color: AdminTokens.text,
                              ),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'There are no challenges matching the current view.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: AdminTokens.sub,
                              ),
                            ),
                            const SizedBox(height: 18),
                            FilledButton.icon(
                              onPressed: () => _openForm(),
                              icon: const Icon(Icons.add_rounded, size: 18),
                              label: const Text('Create Challenge'),
                              style: adminPrimaryButtonStyle(),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    ..._filtered.map(
                      (c) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _ChallengeCard(
                          challenge: c,
                          onEdit: () => _openForm(c),
                          onDelete: () => _confirmDelete(c),
                        ),
                      ),
                    ),
                ],
              ),
            ),
    );
  }

  Widget _filterBtn(String value, String label, int count) {
    final selected = _filter == value;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _filter = value),
        borderRadius: BorderRadius.circular(10),
        child: AnimatedContainer(
          duration: adminDuration(context, 160),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          decoration: BoxDecoration(
            color: selected ? AdminTokens.oliveSoft : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Center(
            child: Text(
              '$label ($count)',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected ? AdminTokens.olive : AdminTokens.sub,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Challenge Card
// ─────────────────────────────────────────────────────────────────────────────
class _ChallengeCard extends StatelessWidget {
  final dynamic challenge;
  final VoidCallback onEdit, onDelete;

  const _ChallengeCard({
    required this.challenge,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    final icon = (challenge['icon'] ?? '🏆').toString();
    final title = (challenge['title'] ?? 'Untitled Challenge').toString();
    final description = (challenge['description'] ?? '').toString();
    final duration = challenge['duration'] ?? 0;
    final durationUnit = (challenge['durationUnit'] ?? 'days').toString();
    final target = challenge['target'] ?? 0;
    final targetUnit = (challenge['targetUnit'] ?? 'workouts').toString();
    final reward = challenge['reward'] ?? 0;
    final rewardType = (challenge['rewardType'] ?? 'xp').toString();
    final status = (challenge['status'] ?? 'draft').toString();
    final visibility = (challenge['visibility'] ?? 'public').toString();
    final participants = (challenge['participants'] is List)
        ? (challenge['participants'] as List).length
        : 0;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AdminTokens.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AdminTokens.oliveSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: Text(icon, style: const TextStyle(fontSize: 26)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: AdminTokens.text,
                      ),
                    ),
                    if (description.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        description,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AdminTokens.sub,
                          height: 1.35,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _metaChip(
                          Icons.access_time_rounded,
                          '$duration $durationUnit',
                          AdminTokens.olive,
                        ),
                        _metaChip(
                          Icons.flag_outlined,
                          '$target $targetUnit',
                          AdminTokens.warning,
                        ),
                        _metaChip(
                          Icons.group_outlined,
                          '$participants participants',
                          AdminTokens.olive,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Column(
                children: [
                  IconButton(
                    tooltip: 'Edit',
                    icon: const Icon(
                      Icons.edit_outlined,
                      color: AdminTokens.olive,
                      size: 19,
                    ),
                    onPressed: onEdit,
                    style: IconButton.styleFrom(
                      backgroundColor: AdminTokens.oliveSoft,
                      padding: const EdgeInsets.all(8),
                    ),
                    constraints: const BoxConstraints(),
                  ),
                  const SizedBox(height: 6),
                  IconButton(
                    tooltip: 'Delete',
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      color: AdminTokens.error,
                      size: 19,
                    ),
                    onPressed: onDelete,
                    style: IconButton.styleFrom(
                      backgroundColor: AdminTokens.errorSoft,
                      padding: const EdgeInsets.all(8),
                    ),
                    constraints: const BoxConstraints(),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1, color: AdminTokens.border),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _statTile(
                  'Reward',
                  '$reward $rewardType',
                  AdminTokens.olive,
                  AdminTokens.oliveSoft,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _statTile(
                  'Status',
                  _statusLabel(status),
                  _statusColor(status),
                  _statusBg(status),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _statTile(
                  'Visibility',
                  _statusLabel(visibility),
                  AdminTokens.text,
                  AdminTokens.background,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AdminTokens.background,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AdminTokens.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Active',
                        style: TextStyle(
                          fontSize: 10,
                          color: AdminTokens.sub,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Icon(
                        status.toLowerCase() == 'active'
                            ? Icons.visibility_rounded
                            : Icons.visibility_off_rounded,
                        size: 18,
                        color: status.toLowerCase() == 'active'
                            ? AdminTokens.success
                            : AdminTokens.muted,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _metaChip(IconData icon, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AdminTokens.background,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AdminTokens.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: AdminTokens.text,
            ),
          ),
        ],
      ),
    );
  }

  Widget _statTile(String label, String value, Color valueColor, Color bg) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AdminTokens.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              color: AdminTokens.sub,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: valueColor,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Create / Edit Form Sheet
// ─────────────────────────────────────────────────────────────────────────────
class _ChallengeFormSheet extends StatefulWidget {
  final dynamic challenge;
  final void Function(String) onSuccess;

  const _ChallengeFormSheet({this.challenge, required this.onSuccess});

  @override
  State<_ChallengeFormSheet> createState() => _ChallengeFormSheetState();
}

class _ChallengeFormSheetState extends State<_ChallengeFormSheet> {
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _iconCtrl = TextEditingController(text: '💪');
  final _durationCtrl = TextEditingController(text: '7');
  final _targetCtrl = TextEditingController(text: '10');
  final _rewardCtrl = TextEditingController(text: '100');

  String _durationUnit = 'days';
  String _targetUnit = 'workouts';
  String _rewardType = 'xp';
  String _visibility = 'public';
  String _status = 'draft';
  DateTime? _startDate;
  DateTime? _endDate;

  bool _submitting = false;
  String? _formError;

  bool get _isEditing => widget.challenge != null;

  @override
  void initState() {
    super.initState();
    final c = widget.challenge;
    if (c != null) {
      _titleCtrl.text = (c['title'] ?? '').toString();
      _descCtrl.text = (c['description'] ?? '').toString();
      _iconCtrl.text = (c['icon'] ?? '💪').toString();
      _durationCtrl.text = (c['duration'] ?? 7).toString();
      _targetCtrl.text = (c['target'] ?? 10).toString();
      _rewardCtrl.text = (c['reward'] ?? 100).toString();
      _durationUnit = (c['durationUnit'] ?? 'days').toString();
      _targetUnit = (c['targetUnit'] ?? 'workouts').toString();
      _rewardType = (c['rewardType'] ?? 'xp').toString();
      _visibility = (c['visibility'] ?? 'public').toString();
      _status = (c['status'] ?? 'active').toString();
      _startDate = DateTime.tryParse((c['startDate'] ?? '').toString());
      _endDate = DateTime.tryParse((c['endDate'] ?? '').toString());
    } else {
      _startDate = DateTime.now();
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _iconCtrl.dispose();
    _durationCtrl.dispose();
    _targetCtrl.dispose();
    _rewardCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate(bool isStart) async {
    final initial = (isStart ? _startDate : _endDate) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: Theme.of(ctx).colorScheme.copyWith(
            primary: AdminTokens.olive,
            onPrimary: Colors.white,
            surface: Colors.white,
            onSurface: AdminTokens.text,
          ),
        ),
        child: child!,
      ),
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _startDate = picked;
      } else {
        _endDate = picked;
      }
    });
  }

  Future<void> _submit() async {
    setState(() => _formError = null);

    if (_titleCtrl.text.trim().isEmpty) {
      setState(() => _formError = 'Challenge title is required');
      return;
    }
    if (_descCtrl.text.trim().isEmpty) {
      setState(() => _formError = 'Challenge description is required');
      return;
    }
    if (_startDate == null) {
      setState(() => _formError = 'Start date is required');
      return;
    }
    if (_endDate == null) {
      setState(() => _formError = 'End date is required');
      return;
    }
    if (!_endDate!.isAfter(_startDate!)) {
      setState(() => _formError = 'End date must be after start date');
      return;
    }

    setState(() => _submitting = true);
    try {
      final data = {
        'title': _titleCtrl.text.trim(),
        'description': _descCtrl.text.trim(),
        'icon': _iconCtrl.text.trim().isEmpty ? '💪' : _iconCtrl.text.trim(),
        'duration': int.tryParse(_durationCtrl.text.trim()) ?? 7,
        'durationUnit': _durationUnit,
        'target': int.tryParse(_targetCtrl.text.trim()) ?? 10,
        'targetUnit': _targetUnit,
        'reward': int.tryParse(_rewardCtrl.text.trim()) ?? 0,
        'rewardType': _rewardType,
        'visibility': _visibility,
        'status': _status,
        'startDate': _startDate!.toUtc().toIso8601String(),
        'endDate': _endDate!.toUtc().toIso8601String(),
      };

      if (_isEditing) {
        final res = await ApiService.put(
          ApiConstants.gymChallengeUpdate(
            (widget.challenge['_id'] ?? '').toString(),
          ),
          data: data,
        );
        if (res.data['success'] == true) {
          if (mounted) {
            Navigator.pop(context);
            widget.onSuccess('Challenge updated successfully!');
          }
        } else {
          throw Exception(res.data['message'] ?? 'Failed to update challenge');
        }
      } else {
        final res = await ApiService.post(
          ApiConstants.gymChallenges,
          data: data,
        );
        if (res.data['success'] == true) {
          if (mounted) {
            Navigator.pop(context);
            widget.onSuccess('Challenge created successfully!');
          }
        } else {
          throw Exception(res.data['message'] ?? 'Failed to create challenge');
        }
      }
    } catch (e) {
      setState(() => _formError = e.toString().replaceAll('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: DraggableScrollableSheet(
        initialChildSize: 0.9,
        minChildSize: 0.55,
        maxChildSize: 0.97,
        expand: false,
        builder: (_, ctrl) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 4),
              child: Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AdminTokens.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 12, 10),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AdminTokens.oliveSoft,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      _isEditing ? Icons.edit_outlined : Icons.add_rounded,
                      color: AdminTokens.olive,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _isEditing ? 'Edit Challenge' : 'Create Challenge',
                      style: const TextStyle(
                        fontSize: 17.5,
                        fontWeight: FontWeight.w800,
                        color: AdminTokens.text,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(
                      Icons.close_rounded,
                      color: AdminTokens.text,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: AdminTokens.border),
            Expanded(
              child: SingleChildScrollView(
                controller: ctrl,
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_formError != null) ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AdminTokens.errorSoft,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: AdminTokens.error.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.error_outline_rounded,
                              size: 18,
                              color: AdminTokens.error,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _formError!,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: AdminTokens.error,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],

                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 3,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const AdminFieldLabel(
                                'Challenge Title',
                                required: true,
                              ),
                              TextField(
                                controller: _titleCtrl,
                                enabled: !_submitting,
                                decoration: adminInput(
                                  hint: 'Enter challenge title',
                                  icon: Icons.emoji_events_outlined,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 1,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const AdminFieldLabel('Icon'),
                              TextField(
                                controller: _iconCtrl,
                                enabled: !_submitting,
                                textAlign: TextAlign.center,
                                maxLength: 2,
                                style: const TextStyle(fontSize: 20),
                                decoration: adminInput(hint: '💪').copyWith(
                                  counterText: '',
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 10,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    const AdminFieldLabel('Description', required: true),
                    TextField(
                      controller: _descCtrl,
                      enabled: !_submitting,
                      maxLines: 3,
                      decoration: adminInput(
                        hint: 'Enter challenge description',
                        icon: Icons.description_outlined,
                      ),
                    ),
                    const SizedBox(height: 14),

                    const AdminFieldLabel('Duration', required: true),
                    Row(
                      children: [
                        SizedBox(
                          width: 96,
                          child: TextField(
                            controller: _durationCtrl,
                            enabled: !_submitting,
                            keyboardType: TextInputType.number,
                            decoration: adminInput(hint: '7'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: AdminSelectField<String>(
                            value: _durationUnit,
                            icon: Icons.calendar_view_day_outlined,
                            options: const [
                              AdminOption(
                                'days',
                                'Days',
                                icon: Icons.today_outlined,
                              ),
                              AdminOption(
                                'weeks',
                                'Weeks',
                                icon: Icons.date_range_outlined,
                              ),
                              AdminOption(
                                'months',
                                'Months',
                                icon: Icons.calendar_month_outlined,
                              ),
                            ],
                            onChanged: _submitting
                                ? null
                                : (v) => setState(() => _durationUnit = v),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    const AdminFieldLabel('Challenge Target', required: true),
                    Row(
                      children: [
                        SizedBox(
                          width: 96,
                          child: TextField(
                            controller: _targetCtrl,
                            enabled: !_submitting,
                            keyboardType: TextInputType.number,
                            decoration: adminInput(hint: '10'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: AdminSelectField<String>(
                            value: _targetUnit,
                            icon: Icons.directions_run_rounded,
                            options: const [
                              AdminOption(
                                'workouts',
                                'Workouts',
                                icon: Icons.fitness_center_rounded,
                              ),
                              AdminOption(
                                'steps',
                                'Steps',
                                icon: Icons.directions_walk_rounded,
                              ),
                              AdminOption(
                                'meals',
                                'Meals',
                                icon: Icons.restaurant_menu_rounded,
                              ),
                              AdminOption(
                                'hours',
                                'Hours',
                                icon: Icons.schedule_rounded,
                              ),
                            ],
                            onChanged: _submitting
                                ? null
                                : (v) => setState(() => _targetUnit = v),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    const AdminFieldLabel('Reward Type', required: true),
                    Row(
                      children: [
                        SizedBox(
                          width: 96,
                          child: TextField(
                            controller: _rewardCtrl,
                            enabled: !_submitting,
                            keyboardType: TextInputType.number,
                            decoration: adminInput(hint: '100'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: AdminSelectField<String>(
                            value: _rewardType,
                            icon: Icons.card_giftcard_rounded,
                            options: const [
                              AdminOption('xp', 'XP', icon: Icons.bolt_rounded),
                              AdminOption(
                                'points',
                                'Points',
                                icon: Icons.stars_rounded,
                              ),
                              AdminOption(
                                'badge',
                                'Badge',
                                icon: Icons.military_tech_rounded,
                              ),
                            ],
                            onChanged: _submitting
                                ? null
                                : (v) => setState(() => _rewardType = v),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    const AdminFieldLabel('Visibility', required: true),
                    AdminSelectField<String>(
                      value: _visibility,
                      icon: Icons.groups_outlined,
                      options: const [
                        AdminOption(
                          'public',
                          'Public',
                          icon: Icons.public_rounded,
                        ),
                        AdminOption(
                          'private',
                          'Private',
                          icon: Icons.lock_outline_rounded,
                        ),
                        AdminOption(
                          'members-only',
                          'Members Only',
                          icon: Icons.verified_user_outlined,
                        ),
                      ],
                      onChanged: _submitting
                          ? null
                          : (v) => setState(() => _visibility = v),
                    ),
                    const SizedBox(height: 14),

                    const AdminFieldLabel('Status', required: true),
                    AdminSelectField<String>(
                      value: _status,
                      icon: Icons.play_circle_outline_rounded,
                      options: const [
                        AdminOption(
                          'draft',
                          'Draft',
                          icon: Icons.edit_note_rounded,
                        ),
                        AdminOption(
                          'active',
                          'Active',
                          icon: Icons.check_circle_outline_rounded,
                        ),
                        AdminOption(
                          'paused',
                          'Paused',
                          icon: Icons.pause_circle_outline_rounded,
                        ),
                        AdminOption(
                          'ended',
                          'Ended',
                          icon: Icons.stop_circle_outlined,
                        ),
                      ],
                      onChanged: _submitting
                          ? null
                          : (v) => setState(() => _status = v),
                    ),
                    const SizedBox(height: 14),

                    const AdminFieldLabel('Start Date', required: true),
                    _dateTile(_startDate, () => _pickDate(true)),
                    const SizedBox(height: 14),

                    const AdminFieldLabel('End Date', required: true),
                    _dateTile(_endDate, () => _pickDate(false)),
                  ],
                ),
              ),
            ),
            SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: AdminTokens.border)),
                ),
                child: SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton(
                    onPressed: _submitting ? null : _submit,
                    style: adminPrimaryButtonStyle(),
                    child: _submitting
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : Text(
                            _isEditing
                                ? 'Update Challenge'
                                : 'Create Challenge',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dateTile(DateTime? date, VoidCallback onTap) {
    return InkWell(
      onTap: _submitting ? null : onTap,
      borderRadius: BorderRadius.circular(AdminTokens.fieldRadius),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AdminTokens.fieldRadius),
          border: Border.all(color: AdminTokens.border),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.calendar_today_outlined,
              color: AdminTokens.olive,
              size: 18,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                date != null
                    ? DateFormat('dd MMM yyyy').format(date)
                    : 'Select date',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: date != null ? FontWeight.w600 : FontWeight.w500,
                  color: date != null ? AdminTokens.text : AdminTokens.muted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
