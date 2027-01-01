import 'package:nutraite/core/brand/brand.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/services/api_service.dart';
import 'package:nutraite/core/extensions/string_extension.dart';
import 'package:nutraite/core/providers/auth_provider.dart';
import 'package:provider/provider.dart';

class TrainerMealLogsTab extends StatefulWidget {
  const TrainerMealLogsTab({super.key});

  @override
  State<TrainerMealLogsTab> createState() => _TrainerMealLogsTabState();
}

class _TrainerMealLogsTabState extends State<TrainerMealLogsTab> {
  static const _teal = Color(BrandHex.staff);
  bool _isLoading = true;
  List<dynamic> _logs = [];
  String _searchQuery = '';
  String _selectedFilter = 'all'; // 'all', 'on_track', 'missed'

  @override
  void initState() {
    super.initState();
    _fetchLogs();
  }

  String _resolvePhotoUrl(dynamic rawUrl) {
    if (rawUrl == null || rawUrl.toString().trim().isEmpty) return '';
    final urlStr = rawUrl.toString().trim();
    if (urlStr.startsWith('http')) return urlStr;
    final cleanPath = urlStr.startsWith('/') ? urlStr : '/$urlStr';
    return '${ApiConstants.imageBaseUrl}$cleanPath';
  }

  Future<void> _fetchLogs() async {
    setState(() => _isLoading = true);
    List<dynamic> fetched = [];

    try {
      debugPrint('Fetching logs: step 1 - get assigned meal plans...');
      Response assignedRes;
      try {
        assignedRes = await ApiService.get(ApiConstants.nutraTrainerAssignedMealPlans);
      } catch (e) {
        debugPrint('Failed to get trainer assigned plans: $e. Trying admin assigned plans...');
        assignedRes = await ApiService.get(ApiConstants.nutraAdminAssignedMealPlans);
      }

      if (assignedRes.data['success'] == true) {
        final rawData = assignedRes.data['data'];
        final List rawList = rawData is List ? rawData : (rawData is Map ? [rawData] : []);
        
        final List<String> planIds = [];
        for (final item in rawList) {
          final plan = item['plan'] ?? item['mealPlan'] ?? item['planData'] ?? item;
          final id = plan['id'] ?? plan['_id'] ?? item['id'] ?? item['_id'];
          if (id != null) {
            planIds.add(id.toString());
          }
        }

        debugPrint('Found ${planIds.length} active plan IDs: $planIds');

        if (planIds.isNotEmpty) {
          debugPrint('Fetching meal logs for plans: ${planIds.join(',')}...');
          final logsRes = await ApiService.get(
            ApiConstants.nutraMemberMealLog,
            queryParams: {
              'planIds': planIds.join(','),
              'all': '1',
            },
          );

          if (logsRes.data != null && logsRes.data['success'] == true) {
            final List entries = logsRes.data['data'] is List ? logsRes.data['data'] : [];
            debugPrint('Found ${entries.length} raw meal log entries');

            for (final entry in entries) {
              final photoUrlRaw = entry['alternativeFoodPhotoUrl'] ?? entry['photoUrl'] ?? entry['photo'] ?? '';
              
              fetched.add({
                '_id': entry['_id']?.toString() ?? entry['id']?.toString() ?? '',
                'memberName': entry['memberDisplayName'] ?? 'Member',
                'mealType': (entry['mealType'] ?? 'MEAL').toString().toUpperCase(),
                'time': _formatTime(entry['time'] ?? entry['createdAt']),
                'date': _formatDate(entry['date'] ?? entry['createdAt']),
                'foodName': entry['name'] ?? entry['alternativeFoodName'] ?? 'Meal Entry',
                'calories': entry['calories'] ?? 0,
                'targetCalories': entry['targetCalories'] ?? 0,
                'status': entry['checkStatus'] == 'other' ? 'exceeded' : 'on_track',
                'photoUrl': _resolvePhotoUrl(photoUrlRaw),
                'notes': entry['notes'] ?? entry['comment'] ?? '',
              });
            }
          }
        }
      }
    } catch (e, stack) {
      debugPrint('Error fetching meal logs: $e\n$stack');
    }

    _logs = fetched;

    if (mounted) setState(() => _isLoading = false);
  }

  String _resolveStatus(dynamic entry) {
    final status = entry['status']?.toString();
    if (status != null) return status;
    final cal = entry['calories'] ?? entry['totalCalories'] ?? 0;
    final target = entry['targetCalories'] ?? entry['plannedCalories'] ?? 0;
    if (target == 0) return 'on_track';
    if (cal == 0) return 'missed';
    if (cal > target * 1.1) return 'exceeded';
    return 'on_track';
  }

  String _formatTime(dynamic raw) {
    if (raw == null) return '';
    try {
      final dt = DateTime.parse(raw.toString()).toLocal();
      final h = dt.hour;
      final m = dt.minute.toString().padLeft(2, '0');
      final ampm = h >= 12 ? 'PM' : 'AM';
      final hour = h > 12 ? h - 12 : (h == 0 ? 12 : h);
      return '$hour:$m $ampm';
    } catch (_) {
      return raw.toString();
    }
  }

  String _formatDate(dynamic raw) {
    if (raw == null) return 'Recently';
    try {
      final dt = DateTime.parse(raw.toString()).toLocal();
      final now = DateTime.now();
      final diff = now.difference(dt);
      if (diff.inDays == 0) return 'Today';
      if (diff.inDays == 1) return 'Yesterday';
      return '${dt.day}/${dt.month}/${dt.year}';
    } catch (_) {
      return raw.toString();
    }
  }

  void _showPhotoModal(String photoUrl, String foodName, String memberName) {
    if (photoUrl.isEmpty) return;
    showDialog(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Container(
            color: Colors.white,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Stack(
                  children: [
                    Image.network(
                      photoUrl,
                      width: double.infinity,
                      height: 380,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(height: 300, color: Colors.grey.shade100, child: const Center(child: Icon(Icons.restaurant_rounded, size: 64, color: Colors.grey))),
                    ),
                    Positioned(
                      top: 16, right: 16,
                      child: IconButton(
                        icon: const Icon(Icons.close_rounded, color: Colors.white, size: 28),
                        style: IconButton.styleFrom(backgroundColor: Colors.black.withValues(alpha: 0.6)),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(foodName, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF0f172a))),
                      const SizedBox(height: 4),
                      Text('Submitted by $memberName', style: const TextStyle(fontSize: 13, color: Color(0xFF64748b))),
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

  Widget _buildStatusBadge(String status) {
    Color bg; Color text; String label;
    if (status == 'on_track') {
      bg = const Color(BrandHex.staffTint); text = _teal; label = 'ON TRACK';
    } else if (status == 'exceeded') {
      bg = Colors.amber.withValues(alpha: 0.15); text = Colors.amber.shade800; label = 'EXCEEDED';
    } else {
      bg = Colors.red.withValues(alpha: 0.12); text = Colors.redAccent; label = 'MISSED / SKIPPED';
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
      child: Text(label, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 10, color: text)),
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: _teal));
    }

    final filtered = _logs.where((l) {
      final matchName = (l['memberName'] ?? '').toString().toLowerCase().contains(_searchQuery.toLowerCase());
      final matchFood = (l['foodName'] ?? '').toString().toLowerCase().contains(_searchQuery.toLowerCase());
      final matchStatus = _selectedFilter == 'all' || l['status'] == _selectedFilter;
      return (matchName || matchFood) && matchStatus;
    }).toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Client Meal Logs & Compliance', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Color(0xFF0f172a))),
          const SizedBox(height: 4),
          Text('${filtered.length} nutrition entries recorded by your members'.t, style: TextStyle(fontSize: 13, color: Color(0xFF64748b))),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFe2e8f0))),
                  child: TextField(
                    onChanged: (v) => setState(() => _searchQuery = v),
                    style: const TextStyle(fontSize: 14, color: Color(0xFF0f172a)),
                    decoration: const InputDecoration(hintText: 'Search client or meal...', hintStyle: TextStyle(color: Color(0xFF94a3b8)), border: InputBorder.none, prefixIcon: Icon(Icons.search_rounded, color: Color(0xFF94a3b8), size: 20)),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              DropdownButton<String>(
                value: _selectedFilter,
                underline: const SizedBox(),
                icon: const Icon(Icons.filter_list_rounded, color: Color(0xFF64748b)),
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF0f172a)),
                items: const [
                  DropdownMenuItem(value: 'all', child: Text('All Logs')),
                  DropdownMenuItem(value: 'on_track', child: Text('On Track')),
                  DropdownMenuItem(value: 'missed', child: Text('Missed')),
                ],
                onChanged: (v) => setState(() => _selectedFilter = v ?? 'all'),
              ),
            ],
          ),
          const SizedBox(height: 24),
          filtered.isEmpty
              ? Container(
                  padding: const EdgeInsets.all(48),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(32), border: Border.all(color: const Color(0xFFe2e8f0))),
                  child: Center(
                    child: Column(
                      children: [
                        Icon(Icons.history_rounded, size: 64, color: Colors.grey.shade300),
                        const SizedBox(height: 16),
                        const Text('No Meal Logs Match Filter', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF64748b))),
                      ],
                    ),
                  ),
                )
              : ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: filtered.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 16),
                  itemBuilder: (_, i) {
                    final item = filtered[i];
                    final String photoUrl = item['photoUrl'] ?? '';

                    return Container(
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), border: Border.all(color: const Color(0xFFe2e8f0)), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 10, offset: const Offset(0, 4))]),
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                               Expanded(
                                 child: Row(
                                   children: [
                                     CircleAvatar(
                                       radius: 20,
                                       backgroundColor: const Color(BrandHex.staffTint),
                                       child: Text((item['memberName'] ?? 'M')[0].toUpperCase(), style: const TextStyle(fontWeight: FontWeight.bold, color: _teal)),
                                     ),
                                     const SizedBox(width: 12),
                                     Expanded(
                                       child: Column(
                                         crossAxisAlignment: CrossAxisAlignment.start,
                                         children: [
                                           Text(item['memberName'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF0f172a)), overflow: TextOverflow.ellipsis),
                                           const SizedBox(height: 2),
                                           Text('${item['date']} • ${item['time']}', style: const TextStyle(fontSize: 11, color: Color(0xFF94a3b8), fontWeight: FontWeight.w600)),
                                         ],
                                       ),
                                     ),
                                   ],
                                 ),
                               ),
                               const SizedBox(width: 10),
                              _buildStatusBadge(item['status'] ?? 'on_track'),
                            ],
                          ),
                          const SizedBox(height: 16),
                          const Divider(color: Color(0xFFf1f5f9)),
                          const SizedBox(height: 12),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: const Color(0xFFf8fafc), borderRadius: BorderRadius.circular(8)), child: Text((item['mealType'] ?? 'MEAL').toString().toUpperCase(), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF475569)))),
                                    const SizedBox(height: 8),
                                    Text(item['foodName'] ?? '', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Color(0xFF0f172a))),
                                    const SizedBox(height: 4),
                                    Text('${item['calories']} kcal (Target: ${item['targetCalories']} kcal)', style: const TextStyle(fontSize: 13, color: _teal, fontWeight: FontWeight.bold)),
                                    if (item['notes']?.toString().isNotEmpty == true) ...[
                                      const SizedBox(height: 8),
                                      Text(item['notes'], style: const TextStyle(fontSize: 12, color: Color(0xFF64748b), fontStyle: FontStyle.italic)),
                                    ],
                                  ],
                                ),
                              ),
                              if (photoUrl.isNotEmpty) ...[
                                const SizedBox(width: 16),
                                GestureDetector(
                                  onTap: () => _showPhotoModal(photoUrl, item['foodName'] ?? '', item['memberName'] ?? ''),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(16),
                                    child: Image.network(photoUrl, width: 84, height: 84, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.restaurant_rounded, size: 36, color: Colors.grey)),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ],
      ),
    );
  }
}
