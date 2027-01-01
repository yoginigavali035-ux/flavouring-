import 'package:flutter/material.dart';
import 'package:nutraite/core/brand/brand.dart';
import 'package:intl/intl.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/constants/api_constants.dart';
import '../models/gym_class_model.dart';

class ClassScheduleTab extends StatefulWidget {
  final VoidCallback onBooked;
  const ClassScheduleTab({Key? key, required this.onBooked}) : super(key: key);

  @override
  State<ClassScheduleTab> createState() => _ClassScheduleTabState();
}

class _ClassScheduleTabState extends State<ClassScheduleTab> {
  bool _isLoading = true;
  String _error = '';
  List<GymClass> _allClasses = [];
  Set<String> _myEnrolledIds = {};

  final List<String> _days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
  late String _selectedDay;
  String? _enrollingId;

  static const _teal = Color(BrandHex.staff);

  @override
  void initState() {
    super.initState();
    final todayWeekday = DateTime.now().weekday; // 1=Mon .. 7=Sun
    _selectedDay = _days[todayWeekday - 1];
    _fetchSchedule();
  }

  Future<void> _fetchSchedule() async {
    setState(() { _isLoading = true; _error = ''; });
    try {
      final results = await Future.wait([
        ApiService.get(ApiConstants.gymClasses).catchError((_) => null),
        ApiService.get(ApiConstants.gymMyClasses).catchError((_) => null),
      ]);

      final schedRes = results[0];
      final myRes = results[1];

      List<GymClass> classes = [];
      if (schedRes?.data != null && schedRes!.data['success'] == true) {
        final rawList = schedRes.data['data'] is List ? schedRes.data['data'] : [];
        classes = (rawList as List).map((e) => GymClass.fromJson(e)).toList();
      }

      Set<String> myIds = {};
      if (myRes?.data != null && myRes!.data['success'] == true) {
        final rawMy = myRes.data['data'] is List ? myRes.data['data'] : [];
        for (var item in rawMy) {
          final id = item['_id']?.toString() ?? item['id']?.toString();
          if (id != null) myIds.add(id);
        }
      }

      setState(() {
        _allClasses = classes;
        _myEnrolledIds = myIds;
      });
    } catch (e) {
      setState(() => _error = 'Failed to load class schedule.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleEnroll(String classId) async {
    setState(() => _enrollingId = classId);
    try {
      final res = await ApiService.post(ApiConstants.gymBookClass(classId));
      if (res.data['success'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Row(
              children: [
                Icon(Icons.check_circle_outline, color: Colors.white),
                SizedBox(width: 10),
                Text('Successfully enrolled! Check My Classes.'),
              ],
            ),
            backgroundColor: _teal,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        );
        widget.onBooked();
        _fetchSchedule();
      } else {
        throw Exception(res.data['message'] ?? 'Failed to enroll');
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error enrolling: ${e.toString().replaceAll('Exception: ', '')}'),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _enrollingId = null);
    }
  }

  Color _getCapacityColor(int enrolled, int total) {
    if (total == 0) return Colors.grey;
    final pct = (enrolled / total) * 100;
    if (pct >= 90) return const Color(0xFFd62828);
    if (pct >= 70) return Colors.amber.shade700;
    return Colors.green.shade600;
  }

  @override
  Widget build(BuildContext context) {
    final filteredClasses = _allClasses.where((cls) => cls.isScheduledForDay(_selectedDay)).toList();

    return _isLoading
        ? const Center(child: CircularProgressIndicator(color: _teal))
        : RefreshIndicator(
            onRefresh: _fetchSchedule,
            color: _teal,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_error.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: Colors.red.shade50, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.red.shade200)),
                      child: Text(_error, style: TextStyle(color: Colors.red.shade800)),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // Header card with day selection
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFe2e8f0)),
                      boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 10, offset: const Offset(0, 4))],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Class Schedule', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(BrandHex.staffDark))),
                                const SizedBox(height: 2),
                                Text(DateFormat('MMMM yyyy').format(DateTime.now()), style: const TextStyle(fontSize: 13, color: Color(0xFF64748b))),
                              ],
                            ),
                            TextButton.icon(
                              onPressed: _fetchSchedule,
                              icon: const Icon(Icons.refresh_rounded, size: 16, color: _teal),
                              label: const Text('Refresh', style: TextStyle(color: _teal, fontSize: 13, fontWeight: FontWeight.w600)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: _days.map((day) {
                              final isSelected = day == _selectedDay;
                              final isToday = day == _days[DateTime.now().weekday - 1];

                              return Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: InkWell(
                                  onTap: () => setState(() => _selectedDay = day),
                                  borderRadius: BorderRadius.circular(12),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                    decoration: BoxDecoration(
                                      color: isSelected ? _teal : const Color(0xFFf1f5f9),
                                      borderRadius: BorderRadius.circular(12),
                                      boxShadow: isSelected ? [BoxShadow(color: _teal.withOpacity(0.3), blurRadius: 8, offset: const Offset(0, 2))] : null,
                                    ),
                                    child: Stack(
                                      clipBehavior: Clip.none,
                                      children: [
                                        Text(
                                          day.substring(0, 3),
                                          style: TextStyle(
                                            color: isSelected ? Colors.white : const Color(0xFF475569),
                                            fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                                            fontSize: 14,
                                          ),
                                        ),
                                        if (isToday)
                                          Positioned(
                                            top: -6, right: -10,
                                            child: Container(
                                              width: 8, height: 8,
                                              decoration: const BoxDecoration(color: Colors.amber, shape: BoxShape.circle),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Classes list
                  if (filteredClasses.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0xFFe2e8f0)),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.calendar_today_outlined, size: 48, color: Colors.grey.shade300),
                          const SizedBox(height: 16),
                          Text('No classes scheduled for $_selectedDay', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
                          const SizedBox(height: 8),
                          Text(_allClasses.isEmpty ? 'No classes have been added yet.' : 'Try selecting another day from the list above.', style: const TextStyle(fontSize: 13, color: Color(0xFF94a3b8))),
                        ],
                      ),
                    )
                  else
                    ListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: filteredClasses.length,
                      itemBuilder: (ctx, idx) {
                        final cls = filteredClasses[idx];
                        final isEnrolled = _myEnrolledIds.contains(cls.id);
                        final isFull = cls.isFull;
                        final isEnrolling = _enrollingId == cls.id;
                        final capColor = _getCapacityColor(cls.enrolledMembersCount, cls.totalCapacity);

                        return Container(
                          margin: const EdgeInsets.only(bottom: 16),
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: const Color(0xFFe2e8f0)),
                            boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 10, offset: const Offset(0, 4))],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Top row
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(cls.iconEmoji, style: const TextStyle(fontSize: 32)),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(cls.className, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(BrandHex.staffDark))),
                                        const SizedBox(height: 2),
                                        Text('👨‍🏫 ${cls.trainerName}', style: const TextStyle(fontSize: 13, color: Color(0xFF64748b))),
                                      ],
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                    decoration: BoxDecoration(
                                      color: isEnrolled ? const Color(BrandHex.staffTint) : (isFull ? Colors.red.shade50 : Colors.green.shade50),
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(color: isEnrolled ? _teal.withOpacity(0.3) : (isFull ? Colors.red.shade200 : Colors.green.shade200)),
                                    ),
                                    child: Text(
                                      isEnrolled ? '✓ Enrolled' : (isFull ? 'Full' : 'Open'),
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: isEnrolled ? _teal : (isFull ? const Color(0xFFd62828) : Colors.green.shade700),
                                      ),
                                    ),
                                  ),
                                ],
                              ),

                              if (cls.description.isNotEmpty) ...[
                                const SizedBox(height: 14),
                                Text(cls.description, style: const TextStyle(fontSize: 13, color: Color(0xFF64748b), height: 1.4)),
                              ],

                              const SizedBox(height: 16),

                              // Info grid
                              Row(
                                children: [
                                  Expanded(
                                    child: Row(
                                      children: [
                                        const Icon(Icons.access_time_rounded, size: 16, color: _teal),
                                        const SizedBox(width: 6),
                                        Expanded(child: Text('${cls.startTime} – ${cls.endTime}', style: const TextStyle(fontSize: 12, color: Color(0xFF334155)))),
                                      ],
                                    ),
                                  ),
                                  Expanded(
                                    child: Row(
                                      children: [
                                        const Icon(Icons.location_on_outlined, size: 16, color: _teal),
                                        const SizedBox(width: 6),
                                        Expanded(child: Text(cls.location, style: const TextStyle(fontSize: 12, color: Color(0xFF334155)), maxLines: 1, overflow: TextOverflow.ellipsis)),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Icon(Icons.people_outline_rounded, size: 16, color: capColor),
                                  const SizedBox(width: 6),
                                  Text('${cls.enrolledMembersCount}/${cls.totalCapacity} enrolled', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: capColor)),
                                ],
                              ),

                              const SizedBox(height: 14),

                              // Capacity progress bar
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: LinearProgressIndicator(
                                  value: cls.totalCapacity > 0 ? (cls.enrolledMembersCount / cls.totalCapacity).clamp(0.0, 1.0) : 0,
                                  minHeight: 6,
                                  backgroundColor: const Color(0xFFf1f5f9),
                                  color: capColor,
                                ),
                              ),

                              const SizedBox(height: 16),

                              // Enroll button
                              Align(
                                alignment: Alignment.centerRight,
                                child: ElevatedButton.icon(
                                  onPressed: (isEnrolled || isFull || isEnrolling) ? null : () => _handleEnroll(cls.id),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: isEnrolled ? const Color(BrandHex.staffTint) : _teal,
                                    foregroundColor: isEnrolled ? _teal : Colors.white,
                                    elevation: isEnrolled ? 0 : 2,
                                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      side: isEnrolled ? BorderSide(color: _teal.withOpacity(0.3)) : BorderSide.none,
                                    ),
                                  ),
                                  icon: isEnrolling
                                      ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                                      : Icon(isEnrolled ? Icons.check_circle_rounded : (isFull ? Icons.block_rounded : Icons.person_add_alt_1_rounded), size: 18),
                                  label: Text(
                                    isEnrolling ? 'Enrolling...' : (isEnrolled ? 'Enrolled' : (isFull ? 'Class Full' : 'Enroll Now')),
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
          );
  }
}
