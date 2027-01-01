import 'package:flutter/material.dart';
import 'package:nutraite/core/brand/brand.dart';
import 'package:intl/intl.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/constants/api_constants.dart';

class NutritionHistoryTab extends StatefulWidget {
  const NutritionHistoryTab({Key? key}) : super(key: key);
  @override
  State<NutritionHistoryTab> createState() => _NutritionHistoryTabState();
}

class _NutritionHistoryTabState extends State<NutritionHistoryTab> {
  bool _isLoading = true;
  List<_DayGroup> _history = [];
  String _search = '';
  // Month picker — default current month
  late int _year;
  late int _month;

  static const _teal = Color(BrandHex.staff);

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _year = now.year;
    _month = now.month;
    _fetch();
  }

  // ── API ────────────────────────────────────────────────────────────────────
  Future<void> _fetch() async {
    setState(() => _isLoading = true);
    try {
      final monthStr =
          '$_year-${_month.toString().padLeft(2, '0')}';
      final r = await ApiService.get(
        ApiConstants.nutraMemberMealLog,
        queryParams: {'month': monthStr, 'limit': 200, 'all': 1},
      );
      if (r.data['success'] == true) {
        final raw = r.data['data'] as List? ?? [];
        setState(() => _history = _groupByDate(raw));
      }
    } catch (_) {
      setState(() => _history = []);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ── Group flat meal list → per-day list ────────────────────────────────────
  List<_DayGroup> _groupByDate(List raw) {
    final map = <String, _DayGroup>{};
    for (final meal in raw) {
      final rawDate = meal['date'] ?? meal['createdAt'] ?? DateTime.now().toIso8601String();
      final key = rawDate.toString().split('T').first;
      map.putIfAbsent(key, () => _DayGroup(dateKey: key, dateRaw: rawDate));
      map[key]!.meals.add(meal);
      map[key]!.totalCal     += _num(meal['calories']);
      map[key]!.totalProtein += _num(meal['protein']);
      map[key]!.totalCarbs   += _num(meal['carbs']);
      map[key]!.totalFat     += _num(meal['fat']);
    }
    final list = map.values.toList()
      ..sort((a, b) => b.dateKey.compareTo(a.dateKey));
    return list;
  }

  int _num(dynamic v) => int.tryParse(v?.toString() ?? '0') ?? 0;

  // ── Monthly averages ───────────────────────────────────────────────────────
  Map<String, int>? get _avg {
    if (_history.isEmpty) return null;
    final n = _history.length;
    return {
      'cal':     _history.fold(0, (s, d) => s + d.totalCal)     ~/ n,
      'protein': _history.fold(0, (s, d) => s + d.totalProtein) ~/ n,
      'carbs':   _history.fold(0, (s, d) => s + d.totalCarbs)   ~/ n,
      'fat':     _history.fold(0, (s, d) => s + d.totalFat)     ~/ n,
    };
  }

  // ── Filter by search ───────────────────────────────────────────────────────
  List<_DayGroup> get _filtered {
    if (_search.trim().isEmpty) return _history;
    final q = _search.toLowerCase();
    return _history
        .map((d) {
          final meals = d.meals.where((m) =>
              (m['name'] ?? '').toString().toLowerCase().contains(q) ||
              (m['mealType'] ?? '').toString().toLowerCase().contains(q)).toList();
          if (meals.isEmpty) return null;
          return _DayGroup.copy(d, meals);
        })
        .whereType<_DayGroup>()
        .toList();
  }

  // ── Month picker dialog ────────────────────────────────────────────────────
  Future<void> _pickMonth() async {
    int tmpY = _year, tmpM = _month;
    await showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('Select Month', style: TextStyle(fontWeight: FontWeight.w800)),
          content: SizedBox(
            width: 260,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                IconButton(icon: const Icon(Icons.chevron_left), onPressed: () {
                  setS(() { tmpM--; if (tmpM < 1) { tmpM = 12; tmpY--; } });
                }),
                Text('${DateFormat('MMMM').format(DateTime(tmpY, tmpM))} $tmpY',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                IconButton(icon: const Icon(Icons.chevron_right), onPressed: () {
                  setS(() { tmpM++; if (tmpM > 12) { tmpM = 1; tmpY++; } });
                }),
              ]),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: _teal, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
              onPressed: () {
                setState(() { _year = tmpY; _month = tmpM; });
                Navigator.pop(ctx);
                _fetch();
              },
              child: const Text('Apply', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      // ── Top bar (month + search) ─────────────────────────────────────────
      Container(
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Column(children: [
          Row(children: [
            Expanded(child: Text(
              'History · ${DateFormat('MMMM yyyy').format(DateTime(_year, _month))}',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: Color(BrandHex.staffDark)),
            )),
            GestureDetector(
              onTap: _pickMonth,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: _teal.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _teal.withOpacity(0.2)),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.calendar_month_rounded, size: 14, color: _teal),
                  const SizedBox(width: 6),
                  Text('Change', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: _teal)),
                ]),
              ),
            ),
          ]),
          const SizedBox(height: 10),
          TextField(
            onChanged: (v) => setState(() => _search = v),
            decoration: InputDecoration(
              hintText: 'Search by food name or meal type…',
              hintStyle: const TextStyle(color: Color(0xFF94a3b8), fontSize: 12),
              prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFF94a3b8), size: 18),
              filled: true, fillColor: const Color(0xFFF8FAF5),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
            ),
          ),
        ]),
      ),

      Expanded(child: _isLoading
          ? const Center(child: CircularProgressIndicator(color: _teal))
          : RefreshIndicator(
              onRefresh: _fetch,
              color: _teal,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // Monthly averages
                  if (_avg != null) ...[_buildAvgRow(_avg!), const SizedBox(height: 16)],
                  // Per-day groups
                  if (_filtered.isEmpty)
                    _buildEmpty()
                  else
                    ..._filtered.map((d) => _buildDayGroup(d)),
                ],
              ),
            )),
    ]);
  }

  // ── Monthly averages ───────────────────────────────────────────────────────
  Widget _buildAvgRow(Map<String, int> avg) {
    return Row(children: [
      _AvgChip('Avg Cal',     '${avg['cal']} kcal',   Icons.local_fire_department_rounded, Colors.orange),
      const SizedBox(width: 8),
      _AvgChip('Avg Protein', '${avg['protein']}g',   Icons.bolt_rounded,                  Colors.red),
      const SizedBox(width: 8),
      _AvgChip('Avg Carbs',   '${avg['carbs']}g',     Icons.grass_rounded,                 Colors.blue),
      const SizedBox(width: 8),
      _AvgChip('Avg Fat',     '${avg['fat']}g',       Icons.water_drop_rounded,             Colors.amber),
    ]);
  }

  Widget _buildEmpty() => Container(
    padding: const EdgeInsets.all(40),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: const Color(0xFFe2e8f0)),
    ),
    child: const Column(children: [
      Icon(Icons.history_rounded, size: 48, color: Color(0xFFcbd5e1)),
      SizedBox(height: 12),
      Text('No history for this month.', style: TextStyle(color: Color(0xFF94a3b8), fontWeight: FontWeight.w600)),
    ]),
  );

  // ── Day group card ─────────────────────────────────────────────────────────
  Widget _buildDayGroup(_DayGroup day) {
    final date = DateTime.tryParse(day.dateKey) ?? DateTime.now();
    final label = DateFormat('EEEE, dd MMM yyyy').format(date);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      // Date divider
      Row(children: [
        const Expanded(child: Divider(color: Color(0xFFe2e8f0))),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 10),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.calendar_today_outlined, size: 11, color: _teal),
            const SizedBox(width: 5),
            Text(label, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800,
                color: Color(0xFF475569), letterSpacing: 0.2)),
          ]),
        ),
        const Expanded(child: Divider(color: Color(0xFFe2e8f0))),
      ]),
      const SizedBox(height: 8),
      // Day totals strip
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [_teal.withOpacity(0.07), _teal.withOpacity(0.03)]),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(children: [
          _DayTotal('${day.totalCal}', 'kcal',    Colors.orange),
          _DayTotal('${day.totalProtein}g', 'PRO', Colors.red),
          _DayTotal('${day.totalCarbs}g',  'CARB', Colors.blue),
          _DayTotal('${day.totalFat}g',    'FAT',  Colors.amber),
        ]),
      ),
      // Meal rows
      Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFe2e8f0)),
        ),
        child: Column(children: day.meals.asMap().entries.map((e) {
          final last = e.key == day.meals.length - 1;
          return _MealRow(meal: e.value, isLast: last, onTap: () => _showDetail(e.value));
        }).toList()),
      ),
      const SizedBox(height: 20),
    ]);
  }

  void _showDetail(dynamic meal) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _MealDetailSheet(meal: meal),
    );
  }
}

// ── Data model ────────────────────────────────────────────────────────────────
class _DayGroup {
  final String dateKey;
  final String dateRaw;
  final List<dynamic> meals;
  int totalCal, totalProtein, totalCarbs, totalFat;

  _DayGroup({required this.dateKey, required this.dateRaw})
      : meals = [], totalCal = 0, totalProtein = 0, totalCarbs = 0, totalFat = 0;

  _DayGroup.copy(_DayGroup src, List<dynamic> filteredMeals)
      : dateKey = src.dateKey, dateRaw = src.dateRaw,
        meals = filteredMeals,
        totalCal = filteredMeals.fold(0, (s, m) => s + (int.tryParse(m['calories']?.toString() ?? '0') ?? 0)),
        totalProtein = filteredMeals.fold(0, (s, m) => s + (int.tryParse(m['protein']?.toString() ?? '0') ?? 0)),
        totalCarbs = filteredMeals.fold(0, (s, m) => s + (int.tryParse(m['carbs']?.toString() ?? '0') ?? 0)),
        totalFat = filteredMeals.fold(0, (s, m) => s + (int.tryParse(m['fat']?.toString() ?? '0') ?? 0));
}

// ── Small widgets ─────────────────────────────────────────────────────────────
class _AvgChip extends StatelessWidget {
  final String label, value;
  final IconData icon;
  final Color color;
  const _AvgChip(this.label, this.value, this.icon, this.color);
  @override
  Widget build(BuildContext context) => Expanded(child: Container(
    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: const Color(0xFFe2e8f0)),
    ),
    child: Column(children: [
      Icon(icon, size: 16, color: color),
      const SizedBox(height: 4),
      Text(value, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: color)),
      Text(label, style: const TextStyle(fontSize: 8, color: Color(0xFF94a3b8), fontWeight: FontWeight.w600)),
    ]),
  ));
}

class _DayTotal extends StatelessWidget {
  final String value, label;
  final Color color;
  const _DayTotal(this.value, this.label, this.color);
  @override
  Widget build(BuildContext context) => Expanded(child: Column(children: [
    Text(value, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: color)),
    Text(label, style: const TextStyle(fontSize: 8, color: Color(0xFF94a3b8), fontWeight: FontWeight.w700, letterSpacing: 0.5)),
  ]));
}

class _MealRow extends StatelessWidget {
  final dynamic meal;
  final bool isLast;
  final VoidCallback onTap;
  const _MealRow({required this.meal, required this.isLast, required this.onTap});

  static const _typeColors = {
    'Breakfast': Color(0xFFf59e0b),
    'Lunch':     Color(BrandHex.staff),
    'Dinner':    Color(0xFF7c3aed),
    'Snack':     Color(0xFF0ea5e9),
  };

  @override
  Widget build(BuildContext context) {
    final type  = meal['mealType'] ?? 'Meal';
    final color = _typeColors[type] ?? const Color(BrandHex.staff);
    final isOther = meal['checkStatus'] == 'other';
    final hasPhoto = _hasPhotoUrl(meal);

    return Column(children: [
      InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(children: [
            // Type badge
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                  color: color.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8)),
              child: Text(type,
                  style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800,
                      color: color, letterSpacing: 0.3)),
            ),
            const SizedBox(width: 12),
            // Name + time
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(meal['name'] ?? meal['mealPlanName'] ?? '-',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Color(BrandHex.staffDark))),
              if (meal['time'] != null)
                Text(meal['time'], style: const TextStyle(fontSize: 10, color: Color(0xFF94a3b8))),
            ])),
            // Macros
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('${meal['calories'] ?? 0} kcal',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: color)),
              Row(children: [
                Text('P:${meal['protein'] ?? 0} C:${meal['carbs'] ?? 0} F:${meal['fat'] ?? 0}',
                    style: const TextStyle(fontSize: 9, color: Color(0xFF94a3b8), fontWeight: FontWeight.w600)),
              ]),
            ]),
            const SizedBox(width: 8),
            // Status / photo icon
            Column(children: [
              Container(
                width: 28, height: 28,
                decoration: BoxDecoration(
                  color: isOther ? Colors.orange.withOpacity(0.1) : const Color(BrandHex.staffTint),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: isOther ? Colors.orange.withOpacity(0.3) : const Color(BrandHex.staffTintStrong)),
                ),
                child: Icon(
                  hasPhoto ? Icons.camera_alt_outlined : Icons.receipt_long_outlined,
                  size: 14,
                  color: isOther ? Colors.orange : const Color(BrandHex.staff),
                ),
              ),
              const SizedBox(height: 2),
              Text(isOther ? 'Other' : 'Plan',
                  style: TextStyle(fontSize: 8, fontWeight: FontWeight.w700,
                      color: isOther ? Colors.orange : const Color(BrandHex.staff))),
            ]),
          ]),
        ),
      ),
      if (!isLast) const Divider(height: 1, color: Color(0xFFF1F5F9), indent: 14, endIndent: 14),
    ]);
  }

  bool _hasPhotoUrl(dynamic m) {
    return [m['alternativeFoodPhotoUrl'], m['photoUrl'], m['imageUrl'], m['photo']]
        .any((v) => v != null && v.toString().trim().isNotEmpty);
  }
}

// ── Detail bottom sheet ───────────────────────────────────────────────────────
class _MealDetailSheet extends StatefulWidget {
  final dynamic meal;
  const _MealDetailSheet({required this.meal});
  @override
  State<_MealDetailSheet> createState() => _MealDetailSheetState();
}

class _MealDetailSheetState extends State<_MealDetailSheet> {
  int _photoIdx = 0;
  static const _baseUrl = 'https://api.acczite.in';
  static const _teal = Color(BrandHex.staff);

  List<String> get _photos {
    final m = widget.meal;
    return [m['alternativeFoodPhotoUrl'], m['photoUrl'], m['imageUrl'], m['photo']]
        .whereType<String>()
        .where((v) => v.trim().isNotEmpty)
        .map((v) {
          if (v.startsWith('http')) return v;
          return '$_baseUrl/${v.replaceAll(RegExp(r'^/+'), '')}';
        })
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.meal;
    final type    = m['mealType'] ?? 'Meal';
    final name    = m['name'] ?? m['mealPlanName'] ?? '-';
    final isOther = m['checkStatus'] == 'other';
    final photos  = _photos;

    return Container(
      height: MediaQuery.of(context).size.height * 0.80,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(children: [
        // Handle
        Container(width: 36, height: 4, margin: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(color: const Color(0xFFe2e8f0), borderRadius: BorderRadius.circular(2))),
        Expanded(child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 30),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // Header row
            Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(BrandHex.staffDark))),
                const SizedBox(height: 4),
                Row(children: [
                  Text(type, style: const TextStyle(fontSize: 10, color: _teal, fontWeight: FontWeight.w800)),
                  if (m['date'] != null) ...[
                    const Text('  ·  ', style: TextStyle(color: Color(0xFF94a3b8))),
                    Text(_formatDate(m['date']),
                        style: const TextStyle(fontSize: 10, color: Color(0xFF94a3b8), fontWeight: FontWeight.w600)),
                  ],
                ]),
              ])),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: isOther ? Colors.orange.withOpacity(0.1) : _teal.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(isOther ? 'Other' : 'Planned',
                    style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800,
                        color: isOther ? Colors.orange : _teal, letterSpacing: 0.4)),
              ),
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded, color: Color(0xFF64748b)),
              ),
            ]),
            const SizedBox(height: 18),

            // Macro summary grid
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAF5),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(children: [
                _MacroBox('${m['calories'] ?? 0}', 'kcal',   Colors.orange),
                _MacroBox('${m['protein']  ?? 0}g', 'Protein', Colors.red),
                _MacroBox('${m['carbs']    ?? 0}g', 'Carbs',   Colors.blue),
                _MacroBox('${m['fat']      ?? 0}g', 'Fat',     Colors.amber),
              ]),
            ),
            const SizedBox(height: 16),

            // Description
            if (isOther && m['mealDescription'] != null) ...[
              const _SheetLabel('Description'),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.orange.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.orange.withOpacity(0.2)),
                ),
                child: Text(m['mealDescription'],
                    style: const TextStyle(fontSize: 13, color: Color(0xFF334155), height: 1.5)),
              ),
              const SizedBox(height: 16),
            ],

            // Notes
            if (m['notes'] != null && m['notes'].toString().isNotEmpty) ...[
              const _SheetLabel('Notes'),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: _teal.withOpacity(0.04),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _teal.withOpacity(0.15)),
                ),
                child: Text(m['notes'],
                    style: const TextStyle(fontSize: 13, color: Color(0xFF334155), height: 1.5)),
              ),
              const SizedBox(height: 16),
            ],

            // Photo
            if (photos.isNotEmpty) ...[
              const _SheetLabel('Meal Photo'),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Image.network(
                  photos[_photoIdx],
                  height: 200, width: double.infinity,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) {
                    final next = _photoIdx + 1;
                    if (next < photos.length) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted) setState(() => _photoIdx = next);
                      });
                    }
                    return Container(
                      height: 80,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Center(child: Icon(Icons.broken_image_outlined, color: Color(0xFFcbd5e1), size: 32)),
                    );
                  },
                ),
              ),
              if (photos.length > 1) ...[
                const SizedBox(height: 6),
                Center(child: Text('${_photoIdx + 1}/${photos.length}',
                    style: const TextStyle(fontSize: 10, color: Color(0xFF94a3b8), fontWeight: FontWeight.w600))),
              ],
            ],
          ]),
        )),
      ]),
    );
  }

  String _formatDate(String raw) {
    try {
      return DateFormat('EEE, dd MMM yyyy').format(DateTime.parse(raw));
    } catch (_) { return raw; }
  }
}

class _MacroBox extends StatelessWidget {
  final String value, label;
  final Color color;
  const _MacroBox(this.value, this.label, this.color);
  @override
  Widget build(BuildContext context) => Expanded(child: Column(children: [
    Text(value, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: color)),
    const SizedBox(height: 2),
    Text(label, style: const TextStyle(fontSize: 9, color: Color(0xFF94a3b8), fontWeight: FontWeight.w600)),
  ]));
}

class _SheetLabel extends StatelessWidget {
  final String text;
  const _SheetLabel(this.text);
  @override
  Widget build(BuildContext context) => Text(text.toUpperCase(),
      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800,
          color: Color(0xFF94a3b8), letterSpacing: 0.8));
}
