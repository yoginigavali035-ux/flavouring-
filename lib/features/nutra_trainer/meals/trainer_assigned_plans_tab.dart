import 'package:nutraite/core/brand/brand.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/services/api_service.dart';
import '../../nutra_admin/meal_plan_pdf.dart';
import 'package:nutraite/core/extensions/string_extension.dart';
import 'package:nutraite/core/providers/auth_provider.dart';
import 'package:provider/provider.dart';

class TrainerAssignedPlansTab extends StatefulWidget {
  const TrainerAssignedPlansTab({super.key});

  @override
  State<TrainerAssignedPlansTab> createState() => _TrainerAssignedPlansTabState();
}

class _TrainerAssignedPlansTabState extends State<TrainerAssignedPlansTab> {
  static const _teal = Color(BrandHex.staff);
  bool _isLoading = true;
  List<dynamic> _assignedPlans = [];
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _fetchAssignedPlans();
  }

  Future<void> _fetchAssignedPlans() async {
    setState(() => _isLoading = true);
    List<dynamic> fetched = [];

    try {
      Response? res;
      debugPrint('Fetching assigned plans: trying trainer assigned meal plans...');
      try {
        res = await ApiService.get(ApiConstants.nutraTrainerAssignedMealPlans, queryParams: {'module': 'nutra'});
        debugPrint('Fetched trainer assigned plans: status ${res?.statusCode}, success ${res?.data?['success']}');
      } catch (e) {
        debugPrint('Trainer assigned plans failed: $e. Trying admin assigned meal plans...');
        try {
          res = await ApiService.get(ApiConstants.nutraAdminAssignedMealPlans, queryParams: {'module': 'nutra'});
          debugPrint('Fetched admin assigned plans: status ${res?.statusCode}, success ${res?.data?['success']}');
        } catch (e2) {
          debugPrint('Admin assigned plans failed: $e2');
        }
      }

      if (res != null && res.data['success'] == true) {
        final rawData = res.data['data'];
        final List rawList = rawData is List ? rawData : (rawData is Map ? [rawData] : []);
        debugPrint('Assigned plans rawList count: ${rawList.length}');

        for (final item in rawList) {
          // Normalize fields from various possible API response shapes
          final member = item['member'] ?? item['user'] ?? item['memberData'] ?? {};
          final plan = item['plan'] ?? item['mealPlan'] ?? item['planData'] ?? item;

          fetched.add({
            '_id': item['_id'] ?? item['id'] ?? item['assignmentId'],
            'memberName': item['memberName'] ?? member['name'] ?? member['fullName'] ?? 'Member',
            'memberEmail': item['memberEmail'] ?? member['email'] ?? '',
            'planName': item['planName'] ?? plan['name'] ?? plan['planName'] ?? 'Meal Plan',
            'goal': item['goal'] ?? plan['goal'] ?? plan['targetGoal'] ?? 'General',
            'targetCalories': item['targetCalories'] ?? plan['targetCalories'] ?? plan['dailyCalories'] ?? 2000,
            'assignedDate': _formatDate(item['assignedDate'] ?? item['assignedAt'] ?? item['createdAt']),
            'compliance': item['compliance'] ?? item['adherence'] ?? item['adherenceScore'] ?? 0,
            'plan': plan,
          });
        }
      }
    } catch (e, stack) {
      debugPrint('Error fetching assigned meal plans: $e\n$stack');
    }
    
    _assignedPlans = fetched;

    if (mounted) setState(() => _isLoading = false);
  }

  /// Groups the flat per-assignment list into one entry per unique plan name,
  /// mirroring web's NutraAssignedPlans.jsx `groupedPlans` — the app was
  /// showing one card per member instead of one card per plan.
  List<Map<String, dynamic>> get _groupedAssignedPlans {
    final Map<String, Map<String, dynamic>> grouped = {};
    for (final item in _assignedPlans) {
      final key = (item['planName'] ?? 'Meal Plan').toString().trim();
      grouped.putIfAbsent(key, () => {
            'planName': key,
            'plan': item['plan'] ?? item,
            'targetCalories': item['targetCalories'] ?? 2000,
            'goal': item['goal'] ?? 'General',
            'assignedMembers': <dynamic>[],
          });
      (grouped[key]!['assignedMembers'] as List).add(item);
    }
    return grouped.values.toList();
  }

  num _macroOf(dynamic item, String key) {
    final m = (item is Map) ? item : <dynamic, dynamic>{};
    final direct = num.tryParse('${m[key] ?? ''}');
    if (direct != null && direct != 0) return direct;
    if (m['macros'] is Map) {
      return num.tryParse('${(m['macros'] as Map)[key] ?? ''}') ?? 0;
    }
    return direct ?? 0;
  }

  /// Copies a readable summary of [meal] to the system clipboard.
  void _copyMeal(dynamic meal) {
    final buf = StringBuffer();
    final type = (meal['mealType'] ?? 'MEAL').toString();
    final time = (meal['time'] ?? '').toString();
    buf.writeln(time.isNotEmpty ? '$type ($time)' : type);
    final items = meal['items'] is List ? List.from(meal['items']) : [];
    for (final it in items) {
      final m = (it is Map) ? it : <dynamic, dynamic>{};
      final name = (m['name'] ?? '').toString();
      if (name.isEmpty) continue;
      final qty = (m['quantity'] ?? '').toString();
      final cal = m['calories'] ?? 0;
      buf.writeln('• $name${qty.isNotEmpty ? ' - $qty' : ''} ($cal kcal)');
      final p = _macroOf(m, 'protein');
      final c = _macroOf(m, 'carbs');
      final f = _macroOf(m, 'fats');
      if (p > 0 || c > 0 || f > 0) {
        buf.writeln('   P${p}g · C${c}g · F${f}g');
      }
      if ((m['notes'] ?? '').toString().isNotEmpty) {
        buf.writeln('   Note: ${m['notes']}');
      }
    }
    Clipboard.setData(ClipboardData(text: buf.toString().trim()));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('$type copied to clipboard'),
      backgroundColor: _teal,
      duration: const Duration(seconds: 2),
    ));
  }

  String _formatDate(dynamic raw) {
    if (raw == null) return 'Recently';
    try {
      final dt = DateTime.parse(raw.toString()).toLocal();
      return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
    } catch (_) {
      return raw.toString();
    }
  }

  Future<void> _downloadPlanPdf(dynamic plan, {String? memberName, String? memberEmail}) async {
    try {
      await MealPlanPdf.downloadServerPdf(
        Map<String, dynamic>.from(plan as Map),
        isTrainer: true,
        memberName: memberName,
        memberEmail: memberEmail,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to generate PDF: $e')));
      }
    }
  }

  void _showPlanDetails(Map<String, dynamic> group) {
    final plan = group['plan'] ?? {};
    final planName = group['planName'] ?? 'Assigned Protocol';
    final assignedMembers = group['assignedMembers'] as List? ?? [];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => Container(
        height: MediaQuery.of(context).size.height * 0.85,
        decoration: const BoxDecoration(color: Color(0xFFf8fafc), borderRadius: BorderRadius.vertical(top: Radius.circular(32))),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(28),
              decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(32)), border: Border(bottom: BorderSide(color: Color(0xFFf1f5f9)))),
              child: Row(
                children: [
                  Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: const Color(BrandHex.staffTint), borderRadius: BorderRadius.circular(16)), child: const Icon(Icons.restaurant_rounded, color: _teal, size: 28)),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(planName, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Color(0xFF0f172a)), maxLines: 1, overflow: TextOverflow.ellipsis),
                        const SizedBox(height: 2),
                        Text('${plan['targetCalories'] ?? 2000} kcal daily target', style: const TextStyle(fontSize: 13, color: Color(0xFF64748b), fontWeight: FontWeight.bold), maxLines: 1, overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                  Tooltip(
                    message: 'Download PDF',
                    child: InkWell(
                      onTap: () => _downloadPlanPdf(plan),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                        decoration: BoxDecoration(color: _teal, borderRadius: BorderRadius.circular(12)),
                        child: const Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.download_outlined, size: 16, color: Colors.white),
                          SizedBox(width: 6),
                          Text('PDF', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
                        ]),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded, color: Color(0xFF64748b))),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Assigned Members'.t, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0f172a))),
                    const SizedBox(height: 12),
                    ...assignedMembers.map((memberItem) {
                      return Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFe2e8f0))),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 20,
                              backgroundColor: const Color(BrandHex.staffTint),
                              child: Text((memberItem['memberName'] ?? 'C').toString().isNotEmpty ? (memberItem['memberName'] ?? 'C')[0].toUpperCase() : 'C', style: const TextStyle(fontWeight: FontWeight.bold, color: _teal)),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(memberItem['memberName'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF0f172a))),
                                  if ((memberItem['memberEmail'] ?? '').toString().isNotEmpty)
                                    Text(memberItem['memberEmail'] ?? '', style: const TextStyle(fontSize: 12, color: Color(0xFF64748b))),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.download_rounded, color: _teal, size: 20),
                              tooltip: 'Download PDF',
                              onPressed: () => _downloadPlanPdf(
                                memberItem['plan'] ?? plan,
                                memberName: memberItem['memberName']?.toString(),
                                memberEmail: memberItem['memberEmail']?.toString(),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                    const SizedBox(height: 24),
                    const Text('Meal Details', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0f172a))),
                    const SizedBox(height: 12),
                    ((plan['meals'] as List?) ?? []).isEmpty
                        ? const Text('No meal details available.', style: TextStyle(color: Color(0xFF94a3b8), fontWeight: FontWeight.bold))
                        : Column(
                            children: (plan['meals'] as List).map((meal) {
                              final List items = meal['items'] ?? [];
                              return Container(
                                margin: const EdgeInsets.only(bottom: 16),
                                padding: const EdgeInsets.all(20),
                                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), border: Border.all(color: const Color(0xFFe2e8f0)), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 10, offset: const Offset(0, 4))]),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), decoration: BoxDecoration(color: const Color(BrandHex.staffTint), borderRadius: BorderRadius.circular(12)), child: Text((meal['mealType'] ?? 'MEAL').toString().toUpperCase(), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: _teal))),
                                        Row(mainAxisSize: MainAxisSize.min, children: [
                                          Text(meal['time'] ?? '12:00', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF64748b))),
                                          const SizedBox(width: 6),
                                          Tooltip(
                                            message: 'Copy this meal',
                                            child: InkWell(
                                              onTap: () => _copyMeal(meal),
                                              borderRadius: BorderRadius.circular(8),
                                              child: Container(
                                                padding: const EdgeInsets.all(6),
                                                decoration: BoxDecoration(color: _teal.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(8)),
                                                child: const Icon(Icons.content_copy_rounded, size: 13, color: _teal),
                                              ),
                                            ),
                                          ),
                                        ]),
                                      ],
                                    ),
                                    const SizedBox(height: 16),
                                    ...items.map((i) {
                                      final p = _macroOf(i, 'protein');
                                      final c = _macroOf(i, 'carbs');
                                      final f = _macroOf(i, 'fats');
                                      return Padding(
                                        padding: const EdgeInsets.symmetric(vertical: 6),
                                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                                            Expanded(child: Text(i['name'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0f172a)))),
                                            Text('${i['quantity'] ?? '1'} • ${i['calories'] ?? 0} kcal', style: const TextStyle(color: _teal, fontWeight: FontWeight.bold, fontSize: 13)),
                                          ]),
                                          if (p > 0 || c > 0 || f > 0)
                                            Padding(
                                              padding: const EdgeInsets.only(top: 2),
                                              child: Text('P${p}g · C${c}g · F${f}g', style: const TextStyle(fontSize: 11, color: Color(0xFF94a3b8))),
                                            ),
                                        ]),
                                      );
                                    }),
                                  ],
                                ),
                              );
                            }).toList(),
                          ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: _teal));
    }

    final q = _searchQuery.toLowerCase();
    final filtered = _groupedAssignedPlans.where((group) {
      if (q.isEmpty) return true;
      final matchPlan = (group['planName'] ?? '').toString().toLowerCase().contains(q);
      final members = group['assignedMembers'] as List? ?? [];
      final matchMember = members.any((m) => (m['memberName'] ?? '').toString().toLowerCase().contains(q));
      return matchPlan || matchMember;
    }).toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Active Client Meal Protocols', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Color(0xFF0f172a))),
          const SizedBox(height: 4),
          Text('${filtered.length} meal plan${filtered.length == 1 ? '' : 's'} actively tracked and deployed', style: const TextStyle(fontSize: 13, color: Color(0xFF64748b))),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFe2e8f0))),
            child: TextField(
              onChanged: (v) => setState(() => _searchQuery = v),
              style: const TextStyle(fontSize: 14, color: Color(0xFF0f172a)),
              decoration: const InputDecoration(hintText: 'Search by client or plan name...', hintStyle: TextStyle(color: Color(0xFF94a3b8)), border: InputBorder.none, prefixIcon: Icon(Icons.search_rounded, color: Color(0xFF94a3b8), size: 20)),
            ),
          ),
          const SizedBox(height: 24),
          filtered.isEmpty
              ? Container(
                  padding: const EdgeInsets.all(48),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(32), border: Border.all(color: const Color(0xFFe2e8f0))),
                  child: Center(
                    child: Column(
                      children: [
                        Icon(Icons.assignment_ind_rounded, size: 64, color: Colors.grey.shade300),
                        const SizedBox(height: 16),
                        const Text('No Assigned Plans Found', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF64748b))),
                        const SizedBox(height: 8),
                        const Text('Assign meal plans from the library to track client adherence.', style: TextStyle(fontSize: 13, color: Color(0xFF94a3b8))),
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
                    final group = filtered[i];
                    final members = group['assignedMembers'] as List? ?? [];

                    return Container(
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), border: Border.all(color: const Color(0xFFe2e8f0)), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 10, offset: const Offset(0, 4))]),
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 52, height: 52,
                                decoration: BoxDecoration(color: const Color(BrandHex.staffTint), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(BrandHex.staffTintStrong))),
                                child: const Icon(Icons.restaurant_menu_rounded, color: _teal, size: 24),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(group['planName'] ?? 'Meal Plan', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: Color(0xFF0f172a)), maxLines: 1, overflow: TextOverflow.ellipsis),
                                    const SizedBox(height: 6),
                                    Wrap(spacing: 8, runSpacing: 6, children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                        decoration: BoxDecoration(color: const Color(BrandHex.staffTint), borderRadius: BorderRadius.circular(10)),
                                        child: Text('${members.length} Member${members.length == 1 ? '' : 's'}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: _teal)),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                        decoration: BoxDecoration(color: const Color(0xFFf8fafc), borderRadius: BorderRadius.circular(10)),
                                        child: Text('${group['targetCalories'] ?? 2000} kcal', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF475569))),
                                      ),
                                    ]),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          const Divider(color: Color(0xFFf1f5f9)),
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: () => _showPlanDetails(group),
                              icon: const Icon(Icons.visibility_rounded, size: 16),
                              label: const Text('View', maxLines: 1, overflow: TextOverflow.ellipsis),
                              style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12), side: const BorderSide(color: Color(0xFFe2e8f0)), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                            ),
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
