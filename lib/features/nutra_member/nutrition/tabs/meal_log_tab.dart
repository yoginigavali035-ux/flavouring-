import 'package:flutter/material.dart';
import 'package:nutraite/core/brand/brand.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/constants/api_constants.dart';

class MealLogTab extends StatefulWidget {
  const MealLogTab({Key? key}) : super(key: key);
  @override
  State<MealLogTab> createState() => _MealLogTabState();
}

class _MealLogTabState extends State<MealLogTab> {
  bool _isLoading = true;
  List<dynamic> _logs = [];
  bool _showForm = false;

  final _nameCtrl     = TextEditingController();
  final _calCtrl      = TextEditingController();
  final _proteinCtrl  = TextEditingController();
  final _carbsCtrl    = TextEditingController();
  final _fatCtrl      = TextEditingController();
  String _mealType    = 'Breakfast';

  static const _teal    = Color(BrandHex.staff);
  static const _green   = Color(0xFF059669);

  @override
  void initState() { super.initState(); _fetch(); }

  @override
  void dispose() {
    _nameCtrl.dispose(); _calCtrl.dispose();
    _proteinCtrl.dispose(); _carbsCtrl.dispose(); _fatCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetch() async {
    try {
      final r = await ApiService.get(ApiConstants.nutraMemberMealLog);
      if (r.data['success'] == true) {
        setState(() => _logs = r.data['data'] ?? []);
      }
    } catch (_) {} finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _saveMeal() async {
    if (_nameCtrl.text.isEmpty || _calCtrl.text.isEmpty) {
      _snack('Name and calories are required', Colors.red);
      return;
    }
    try {
      final r = await ApiService.post(ApiConstants.nutraMemberMealLog, data: {
        'mealType': _mealType,
        'name':     _nameCtrl.text,
        'calories': int.tryParse(_calCtrl.text) ?? 0,
        'protein':  int.tryParse(_proteinCtrl.text) ?? 0,
        'carbs':    int.tryParse(_carbsCtrl.text) ?? 0,
        'fat':      int.tryParse(_fatCtrl.text) ?? 0,
      });
      if (r.data['success'] == true) {
        _snack('Meal saved!', _green);
        _clearForm();
        _fetch();
      }
    } catch (_) {
      _snack('Failed to save meal', Colors.red);
    }
  }

  void _clearForm() {
    _nameCtrl.clear(); _calCtrl.clear();
    _proteinCtrl.clear(); _carbsCtrl.clear(); _fatCtrl.clear();
    setState(() { _showForm = false; _mealType = 'Breakfast'; });
  }

  void _snack(String msg, Color bg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg, style: const TextStyle(fontWeight: FontWeight.w600)),
      backgroundColor: bg,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
    ));
  }

  int get _totalCalories =>
      _logs.fold(0, (s, m) => s + (int.tryParse(m['calories']?.toString() ?? '0') ?? 0));

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator(color: _teal));
    return RefreshIndicator(
      onRefresh: _fetch,
      color: _teal,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Header stats
          _buildHeader(),
          const SizedBox(height: 16),
          // Add / Cancel button row
          if (!_showForm) _buildActionButtons(),
          // Add Meal Form
          if (_showForm) _buildAddForm(),
          const SizedBox(height: 20),
          // Meals list
          _buildMealList(),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF059669), Color(0xFF047857)],
          begin: Alignment.topLeft, end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(color: _green.withOpacity(0.3), blurRadius: 16, offset: const Offset(0, 6))],
      ),
      child: Row(children: [
        const Icon(Icons.local_fire_department_rounded, color: Colors.white, size: 36),
        const SizedBox(width: 16),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('$_totalCalories kcal',
              style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w900)),
          Text('${_logs.length} meals logged today',
              style: TextStyle(color: Colors.white.withOpacity(0.8), fontSize: 12, fontWeight: FontWeight.w600)),
        ]),
      ]),
    );
  }

  Widget _buildActionButtons() {
    return Row(children: [
      Expanded(
        child: _Btn(
          label: '+ Add Meal', color: _teal, outlined: false,
          onTap: () => setState(() => _showForm = true),
        ),
      ),
    ]);
  }

  Widget _buildAddForm() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFe2e8f0)),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 10, offset: const Offset(0,4))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Add Meal', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: Color(BrandHex.staffDark))),
        const SizedBox(height: 16),
        // Meal type dropdown
        DropdownButtonFormField<String>(
          value: _mealType,
          decoration: _inputDec('Meal Type', Icons.restaurant_outlined),
          items: ['Breakfast','Lunch','Dinner','Snack']
              .map((t) => DropdownMenuItem(value: t, child: Text(t)))
              .toList(),
          onChanged: (v) => setState(() => _mealType = v!),
        ),
        const SizedBox(height: 12),
        TextField(controller: _nameCtrl, decoration: _inputDec('Meal Name', Icons.edit_outlined)),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: _MacroField(_calCtrl, 'Calories', Colors.orange, 'kcal')),
          const SizedBox(width: 8),
          Expanded(child: _MacroField(_proteinCtrl, 'Protein', Colors.red, 'g')),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: _MacroField(_carbsCtrl, 'Carbs', Colors.blue, 'g')),
          const SizedBox(width: 8),
          Expanded(child: _MacroField(_fatCtrl, 'Fat', Colors.amber, 'g')),
        ]),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: _Btn(label: 'Cancel', color: const Color(0xFF64748b), outlined: true, onTap: _clearForm)),
          const SizedBox(width: 12),
          Expanded(child: _Btn(label: 'Save Meal', color: _teal, outlined: false, onTap: _saveMeal)),
        ]),
      ]),
    );
  }

  InputDecoration _inputDec(String hint, IconData icon) => InputDecoration(
    hintText: hint,
    prefixIcon: Icon(icon, size: 18, color: const Color(0xFF94a3b8)),
    filled: true, fillColor: const Color(0xFFF8FAF5),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
  );

  Widget _buildMealList() {
    if (_logs.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(40),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFe2e8f0)),
        ),
        child: const Column(children: [
          Icon(Icons.no_meals_outlined, size: 48, color: Color(0xFFcbd5e1)),
          SizedBox(height: 12),
          Text('No meals logged yet today.',
              style: TextStyle(color: Color(0xFF94a3b8), fontWeight: FontWeight.w600)),
        ]),
      );
    }
    return Column(children: _logs.map<Widget>((m) => _MealCard(meal: m)).toList());
  }
}

// ── Compact macro input ───────────────────────────────────────────────────────
class _MacroField extends StatelessWidget {
  final TextEditingController ctrl;
  final String label;
  final Color color;
  final String unit;
  const _MacroField(this.ctrl, this.label, this.color, this.unit);

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: ctrl,
      keyboardType: TextInputType.number,
      style: TextStyle(fontWeight: FontWeight.w700, color: color, fontSize: 14),
      decoration: InputDecoration(
        hintText: '$label ($unit)',
        hintStyle: TextStyle(color: color.withOpacity(0.5), fontSize: 12),
        filled: true,
        fillColor: color.withOpacity(0.06),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: color.withOpacity(0.2))),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: color.withOpacity(0.2))),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: color, width: 1.5)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      ),
    );
  }
}

// ── Meal card ─────────────────────────────────────────────────────────────────
class _MealCard extends StatelessWidget {
  final dynamic meal;
  const _MealCard({required this.meal});

  static const _colors = {
    'Breakfast': Color(0xFFf59e0b),
    'Lunch':     Color(BrandHex.staff),
    'Dinner':    Color(0xFF7c3aed),
    'Snack':     Color(0xFF0ea5e9),
  };

  @override
  Widget build(BuildContext context) {
    final type  = meal['mealType'] ?? 'Meal';
    final color = _colors[type] ?? const Color(BrandHex.staff);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFe2e8f0)),
      ),
      child: Row(children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(12)),
          child: Icon(Icons.restaurant_outlined, color: color, size: 20),
        ),
        const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(type, style: TextStyle(fontSize: 9, color: color, fontWeight: FontWeight.w800, letterSpacing: 0.5)),
          Text(meal['name'] ?? '-',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: Color(BrandHex.staffDark))),
          const SizedBox(height: 4),
          Row(children: [
            _MacroBadge('P', meal['protein'], Colors.red),
            const SizedBox(width: 4),
            _MacroBadge('C', meal['carbs'], Colors.blue),
            const SizedBox(width: 4),
            _MacroBadge('F', meal['fat'], Colors.amber),
          ]),
        ])),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
              color: color.withOpacity(0.08),
              borderRadius: BorderRadius.circular(20)),
          child: Text('${meal['calories'] ?? 0} kcal',
              style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w800)),
        ),
      ]),
    );
  }
}

class _MacroBadge extends StatelessWidget {
  final String label;
  final dynamic value;
  final Color color;
  const _MacroBadge(this.label, this.value, this.color);

  @override
  Widget build(BuildContext context) {
    if (value == null) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: color.withOpacity(0.08), borderRadius: BorderRadius.circular(6)),
      child: Text('$label: ${value}g',
          style: TextStyle(fontSize: 9, color: color, fontWeight: FontWeight.w700)),
    );
  }
}

// ── Generic button ────────────────────────────────────────────────────────────
class _Btn extends StatelessWidget {
  final String label;
  final Color color;
  final bool outlined;
  final VoidCallback onTap;
  const _Btn({required this.label, required this.color, required this.outlined, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: outlined
          ? OutlinedButton(
              onPressed: onTap,
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: color),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w700)),
            )
          : ElevatedButton(
              onPressed: onTap,
              style: ElevatedButton.styleFrom(
                backgroundColor: color,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: Text(label,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
            ),
    );
  }
}
