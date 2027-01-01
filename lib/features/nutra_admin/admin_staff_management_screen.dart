import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/constants/api_constants.dart';
import '../../core/services/api_service.dart';
import 'admin_navigation.dart';

class _StaffPalette {
  static const Color forestGreen = Color(BrandHex.primary);
  static const Color background = Color(0xFFF7F7F2);
  static const Color surface = Colors.white;
  static const Color sageBorder = Color(BrandHex.tint3);
  static const Color sageSoft = Color(BrandHex.tint1);
  static const Color sagePill = Color(BrandHex.tint6);
  static const Color darkText = Color(BrandHex.ink);
  static const Color mutedText = Color(BrandHex.inkSubtle);
  static const Color inactivePillBg = Color(0xFFF3F4F6);
  static const Color inactivePillText = Color(0xFF4B5563);
  static const Color danger = Color(0xFFB42318);
}

enum StaffRoleTab { trainers, receptionists }

typedef StaffListFetcher = Future<List<dynamic>> Function();
typedef StaffMutationCallback = Future<Map<String, dynamic>> Function(
  Map<String, dynamic> payload,
  String? editId,
);
typedef StaffDeleteCallback = Future<bool> Function(String id);
typedef StaffProfileFetcher = Future<Map<String, dynamic>> Function(String id);

String formatStaffSinceDate(dynamic rawJoinDate) {
  if (rawJoinDate == null) return '-';
  final str = rawJoinDate.toString().trim();
  if (str.isEmpty ||
      str.toLowerCase() == 'null' ||
      str.toLowerCase() == 'n/a') {
    return '-';
  }
  final parsed = DateTime.tryParse(str);
  if (parsed != null) {
    final local = parsed.isUtc ? parsed.toLocal() : parsed;
    return DateFormat('MMM yyyy').format(local);
  }
  return str;
}

class AdminStaffManagementScreen extends StatefulWidget {
  final StaffRoleTab initialRole;
  final bool autoFetch;
  final List<dynamic>? initialTrainers;
  final List<dynamic>? initialReceptionists;
  final StaffListFetcher? onFetchTrainers;
  final StaffListFetcher? onFetchReceptionists;
  final StaffMutationCallback? onSaveTrainer;
  final StaffMutationCallback? onSaveReceptionist;
  final StaffDeleteCallback? onDeleteTrainer;
  final StaffDeleteCallback? onDeleteReceptionist;
  final StaffProfileFetcher? onFetchTrainerProfile;

  const AdminStaffManagementScreen({
    super.key,
    this.initialRole = StaffRoleTab.trainers,
    this.autoFetch = true,
    this.initialTrainers,
    this.initialReceptionists,
    this.onFetchTrainers,
    this.onFetchReceptionists,
    this.onSaveTrainer,
    this.onSaveReceptionist,
    this.onDeleteTrainer,
    this.onDeleteReceptionist,
    this.onFetchTrainerProfile,
  });

  @override
  State<AdminStaffManagementScreen> createState() =>
      _AdminStaffManagementScreenState();
}

class _AdminStaffManagementScreenState
    extends State<AdminStaffManagementScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final TextEditingController _searchController = TextEditingController();

  late StaffRoleTab _selectedRole;
  String _searchQuery = '';
  String _filterStatus = 'All'; // 'All' | 'Active' | 'Inactive'
  String _viewMode = 'list'; // 'list' | 'grid'

  bool _isLoadingTrainers = true;
  bool _isLoadingReceptionists = true;
  List<dynamic> _trainers = [];
  List<dynamic> _receptionists = [];

  @override
  void initState() {
    super.initState();
    _selectedRole = widget.initialRole;
    _trainers = List<dynamic>.from(widget.initialTrainers ?? const []);
    _receptionists =
        List<dynamic>.from(widget.initialReceptionists ?? const []);

    if (widget.initialTrainers != null && !widget.autoFetch) {
      _isLoadingTrainers = false;
    }
    if (widget.initialReceptionists != null && !widget.autoFetch) {
      _isLoadingReceptionists = false;
    }

    if (widget.autoFetch || widget.onFetchTrainers != null) {
      _fetchTrainers();
    } else {
      _isLoadingTrainers = false;
    }

    if (widget.autoFetch || widget.onFetchReceptionists != null) {
      _fetchReceptionists();
    } else {
      _isLoadingReceptionists = false;
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _fetchTrainers() async {
    if (mounted) setState(() => _isLoadingTrainers = true);
    try {
      if (widget.onFetchTrainers != null) {
        final data = await widget.onFetchTrainers!();
        if (mounted) {
          setState(() => _trainers = List<dynamic>.from(data));
        }
      } else if (widget.autoFetch) {
        final res = await ApiService.get(ApiConstants.nutraTrainers);
        if (res.data is Map && res.data['success'] == true && mounted) {
          setState(
            () => _trainers = List<dynamic>.from(res.data['data'] ?? const []),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error loading trainers: $e'),
            backgroundColor: _StaffPalette.danger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoadingTrainers = false);
    }
  }

  Future<void> _fetchReceptionists() async {
    if (mounted) setState(() => _isLoadingReceptionists = true);
    try {
      if (widget.onFetchReceptionists != null) {
        final data = await widget.onFetchReceptionists!();
        if (mounted) {
          setState(() => _receptionists = List<dynamic>.from(data));
        }
      } else if (widget.autoFetch) {
        final res = await ApiService.get(ApiConstants.nutraReceptionists);
        if (res.data is Map && res.data['success'] == true && mounted) {
          setState(
            () => _receptionists =
                List<dynamic>.from(res.data['data'] ?? const []),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error loading receptionists: $e'),
            backgroundColor: _StaffPalette.danger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoadingReceptionists = false);
    }
  }

  Future<void> _refreshSelectedRole() async {
    if (_selectedRole == StaffRoleTab.trainers) {
      await _fetchTrainers();
    } else {
      await _fetchReceptionists();
    }
  }

  String _staffId(Map<String, dynamic> item) {
    return (item['id'] ?? item['_id'] ?? '').toString().trim();
  }

  String _staffName(Map<String, dynamic> item, {required bool isTrainer}) {
    final user = item['user'] is Map
        ? Map<String, dynamic>.from(item['user'])
        : null;
    for (final candidate in [
      item['name'],
      item['fullName'],
      user?['fullName'],
      user?['name'],
      item['email'],
      user?['email'],
    ]) {
      final s = candidate?.toString().trim() ?? '';
      if (s.isNotEmpty && s.toLowerCase() != 'null') {
        return s;
      }
    }
    return isTrainer ? 'Trainer' : 'Receptionist';
  }

  String _staffEmail(Map<String, dynamic> item) {
    final user = item['user'] is Map
        ? Map<String, dynamic>.from(item['user'])
        : null;
    for (final candidate in [item['email'], user?['email']]) {
      final s = candidate?.toString().trim() ?? '';
      if (s.isNotEmpty && s.toLowerCase() != 'null') return s;
    }
    return '';
  }

  String _staffSubtitle(Map<String, dynamic> item, {required bool isTrainer}) {
    if (isTrainer) {
      final desg = item['designation']?.toString().trim() ?? '';
      if (desg.isNotEmpty && desg.toLowerCase() != 'null') return desg;
      final spec = item['specialization'];
      if (spec is List && spec.isNotEmpty) {
        return spec.map((e) => e.toString()).join(', ');
      }
      final specStr = spec?.toString().trim() ?? '';
      if (specStr.isNotEmpty && specStr.toLowerCase() != 'null') {
        return specStr;
      }
      return 'Trainer';
    }
    final spec = item['specialization']?.toString().trim() ?? '';
    final role = item['role']?.toString().trim() ?? '';
    if (spec.isNotEmpty &&
        spec.toLowerCase() != 'null' &&
        spec != 'Nutrition Specialist') {
      return spec;
    }
    if (role.isNotEmpty &&
        role.toLowerCase() != 'null' &&
        role != 'Nutrition Specialist') {
      return role;
    }
    return 'Receptionist';
  }

  String _staffStatus(Map<String, dynamic> item) {
    final raw = item['status']?.toString().trim() ?? '';
    if (raw.isEmpty || raw.toLowerCase() == 'null') return 'Active';
    return raw;
  }

  Future<void> _openTrainerForm([Map<String, dynamic>? trainer]) async {
    ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => _StaffTrainerFormScreen(
          trainer: trainer,
          onSave: widget.onSaveTrainer,
        ),
      ),
    );
    if (saved == true && mounted) {
      await _fetchTrainers();
    }
  }

  Future<void> _openReceptionistForm(
    [Map<String, dynamic>? receptionist]
  ) async {
    ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => _StaffReceptionistFormScreen(
          receptionist: receptionist,
          onSave: widget.onSaveReceptionist,
        ),
      ),
    );
    if (saved == true && mounted) {
      await _fetchReceptionists();
    }
  }

  Future<void> _viewTrainerProfile(Map<String, dynamic> trainer) async {
    final id = _staffId(trainer);
    Map<String, dynamic> profile = trainer;

    if (id.isNotEmpty) {
      final rootNav = Navigator.of(context, rootNavigator: true);
      final loaderRoute = DialogRoute<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const Center(
          child: CircularProgressIndicator(color: _StaffPalette.forestGreen),
        ),
      );
      rootNav.push(loaderRoute);
      try {
        if (widget.onFetchTrainerProfile != null) {
          profile = await widget.onFetchTrainerProfile!(id);
        } else if (widget.autoFetch) {
          final res = await ApiService.get(ApiConstants.nutraTrainerProfile(id));
          if (res.data is Map &&
              res.data['success'] == true &&
              res.data['data'] is Map) {
            profile = Map<String, dynamic>.from(res.data['data']);
          }
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to load profile: $e'),
              backgroundColor: _StaffPalette.danger,
            ),
          );
        }
      } finally {
        if (loaderRoute.navigator != null) {
          rootNav.removeRoute(loaderRoute);
        }
      }
    }

    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (_) => _TrainerProfileDialog(
        profile: profile,
        fallbackSummary: trainer,
        onEdit: () => _openTrainerForm(trainer),
      ),
    );
  }

  Future<void> _viewReceptionistProfile(Map<String, dynamic> receptionist) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _ReceptionistProfileDialog(
        profile: receptionist,
        onEdit: () => _openReceptionistForm(receptionist),
      ),
    );
  }

  Future<void> _confirmAndDelete({
    required Map<String, dynamic> item,
    required bool isTrainer,
  }) async {
    final id = _staffId(item);
    final name = _staffName(item, isTrainer: isTrainer);
    final roleLabel = isTrainer ? 'trainer' : 'receptionist';

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: _StaffPalette.sageBorder),
        ),
        title: Text(
          isTrainer ? 'Delete trainer' : 'Delete receptionist',
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            color: _StaffPalette.darkText,
          ),
        ),
        content: Text(
          'Are you sure you want to delete $name ($roleLabel)?',
          style: const TextStyle(color: _StaffPalette.darkText),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text(
              'Cancel',
              style: TextStyle(color: _StaffPalette.mutedText),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _StaffPalette.danger,
              foregroundColor: Colors.white,
              elevation: 0,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm != true || id.isEmpty) return;

    try {
      bool deleted = false;
      String message = isTrainer
          ? '$name removed from trainers'
          : '$name removed from receptionists';

      if (isTrainer) {
        if (widget.onDeleteTrainer != null) {
          deleted = await widget.onDeleteTrainer!(id);
        } else {
          final res =
              await ApiService.delete(ApiConstants.nutraTrainerDelete(id));
          deleted = res.data is Map && res.data['success'] == true;
          if (res.data is Map && res.data['message'] != null) {
            message = res.data['message'].toString();
          }
        }
        if (deleted) await _fetchTrainers();
      } else {
        if (widget.onDeleteReceptionist != null) {
          deleted = await widget.onDeleteReceptionist!(id);
        } else {
          final res =
              await ApiService.delete(ApiConstants.nutraReceptionistDelete(id));
          deleted = res.data is Map && res.data['success'] == true;
          if (res.data is Map && res.data['message'] != null) {
            message = res.data['message'].toString();
          }
        }
        if (deleted) await _fetchReceptionists();
      }

      if (deleted && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: _StaffPalette.forestGreen,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Delete failed'),
            backgroundColor: _StaffPalette.danger,
          ),
        );
      }
    }
  }

  List<Map<String, dynamic>> get _currentRoleRecords {
    final source =
        _selectedRole == StaffRoleTab.trainers ? _trainers : _receptionists;
    return source
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  List<Map<String, dynamic>> get _filteredRecords {
    final isTrainer = _selectedRole == StaffRoleTab.trainers;
    final q = _searchQuery.trim().toLowerCase();
    return _currentRoleRecords.where((item) {
      final name = _staffName(item, isTrainer: isTrainer).toLowerCase();
      final email = _staffEmail(item).toLowerCase();
      final matchesSearch = q.isEmpty || name.contains(q) || email.contains(q);
      final status = _staffStatus(item);
      final matchesStatus = _filterStatus == 'All' ||
          status.toLowerCase() == _filterStatus.toLowerCase();
      return matchesSearch && matchesStatus;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final isTrainer = _selectedRole == StaffRoleTab.trainers;
    final isLoading =
        isTrainer ? _isLoadingTrainers : _isLoadingReceptionists;
    final records = _currentRoleRecords;
    final filtered = _filteredRecords;
    final activeCount = records
        .where((r) => _staffStatus(r).toLowerCase() == 'active')
        .length;
    final inactiveCount = records.length - activeCount;

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: _StaffPalette.background,
      drawer: const NutraAdminDrawer(currentRoute: 'Staff Management'),
      appBar: AppBar(
        backgroundColor: _StaffPalette.forestGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.menu, color: Colors.white),
          tooltip: 'Menu',
          onPressed: () => _scaffoldKey.currentState?.openDrawer(),
        ),
        title: const Text(
          'Staff Management',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 19,
          ),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
            child: _buildRoleSwitch(),
          ),
          Expanded(
            child: isLoading
                ? const Center(
                    child: CircularProgressIndicator(
                      color: _StaffPalette.forestGreen,
                    ),
                  )
                : RefreshIndicator(
                    color: _StaffPalette.forestGreen,
                    onRefresh: _refreshSelectedRole,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: EdgeInsets.fromLTRB(
                        14,
                        14,
                        14,
                        24 + MediaQuery.paddingOf(context).bottom,
                      ),
                      children: [
                        _buildRoleHeaderRow(isTrainer),
                        const SizedBox(height: 12),
                        _buildStatsRow(
                          total: records.length,
                          active: activeCount,
                          inactive: inactiveCount,
                        ),
                        const SizedBox(height: 12),
                        _buildSearchAndLayoutRow(),
                        const SizedBox(height: 14),
                        if (filtered.isEmpty)
                          _buildEmptyState(isTrainer)
                        else if (_viewMode == 'grid')
                          _buildGridCards(filtered, isTrainer: isTrainer)
                        else
                          _buildListCards(filtered, isTrainer: isTrainer),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildRoleSwitch() {
    Widget buildSegment({
      required Key key,
      required StaffRoleTab role,
      required IconData icon,
      required String label,
    }) {
      final isSelected = _selectedRole == role;
      return Expanded(
        child: Semantics(
          button: true,
          selected: isSelected,
          label: label,
          child: Material(
            key: key,
            color: isSelected ? _StaffPalette.forestGreen : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              onTap: () {
                if (_selectedRole == role) return;
                setState(() => _selectedRole = role);
              },
              borderRadius: BorderRadius.circular(10),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      icon,
                      size: 17,
                      color: isSelected
                          ? Colors.white
                          : _StaffPalette.darkText,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: isSelected
                              ? Colors.white
                              : _StaffPalette.darkText,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: _StaffPalette.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _StaffPalette.sageBorder),
      ),
      child: Row(
        children: [
          buildSegment(
            key: const Key('staff_tab_trainers'),
            role: StaffRoleTab.trainers,
            icon: Icons.fitness_center_outlined,
            label: 'Trainers',
          ),
          buildSegment(
            key: const Key('staff_tab_receptionists'),
            role: StaffRoleTab.receptionists,
            icon: Icons.person_outline,
            label: 'Receptionists',
          ),
        ],
      ),
    );
  }

  Widget _buildRoleHeaderRow(bool isTrainer) {
    final title = isTrainer ? 'Trainers' : 'Receptionists';
    final buttonLabel = isTrainer ? 'New trainer' : 'New receptionist';

    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: _StaffPalette.darkText,
            ),
          ),
          ElevatedButton(
            key: Key(
              isTrainer
                  ? 'new_trainer_button'
                  : 'new_receptionist_button',
            ),
            onPressed: isTrainer
                ? () => _openTrainerForm()
                : () => _openReceptionistForm(),
            style: ElevatedButton.styleFrom(
              backgroundColor: _StaffPalette.forestGreen,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.add, size: 17),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    buttonLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatsRow({
    required int total,
    required int active,
    required int inactive,
  }) {
    Widget statCard({
      required Key key,
      required String label,
      required String filterValue,
      required int value,
    }) {
      final highlight = _filterStatus == filterValue;
      return Expanded(
        child: Semantics(
          button: true,
          selected: highlight,
          label: label,
          child: Material(
            color: highlight ? _StaffPalette.sagePill : _StaffPalette.surface,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              key: key,
              onTap: () => setState(() => _filterStatus = filterValue),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: highlight
                        ? _StaffPalette.sagePill
                        : _StaffPalette.sageBorder,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.4,
                        color: highlight
                            ? _StaffPalette.forestGreen
                            : _StaffPalette.mutedText,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      value.toString(),
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: highlight
                            ? _StaffPalette.forestGreen
                            : _StaffPalette.darkText,
                        height: 1.1,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          statCard(
            key: const Key('staff_stat_total'),
            label: 'TOTAL',
            filterValue: 'All',
            value: total,
          ),
          const SizedBox(width: 8),
          statCard(
            key: const Key('staff_stat_active'),
            label: 'ACTIVE',
            filterValue: 'Active',
            value: active,
          ),
          const SizedBox(width: 8),
          statCard(
            key: const Key('staff_stat_inactive'),
            label: 'INACTIVE',
            filterValue: 'Inactive',
            value: inactive,
          ),
        ],
      ),
    );
  }

  Widget _buildSearchAndLayoutRow() {
    Widget toggleButton(String mode, IconData icon) {
      final selected = _viewMode == mode;
      return InkWell(
        key: Key('staff_view_toggle_$mode'),
        onTap: () => setState(() => _viewMode = mode),
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? _StaffPalette.sagePill : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            icon,
            size: 18,
            color: selected
                ? _StaffPalette.forestGreen
                : _StaffPalette.mutedText,
          ),
        ),
      );
    }

    return Row(
      children: [
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: _StaffPalette.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _StaffPalette.sageBorder),
            ),
            child: Row(
              children: [
                const Padding(
                  padding: EdgeInsets.only(left: 12, right: 8),
                  child: Icon(
                    Icons.search,
                    color: _StaffPalette.mutedText,
                    size: 19,
                  ),
                ),
                Expanded(
                  child: TextField(
                    key: const Key('staff_search_field'),
                    controller: _searchController,
                    onChanged: (v) => setState(() => _searchQuery = v),
                    style: const TextStyle(
                      fontSize: 14,
                      color: _StaffPalette.darkText,
                    ),
                    decoration: const InputDecoration(
                      hintText: 'Search by name or email',
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(vertical: 11),
                      hintStyle: TextStyle(
                        fontSize: 14,
                        color: _StaffPalette.mutedText,
                      ),
                    ),
                  ),
                ),
                if (_searchQuery.isNotEmpty)
                  IconButton(
                    icon: const Icon(
                      Icons.close,
                      size: 17,
                      color: _StaffPalette.mutedText,
                    ),
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Clear search',
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _searchQuery = '');
                    },
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: _StaffPalette.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _StaffPalette.sageBorder),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              toggleButton('grid', Icons.grid_view_outlined),
              toggleButton('list', Icons.view_list_rounded),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyState(bool isTrainer) {
    final rolePlural = isTrainer ? 'trainers' : 'receptionists';
    final hasFilter =
        _searchQuery.trim().isNotEmpty || _filterStatus != 'All';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 34),
      decoration: BoxDecoration(
        color: _StaffPalette.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _StaffPalette.sageBorder),
      ),
      child: Column(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: const BoxDecoration(
              color: _StaffPalette.sageSoft,
              shape: BoxShape.circle,
            ),
            child: Icon(
              isTrainer
                  ? Icons.fitness_center_outlined
                  : Icons.person_outline,
              size: 25,
              color: _StaffPalette.forestGreen,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            hasFilter
                ? 'No $rolePlural match your filter'
                : 'No $rolePlural provisioned yet',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: _StaffPalette.darkText,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            hasFilter
                ? 'Try clearing your search text or status filter.'
                : 'Tap New ${isTrainer ? 'trainer' : 'receptionist'} to add one.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13,
              color: _StaffPalette.mutedText,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildListCards(
    List<Map<String, dynamic>> items, {
    required bool isTrainer,
  }) {
    return Column(
      children: items
          .map(
            (item) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _buildStaffCard(item, isTrainer: isTrainer, compact: false),
            ),
          )
          .toList(),
    );
  }

  Widget _buildGridCards(
    List<Map<String, dynamic>> items, {
    required bool isTrainer,
  }) {
    final rowCount = (items.length + 1) ~/ 2;
    return Column(
      children: List.generate(rowCount, (rowIdx) {
        final i1 = rowIdx * 2;
        final i2 = i1 + 1;
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _buildStaffCard(
                    items[i1],
                    isTrainer: isTrainer,
                    compact: true,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: i2 < items.length
                      ? _buildStaffCard(
                          items[i2],
                          isTrainer: isTrainer,
                          compact: true,
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        );
      }),
    );
  }

  Widget _buildStaffCard(
    Map<String, dynamic> item, {
    required bool isTrainer,
    required bool compact,
  }) {
    final id = _staffId(item);
    final name = _staffName(item, isTrainer: isTrainer);
    final subtitle = _staffSubtitle(item, isTrainer: isTrainer);
    final email = _staffEmail(item);
    final status = _staffStatus(item);
    final isActive = status.toLowerCase() == 'active';
    final initial = name.isNotEmpty ? name[0].toUpperCase() : '?';
    final clients = (item['clients'] ?? 0).toString();
    final since = formatStaffSinceDate(item['joinDate']);

    final showEmailLine =
        email.isNotEmpty && email.toLowerCase() != name.toLowerCase();

    void handleView() {
      if (isTrainer) {
        _viewTrainerProfile(item);
      } else {
        _viewReceptionistProfile(item);
      }
    }

    void handleEdit() {
      if (isTrainer) {
        _openTrainerForm(item);
      } else {
        _openReceptionistForm(item);
      }
    }

    Widget statusBadge() => Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: isActive
                ? _StaffPalette.sagePill
                : _StaffPalette.inactivePillBg,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            status,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: compact ? 10.5 : 11.5,
              fontWeight: FontWeight.w700,
              color: isActive
                  ? _StaffPalette.forestGreen
                  : _StaffPalette.inactivePillText,
            ),
          ),
        );

    return Container(
      key: Key('staff_${compact ? 'grid' : 'list'}_card_$id'),
      padding: EdgeInsets.all(compact ? 11 : 14),
      decoration: BoxDecoration(
        color: _StaffPalette.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _StaffPalette.sageBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (compact) ...[
            Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: _StaffPalette.sageSoft,
                  child: Text(
                    initial,
                    style: const TextStyle(
                      color: _StaffPalette.forestGreen,
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                ),
                const Spacer(),
                Flexible(child: statusBadge()),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              name,
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: _StaffPalette.darkText,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: const TextStyle(
                fontSize: 12,
                color: _StaffPalette.mutedText,
              ),
            ),
            if (showEmailLine) ...[
              const SizedBox(height: 2),
              Text(
                email,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: _StaffPalette.mutedText,
                ),
              ),
            ],
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 21,
                  backgroundColor: _StaffPalette.sageSoft,
                  child: Text(
                    initial,
                    style: const TextStyle(
                      color: _StaffPalette.forestGreen,
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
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
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: _StaffPalette.darkText,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          fontSize: 13,
                          color: _StaffPalette.mutedText,
                        ),
                      ),
                      if (showEmailLine) ...[
                        const SizedBox(height: 2),
                        Text(
                          email,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: _StaffPalette.mutedText,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                statusBadge(),
              ],
            ),
          if (compact) const Spacer(),
          const SizedBox(height: 10),
          const Divider(
            height: 1,
            thickness: 1,
            color: _StaffPalette.sageBorder,
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Total clients',
                      style: TextStyle(
                        fontSize: compact ? 11 : 12,
                        color: _StaffPalette.mutedText,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      clients,
                      style: TextStyle(
                        fontSize: compact ? 13.5 : 14.5,
                        fontWeight: FontWeight.w700,
                        color: _StaffPalette.forestGreen,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'Since',
                      style: TextStyle(
                        fontSize: compact ? 11 : 12,
                        color: _StaffPalette.mutedText,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      since,
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontSize: compact ? 13.5 : 14.5,
                        fontWeight: FontWeight.w700,
                        color: _StaffPalette.darkText,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(
            height: 1,
            thickness: 1,
            color: _StaffPalette.sageBorder,
          ),
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 4,
              runSpacing: 4,
              children: [
                InkWell(
                  key: Key('staff_view_details_$id'),
                  onTap: handleView,
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            'View details',
                            softWrap: true,
                            style: TextStyle(
                              fontSize: compact ? 12 : 13.5,
                              fontWeight: FontWeight.w700,
                              color: _StaffPalette.forestGreen,
                            ),
                          ),
                        ),
                        const SizedBox(width: 2),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: compact ? 16 : 18,
                          color: _StaffPalette.forestGreen,
                        ),
                      ],
                    ),
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    InkWell(
                      key: Key('staff_edit_$id'),
                      onTap: handleEdit,
                      borderRadius: BorderRadius.circular(8),
                      child: const Padding(
                        padding: EdgeInsets.all(6),
                        child: Icon(
                          Icons.edit_outlined,
                          size: 18,
                          color: _StaffPalette.mutedText,
                        ),
                      ),
                    ),
                    Container(
                      width: 1,
                      height: 16,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      color: _StaffPalette.sageBorder,
                    ),
                    InkWell(
                      key: Key('staff_delete_$id'),
                      onTap: () => _confirmAndDelete(
                        item: item,
                        isTrainer: isTrainer,
                      ),
                      borderRadius: BorderRadius.circular(8),
                      child: const Padding(
                        padding: EdgeInsets.all(6),
                        child: Icon(
                          Icons.delete_outline,
                          size: 18,
                          color: _StaffPalette.mutedText,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Full-screen Scrollable Add / Edit Staff Forms ─────────────────────────

class _StaffTrainerFormScreen extends StatefulWidget {
  final Map<String, dynamic>? trainer;
  final StaffMutationCallback? onSave;

  const _StaffTrainerFormScreen({this.trainer, this.onSave});

  @override
  State<_StaffTrainerFormScreen> createState() =>
      _StaffTrainerFormScreenState();
}

class _StaffTrainerFormScreenState extends State<_StaffTrainerFormScreen> {
  final _scrollController = ScrollController();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _designationCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  final _nameKey = GlobalKey();
  final _emailKey = GlobalKey();
  final _designationKey = GlobalKey();
  final _genderKey = GlobalKey();
  final _passwordKey = GlobalKey();

  final _nameFocus = FocusNode();
  final _emailFocus = FocusNode();
  final _designationFocus = FocusNode();
  final _genderFocus = FocusNode();
  final _passwordFocus = FocusNode();

  String _gender = '';
  bool _obscurePassword = true;
  bool _isSubmitting = false;
  String? _submitError;
  final Map<String, String> _errors = {};

  bool get _isEditing => widget.trainer != null;

  @override
  void initState() {
    super.initState();
    final t = widget.trainer;
    if (t != null) {
      _nameCtrl.text = (t['name'] ??
              t['fullName'] ??
              t['user']?['fullName'] ??
              t['user']?['name'] ??
              '')
          .toString();
      _emailCtrl.text = (t['email'] ?? t['user']?['email'] ?? '').toString();
      _phoneCtrl.text =
          (t['phone'] ?? t['user']?['phoneNumber'] ?? '').toString();
      _designationCtrl.text =
          (t['designation'] ?? t['specialization'] ?? '').toString();
      _gender = (t['gender'] ?? '').toString();
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _designationCtrl.dispose();
    _passwordCtrl.dispose();
    _nameFocus.dispose();
    _emailFocus.dispose();
    _designationFocus.dispose();
    _genderFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  bool _validate() {
    final nextErrors = <String, String>{};
    if (_nameCtrl.text.trim().isEmpty) {
      nextErrors['name'] = 'Full name is required';
    }
    final email = _emailCtrl.text.trim();
    if (email.isEmpty) {
      nextErrors['email'] = 'Email address is required';
    } else if (!email.contains('@') || !email.contains('.')) {
      nextErrors['email'] = 'Enter a valid email address';
    }
    if (_designationCtrl.text.trim().isEmpty) {
      nextErrors['designation'] = 'Designation is required';
    }
    if (_gender.trim().isEmpty) {
      nextErrors['gender'] = 'Gender is required';
    }
    if (!_isEditing && _passwordCtrl.text.trim().isEmpty) {
      nextErrors['password'] = 'Password is required';
    }

    setState(() {
      _errors
        ..clear()
        ..addAll(nextErrors);
      _submitError = null;
    });

    if (nextErrors.isNotEmpty) {
      GlobalKey? targetKey;
      FocusNode? targetFocus;
      if (nextErrors.containsKey('name')) {
        targetKey = _nameKey;
        targetFocus = _nameFocus;
      } else if (nextErrors.containsKey('email')) {
        targetKey = _emailKey;
        targetFocus = _emailFocus;
      } else if (nextErrors.containsKey('designation')) {
        targetKey = _designationKey;
        targetFocus = _designationFocus;
      } else if (nextErrors.containsKey('gender')) {
        targetKey = _genderKey;
        targetFocus = _genderFocus;
      } else if (nextErrors.containsKey('password')) {
        targetKey = _passwordKey;
        targetFocus = _passwordFocus;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final ctx = targetKey?.currentContext;
        if (ctx != null) {
          Scrollable.ensureVisible(
            ctx,
            duration: const Duration(milliseconds: 220),
            alignment: 0.2,
          );
        }
        targetFocus?.requestFocus();
      });
      return false;
    }
    return true;
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    if (!_validate()) return;

    setState(() {
      _isSubmitting = true;
      _submitError = null;
    });

    final payload = <String, dynamic>{
      'name': _nameCtrl.text.trim(),
      'email': _emailCtrl.text.trim(),
      'phone': _phoneCtrl.text.trim(),
      'designation': _designationCtrl.text.trim(),
      'password': _passwordCtrl.text,
      'gender': _gender,
      'status': widget.trainer?['status'] ?? 'Active',
    };

    try {
      final editId = _isEditing
          ? (widget.trainer!['id'] ?? widget.trainer!['_id'])?.toString()
          : null;
      Map<String, dynamic> result;
      if (widget.onSave != null) {
        result = await widget.onSave!(payload, editId);
      } else {
        final url = _isEditing
            ? ApiConstants.nutraTrainerUpdate(editId!)
            : ApiConstants.nutraTrainers;
        final res = _isEditing
            ? await ApiService.put(url, data: payload)
            : await ApiService.post(url, data: payload);
        result = res.data is Map
            ? Map<String, dynamic>.from(res.data)
            : <String, dynamic>{'success': false};
      }

      if (!mounted) return;
      if (result['success'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result['message']?.toString() ??
                  (_isEditing ? 'Trainer updated' : 'Trainer added'),
            ),
            backgroundColor: _StaffPalette.forestGreen,
          ),
        );
        Navigator.pop(context, true);
      } else {
        setState(() {
          _submitError =
              result['message']?.toString() ?? 'Failed to save trainer';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _submitError = 'Failed to save trainer');
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _StaffPalette.background,
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        backgroundColor: _StaffPalette.forestGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          tooltip: 'Back',
          onPressed: () => Navigator.pop(context, false),
        ),
        title: Text(
          _isEditing ? 'Edit trainer' : 'New trainer',
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 19,
          ),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              controller: _scrollController,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: _StaffPalette.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _StaffPalette.sageBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_submitError != null) ...[
                      _StaffErrorBanner(message: _submitError!),
                      const SizedBox(height: 14),
                    ],
                    _StaffLabeledField(
                      containerKey: _nameKey,
                      label: 'Full name *',
                      child: _staffTextInput(
                        fieldKey: const Key('trainer_full_name_field'),
                        controller: _nameCtrl,
                        focusNode: _nameFocus,
                        icon: Icons.person_outline,
                        hint: 'Enter full name',
                        errorText: _errors['name'],
                        onChanged: (_) => setState(() => _errors.remove('name')),
                      ),
                    ),
                    const SizedBox(height: 14),
                    _StaffLabeledField(
                      containerKey: _emailKey,
                      label: 'Email address *',
                      child: _staffTextInput(
                        fieldKey: const Key('trainer_email_field'),
                        controller: _emailCtrl,
                        focusNode: _emailFocus,
                        icon: Icons.mail_outline,
                        hint: 'Enter email address',
                        enabled: !_isEditing,
                        keyboardType: TextInputType.emailAddress,
                        errorText: _errors['email'],
                        onChanged: (_) =>
                            setState(() => _errors.remove('email')),
                      ),
                    ),
                    const SizedBox(height: 14),
                    _StaffLabeledField(
                      label: 'Contact number',
                      child: _staffTextInput(
                        fieldKey: const Key('trainer_phone_field'),
                        controller: _phoneCtrl,
                        icon: Icons.phone_outlined,
                        hint: 'Enter contact number',
                        keyboardType: TextInputType.phone,
                      ),
                    ),
                    const SizedBox(height: 14),
                    _StaffLabeledField(
                      containerKey: _designationKey,
                      label: 'Designation *',
                      child: _staffTextInput(
                        fieldKey: const Key('trainer_designation_field'),
                        controller: _designationCtrl,
                        focusNode: _designationFocus,
                        icon: Icons.work_outline,
                        hint: 'e.g. Senior Nutritionist',
                        errorText: _errors['designation'],
                        onChanged: (_) =>
                            setState(() => _errors.remove('designation')),
                      ),
                    ),
                    const SizedBox(height: 14),
                    _StaffLabeledField(
                      containerKey: _genderKey,
                      label: 'Gender *',
                      child: _StaffGenderDropdown(
                        fieldKey: const Key('trainer_gender_field'),
                        focusNode: _genderFocus,
                        value: _gender.isNotEmpty ? _gender : null,
                        errorText: _errors['gender'],
                        onChanged: (val) {
                          if (val == null) return;
                          setState(() {
                            _gender = val;
                            _errors.remove('gender');
                          });
                        },
                      ),
                    ),
                    const SizedBox(height: 14),
                    _StaffLabeledField(
                      containerKey: _passwordKey,
                      label: _isEditing ? 'Password' : 'Password *',
                      child: _staffTextInput(
                        fieldKey: const Key('trainer_password_field'),
                        controller: _passwordCtrl,
                        focusNode: _passwordFocus,
                        icon: Icons.lock_outline,
                        hint: _isEditing
                            ? 'Leave blank to keep current password'
                            : 'Enter password',
                        obscureText: _obscurePassword,
                        errorText: _errors['password'],
                        suffixIcon: IconButton(
                          key: const Key('trainer_password_toggle'),
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            size: 19,
                            color: _StaffPalette.mutedText,
                          ),
                          tooltip: _obscurePassword
                              ? 'Show password'
                              : 'Hide password',
                          onPressed: () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                        ),
                        onChanged: (_) =>
                            setState(() => _errors.remove('password')),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const _FirstSignInHelperBanner(),
                  ],
                ),
              ),
            ),
          ),
          _StickySubmitFooter(
            buttonKey: const Key('trainer_submit_button'),
            label: _isEditing ? 'Update staff' : 'Add staff',
            isSubmitting: _isSubmitting,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}

class _StaffReceptionistFormScreen extends StatefulWidget {
  final Map<String, dynamic>? receptionist;
  final StaffMutationCallback? onSave;

  const _StaffReceptionistFormScreen({this.receptionist, this.onSave});

  @override
  State<_StaffReceptionistFormScreen> createState() =>
      _StaffReceptionistFormScreenState();
}

class _StaffReceptionistFormScreenState
    extends State<_StaffReceptionistFormScreen> {
  final _scrollController = ScrollController();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  final _nameKey = GlobalKey();
  final _emailKey = GlobalKey();
  final _passwordKey = GlobalKey();

  final _nameFocus = FocusNode();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();

  bool _obscurePassword = true;
  bool _isSubmitting = false;
  String? _submitError;
  final Map<String, String> _errors = {};

  bool get _isEditing => widget.receptionist != null;

  @override
  void initState() {
    super.initState();
    final r = widget.receptionist;
    if (r != null) {
      final rawName = (r['name'] ?? r['fullName'] ?? '').toString();
      _nameCtrl.text = rawName.contains('@') ? '' : rawName;
      _emailCtrl.text = (r['email'] ?? '').toString();
      _phoneCtrl.text = (r['phone'] ?? '').toString();
      _addressCtrl.text = (r['address'] ?? '').toString();
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _addressCtrl.dispose();
    _passwordCtrl.dispose();
    _nameFocus.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  bool _validate() {
    final nextErrors = <String, String>{};
    if (_nameCtrl.text.trim().isEmpty) {
      nextErrors['name'] = 'Full name is required';
    }
    final email = _emailCtrl.text.trim();
    if (email.isEmpty) {
      nextErrors['email'] = 'Email address is required';
    } else if (!email.contains('@') || !email.contains('.')) {
      nextErrors['email'] = 'Enter a valid email address';
    }
    if (!_isEditing && _passwordCtrl.text.trim().isEmpty) {
      nextErrors['password'] = 'Password is required';
    }

    setState(() {
      _errors
        ..clear()
        ..addAll(nextErrors);
      _submitError = null;
    });

    if (nextErrors.isNotEmpty) {
      GlobalKey? targetKey;
      FocusNode? targetFocus;
      if (nextErrors.containsKey('name')) {
        targetKey = _nameKey;
        targetFocus = _nameFocus;
      } else if (nextErrors.containsKey('email')) {
        targetKey = _emailKey;
        targetFocus = _emailFocus;
      } else if (nextErrors.containsKey('password')) {
        targetKey = _passwordKey;
        targetFocus = _passwordFocus;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final ctx = targetKey?.currentContext;
        if (ctx != null) {
          Scrollable.ensureVisible(
            ctx,
            duration: const Duration(milliseconds: 220),
            alignment: 0.2,
          );
        }
        targetFocus?.requestFocus();
      });
      return false;
    }
    return true;
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    if (!_validate()) return;

    setState(() {
      _isSubmitting = true;
      _submitError = null;
    });

    final existingRole = widget.receptionist?['role']?.toString() ?? '';
    final existingSpec =
        widget.receptionist?['specialization']?.toString() ?? '';
    final payload = <String, dynamic>{
      'name': _nameCtrl.text.trim(),
      'email': _emailCtrl.text.trim(),
      'phone': _phoneCtrl.text.trim(),
      'password': _passwordCtrl.text,
      'address': _addressCtrl.text.trim(),
      'role': existingRole == 'Nutrition Specialist' ? '' : existingRole,
      'specialization':
          existingSpec == 'Nutrition Specialist' ? '' : existingSpec,
      'status': widget.receptionist?['status'] ?? 'Active',
    };

    try {
      final editId = _isEditing
          ? (widget.receptionist!['id'] ?? widget.receptionist!['_id'])
              ?.toString()
          : null;
      Map<String, dynamic> result;
      if (widget.onSave != null) {
        result = await widget.onSave!(payload, editId);
      } else {
        final url = _isEditing
            ? ApiConstants.nutraReceptionistUpdate(editId!)
            : ApiConstants.nutraReceptionists;
        final res = _isEditing
            ? await ApiService.put(url, data: payload)
            : await ApiService.post(url, data: payload);
        result = res.data is Map
            ? Map<String, dynamic>.from(res.data)
            : <String, dynamic>{'success': false};
      }

      if (!mounted) return;
      if (result['success'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result['message']?.toString() ??
                  (_isEditing ? 'Receptionist updated' : 'Receptionist saved'),
            ),
            backgroundColor: _StaffPalette.forestGreen,
          ),
        );
        Navigator.pop(context, true);
      } else {
        setState(() {
          _submitError =
              result['message']?.toString() ?? 'Failed to save receptionist';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _submitError = 'Failed to save receptionist');
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _StaffPalette.background,
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        backgroundColor: _StaffPalette.forestGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          tooltip: 'Back',
          onPressed: () => Navigator.pop(context, false),
        ),
        title: Text(
          _isEditing ? 'Edit receptionist' : 'New receptionist',
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 19,
          ),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              controller: _scrollController,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: _StaffPalette.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _StaffPalette.sageBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_submitError != null) ...[
                      _StaffErrorBanner(message: _submitError!),
                      const SizedBox(height: 14),
                    ],
                    _StaffLabeledField(
                      containerKey: _nameKey,
                      label: 'Full name *',
                      child: _staffTextInput(
                        fieldKey: const Key('receptionist_full_name_field'),
                        controller: _nameCtrl,
                        focusNode: _nameFocus,
                        icon: Icons.person_outline,
                        hint: 'Enter full name',
                        errorText: _errors['name'],
                        onChanged: (_) =>
                            setState(() => _errors.remove('name')),
                      ),
                    ),
                    const SizedBox(height: 14),
                    _StaffLabeledField(
                      containerKey: _emailKey,
                      label: 'Email address *',
                      child: _staffTextInput(
                        fieldKey: const Key('receptionist_email_field'),
                        controller: _emailCtrl,
                        focusNode: _emailFocus,
                        icon: Icons.mail_outline,
                        hint: 'Enter email address',
                        enabled: !_isEditing,
                        keyboardType: TextInputType.emailAddress,
                        errorText: _errors['email'],
                        onChanged: (_) =>
                            setState(() => _errors.remove('email')),
                      ),
                    ),
                    const SizedBox(height: 14),
                    _StaffLabeledField(
                      label: 'Contact number',
                      child: _staffTextInput(
                        fieldKey: const Key('receptionist_phone_field'),
                        controller: _phoneCtrl,
                        icon: Icons.phone_outlined,
                        hint: 'Enter contact number',
                        keyboardType: TextInputType.phone,
                      ),
                    ),
                    const SizedBox(height: 14),
                    _StaffLabeledField(
                      label: 'Address / location',
                      child: _staffTextInput(
                        fieldKey: const Key('receptionist_address_field'),
                        controller: _addressCtrl,
                        icon: Icons.location_on_outlined,
                        hint: 'Enter address or location',
                      ),
                    ),
                    const SizedBox(height: 14),
                    _StaffLabeledField(
                      containerKey: _passwordKey,
                      label: _isEditing ? 'Password' : 'Password *',
                      child: _staffTextInput(
                        fieldKey: const Key('receptionist_password_field'),
                        controller: _passwordCtrl,
                        focusNode: _passwordFocus,
                        icon: Icons.lock_outline,
                        hint: _isEditing
                            ? 'Leave blank to keep current password'
                            : 'Enter password',
                        obscureText: _obscurePassword,
                        errorText: _errors['password'],
                        suffixIcon: IconButton(
                          key: const Key('receptionist_password_toggle'),
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            size: 19,
                            color: _StaffPalette.mutedText,
                          ),
                          tooltip: _obscurePassword
                              ? 'Show password'
                              : 'Hide password',
                          onPressed: () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                        ),
                        onChanged: (_) =>
                            setState(() => _errors.remove('password')),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const _FirstSignInHelperBanner(),
                  ],
                ),
              ),
            ),
          ),
          _StickySubmitFooter(
            buttonKey: const Key('receptionist_submit_button'),
            label: 'Save',
            isSubmitting: _isSubmitting,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}

// ─── Shared Form Controls ──────────────────────────────────────────────────

class _StaffLabeledField extends StatelessWidget {
  final Key? containerKey;
  final String label;
  final Widget child;

  const _StaffLabeledField({
    this.containerKey,
    required this.label,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      key: containerKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: _StaffPalette.darkText,
            ),
          ),
          const SizedBox(height: 6),
          child,
        ],
      ),
    );
  }
}

Widget _staffTextInput({
  Key? fieldKey,
  required TextEditingController controller,
  FocusNode? focusNode,
  required IconData icon,
  required String hint,
  bool enabled = true,
  bool obscureText = false,
  TextInputType? keyboardType,
  String? errorText,
  Widget? suffixIcon,
  ValueChanged<String>? onChanged,
}) {
  const rad = BorderRadius.all(Radius.circular(10));
  return TextField(
    key: fieldKey,
    controller: controller,
    focusNode: focusNode,
    enabled: enabled,
    obscureText: obscureText,
    keyboardType: keyboardType,
    onChanged: onChanged,
    style: TextStyle(
      fontSize: 14.5,
      color: enabled ? _StaffPalette.darkText : _StaffPalette.mutedText,
    ),
    decoration: InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(fontSize: 14, color: Color(0xFF7D8B83)),
      errorText: errorText,
      errorMaxLines: 2,
      filled: true,
      fillColor: enabled ? Colors.white : const Color(0xFFF6F8F6),
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
      prefixIcon: Icon(icon, size: 19, color: _StaffPalette.mutedText),
      suffixIcon: suffixIcon,
      border: const OutlineInputBorder(
        borderRadius: rad,
        borderSide: BorderSide(color: _StaffPalette.sageBorder),
      ),
      enabledBorder: const OutlineInputBorder(
        borderRadius: rad,
        borderSide: BorderSide(color: _StaffPalette.sageBorder),
      ),
      disabledBorder: const OutlineInputBorder(
        borderRadius: rad,
        borderSide: BorderSide(color: _StaffPalette.sageBorder),
      ),
      focusedBorder: const OutlineInputBorder(
        borderRadius: rad,
        borderSide: BorderSide(color: _StaffPalette.forestGreen, width: 1.5),
      ),
      errorBorder: const OutlineInputBorder(
        borderRadius: rad,
        borderSide: BorderSide(color: _StaffPalette.danger),
      ),
      focusedErrorBorder: const OutlineInputBorder(
        borderRadius: rad,
        borderSide: BorderSide(color: _StaffPalette.danger, width: 1.5),
      ),
    ),
  );
}

class _StaffGenderDropdown extends StatelessWidget {
  final Key? fieldKey;
  final FocusNode focusNode;
  final String? value;
  final String? errorText;
  final ValueChanged<String?> onChanged;

  const _StaffGenderDropdown({
    this.fieldKey,
    required this.focusNode,
    required this.value,
    this.errorText,
    required this.onChanged,
  });

  static const _options = ['Male', 'Female', 'Other'];

  Future<void> _openMenu(BuildContext context) async {
    focusNode.requestFocus();
    final renderBox = context.findRenderObject() as RenderBox?;
    final overlayBox =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (renderBox == null || overlayBox == null) return;

    final topLeft = renderBox.localToGlobal(Offset.zero, ancestor: overlayBox);
    final bottomRight = renderBox.localToGlobal(
      renderBox.size.bottomRight(Offset.zero),
      ancestor: overlayBox,
    );

    final picked = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        Rect.fromLTRB(topLeft.dx, bottomRight.dy + 4, bottomRight.dx, bottomRight.dy + 4),
        Offset.zero & overlayBox.size,
      ),
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 4,
      constraints: BoxConstraints(
        minWidth: renderBox.size.width,
        maxWidth: renderBox.size.width,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: _StaffPalette.sageBorder),
      ),
      items: _options.map((opt) {
        final selected = opt == value;
        return PopupMenuItem<String>(
          value: opt,
          height: 44,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  opt,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: _StaffPalette.darkText,
                  ),
                ),
              ),
              if (selected)
                const Icon(
                  Icons.check_rounded,
                  size: 18,
                  color: _StaffPalette.forestGreen,
                ),
            ],
          ),
        );
      }).toList(),
    );

    if (picked != null) {
      onChanged(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasError = errorText != null && errorText!.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Focus(
          focusNode: focusNode,
          child: Builder(
            builder: (innerCtx) => InkWell(
              key: fieldKey,
              onTap: () => _openMenu(innerCtx),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: hasError
                        ? _StaffPalette.danger
                        : _StaffPalette.sageBorder,
                    width: hasError ? 1.5 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.people_outline,
                      size: 19,
                      color: _StaffPalette.mutedText,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        value != null && value!.isNotEmpty
                            ? value!
                            : 'Select gender',
                        style: TextStyle(
                          fontSize: 14.5,
                          color: value != null && value!.isNotEmpty
                              ? _StaffPalette.darkText
                              : const Color(0xFF7D8B83),
                        ),
                      ),
                    ),
                    const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 20,
                      color: _StaffPalette.darkText,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (hasError)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 12),
            child: Text(
              errorText!,
              style: const TextStyle(
                fontSize: 12,
                color: _StaffPalette.danger,
              ),
            ),
          ),
      ],
    );
  }
}

class _FirstSignInHelperBanner extends StatelessWidget {
  const _FirstSignInHelperBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: _StaffPalette.sageSoft,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _StaffPalette.sageBorder),
      ),
      child: const Row(
        children: [
          Icon(
            Icons.info_outline_rounded,
            size: 18,
            color: _StaffPalette.forestGreen,
          ),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Used for first sign-in. Can be changed later.',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: _StaffPalette.darkText,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StaffErrorBanner extends StatelessWidget {
  final String message;

  const _StaffErrorBanner({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFFECACA)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline,
            size: 18,
            color: _StaffPalette.danger,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: _StaffPalette.danger,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StickySubmitFooter extends StatelessWidget {
  final Key buttonKey;
  final String label;
  final bool isSubmitting;
  final VoidCallback onPressed;

  const _StickySubmitFooter({
    required this.buttonKey,
    required this.label,
    required this.isSubmitting,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        16,
        10,
        16,
        12 + MediaQuery.paddingOf(context).bottom,
      ),
      decoration: const BoxDecoration(
        color: _StaffPalette.background,
        border: Border(top: BorderSide(color: _StaffPalette.sageBorder)),
      ),
      child: SizedBox(
        width: double.infinity,
        child: ElevatedButton(
          key: buttonKey,
          onPressed: isSubmitting ? null : onPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: _StaffPalette.forestGreen,
            foregroundColor: Colors.white,
            disabledBackgroundColor:
                _StaffPalette.forestGreen.withValues(alpha: 0.6),
            elevation: 0,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: isSubmitting
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2,
                  ),
                )
              : Text(
                  label,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
        ),
      ),
    );
  }
}

// ─── Staff Profile Detail Dialogs ──────────────────────────────────────────

class _TrainerProfileDialog extends StatelessWidget {
  final Map<String, dynamic> profile;
  final Map<String, dynamic> fallbackSummary;
  final VoidCallback onEdit;

  const _TrainerProfileDialog({
    required this.profile,
    required this.fallbackSummary,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final name = (profile['user']?['fullName'] ??
            profile['user']?['name'] ??
            profile['name'] ??
            fallbackSummary['name'] ??
            'N/A')
        .toString();
    final desg = (profile['designation'] ??
            fallbackSummary['designation'] ??
            'Nutra Trainer')
        .toString();
    final age = (profile['age'] ?? 'N/A').toString();
    final gender =
        (profile['gender'] ?? fallbackSummary['gender'] ?? 'N/A').toString();
    final exp = profile['experience'] ?? 0;
    final status =
        (profile['status'] ?? fallbackSummary['status'] ?? 'Active').toString();
    final email = (profile['user']?['email'] ??
            profile['email'] ??
            fallbackSummary['email'] ??
            'N/A')
        .toString();
    final phone = (profile['user']?['phoneNumber'] ??
            profile['phone'] ??
            fallbackSummary['phone'] ??
            'N/A')
        .toString();
    final specs =
        profile['specialization'] is List ? profile['specialization'] as List : [];
    final desc =
        (profile['description'] ?? 'No biography provided.').toString();
    final certs =
        profile['certifications'] is List ? profile['certifications'] as List : [];

    return Dialog(
      backgroundColor: _StaffPalette.background,
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 600,
          maxHeight: MediaQuery.sizeOf(context).height * 0.88,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              color: _StaffPalette.forestGreen,
              padding: const EdgeInsets.fromLTRB(18, 10, 8, 10),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Trainer profile',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: _StaffPalette.sageBorder),
                      ),
                      child: Column(
                        children: [
                          CircleAvatar(
                            radius: 34,
                            backgroundColor: _StaffPalette.sageSoft,
                            backgroundImage: profile['profileImage'] != null
                                ? NetworkImage(
                                    '${ApiConstants.baseUrl}${profile['profileImage']}',
                                  )
                                : null,
                            child: profile['profileImage'] == null
                                ? Text(
                                    name.isNotEmpty
                                        ? name[0].toUpperCase()
                                        : 'T',
                                    style: const TextStyle(
                                      fontSize: 26,
                                      fontWeight: FontWeight.w700,
                                      color: _StaffPalette.forestGreen,
                                    ),
                                  )
                                : null,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            name,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: _StaffPalette.darkText,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            desg,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 13,
                              color: _StaffPalette.forestGreen,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: _infoBox('Age', age)),
                          const SizedBox(width: 8),
                          Expanded(child: _infoBox('Gender', gender)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: _infoBox('Experience', '$exp Yrs')),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _infoBox(
                              'Status',
                              status,
                              valueColor: _StaffPalette.forestGreen,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    _contactBox(Icons.mail_outline, 'Email address', email),
                    const SizedBox(height: 8),
                    _contactBox(Icons.phone_outlined, 'Phone number', phone),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: _StaffPalette.sageBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Specializations',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: _StaffPalette.forestGreen,
                            ),
                          ),
                          const SizedBox(height: 8),
                          if (specs.isEmpty)
                            const Text(
                              'No specializations listed.',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: _StaffPalette.mutedText,
                              ),
                            )
                          else
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: specs
                                  .map(
                                    (s) => Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: _StaffPalette.sageSoft,
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: Text(
                                        s.toString(),
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: _StaffPalette.forestGreen,
                                        ),
                                      ),
                                    ),
                                  )
                                  .toList(),
                            ),
                          const SizedBox(height: 14),
                          const Text(
                            'Bio / Description',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: _StaffPalette.forestGreen,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            desc,
                            style: const TextStyle(
                              fontSize: 13,
                              color: _StaffPalette.darkText,
                            ),
                          ),
                          const SizedBox(height: 14),
                          const Text(
                            'Certifications',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: _StaffPalette.forestGreen,
                            ),
                          ),
                          const SizedBox(height: 6),
                          if (certs.isEmpty)
                            const Text(
                              'No certifications listed.',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: _StaffPalette.mutedText,
                              ),
                            )
                          else
                            ...certs.map(
                              (cert) => Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Text(
                                  '• ${cert['name'] ?? 'Certification'}',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: _StaffPalette.darkText,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              decoration: const BoxDecoration(
                color: Colors.white,
                border:
                    Border(top: BorderSide(color: _StaffPalette.sageBorder)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        Navigator.pop(context);
                        onEdit();
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _StaffPalette.forestGreen,
                        side: const BorderSide(color: _StaffPalette.sageBorder),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Text(
                        'Edit',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(context),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _StaffPalette.forestGreen,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Text(
                        'Done',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoBox(
    String title,
    String value, {
    Color valueColor = _StaffPalette.darkText,
  }) {
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: _StaffPalette.sageBorder),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: _StaffPalette.mutedText,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: valueColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _contactBox(IconData icon, String title, String value) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _StaffPalette.sageBorder),
      ),
      child: Row(
        children: [
          Icon(icon, color: _StaffPalette.forestGreen, size: 19),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: _StaffPalette.mutedText,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                    color: _StaffPalette.darkText,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ReceptionistProfileDialog extends StatelessWidget {
  final Map<String, dynamic> profile;
  final VoidCallback onEdit;

  const _ReceptionistProfileDialog({
    required this.profile,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final rawRole =
        (profile['specialization'] ?? profile['role'] ?? '').toString().trim();
    final role = (rawRole.isEmpty || rawRole == 'Nutrition Specialist')
        ? 'Receptionist'
        : rawRole;
    final name = (profile['name'] ??
            profile['fullName'] ??
            profile['email'] ??
            'Receptionist')
        .toString();
    final email = (profile['email'] ?? 'N/A').toString();
    final phone = (profile['phone'] ?? 'N/A').toString();
    final address = (profile['address'] ?? 'N/A').toString();
    final status = (profile['status'] ?? 'Active').toString();
    final clients = (profile['clients'] ?? 0).toString();
    final since = formatStaffSinceDate(profile['joinDate']);
    final initial = name.isNotEmpty ? name[0].toUpperCase() : '?';

    return Dialog(
      backgroundColor: _StaffPalette.background,
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 500,
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              color: _StaffPalette.forestGreen,
              padding: const EdgeInsets.fromLTRB(18, 10, 8, 10),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Receptionist profile',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: _StaffPalette.sageBorder),
                      ),
                      child: Column(
                        children: [
                          CircleAvatar(
                            radius: 32,
                            backgroundColor: _StaffPalette.sageSoft,
                            child: Text(
                              initial,
                              style: const TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w700,
                                color: _StaffPalette.forestGreen,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            name,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: _StaffPalette.darkText,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            role,
                            style: const TextStyle(
                              fontSize: 13,
                              color: _StaffPalette.forestGreen,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: _statBox('Status', status)),
                          const SizedBox(width: 8),
                          Expanded(child: _statBox('Clients', clients)),
                          const SizedBox(width: 8),
                          Expanded(child: _statBox('Since', since)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    _detailBox(Icons.mail_outline, 'Email address', email),
                    const SizedBox(height: 8),
                    _detailBox(Icons.phone_outlined, 'Contact number', phone),
                    const SizedBox(height: 8),
                    _detailBox(
                      Icons.location_on_outlined,
                      'Address / location',
                      address,
                    ),
                  ],
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              decoration: const BoxDecoration(
                color: Colors.white,
                border:
                    Border(top: BorderSide(color: _StaffPalette.sageBorder)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        Navigator.pop(context);
                        onEdit();
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _StaffPalette.forestGreen,
                        side: const BorderSide(color: _StaffPalette.sageBorder),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Text(
                        'Edit',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(context),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _StaffPalette.forestGreen,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Text(
                        'Done',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statBox(String title, String value) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: _StaffPalette.sageBorder),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: _StaffPalette.mutedText,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: _StaffPalette.darkText,
            ),
          ),
        ],
      ),
    );
  }

  Widget _detailBox(IconData icon, String title, String value) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _StaffPalette.sageBorder),
      ),
      child: Row(
        children: [
          Icon(icon, color: _StaffPalette.forestGreen, size: 19),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: _StaffPalette.mutedText,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                    color: _StaffPalette.darkText,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
