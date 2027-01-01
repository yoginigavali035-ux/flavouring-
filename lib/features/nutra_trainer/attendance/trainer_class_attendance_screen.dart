import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:nutraite/core/services/api_service.dart';
import 'package:nutraite/core/constants/api_constants.dart';
import 'package:nutraite/features/nutra_trainer/trainer_navigation.dart';
import 'package:nutraite/features/nutra_trainer/trainer_bottom_nav.dart';
import 'package:nutraite/core/extensions/string_extension.dart';
import 'package:nutraite/core/providers/auth_provider.dart';
import 'package:provider/provider.dart';

class TrainerClassAttendanceScreen extends StatefulWidget {
  const TrainerClassAttendanceScreen({super.key});

  @override
  State<TrainerClassAttendanceScreen> createState() => _TrainerClassAttendanceScreenState();
}

class _TrainerClassAttendanceScreenState extends State<TrainerClassAttendanceScreen> {
  static const Color _teal = Color(BrandHex.staff);
  static const Color _tealLight = Color(BrandHex.staffTint);
  static const Color _slateDark = Color(0xFF0f172a);
  static const Color _slateGrey = Color(0xFF64748b);
  static const Color _borderCol = Color(0xFFe2e8f0);
  static const Color _absentRed = Color(0xFFd62828);
  static const Color _absentRedLight = Color(0xFFfef2f2);

  bool _isLoadingClasses = true;
  bool _isLoadingAttendance = false;
  bool _isLoadingHistory = false;
  bool _isPerformingAction = false;
  String? _markingMemberId;

  List<dynamic> _classes = [];
  String? _selectedClassId;
  DateTime _selectedDate = DateTime.now();

  dynamic _attendanceSession; // holds session details and member list
  List<dynamic> _history = [];
  String _currentView = 'mark'; // 'mark' or 'history'

  @override
  void initState() {
    super.initState();
    _fetchClasses();
  }

  // Fetch all available gym classes
  Future<void> _fetchClasses() async {
    setState(() => _isLoadingClasses = true);
    try {
      final res = await ApiService.get(ApiConstants.gymClasses);
      if (res.data['success'] == true && res.data['data'] is List) {
        setState(() {
          _classes = List<dynamic>.from(res.data['data']);
          if (_classes.isNotEmpty) {
            _selectedClassId = _classes.first['_id']?.toString();
          }
        });
        if (_selectedClassId != null) {
          _fetchAttendance();
        }
      } else {
        setState(() => _classes = []);
      }
    } catch (e) {
      _showSnackBar('Failed to load classes', isError: true);
    } finally {
      setState(() => _isLoadingClasses = false);
    }
  }

  // Fetch or create attendance session for class & date
  Future<void> _fetchAttendance() async {
    if (_selectedClassId == null) return;
    setState(() => _isLoadingAttendance = true);
    try {
      final dateStr = DateFormat('yyyy-MM-dd').format(_selectedDate);
      final res = await ApiService.post(
        ApiConstants.gymClassSession,
        data: {
          'classId': _selectedClassId,
          'sessionDate': dateStr,
        },
      );
      if (res.data['success'] == true) {
        setState(() {
          _attendanceSession = res.data['data'];
        });
      } else {
        _showSnackBar(res.data['message'] ?? 'Failed to load attendance session', isError: true);
      }
    } catch (e) {
      _showSnackBar('Failed to fetch attendance details', isError: true);
    } finally {
      setState(() => _isLoadingAttendance = false);
    }
  }

  // Fetch history for selected class
  Future<void> _fetchHistory() async {
    if (_selectedClassId == null) return;
    setState(() => _isLoadingHistory = true);
    try {
      final res = await ApiService.get(ApiConstants.gymClassHistory(_selectedClassId!));
      if (res.data['success'] == true && res.data['data'] is List) {
        setState(() {
          _history = List<dynamic>.from(res.data['data']);
        });
      } else {
        setState(() => _history = []);
      }
    } catch (e) {
      _showSnackBar('Failed to fetch history log', isError: true);
    } finally {
      setState(() => _isLoadingHistory = false);
    }
  }

  // Toggle/Mark attendance for single member
  Future<void> _markMemberAttendance(String memberId, String status) async {
    if (_attendanceSession == null) return;
    setState(() {
      _markingMemberId = memberId;
    });

    try {
      final recordId = _attendanceSession['_id']?.toString();
      final res = await ApiService.put(
        ApiConstants.gymClassMark,
        data: {
          'recordId': recordId,
          'memberId': memberId,
          'status': status,
        },
      );

      if (res.data['success'] == true) {
        setState(() {
          _attendanceSession = res.data['data'];
        });
        _showSnackBar('Marked $status successfully', isError: false);
      } else {
        _showSnackBar(res.data['message'] ?? 'Failed to update attendance', isError: true);
      }
    } catch (e) {
      _showSnackBar('Error while updating attendance status', isError: true);
    } finally {
      setState(() {
        _markingMemberId = null;
      });
    }
  }

  // Bulk actions - Mark all as Present/Absent
  Future<void> _bulkMarkAttendance(String status) async {
    if (_attendanceSession == null) return;
    final List<dynamic> attendanceList = _attendanceSession['attendance'] ?? [];
    if (attendanceList.isEmpty) return;

    setState(() => _isPerformingAction = true);

    try {
      final recordId = _attendanceSession['_id']?.toString();
      // map all members to selected status
      final attendanceData = attendanceList.map((a) => {
        'memberId': a['memberId']?.toString(),
        'status': status,
      }).toList();

      final res = await ApiService.put(
        ApiConstants.gymClassBulkMark,
        data: {
          'recordId': recordId,
          'attendanceData': attendanceData,
        },
      );

      if (res.data['success'] == true) {
        setState(() {
          _attendanceSession = res.data['data'];
        });
        _showSnackBar('Bulk marked all as $status', isError: false);
      } else {
        _showSnackBar(res.data['message'] ?? 'Bulk mark failed', isError: true);
      }
    } catch (e) {
      _showSnackBar('Failed to perform bulk marking action', isError: true);
    } finally {
      setState(() => _isPerformingAction = false);
    }
  }

  void _showSnackBar(String message, {required bool isError}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.white, fontSize: 13),
        ),
        backgroundColor: isError ? _absentRed : _teal,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _selectDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 30)),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: _teal,
              onPrimary: Colors.white,
              onSurface: _slateDark,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null && picked != _selectedDate) {
      setState(() {
        _selectedDate = picked;
      });
      _fetchAttendance();
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    final gymClass = _classes.firstWhere(
      (c) => c['_id']?.toString() == _selectedClassId,
      orElse: () => null,
    );

    return Scaffold(
      backgroundColor: const Color(0xFFf8fafc),
      drawer: const NutraTrainerDrawer(currentRoute: 'ClassAttendance'),
      bottomNavigationBar: const TrainerBottomNav(activeIndex: 3),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        iconTheme: IconThemeData(color: _slateDark),
        title: Text('Class Attendance'.t,
          style: TextStyle(color: _slateDark, fontWeight: FontWeight.bold, fontSize: 18),
        ),
      ),
      body: _isLoadingClasses
          ? const Center(child: CircularProgressIndicator(color: _teal))
          : RefreshIndicator(
              onRefresh: () async {
                await _fetchClasses();
                if (_currentView == 'history') {
                  await _fetchHistory();
                }
              },
              color: _teal,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // --- Selection & View Control Panel ---
                    _buildFilterCard(),
                    const SizedBox(height: 20),

                    // --- Content Area ---
                    _currentView == 'mark'
                        ? _buildMarkAttendanceView(gymClass)
                        : _buildHistoryView(),
                  ],
                ),
              ),
            ),
    );
  }

  // Filter selection panel (Dropdown, Date picker, View toggler)
  Widget _buildFilterCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _borderCol),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          )
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Select Class Dropdown
          const Text(
            'SELECT CLASS',
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: _slateGrey, letterSpacing: 0.8),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: const Color(0xFFf8fafc),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _borderCol),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _selectedClassId,
                hint: const Text('Choose a class', style: TextStyle(color: _slateGrey, fontSize: 13)),
                isExpanded: true,
                icon: const Icon(Icons.arrow_drop_down_rounded, color: _teal),
                style: const TextStyle(color: _slateDark, fontSize: 13, fontWeight: FontWeight.bold),
                onChanged: (val) {
                  setState(() {
                    _selectedClassId = val;
                  });
                  _fetchAttendance();
                  if (_currentView == 'history') {
                    _fetchHistory();
                  }
                },
                items: _classes.map<DropdownMenuItem<String>>((c) {
                  final className = c['className']?.toString() ?? 'Class';
                  final trainerName = c['trainerName']?.toString() ?? 'Trainer';
                  return DropdownMenuItem<String>(
                    value: c['_id']?.toString(),
                    child: Text('$className ($trainerName)', overflow: TextOverflow.ellipsis),
                  );
                }).toList(),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Date Picker & Tab Selector Row
          Row(
            children: [
              // Date picker selector
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'SESSION DATE',
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: _slateGrey, letterSpacing: 0.8),
                    ),
                    const SizedBox(height: 6),
                    InkWell(
                      onTap: _selectDate,
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFf8fafc),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: _borderCol),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.calendar_month_rounded, color: _teal, size: 16),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                DateFormat('yyyy-MM-dd').format(_selectedDate),
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: _slateDark),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),

              // Mode toggle buttons
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'VIEW TYPE',
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: _slateGrey, letterSpacing: 0.8),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      height: 42,
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: const Color(0xFFf1f5f9),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              onTap: () {
                                setState(() => _currentView = 'mark');
                              },
                              borderRadius: BorderRadius.circular(9),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 150),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: _currentView == 'mark' ? _teal : Colors.transparent,
                                  borderRadius: BorderRadius.circular(9),
                                  boxShadow: _currentView == 'mark'
                                      ? [
                                          BoxShadow(
                                            color: _teal.withValues(alpha: 0.2),
                                            blurRadius: 4,
                                            offset: const Offset(0, 2),
                                          )
                                        ]
                                      : null,
                                ),
                                child: Text(
                                  'Mark',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: _currentView == 'mark' ? Colors.white : _slateGrey,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: InkWell(
                              onTap: () {
                                setState(() => _currentView = 'history');
                                _fetchHistory();
                              },
                              borderRadius: BorderRadius.circular(9),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 150),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: _currentView == 'history' ? _teal : Colors.transparent,
                                  borderRadius: BorderRadius.circular(9),
                                  boxShadow: _currentView == 'history'
                                      ? [
                                          BoxShadow(
                                            color: _teal.withValues(alpha: 0.2),
                                            blurRadius: 4,
                                            offset: const Offset(0, 2),
                                          )
                                        ]
                                      : null,
                                ),
                                child: Text(
                                  'History',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: _currentView == 'history' ? Colors.white : _slateGrey,
                                  ),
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
            ],
          ),
        ],
      ),
    );
  }

  // MARK ATTENDANCE VIEW
  Widget _buildMarkAttendanceView(dynamic gymClass) {
    if (_selectedClassId == null) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _borderCol),
        ),
        child: Column(
          children: [
            Icon(Icons.info_outline_rounded, size: 48, color: Colors.amber),
            SizedBox(height: 12),
            Text(
              'No Classes Available',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: _slateDark),
            ),
            SizedBox(height: 4),
            Text('Please select or setup classes to manage attendance.'.t,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: _slateGrey),
            ),
          ],
        ),
      );
    }

    if (_isLoadingAttendance) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 40),
        child: Center(child: CircularProgressIndicator(color: _teal)),
      );
    }

    if (_attendanceSession == null) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _borderCol),
        ),
        child: Column(
          children: [
            Icon(Icons.event_note_rounded, size: 48, color: _slateGrey),
            SizedBox(height: 12),
            Text(
              'Load Class & Date',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: _slateDark),
            ),
            SizedBox(height: 4),
            Text('Select a class and date to fetch or initialize session attendance.'.t,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: _slateGrey),
            ),
          ],
        ),
      );
    }

    final List<dynamic> attendanceList = _attendanceSession['attendance'] ?? [];
    final totalEnrolled = _attendanceSession['totalEnrolled'] ?? attendanceList.length;
    final presentCount = attendanceList.where((a) => a['status'] == 'present').length;
    final absentCount = attendanceList.where((a) => a['status'] == 'absent').length;
    final unmarkedCount = attendanceList.where((a) => a['status'] == null || a['status'] == '').length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Session Title & Metrics banner
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _borderCol),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                gymClass?['className']?.toString() ?? 'Gym Class',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: _slateDark),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  const Icon(Icons.person_outline_rounded, size: 14, color: _slateGrey),
                  const SizedBox(width: 4),
                  Text(
                    'Coach: ${gymClass?['trainerName'] ?? "N/A"}',
                    style: const TextStyle(fontSize: 12, color: _slateGrey, fontWeight: FontWeight.w500),
                  ),
                  const SizedBox(width: 10),
                  const Icon(Icons.calendar_month_rounded, size: 14, color: _slateGrey),
                  const SizedBox(width: 4),
                  Text(
                    DateFormat('MMM dd, yyyy').format(_selectedDate),
                    style: const TextStyle(fontSize: 12, color: _slateGrey, fontWeight: FontWeight.w500),
                  ),
                ],
              ),
              const Divider(height: 24, color: _borderCol),

              // Metrics Row
              Row(
                children: [
                  Expanded(
                    child: _buildMetricItem(
                      icon: Icons.group_rounded,
                      label: 'Enrolled',
                      value: totalEnrolled.toString(),
                      valueColor: _slateDark,
                    ),
                  ),
                  _buildMetricDivider(),
                  Expanded(
                    child: _buildMetricItem(
                      icon: Icons.check_circle_rounded,
                      label: 'Present',
                      value: presentCount.toString(),
                      valueColor: _teal,
                    ),
                  ),
                  _buildMetricDivider(),
                  Expanded(
                    child: _buildMetricItem(
                      icon: Icons.cancel_rounded,
                      label: 'Absent',
                      value: absentCount.toString(),
                      valueColor: _absentRed,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Bulk actions
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: (_isPerformingAction || unmarkedCount == 0)
                    ? null
                    : () => _bulkMarkAttendance('present'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _teal,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  elevation: 0,
                  disabledBackgroundColor: _teal.withValues(alpha: 0.4),
                  disabledForegroundColor: Colors.white.withValues(alpha: 0.7),
                ),
                icon: _isPerformingAction
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : const Icon(Icons.check_circle_outline_rounded, size: 16),
                label: Text(
                  'All Present ($unmarkedCount)',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ElevatedButton.icon(
                onPressed: (_isPerformingAction || unmarkedCount == 0)
                    ? null
                    : () => _bulkMarkAttendance('absent'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _absentRed,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  elevation: 0,
                  disabledBackgroundColor: _absentRed.withValues(alpha: 0.4),
                  disabledForegroundColor: Colors.white.withValues(alpha: 0.7),
                ),
                icon: _isPerformingAction
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : const Icon(Icons.cancel_outlined, size: 16),
                label: Text(
                  'All Absent ($unmarkedCount)',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
        SizedBox(height: 20),

        // Member attendance card list
        Text('MEMBERS CLASS LIST'.t,
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: _slateGrey, letterSpacing: 0.8),
        ),
        const SizedBox(height: 10),

        attendanceList.isEmpty
            ? Container(
                padding: EdgeInsets.symmetric(vertical: 30),
                alignment: Alignment.center,
                child: Text('No members enrolled in this class.'.t, style: TextStyle(color: _slateGrey, fontSize: 13)),
              )
            : ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: attendanceList.length,
                itemBuilder: (context, index) {
                  final member = attendanceList[index];
                  final memberId = member['memberId']?.toString() ?? '';
                  final name = member['memberName']?.toString() ?? 'Member';
                  final status = member['status']?.toString();
                  final markedAt = member['markedAt']?.toString();

                  final isPresent = status == 'present';
                  final isAbsent = status == 'absent';

                  Color cardBorderCol = _borderCol;
                  Color cardBg = Colors.white;

                  if (isPresent) {
                    cardBorderCol = _teal.withValues(alpha: 0.3);
                    cardBg = _tealLight;
                  } else if (isAbsent) {
                    cardBorderCol = _absentRed.withValues(alpha: 0.3);
                    cardBg = _absentRedLight;
                  }

                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: cardBorderCol, width: 1.5),
                    ),
                    child: Row(
                      children: [
                        // Member icon / avatar
                        CircleAvatar(
                          radius: 18,
                          backgroundColor: isPresent
                              ? _teal
                              : isAbsent
                                  ? _absentRed
                                  : const Color(0xFFf1f5f9),
                          child: Text(
                            name.isNotEmpty ? name[0].toUpperCase() : 'M',
                            style: TextStyle(
                              color: isPresent || isAbsent ? Colors.white : _slateGrey,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),

                        // Member details
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                style: const TextStyle(fontWeight: FontWeight.bold, color: _slateDark, fontSize: 13),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (markedAt != null && markedAt.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Text(
                                    'Marked: ${_formatMarkedTime(markedAt)}',
                                    style: const TextStyle(color: _slateGrey, fontSize: 10),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),

                        // Action Toggles
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Present Button
                            IconButton(
                              onPressed: _markingMemberId == memberId
                                  ? null
                                  : () => _markMemberAttendance(memberId, 'present'),
                              icon: _markingMemberId == memberId && isPresent
                                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: _teal, strokeWidth: 2))
                                  : Icon(
                                      Icons.check_circle_rounded,
                                      color: isPresent ? _teal : const Color(0xFFcbd5e1),
                                      size: 24,
                                    ),
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                            ),
                            const SizedBox(width: 8),

                            // Absent Button
                            IconButton(
                              onPressed: _markingMemberId == memberId
                                  ? null
                                  : () => _markMemberAttendance(memberId, 'absent'),
                              icon: _markingMemberId == memberId && isAbsent
                                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: _absentRed, strokeWidth: 2))
                                  : Icon(
                                      Icons.cancel_rounded,
                                      color: isAbsent ? _absentRed : const Color(0xFFcbd5e1),
                                      size: 24,
                                    ),
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                            ),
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

  // HISTORY LOGS VIEW
  Widget _buildHistoryView() {
    if (_selectedClassId == null) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _borderCol),
        ),
        child: Column(
          children: [
            Icon(Icons.info_outline_rounded, size: 48, color: Colors.amber),
            SizedBox(height: 12),
            Text(
              'Select Class',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: _slateDark),
            ),
            SizedBox(height: 4),
            Text('Select a class above to view the attendance log history.'.t,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: _slateGrey),
            ),
          ],
        ),
      );
    }

    if (_isLoadingHistory) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 40),
        child: Center(child: CircularProgressIndicator(color: _teal)),
      );
    }

    if (_history.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _borderCol),
        ),
        child: Column(
          children: [
            Icon(Icons.history_toggle_off_rounded, size: 48, color: _slateGrey),
            SizedBox(height: 12),
            Text(
              'No History Found',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: _slateDark),
            ),
            SizedBox(height: 4),
            Text('There are no past session attendance logs recorded for this class.'.t,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: _slateGrey),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('ATTENDANCE LOGS HISTORY'.t,
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: _slateGrey, letterSpacing: 0.8),
        ),
        const SizedBox(height: 10),
        ListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: _history.length,
          itemBuilder: (context, index) {
            final record = _history[index];
            final sessionDateRaw = record['sessionDate']?.toString() ?? '';
            final sessionTime = record['sessionTime']?.toString();
            final List<dynamic> list = record['attendance'] ?? [];

            DateTime? sDate;
            try {
              sDate = DateTime.parse(sessionDateRaw);
            } catch (_) {}

            final dateTitle = sDate != null
                ? DateFormat('EEEE, MMM d, yyyy').format(sDate)
                : sessionDateRaw;

            final total = list.length;
            final present = list.where((a) => a['status'] == 'present').length;
            final percentage = total > 0 ? ((present / total) * 100).round() : 0;

            return InkWell(
              onTap: () => _showHistoryDetailDialog(dateTitle, list),
              borderRadius: BorderRadius.circular(16),
              child: Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: _borderCol),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.02),
                      blurRadius: 6,
                      offset: const Offset(0, 3),
                    )
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header: date & ratio
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                dateTitle,
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: _slateDark),
                              ),
                              if (sessionTime != null && sessionTime.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Text(
                                    sessionTime,
                                    style: const TextStyle(color: _slateGrey, fontSize: 11),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),

                        // Pill info
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: percentage >= 75
                                ? _tealLight
                                : percentage >= 40
                                    ? const Color(0xFFfffbeb)
                                    : _absentRedLight,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: percentage >= 75
                                  ? _teal.withValues(alpha: 0.2)
                                  : percentage >= 40
                                      ? Colors.amber.withValues(alpha: 0.2)
                                      : _absentRed.withValues(alpha: 0.2),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.check_circle_rounded,
                                size: 12,
                                color: percentage >= 75
                                    ? _teal
                                    : percentage >= 40
                                        ? Colors.amber
                                        : _absentRed,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '$percentage%',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: percentage >= 75
                                      ? _teal
                                      : percentage >= 40
                                          ? Colors.amber[800]
                                          : _absentRed,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 20, color: _borderCol),

                    // Attendance short list (slice 3)
                    ...list.take(3).map((a) {
                      final name = a['memberName']?.toString() ?? 'Member';
                      final status = a['status']?.toString() ?? 'unmarked';
                      final isPresent = status == 'present';
                      final isAbsent = status == 'absent';

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Row(
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isPresent
                                    ? _teal
                                    : isAbsent
                                        ? _absentRed
                                        : _slateGrey,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                name,
                                style: const TextStyle(fontSize: 12, color: _slateDark),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Text(
                              status.toUpperCase(),
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                                color: isPresent
                                    ? _teal
                                    : isAbsent
                                        ? _absentRed
                                        : _slateGrey,
                              ),
                            ),
                          ],
                        ),
                      );
                    }),

                    if (total > 3)
                      Padding(
                        padding: EdgeInsets.only(top: 4, left: 14),
                        child: Text('+ ${total - 3} more members'.t,
                          style: const TextStyle(fontSize: 11, color: _slateGrey, fontWeight: FontWeight.w500),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  void _showHistoryDetailDialog(String dateTitle, List<dynamic> list) {
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: Text(
            'Session: $dateTitle',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: _slateDark),
          ),
          contentPadding: const EdgeInsets.symmetric(vertical: 10, horizontal: 20),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          content: SizedBox(
            width: double.maxFinite,
            height: 300,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: list.length,
              itemBuilder: (context, idx) {
                final member = list[idx];
                final name = member['memberName']?.toString() ?? 'Member';
                final status = member['status']?.toString() ?? 'unmarked';
                final isPresent = status == 'present';
                final isAbsent = status == 'absent';

                return Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: isPresent
                        ? _tealLight
                        : isAbsent
                            ? _absentRedLight
                            : const Color(0xFFf8fafc),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isPresent
                          ? _teal.withValues(alpha: 0.1)
                          : isAbsent
                              ? _absentRed.withValues(alpha: 0.1)
                              : _borderCol,
                    ),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 12,
                        backgroundColor: isPresent
                            ? _teal
                            : isAbsent
                                ? _absentRed
                                : const Color(0xFFcbd5e1),
                        child: Text(
                          name.isNotEmpty ? name[0].toUpperCase() : 'M',
                          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.white),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          name,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _slateDark),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: isPresent
                              ? _teal
                              : isAbsent
                                  ? _absentRed
                                  : _slateGrey,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          status.toUpperCase(),
                          style: const TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close', style: TextStyle(color: _teal, fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );
  }

  // Metric stat card widget
  Widget _buildMetricItem({
    required IconData icon,
    required String label,
    required String value,
    required Color valueColor,
  }) {
    return Column(
      children: [
        Icon(icon, size: 20, color: valueColor.withValues(alpha: 0.8)),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: valueColor),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(fontSize: 10, color: _slateGrey, fontWeight: FontWeight.w500),
        ),
      ],
    );
  }

  Widget _buildMetricDivider() {
    return Container(
      height: 30,
      width: 1,
      color: _borderCol,
    );
  }

  String _formatMarkedTime(String isoString) {
    try {
      final dateTime = DateTime.parse(isoString).toLocal();
      return DateFormat('hh:mm a').format(dateTime);
    } catch (_) {
      return '';
    }
  }
}
