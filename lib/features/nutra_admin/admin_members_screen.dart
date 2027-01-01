import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:open_file/open_file.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:fl_chart/fl_chart.dart';
import '../../core/services/api_service.dart';
import '../../core/constants/api_constants.dart';
import 'admin_navigation.dart';
import 'admin_consultation_form_screen.dart';
import 'admin_create_member_modal.dart';
import 'admin_bottom_nav.dart';
import 'admin_patients_helper.dart';
import 'patients/patient_body_comp_tab.dart';
import 'package:nutraite/core/extensions/string_extension.dart';
import 'package:nutraite/core/providers/auth_provider.dart';
import 'package:provider/provider.dart';
import '../../core/services/device_downloads.dart';
import 'progress_report_pdf.dart';

const List<Map<String, String>> _kCompTrendRows = [
  {'label': 'Weight', 'key': 'weight', 'unit': 'kg'},
  {'label': 'Height', 'key': 'height', 'unit': 'cm'},
  {'label': 'Body Fat %', 'key': 'bodyFatPercent', 'unit': '%'},
  {'label': 'Muscle Mass', 'key': 'muscleMass', 'unit': 'kg'},
  {'label': 'Visceral Fat', 'key': 'visceralFat', 'unit': 'level'},
  {'label': 'Body Water %', 'key': 'bodyWaterPercent', 'unit': '%'},
  {'label': 'Bone Mass', 'key': 'boneMass', 'unit': 'kg'},
  {'label': 'Metabolic Age', 'key': 'metabolicAge', 'unit': 'yrs'},
  {'label': 'BMR', 'key': 'bmr', 'unit': 'kcal'},
  {'label': 'Waist', 'key': 'measurements.waist', 'unit': 'cm'},
  {'label': 'Hip', 'key': 'measurements.hip', 'unit': 'cm'},
  {'label': 'Chest', 'key': 'measurements.chest', 'unit': 'cm'},
  {'label': 'Neck', 'key': 'measurements.neck', 'unit': 'cm'},
  {'label': 'Thigh', 'key': 'measurements.thigh', 'unit': 'cm'},
  {'label': 'Calf', 'key': 'measurements.calf', 'unit': 'cm'},
  {'label': 'MUAC', 'key': 'measurements.muac', 'unit': 'cm'},
];

dynamic _compTrendVal(dynamic entry, String key) {
  if (key.startsWith('measurements.')) return entry['measurements']?[key.split('.')[1]];
  return entry[key];
}

List<Map<String, dynamic>> _pickCompTrendEntries(List<dynamic> history) {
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

typedef PatientsFetchCallback = Future<List<dynamic>> Function();
typedef PatientDeleteCallback = Future<bool> Function(String memberId);
typedef PatientDetailCallback = Future<Map<String, dynamic>> Function(String memberId);
typedef PatientExcelExportCallback = Future<void> Function(
  Uint8List bytes,
  List<dynamic> exportedMembers,
);
typedef PatientAddEditCallback = void Function(
  Map<String, dynamic>? member,
  VoidCallback onSuccess,
);
typedef PatientConsultationCallback = void Function(
  String userId,
  String userName,
  Map<String, dynamic> member,
);

class AdminMembersScreen extends StatefulWidget {
  final List<dynamic>? initialMembers;
  final List<dynamic>? initialPlans;
  final List<dynamic>? initialTrainers;
  final bool autoFetch;
  final PatientsFetchCallback? onFetchMembers;
  final PatientsFetchCallback? onFetchPlans;
  final PatientsFetchCallback? onFetchTrainers;
  final PatientDeleteCallback? onDeleteMember;
  final PatientDetailCallback? onFetchMemberDetail;
  final PatientAddEditCallback? onOpenAddEditModal;
  final PatientExcelExportCallback? onExportExcelBytes;
  final PatientConsultationCallback? onOpenConsultation;

  /// When set (e.g. from Reports → Progress & Health), that member's
  /// Patient Profile opens automatically once the list has loaded.
  final String? openMemberId;

  const AdminMembersScreen({
    super.key,
    this.initialMembers,
    this.initialPlans,
    this.initialTrainers,
    this.autoFetch = true,
    this.onFetchMembers,
    this.onFetchPlans,
    this.onFetchTrainers,
    this.onDeleteMember,
    this.onFetchMemberDetail,
    this.onOpenAddEditModal,
    this.onExportExcelBytes,
    this.onOpenConsultation,
    this.openMemberId,
  });

  @override
  State<AdminMembersScreen> createState() => _AdminMembersScreenState();
}

class _AdminMembersScreenState extends State<AdminMembersScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final TextEditingController _searchController = TextEditingController();

  List<dynamic> _members = [];
  bool _isLoading = true;
  bool _isExporting = false;
  String _searchQuery = '';
  String _viewMode = 'list'; // Default to list view

  // Filters state
  String _selectedPlanKey = 'all';
  String _selectedStaffKey = 'all';
  DateTime? _fromDate;
  DateTime? _toDate;
  PatientSummaryFilter _summaryFilter = PatientSummaryFilter.all;

  // Dropdown data
  List<dynamic> _membershipPlans = [];
  List<dynamic> _trainers = [];

  @override
  void initState() {
    super.initState();
    _members = List<dynamic>.from(widget.initialMembers ?? const []);
    _membershipPlans = List<dynamic>.from(widget.initialPlans ?? const []);
    _trainers = List<dynamic>.from(widget.initialTrainers ?? const []);

    if (widget.initialMembers != null && !widget.autoFetch) {
      _isLoading = false;
      _maybeOpenRequestedProfile();
    }

    if (widget.autoFetch || widget.onFetchMembers != null) {
      _fetchMembers();
    }
    if (widget.autoFetch ||
        widget.onFetchPlans != null ||
        widget.onFetchTrainers != null) {
      _fetchDropdownData();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _fetchDropdownData() async {
    try {
      if (widget.onFetchPlans != null) {
        final plans = await widget.onFetchPlans!();
        if (mounted) {
          setState(() => _membershipPlans = List<dynamic>.from(plans));
        }
      } else if (widget.autoFetch) {
        final plansRes = await ApiService.get(ApiConstants.nutraMembershipPlans);
        if (plansRes.data['success'] == true && mounted) {
          setState(() {
            _membershipPlans = List<dynamic>.from(plansRes.data['data'] ?? []);
          });
        }
      }

      if (widget.onFetchTrainers != null) {
        final trainers = await widget.onFetchTrainers!();
        if (mounted) {
          setState(() => _trainers = List<dynamic>.from(trainers));
        }
      } else if (widget.autoFetch) {
        final trainersRes = await ApiService.get(ApiConstants.nutraTrainers);
        if (trainersRes.data != null && mounted) {
          final raw = trainersRes.data['data'] ?? trainersRes.data ?? [];
          if (raw is List) {
            setState(() => _trainers = List<dynamic>.from(raw));
          }
        }
      }
    } catch (e) {
      debugPrint("Error fetching dropdowns: $e");
    }
  }

  Future<void> _fetchMembers({bool showLoader = true}) async {
    if (showLoader && mounted) {
      setState(() => _isLoading = true);
    }
    try {
      if (widget.onFetchMembers != null) {
        final fetched = await widget.onFetchMembers!();
        if (!mounted) return;
        setState(() {
          _members = List<dynamic>.from(fetched);
          _isLoading = false;
        });
        _maybeOpenRequestedProfile();
        return;
      }
      if (!widget.autoFetch) {
        if (mounted) setState(() => _isLoading = false);
        return;
      }

      final response = await ApiService.get(ApiConstants.nutraMembers);
      if (!mounted) return;
      if (response.data['success'] == true) {
        setState(() {
          _members = List<dynamic>.from(response.data['data'] ?? []);
          _isLoading = false;
        });
        _maybeOpenRequestedProfile();
      } else {
        setState(() => _isLoading = false);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to load members: $e'.t),
            backgroundColor: AdminPatientsPalette.danger,
          ),
        );
      }
    }
  }

  bool _openedRequestedProfile = false;

  /// Opens [AdminMembersScreen.openMemberId]'s profile once (after load).
  void _maybeOpenRequestedProfile() {
    final id = (widget.openMemberId ?? '').trim();
    if (id.isEmpty || _openedRequestedProfile) return;
    _openedRequestedProfile = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Map<String, dynamic>? match;
      for (final m in _members) {
        if (m is Map &&
            AdminPatientsHelper.getMemberId(Map<String, dynamic>.from(m)) == id) {
          match = Map<String, dynamic>.from(m);
          break;
        }
      }
      if (match == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('That member could not be found.'),
            backgroundColor: AdminPatientsPalette.danger,
          ),
        );
        return;
      }
      _showViewModal(match, initialTabIndex: 0);
    });
  }

  Future<void> _handlePatientMutationSuccess() async {
    await Future.wait([
      _fetchMembers(showLoader: false),
      _fetchDropdownData(),
    ]);
  }

  Future<void> _deleteMember(String id) async {
    if (id.isEmpty) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Confirm Deletion'),
        content: Text('Are you sure you want to delete this member?'.t),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text(
              'Cancel',
              style: TextStyle(color: AdminPatientsPalette.mutedText),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AdminPatientsPalette.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      bool deleted = false;
      if (widget.onDeleteMember != null) {
        deleted = await widget.onDeleteMember!(id);
      } else {
        final res = await ApiService.delete(ApiConstants.nutraMemberDelete(id));
        deleted = res.data['success'] == true;
      }
      if (deleted) {
        await _handlePatientMutationSuccess();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Member deleted successfully'.t),
              backgroundColor: AdminPatientsPalette.forestGreen,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to delete member'.t),
            backgroundColor: AdminPatientsPalette.danger,
          ),
        );
      }
    }
  }

  String _getMemberName(Map<String, dynamic> m) =>
      AdminPatientsHelper.getMemberName(m);

  String _getTrainerName(Map<String, dynamic> m) =>
      AdminPatientsHelper.getAssignedTrainerLabel(m, _trainers);

  List<PatientPlanOption> get _planOptions =>
      AdminPatientsHelper.buildPlanOptions(_membershipPlans, _members);

  List<PatientStaffOption> get _staffOptions =>
      AdminPatientsHelper.buildStaffOptions(_trainers, _members);

  int get _activeFilterCount {
    int count = 0;
    if (_selectedPlanKey != 'all') count++;
    if (_selectedStaffKey != 'all') count++;
    if (_fromDate != null || _toDate != null) count++;
    return count;
  }

  List<dynamic> get _filteredMembers {
    return AdminPatientsHelper.filterMembers(
      members: _members,
      searchQuery: _searchQuery,
      selectedPlanKey: _selectedPlanKey,
      planOptions: _planOptions,
      selectedStaffKey: _selectedStaffKey,
      staffOptions: _staffOptions,
      fromDate: _fromDate,
      toDate: _toDate,
      summaryFilter: _summaryFilter,
      trainers: _trainers,
      plans: _membershipPlans,
    );
  }

  int get _activeCount => _members
      .where((m) => m is Map && AdminPatientsHelper.isMemberActive(Map<String, dynamic>.from(m)))
      .length;

  int get _unassignedCount => _members
      .where((m) =>
          m is Map &&
          AdminPatientsHelper.isMemberUnassigned(
            Map<String, dynamic>.from(m),
            _trainers,
          ))
      .length;

  Future<void> _exportToExcel() async {
    final matching = _filteredMembers;
    if (matching.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No matching patients to export'),
            backgroundColor: AdminPatientsPalette.amber,
          ),
        );
      }
      return;
    }

    setState(() => _isExporting = true);
    try {
      final bytes = AdminPatientsHelper.buildPatientsExcelBytes(
        matching,
        trainers: _trainers,
        plans: _membershipPlans,
      );

      if (widget.onExportExcelBytes != null) {
        await widget.onExportExcelBytes!(bytes, matching);
      } else {
        final dir = await getApplicationDocumentsDirectory();
        final fileName =
            'Nutra_Patients_${DateFormat('yyyy-MM-dd_HHmm').format(DateTime.now())}.xlsx';
        final path = '${dir.path}/$fileName';
        await File(path).writeAsBytes(bytes, flush: true);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Exported ${matching.length} patients to $fileName'),
              backgroundColor: AdminPatientsPalette.forestGreen,
              behavior: SnackBarBehavior.floating,
              action: SnackBarAction(
                label: 'Open',
                textColor: Colors.white,
                onPressed: () => OpenFile.open(path),
              ),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to export Excel: $e'),
            backgroundColor: AdminPatientsPalette.danger,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isExporting = false);
      }
    }
  }

  Future<void> _openFilterBottomSheet() async {
    final planOptions = _planOptions;
    final staffOptions = _staffOptions;

    String draftPlanKey = planOptions.any((p) => p.key == _selectedPlanKey)
        ? _selectedPlanKey
        : 'all';
    String draftStaffKey = staffOptions.any((s) => s.key == _selectedStaffKey)
        ? _selectedStaffKey
        : 'all';
    DateTime? draftFromDate = _fromDate;
    DateTime? draftToDate = _toDate;
    String? rangeError =
        AdminPatientsHelper.validateDateRange(draftFromDate, draftToDate);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            Future<void> pickDate({required bool isFrom}) async {
              final initial = isFrom
                  ? (draftFromDate ?? draftToDate ?? DateTime.now())
                  : (draftToDate ?? draftFromDate ?? DateTime.now());
              final picked = await showDatePicker(
                context: context,
                initialDate: initial,
                firstDate: DateTime(2015),
                lastDate: DateTime(2035),
                builder: (pickerCtx, child) {
                  return Theme(
                    data: Theme.of(pickerCtx).copyWith(
                      colorScheme: const ColorScheme.light(
                        primary: AdminPatientsPalette.forestGreen,
                        onPrimary: Colors.white,
                        surface: Colors.white,
                        onSurface: AdminPatientsPalette.darkText,
                      ),
                    ),
                    child: child!,
                  );
                },
              );
              if (picked == null) return;
              setModalState(() {
                if (isFrom) {
                  draftFromDate = picked;
                } else {
                  draftToDate = picked;
                }
                rangeError = AdminPatientsHelper.validateDateRange(
                  draftFromDate,
                  draftToDate,
                );
              });
            }

            final bottomInset = MediaQuery.of(context).viewInsets.bottom;
            final bottomSafe = MediaQuery.of(context).padding.bottom;

            return SafeArea(
              top: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  20,
                  10,
                  20,
                  (bottomInset > 0 ? bottomInset : bottomSafe) + 16,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          margin: const EdgeInsets.only(bottom: 14),
                          decoration: BoxDecoration(
                            color: AdminPatientsPalette.sageBorder,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Filter patients',
                              style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w700,
                                color: AdminPatientsPalette.darkText,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.pop(sheetCtx),
                            icon: const Icon(
                              Icons.close,
                              color: AdminPatientsPalette.darkText,
                            ),
                            tooltip: 'Close',
                            visualDensity: VisualDensity.compact,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Plan',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AdminPatientsPalette.darkText,
                        ),
                      ),
                      const SizedBox(height: 6),
                      ThemedPatientDropdown<String>(
                        fieldKey: const Key('filter_plan_dropdown'),
                        value: draftPlanKey,
                        hint: 'All plans',
                        options: planOptions
                            .map(
                              (opt) => PatientSelectOption<String>(
                                value: opt.key,
                                label: opt.label,
                              ),
                            )
                            .toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setModalState(() => draftPlanKey = val);
                          }
                        },
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Staff',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AdminPatientsPalette.darkText,
                        ),
                      ),
                      const SizedBox(height: 6),
                      ThemedPatientDropdown<String>(
                        fieldKey: const Key('filter_staff_dropdown'),
                        value: draftStaffKey,
                        hint: 'All staff',
                        options: staffOptions
                            .map(
                              (opt) => PatientSelectOption<String>(
                                value: opt.key,
                                label: opt.label,
                              ),
                            )
                            .toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setModalState(() => draftStaffKey = val);
                          }
                        },
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Join date',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AdminPatientsPalette.darkText,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: _buildDatePickerField(
                              fieldKey: const Key('filter_from_date_field'),
                              label: 'From',
                              value: draftFromDate,
                              hasError: rangeError != null,
                              onTap: () => pickDate(isFrom: true),
                              onClear: draftFromDate == null
                                  ? null
                                  : () {
                                      setModalState(() {
                                        draftFromDate = null;
                                        rangeError =
                                            AdminPatientsHelper.validateDateRange(
                                          draftFromDate,
                                          draftToDate,
                                        );
                                      });
                                    },
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _buildDatePickerField(
                              fieldKey: const Key('filter_to_date_field'),
                              label: 'To',
                              value: draftToDate,
                              hasError: rangeError != null,
                              onTap: () => pickDate(isFrom: false),
                              onClear: draftToDate == null
                                  ? null
                                  : () {
                                      setModalState(() {
                                        draftToDate = null;
                                        rangeError =
                                            AdminPatientsHelper.validateDateRange(
                                          draftFromDate,
                                          draftToDate,
                                        );
                                      });
                                    },
                            ),
                          ),
                        ],
                      ),
                      if (rangeError != null) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            const Icon(
                              Icons.error_outline,
                              size: 16,
                              color: AdminPatientsPalette.danger,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                rangeError!,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                  color: AdminPatientsPalette.danger,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 22),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              key: const Key('filter_reset_button'),
                              onPressed: () {
                                setModalState(() {
                                  draftPlanKey = 'all';
                                  draftStaffKey = 'all';
                                  draftFromDate = null;
                                  draftToDate = null;
                                  rangeError = null;
                                });
                              },
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AdminPatientsPalette.darkText,
                                backgroundColor: Colors.white,
                                side: const BorderSide(
                                  color: AdminPatientsPalette.sageBorder,
                                ),
                                padding:
                                    const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: const Text(
                                'Clear',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 2,
                            child: ElevatedButton(
                              key: const Key('filter_apply_button'),
                              onPressed: () {
                                final error =
                                    AdminPatientsHelper.validateDateRange(
                                  draftFromDate,
                                  draftToDate,
                                );
                                if (error != null) {
                                  setModalState(() => rangeError = error);
                                  return;
                                }
                                setState(() {
                                  _selectedPlanKey = draftPlanKey;
                                  _selectedStaffKey = draftStaffKey;
                                  _fromDate = draftFromDate;
                                  _toDate = draftToDate;
                                });
                                Navigator.pop(sheetCtx);
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AdminPatientsPalette.forestGreen,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: const Text(
                                'Apply filters',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildDatePickerField({
    required Key fieldKey,
    required String label,
    required DateTime? value,
    required bool hasError,
    required VoidCallback onTap,
    VoidCallback? onClear,
  }) {
    final text = AdminPatientsHelper.formatFilterDate(value);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AdminPatientsPalette.darkText,
          ),
        ),
        const SizedBox(height: 6),
        InkWell(
          key: fieldKey,
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: hasError
                    ? AdminPatientsPalette.danger
                    : AdminPatientsPalette.sageBorder,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.calendar_today_outlined,
                  size: 16,
                  color: value != null
                      ? AdminPatientsPalette.forestGreen
                      : AdminPatientsPalette.mutedText,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: value != null
                          ? AdminPatientsPalette.darkText
                          : AdminPatientsPalette.mutedText,
                      fontWeight:
                          value != null ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ),
                if (onClear != null)
                  GestureDetector(
                    onTap: onClear,
                    child: const Icon(
                      Icons.close,
                      size: 16,
                      color: AdminPatientsPalette.mutedText,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _openAssessFlow(Map<String, dynamic> m) {
    final userId = AdminPatientsHelper.getConsultationUserId(m);
    final userName = _getMemberName(m);
    final userEmail = AdminPatientsHelper.getMemberEmail(m);
    final userPhone = AdminPatientsHelper.getMemberPhone(m);
    if (widget.onOpenConsultation != null) {
      widget.onOpenConsultation!(userId, userName, m);
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AdminConsultationFormScreen(
          userId: userId,
          userName: userName,
          userEmail: userEmail,
          userPhone: userPhone,
        ),
      ),
    );
  }

  Future<void> _openEditFlow(Map<String, dynamic> member) async {
    if (widget.onOpenAddEditModal != null) {
      widget.onOpenAddEditModal!(member, _handlePatientMutationSuccess);
      return;
    }
    final id = AdminPatientsHelper.getMemberId(member);
    Map<String, dynamic> resolved = member;
    if (id.isNotEmpty) {
      try {
        if (widget.onFetchMemberDetail != null) {
          resolved = await widget.onFetchMemberDetail!(id);
        } else if (widget.autoFetch) {
          final res = await ApiService.get(ApiConstants.nutraMemberDetail(id));
          if (res.data['success'] == true && res.data['data'] != null) {
            resolved = Map<String, dynamic>.from(res.data['data']);
          }
        }
      } catch (e) {
        debugPrint('Edit member detail fetch fallback: $e');
      }
    }
    if (!mounted) return;
    _showAddEditModal(resolved);
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    final filtered = _filteredMembers;
    final bottomReserve = 120.0 + MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: AdminPatientsPalette.background,
      drawer: const NutraAdminDrawer(currentRoute: 'Member Management'),
      extendBody: true,
      bottomNavigationBar: const AdminBottomNav(activeIndex: 0),
      appBar: AppBar(
        backgroundColor: AdminPatientsPalette.forestGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.menu, color: Colors.white),
          onPressed: () => _scaffoldKey.currentState?.openDrawer(),
          tooltip: 'Menu',
        ),
        titleSpacing: 4,
        title: const Text(
          'Patients',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 19,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 14, top: 9, bottom: 9),
            child: ElevatedButton.icon(
              key: const Key('new_patient_button'),
              icon: const Icon(Icons.add, size: 17),
              label: const Text(
                'New patient',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: AdminPatientsPalette.forestGreen,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: () {
                if (widget.onOpenAddEditModal != null) {
                  widget.onOpenAddEditModal!(null, _handlePatientMutationSuccess);
                } else {
                  _showAddEditModal(null);
                }
              },
            ),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(
                color: AdminPatientsPalette.forestGreen,
              ),
            )
          : RefreshIndicator(
              color: AdminPatientsPalette.forestGreen,
              onRefresh: _handlePatientMutationSuccess,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildStatsSummaryCard(),
                          const SizedBox(height: 12),
                          _buildSearchBar(),
                          const SizedBox(height: 10),
                          _buildControlsRow(),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Showing ${filtered.length} of ${_members.length} patients',
                                  key: const Key('showing_patients_count'),
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    color: AdminPatientsPalette.mutedText,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                              if (_activeFilterCount > 0 ||
                                  _searchQuery.trim().isNotEmpty ||
                                  _summaryFilter != PatientSummaryFilter.all)
                                GestureDetector(
                                  onTap: () {
                                    _searchController.clear();
                                    setState(() {
                                      _searchQuery = '';
                                      _selectedPlanKey = 'all';
                                      _selectedStaffKey = 'all';
                                      _fromDate = null;
                                      _toDate = null;
                                      _summaryFilter = PatientSummaryFilter.all;
                                    });
                                  },
                                  child: const Text(
                                    'Clear all',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: AdminPatientsPalette.forestGreen,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (filtered.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(24, 32, 24, bottomReserve),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(
                              Icons.groups_outlined,
                              size: 44,
                              color: AdminPatientsPalette.mutedText,
                            ),
                            const SizedBox(height: 10),
                            const Text(
                              'No patients match your criteria',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: AdminPatientsPalette.darkText,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Try adjusting your search or filter selections.'.t,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 13,
                                color: AdminPatientsPalette.mutedText,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  else if (_viewMode == 'grid')
                    _buildGridSliver(filtered, bottomReserve)
                  else
                    _buildListSliver(filtered, bottomReserve),
                ],
              ),
            ),
    );
  }

  Widget _buildStatsSummaryCard() {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _buildStatItem(
              key: const Key('stat_total_patients'),
              filter: PatientSummaryFilter.all,
              icon: Icons.groups_outlined,
              label: 'Total patients',
              count: _members.length.toString(),
              unselectedAccent: AdminPatientsPalette.forestGreen,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _buildStatItem(
              key: const Key('stat_active_patients'),
              filter: PatientSummaryFilter.active,
              icon: Icons.monitor_heart_outlined,
              label: 'Active patients',
              count: _activeCount.toString(),
              unselectedAccent: AdminPatientsPalette.forestGreen,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _buildStatItem(
              key: const Key('stat_unassigned_patients'),
              filter: PatientSummaryFilter.unassigned,
              icon: Icons.person_off_outlined,
              label: 'Unassigned',
              count: _unassignedCount.toString(),
              unselectedAccent: AdminPatientsPalette.amber,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatItem({
    required Key key,
    required PatientSummaryFilter filter,
    required IconData icon,
    required String label,
    required String count,
    required Color unselectedAccent,
  }) {
    final bool isSelected = _summaryFilter == filter;
    final Color cardBg =
        isSelected ? AdminPatientsPalette.forestGreen : AdminPatientsPalette.surface;
    final Color borderColor =
        isSelected ? AdminPatientsPalette.forestGreen : AdminPatientsPalette.sageBorder;
    final Color labelColor =
        isSelected ? Colors.white : AdminPatientsPalette.darkText;
    final Color countColor = isSelected ? Colors.white : unselectedAccent;
    final Color iconColor = isSelected ? Colors.white : unselectedAccent;

    return Semantics(
      button: true,
      selected: isSelected,
      label: '$label, $count',
      child: Material(
        key: key,
        color: cardBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: borderColor),
        ),
        child: InkWell(
          onTap: () {
            setState(() {
              _summaryFilter = filter;
            });
          },
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: iconColor, size: 20),
                const SizedBox(height: 5),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                    color: labelColor,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  count,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: countColor,
                    height: 1.1,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSearchBar() {
    return Container(
      decoration: BoxDecoration(
        color: AdminPatientsPalette.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AdminPatientsPalette.sageBorder),
      ),
      child: Row(
        children: [
          const Padding(
            padding: EdgeInsets.only(left: 12, right: 8),
            child: Icon(
              Icons.search,
              color: AdminPatientsPalette.mutedText,
              size: 20,
            ),
          ),
          Expanded(
            child: TextField(
              key: const Key('patients_search_field'),
              controller: _searchController,
              style: const TextStyle(
                fontSize: 14,
                color: AdminPatientsPalette.darkText,
              ),
              decoration: const InputDecoration(
                hintText: 'Search by name, phone, or email',
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.symmetric(vertical: 12),
                hintStyle: TextStyle(
                  fontSize: 14,
                  color: AdminPatientsPalette.mutedText,
                ),
              ),
              onChanged: (val) => setState(() => _searchQuery = val),
            ),
          ),
          if (_searchQuery.isNotEmpty)
            IconButton(
              icon: const Icon(
                Icons.close,
                size: 18,
                color: AdminPatientsPalette.mutedText,
              ),
              onPressed: () {
                _searchController.clear();
                setState(() => _searchQuery = '');
              },
              visualDensity: VisualDensity.compact,
              tooltip: 'Clear search',
            ),
        ],
      ),
    );
  }

  Widget _buildControlsRow() {
    final activeFilters = _activeFilterCount;
    return Row(
      children: [
        Flexible(
          child: InkWell(
            key: const Key('filters_button'),
            onTap: _openFilterBottomSheet,
            borderRadius: BorderRadius.circular(10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: activeFilters > 0
                    ? AdminPatientsPalette.sageSoft
                    : AdminPatientsPalette.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: activeFilters > 0
                      ? AdminPatientsPalette.forestGreen
                      : AdminPatientsPalette.sageBorder,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.tune,
                    size: 17,
                    color: AdminPatientsPalette.darkText,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      activeFilters > 0 ? 'Filters ($activeFilters)' : 'Filters',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AdminPatientsPalette.darkText,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: InkWell(
            key: const Key('excel_export_button'),
            onTap: _isExporting ? null : _exportToExcel,
            borderRadius: BorderRadius.circular(10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: AdminPatientsPalette.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AdminPatientsPalette.sageBorder),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_isExporting)
                    const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AdminPatientsPalette.forestGreen,
                      ),
                    )
                  else
                    const Icon(
                      Icons.download_outlined,
                      size: 17,
                      color: AdminPatientsPalette.darkText,
                    ),
                  const SizedBox(width: 6),
                  const Flexible(
                    child: Text(
                      'Excel',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AdminPatientsPalette.darkText,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: AdminPatientsPalette.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AdminPatientsPalette.sageBorder),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildViewToggle('grid', Icons.grid_view_outlined),
              _buildViewToggle('list', Icons.view_list_rounded),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildViewToggle(String mode, IconData icon) {
    final isSelected = _viewMode == mode;
    return InkWell(
      key: Key('view_toggle_$mode'),
      onTap: () => setState(() => _viewMode = mode),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? AdminPatientsPalette.sagePill
              : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(
          icon,
          size: 18,
          color: isSelected
              ? AdminPatientsPalette.forestGreen
              : AdminPatientsPalette.mutedText,
        ),
      ),
    );
  }

  Widget _buildPatientAvatar(Map<String, dynamic> m, {double size = 44}) {
    final name = _getMemberName(m);
    final initials = AdminPatientsHelper.getMemberInitials(name);
    final photoUrl = AdminPatientsHelper.resolveMemberPhotoUrl(m);

    Widget initialsFallback() => Center(
          child: Text(
            initials,
            style: TextStyle(
              color: AdminPatientsPalette.forestGreen,
              fontWeight: FontWeight.w700,
              fontSize: size * 0.38,
            ),
          ),
        );

    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        color: AdminPatientsPalette.sagePill,
        shape: BoxShape.circle,
      ),
      clipBehavior: Clip.antiAlias,
      child: photoUrl != null
          ? Image.network(
              photoUrl,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => initialsFallback(),
            )
          : initialsFallback(),
    );
  }

  Widget _buildStatusPill(Map<String, dynamic> m) {
    final status = AdminPatientsHelper.getMemberStatus(m);
    final isActive = AdminPatientsHelper.isMemberActive(m);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: isActive
            ? AdminPatientsPalette.sagePill
            : AdminPatientsPalette.inactivePillBg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: isActive
              ? AdminPatientsPalette.forestGreen
              : AdminPatientsPalette.inactivePillText,
        ),
      ),
    );
  }

  Widget _buildOverflowMenu(Map<String, dynamic> m) {
    final id = AdminPatientsHelper.getMemberId(m);
    return PopupMenuButton<String>(
      key: Key('patient_menu_$id'),
      padding: EdgeInsets.zero,
      iconSize: 20,
      icon: const Icon(
        Icons.more_vert,
        color: AdminPatientsPalette.darkText,
      ),
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      onSelected: (choice) {
        if (choice == 'edit') {
          _openEditFlow(m);
        } else if (choice == 'delete') {
          _deleteMember(id);
        }
      },
      itemBuilder: (ctx) => const [
        PopupMenuItem<String>(
          value: 'edit',
          child: Row(
            children: [
              Icon(
                Icons.edit_outlined,
                size: 18,
                color: AdminPatientsPalette.forestGreen,
              ),
              SizedBox(width: 8),
              Text('Edit'),
            ],
          ),
        ),
        PopupMenuItem<String>(
          value: 'delete',
          child: Row(
            children: [
              Icon(
                Icons.delete_outline,
                size: 18,
                color: AdminPatientsPalette.danger,
              ),
              SizedBox(width: 8),
              Text(
                'Delete',
                style: TextStyle(color: AdminPatientsPalette.danger),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCardBottomAction({
    Key? actionKey,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool compact = false,
  }) {
    return InkWell(
      key: actionKey,
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(
          vertical: compact ? 8 : 10,
          horizontal: compact ? 2 : 6,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: compact ? 16 : 19,
              color: AdminPatientsPalette.forestGreen,
            ),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: compact ? 11 : 12.5,
                fontWeight: FontWeight.w600,
                color: AdminPatientsPalette.darkText,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildListSliver(List<dynamic> list, double bottomReserve) {
    return SliverPadding(
      padding: EdgeInsets.fromLTRB(14, 2, 14, bottomReserve),
      sliver: SliverList.builder(
        itemCount: list.length,
        itemBuilder: (context, index) {
          final m = Map<String, dynamic>.from(list[index] as Map);
          return _buildListPatientCard(m);
        },
      ),
    );
  }

  Widget _buildListPatientCard(Map<String, dynamic> m) {
    final id = AdminPatientsHelper.getMemberId(m);
    final name = _getMemberName(m);
    final email = AdminPatientsHelper.getMemberEmail(m);
    final phone = AdminPatientsHelper.getMemberPhone(m);
    final secondaryText = email.isNotEmpty
        ? email
        : (phone.isNotEmpty ? phone : 'No contact info');
    final trainer = _getTrainerName(m);
    final joined = AdminPatientsHelper.formatJoinDate(
      AdminPatientsHelper.getMemberJoinDate(m),
    );

    return Container(
      key: Key('patient_list_card_$id'),
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AdminPatientsPalette.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AdminPatientsPalette.sageBorder),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 4, 12),
            child: Row(
              children: [
                _buildPatientAvatar(m, size: 42),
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
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AdminPatientsPalette.darkText,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        secondaryText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          color: AdminPatientsPalette.mutedText,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _buildStatusPill(m),
                _buildOverflowMenu(m),
              ],
            ),
          ),
          const Divider(
            height: 1,
            thickness: 1,
            color: AdminPatientsPalette.sageBorder,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: IntrinsicHeight(
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Trainer:',
                          style: TextStyle(
                            fontSize: 12,
                            color: AdminPatientsPalette.mutedText,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          trainer,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: AdminPatientsPalette.darkText,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const VerticalDivider(
                    width: 24,
                    thickness: 1,
                    color: AdminPatientsPalette.sageBorder,
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Joined:',
                          style: TextStyle(
                            fontSize: 12,
                            color: AdminPatientsPalette.mutedText,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          joined,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: AdminPatientsPalette.darkText,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Divider(
            height: 1,
            thickness: 1,
            color: AdminPatientsPalette.sageBorder,
          ),
          IntrinsicHeight(
            child: Row(
              children: [
                Expanded(
                  child: _buildCardBottomAction(
                    actionKey: Key('action_profile_$id'),
                    icon: Icons.person_outline,
                    label: 'Profile',
                    onTap: () => _showViewModal(m, initialTabIndex: 0),
                  ),
                ),
                const VerticalDivider(
                  width: 1,
                  thickness: 1,
                  color: AdminPatientsPalette.sageBorder,
                ),
                Expanded(
                  child: _buildCardBottomAction(
                    actionKey: Key('action_assess_$id'),
                    icon: Icons.assignment_turned_in_outlined,
                    label: 'Assess',
                    onTap: () => _openAssessFlow(m),
                  ),
                ),
                const VerticalDivider(
                  width: 1,
                  thickness: 1,
                  color: AdminPatientsPalette.sageBorder,
                ),
                Expanded(
                  child: _buildCardBottomAction(
                    actionKey: Key('action_report_$id'),
                    icon: Icons.bar_chart_rounded,
                    label: 'Report',
                    onTap: () => _showViewModal(m, initialTabIndex: 2),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGridSliver(List<dynamic> list, double bottomReserve) {
    final rowCount = (list.length / 2).ceil();
    return SliverPadding(
      padding: EdgeInsets.fromLTRB(14, 2, 14, bottomReserve),
      sliver: SliverList.builder(
        itemCount: rowCount,
        itemBuilder: (context, rowIndex) {
          final firstIdx = rowIndex * 2;
          final secondIdx = firstIdx + 1;
          final firstMember = Map<String, dynamic>.from(list[firstIdx] as Map);
          final secondMember = secondIdx < list.length
              ? Map<String, dynamic>.from(list[secondIdx] as Map)
              : null;

          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: _buildGridPatientCard(firstMember)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: secondMember != null
                        ? _buildGridPatientCard(secondMember)
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildGridPatientCard(Map<String, dynamic> m) {
    final id = AdminPatientsHelper.getMemberId(m);
    final name = _getMemberName(m);
    final email = AdminPatientsHelper.getMemberEmail(m);
    final phone = AdminPatientsHelper.getMemberPhone(m);
    final secondaryText = email.isNotEmpty ? email : phone;
    final trainer = _getTrainerName(m);
    final joined = AdminPatientsHelper.formatJoinDate(
      AdminPatientsHelper.getMemberJoinDate(m),
    );

    return Container(
      key: Key('patient_grid_card_$id'),
      decoration: BoxDecoration(
        color: AdminPatientsPalette.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AdminPatientsPalette.sageBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 4, 8),
            child: Row(
              children: [
                _buildPatientAvatar(m, size: 34),
                const Spacer(),
                Flexible(child: _buildStatusPill(m)),
                _buildOverflowMenu(m),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AdminPatientsPalette.darkText,
                  ),
                ),
                if (secondaryText.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    secondaryText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AdminPatientsPalette.mutedText,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Text(
                  'Trainer: $trainer',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AdminPatientsPalette.darkText,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Joined: $joined',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AdminPatientsPalette.mutedText,
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
          const SizedBox(height: 8),
          const Divider(
            height: 1,
            thickness: 1,
            color: AdminPatientsPalette.sageBorder,
          ),
          IntrinsicHeight(
            child: Row(
              children: [
                Expanded(
                  child: _buildCardBottomAction(
                    actionKey: Key('action_profile_$id'),
                    icon: Icons.person_outline,
                    label: 'Profile',
                    compact: true,
                    onTap: () => _showViewModal(m, initialTabIndex: 0),
                  ),
                ),
                const VerticalDivider(
                  width: 1,
                  thickness: 1,
                  color: AdminPatientsPalette.sageBorder,
                ),
                Expanded(
                  child: _buildCardBottomAction(
                    actionKey: Key('action_assess_$id'),
                    icon: Icons.assignment_turned_in_outlined,
                    label: 'Assess',
                    compact: true,
                    onTap: () => _openAssessFlow(m),
                  ),
                ),
                const VerticalDivider(
                  width: 1,
                  thickness: 1,
                  color: AdminPatientsPalette.sageBorder,
                ),
                Expanded(
                  child: _buildCardBottomAction(
                    actionKey: Key('action_report_$id'),
                    icon: Icons.bar_chart_rounded,
                    label: 'Report',
                    compact: true,
                    onTap: () => _showViewModal(m, initialTabIndex: 2),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showViewModal(
    Map<String, dynamic> member, {
    int initialTabIndex = 0,
  }) async {
    final id = AdminPatientsHelper.getMemberId(member);

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(
        child: CircularProgressIndicator(color: AdminPatientsPalette.forestGreen),
      ),
    );

    Map<String, dynamic> detail = member;
    List<dynamic> compHistory = [];
    Map<String, bool> bloodTestMap = {};
    String bloodTestNotes = '';
    List<dynamic> uploadedReports = [];

    if (id.isNotEmpty) {
      try {
        if (widget.onFetchMemberDetail != null) {
          detail = await widget.onFetchMemberDetail!(id);
        } else if (widget.autoFetch) {
          final res = await ApiService.get(ApiConstants.nutraMemberDetail(id));
          if (res.data['success'] == true && res.data['data'] != null) {
            detail = Map<String, dynamic>.from(res.data['data']);
          }
        }
      } catch (e) {
        debugPrint('Error fetching member detail: $e');
      }

      if (widget.autoFetch) {
        try {
          final compRes =
              await ApiService.get(ApiConstants.nutraAdminMemberBodyComposition(id));
          if (compRes.data['success'] == true && compRes.data['data'] is List) {
            compHistory = List<dynamic>.from(compRes.data['data']);
          }
        } catch (e) {
          debugPrint('Error fetching body composition: $e');
        }
      }
    }
    // ── Parse blood tests from member detail (primary source, matches web) ──
    try {
      final btData = detail['bloodTests'];
      if (btData is Map) {
        bloodTestNotes = (btData['notes'] ?? '').toString();
        final assignedList = btData['assignedTests'];
        if (assignedList is List) {
          for (final t in assignedList) {
            final key = (t is Map) ? (t['key']?.toString() ?? '') : t.toString();
            if (key.isNotEmpty) bloodTestMap[key] = true;
          }
        }
      }
      final reportsFromDetail = detail['bloodTestReports'];
      if (reportsFromDetail is List && reportsFromDetail.isNotEmpty) {
        uploadedReports = List<dynamic>.from(reportsFromDetail);
      }
      debugPrint('[AdminBT] from detail: assigned=${bloodTestMap.keys.toList()} reports=${uploadedReports.length}');
    } catch (e) {
      debugPrint('[AdminBT] detail parse error: $e');
    }

    // ── Fallback: dedicated blood-tests endpoint if detail had no data ──────
    if (widget.autoFetch && id.isNotEmpty && bloodTestMap.isEmpty && uploadedReports.isEmpty) {
      try {
        final btRes = await ApiService.get(ApiConstants.nutraAdminMemberBloodTests(id));
        final payload = btRes.data;
        debugPrint('[AdminBT] fallback raw: $payload');
        if (payload != null) {
          final dataField = payload['data'];
          final Map inner = (dataField is Map) ? dataField : <String, dynamic>{};
          final Map root  = (payload is Map) ? payload : <String, dynamic>{};

          List<dynamic> findList(List<String> keys) {
            for (final k in keys) {
              final v = inner[k] ?? root[k];
              if (v is List) return v;
            }
            return [];
          }

          final assignedRaw = findList(['assignedTests', 'tests', 'assigned']);
          for (final t in assignedRaw) {
            final key = (t is Map) ? (t['key']?.toString() ?? '') : t.toString();
            if (key.isNotEmpty) bloodTestMap[key] = true;
          }
          if (bloodTestNotes.isEmpty && inner['notes'] != null) {
            bloodTestNotes = inner['notes'].toString();
          }
          final reportsRaw = findList(['bloodTestReports', 'uploadedReports', 'reports']);
          if (reportsRaw.isNotEmpty) uploadedReports = List<dynamic>.from(reportsRaw);
          debugPrint('[AdminBT] fallback: assigned=${bloodTestMap.keys.toList()} reports=${uploadedReports.length}');
        }
      } catch (e, st) {
        debugPrint('[AdminBT] fallback error: $e\n$st');
      }
    }

    if (mounted) Navigator.pop(context);
    if (!mounted) return;

    final member_ = detail;
    final paymentHistory = (member_['paymentHistory'] is List) ? List.from(member_['paymentHistory']) : [];

    final memberEmail = AdminPatientsHelper.getMemberEmail(member_);
    final memberPhone = AdminPatientsHelper.getMemberPhone(member_);
    final rawMemberId = AdminPatientsHelper.getMemberId(member_);
    final displayId = rawMemberId.isEmpty
        ? 'N/A'
        : (rawMemberId.length > 8
            ? rawMemberId.substring(rawMemberId.length - 8).toUpperCase()
            : rawMemberId.toUpperCase());
    final isActive = AdminPatientsHelper.isMemberActive(member_);
    final memberStatus = AdminPatientsHelper.getMemberStatus(member_);
    final secondaryTrainerRaw = member_['assignedTrainer2'] ??
        member_['assignTrainer2'] ??
        member_['trainer2Name'];
    final secondaryTrainerLabel = AdminPatientsHelper.isValidAssignedValue(
            secondaryTrainerRaw)
        ? secondaryTrainerRaw.toString().trim()
        : 'Unassigned';

    Widget buildProfileCard({
      required String title,
      required IconData icon,
      required List<Widget> children,
    }) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AdminPatientsPalette.sageBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 17, color: AdminPatientsPalette.forestGreen),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AdminPatientsPalette.forestGreen,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Divider(
              height: 1,
              thickness: 1,
              color: AdminPatientsPalette.sageBorder,
            ),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      );
    }

    showDialog(
      context: context,
      builder: (ctx) => DefaultTabController(
        length: 4,
        initialIndex: initialTabIndex.clamp(0, 3),
        child: Dialog(
          backgroundColor: AdminPatientsPalette.background,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          insetPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 16),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 780,
              maxHeight: MediaQuery.sizeOf(context).height * 0.90,
            ),
            child: Column(
              children: [
                // Top Forest Green Title Bar
                Container(
                  color: AdminPatientsPalette.forestGreen,
                  padding: const EdgeInsets.fromLTRB(18, 10, 6, 10),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Patient Profile',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, color: Colors.white),
                        tooltip: 'Close',
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                ),
                // Patient Identity Header
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(
                      bottom: BorderSide(color: AdminPatientsPalette.sageBorder),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildPatientAvatar(member_, size: 54),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                Text(
                                  _getMemberName(member_),
                                  style: const TextStyle(
                                    fontSize: 19,
                                    fontWeight: FontWeight.w800,
                                    color: AdminPatientsPalette.darkText,
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isActive
                                        ? AdminPatientsPalette.sagePill
                                        : AdminPatientsPalette.inactivePillBg,
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Text(
                                    memberStatus,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: isActive
                                          ? AdminPatientsPalette.forestGreen
                                          : AdminPatientsPalette.inactivePillText,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 14,
                              runSpacing: 4,
                              children: [
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.badge_outlined,
                                      size: 15,
                                      color: AdminPatientsPalette.forestGreen,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      'ID: $displayId',
                                      style: const TextStyle(
                                        color: AdminPatientsPalette.darkText,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                                if (memberEmail.isNotEmpty)
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.email_outlined,
                                        size: 15,
                                        color: AdminPatientsPalette.forestGreen,
                                      ),
                                      const SizedBox(width: 5),
                                      Flexible(
                                        child: Text(
                                          memberEmail,
                                          style: const TextStyle(
                                            color: AdminPatientsPalette.mutedText,
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w500,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                if (memberPhone.isNotEmpty)
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.phone_outlined,
                                        size: 15,
                                        color: AdminPatientsPalette.forestGreen,
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        memberPhone,
                                        style: const TextStyle(
                                          color: AdminPatientsPalette.mutedText,
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                // Tabs
                Container(
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(
                      bottom: BorderSide(color: AdminPatientsPalette.sageBorder),
                    ),
                  ),
                  child: TabBar(
                    isScrollable: true,
                    tabAlignment: TabAlignment.start,
                    labelColor: AdminPatientsPalette.forestGreen,
                    unselectedLabelColor: AdminPatientsPalette.mutedText,
                    indicatorColor: AdminPatientsPalette.forestGreen,
                    indicatorWeight: 2.5,
                    labelStyle: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                    unselectedLabelStyle: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                    tabs: [
                      const Tab(text: 'Profile'),
                      Tab(
                        text:
                            'Body Composition${compHistory.isNotEmpty ? " (${compHistory.length})" : ""}',
                      ),
                      const Tab(text: 'Progress Report'),
                      const Tab(text: 'Blood Tests'),
                    ],
                  ),
                ),
                // Tab content
                Expanded(
                  child: Container(
                    color: AdminPatientsPalette.background,
                    child: TabBarView(
                      children: [
                        // 1. Profile tab
                        SingleChildScrollView(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              buildProfileCard(
                                title: 'Plan details',
                                icon: Icons.credit_card_outlined,
                                children: [
                                  _buildDetailRow(
                                    'Plan name',
                                    AdminPatientsHelper.getMemberPlanLabel(
                                      member_,
                                      _membershipPlans,
                                    ) == 'No Plan'
                                        ? (member_['membershipPlan']
                                                ?.toString() ??
                                            'Basic Plan')
                                        : AdminPatientsHelper
                                            .getMemberPlanLabel(
                                            member_,
                                            _membershipPlans,
                                          ),
                                    valueColor:
                                        AdminPatientsPalette.forestGreen,
                                    isBoldValue: true,
                                  ),
                                  _buildDetailRow(
                                    'Plan price',
                                    '₹${(member_['originalAmount'] ?? member_['planAmount'] ?? 0)}',
                                    isBoldValue: true,
                                  ),
                                  _buildDetailRow(
                                    'Discount',
                                    member_['discountValue'] != null &&
                                            (num.tryParse(member_['discountValue']
                                                        .toString()) ??
                                                    0) >
                                                0
                                        ? (member_['discountType'] ==
                                                'Percentage'
                                            ? '${member_['discountValue']}%'
                                            : '₹${member_['discountValue']}')
                                        : 'No Offset',
                                    valueColor:
                                        AdminPatientsPalette.forestGreen,
                                    isBoldValue: true,
                                  ),
                                  _buildDetailRow(
                                    'Net payable',
                                    '₹${(member_['planAmount'] ?? 0)}',
                                    isBoldValue: true,
                                    isUnderline: true,
                                  ),
                                  _buildDetailRow(
                                    'Membership dates',
                                    '${member_['startDate'] != null ? DateFormat('dd MMM yyyy').format(DateTime.parse(member_['startDate'])) : 'N/A'} → ${member_['endDate'] != null ? DateFormat('dd MMM yyyy').format(DateTime.parse(member_['endDate'])) : 'Active'}',
                                    isBoldValue: true,
                                  ),
                                  _buildDetailRow(
                                    'Renewal date',
                                    member_['nextPaymentDate'] != null
                                        ? DateFormat('dd MMM yyyy').format(
                                            DateTime.parse(
                                                member_['nextPaymentDate']),
                                          )
                                        : 'No Event Logged',
                                    valueColor: AdminPatientsPalette.darkText,
                                    isBoldValue: true,
                                  ),
                                  const SizedBox(height: 8),
                                  Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: AdminPatientsPalette.sageSoft,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: AdminPatientsPalette.sageBorder,
                                      ),
                                    ),
                                    child: Column(
                                      children: [
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            const Flexible(
                                              child: Text(
                                                'PAYMENT SUMMARY',
                                                style: TextStyle(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: AdminPatientsPalette
                                                      .forestGreen,
                                                  letterSpacing: 0.8,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text(
                                                  '₹${(member_['paidAmount'] ?? 0)}',
                                                  style: const TextStyle(
                                                    fontSize: 14,
                                                    fontWeight: FontWeight.w800,
                                                    color: AdminPatientsPalette
                                                        .forestGreen,
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 7,
                                                    vertical: 2,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: Colors.white,
                                                    borderRadius:
                                                        BorderRadius.circular(6),
                                                    border: Border.all(
                                                      color: AdminPatientsPalette
                                                          .sageBorder,
                                                    ),
                                                  ),
                                                  child: Text(
                                                    (member_['paymentMode'] ??
                                                            'Cash')
                                                        .toString()
                                                        .toUpperCase(),
                                                    style: const TextStyle(
                                                      fontSize: 9.5,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: AdminPatientsPalette
                                                          .forestGreen,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            const Text(
                                              'Balance amount',
                                              style: TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w600,
                                                color:
                                                    AdminPatientsPalette.darkText,
                                              ),
                                            ),
                                            Text(
                                              '₹${(member_['dueAmount'] ?? 0)}',
                                              style: TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w800,
                                                color: (num.tryParse(
                                                                (member_['dueAmount'] ??
                                                                        0)
                                                                    .toString()) ??
                                                            0) >
                                                        0
                                                    ? AdminPatientsPalette.danger
                                                    : AdminPatientsPalette
                                                        .forestGreen,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              buildProfileCard(
                                title: 'Health focus',
                                icon: Icons.favorite_border_rounded,
                                children: [
                                  _buildDetailRow(
                                    'Health goal',
                                    (member_['fitnessGoal'] ?? 'General Fitness')
                                        .toString(),
                                    valueColor:
                                        AdminPatientsPalette.forestGreen,
                                    isBoldValue: true,
                                  ),
                                  _buildDetailRow(
                                    'Body Mass Index (BMI)',
                                    member_['bmi']?.toString() ?? 'N/A',
                                    valueColor: AdminPatientsPalette.darkText,
                                    isBoldValue: true,
                                  ),
                                  _buildDetailRow(
                                    'Basal Metabolic Rate (BMR)',
                                    '${member_['bmr']?.toString() ?? 'N/A'} cal',
                                    valueColor: AdminPatientsPalette.darkText,
                                    isBoldValue: true,
                                  ),
                                  _buildDetailRow(
                                    'Primary trainer',
                                    _getTrainerName(member_),
                                    isBoldValue: true,
                                  ),
                                  _buildDetailRow(
                                    'Secondary trainer',
                                    secondaryTrainerLabel,
                                    isBoldValue: true,
                                  ),
                                  const SizedBox(height: 6),
                                  const Text(
                                    'Health conditions',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: AdminPatientsPalette.mutedText,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: AdminPatientsPalette.background,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: AdminPatientsPalette.sageBorder,
                                      ),
                                    ),
                                    child: Text(
                                      (member_['medicalConditions'] == null ||
                                              member_['medicalConditions']
                                                  .toString()
                                                  .trim()
                                                  .isEmpty)
                                          ? 'No existing medical conditions provided for this profile.'
                                          : member_['medicalConditions']
                                              .toString(),
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: AdminPatientsPalette.darkText,
                                        height: 1.45,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              buildProfileCard(
                                title: 'Personal details',
                                icon: Icons.person_outline_rounded,
                                children: [
                                  _buildDetailRow(
                                    'Date of birth',
                                    member_['dateOfBirth'] != null
                                        ? DateFormat('dd MMM yyyy').format(
                                            DateTime.parse(
                                                member_['dateOfBirth']),
                                          )
                                        : 'N/A',
                                    isBoldValue: true,
                                  ),
                                  _buildDetailRow(
                                    'Gender',
                                    member_['gender']?.toString() ??
                                        'Not Specified',
                                    isBoldValue: true,
                                  ),
                                  const SizedBox(height: 6),
                                  const Text(
                                    'Address',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: AdminPatientsPalette.mutedText,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: AdminPatientsPalette.background,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: AdminPatientsPalette.sageBorder,
                                      ),
                                    ),
                                    child: Text(
                                      member_['address'] != null &&
                                              member_['address']
                                                  .toString()
                                                  .trim()
                                                  .isNotEmpty
                                          ? '${member_['address']}, ${member_['city'] ?? ''}, ${member_['state'] ?? ''} — ${member_['zipCode'] ?? ''}'
                                          : 'Address details not uploaded.',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: AdminPatientsPalette.darkText,
                                        height: 1.45,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              buildProfileCard(
                                title: 'Emergency contact',
                                icon: Icons.contact_phone_outlined,
                                children: [
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: AdminPatientsPalette.background,
                                      border: Border.all(
                                        color: AdminPatientsPalette.sageBorder,
                                      ),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          member_['emergencyContactPerson']
                                                  ?.toString() ??
                                              'N/A',
                                          style: const TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w700,
                                            color:
                                                AdminPatientsPalette.darkText,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          member_['emergencyContactNumber']
                                                  ?.toString() ??
                                              'N/A',
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w700,
                                            color: AdminPatientsPalette
                                                .forestGreen,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              if (paymentHistory.isNotEmpty) ...[
                                const SizedBox(height: 12),
                                buildProfileCard(
                                  title: 'Payment & renewal history',
                                  icon: Icons.receipt_long_outlined,
                                  children: [
                                    SingleChildScrollView(
                                      scrollDirection: Axis.horizontal,
                                      child: DataTable(
                                        headingRowColor:
                                            const WidgetStatePropertyAll(
                                          AdminPatientsPalette.sageSoft,
                                        ),
                                        columns: const [
                                          DataColumn(
                                            label: Text(
                                              'Date',
                                              style: TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 12,
                                                color: AdminPatientsPalette
                                                    .forestGreen,
                                              ),
                                            ),
                                          ),
                                          DataColumn(
                                            label: Text(
                                              'Plan',
                                              style: TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 12,
                                                color: AdminPatientsPalette
                                                    .forestGreen,
                                              ),
                                            ),
                                          ),
                                          DataColumn(
                                            label: Text(
                                              'Amount',
                                              style: TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 12,
                                                color: AdminPatientsPalette
                                                    .forestGreen,
                                              ),
                                            ),
                                          ),
                                          DataColumn(
                                            label: Text(
                                              'Paid',
                                              style: TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 12,
                                                color: AdminPatientsPalette
                                                    .forestGreen,
                                              ),
                                            ),
                                          ),
                                          DataColumn(
                                            label: Text(
                                              'Mode',
                                              style: TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 12,
                                                color: AdminPatientsPalette
                                                    .forestGreen,
                                              ),
                                            ),
                                          ),
                                          DataColumn(
                                            label: Text(
                                              'Receipt',
                                              style: TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 12,
                                                color: AdminPatientsPalette
                                                    .forestGreen,
                                              ),
                                            ),
                                          ),
                                        ],
                                        rows: paymentHistory.map<DataRow>((h) {
                                          final hid =
                                              (h['_id'] ?? h['id'])?.toString() ??
                                                  '';
                                          return DataRow(
                                            cells: [
                                              DataCell(
                                                Text(
                                                  h['date'] != null
                                                      ? DateFormat('dd MMM yyyy')
                                                          .format(DateTime.parse(
                                                              h['date']))
                                                      : (h['createdAt'] != null
                                                          ? DateFormat(
                                                                  'dd MMM yyyy')
                                                              .format(DateTime.parse(
                                                                  h['createdAt']))
                                                          : 'N/A'),
                                                  style: const TextStyle(
                                                    fontSize: 12,
                                                  ),
                                                ),
                                              ),
                                              DataCell(
                                                Text(
                                                  h['membershipPlan']
                                                          ?.toString() ??
                                                      h['planName']
                                                          ?.toString() ??
                                                      'N/A',
                                                  style: const TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ),
                                              DataCell(
                                                Text(
                                                  '₹${h['planAmount'] ?? h['amount'] ?? 0}',
                                                  style: const TextStyle(
                                                    fontSize: 12,
                                                  ),
                                                ),
                                              ),
                                              DataCell(
                                                Text(
                                                  '₹${h['paidAmount'] ?? 0}',
                                                  style: const TextStyle(
                                                    fontSize: 12,
                                                    color: AdminPatientsPalette
                                                        .forestGreen,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ),
                                              DataCell(
                                                Text(
                                                  (h['paymentMode'] ?? 'Cash')
                                                      .toString(),
                                                  style: const TextStyle(
                                                    fontSize: 12,
                                                  ),
                                                ),
                                              ),
                                              DataCell(
                                                hid.isEmpty
                                                    ? const Text(
                                                        '—',
                                                        style: TextStyle(
                                                          color:
                                                              AdminPatientsPalette
                                                                  .mutedText,
                                                        ),
                                                      )
                                                    : TextButton(
                                                        onPressed: () =>
                                                            launchUrl(
                                                          Uri.parse(
                                                            'https://acczite.in${ApiConstants.nutraReceiptByPaymentHistory(hid)}',
                                                          ),
                                                          mode: LaunchMode
                                                              .externalApplication,
                                                        ),
                                                        child: const Text(
                                                          'View Receipt',
                                                          style: TextStyle(
                                                            fontSize: 12,
                                                            color:
                                                                AdminPatientsPalette
                                                                    .forestGreen,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                          ),
                                                        ),
                                                      ),
                                              ),
                                            ],
                                          );
                                        }).toList(),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                        // 2. Body Composition tab — Numeric Logs / PDF Reports
                        PatientBodyCompTab(
                          member: member_,
                          history: compHistory,
                          reports: member_['bodyCompositionReports'] is List
                              ? List<dynamic>.from(member_['bodyCompositionReports'])
                              : const [],
                          trendBuilder: _compTrendTable,
                        ),
                        // 3. Progress Report tab
                        _buildProgressReportTab(id, member_, compHistory),
                        // 4. Blood Tests tab
                        _buildBloodTestsTab(
                          id,
                          bloodTestMap,
                          uploadedReports,
                          initialNotes: bloodTestNotes,
                        ),
                      ],
                    ),
                  ),
                ),
                // Clean Action Footer
                Container(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(
                      top: BorderSide(color: AdminPatientsPalette.sageBorder),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AdminPatientsPalette.forestGreen,
                            backgroundColor: Colors.white,
                            side: const BorderSide(
                              color: AdminPatientsPalette.sageBorder,
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: () {
                            Navigator.pop(ctx);
                            _openEditFlow(member_);
                          },
                          child: const Text(
                            'Edit Profile',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AdminPatientsPalette.forestGreen,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text(
                            'Done',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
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
      ),
    );
  }

  static const List<Map<String, dynamic>> _kBloodTestCatalog = [
    {
      'id': 'routine',
      'label': 'Routine Tests',
      'tests': [
        {'key': 'blood_group', 'name': 'Blood Group'},
        {'key': 'cbc', 'name': 'CBC'},
        {'key': 'esr', 'name': 'ESR'},
        {'key': 'urine_r', 'name': 'Urine R'},
        {'key': 'electrolytes', 'name': 'Electrolytes'},
        {'key': 'glucose_r_pp', 'name': 'Glucose R/PP'},
        {'key': 'hba1c', 'name': 'HbA1C'},
        {'key': 'creatinine', 'name': 'Creatinine'},
        {'key': 'uric_acid', 'name': 'Uric Acid'},
        {'key': 'bilirubin', 'name': 'Bilirubin'},
        {'key': 'sgot_ast', 'name': 'SGOT/AST'},
        {'key': 'sgpt_alt', 'name': 'SGPT/ALT'},
        {'key': 's_proteins', 'name': 'S. Proteins'},
        {'key': 'lft', 'name': 'LFT'},
        {'key': 'lipid_profile', 'name': 'Lipid Profile'},
      ],
    },
    {
      'id': 'special',
      'label': 'Special Tests',
      'tests': [
        {'key': 'tsh', 'name': 'TSH'},
        {'key': 'tft', 'name': 'TFT'},
        {'key': 'free_tft', 'name': 'Free TFT'},
        {'key': 'lh', 'name': 'LH'},
        {'key': 'fsh', 'name': 'FSH'},
        {'key': 'prolactine', 'name': 'Prolactine'},
        {'key': 'amh', 'name': 'AMH'},
        {'key': 'vit_b12', 'name': 'Vit B12'},
        {'key': 'vit_d3', 'name': 'Vit D3'},
        {'key': 'folic_acid', 'name': 'Folic Acid'},
        {'key': 'b_hcg', 'name': 'B HCG'},
        {'key': 'progesterone', 'name': 'Progesterone'},
        {'key': 'dhea', 'name': 'DHEA'},
        {'key': 'testosterone', 'name': 'Testosterone'},
        {'key': 'semen_analysis', 'name': 'Semen Analysis'},
      ],
    },
    {
      'id': 'additional',
      'label': 'Additional Tests',
      'tests': [
        {'key': 'homa_ir', 'name': 'Homa IR'},
        {'key': 'fasting_insulin', 'name': 'Fasting Insulin'},
      ],
    },
  ];


  /// Day 0/30/60/90 trend table shown above the numeric logs.
  Widget _compTrendTable(List<dynamic> compHistory) {
    final trendEntries = _pickCompTrendEntries(compHistory);
    if (trendEntries.isEmpty) return const SizedBox.shrink();
    return Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: AdminPatientsPalette.sageBorder,
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'BODY COMPOSITION TREND REPORT',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          color:
                                              AdminPatientsPalette.forestGreen,
                                          letterSpacing: 0.8,
                                        ),
                                      ),
                                      const SizedBox(height: 12),
                                      SingleChildScrollView(
                                        scrollDirection: Axis.horizontal,
                                        child: Container(
                                          decoration: BoxDecoration(
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            border: Border.all(
                                              color: AdminPatientsPalette
                                                  .sageBorder,
                                            ),
                                          ),
                                          child: ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            child: Table(
                                              defaultColumnWidth:
                                                  const IntrinsicColumnWidth(),
                                              border: TableBorder(
                                                horizontalInside: BorderSide(
                                                  color: AdminPatientsPalette
                                                      .sageBorder,
                                                ),
                                                verticalInside: BorderSide(
                                                  color: AdminPatientsPalette
                                                      .sageBorder,
                                                ),
                                              ),
                                              children: [
                                                TableRow(
                                                  decoration:
                                                      const BoxDecoration(
                                                    color: AdminPatientsPalette
                                                        .sageSoft,
                                                  ),
                                                  children: [
                                                    const Padding(
                                                      padding:
                                                          EdgeInsets.symmetric(
                                                        horizontal: 14,
                                                        vertical: 10,
                                                      ),
                                                      child: Text(
                                                        'PARAMETER',
                                                        style: TextStyle(
                                                          fontSize: 10.5,
                                                          fontWeight:
                                                              FontWeight.w800,
                                                          color:
                                                              AdminPatientsPalette
                                                                  .forestGreen,
                                                          letterSpacing: 0.6,
                                                        ),
                                                      ),
                                                    ),
                                                    ...trendEntries.map((t) {
                                                      final entry =
                                                          t['entry'] as dynamic;
                                                      final dt =
                                                          DateTime.tryParse(
                                                        entry['recordedAt']
                                                                ?.toString() ??
                                                            '',
                                                      );
                                                      final dateStr = dt != null
                                                          ? DateFormat(
                                                                  'dd/MM/yy')
                                                              .format(dt)
                                                          : '';
                                                      return Padding(
                                                        padding: const EdgeInsets
                                                            .symmetric(
                                                          horizontal: 14,
                                                          vertical: 10,
                                                        ),
                                                        child: Column(
                                                          children: [
                                                            Text(
                                                              t['label']
                                                                  as String,
                                                              style:
                                                                  const TextStyle(
                                                                fontSize: 10.5,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w800,
                                                                color: AdminPatientsPalette
                                                                    .forestGreen,
                                                              ),
                                                            ),
                                                            if (dateStr
                                                                .isNotEmpty)
                                                              Text(
                                                                dateStr,
                                                                style:
                                                                    const TextStyle(
                                                                  fontSize: 9.5,
                                                                  color: AdminPatientsPalette
                                                                      .mutedText,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w600,
                                                                ),
                                                              ),
                                                          ],
                                                        ),
                                                      );
                                                    }),
                                                  ],
                                                ),
                                                ..._kCompTrendRows
                                                    .asMap()
                                                    .entries
                                                    .map((entry) {
                                                  final idx = entry.key;
                                                  final row = entry.value;
                                                  final hasData =
                                                      trendEntries.any(
                                                    (t) =>
                                                        _compTrendVal(
                                                          t['entry'],
                                                          row['key']!,
                                                        ) !=
                                                        null,
                                                  );
                                                  if (!hasData) return null;
                                                  final firstVal = _compTrendVal(
                                                    trendEntries.first['entry'],
                                                    row['key']!,
                                                  );
                                                  final lastVal =
                                                      trendEntries.length > 1
                                                          ? _compTrendVal(
                                                              trendEntries
                                                                  .last['entry'],
                                                              row['key']!,
                                                            )
                                                          : null;
                                                  final improved =
                                                      lastVal != null &&
                                                          firstVal != null &&
                                                          (lastVal as num) <
                                                              (firstVal as num);
                                                  return TableRow(
                                                    decoration: BoxDecoration(
                                                      color: idx.isEven
                                                          ? Colors.white
                                                          : AdminPatientsPalette
                                                              .background,
                                                    ),
                                                    children: [
                                                      Padding(
                                                        padding:
                                                            const EdgeInsets
                                                                .symmetric(
                                                          horizontal: 14,
                                                          vertical: 10,
                                                        ),
                                                        child: Text(
                                                          row['label']!.t,
                                                          style:
                                                              const TextStyle(
                                                            fontSize: 12.5,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            color:
                                                                AdminPatientsPalette
                                                                    .darkText,
                                                          ),
                                                        ),
                                                      ),
                                                      ...trendEntries
                                                          .asMap()
                                                          .entries
                                                          .map((te) {
                                                        final ti = te.key;
                                                        final val =
                                                            _compTrendVal(
                                                          te.value['entry'],
                                                          row['key']!,
                                                        );
                                                        final isLast = ti ==
                                                                trendEntries
                                                                        .length -
                                                                    1 &&
                                                            trendEntries
                                                                    .length >
                                                                1;
                                                        return Padding(
                                                          padding:
                                                              const EdgeInsets
                                                                  .symmetric(
                                                            horizontal: 14,
                                                            vertical: 10,
                                                          ),
                                                          child: val != null
                                                              ? Text(
                                                                  '$val ${row['unit']}',
                                                                  style:
                                                                      TextStyle(
                                                                    fontSize:
                                                                        12.5,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w700,
                                                                    color: isLast &&
                                                                            improved
                                                                        ? AdminPatientsPalette
                                                                            .forestGreen
                                                                        : AdminPatientsPalette
                                                                            .darkText,
                                                                  ),
                                                                  textAlign:
                                                                      TextAlign
                                                                          .center,
                                                                )
                                                              : const Text(
                                                                  '—',
                                                                  style:
                                                                      TextStyle(
                                                                    color: AdminPatientsPalette
                                                                        .mutedText,
                                                                  ),
                                                                  textAlign:
                                                                      TextAlign
                                                                          .center,
                                                                ),
                                                        );
                                                      }),
                                                    ],
                                                  );
                                                }).whereType<TableRow>(),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      Text(
                                        '${compHistory.length} total ${compHistory.length == 1 ? 'entry' : 'entries'} recorded.${trendEntries.length < 4 ? ' More data points will appear as the member logs progress.' : ''}',
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                          color: AdminPatientsPalette.mutedText,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
  }

  Widget _buildProgressReportTab(String memberId, Map<String, dynamic> member_, List<dynamic> compHistory) {
    final sorted = List<dynamic>.from(compHistory)
      ..sort((a, b) {
        final ad = DateTime.tryParse(a['recordedAt']?.toString() ?? '') ?? DateTime(0);
        final bd = DateTime.tryParse(b['recordedAt']?.toString() ?? '') ?? DateTime(0);
        return ad.compareTo(bd);
      });
    final firstEntry = sorted.isNotEmpty ? sorted.first : null;
    final latestEntry = sorted.isNotEmpty ? sorted.last : null;

    return FutureBuilder(
      future: widget.autoFetch && memberId.isNotEmpty
          ? ApiService.get(ApiConstants.nutraAdminMemberProgress(memberId))
          : Future<dynamic>.value(null),
      builder: (ctx, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(
            child: CircularProgressIndicator(color: AdminPatientsPalette.forestGreen),
          );
        }
        Map<String, dynamic> progress = {};
        try {
          final data = snap.data?.data;
          if (data?['success'] == true || data?['status'] == 1) {
            progress = Map<String, dynamic>.from(data?['data'] ?? {});
          }
        } catch (_) {}

        final weightHistory = (progress['weightHistory'] ?? progress['weights'] ?? []) as List;
        final currentW = double.tryParse((member_['currentWeight'] ?? latestEntry?['weight'] ?? progress['currentWeight'] ?? '').toString());
        final targetW  = double.tryParse((member_['targetWeight']  ?? progress['targetWeight']  ?? '').toString());
        final startW   = double.tryParse((firstEntry?['weight']    ?? member_['initialWeight']  ?? '').toString());
        final bmi      = member_['bmi'] ?? latestEntry?['bmi'] ?? progress['bmi'];
        final weightChange = (currentW != null && startW != null) ? currentW - startW : null;
        double? progressPct;
        if (currentW != null && targetW != null && startW != null && startW != targetW) {
          progressPct = ((startW - currentW) / (startW - targetW) * 100).clamp(0.0, 100.0);
        }

        // All weight entries for chart (prefer API history, fall back to comp entries)
        final allWeightEntries = weightHistory.isNotEmpty ? weightHistory : sorted;

        // Measurement fields from latest body composition entry
        const measFields = <Map<String, String>>[
          {'label': 'Body Fat %', 'key': 'bodyFatPercent', 'unit': '%'},
          {'label': 'Muscle Mass', 'key': 'muscleMass', 'unit': 'kg'},
          {'label': 'Visceral Fat', 'key': 'visceralFat', 'unit': 'lvl'},
          {'label': 'Body Water %', 'key': 'bodyWaterPercent', 'unit': '%'},
          {'label': 'Waist', 'key': 'measurements.waist', 'unit': 'cm'},
          {'label': 'Hip', 'key': 'measurements.hip', 'unit': 'cm'},
          {'label': 'Chest', 'key': 'measurements.chest', 'unit': 'cm'},
          {'label': 'Thigh', 'key': 'measurements.thigh', 'unit': 'cm'},
          {'label': 'Calf', 'key': 'measurements.calf', 'unit': 'cm'},
          {'label': 'Neck', 'key': 'measurements.neck', 'unit': 'cm'},
        ];
        final availMeas = latestEntry != null
            ? measFields.where((f) => _compTrendVal(latestEntry, f['key']!) != null).toList()
            : <Map<String, String>>[];

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Top action row ────────────────────────────────────────────
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                const Text('PROGRESS OVERVIEW', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AdminPatientsPalette.mutedText, letterSpacing: 1.2)),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AdminPatientsPalette.forestGreen,
                    backgroundColor: Colors.white,
                    side: const BorderSide(color: AdminPatientsPalette.forestGreen),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    minimumSize: Size.zero, tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: const Icon(Icons.picture_as_pdf_rounded, size: 14),
                  label: const Text('View Full Report', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                  onPressed: () {
                    Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(
                      builder: (_) => _ProgressFullReportPage(
                        compHistory: compHistory,
                        member_: member_,
                      ),
                    ));
                  },
                ),
              ]),
              const SizedBox(height: 12),

              // ── Metric cards (2×2) ────────────────────────────────────────
              Row(children: [
                Expanded(child: _progressMetricCard('Current Weight', currentW != null ? '${currentW.toStringAsFixed(1)} kg' : '—', Icons.monitor_weight_outlined)),
                const SizedBox(width: 10),
                Expanded(child: _progressMetricCard('Target Weight', targetW != null ? '${targetW.toStringAsFixed(1)} kg' : '—', Icons.flag_outlined)),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: _progressMetricCard('BMI', bmi?.toString() ?? '—', Icons.analytics_outlined)),
                const SizedBox(width: 10),
                Expanded(child: _progressMetricCard('Fitness Goal', (member_['fitnessGoal'] ?? 'General').toString(), Icons.emoji_events_outlined)),
              ]),

              // ── Weight change summary ─────────────────────────────────────
              if (weightChange != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: weightChange <= 0 ? AdminPatientsPalette.sageSoft : const Color(0xFFFFF7ED),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: weightChange <= 0 ? AdminPatientsPalette.sageBorder : const Color(0xFFFED7AA)),
                  ),
                  child: Row(children: [
                    Icon(weightChange <= 0 ? Icons.trending_down_rounded : Icons.trending_up_rounded,
                        color: weightChange <= 0 ? AdminPatientsPalette.forestGreen : AdminPatientsPalette.amber, size: 24),
                    const SizedBox(width: 10),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(
                        weightChange <= 0
                            ? '${weightChange.abs().toStringAsFixed(1)} kg lost since start'
                            : '${weightChange.toStringAsFixed(1)} kg gained since start',
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800,
                            color: weightChange <= 0 ? AdminPatientsPalette.forestGreen : AdminPatientsPalette.amber),
                      ),
                      Text('${startW?.toStringAsFixed(1) ?? '—'} kg  →  ${currentW?.toStringAsFixed(1) ?? '—'} kg',
                          style: const TextStyle(fontSize: 11.5, color: AdminPatientsPalette.mutedText)),
                    ])),
                    if (progressPct != null)
                      Column(children: [
                        Text('${progressPct.toStringAsFixed(0)}%', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: AdminPatientsPalette.forestGreen)),
                        const Text('of goal', style: TextStyle(fontSize: 10, color: AdminPatientsPalette.mutedText)),
                      ]),
                  ]),
                ),
              ],

              // ── Goal progress bar ─────────────────────────────────────────
              if (progressPct != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: AdminPatientsPalette.sageBorder)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      const Text('Goal Progress', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AdminPatientsPalette.darkText)),
                      Text('${progressPct.toStringAsFixed(1)}% complete', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AdminPatientsPalette.forestGreen)),
                    ]),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: progressPct / 100, minHeight: 8,
                        backgroundColor: AdminPatientsPalette.sageSoft,
                        valueColor: const AlwaysStoppedAnimation(AdminPatientsPalette.forestGreen),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      Text('Start: ${startW?.toStringAsFixed(1) ?? '—'} kg', style: const TextStyle(fontSize: 10.5, color: AdminPatientsPalette.mutedText)),
                      Text('Target: ${targetW?.toStringAsFixed(1) ?? '—'} kg', style: const TextStyle(fontSize: 10.5, color: AdminPatientsPalette.mutedText)),
                    ]),
                  ]),
                ),
              ],

              // ── Weight Trend Chart ────────────────────────────────────────
              if (allWeightEntries.length >= 2) ...[
                const SizedBox(height: 16),
                const Text('WEIGHT TREND', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AdminPatientsPalette.mutedText, letterSpacing: 1.2)),
                const SizedBox(height: 8),
                _buildWeightTrendChart(allWeightEntries),
              ],

              // ── Body Composition (latest values) ──────────────────────────
              if (availMeas.isNotEmpty) ...[
                const SizedBox(height: 16),
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  const Text('BODY COMPOSITION', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AdminPatientsPalette.mutedText, letterSpacing: 1.2)),
                  if (latestEntry?['recordedAt'] != null)
                    Text(
                      'as of ${DateFormat('dd MMM yy').format(DateTime.tryParse(latestEntry!['recordedAt'].toString()) ?? DateTime.now())}',
                      style: const TextStyle(fontSize: 10, color: AdminPatientsPalette.mutedText, fontWeight: FontWeight.w600),
                    ),
                ]),
                const SizedBox(height: 8),
                LayoutBuilder(
                  builder: (ctx, box) {
                    final cellWidth = (box.maxWidth - 8) / 2;
                    return Wrap(
                      spacing: 8, runSpacing: 8,
                      children: availMeas.map((f) {
                        final val = _compTrendVal(latestEntry, f['key']!);
                        return SizedBox(
                          width: cellWidth,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: AdminPatientsPalette.sageBorder)),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(f['label']!.t, style: const TextStyle(fontSize: 10.5, color: AdminPatientsPalette.mutedText, fontWeight: FontWeight.w600)),
                              const SizedBox(height: 3),
                              Text('$val ${f['unit']}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AdminPatientsPalette.darkText)),
                            ]),
                          ),
                        );
                      }).toList(),
                    );
                  },
                ),
              ],

              // ── Weight History list ───────────────────────────────────────
              const SizedBox(height: 16),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                const Text('WEIGHT HISTORY', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AdminPatientsPalette.mutedText, letterSpacing: 1.2)),
                Text('${allWeightEntries.length} entries', style: const TextStyle(fontSize: 10.5, color: AdminPatientsPalette.mutedText, fontWeight: FontWeight.w600)),
              ]),
              const SizedBox(height: 8),
              if (allWeightEntries.isNotEmpty) ...[
                ...allWeightEntries.take(10).map((w) {
                  final date = w['date'] ?? w['recordedAt'] ?? w['createdAt'] ?? '';
                  final weight = w['weight'] ?? w['value'] ?? '—';
                  DateTime? dt;
                  try { dt = DateTime.parse(date.toString()); } catch (_) {}
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: AdminPatientsPalette.sageBorder)),
                    child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      Row(children: [
                        const Icon(Icons.calendar_today_outlined, size: 13, color: AdminPatientsPalette.forestGreen),
                        const SizedBox(width: 6),
                        Text(dt != null ? DateFormat('dd MMM yyyy').format(dt) : date.toString(),
                            style: const TextStyle(fontSize: 12, color: AdminPatientsPalette.mutedText, fontWeight: FontWeight.w600)),
                      ]),
                      Text('$weight kg', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AdminPatientsPalette.darkText)),
                    ]),
                  );
                }),
                if (allWeightEntries.length > 10)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('+${allWeightEntries.length - 10} more entries', style: const TextStyle(fontSize: 11.5, color: AdminPatientsPalette.mutedText, fontWeight: FontWeight.w600)),
                  ),
              ] else
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 28),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AdminPatientsPalette.sageBorder),
                  ),
                  child: Column(children: [
                    Container(
                      width: 52, height: 52,
                      decoration: const BoxDecoration(color: AdminPatientsPalette.sageSoft, shape: BoxShape.circle),
                      child: const Icon(Icons.trending_up_rounded, size: 26, color: AdminPatientsPalette.forestGreen),
                    ),
                    const SizedBox(height: 12),
                    const Text('No progress data recorded yet', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5, color: AdminPatientsPalette.darkText)),
                    const SizedBox(height: 4),
                    const Text('Weight logs will appear once progress entries are recorded.', style: TextStyle(fontSize: 12.5, color: AdminPatientsPalette.mutedText), textAlign: TextAlign.center),
                  ]),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildWeightTrendChart(List<dynamic> entries) {
    final spots = <FlSpot>[];
    final labels = <int, String>{};
    for (int i = 0; i < entries.length; i++) {
      final w = entries[i];
      final wt = double.tryParse((w['weight'] ?? w['value'] ?? 0).toString());
      if (wt == null) continue;
      spots.add(FlSpot(i.toDouble(), wt));
      final dateStr = w['date'] ?? w['recordedAt'] ?? w['createdAt'] ?? '';
      DateTime? dt;
      try { dt = DateTime.parse(dateStr.toString()); } catch (_) {}
      labels[i] = dt != null ? DateFormat('dd/MM').format(dt) : '${i + 1}';
    }
    if (spots.length < 2) return const SizedBox.shrink();
    final minY = spots.map((s) => s.y).reduce((a, b) => a < b ? a : b) - 3;
    final maxY = spots.map((s) => s.y).reduce((a, b) => a > b ? a : b) + 3;
    final interval = ((maxY - minY) / 4).clamp(1.0, double.infinity);
    return Container(
      height: 180,
      padding: const EdgeInsets.fromLTRB(4, 12, 12, 8),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: AdminPatientsPalette.sageBorder)),
      child: LineChart(LineChartData(
        minX: 0, maxX: (spots.length - 1).toDouble(),
        minY: minY, maxY: maxY,
        gridData: FlGridData(
          show: true, drawVerticalLine: false,
          horizontalInterval: interval,
          getDrawingHorizontalLine: (_) => const FlLine(color: AdminPatientsPalette.sageSoft, strokeWidth: 1),
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(sideTitles: SideTitles(
            showTitles: true, reservedSize: 40, interval: interval,
            getTitlesWidget: (v, _) => Text('${v.toStringAsFixed(0)}kg', style: const TextStyle(fontSize: 9.5, color: AdminPatientsPalette.mutedText, fontWeight: FontWeight.w600)),
          )),
          bottomTitles: AxisTitles(sideTitles: SideTitles(
            showTitles: spots.length <= 8, reservedSize: 22, interval: 1,
            getTitlesWidget: (v, _) {
              final idx = v.toInt();
              return Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(labels[idx] ?? '', style: const TextStyle(fontSize: 9.5, color: AdminPatientsPalette.mutedText, fontWeight: FontWeight.w600)),
              );
            },
          )),
        ),
        borderData: FlBorderData(show: false),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => AdminPatientsPalette.forestGreen,
            getTooltipItems: (spots) => spots.map((s) => LineTooltipItem(
              '${s.y.toStringAsFixed(1)} kg',
              const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
            )).toList(),
          ),
        ),
        lineBarsData: [LineChartBarData(
          spots: spots,
          isCurved: true,
          color: AdminPatientsPalette.forestGreen,
          barWidth: 2.5,
          isStrokeCapRound: true,
          dotData: const FlDotData(show: true),
          belowBarData: BarAreaData(
            show: true,
            gradient: LinearGradient(
              colors: [AdminPatientsPalette.forestGreen.withValues(alpha: 0.18), AdminPatientsPalette.forestGreen.withValues(alpha: 0.0)],
              begin: Alignment.topCenter, end: Alignment.bottomCenter,
            ),
          ),
        )],
      )),
    );
  }

  Widget _progressMetricCard(String label, String value, IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AdminPatientsPalette.sageBorder),
      ),
      child: Row(children: [
        Container(
          width: 30, height: 30,
          decoration: BoxDecoration(color: AdminPatientsPalette.sageSoft, borderRadius: BorderRadius.circular(8)),
          child: Icon(icon, size: 16, color: AdminPatientsPalette.forestGreen),
        ),
        const SizedBox(width: 8),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: AdminPatientsPalette.mutedText)),
          const SizedBox(height: 2),
          Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AdminPatientsPalette.forestGreen), overflow: TextOverflow.ellipsis),
        ])),
      ]),
    );
  }

  Widget _buildBloodTestsTab(
    String memberId,
    Map<String, bool> initialMap,
    List<dynamic> uploadedReports, {
    String initialNotes = '',
  }) {
    // Mutable copy — lives outside StatefulBuilder so mutations survive rebuilds
    final assignments = Map<String, bool>.from(initialMap);
    // The backend replaces the whole blood-test record on save, so the notes
    // must always be sent or clinical notes written on the web are erased.
    final notesCtrl = TextEditingController(text: initialNotes);
    bool isSaving = false;

    return StatefulBuilder(
      builder: (ctx, setLocal) {
        final selectedCount = assignments.values.where((v) => v).length;

        Future<void> save() async {
          setLocal(() => isSaving = true);
          try {
            // Build full objects {key, name, category} matching web format
            final assigned = <Map<String, dynamic>>[];
            for (final cat in _kBloodTestCatalog) {
              final catId = cat['id'] as String;
              for (final t in cat['tests'] as List) {
                final tMap = t as Map;
                final k = tMap['key'] as String;
                if (assignments[k] == true) {
                  assigned.add({'key': k, 'name': tMap['name'], 'category': catId});
                }
              }
            }
            await ApiService.put(
              ApiConstants.nutraAdminMemberBloodTests(memberId),
              data: {'assignedTests': assigned, 'notes': notesCtrl.text.trim()},
            );
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text('${assigned.length} blood test${assigned.length == 1 ? '' : 's'} saved'),
                backgroundColor: AdminPatientsPalette.forestGreen,
                behavior: SnackBarBehavior.floating,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ));
            }
          } catch (e) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text('Failed to save: ${e.toString().length > 80 ? '${e.toString().substring(0, 80)}...' : e}'),
                backgroundColor: AdminPatientsPalette.danger,
                behavior: SnackBarBehavior.floating,
              ));
            }
          } finally {
            if (ctx.mounted) setLocal(() => isSaving = false);
          }
        }

        return Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header card
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AdminPatientsPalette.sageBorder),
                      ),
                      child: Row(children: [
                        Container(
                          width: 40, height: 40,
                          decoration: BoxDecoration(color: AdminPatientsPalette.sageSoft, borderRadius: BorderRadius.circular(10)),
                          child: const Icon(Icons.biotech_outlined, color: AdminPatientsPalette.forestGreen, size: 20),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('Assigned Blood Tests', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AdminPatientsPalette.darkText)),
                          SizedBox(height: 2),
                          Text('Tick tests to assign. Saved tests appear as reminders in the patient portal.', style: TextStyle(fontSize: 11.5, color: AdminPatientsPalette.mutedText, height: 1.4)),
                        ])),
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(color: AdminPatientsPalette.forestGreen, borderRadius: BorderRadius.circular(10)),
                          child: Text('$selectedCount selected', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
                        ),
                      ]),
                    ),
                    const SizedBox(height: 14),

                    // ── Patient's Uploaded Reports (always visible) ────────
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AdminPatientsPalette.sageBorder),
                      ),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        // Section header
                        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                          const Flexible(
                            child: Text("PATIENT'S UPLOADED REPORTS", style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AdminPatientsPalette.forestGreen, letterSpacing: 0.5)),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(color: AdminPatientsPalette.sageSoft, borderRadius: BorderRadius.circular(20)),
                            child: Text('${uploadedReports.length} Report${uploadedReports.length == 1 ? '' : 's'}',
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AdminPatientsPalette.forestGreen)),
                          ),
                        ]),
                        const SizedBox(height: 12),

                        if (uploadedReports.isEmpty)
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
                            decoration: BoxDecoration(
                              color: AdminPatientsPalette.background,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: AdminPatientsPalette.sageBorder),
                            ),
                            child: Column(children: [
                              Container(
                                width: 44, height: 44,
                                decoration: const BoxDecoration(color: AdminPatientsPalette.sageSoft, shape: BoxShape.circle),
                                child: const Icon(Icons.upload_file_outlined, color: AdminPatientsPalette.forestGreen, size: 22),
                              ),
                              const SizedBox(height: 8),
                              const Text('No blood test reports uploaded by the patient yet.',
                                  style: TextStyle(fontSize: 12.5, color: AdminPatientsPalette.mutedText, fontWeight: FontWeight.w500), textAlign: TextAlign.center),
                            ]),
                          )
                        else
                          Column(
                            children: uploadedReports.map<Widget>((r) {
                              final rawName = r['title'] ?? r['testName'] ?? r['name'] ?? r['fileName'] ?? 'Report';
                              final notes   = r['notes'] ?? r['note'] ?? r['description'] ?? '';
                              final dateStr = r['uploadedAt'] ?? r['createdAt'] ?? '';
                              DateTime? dt;
                              try { dt = DateTime.parse(dateStr.toString()); } catch (_) {}
                              final url = r['documentUrl'] ?? r['url'] ?? r['fileUrl'] ?? r['filePath'] ?? '';
                              final fullUrl = url.isNotEmpty
                                  ? (url.startsWith('http') ? url : '${ApiConstants.imageBaseUrl}$url')
                                  : '';
                              return Container(
                                margin: const EdgeInsets.only(bottom: 10),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: AdminPatientsPalette.background,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: AdminPatientsPalette.sageBorder),
                                ),
                                child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text(rawName.toString(), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: AdminPatientsPalette.darkText)),
                                    const SizedBox(height: 4),
                                    if (dt != null)
                                      Text(
                                        'Uploaded: ${DateFormat('dd MMM yyyy, HH:mm').format(dt.toLocal())}',
                                        style: const TextStyle(fontSize: 11.5, color: AdminPatientsPalette.forestGreen, fontWeight: FontWeight.w600),
                                      ),
                                    if (notes.toString().isNotEmpty) ...[
                                      const SizedBox(height: 2),
                                      Text('Notes: "$notes"', style: const TextStyle(fontSize: 11.5, color: AdminPatientsPalette.mutedText, fontStyle: FontStyle.italic)),
                                    ],
                                  ])),
                                  const SizedBox(width: 10),
                                  OutlinedButton(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: AdminPatientsPalette.forestGreen,
                                      backgroundColor: Colors.white,
                                      side: const BorderSide(color: AdminPatientsPalette.forestGreen),
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                      minimumSize: Size.zero,
                                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                      textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                                    ),
                                    onPressed: fullUrl.isEmpty ? null : () => launchUrl(Uri.parse(fullUrl), mode: LaunchMode.externalApplication),
                                    child: const Text('VIEW REPORT'),
                                  ),
                                ]),
                              );
                            }).toList(),
                          ),
                      ]),
                    ),
                    const SizedBox(height: 16),

                    // Assign tests label
                    const Text('ASSIGN TESTS', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: AdminPatientsPalette.mutedText, letterSpacing: 1.2)),
                    const SizedBox(height: 12),

                    // Categories with checkboxes
                    ..._kBloodTestCatalog.map((cat) {
                      final tests = cat['tests'] as List;
                      final catSelected = tests.where((t) => assignments[(t as Map)['key']] == true).length;
                      final rowCount = (tests.length + 1) ~/ 2;
                      Widget buildTestTile(Map test) {
                        final testKey = test['key'] as String;
                        final testName = test['name'] as String;
                        final checked = assignments[testKey] == true;
                        return InkWell(
                          onTap: () => setLocal(() => assignments[testKey] = !checked),
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                            decoration: BoxDecoration(
                              color: checked ? AdminPatientsPalette.sageSoft : Colors.white,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: checked ? AdminPatientsPalette.forestGreen : AdminPatientsPalette.sageBorder,
                                width: checked ? 1.5 : 1,
                              ),
                            ),
                            child: Row(children: [
                              Container(
                                width: 18, height: 18,
                                decoration: BoxDecoration(
                                  color: checked ? AdminPatientsPalette.forestGreen : Colors.white,
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(
                                    color: checked ? AdminPatientsPalette.forestGreen : AdminPatientsPalette.sageBorder,
                                  ),
                                ),
                                child: checked ? const Icon(Icons.check, size: 13, color: Colors.white) : null,
                              ),
                              const SizedBox(width: 8),
                              Expanded(child: Text(
                                testName,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: checked ? FontWeight.w700 : FontWeight.w600,
                                  color: checked ? AdminPatientsPalette.forestGreen : AdminPatientsPalette.darkText,
                                ),
                              )),
                            ]),
                          ),
                        );
                      }

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Text((cat['label'] as String).toUpperCase(), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AdminPatientsPalette.forestGreen, letterSpacing: 1.0)),
                            if (catSelected > 0) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(color: AdminPatientsPalette.forestGreen, borderRadius: BorderRadius.circular(6)),
                                child: Text('$catSelected', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800)),
                              ),
                            ],
                          ]),
                          const SizedBox(height: 8),
                          ...List.generate(rowCount, (rIdx) {
                            final i1 = rIdx * 2;
                            final i2 = i1 + 1;
                            final t1 = tests[i1] as Map;
                            final t2 = i2 < tests.length ? tests[i2] as Map : null;
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: IntrinsicHeight(
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    Expanded(child: buildTestTile(t1)),
                                    const SizedBox(width: 8),
                                    Expanded(child: t2 != null ? buildTestTile(t2) : const SizedBox.shrink()),
                                  ],
                                ),
                              ),
                            );
                          }),
                          const SizedBox(height: 10),
                        ],
                      );
                    }),
                    const SizedBox(height: 6),
                    const Text('CLINICAL NOTES', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: AdminPatientsPalette.mutedText, letterSpacing: 1.2)),
                    const SizedBox(height: 8),
                    TextField(
                      key: const Key('blood_tests_notes'),
                      controller: notesCtrl,
                      minLines: 3,
                      maxLines: 6,
                      style: const TextStyle(fontSize: 13.5, color: AdminPatientsPalette.darkText),
                      decoration: InputDecoration(
                        hintText: 'Instructions for the patient, e.g. fasting for 10–12 hours',
                        hintStyle: const TextStyle(fontSize: 12.5, color: AdminPatientsPalette.mutedText),
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: const EdgeInsets.all(12),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AdminPatientsPalette.sageBorder)),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AdminPatientsPalette.sageBorder)),
                        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AdminPatientsPalette.forestGreen, width: 1.5)),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),
            // Save button
            Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AdminPatientsPalette.forestGreen,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: AdminPatientsPalette.sageBorder,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: isSaving
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                      : const Icon(Icons.save_outlined, color: Colors.white, size: 18),
                  label: Text(
                    isSaving ? 'Saving...' : 'Save Blood Tests ($selectedCount selected)',
                    style: const TextStyle(fontWeight: FontWeight.w700, color: Colors.white, fontSize: 13.5),
                  ),
                  onPressed: isSaving ? null : save,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildDetailRow(String label, String value, {Color? valueColor, bool isBoldValue = false, bool isUnderline = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Flexible(
            child: Text(label, style: const TextStyle(color: Colors.grey, fontSize: 13, fontWeight: FontWeight.bold)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value, 
              textAlign: TextAlign.right,
              style: TextStyle(
                fontWeight: isBoldValue ? FontWeight.w900 : FontWeight.w600, 
                fontSize: 13, 
                color: valueColor ?? const Color(0xFF1e293b),
                decoration: isUnderline ? TextDecoration.underline : TextDecoration.none,
                decorationColor: isUnderline ? AdminPatientsPalette.forestGreen.withValues(alpha: 0.3) : null,
                decorationThickness: 4,
              )
            ),
          ),
        ],
      ),
    );
  }

  void _showAddEditModal(Map<String, dynamic>? member) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AdminCreateMemberModal(
        member: member,
        onSuccess: _handlePatientMutationSuccess,
      ),
    );
  }
}

// ─── Full Progress Report Page ─────────────────────────────────────────────

class _ProgressFullReportPage extends StatelessWidget {
  final List<dynamic> compHistory;
  final Map<String, dynamic> member_;

  const _ProgressFullReportPage({required this.compHistory, required this.member_});

  List<dynamic> get _sorted => (List<dynamic>.from(compHistory)
    ..sort((a, b) {
      final ad = DateTime.tryParse(a['recordedAt']?.toString() ?? '') ?? DateTime(0);
      final bd = DateTime.tryParse(b['recordedAt']?.toString() ?? '') ?? DateTime(0);
      return ad.compareTo(bd);
    }));

  String _fmtDate(dynamic e) {
    final dt = DateTime.tryParse(e['recordedAt']?.toString() ?? '');
    return dt != null ? DateFormat('dd MMM yy').format(dt) : '—';
  }

  Widget _changeChip(dynamic curr, dynamic prev, String unit, {bool lowerIsBetter = false}) {
    if (prev == null) return Text('BASELINE', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Colors.grey.shade400, letterSpacing: 0.5));
    final c = double.tryParse(curr?.toString() ?? '');
    final p = double.tryParse(prev?.toString() ?? '');
    if (c == null || p == null) return Text('—', style: TextStyle(color: Colors.grey.shade300, fontSize: 12));
    final diff = c - p;
    if (diff.abs() < 0.01) return Text('— 0 $unit', style: TextStyle(fontSize: 11, color: Colors.grey.shade400, fontWeight: FontWeight.w500));
    final up = diff > 0;
    final good = lowerIsBetter ? !up : up;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: good ? AdminPatientsPalette.sageSoft : const Color(0xFFffe4e6), borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(up ? Icons.trending_up_rounded : Icons.trending_down_rounded, size: 11, color: good ? AdminPatientsPalette.forestGreen : AdminPatientsPalette.danger),
        const SizedBox(width: 2),
        Text('${up ? "+" : ""}${diff.toStringAsFixed(0)} $unit',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: good ? AdminPatientsPalette.forestGreen : AdminPatientsPalette.danger)),
      ]),
    );
  }

  /// Builds the report PDF as the web does (same sections, letterhead and
  /// page breaks) and saves it to the device.
  Future<void> _downloadPdf(BuildContext context, String memberId) async {
    final messenger = ScaffoldMessenger.of(context);
    if (memberId.isEmpty) {
      messenger.showSnackBar(const SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AdminPatientsPalette.danger,
        content: Text('This member has no id, so the report cannot be made.'),
      ));
      return;
    }
    final navigator = Navigator.of(context, rootNavigator: true);
    showDialog<void>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: false,
      builder: (_) => const PopScope(
        canPop: false,
        child: Dialog(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 22, vertical: 20),
            child: Row(children: [
              SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2.6, color: AdminPatientsPalette.forestGreen),
              ),
              SizedBox(width: 16),
              Expanded(
                child: Text('Preparing PDF…',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AdminPatientsPalette.darkText)),
              ),
            ]),
          ),
        ),
      ),
    );
    try {
      final result = await ProgressReportPdf.download(memberId);
      navigator.pop();
      final saved = result.saved;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: AdminPatientsPalette.forestGreen,
          duration: Duration(seconds: result.letterheadFailed ? 8 : 4),
          content: Text(result.letterheadFailed
              ? 'Saved to ${saved.location}: ${saved.fileName}. The letterhead image could not be loaded, '
                  'so the report was printed with the brand colour header instead.'
              : 'Saved to ${saved.location}: ${saved.fileName}'),
          action: SnackBarAction(
            label: 'Open',
            textColor: Colors.white,
            onPressed: () => DeviceDownloads.open(saved),
          ),
        ));
    } catch (e) {
      navigator.pop();
      final msg = e.toString().replaceFirst('Exception: ', '');
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: AdminPatientsPalette.danger,
          content: Text('Could not download the PDF. $msg'),
        ));
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    final entries = _sorted;
    final memberId = (member_['_id'] ?? member_['id'])?.toString() ?? '';
    final name = member_['name'] ?? member_['firstName'] ?? 'Patient';

    return Scaffold(
      backgroundColor: AdminPatientsPalette.background,
      appBar: AppBar(
        title: Text('$name — Progress Report', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: Colors.white)),
        backgroundColor: AdminPatientsPalette.forestGreen,
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        elevation: 0,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12, top: 8, bottom: 8),
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: AdminPatientsPalette.forestGreen,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                elevation: 0,
              ),
              icon: const Icon(Icons.download_outlined, size: 15),
              label: const Text('Download PDF', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
              onPressed: () => _downloadPdf(context, memberId),
            ),
          ),
        ],
      ),
      body: entries.isEmpty
          ? Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Container(
                width: 64, height: 64,
                decoration: const BoxDecoration(color: AdminPatientsPalette.sageSoft, shape: BoxShape.circle),
                child: const Icon(Icons.analytics_outlined, size: 32, color: AdminPatientsPalette.forestGreen),
              ),
              const SizedBox(height: 16),
              const Text('No progress data recorded yet', style: TextStyle(fontWeight: FontWeight.w700, color: AdminPatientsPalette.darkText, fontSize: 16)),
            ]))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _buildWeightTable(entries),
                const SizedBox(height: 14),
                _buildFatLossTable(entries),
                const SizedBox(height: 14),
                _buildInchLossTable(entries),
                const SizedBox(height: 28),
              ]),
            ),
    );
  }

  Widget _tableCard(String title, Widget content, {String? subtitle}) => Container(
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: AdminPatientsPalette.sageBorder),
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Row(children: [
          Text(title, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: AdminPatientsPalette.forestGreen)),
          if (subtitle != null) ...[const SizedBox(width: 8), Text(subtitle, style: const TextStyle(fontSize: 12.5, color: AdminPatientsPalette.mutedText))],
        ]),
      ),
      const Divider(height: 1, color: AdminPatientsPalette.sageBorder),
      content,
    ]),
  );

  Widget _th(String text, {Color? color, TextAlign align = TextAlign.left}) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    child: Text(text, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: color ?? AdminPatientsPalette.forestGreen, letterSpacing: 0.6), textAlign: align),
  );

  Widget _td(String text, {bool bold = false, Color? color, TextAlign align = TextAlign.left}) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    child: Text(text, style: TextStyle(fontSize: 13, fontWeight: bold ? FontWeight.w800 : FontWeight.w500, color: color ?? AdminPatientsPalette.darkText), textAlign: align),
  );

  Widget _tdW(Widget w) => Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10), child: w);

  // ── Weight Progress table ────────────────────────────────────────────────

  Widget _buildWeightTable(List<dynamic> entries) => _tableCard(
    'Weight Progress',
    SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Table(
        defaultColumnWidth: const IntrinsicColumnWidth(),
        border: const TableBorder(horizontalInside: BorderSide(color: AdminPatientsPalette.sageBorder)),
        children: [
          TableRow(decoration: const BoxDecoration(color: AdminPatientsPalette.sageSoft), children: [
            _th('DATE'), _th('WEIGHT (KG)'), _th('BMI'), _th('BMR (KCAL)'), _th('CHANGE'),
          ]),
          ...entries.asMap().entries.map((e) {
            final prev = e.key > 0 ? entries[e.key - 1] : null;
            final row = e.value;
            return TableRow(children: [
              _td(_fmtDate(row), color: AdminPatientsPalette.mutedText),
              _tdW(Text('${row['weight'] ?? '—'} kg', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AdminPatientsPalette.darkText))),
              _td(row['bmi']?.toString() ?? '—'),
              _td(row['bmr']?.toString() ?? '—'),
              _tdW(_changeChip(row['weight'], prev?['weight'], 'kg')),
            ]);
          }),
        ],
      ),
    ),
  );

  // ── Fat Loss Progress table ──────────────────────────────────────────────

  Widget _buildFatLossTable(List<dynamic> entries) {
    if (!entries.any((e) => e['bodyFatPercent'] != null || e['muscleMass'] != null)) return const SizedBox.shrink();
    return _tableCard(
      'Fat Loss Progress',
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Table(
          defaultColumnWidth: const IntrinsicColumnWidth(),
          border: const TableBorder(horizontalInside: BorderSide(color: AdminPatientsPalette.sageBorder)),
          children: [
            TableRow(decoration: const BoxDecoration(color: AdminPatientsPalette.sageSoft), children: [
              _th('DATE'),
              _th('BODY FAT\n%'),
              _th('FAT\nCHANGE'),
              _th('MUSCLE MASS\n(KG)'),
              _th('MUSCLE\nCHANGE'),
              _th('VISCERAL\nFAT'),
            ]),
            ...entries.asMap().entries.map((e) {
              final prev = e.key > 0 ? entries[e.key - 1] : null;
              final row = e.value;
              return TableRow(children: [
                _td(_fmtDate(row), color: AdminPatientsPalette.mutedText),
                _tdW(Text(row['bodyFatPercent'] != null ? '${row['bodyFatPercent']}%' : '—',
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AdminPatientsPalette.danger))),
                _tdW(_changeChip(row['bodyFatPercent'], prev?['bodyFatPercent'], '%', lowerIsBetter: true)),
                _tdW(Text(row['muscleMass'] != null ? '${row['muscleMass']} kg' : '—',
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AdminPatientsPalette.forestGreen))),
                _tdW(_changeChip(row['muscleMass'], prev?['muscleMass'], 'kg')),
                _td(row['visceralFat']?.toString() ?? '—'),
              ]);
            }),
          ],
        ),
      ),
    );
  }

  // ── Inch Loss Tracking table ─────────────────────────────────────────────

  Widget _buildInchLossTable(List<dynamic> entries) {
    const mDefs = [
      {'label': 'Waist',  'key': 'waist'},
      {'label': 'Hip',    'key': 'hip'},
      {'label': 'Chest',  'key': 'chest'},
      {'label': 'Neck',   'key': 'neck'},
      {'label': 'Thigh',  'key': 'thigh'},
      {'label': 'Calf',   'key': 'calf'},
      {'label': 'MUAC',   'key': 'muac'},
    ];
    final hasAny = entries.any((e) => e['measurements'] is Map && (e['measurements'] as Map).isNotEmpty);
    if (!hasAny) return const SizedBox.shrink();

    final mRows = mDefs.where((d) => entries.any((e) => e['measurements']?[d['key']] != null)).toList();
    if (mRows.isEmpty) return const SizedBox.shrink();

    final dates = entries.map((e) => _fmtDate(e)).toList();

    Widget lostChip(double? lost) {
      if (lost == null) return const Text('—', style: TextStyle(color: AdminPatientsPalette.mutedText, fontSize: 12));
      if (lost.abs() < 0.5) return const Text('— 0 cm', style: TextStyle(fontSize: 11, color: AdminPatientsPalette.mutedText, fontWeight: FontWeight.w500));
      final good = lost < 0;
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(color: good ? AdminPatientsPalette.sageSoft : const Color(0xFFffe4e6), borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(good ? Icons.trending_down_rounded : Icons.trending_up_rounded, size: 11, color: good ? AdminPatientsPalette.forestGreen : AdminPatientsPalette.danger),
          const SizedBox(width: 2),
          Text('${lost.toStringAsFixed(0)} cm', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: good ? AdminPatientsPalette.forestGreen : AdminPatientsPalette.danger)),
        ]),
      );
    }

    return _tableCard(
      'Inch Loss Tracking',
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Table(
          defaultColumnWidth: const IntrinsicColumnWidth(),
          border: const TableBorder(horizontalInside: BorderSide(color: AdminPatientsPalette.sageBorder)),
          children: [
            TableRow(decoration: const BoxDecoration(color: AdminPatientsPalette.sageSoft), children: [
              _th('MEASUREMENT'),
              _th('START'),
              _th('CURRENT'),
              _th('TOTAL LOST', color: AdminPatientsPalette.forestGreen),
              ...dates.map((d) => _th(d)),
            ]),
            ...mRows.map((d) {
              final key = d['key']!;
              final vals = entries.map((e) => double.tryParse(e['measurements']?[key]?.toString() ?? '')).toList();
              final startV = vals.firstWhere((v) => v != null, orElse: () => null);
              final currV  = vals.reversed.firstWhere((v) => v != null, orElse: () => null);
              final total  = (startV != null && currV != null) ? currV - startV : null;
              return TableRow(children: [
                _td(d['label']!, bold: true, color: AdminPatientsPalette.darkText),
                _td(startV != null ? '${startV.toStringAsFixed(0)} cm' : '—', color: AdminPatientsPalette.mutedText),
                _tdW(Text(currV != null ? '${currV.toStringAsFixed(0)} cm' : '—',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AdminPatientsPalette.darkText))),
                _tdW(lostChip(total)),
                ...vals.map((v) => _td(v != null ? v.toStringAsFixed(0) : '—')),
              ]);
            }),
          ],
        ),
      ),
      subtitle: '— all values in cm',
    );
  }
}
