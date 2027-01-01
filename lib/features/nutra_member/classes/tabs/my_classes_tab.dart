import 'package:flutter/material.dart';
import 'package:nutraite/core/brand/brand.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/constants/api_constants.dart';
import '../models/gym_class_model.dart';

class MyClassesTab extends StatefulWidget {
  final VoidCallback onBrowseSchedule;
  const MyClassesTab({Key? key, required this.onBrowseSchedule}) : super(key: key);

  @override
  State<MyClassesTab> createState() => _MyClassesTabState();
}

class _MyClassesTabState extends State<MyClassesTab> {
  bool _isLoading = true;
  String _error = '';
  List<GymClass> _myClasses = [];
  String _filter = 'all'; // all, today, upcoming, past

  static const _teal = Color(BrandHex.staff);

  @override
  void initState() {
    super.initState();
    _fetchMyClasses();
  }

  Future<void> _fetchMyClasses() async {
    setState(() { _isLoading = true; _error = ''; });
    try {
      final res = await ApiService.get(ApiConstants.gymMyClasses);
      if (res.data['success'] == true) {
        final rawList = res.data['data'] is List ? res.data['data'] : [];
        setState(() {
          _myClasses = (rawList as List).map((e) => GymClass.fromJson(e)).toList();
        });
      } else {
        throw Exception(res.data['message'] ?? 'Failed to load enrolled classes.');
      }
    } catch (e) {
      setState(() => _error = 'Failed to load your enrolled classes.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showClassDetailModal(GymClass cls) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: EdgeInsets.fromLTRB(24, 20, 24, MediaQuery.of(ctx).padding.bottom + 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(width: 40, height: 5, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(10))),
            ),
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
                      Text('👨‍🏫 ${cls.trainerName}', style: const TextStyle(fontSize: 14, color: Color(0xFF64748b))),
                    ],
                  ),
                ),
              ],
            ),
            if (cls.description.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(cls.description, style: const TextStyle(fontSize: 14, color: Color(0xFF475569), height: 1.5)),
            ],
            const SizedBox(height: 20),
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 2,
              childAspectRatio: 2.2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              children: [
                _detailTile('Time', '${cls.startTime} – ${cls.endTime}', const Color(BrandHex.staffTint), _teal),
                _detailTile('Days', cls.daysFormatted, const Color(0xFFf8fafc), const Color(0xFF64748b)),
                _detailTile('Duration', '${cls.duration} min', Colors.amber.shade50, Colors.amber.shade700),
                _detailTile('Capacity', '${cls.enrolledMembersCount}/${cls.totalCapacity}', Colors.purple.shade50, Colors.purple.shade700),
              ],
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: Colors.green.shade50, borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.green.shade200)),
              child: Row(
                children: [
                  const Icon(Icons.check_circle, color: Colors.green, size: 24),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text("You're enrolled!", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.green.shade800)),
                        const SizedBox(height: 2),
                        Text('Attend your class at the scheduled studio time.', style: TextStyle(fontSize: 12, color: Colors.green.shade700)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(ctx),
                style: ElevatedButton.styleFrom(backgroundColor: _teal, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                child: const Text('Got it', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              ),
            ),
          ],
        ),
      ),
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
    int todayCount = _myClasses.where((c) => c.isScheduledToday()).length;
    int upcomingCount = _myClasses.where((c) => c.isUpcomingThisWeek()).length;
    int pastCount = _myClasses.where((c) => c.isPastThisWeek()).length;

    final badgeCounts = {
      'all': _myClasses.length,
      'today': todayCount,
      'upcoming': upcomingCount,
      'past': pastCount,
    };

    final filtered = _myClasses.where((cls) {
      if (_filter == 'today') return cls.isScheduledToday();
      if (_filter == 'upcoming') return cls.isUpcomingThisWeek();
      if (_filter == 'past') return cls.isPastThisWeek();
      return true;
    }).toList();

    return _isLoading
        ? const Center(child: CircularProgressIndicator(color: _teal))
        : RefreshIndicator(
            onRefresh: _fetchMyClasses,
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

                  // Stats banner
                  Row(
                    children: [
                      _statBox('Total Enrolled', '${_myClasses.length}', _teal),
                      const SizedBox(width: 12),
                      _statBox('Today', '$todayCount', Colors.amber.shade600),
                      const SizedBox(width: 12),
                      _statBox('Upcoming', '$upcomingCount', _teal),
                    ],
                  ),

                  const SizedBox(height: 20),

                  // Filter buttons
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _filterBtn('All', 'all', '📋', badgeCounts['all']!),
                        _filterBtn('Today', 'today', '📅', badgeCounts['today']!),
                        _filterBtn('Upcoming', 'upcoming', '⏭️', badgeCounts['upcoming']!),
                        _filterBtn('Past', 'past', '🕘', badgeCounts['past']!),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  if (filtered.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFe2e8f0))),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.bookmark_outline_rounded, size: 48, color: Colors.grey.shade300),
                          const SizedBox(height: 16),
                          Text(_myClasses.isEmpty ? 'No enrolled classes yet' : 'No $_filter classes', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
                          const SizedBox(height: 8),
                          Text(_myClasses.isEmpty ? 'Enroll in fitness classes from the Schedule tab.' : 'You have no classes matching the "$_filter" filter.', style: const TextStyle(fontSize: 13, color: Color(0xFF94a3b8)), textAlign: TextAlign.center),
                          if (_myClasses.isEmpty) ...[
                            const SizedBox(height: 20),
                            ElevatedButton(
                              onPressed: widget.onBrowseSchedule,
                              style: ElevatedButton.styleFrom(backgroundColor: _teal, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12)),
                              child: const Text('Browse Schedule', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                            ),
                          ],
                        ],
                      ),
                    )
                  else
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 1, mainAxisSpacing: 16, childAspectRatio: 1.8),
                      itemCount: filtered.length,
                      itemBuilder: (ctx, idx) {
                        final cls = filtered[idx];
                        final isToday = cls.isScheduledToday();
                        final isUpcoming = !isToday && cls.isUpcomingThisWeek();

                        return InkWell(
                          onTap: () => _showClassDetailModal(cls),
                          borderRadius: BorderRadius.circular(24),
                          child: Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(colors: cls.gradientColors, begin: Alignment.topLeft, end: Alignment.bottomRight),
                              borderRadius: BorderRadius.circular(24),
                              boxShadow: [BoxShadow(color: cls.gradientColors.first.withOpacity(0.3), blurRadius: 12, offset: const Offset(0, 6))],
                            ),
                            padding: const EdgeInsets.all(22),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(cls.iconEmoji, style: const TextStyle(fontSize: 36)),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                      decoration: BoxDecoration(color: isToday ? Colors.amber : Colors.white.withOpacity(0.2), borderRadius: BorderRadius.circular(20)),
                                      child: Text(
                                        isToday ? '📅 Today' : (isUpcoming ? '⏭ Upcoming' : '🕘 Past'),
                                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: isToday ? Colors.black87 : Colors.white),
                                      ),
                                    ),
                                  ],
                                ),
                                const Spacer(),
                                Text(cls.className, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white)),
                                const SizedBox(height: 4),
                                Text('👨‍🏫 ${cls.trainerName}', style: TextStyle(fontSize: 14, color: Colors.white.withOpacity(0.9))),
                                const SizedBox(height: 14),
                                Row(
                                  children: [
                                    Icon(Icons.access_time, size: 14, color: Colors.white.withOpacity(0.9)),
                                    const SizedBox(width: 4),
                                    Text('${cls.startTime} – ${cls.endTime}', style: TextStyle(fontSize: 12, color: Colors.white.withOpacity(0.9))),
                                    const SizedBox(width: 16),
                                    Icon(Icons.calendar_today, size: 14, color: Colors.white.withOpacity(0.9)),
                                    const SizedBox(width: 4),
                                    Expanded(child: Text(cls.daysFormatted, style: TextStyle(fontSize: 12, color: Colors.white.withOpacity(0.9)), maxLines: 1, overflow: TextOverflow.ellipsis)),
                                  ],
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

  Widget _statBox(String label, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFe2e8f0)), boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 8, offset: const Offset(0, 2))]),
        child: Column(
          children: [
            Text(value, style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: color)),
            const SizedBox(height: 4),
            Text(label, style: const TextStyle(fontSize: 11, color: Color(0xFF64748b), fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }

  Widget _filterBtn(String label, String key, String icon, int count) {
    final isSel = _filter == key;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InkWell(
        onTap: () => setState(() => _filter = key),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(color: isSel ? _teal : Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: isSel ? _teal : const Color(0xFFe2e8f0))),
          child: Row(
            children: [
              Text(icon, style: const TextStyle(fontSize: 14)),
              const SizedBox(width: 6),
              Text(label, style: TextStyle(color: isSel ? Colors.white : const Color(0xFF475569), fontWeight: isSel ? FontWeight.bold : FontWeight.w600, fontSize: 13)),
              if (count > 0) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: isSel ? Colors.white.withOpacity(0.25) : const Color(0xFFf1f5f9), borderRadius: BorderRadius.circular(10)),
                  child: Text('$count', style: TextStyle(color: isSel ? Colors.white : const Color(0xFF64748b), fontSize: 11, fontWeight: FontWeight.bold)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
