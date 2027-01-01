import 'package:flutter/material.dart';
import 'package:nutraite/core/brand/brand.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/constants/api_constants.dart';
import '../models/gym_class_model.dart';

class BookClassTab extends StatefulWidget {
  final VoidCallback onBooked;
  const BookClassTab({Key? key, required this.onBooked}) : super(key: key);

  @override
  State<BookClassTab> createState() => _BookClassTabState();
}

class _BookClassTabState extends State<BookClassTab> {
  bool _isLoading = true;
  String _error = '';
  List<GymClass> _allClasses = [];
  Set<String> _myEnrolledIds = {};

  // Search & Filters
  String _searchQuery = '';
  String _selectedDay = 'all';
  String _selectedDifficulty = 'all';
  String? _enrollingId;

  final List<String> _days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
  final List<String> _difficulties = ['all', 'Low', 'Medium', 'High'];

  static const _teal = Color(BrandHex.staff);

  @override
  void initState() {
    super.initState();
    _fetchData();
  }

  Future<void> _fetchData() async {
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
      setState(() => _error = 'Failed to load classes.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleBook(String classId, {bool fromModal = false}) async {
    setState(() => _enrollingId = classId);
    try {
      final res = await ApiService.post(ApiConstants.gymBookClass(classId));
      if (res.data['success'] == true) {
        if (fromModal && mounted && Navigator.canPop(context)) {
          Navigator.pop(context);
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Row(
              children: [
                Icon(Icons.check_circle_outline, color: Colors.white),
                SizedBox(width: 10),
                Text('Successfully booked class!'),
              ],
            ),
            backgroundColor: _teal,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        );
        widget.onBooked();
        _fetchData();
      } else {
        throw Exception(res.data['message'] ?? 'Failed to book class');
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error booking: ${e.toString().replaceAll('Exception: ', '')}'),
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

  void _showClassDetailModal(GymClass cls) {
    final capColor = _getCapacityColor(cls.enrolledMembersCount, cls.totalCapacity);

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
        padding: EdgeInsets.fromLTRB(24, 20, 24, MediaQuery.of(ctx).padding.bottom + 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(child: Container(width: 40, height: 5, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(10)))),
            const SizedBox(height: 20),
            Row(
              children: [
                Text(cls.iconEmoji, style: const TextStyle(fontSize: 48)),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(cls.className, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Color(BrandHex.staffDark))),
                      const SizedBox(height: 4),
                      Text('with ${cls.trainerName}', style: const TextStyle(fontSize: 14, color: Color(0xFF64748b))),
                    ],
                  ),
                ),
                Row(
                  children: [
                    const Icon(Icons.star_rounded, color: Colors.amber, size: 20),
                    const SizedBox(width: 4),
                    Text(cls.rating.toStringAsFixed(1), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                    const SizedBox(width: 2),
                    Text('(${cls.reviews})', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(BrandHex.staffTint), Color(BrandHex.staffTintStrong)]), borderRadius: BorderRadius.circular(16)),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _modalStat('Day', cls.daysFormatted),
                  _modalStat('Time', cls.startTime),
                  _modalStat('Duration', '${cls.duration} min'),
                  _modalStat('Location', cls.location),
                ],
              ),
            ),
            const SizedBox(height: 20),
            const Text('About This Class', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(BrandHex.staffDark))),
            const SizedBox(height: 8),
            Text(cls.description, style: const TextStyle(fontSize: 14, color: Color(0xFF475569), height: 1.5)),
            const SizedBox(height: 20),
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 2,
              childAspectRatio: 2.2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              children: [
                _detailTile('Focus Area', cls.focusArea, const Color(BrandHex.staffTint), _teal),
                _detailTile('Equipment', cls.equipment, const Color(BrandHex.staffTint), _teal),
                _detailTile('Intensity', cls.difficulty, Colors.amber.shade50, Colors.amber.shade700),
                _detailTile('Capacity', '${cls.enrolledMembersCount}/${cls.totalCapacity}', Colors.red.shade50, capColor),
              ],
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _enrollingId == cls.id || cls.isFull ? null : () => _handleBook(cls.id, fromModal: true),
                style: ElevatedButton.styleFrom(backgroundColor: _teal, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                icon: _enrollingId == cls.id ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) : const Icon(Icons.check_circle_outline, size: 20),
                label: Text(_enrollingId == cls.id ? 'Booking...' : (cls.isFull ? 'Class Full' : 'Book Now'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _modalStat(String label, String val) {
    return Column(
      children: [
        Text(label, style: const TextStyle(fontSize: 11, color: Color(0xFF64748b), fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Text(val, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(BrandHex.staffDark))),
      ],
    );
  }

  Widget _detailTile(String label, String value, Color bgColor, Color barColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(color: bgColor, borderRadius: BorderRadius.circular(16), border: Border(left: BorderSide(color: barColor, width: 4))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(label, style: const TextStyle(fontSize: 11, color: Color(0xFF64748b), fontWeight: FontWeight.w600)),
          const SizedBox(height: 2),
          Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(BrandHex.staffDark)), maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final available = _allClasses.where((cls) => !_myEnrolledIds.contains(cls.id)).toList();

    final filtered = available.where((cls) {
      final q = _searchQuery.toLowerCase();
      final matchSearch = cls.className.toLowerCase().contains(q) || cls.trainerName.toLowerCase().contains(q);
      final matchDay = _selectedDay == 'all' || cls.isScheduledForDay(_selectedDay);
      final matchDiff = _selectedDifficulty == 'all' || cls.difficulty.toLowerCase() == _selectedDifficulty.toLowerCase();
      return matchSearch && matchDay && matchDiff;
    }).toList();

    return _isLoading
        ? const Center(child: CircularProgressIndicator(color: _teal))
        : RefreshIndicator(
            onRefresh: _fetchData,
            color: _teal,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_error.isNotEmpty) ...[
                    Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: Colors.red.shade50, borderRadius: BorderRadius.circular(12)), child: Text(_error, style: TextStyle(color: Colors.red.shade800))),
                    const SizedBox(height: 16),
                  ],

                  // Search and filters box
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFe2e8f0)), boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 10, offset: const Offset(0, 4))]),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Search bar
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                          decoration: BoxDecoration(color: const Color(0xFFf8fafc), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFe2e8f0))),
                          child: Row(
                            children: [
                              const Icon(Icons.search_rounded, color: Color(0xFF94a3b8), size: 20),
                              const SizedBox(width: 10),
                              Expanded(
                                child: TextField(
                                  onChanged: (val) => setState(() => _searchQuery = val),
                                  style: const TextStyle(fontSize: 14),
                                  decoration: const InputDecoration(hintText: 'Search classes or trainers...', border: InputBorder.none, hintStyle: TextStyle(color: Color(0xFF94a3b8))),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        const Text('Day', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
                        const SizedBox(height: 8),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              _dayFilterBtn('All Days', 'all'),
                              ..._days.map((d) => _dayFilterBtn(d, d)).toList(),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        const Text('Difficulty', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
                        const SizedBox(height: 8),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: _difficulties.map((level) => _diffFilterBtn(level == 'all' ? 'All Levels' : level, level)).toList(),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  Row(
                    children: [
                      Text('Showing ', style: TextStyle(color: Colors.grey.shade600, fontSize: 14)),
                      Text('${filtered.length}', style: const TextStyle(color: _teal, fontSize: 14, fontWeight: FontWeight.bold)),
                      Text(' available classes', style: TextStyle(color: Colors.grey.shade600, fontSize: 14)),
                      if (_myEnrolledIds.isNotEmpty) ...[
                        Text(' • ', style: TextStyle(color: Colors.grey.shade400)),
                        Text('${_myEnrolledIds.length} already enrolled', style: const TextStyle(color: _teal, fontSize: 13, fontWeight: FontWeight.w600)),
                      ],
                    ],
                  ),

                  const SizedBox(height: 16),

                  if (filtered.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFe2e8f0))),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.search_off_rounded, size: 48, color: Colors.grey.shade300),
                          const SizedBox(height: 16),
                          const Text('No classes found', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
                          const SizedBox(height: 8),
                          const Text('Try adjusting your search query or difficulty filters.', style: TextStyle(fontSize: 13, color: Color(0xFF94a3b8))),
                        ],
                      ),
                    )
                  else
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 1, mainAxisSpacing: 16, childAspectRatio: 1.6),
                      itemCount: filtered.length,
                      itemBuilder: (ctx, idx) {
                        final cls = filtered[idx];
                        final capColor = _getCapacityColor(cls.enrolledMembersCount, cls.totalCapacity);
                        final isFull = cls.isFull;
                        final isEnrolling = _enrollingId == cls.id;

                        return InkWell(
                          onTap: () => _showClassDetailModal(cls),
                          borderRadius: BorderRadius.circular(20),
                          child: Container(
                            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border(left: const BorderSide(color: _teal, width: 6), top: BorderSide(color: Colors.grey.shade200), right: BorderSide(color: Colors.grey.shade200), bottom: BorderSide(color: Colors.grey.shade200)), boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 10, offset: const Offset(0, 4))]),
                            padding: const EdgeInsets.all(18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Row(
                                      children: [
                                        Text(cls.iconEmoji, style: const TextStyle(fontSize: 32)),
                                        const SizedBox(width: 12),
                                        Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(cls.className, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(BrandHex.staffDark))),
                                            const SizedBox(height: 2),
                                            Text('with ${cls.trainerName}', style: const TextStyle(fontSize: 13, color: Color(0xFF64748b))),
                                          ],
                                        ),
                                      ],
                                    ),
                                    Row(
                                      children: [
                                        const Icon(Icons.star_rounded, color: Colors.amber, size: 18),
                                        const SizedBox(width: 4),
                                        Text(cls.rating.toStringAsFixed(1), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                                      ],
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 16),
                                Row(
                                  children: [
                                    Icon(Icons.calendar_today, size: 14, color: Colors.grey.shade600),
                                    const SizedBox(width: 6),
                                    Text('${cls.daysFormatted} • ${cls.startTime}', style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    Icon(Icons.location_on_outlined, size: 14, color: Colors.grey.shade600),
                                    const SizedBox(width: 6),
                                    Text(cls.location, style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
                                    const SizedBox(width: 16),
                                    Icon(Icons.access_time_rounded, size: 14, color: Colors.grey.shade600),
                                    const SizedBox(width: 6),
                                    Text('${cls.duration} min', style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
                                  ],
                                ),
                                const Spacer(),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(Icons.people_outline_rounded, size: 14, color: capColor),
                                        const SizedBox(width: 6),
                                        Text('${cls.enrolledMembersCount}/${cls.totalCapacity}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: capColor)),
                                      ],
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(color: cls.difficulty == 'High' ? Colors.red.shade50 : (cls.difficulty == 'Medium' ? Colors.amber.shade50 : Colors.green.shade50), borderRadius: BorderRadius.circular(10)),
                                      child: Text(cls.difficulty, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: cls.difficulty == 'High' ? const Color(0xFFd62828) : (cls.difficulty == 'Medium' ? Colors.amber.shade800 : Colors.green.shade700))),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                SizedBox(
                                  width: double.infinity,
                                  child: ElevatedButton.icon(
                                    onPressed: isFull || isEnrolling ? null : () => _showClassDetailModal(cls),
                                    style: ElevatedButton.styleFrom(backgroundColor: _teal, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), padding: const EdgeInsets.symmetric(vertical: 10), elevation: 0),
                                    icon: const Icon(Icons.add_rounded, size: 18),
                                    label: const Text('View & Book', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
          );
  }

  Widget _dayFilterBtn(String label, String key) {
    final isSel = _selectedDay == key;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InkWell(
        onTap: () => setState(() => _selectedDay = key),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(color: isSel ? _teal : const Color(0xFFf1f5f9), borderRadius: BorderRadius.circular(12)),
          child: Text(key == 'all' ? label : key.substring(0, 3), style: TextStyle(color: isSel ? Colors.white : const Color(0xFF475569), fontWeight: isSel ? FontWeight.bold : FontWeight.w600, fontSize: 13)),
        ),
      ),
    );
  }

  Widget _diffFilterBtn(String label, String key) {
    final isSel = _selectedDifficulty == key;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InkWell(
        onTap: () => setState(() => _selectedDifficulty = key),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(color: isSel ? _teal : const Color(0xFFf1f5f9), borderRadius: BorderRadius.circular(12)),
          child: Text(label, style: TextStyle(color: isSel ? Colors.white : const Color(0xFF475569), fontWeight: isSel ? FontWeight.bold : FontWeight.w600, fontSize: 13)),
        ),
      ),
    );
  }
}
