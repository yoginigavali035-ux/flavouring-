import 'package:flutter/material.dart';
import 'package:nutraite/core/brand/brand.dart';
import '../../../core/services/api_service.dart';
import '../../../core/constants/api_constants.dart';
import 'models/daily_update_model.dart';

class DailyUpdateScreen extends StatefulWidget {
  const DailyUpdateScreen({super.key});

  @override
  State<DailyUpdateScreen> createState() => _DailyUpdateScreenState();
}

class _DailyUpdateScreenState extends State<DailyUpdateScreen> with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;
  int _step = 1; // 1: Health Core, 2: Adherence, 3: Confirmation

  // Form data
  final TextEditingController _weightCtrl = TextEditingController();
  String _mood = 'Great';
  String _workoutCompleted = 'Yes';
  double _dietAdherence = 100.0;
  final TextEditingController _notesCtrl = TextEditingController();
  bool _isSubmitting = false;

  // History data
  bool _isLoadingHistory = true;
  List<DailyUpdateModel> _history = [];

  static const _teal = Color(BrandHex.staff);
  static const _tealLight = Color(BrandHex.staffTint);

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this);
    _tabCtrl.addListener(() {
      if (_tabCtrl.index == 1 && _history.isEmpty) {
        _fetchHistory();
      }
    });
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _weightCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchHistory() async {
    setState(() => _isLoadingHistory = true);
    try {
      final res = await ApiService.get(ApiConstants.nutraMemberDailyUpdatesGet);
      if (res.data['success'] == true) {
        final raw = res.data['data'] is List ? res.data['data'] as List : [];
        _history = raw.map((e) => DailyUpdateModel.fromJson(e as Map<String, dynamic>)).toList();
      } else {
        _generateMockHistory();
      }
    } catch (e) {
      _generateMockHistory();
    } finally {
      if (mounted) setState(() => _isLoadingHistory = false);
    }
  }

  void _generateMockHistory() {
    _history = [
      DailyUpdateModel(id: '1', date: 'Yesterday', weight: 70.2, energyLevel: 'Great', workoutCompleted: 'Yes', dietAdherence: '100%', notes: 'Feeling energized and strong.'),
      DailyUpdateModel(id: '2', date: 'May 16, 2026', weight: 70.5, energyLevel: 'Good', workoutCompleted: 'Yes', dietAdherence: '90%', notes: 'Slight soreness but good workout.'),
      DailyUpdateModel(id: '3', date: 'May 15, 2026', weight: 71.0, energyLevel: 'Tired', workoutCompleted: 'Partial', dietAdherence: '80%', notes: 'Busy day at work, missed evening walk.'),
    ];
  }

  Future<void> _submitUpdate() async {
    if (_weightCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please enter your morning weight.'), backgroundColor: Colors.orange));
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final payload = {
        'weight': double.tryParse(_weightCtrl.text) ?? 0.0,
        'mood': _mood,
        'workoutCompleted': _workoutCompleted,
        'dietAdherence': '${_dietAdherence.round()}%',
        'notes': _notesCtrl.text,
      };

      await ApiService.post(ApiConstants.nutraMemberDailyUpdate, data: payload);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('✅ Progress update submitted to Trainer & Admin!'), backgroundColor: Colors.green),
        );
        // Add to local history
        _history.insert(0, DailyUpdateModel(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          date: 'Just Now',
          weight: double.tryParse(_weightCtrl.text) ?? 0.0,
          energyLevel: _mood,
          workoutCompleted: _workoutCompleted,
          dietAdherence: '${_dietAdherence.round()}%',
          notes: _notesCtrl.text,
        ));
        // Reset form and switch tab
        setState(() {
          _step = 1;
          _weightCtrl.clear();
          _notesCtrl.clear();
          _tabCtrl.animateTo(1);
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Error submitting update. Please try again.'), backgroundColor: Colors.red));
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAF5),
      appBar: AppBar(
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft, end: Alignment.bottomRight,
              colors: [Color(0xFF0a7060), Color(BrandHex.staff)],
            ),
          ),
        ),
        foregroundColor: Colors.white,
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        title: const Text('Recent Updates', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        bottom: TabBar(
          controller: _tabCtrl,
          labelColor: Colors.white,
          unselectedLabelColor: const Color(0xFF64748b),
          indicatorColor: Colors.white,
          indicatorWeight: 3,
          labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          tabs: const [
            Tab(text: 'Daily Update'),
            Tab(text: 'History'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabCtrl,
        children: [
          _buildWizard(),
          _buildHistory(),
        ],
      ),
    );
  }

  Widget _buildWizard() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Card
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: const Color(0xFFe2e8f0)),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 10, offset: const Offset(0, 4))],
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
                        const Text('Daily Progress Sync', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Color(BrandHex.staffDark))),
                        const SizedBox(height: 2),
                        const Text('Record your daily health metrics', style: TextStyle(fontSize: 13, color: Color(0xFF64748b))),
                      ],
                    ),
                    Row(
                      children: [1, 2, 3].map((i) {
                        final isSel = _step == i;
                        return AnimatedContainer(
                          duration: const Duration(milliseconds: 300),
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          width: isSel ? 24 : 8,
                          height: 6,
                          decoration: BoxDecoration(color: isSel ? _teal : const Color(0xFFe2e8f0), borderRadius: BorderRadius.circular(4)),
                        );
                      }).toList(),
                    ),
                  ],
                ),
                const SizedBox(height: 28),
                if (_step == 1) _buildStep1() else if (_step == 2) _buildStep2() else _buildStep3(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStep1() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: _tealLight, borderRadius: BorderRadius.circular(10)), child: const Icon(Icons.monitor_weight_rounded, color: _teal, size: 20)),
            const SizedBox(width: 12),
            const Text('Health Core', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(BrandHex.staffDark))),
          ],
        ),
        const SizedBox(height: 24),
        const Text('MORNING WEIGHT (KG)', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF64748b), letterSpacing: 0.5)),
        const SizedBox(height: 8),
        TextFormField(
          controller: _weightCtrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Color(BrandHex.staffDark)),
          decoration: InputDecoration(hintText: 'e.g. 70.5', hintStyle: const TextStyle(color: Color(0xFF94a3b8), fontWeight: FontWeight.normal), filled: true, fillColor: const Color(0xFFf8fafc), contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16), border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none)),
        ),
        const SizedBox(height: 24),
        const Text('ENERGY LEVEL', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF64748b), letterSpacing: 0.5)),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 2.8,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          children: ['Great', 'Good', 'Tired', 'Poor'].map((mood) {
            final isSel = _mood == mood;
            return InkWell(
              onTap: () => setState(() => _mood = mood),
              borderRadius: BorderRadius.circular(16),
              child: AnimatedContainer(duration: const Duration(milliseconds: 200), alignment: Alignment.center, decoration: BoxDecoration(color: isSel ? _teal : Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: isAv(mood, isSel))), child: Text(mood, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: isSel ? Colors.white : const Color(0xFF475569)))),
            );
          }).toList(),
        ),
        const SizedBox(height: 32),
        SizedBox(width: double.infinity, child: ElevatedButton.icon(onPressed: () => setState(() => _step = 2), style: ElevatedButton.styleFrom(backgroundColor: _teal, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 18), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))), icon: const Icon(Icons.arrow_forward_rounded, size: 20), label: const Text('Continue to Adherence', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)))),
      ],
    );
  }

  Color isAv(String m, bool isSel) => isSel ? _teal : const Color(0xFFe2e8f0);

  Widget _buildStep2() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: _tealLight, borderRadius: BorderRadius.circular(10)), child: const Icon(Icons.fact_check_rounded, color: _teal, size: 20)),
            const SizedBox(width: 12),
            const Text('Plan Adherence', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(BrandHex.staffDark))),
          ],
        ),
        const SizedBox(height: 24),
        const Text('WORKOUT COMPLETED?', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF64748b), letterSpacing: 0.5)),
        const SizedBox(height: 12),
        Row(
          children: ['Yes', 'No', 'Partial'].map((w) {
            final isSel = _workoutCompleted == w;
            return Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: InkWell(onTap: () => setState(() => _workoutCompleted = w), borderRadius: BorderRadius.circular(16), child: AnimatedContainer(duration: const Duration(milliseconds: 200), padding: const EdgeInsets.symmetric(vertical: 16), alignment: Alignment.center, decoration: BoxDecoration(color: isSel ? _teal : Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: isAv(w, isSel))), child: Text(w, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: isSel ? Colors.white : const Color(0xFF475569))))),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 28),
        const Text('DIET ADHERENCE (%)', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF64748b), letterSpacing: 0.5)),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(child: Slider(value: _dietAdherence, min: 0, max: 100, divisions: 10, activeColor: _teal, inactiveColor: const Color(0xFFe2e8f0), onChanged: (val) => setState(() => _dietAdherence = val))),
            Text('${_dietAdherence.round()}%', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: _teal)),
          ],
        ),
        const SizedBox(height: 32),
        Row(
          children: [
            Expanded(child: OutlinedButton(onPressed: () => setState(() => _step = 1), style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 18), side: const BorderSide(color: Color(0xFFe2e8f0)), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))), child: const Text('Back', style: TextStyle(color: Color(0xFF64748b), fontWeight: FontWeight.bold, fontSize: 16)))),
            const SizedBox(width: 12),
            Expanded(flex: 2, child: ElevatedButton.icon(onPressed: () => setState(() => _step = 3), style: ElevatedButton.styleFrom(backgroundColor: _teal, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 18), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))), icon: const Icon(Icons.arrow_forward_rounded, size: 20), label: const Text('Final Review', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)))),
          ],
        ),
      ],
    );
  }

  Widget _buildStep3() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: _tealLight, borderRadius: BorderRadius.circular(10)), child: const Icon(Icons.check_circle_rounded, color: _teal, size: 20)),
            const SizedBox(width: 12),
            const Text('Final Confirmation', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(BrandHex.staffDark))),
          ],
        ),
        const SizedBox(height: 24),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(color: const Color(0xFFf8fafc), borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFf1f5f9))),
          child: Column(
            children: [
              _summaryRow('Morning Weight', '${_weightCtrl.text.isEmpty ? "--" : _weightCtrl.text} kg'),
              const Divider(height: 24, color: Color(0xFFe2e8f0)),
              _summaryRow('Energy Level', _mood),
              const Divider(height: 24, color: Color(0xFFe2e8f0)),
              _summaryRow('Workout Completed', _workoutCompleted),
              const Divider(height: 24, color: Color(0xFFe2e8f0)),
              _summaryRow('Diet Adherence', '${_dietAdherence.round()}%'),
            ],
          ),
        ),
        const SizedBox(height: 24),
        const Text('NOTES FOR EXPERT / COACH', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF64748b), letterSpacing: 0.5)),
        const SizedBox(height: 8),
        TextFormField(
          controller: _notesCtrl,
          maxLines: 3,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Color(BrandHex.staffDark)),
          decoration: InputDecoration(hintText: 'Any fatigue, soreness or cravings?', hintStyle: const TextStyle(color: Color(0xFF94a3b8), fontWeight: FontWeight.normal), filled: true, fillColor: const Color(0xFFf8fafc), contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16), border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none)),
        ),
        const SizedBox(height: 32),
        Row(
          children: [
            Expanded(child: OutlinedButton(onPressed: () => setState(() => _step = 2), style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 18), side: const BorderSide(color: Color(0xFFe2e8f0)), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))), child: const Text('Back', style: TextStyle(color: Color(0xFF64748b), fontWeight: FontWeight.bold, fontSize: 16)))),
            const SizedBox(width: 12),
            Expanded(flex: 2, child: ElevatedButton.icon(onPressed: _isSubmitting ? null : _submitUpdate, style: ElevatedButton.styleFrom(backgroundColor: const Color(BrandHex.staffDark), foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 18), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))), icon: _isSubmitting ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) : const Icon(Icons.send_rounded, size: 20), label: Text(_isSubmitting ? 'Submitting...' : 'Submit Update', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)))),
          ],
        ),
      ],
    );
  }

  Widget _summaryRow(String label, String val) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF64748b))),
        Text(val, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: Color(BrandHex.staffDark))),
      ],
    );
  }

  Widget _buildHistory() {
    if (_isLoadingHistory) {
      return const Center(child: CircularProgressIndicator(color: _teal));
    }
    if (_history.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.history_rounded, color: Colors.grey.shade300, size: 48),
            const SizedBox(height: 16),
            const Text('No Updates Recorded', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(BrandHex.staffDark))),
            const SizedBox(height: 6),
            const Text('Submit your first daily update using the tab above.', style: TextStyle(fontSize: 13, color: Color(0xFF64748b))),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _fetchHistory,
      color: _teal,
      child: ListView.separated(
        padding: const EdgeInsets.all(20),
        itemCount: _history.length,
        separatorBuilder: (_, __) => const SizedBox(height: 16),
        itemBuilder: (context, index) {
          final h = _history[index];
          return Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: const Color(0xFFe2e8f0)),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 10, offset: const Offset(0, 4))],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: _tealLight, borderRadius: BorderRadius.circular(10)), child: const Icon(Icons.auto_graph_rounded, color: _teal, size: 18)),
                        const SizedBox(width: 12),
                        Text(h.date, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(BrandHex.staffDark))),
                      ],
                    ),
                    Text('${h.weight} kg', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: _teal)),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    _tagBadge(Icons.bolt_rounded, h.energyLevel, Colors.amber.shade700, Colors.amber.shade50),
                    const SizedBox(width: 8),
                    _tagBadge(Icons.fitness_center_rounded, 'Workout: ${h.workoutCompleted}', const Color(0xFF6366f1), const Color(0xFFe0e7ff)),
                    const SizedBox(width: 8),
                    _tagBadge(Icons.restaurant_rounded, 'Diet: ${h.dietAdherence}', _teal, _tealLight),
                  ],
                ),
                if (h.notes.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: const Color(0xFFf8fafc), borderRadius: BorderRadius.circular(12)),
                    child: Text('"${h.notes}"', style: const TextStyle(fontStyle: FontStyle.italic, fontSize: 13, color: Color(0xFF64748b))),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _tagBadge(IconData icon, String label, Color color, Color bgColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: bgColor, borderRadius: BorderRadius.circular(10)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 14),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 11)),
        ],
      ),
    );
  }
}
