import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/services/api_service.dart';

class TrainerFoodLibraryTab extends StatefulWidget {
  const TrainerFoodLibraryTab({super.key});

  @override
  State<TrainerFoodLibraryTab> createState() => _TrainerFoodLibraryTabState();
}

class _TrainerFoodLibraryTabState extends State<TrainerFoodLibraryTab> {
  static const _teal = Color(BrandHex.staff);
  bool _isLoading = true;
  List<dynamic> _foods = [];
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _fetchFoodLibrary();
  }

  Future<void> _fetchFoodLibrary() async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiService.get(ApiConstants.nutraTrainerFoodLibrary);
      final data = res.data['data'] ?? res.data;
      if (mounted) {
        setState(() => _foods = (data is List) ? data : []);
      }
    } catch (e) {
      debugPrint('Error fetching food library: $e');
    }
    if (mounted) setState(() => _isLoading = false);
  }

  // Reads protein/carbs/fats from the nested `macros` object the backend
  // stores, falling back to flat fields for any legacy records.
  num _macro(dynamic food, String key) {
    final macros = (food['macros'] is Map) ? food['macros'] as Map : const {};
    return num.tryParse((macros[key] ?? food[key] ?? 0).toString()) ?? 0;
  }

  /// Shows the stored value as-is (web never rounds macros) instead of
  /// flooring decimals to whole grams.
  String _fmt(num v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

  String _servingOf(dynamic food) =>
      (food['servingSize'] ?? food['serving'] ?? food['servingUnit'] ?? '100g').toString();

  void _showFoodModal({dynamic food}) {
    final isEditing = food != null;
    final nameCtrl = TextEditingController(text: isEditing ? food['name'] : '');
    final calsCtrl = TextEditingController(text: isEditing ? (food['calories'] ?? 0).toString() : '');
    final proCtrl = TextEditingController(text: isEditing ? _macro(food, 'protein').toString() : '');
    final carbCtrl = TextEditingController(text: isEditing ? _macro(food, 'carbs').toString() : '');
    final fatCtrl = TextEditingController(text: isEditing ? _macro(food, 'fats').toString() : '');
    final servCtrl = TextEditingController(text: isEditing ? _servingOf(food) : '100g');

    showDialog(
      context: context,
      builder: (_) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(32)),
        insetPadding: const EdgeInsets.all(20),
        child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(maxHeight: 640),
          padding: const EdgeInsets.all(28),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(isEditing ? 'Edit Food Item' : 'Add Custom Food Item', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Color(0xFF0f172a))),
                    IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded, color: Color(0xFF64748b))),
                  ],
                ),
                const SizedBox(height: 16),
                _modalInput('Food Name', 'e.g. Greek Yogurt 0%', nameCtrl),
                const SizedBox(height: 16),
                _modalInput('Serving Unit', 'e.g. 100g or 1 cup', servCtrl),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(child: _modalInput('Calories', 'kcal', calsCtrl, isNum: true)),
                    const SizedBox(width: 12),
                    Expanded(child: _modalInput('Protein', 'grams', proCtrl, isNum: true)),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(child: _modalInput('Carbs', 'grams', carbCtrl, isNum: true)),
                    const SizedBox(width: 12),
                    Expanded(child: _modalInput('Fats', 'grams', fatCtrl, isNum: true)),
                  ],
                ),
                const SizedBox(height: 28),
                Row(
                  children: [
                    Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(context), style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16), side: const BorderSide(color: Color(0xFFe2e8f0)), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))), child: const Text('Cancel', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF64748b))))),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () async {
                          if (nameCtrl.text.isEmpty || calsCtrl.text.isEmpty) return;
                          // Match the backend Food schema: macros are nested and
                          // the serving string is stored as `servingSize`.
                          final payload = {
                            'name': nameCtrl.text.trim(),
                            'servingSize': servCtrl.text.trim(),
                            'calories': num.tryParse(calsCtrl.text) ?? 0,
                            'macros': {
                              'protein': num.tryParse(proCtrl.text) ?? 0,
                              'carbs': num.tryParse(carbCtrl.text) ?? 0,
                              'fats': num.tryParse(fatCtrl.text) ?? 0,
                            },
                          };

                          bool saved = false;
                          try {
                            final id = (food?['_id'] ?? food?['id'])?.toString();
                            if (isEditing && id != null && id.isNotEmpty) {
                              await ApiService.put(ApiConstants.nutraTrainerFoodLibraryItem(id), data: payload);
                            } else {
                              await ApiService.post(ApiConstants.nutraTrainerFoodLibrary, data: payload);
                            }
                            saved = true;
                          } catch (e) {
                            debugPrint('Error saving food: $e');
                          }

                          if (!mounted) return;
                          Navigator.pop(context);
                          if (saved) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(isEditing ? 'Food item updated!' : 'Food item added!'), backgroundColor: Colors.green));
                            await _fetchFoodLibrary();
                          } else {
                            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Failed to save food item'), backgroundColor: Colors.red));
                          }
                        },
                        style: ElevatedButton.styleFrom(backgroundColor: _teal, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)), elevation: 0),
                        child: const Text('Save Food', style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _modalInput(String label, String hint, TextEditingController ctrl, {bool isNum = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
        const SizedBox(height: 6),
        TextField(
          controller: ctrl,
          keyboardType: isNum ? TextInputType.number : TextInputType.text,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF0f172a)),
          decoration: InputDecoration(hintText: hint, hintStyle: const TextStyle(color: Color(0xFF94a3b8)), filled: true, fillColor: const Color(0xFFf8fafc), border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none), contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14)),
        ),
      ],
    );
  }

  Widget _macroBadge(String label, String val, Color c) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
      child: Column(
        children: [
          Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: c)),
          const SizedBox(height: 2),
          Text(val, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Color(0xFF0f172a))),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: _teal));
    }

    final filtered = _foods.where((f) {
      return (f['name'] ?? '').toString().toLowerCase().contains(_searchQuery.toLowerCase());
    }).toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Nutrition Database', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Color(0xFF0f172a)), maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 4),
                    Text('${filtered.length} verified food items & macro profiles', style: const TextStyle(fontSize: 13, color: Color(0xFF64748b)), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                onPressed: () => _showFoodModal(),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Add Food'),
                style: ElevatedButton.styleFrom(backgroundColor: _teal, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)), elevation: 0),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFe2e8f0))),
            child: TextField(
              onChanged: (v) => setState(() => _searchQuery = v),
              style: const TextStyle(fontSize: 14, color: Color(0xFF0f172a)),
              decoration: const InputDecoration(hintText: 'Search food item...', hintStyle: TextStyle(color: Color(0xFF94a3b8)), border: InputBorder.none, prefixIcon: Icon(Icons.search_rounded, color: Color(0xFF94a3b8), size: 20)),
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
                        Icon(Icons.fastfood_rounded, size: 64, color: Colors.grey.shade300),
                        const SizedBox(height: 16),
                        const Text('No Food Items Found', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF64748b))),
                      ],
                    ),
                  ),
                )
              : GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 380,
                    mainAxisExtent: 220,
                    crossAxisSpacing: 20,
                    mainAxisSpacing: 20,
                  ),
                  itemCount: filtered.length,
                  itemBuilder: (_, i) {
                    final item = filtered[i];
                    final String cals = _fmt(num.tryParse((item['calories'] ?? 0).toString()) ?? 0);
                    final String pro = _fmt(_macro(item, 'protein'));
                    final String carb = _fmt(_macro(item, 'carbs'));
                    final String fat = _fmt(_macro(item, 'fats'));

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
                                child: Text(item['name'] ?? '', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: Color(0xFF0f172a)), maxLines: 2, overflow: TextOverflow.ellipsis),
                              ),
                              IconButton(
                                icon: const Icon(Icons.edit_rounded, size: 20, color: Color(0xFF64748b)),
                                onPressed: () => _showFoodModal(food: item),
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                              ),
                              Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: const Color(BrandHex.staffTint), borderRadius: BorderRadius.circular(10)), child: Text('$cals kcal', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: _teal))),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text('Serving: ${_servingOf(item)}', style: const TextStyle(fontSize: 12, color: Color(0xFF64748b), fontWeight: FontWeight.bold)),
                          const Spacer(),
                          Row(
                            children: [
                              Expanded(child: _macroBadge('PROTEIN', '${pro}g', Colors.indigo)),
                              const SizedBox(width: 8),
                              Expanded(child: _macroBadge('CARBS', '${carb}g', Colors.amber.shade800)),
                              const SizedBox(width: 8),
                              Expanded(child: _macroBadge('FATS', '${fat}g', Colors.redAccent)),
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
