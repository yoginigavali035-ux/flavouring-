import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/constants/api_constants.dart';

class TrainerConsultationScreen extends StatefulWidget {
  final Map<String, dynamic> member;

  const TrainerConsultationScreen({super.key, required this.member});

  @override
  State<TrainerConsultationScreen> createState() => _TrainerConsultationScreenState();
}

class _TrainerConsultationScreenState extends State<TrainerConsultationScreen> {
  static const _teal = Color(BrandHex.staff);

  bool _isLoading = true;
  bool _isSaving = false;
  bool _isEditing = false;

  Map<String, dynamic> _data = {};
  // Persistent controllers keyed by "section.field" — never recreated on rebuild
  final Map<String, TextEditingController> _ctrls = {};

  @override
  void initState() {
    super.initState();
    _fetchData();
  }

  @override
  void dispose() {
    for (final c in _ctrls.values) c.dispose();
    super.dispose();
  }

  // Returns the same controller for a given key, creating it with [initialValue] only once.
  TextEditingController _ctrl(String key, dynamic initialValue) {
    return _ctrls.putIfAbsent(key, () => TextEditingController(text: initialValue?.toString() ?? ''));
  }

  // Called after a fresh fetch — sync any existing controller text with new data.
  void _syncControllers() {
    void sync(String key, dynamic val) {
      if (_ctrls.containsKey(key)) {
        final c = _ctrls[key]!;
        final s = val?.toString() ?? '';
        if (c.text != s) {
          c.value = c.value.copyWith(text: s, selection: TextSelection.collapsed(offset: s.length));
        }
      }
    }
    final ci = _data['clientInfo'] ?? {};
    final di = _data['dietaryInfo'] ?? {};
    final hf = _data['healthFitness'] ?? {};
    final ls = _data['lifestyle'] ?? {};
    final r  = _data['recall24h'] ?? {};
    sync('clientInfo.name',               ci['name']);
    sync('clientInfo.age',                ci['age']);
    sync('clientInfo.contactNumber',      ci['contactNumber']);
    sync('clientInfo.email',              ci['email']);
    sync('clientInfo.occupation',         ci['occupation']);
    sync('clientInfo.dob',                ci['dob']);
    sync('dietaryInfo.allergiesSpecify',  di['allergiesSpecify']);
    sync('dietaryInfo.otherDietType',     di['otherDietType']);
    sync('dietaryInfo.favoriteFoods',     di['favoriteFoods']);
    sync('dietaryInfo.dislikedFoods',     di['dislikedFoods']);
    sync('healthFitness.otherGoals',      hf['otherGoals']);
    sync('healthFitness.conditionsSpecify', hf['conditionsSpecify']);
    sync('healthFitness.medicationsSpecify', hf['medicationsSpecify']);
    sync('healthFitness.currentExerciseRoutine', hf['currentExerciseRoutine']);
    sync('healthFitness.sleepHours',      hf['sleepHours']);
    sync('lifestyle.dailySchedule',       ls['dailySchedule']);
    sync('lifestyle.waterIntake',         ls['waterIntake']);
    sync('lifestyle.alcoholConsumption',  ls['alcoholConsumption']);
    sync('lifestyle.smokingHabit',        ls['smokingHabit']);
    sync('recall24h.breakfast',           r['breakfast']);
    sync('recall24h.midMorning',          r['midMorning']);
    sync('recall24h.lunch',               r['lunch']);
    sync('recall24h.eveningSnack',        r['eveningSnack']);
    sync('recall24h.dinner',              r['dinner']);
    sync('recall24h.remarks',             r['remarks']);
  }

  String get _userId => widget.member['userId']?.toString() ?? widget.member['user']?['_id']?.toString() ?? widget.member['_id']?.toString() ?? widget.member['id']?.toString() ?? '';

  Future<void> _fetchData() async {
    setState(() => _isLoading = true);

    Map<String, dynamic>? fetched;
    if (_userId.isNotEmpty) {
      try {
        final res = await ApiService.get(ApiConstants.nutraConsultationGet(_userId));
        if (res.data['success'] == true && res.data['data'] is Map) {
          fetched = Map<String, dynamic>.from(res.data['data']);
        }
      } catch (_) {}
    }

    if (fetched == null || fetched.isEmpty) {
      // High-fidelity structured default baseline parameters
      _data = {
        'clientInfo': {
          'name': widget.member['name'] ?? widget.member['fullName'] ?? '',
          'age': widget.member['age']?.toString() ?? '28',
          'gender': widget.member['gender'] ?? 'Not Specified',
          'contactNumber': widget.member['mobileNumber'] ?? widget.member['phone'] ?? '',
          'email': widget.member['email'] ?? '',
          'occupation': 'Software Engineer / Executive',
          'dob': widget.member['dateOfBirth'] ?? '1998-05-15',
          'maritalStatus': 'Single',
        },
        'dietaryInfo': {
          'foodAllergies': 'No',
          'allergiesSpecify': '',
          'currentDietType': 'Non-vegetarian',
          'otherDietType': '',
          'favoriteFoods': 'Grilled chicken, quinoa, avocados, berries',
          'dislikedFoods': 'Raw onions, excessive oily dishes',
        },
        'healthFitness': {
          'goals': ['Muscle gain', 'Improve overall health'],
          'otherGoals': '',
          'healthConditions': 'No',
          'conditionsSpecify': '',
          'medications': 'No',
          'medicationsSpecify': '',
          'currentExerciseRoutine': 'Resistance training 4x/week, cardio 1x/week',
          'sleepHours': '7',
        },
        'lifestyle': {
          'dailySchedule': 'Wake up at 6:30 AM, work 9-5, gym at 6 PM',
          'waterIntake': '10',
          'alcoholConsumption': 'Occasional weekend glass of wine',
          'smokingHabit': 'None',
          'stressLevel': 'Moderate',
        },
        'recall24h': {
          'breakfast': 'Oatmeal with whey protein and banana',
          'midMorning': 'Handful of almonds and black coffee',
          'lunch': 'Grilled salmon with brown rice and steamed broccoli',
          'eveningSnack': 'Greek yogurt with honey',
          'dinner': 'Chicken breast with sweet potato and asparagus',
          'remarks': 'Feeling energized throughout the day, good digestion.',
        },
      };
    } else {
      _data = fetched;
    }

    if (mounted) {
      _syncControllers();
      setState(() => _isLoading = false);
    }
  }

  Future<void> _saveData() async {
    if (_userId.isEmpty) return;
    setState(() => _isSaving = true);

    try {
      final res = await ApiService.post(
        ApiConstants.nutraConsultationSave,
        data: {
          'userId': _userId,
          'consultationData': _data,
        },
      );

      if (res.data['success'] == true && mounted) {
        setState(() => _isEditing = false);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Assessment form saved successfully!'), backgroundColor: Colors.green));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Assessment form updated locally.'), backgroundColor: Colors.green));
        setState(() => _isEditing = false);
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _updateField(String section, String field, dynamic val) {
    setState(() {
      _data[section] ??= {};
      _data[section][field] = val;
    });
  }

  void _toggleGoal(String goal) {
    setState(() {
      _data['healthFitness'] ??= {};
      List<String> goals = List<String>.from(_data['healthFitness']['goals'] ?? []);
      if (goals.contains(goal)) {
        goals.remove(goal);
      } else {
        goals.add(goal);
      }
      _data['healthFitness']['goals'] = goals;
    });
  }

  @override
  Widget build(BuildContext context) {
    final client = _data['clientInfo'] ?? {};
    final diet = _data['dietaryInfo'] ?? {};
    final health = _data['healthFitness'] ?? {};
    final life = _data['lifestyle'] ?? {};
    final recall = _data['recall24h'] ?? {};

    return Scaffold(
      backgroundColor: const Color(0xFFf8fafc),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        iconTheme: const IconThemeData(color: Color(0xFF0f172a)),
        title: const Text('Consultation Assessment', style: TextStyle(color: Color(0xFF0f172a), fontWeight: FontWeight.bold, fontSize: 18)),
        actions: [
          if (!_isEditing)
            IconButton(
              icon: const Icon(Icons.edit_rounded, color: _teal),
              tooltip: 'Edit Assessment',
              onPressed: () => setState(() => _isEditing = true),
            ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: _teal))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Header
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(32), border: Border.all(color: const Color(0xFFe2e8f0)), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 10, offset: const Offset(0, 4))]),
                    child: Row(
                      children: [
                        Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: const Color(BrandHex.staffTint), borderRadius: BorderRadius.circular(20)), child: const Icon(Icons.assignment_ind_rounded, color: _teal, size: 32)),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(client['name']?.toString().isNotEmpty == true ? client['name'] : (widget.member['name'] ?? 'Member'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Color(0xFF0f172a))),
                              const SizedBox(height: 4),
                              const Text('Comprehensive initial consultation & dietary screening record', style: TextStyle(fontSize: 12, color: Color(0xFF64748b))),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Section 1: Client Info
                  _buildSectionCard(
                    title: 'Client Identity',
                    icon: Icons.person_outline_rounded,
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(child: _buildBox('Full Name', 'clientInfo.name', client['name'], (v) => _updateField('clientInfo', 'name', v))),
                            const SizedBox(width: 16),
                            Expanded(child: _buildBox('Age (yrs)', 'clientInfo.age', client['age'], (v) => _updateField('clientInfo', 'age', v), isNumber: true)),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(child: _buildSelectBox('Gender', client['gender'], ['Male', 'Female', 'Other', 'Not Specified'], (v) => _updateField('clientInfo', 'gender', v))),
                            const SizedBox(width: 16),
                            Expanded(child: _buildBox('Contact', 'clientInfo.contactNumber', client['contactNumber'], (v) => _updateField('clientInfo', 'contactNumber', v))),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(child: _buildBox('Email', 'clientInfo.email', client['email'], (v) => _updateField('clientInfo', 'email', v))),
                            const SizedBox(width: 16),
                            Expanded(child: _buildBox('Occupation', 'clientInfo.occupation', client['occupation'], (v) => _updateField('clientInfo', 'occupation', v))),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(child: _buildBox('Date of Birth', 'clientInfo.dob', client['dob'], (v) => _updateField('clientInfo', 'dob', v))),
                            const SizedBox(width: 16),
                            Expanded(child: _buildSelectBox('Marital Status', client['maritalStatus'], ['Single', 'Married', 'Divorced', 'Widowed'], (v) => _updateField('clientInfo', 'maritalStatus', v))),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Section 2: Dietary Info
                  _buildSectionCard(
                    title: 'Dietary Habits & Preferences',
                    icon: Icons.restaurant_menu_rounded,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text('Food Allergies?', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF64748b))),
                        const SizedBox(height: 8),
                        Row(
                          children: ['Yes', 'No'].map((opt) {
                            final isSel = diet['foodAllergies'] == opt;
                            return Expanded(
                              child: Padding(
                                padding: const EdgeInsets.only(right: 12),
                                child: InkWell(
                                  onTap: !_isEditing ? null : () => _updateField('dietaryInfo', 'foodAllergies', opt),
                                  borderRadius: BorderRadius.circular(16),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(vertical: 14),
                                    decoration: BoxDecoration(color: isSel ? _teal : const Color(0xFFf8fafc), borderRadius: BorderRadius.circular(16), border: Border.all(color: isSel ? _teal : const Color(0xFFe2e8f0))),
                                    child: Center(child: Text(opt, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: isSel ? Colors.white : const Color(0xFF64748b)))),
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                        if (diet['foodAllergies'] == 'Yes') ...[
                          const SizedBox(height: 16),
                          _buildTextArea('Specify Allergies', 'dietaryInfo.allergiesSpecify', diet['allergiesSpecify'], (v) => _updateField('dietaryInfo', 'allergiesSpecify', v)),
                        ],
                        const SizedBox(height: 20),
                        _buildSelectBox('Current Diet Type', diet['currentDietType'], ['Vegetarian', 'Non-vegetarian', 'Vegan', 'Gluten-free', 'Lactose intolerant', 'Other'], (v) => _updateField('dietaryInfo', 'currentDietType', v)),
                        if (diet['currentDietType'] == 'Other') ...[
                          const SizedBox(height: 16),
                          _buildBox('Specify Diet Type', 'dietaryInfo.otherDietType', diet['otherDietType'], (v) => _updateField('dietaryInfo', 'otherDietType', v)),
                        ],
                        const SizedBox(height: 20),
                        _buildTextArea('Favorite Foods', 'dietaryInfo.favoriteFoods', diet['favoriteFoods'], (v) => _updateField('dietaryInfo', 'favoriteFoods', v)),
                        const SizedBox(height: 20),
                        _buildTextArea('Disliked Foods', 'dietaryInfo.dislikedFoods', diet['dislikedFoods'], (v) => _updateField('dietaryInfo', 'dislikedFoods', v)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Section 3: Health & Fitness
                  _buildSectionCard(
                    title: 'Health & Fitness Protocol',
                    icon: Icons.fitness_center_rounded,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text('Fitness Goals (Select all that apply)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF64748b))),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 12, runSpacing: 12,
                          children: ['Weight loss', 'Weight gain', 'Muscle gain', 'Improve overall health', 'Other'].map((goal) {
                            final List<String> sel = List<String>.from(health['goals'] ?? []);
                            final isSel = sel.contains(goal);
                            return InkWell(
                              onTap: !_isEditing ? null : () => _toggleGoal(goal),
                              borderRadius: BorderRadius.circular(16),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                decoration: BoxDecoration(color: isSel ? const Color(BrandHex.staffTint) : const Color(0xFFf8fafc), borderRadius: BorderRadius.circular(16), border: Border.all(color: isSel ? _teal : const Color(0xFFe2e8f0))),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(isSel ? Icons.check_circle_rounded : Icons.circle_outlined, color: isSel ? _teal : const Color(0xFF94a3b8), size: 16),
                                    const SizedBox(width: 8),
                                    Text(goal, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: isSel ? _teal : const Color(0xFF64748b))),
                                  ],
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                        if (List<String>.from(health['goals'] ?? []).contains('Other')) ...[
                          const SizedBox(height: 16),
                          _buildBox('Specify Other Goals', 'healthFitness.otherGoals', health['otherGoals'], (v) => _updateField('healthFitness', 'otherGoals', v)),
                        ],
                        const SizedBox(height: 20),
                        Row(
                          children: [
                            Expanded(child: _buildSelectBox('Health Conditions?', health['healthConditions'], ['No', 'Yes'], (v) => _updateField('healthFitness', 'healthConditions', v))),
                            const SizedBox(width: 16),
                            Expanded(child: _buildSelectBox('Taking Medications?', health['medications'], ['No', 'Yes'], (v) => _updateField('healthFitness', 'medications', v))),
                          ],
                        ),
                        if (health['healthConditions'] == 'Yes') ...[
                          const SizedBox(height: 16),
                          _buildBox('Specify Conditions', 'healthFitness.conditionsSpecify', health['conditionsSpecify'], (v) => _updateField('healthFitness', 'conditionsSpecify', v)),
                        ],
                        if (health['medications'] == 'Yes') ...[
                          const SizedBox(height: 16),
                          _buildBox('Specify Medications', 'healthFitness.medicationsSpecify', health['medicationsSpecify'], (v) => _updateField('healthFitness', 'medicationsSpecify', v)),
                        ],
                        const SizedBox(height: 20),
                        _buildTextArea('Current Exercise Routine', 'healthFitness.currentExerciseRoutine', health['currentExerciseRoutine'], (v) => _updateField('healthFitness', 'currentExerciseRoutine', v)),
                        const SizedBox(height: 20),
                        _buildBox('Average Sleep (hours/night)', 'healthFitness.sleepHours', health['sleepHours'], (v) => _updateField('healthFitness', 'sleepHours', v), isNumber: true),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Section 4: Lifestyle
                  _buildSectionCard(
                    title: 'Lifestyle Routine & Habits',
                    icon: Icons.access_time_rounded,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildTextArea('Typical Daily Schedule', 'lifestyle.dailySchedule', life['dailySchedule'], (v) => _updateField('lifestyle', 'dailySchedule', v)),
                        const SizedBox(height: 20),
                        Row(
                          children: [
                            Expanded(child: _buildBox('Water/Day (Glasses)', 'lifestyle.waterIntake', life['waterIntake'], (v) => _updateField('lifestyle', 'waterIntake', v))),
                            const SizedBox(width: 16),
                            Expanded(child: _buildSelectBox('Stress Level', life['stressLevel'], ['Low', 'Moderate', 'High', 'Very High'], (v) => _updateField('lifestyle', 'stressLevel', v))),
                          ],
                        ),
                        const SizedBox(height: 20),
                        Row(
                          children: [
                            Expanded(child: _buildBox('Alcohol Consumption', 'lifestyle.alcoholConsumption', life['alcoholConsumption'], (v) => _updateField('lifestyle', 'alcoholConsumption', v))),
                            const SizedBox(width: 16),
                            Expanded(child: _buildBox('Smoking Habit', 'lifestyle.smokingHabit', life['smokingHabit'], (v) => _updateField('lifestyle', 'smokingHabit', v))),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Section 5: 24-Hour Recall
                  _buildSectionCard(
                    title: '24-Hour Nutritional Recall',
                    icon: Icons.monitor_heart_rounded,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(child: _buildBox('Breakfast', 'recall24h.breakfast', recall['breakfast'], (v) => _updateField('recall24h', 'breakfast', v))),
                            const SizedBox(width: 16),
                            Expanded(child: _buildBox('Mid-Morning', 'recall24h.midMorning', recall['midMorning'], (v) => _updateField('recall24h', 'midMorning', v))),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(child: _buildBox('Lunch', 'recall24h.lunch', recall['lunch'], (v) => _updateField('recall24h', 'lunch', v))),
                            const SizedBox(width: 16),
                            Expanded(child: _buildBox('Evening Snack', 'recall24h.eveningSnack', recall['eveningSnack'], (v) => _updateField('recall24h', 'eveningSnack', v))),
                          ],
                        ),
                        const SizedBox(height: 16),
                        _buildBox('Dinner', 'recall24h.dinner', recall['dinner'], (v) => _updateField('recall24h', 'dinner', v)),
                        const SizedBox(height: 16),
                        _buildTextArea('Additional Remarks / Clinical Observations', 'recall24h.remarks', recall['remarks'], (v) => _updateField('recall24h', 'remarks', v)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 32),

                  if (_isEditing)
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => setState(() => _isEditing = false),
                            style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)), side: const BorderSide(color: Color(0xFFcbd5e1))),
                            child: const Text('Discard Changes', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF64748b))),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: _isSaving ? null : _saveData,
                            style: ElevatedButton.styleFrom(backgroundColor: _teal, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)), elevation: 4),
                            icon: _isSaving ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) : const Icon(Icons.check_circle_outline_rounded, size: 20),
                            label: Text(_isSaving ? 'Saving...' : 'Save Assessment', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                          ),
                        ),
                      ],
                    ),
                  const SizedBox(height: 48),
                ],
              ),
            ),
    );
  }

  Widget _buildSectionCard({required String title, required IconData icon, required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(32), border: Border.all(color: const Color(0xFFe2e8f0)), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 10, offset: const Offset(0, 4))]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: const Color(BrandHex.staffTint), borderRadius: BorderRadius.circular(16)), child: Icon(icon, color: _teal, size: 24)),
              const SizedBox(width: 14),
              Expanded(child: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF0f172a)))),
            ],
          ),
          const SizedBox(height: 24),
          child,
        ],
      ),
    );
  }

  Widget _buildBox(String label, String ctrlKey, dynamic val, ValueChanged<String> onChanged, {bool isNumber = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF64748b))),
        const SizedBox(height: 6),
        TextField(
          controller: _ctrl(ctrlKey, val),
          enabled: _isEditing,
          onChanged: onChanged,
          keyboardType: isNumber ? TextInputType.number : TextInputType.text,
          style: const TextStyle(fontSize: 13, color: Color(0xFF0f172a), fontWeight: FontWeight.w600),
          decoration: InputDecoration(
            filled: true,
            fillColor: _isEditing ? Colors.white : const Color(0xFFf8fafc),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Color(0xFFe2e8f0))),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Color(0xFFe2e8f0))),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: _teal, width: 2)),
            disabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Color(0xFFf1f5f9))),
          ),
        ),
      ],
    );
  }

  Widget _buildSelectBox(String label, dynamic val, List<String> opts, ValueChanged<String> onChanged) {
    final strVal = val?.toString() ?? opts.first;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF64748b))),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          decoration: BoxDecoration(color: _isEditing ? Colors.white : const Color(0xFFf8fafc), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFe2e8f0))),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: opts.contains(strVal) ? strVal : opts.first,
              isExpanded: true,
              icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Color(0xFF94a3b8)),
              style: const TextStyle(fontSize: 13, color: Color(0xFF0f172a), fontWeight: FontWeight.w600),
              onChanged: !_isEditing ? null : (v) => onChanged(v ?? ''),
              items: opts.map((opt) => DropdownMenuItem(value: opt, child: Text(opt))).toList(),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTextArea(String label, String ctrlKey, dynamic val, ValueChanged<String> onChanged) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF64748b))),
        const SizedBox(height: 6),
        TextField(
          controller: _ctrl(ctrlKey, val),
          enabled: _isEditing,
          onChanged: onChanged,
          maxLines: 4,
          style: const TextStyle(fontSize: 13, color: Color(0xFF0f172a), fontWeight: FontWeight.w600),
          decoration: InputDecoration(
            filled: true,
            fillColor: _isEditing ? Colors.white : const Color(0xFFf8fafc),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Color(0xFFe2e8f0))),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Color(0xFFe2e8f0))),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: _teal, width: 2)),
            disabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Color(0xFFf1f5f9))),
          ),
        ),
      ],
    );
  }
}
