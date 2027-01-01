import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/providers/auth_provider.dart';
import '../../core/services/api_service.dart';
import 'assessment_form_data.dart';

typedef ConsultationFetcher = Future<Map<String, dynamic>?> Function(
  String userId,
);
typedef ConsultationSaver = Future<bool> Function(
  String userId,
  Map<String, dynamic> consultationData,
);

class AssessmentFormScreen extends StatefulWidget {
  final ConsultationFetcher? onFetchConsultation;
  final ConsultationSaver? onSaveConsultation;
  final String? userIdOverride;
  final Map<String, dynamic>? initialUserOverride;
  final bool canEdit;
  final String title;
  final String previousButtonLabel;
  final String nextButtonLabel;
  final String submitButtonLabel;

  const AssessmentFormScreen({
    super.key,
    this.onFetchConsultation,
    this.onSaveConsultation,
    this.userIdOverride,
    this.initialUserOverride,
    this.canEdit = true,
    this.title = 'Member Assessment Form',
    this.previousButtonLabel = 'Previous Step',
    this.nextButtonLabel = 'Next Step',
    this.submitButtonLabel = 'Submit Assessment Form',
  });

  @override
  State<AssessmentFormScreen> createState() => _AssessmentFormScreenState();
}

class _AssessmentFormScreenState extends State<AssessmentFormScreen> {
  static const Color _forestGreen = Color(BrandHex.primary);
  static const Color _warmIvory = Color(0xFFF7F7F2);
  static const Color _cardBg = Colors.white;
  static const Color _headingInk = Color(BrandHex.ink);
  static const Color _mutedInk = Color(BrandHex.inkSubtle);
  static const Color _cardBorder = Color(BrandHex.tint3);
  static const Color _paleSage = Color(BrandHex.tint1);
  static const Color _trackInactive = Color(BrandHex.tint7);
  static const Color _disabledBtnBg = Color(0xFFE8ECE9);
  static const Color _disabledBtnFg = Color(0xFF8A978E);

  bool _isLoading = true;
  bool _isSaving = false;
  bool _isEditing = false;
  int _currentStep = 0; // 0..4
  String? _loadError;
  String? _saveError;

  final ScrollController _scrollCtrl = ScrollController();
  final Map<String, String> _fieldErrors = {};
  final Map<String, GlobalKey> _errorFieldKeys = {
    'age': GlobalKey(),
    'email': GlobalKey(),
    'dob': GlobalKey(),
    'sleepHours': GlobalKey(),
    'pulseRate': GlobalKey(),
  };
  final Map<String, FocusNode> _errorFocusNodes = {
    'age': FocusNode(),
    'email': FocusNode(),
    'dob': FocusNode(),
    'sleepHours': FocusNode(),
    'pulseRate': FocusNode(),
  };
  Map<String, dynamic> _rawExtras = {};

  // Step 1: Personal Details
  final _nameCtrl = TextEditingController();
  final _ageCtrl = TextEditingController();
  String _gender = '';
  final _contactCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _occupationCtrl = TextEditingController();
  final _dobDisplayCtrl = TextEditingController();
  String _dobIso = '';
  final _gripStrengthCtrl = TextEditingController();
  String _maritalStatus = '';

  // Step 2: Dietary & Goals
  String _foodAllergies = 'No';
  final _allergiesSpecifyCtrl = TextEditingController();
  String _currentDietType = '';
  final _otherDietCtrl = TextEditingController();
  final _favoriteFoodsCtrl = TextEditingController();
  final _dislikedFoodsCtrl = TextEditingController();
  final List<String> _dietaryHistoryHabits = [];

  final List<String> _selectedGoals = [];
  final _otherGoalsCtrl = TextEditingController();
  String _healthConditions = 'No';
  final _conditionsSpecifyCtrl = TextEditingController();
  String _fitnessMedications = 'No';
  final _fitnessMedicationsSpecifyCtrl = TextEditingController();
  final _exerciseRoutineCtrl = TextEditingController();
  final _sleepHoursCtrl = TextEditingController();

  // Step 3: Lifestyle & Routine
  final _dailyScheduleCtrl = TextEditingController();
  final _waterIntakeCtrl = TextEditingController();
  String _stressLevel = 'Moderate';
  final _alcoholCtrl = TextEditingController();
  final _smokingCtrl = TextEditingController();
  final List<String> _personalHistoryHabits = [];
  final List<String> _presentingComplaints = [];
  final _otherComplaintCtrl = TextEditingController();
  final _currentSymptomsCtrl = TextEditingController();

  final _breakfastCtrl = TextEditingController();
  final _midMorningCtrl = TextEditingController();
  final _lunchCtrl = TextEditingController();
  final _eveningSnackCtrl = TextEditingController();
  final _dinnerCtrl = TextEditingController();
  final _remarksCtrl = TextEditingController();

  // Step 4: Medical History
  final List<String> _pastMedicalConditions = [];
  final _otherPastConditionCtrl = TextEditingController();
  String _currentMedications = 'No';
  final _currentMedicationsSpecifyCtrl = TextEditingController();
  final List<String> _clinicalConditions = [];
  final _otherClinicalConditionCtrl = TextEditingController();
  final List<String> _femaleHistoryConditions = [];
  final _womensHealthCtrl = TextEditingController();
  final _bloodPressureCtrl = TextEditingController();
  final _pulseRateCtrl = TextEditingController();

  // Step 5: System-wise Review
  final Map<String, List<String>> _systemWiseReview = {
    for (final group in AssessmentFormConstants.systemWiseGroups)
      group.key: <String>[],
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _fetchData());
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    _nameCtrl.dispose();
    _ageCtrl.dispose();
    _contactCtrl.dispose();
    _emailCtrl.dispose();
    _occupationCtrl.dispose();
    _dobDisplayCtrl.dispose();
    _gripStrengthCtrl.dispose();
    _allergiesSpecifyCtrl.dispose();
    _otherDietCtrl.dispose();
    _favoriteFoodsCtrl.dispose();
    _dislikedFoodsCtrl.dispose();
    _otherGoalsCtrl.dispose();
    _conditionsSpecifyCtrl.dispose();
    _fitnessMedicationsSpecifyCtrl.dispose();
    _exerciseRoutineCtrl.dispose();
    _sleepHoursCtrl.dispose();
    _dailyScheduleCtrl.dispose();
    _waterIntakeCtrl.dispose();
    _alcoholCtrl.dispose();
    _smokingCtrl.dispose();
    _otherComplaintCtrl.dispose();
    _currentSymptomsCtrl.dispose();
    _breakfastCtrl.dispose();
    _midMorningCtrl.dispose();
    _lunchCtrl.dispose();
    _eveningSnackCtrl.dispose();
    _dinnerCtrl.dispose();
    _remarksCtrl.dispose();
    _otherPastConditionCtrl.dispose();
    _currentMedicationsSpecifyCtrl.dispose();
    _otherClinicalConditionCtrl.dispose();
    _womensHealthCtrl.dispose();
    _bloodPressureCtrl.dispose();
    _pulseRateCtrl.dispose();
    for (final node in _errorFocusNodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  Map<String, dynamic>? _resolveAuthUser() {
    if (widget.initialUserOverride != null) return widget.initialUserOverride;
    try {
      return context.read<AuthProvider>().nutraUser;
    } catch (_) {
      return null;
    }
  }

  String? _resolveUserId() {
    if (widget.userIdOverride != null && widget.userIdOverride!.isNotEmpty) {
      return widget.userIdOverride;
    }
    final user = _resolveAuthUser();
    return (user?['_id'] ?? user?['id'])?.toString();
  }

  Future<void> _fetchData() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _loadError = null;
      _saveError = null;
    });

    try {
      final user = _resolveAuthUser();
      final userId = _resolveUserId();

      Map<String, dynamic>? data;
      if (userId != null && userId.isNotEmpty) {
        if (widget.onFetchConsultation != null) {
          data = await widget.onFetchConsultation!(userId);
        } else {
          final res =
              await ApiService.get('/api/nutra/member/consultation/$userId');
          if (res.data is Map && res.data['success'] == true && res.data['data'] is Map) {
            data = Map<String, dynamic>.from(res.data['data'] as Map);
          }
        }
      }

      if (!mounted) return;

      if (data != null && data.isNotEmpty) {
        _applyLoadedData(data, fallbackUser: user);
        setState(() {
          _isEditing = false;
          _isLoading = false;
        });
      } else {
        _applyMemberDefaults(user);
        setState(() {
          _isEditing = widget.canEdit;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (!mounted) return;
      _applyMemberDefaults(_resolveAuthUser());
      setState(() {
        _isLoading = false;
        _loadError = 'Could not load saved assessment details.';
        _isEditing = widget.canEdit;
      });
    }
  }

  void _applyMemberDefaults(Map<String, dynamic>? user) {
    _nameCtrl.text = _str(user?['fullName'] ?? user?['name']);
    _emailCtrl.text = _str(user?['email']);
    _contactCtrl.text = _str(user?['phoneNumber'] ?? user?['phone'] ?? user?['mobile']);
  }

  void _applyLoadedData(
    Map<String, dynamic> data, {
    Map<String, dynamic>? fallbackUser,
  }) {
    _rawExtras = Map<String, dynamic>.from(data);

    final client = _asMap(data['clientInfo'] ?? data['clientInformation']);
    final dietary = _asMap(data['dietaryInfo'] ?? data['dietaryInformation']);
    final health = _asMap(data['healthFitness'] ?? data['healthFitnessInformation']);
    final lifestyle = _asMap(data['lifestyle'] ?? data['lifestyleInformation']);
    final recall = _asMap(data['recall24h'] ?? data['recallReport']);
    final medical = _asMap(data['medicalInfo']);
    final presenting = _asMap(data['presentingComplaints']);
    final pastMed = _asMap(data['pastMedicalHistory']);
    final clinical = _asMap(data['clinicalConditions']);
    final personal = _asMap(data['personalHistory']);
    final dietaryHist = _asMap(data['dietaryHistory']);
    final femaleHist = _asMap(data['femaleHistory']);
    final sysReview = _asMap(data['systemWiseReview'] ?? data['systemReview']);

    _nameCtrl.text = _firstNonEmpty([
      _str(client['name']),
      _str(fallbackUser?['fullName'] ?? fallbackUser?['name']),
    ]);
    _setDobFromRaw(_str(client['dob']));
    _ageCtrl.text = _str(client['age']);
    if (_ageCtrl.text.isEmpty && _dobIso.isNotEmpty) {
      final parsed = _tryParseDob(_dobIso);
      if (parsed != null) {
        _ageCtrl.text = _calculateAge(parsed).toString();
      }
    }
    _gender = _matchOption(
      _str(client['gender']),
      AssessmentFormConstants.genderOptions,
    );
    _contactCtrl.text = _firstNonEmpty([
      _str(client['contactNumber']),
      _str(fallbackUser?['phoneNumber'] ?? fallbackUser?['phone']),
    ]);
    _emailCtrl.text = _firstNonEmpty([
      _str(client['email']),
      _str(fallbackUser?['email']),
    ]);
    _occupationCtrl.text = _str(client['occupation']);
    _gripStrengthCtrl.text = _str(client['gripStrength']);
    _maritalStatus = _matchOption(
      _str(client['maritalStatus']),
      AssessmentFormConstants.maritalStatusOptions,
    );

    // Step 2: Dietary & Goals
    _foodAllergies = _normalizeYesNo(dietary['foodAllergies'], fallback: 'No');
    _allergiesSpecifyCtrl.text =
        _str(dietary['allergiesSpecify'] ?? dietary['foodAllergiesSpecify']);
    _currentDietType = _matchOption(
      _str(dietary['currentDietType'] ?? dietary['currentDiet']),
      AssessmentFormConstants.dietTypeOptions,
    );
    _otherDietCtrl.text = _str(dietary['otherDietType']);
    _favoriteFoodsCtrl.text = _str(dietary['favoriteFoods']);
    _dislikedFoodsCtrl.text = _str(dietary['dislikedFoods']);

    _replaceList(_dietaryHistoryHabits, _strList(dietaryHist['habits']));

    // Match goals case-insensitively to canonical web values
    final loadedGoals = _strList(health['goals']).map((raw) {
      final match = AssessmentFormConstants.fitnessGoals.where(
        (g) => g.value.toLowerCase() == raw.toLowerCase() ||
            g.label.toLowerCase() == raw.toLowerCase(),
      );
      return match.isNotEmpty ? match.first.value : raw;
    }).toList();
    _replaceList(_selectedGoals, loadedGoals);
    _otherGoalsCtrl.text = _str(health['otherGoals']);

    _healthConditions =
        _normalizeYesNo(health['healthConditions'], fallback: 'No');
    _conditionsSpecifyCtrl.text =
        _str(health['conditionsSpecify'] ?? health['healthConditionsSpecify']);
    _fitnessMedications =
        _normalizeYesNo(health['medications'], fallback: 'No');
    _fitnessMedicationsSpecifyCtrl.text = _str(health['medicationsSpecify']);
    _exerciseRoutineCtrl.text =
        _str(health['currentExerciseRoutine'] ?? health['exerciseRoutine']);
    _sleepHoursCtrl.text = _str(health['sleepHours']);

    // Step 3: Lifestyle & Routine
    _dailyScheduleCtrl.text = _str(lifestyle['dailySchedule']);
    _waterIntakeCtrl.text = _str(lifestyle['waterIntake']);
    _stressLevel = _matchOption(
      _str(lifestyle['stressLevel']),
      AssessmentFormConstants.stressLevels,
      fallback: 'Moderate',
    );
    _alcoholCtrl.text = _str(lifestyle['alcoholConsumption']);
    _smokingCtrl.text = _str(lifestyle['smokingHabit']);
    _replaceList(_personalHistoryHabits, _strList(personal['habits']));
    _replaceList(_presentingComplaints, _strList(presenting['complaints']));
    _otherComplaintCtrl.text = _str(presenting['otherComplaint']);
    _currentSymptomsCtrl.text = _str(medical['currentSymptoms']);

    _breakfastCtrl.text = _str(recall['breakfast']);
    _midMorningCtrl.text = _str(recall['midMorning']);
    _lunchCtrl.text = _str(recall['lunch']);
    _eveningSnackCtrl.text = _str(recall['eveningSnack']);
    _dinnerCtrl.text = _str(recall['dinner']);
    _remarksCtrl.text = _str(recall['remarks']);

    // Step 4: Medical History
    _replaceList(_pastMedicalConditions, _strList(pastMed['conditions']));
    _otherPastConditionCtrl.text = _str(pastMed['otherCondition']);
    _currentMedications =
        _normalizeYesNo(medical['currentMedications'], fallback: 'No');
    _currentMedicationsSpecifyCtrl.text =
        _str(medical['currentMedicationsSpecify']);
    _replaceList(_clinicalConditions, _strList(clinical['conditions']));
    _otherClinicalConditionCtrl.text = _str(clinical['otherCondition']);
    _replaceList(_femaleHistoryConditions, _strList(femaleHist['conditions']));
    _womensHealthCtrl.text = _str(medical['womensHealth']);
    _bloodPressureCtrl.text = _str(medical['bloodPressure']);
    _pulseRateCtrl.text = _str(medical['pulseRate']);

    // Step 5: System-wise Review
    for (final group in AssessmentFormConstants.systemWiseGroups) {
      _replaceList(
        _systemWiseReview[group.key]!,
        _strList(sysReview[group.key]),
      );
    }
  }

  Map<String, dynamic> _buildPayload() {
    final payload = Map<String, dynamic>.from(_rawExtras);

    payload['clientInfo'] = {
      'name': _nameCtrl.text.trim(),
      'age': _ageCtrl.text.trim(),
      'gender': _gender,
      'contactNumber': _contactCtrl.text.trim(),
      'email': _emailCtrl.text.trim(),
      'occupation': _occupationCtrl.text.trim(),
      'dob': _dobIso,
      'maritalStatus': _maritalStatus,
      'gripStrength': _gripStrengthCtrl.text.trim(),
    };
    payload['dietaryInfo'] = {
      'foodAllergies': _foodAllergies,
      'allergiesSpecify':
          _foodAllergies == 'Yes' ? _allergiesSpecifyCtrl.text.trim() : '',
      'currentDietType': _currentDietType,
      'otherDietType':
          _currentDietType == 'Other' ? _otherDietCtrl.text.trim() : '',
      'favoriteFoods': _favoriteFoodsCtrl.text.trim(),
      'dislikedFoods': _dislikedFoodsCtrl.text.trim(),
    };
    payload['dietaryHistory'] = {
      'habits': List<String>.from(_dietaryHistoryHabits),
    };
    payload['healthFitness'] = {
      'goals': List<String>.from(_selectedGoals),
      'otherGoals': _selectedGoals.contains('Other')
          ? _otherGoalsCtrl.text.trim()
          : '',
      'healthConditions': _healthConditions,
      'conditionsSpecify':
          _healthConditions == 'Yes' ? _conditionsSpecifyCtrl.text.trim() : '',
      'medications': _fitnessMedications,
      'medicationsSpecify': _fitnessMedications == 'Yes'
          ? _fitnessMedicationsSpecifyCtrl.text.trim()
          : '',
      'currentExerciseRoutine': _exerciseRoutineCtrl.text.trim(),
      'sleepHours': _sleepHoursCtrl.text.trim(),
    };
    payload['lifestyle'] = {
      'dailySchedule': _dailyScheduleCtrl.text.trim(),
      'waterIntake': _waterIntakeCtrl.text.trim(),
      'alcoholConsumption': _alcoholCtrl.text.trim(),
      'smokingHabit': _smokingCtrl.text.trim(),
      'stressLevel': _stressLevel,
    };
    payload['personalHistory'] = {
      'habits': List<String>.from(_personalHistoryHabits),
    };
    payload['presentingComplaints'] = {
      'complaints': List<String>.from(_presentingComplaints),
      'otherComplaint': _presentingComplaints.contains('Other')
          ? _otherComplaintCtrl.text.trim()
          : '',
    };
    payload['recall24h'] = {
      'breakfast': _breakfastCtrl.text.trim(),
      'midMorning': _midMorningCtrl.text.trim(),
      'lunch': _lunchCtrl.text.trim(),
      'eveningSnack': _eveningSnackCtrl.text.trim(),
      'dinner': _dinnerCtrl.text.trim(),
      'remarks': _remarksCtrl.text.trim(),
    };
    payload['pastMedicalHistory'] = {
      'conditions': List<String>.from(_pastMedicalConditions),
      'otherCondition': _pastMedicalConditions.contains('Other')
          ? _otherPastConditionCtrl.text.trim()
          : '',
    };
    payload['clinicalConditions'] = {
      'conditions': List<String>.from(_clinicalConditions),
      'otherCondition': _clinicalConditions.contains('Other')
          ? _otherClinicalConditionCtrl.text.trim()
          : '',
    };
    payload['femaleHistory'] = {
      'conditions': List<String>.from(_femaleHistoryConditions),
    };
    payload['medicalInfo'] = {
      ..._asMap(_rawExtras['medicalInfo']),
      'currentSymptoms': _currentSymptomsCtrl.text.trim(),
      'currentMedications': _currentMedications,
      'currentMedicationsSpecify': _currentMedications == 'Yes'
          ? _currentMedicationsSpecifyCtrl.text.trim()
          : '',
      'womensHealth': _womensHealthCtrl.text.trim(),
      'bloodPressure': _bloodPressureCtrl.text.trim(),
      'pulseRate': _pulseRateCtrl.text.trim(),
    };
    payload['systemWiseReview'] = {
      for (final entry in _systemWiseReview.entries)
        entry.key: List<String>.from(entry.value),
    };
    return payload;
  }

  bool _validateBeforeSave() {
    final errors = <String, String>{};
    if (_dobIso.isNotEmpty) {
      final d = _tryParseDob(_dobIso);
      final today = DateTime.now();
      final todayDate = DateTime(today.year, today.month, today.day);
      final yearStr = _dobIso.split('-').first;
      if (d == null || yearStr.length != 4 || d.year < 1900) {
        errors['dob'] = 'Please enter a valid Date of Birth';
      } else if (d.isAfter(todayDate)) {
        errors['dob'] = 'Date of Birth cannot be a future date';
      }
    }

    final email = _emailCtrl.text.trim();
    if (email.isNotEmpty && (!email.contains('@') || !email.contains('.'))) {
      errors['email'] = 'Enter a valid email address';
    }

    final ageStr = _ageCtrl.text.trim();
    if (ageStr.isNotEmpty) {
      final ageVal = int.tryParse(ageStr);
      if (ageVal == null || ageVal < 0 || ageVal > 120) {
        errors['age'] = 'Enter valid age';
      }
    }

    final sleepStr = _sleepHoursCtrl.text.trim();
    if (sleepStr.isNotEmpty) {
      final sleepVal = double.tryParse(sleepStr);
      if (sleepVal == null || sleepVal < 0 || sleepVal > 24) {
        errors['sleepHours'] = 'Enter hours between 0 and 24';
      }
    }

    final pulseStr = _pulseRateCtrl.text.trim();
    if (pulseStr.isNotEmpty) {
      final pulseVal = int.tryParse(pulseStr);
      if (pulseVal == null || pulseVal < 20 || pulseVal > 250) {
        errors['pulseRate'] = 'Enter valid pulse (bpm)';
      }
    }

    setState(() {
      _fieldErrors
        ..clear()
        ..addAll(errors);
    });

    if (errors.isNotEmpty) {
      int targetStep = 0;
      String? firstErrorKey;
      if (errors.containsKey('age')) {
        targetStep = 0;
        firstErrorKey = 'age';
      } else if (errors.containsKey('email')) {
        targetStep = 0;
        firstErrorKey = 'email';
      } else if (errors.containsKey('dob')) {
        targetStep = 0;
        firstErrorKey = 'dob';
      } else if (errors.containsKey('sleepHours')) {
        targetStep = 1;
        firstErrorKey = 'sleepHours';
      } else if (errors.containsKey('pulseRate')) {
        targetStep = 3;
        firstErrorKey = 'pulseRate';
      }
      _goToStep(targetStep);
      if (firstErrorKey != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final fieldCtx = _errorFieldKeys[firstErrorKey]?.currentContext;
          if (fieldCtx != null) {
            Scrollable.ensureVisible(
              fieldCtx,
              duration: const Duration(milliseconds: 220),
              alignment: 0.25,
            );
          }
          _errorFocusNodes[firstErrorKey]?.requestFocus();
        });
      }
      _showSnack(errors.values.first, isError: true);
      return false;
    }
    return true;
  }

  Future<void> _handleSave() async {
    if (_isSaving || !_isEditing) return;
    if (!_validateBeforeSave()) return;

    final userId = _resolveUserId();
    if (userId == null || userId.isEmpty) {
      setState(() {
        _saveError = 'Signed-in user ID unavailable. Please sign in again.';
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _saveError = null;
    });

    try {
      final payload = _buildPayload();
      bool success = false;
      String? errorMessage;

      if (widget.onSaveConsultation != null) {
        success = await widget.onSaveConsultation!(userId, payload);
      } else {
        final res = await ApiService.post(
          '/api/nutra/member/consultation',
          data: {
            'userId': userId,
            'consultationData': payload,
          },
        );
        success = res.data is Map && res.data['success'] == true;
        errorMessage = res.data is Map ? res.data['message']?.toString() : null;
      }

      if (!mounted) return;
      if (success) {
        setState(() {
          _isSaving = false;
          _isEditing = false;
          _rawExtras = payload;
        });
        _showSnack('Assessment form saved successfully');
      } else {
        setState(() {
          _isSaving = false;
          _saveError = errorMessage ?? 'Failed to save assessment form';
        });
        _showSnack(_saveError!, isError: true);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _saveError =
            'Failed to save assessment form. Please check your connection and try again.';
      });
      _showSnack(_saveError!, isError: true);
    }
  }

  void _showSnack(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: isError ? const Color(0xFFB42318) : _forestGreen,
          content: Text(message),
        ),
      );
  }

  void _goToStep(int step) {
    setState(() {
      _currentStep = step.clamp(0, 4);
      _saveError = null;
    });
    if (_scrollCtrl.hasClients) {
      _scrollCtrl.jumpTo(0);
    }
  }

  Future<void> _pickDob() async {
    if (!_isEditing) return;
    final initial = _tryParseDob(_dobIso) ?? DateTime(1995, 1, 1);
    final now = DateTime.now();
    final safeInitial = initial.isAfter(now) ? now : initial;

    final picked = await showDatePicker(
      context: context,
      initialDate: safeInitial,
      firstDate: DateTime(1900, 1, 1),
      lastDate: now,
      builder: (ctx, child) {
        return Theme(
          data: Theme.of(ctx).copyWith(
            colorScheme: const ColorScheme.light(
              primary: _forestGreen,
              onPrimary: Colors.white,
              surface: _warmIvory,
              onSurface: _headingInk,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null && mounted) {
      final age = _calculateAge(picked);
      setState(() {
        _dobIso = DateFormat('yyyy-MM-dd').format(picked);
        _dobDisplayCtrl.text = DateFormat('MM/dd/yyyy').format(picked);
        _ageCtrl.text = age.toString();
        _fieldErrors.remove('dob');
        _fieldErrors.remove('age');
      });
    }
  }

  int _calculateAge(DateTime dob) {
    final now = DateTime.now();
    var age = now.year - dob.year;
    if (now.month < dob.month ||
        (now.month == dob.month && now.day < dob.day)) {
      age--;
    }
    return age < 0 ? 0 : age;
  }

  DateTime? _tryParseDob(String raw) {
    final iso = DateTime.tryParse(raw);
    if (iso != null) return iso;
    try {
      return DateFormat('MM/dd/yyyy').parseStrict(raw);
    } catch (_) {
      return null;
    }
  }

  void _setDobFromRaw(String raw) {
    if (raw.isEmpty) {
      _dobIso = '';
      _dobDisplayCtrl.text = '';
      return;
    }
    final parsed = _tryParseDob(raw);
    if (parsed != null) {
      _dobIso = DateFormat('yyyy-MM-dd').format(parsed);
      _dobDisplayCtrl.text = DateFormat('MM/dd/yyyy').format(parsed);
    } else {
      _dobIso = raw;
      _dobDisplayCtrl.text = raw;
    }
  }

  void _toggleStringItem(List<String> target, String value) {
    if (!_isEditing) return;
    setState(() {
      if (target.contains(value)) {
        target.remove(value);
      } else {
        target.add(value);
      }
    });
  }

  // Helpers
  Map<String, dynamic> _asMap(dynamic raw) =>
      raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};

  List<String> _strList(dynamic raw) {
    if (raw is! List) return const [];
    return raw
        .map((e) => e?.toString().trim() ?? '')
        .where((e) => e.isNotEmpty)
        .toList();
  }

  void _replaceList(List<String> target, List<String> next) {
    target
      ..clear()
      ..addAll(next);
  }

  String _str(dynamic raw) {
    if (raw == null) return '';
    final s = raw.toString().trim();
    return s.toLowerCase() == 'null' ? '' : s;
  }

  String _firstNonEmpty(List<String> candidates) {
    for (final c in candidates) {
      if (c.trim().isNotEmpty) return c.trim();
    }
    return '';
  }

  String _normalizeYesNo(dynamic raw, {String fallback = ''}) {
    final s = _str(raw).toLowerCase();
    if (s == 'yes') return 'Yes';
    if (s == 'no') return 'No';
    return fallback;
  }

  String _matchOption(
    String raw,
    List<String> options, {
    String fallback = '',
  }) {
    final clean = raw.trim();
    if (clean.isEmpty) return fallback;
    for (final opt in options) {
      if (opt.toLowerCase() == clean.toLowerCase()) return opt;
    }
    return fallback;
  }

  IconData _stepIcon(int step) {
    switch (step) {
      case 0:
        return Icons.person_outline_rounded;
      case 1:
        return Icons.restaurant_rounded;
      case 2:
        return Icons.access_time_rounded;
      case 3:
        return Icons.medical_services_outlined;
      case 4:
      default:
        return Icons.favorite_border_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final stepMeta = AssessmentFormConstants.steps[_currentStep];

    return Scaffold(
      backgroundColor: _warmIvory,
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        backgroundColor: _forestGreen,
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        elevation: 0,
        scrolledUnderElevation: 0,
        toolbarHeight: 58,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
          tooltip: 'Back',
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          widget.title,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
          ),
        ),
        actions: [
          if (!_isLoading && widget.canEdit && !_isEditing)
            TextButton.icon(
              onPressed: () => setState(() => _isEditing = true),
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              icon: const Icon(Icons.edit_outlined, size: 17),
              label: const Text(
                'Edit Form',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: _forestGreen),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildStepHeader(stepMeta),
                Expanded(
                  child: SingleChildScrollView(
                    controller: _scrollCtrl,
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_loadError != null) ...[
                          _buildBanner(
                            _loadError!,
                            isError: true,
                            actionLabel: 'Retry',
                            onAction: _fetchData,
                          ),
                          const SizedBox(height: 12),
                        ],
                        if (_saveError != null) ...[
                          _buildBanner(_saveError!, isError: true),
                          const SizedBox(height: 12),
                        ],
                        _buildActiveStep(),
                      ],
                    ),
                  ),
                ),
                _buildBottomBar(),
              ],
            ),
    );
  }

  Widget _buildStepHeader(AssessmentStepMeta meta) {
    return Container(
      color: _warmIvory,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: _paleSage,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  _stepIcon(_currentStep),
                  color: _forestGreen,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Step ${_currentStep + 1} of 5',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: _mutedInk,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      meta.title,
                      style: const TextStyle(
                        fontSize: 17.5,
                        fontWeight: FontWeight.w800,
                        color: _headingInk,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: List.generate(5, (index) {
              final active = index <= _currentStep;
              return Expanded(
                child: GestureDetector(
                  onTap: () => _goToStep(index),
                  behavior: HitTestBehavior.opaque,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Container(
                      height: 5,
                      margin: EdgeInsets.only(right: index == 4 ? 0 : 6),
                      decoration: BoxDecoration(
                        color: active ? _forestGreen : _trackInactive,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildBanner(
    String text, {
    required bool isError,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isError ? const Color(0xFFFEF2F2) : _paleSage,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isError ? const Color(0xFFFECACA) : _cardBorder,
        ),
      ),
      child: Row(
        children: [
          Icon(
            isError ? Icons.error_outline_rounded : Icons.info_outline_rounded,
            size: 18,
            color: isError ? const Color(0xFFB91C1C) : _forestGreen,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: isError ? const Color(0xFF991B1B) : _headingInk,
              ),
            ),
          ),
          if (actionLabel != null && onAction != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                foregroundColor: _forestGreen,
                minimumSize: Size.zero,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              ),
              child: Text(
                actionLabel,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildActiveStep() {
    switch (_currentStep) {
      case 0:
        return _buildStep1PersonalDetails();
      case 1:
        return _buildStep2DietaryAndGoals();
      case 2:
        return _buildStep3LifestyleAndRoutine();
      case 3:
        return _buildStep4MedicalHistory();
      case 4:
      default:
        return _buildStep5SystemWiseReview();
    }
  }

  // ── STEP 1: PERSONAL DETAILS ──────────────────────────────────────────────

  Widget _buildStep1PersonalDetails() {
    return _sectionCard(
      icon: Icons.person_outline_rounded,
      title: 'Client Information',
      subtitle: 'Personal details and contact information',
      children: [
        _fieldLabel('Full Name'),
        _textField(
          controller: _nameCtrl,
          hint: 'Enter full name',
          enabled: _isEditing,
          errorKey: 'name',
        ),
        const SizedBox(height: 12),
        _twoCol(
          left: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _fieldLabel('Age'),
              _textField(
                controller: _ageCtrl,
                hint: 'Enter age',
                enabled: _isEditing,
                keyboardType: TextInputType.number,
                errorKey: 'age',
              ),
            ],
          ),
          right: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _fieldLabel('Gender'),
              _dropdownField(
                value: _gender,
                hint: 'Select Gender',
                options: AssessmentFormConstants.genderOptions,
                enabled: _isEditing,
                onChanged: (v) => setState(() => _gender = v ?? ''),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _twoCol(
          left: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _fieldLabel('Contact Number'),
              _textField(
                controller: _contactCtrl,
                hint: 'Enter contact number',
                enabled: _isEditing,
                keyboardType: TextInputType.phone,
              ),
            ],
          ),
          right: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _fieldLabel('Email Address'),
              _textField(
                controller: _emailCtrl,
                hint: 'Enter email address',
                enabled: _isEditing,
                keyboardType: TextInputType.emailAddress,
                errorKey: 'email',
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _twoCol(
          left: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _fieldLabel('Occupation'),
              _textField(
                controller: _occupationCtrl,
                hint: 'Enter occupation',
                enabled: _isEditing,
              ),
            ],
          ),
          right: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _fieldLabel('Date of Birth'),
              _dateField(
                controller: _dobDisplayCtrl,
                hint: 'MM/DD/YYYY',
                enabled: _isEditing,
                errorText: _fieldErrors['dob'],
                onTap: _pickDob,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _twoCol(
          left: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _fieldLabel('Grip Strength'),
              _textField(
                controller: _gripStrengthCtrl,
                hint: 'Grip strength',
                enabled: _isEditing,
              ),
            ],
          ),
          right: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _fieldLabel('Marital Status'),
              _dropdownField(
                value: _maritalStatus,
                hint: 'Select status',
                options: AssessmentFormConstants.maritalStatusOptions,
                enabled: _isEditing,
                onChanged: (v) => setState(() => _maritalStatus = v ?? ''),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ── STEP 2: DIETARY & GOALS ───────────────────────────────────────────────

  Widget _buildStep2DietaryAndGoals() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionCard(
          icon: Icons.restaurant_rounded,
          title: 'Dietary Information',
          subtitle: 'Food preferences, allergies and diet habits',
          children: [
            _fieldLabel('Do you have any food allergies?'),
            const SizedBox(height: 2),
            _yesNoToggle(
              value: _foodAllergies,
              enabled: _isEditing,
              onChanged: (v) => setState(() => _foodAllergies = v),
            ),
            if (_foodAllergies == 'Yes') ...[
              const SizedBox(height: 12),
              _fieldLabel('Specify Allergies'),
              _textField(
                controller: _allergiesSpecifyCtrl,
                hint: 'Enter specify allergies',
                enabled: _isEditing,
              ),
            ],
            const SizedBox(height: 14),
            _fieldLabel('Current Diet Type'),
            _dropdownField(
              value: _currentDietType,
              hint: 'Select Current Diet Type',
              options: AssessmentFormConstants.dietTypeOptions,
              enabled: _isEditing,
              onChanged: (v) => setState(() => _currentDietType = v ?? ''),
            ),
            if (_currentDietType == 'Other') ...[
              const SizedBox(height: 12),
              _fieldLabel('Specify Diet Type'),
              _textField(
                controller: _otherDietCtrl,
                hint: 'Enter specify diet type',
                enabled: _isEditing,
              ),
            ],
            const SizedBox(height: 14),
            _twoCol(
              left: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _fieldLabel('Favorite Foods'),
                  _textField(
                    controller: _favoriteFoodsCtrl,
                    hint: 'Enter favorite foods...',
                    enabled: _isEditing,
                    maxLines: 3,
                  ),
                ],
              ),
              right: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _fieldLabel('Foods You Dislike'),
                  _textField(
                    controller: _dislikedFoodsCtrl,
                    hint: 'Enter foods you dislike...',
                    enabled: _isEditing,
                    maxLines: 3,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _fieldLabel('Dietary History Factors'),
            const SizedBox(height: 4),
            _checkboxList(
              options: AssessmentFormConstants.dietaryHistoryFactors,
              selected: _dietaryHistoryHabits,
              enabled: _isEditing,
              onToggle: (val) => _toggleStringItem(_dietaryHistoryHabits, val),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _sectionCard(
          icon: Icons.fitness_center_rounded,
          title: 'Health & Fitness Information',
          subtitle: 'Goals, medical conditions and physical activity',
          children: [
            _fieldLabel('Health and Fitness Goals (Select all that apply)'),
            const SizedBox(height: 4),
            _checkboxGrid(
              items: AssessmentFormConstants.fitnessGoals,
              labelOf: (goal) => goal.label,
              isChecked: (goal) => _selectedGoals.contains(goal.value),
              enabled: _isEditing,
              onToggle: (goal) => _toggleStringItem(_selectedGoals, goal.value),
            ),
            if (_selectedGoals.contains('Other')) ...[
              const SizedBox(height: 6),
              _fieldLabel('Specify other goals'),
              _textField(
                controller: _otherGoalsCtrl,
                hint: 'Enter specify other goals',
                enabled: _isEditing,
              ),
            ],
            const SizedBox(height: 12),
            _twoCol(
              left: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _fieldLabel('Any Health Conditions?'),
                  _dropdownField(
                    value: _healthConditions,
                    hint: 'No',
                    options: const ['No', 'Yes'],
                    enabled: _isEditing,
                    onChanged: (v) =>
                        setState(() => _healthConditions = v ?? 'No'),
                  ),
                ],
              ),
              right: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _fieldLabel('Taking Medications?'),
                  _dropdownField(
                    value: _fitnessMedications,
                    hint: 'No',
                    options: const ['No', 'Yes'],
                    enabled: _isEditing,
                    onChanged: (v) =>
                        setState(() => _fitnessMedications = v ?? 'No'),
                  ),
                ],
              ),
            ),
            if (_healthConditions == 'Yes') ...[
              const SizedBox(height: 12),
              _fieldLabel('Specify Conditions'),
              _textField(
                controller: _conditionsSpecifyCtrl,
                hint: 'Specify conditions',
                enabled: _isEditing,
              ),
            ],
            if (_fitnessMedications == 'Yes') ...[
              const SizedBox(height: 12),
              _fieldLabel('Specify Medications'),
              _textField(
                controller: _fitnessMedicationsSpecifyCtrl,
                hint: 'Specify medications',
                enabled: _isEditing,
              ),
            ],
            const SizedBox(height: 12),
            _fieldLabel('Current Exercise Routine'),
            _textField(
              controller: _exerciseRoutineCtrl,
              hint: 'Enter current exercise routine...',
              enabled: _isEditing,
              maxLines: 3,
            ),
            const SizedBox(height: 12),
            _fieldLabel('Hours of Sleep per Night'),
            _textField(
              controller: _sleepHoursCtrl,
              hint: 'Enter hours of sleep per night',
              enabled: _isEditing,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              errorKey: 'sleepHours',
            ),
          ],
        ),
      ],
    );
  }

  // ── STEP 3: LIFESTYLE & ROUTINE ───────────────────────────────────────────

  Widget _buildStep3LifestyleAndRoutine() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionCard(
          icon: Icons.access_time_rounded,
          title: 'Lifestyle Information',
          subtitle: 'Daily routine, habits and stress levels',
          children: [
            _fieldLabel('Typical Daily Schedule'),
            _textField(
              controller: _dailyScheduleCtrl,
              hint: 'Enter typical daily schedule...',
              enabled: _isEditing,
              maxLines: 3,
            ),
            const SizedBox(height: 12),
            _twoCol(
              left: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _fieldLabel('Water/Day (Glasses)'),
                  _textField(
                    controller: _waterIntakeCtrl,
                    hint: 'Enter water/day (glasses)',
                    enabled: _isEditing,
                  ),
                ],
              ),
              right: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _fieldLabel('Stress Level'),
                  _dropdownField(
                    value: _stressLevel,
                    hint: 'Select Stress Level',
                    options: AssessmentFormConstants.stressLevels,
                    enabled: _isEditing,
                    onChanged: (v) =>
                        setState(() => _stressLevel = v ?? 'Moderate'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _twoCol(
              left: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _fieldLabel('Alcohol Consumption'),
                  _textField(
                    controller: _alcoholCtrl,
                    hint: 'Enter alcohol consumption',
                    enabled: _isEditing,
                  ),
                ],
              ),
              right: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _fieldLabel('Smoking Habit'),
                  _textField(
                    controller: _smokingCtrl,
                    hint: 'Enter smoking habit',
                    enabled: _isEditing,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _fieldLabel('Personal History & Habits'),
            const SizedBox(height: 4),
            _checkboxList(
              options: AssessmentFormConstants.personalHistoryHabits,
              selected: _personalHistoryHabits,
              enabled: _isEditing,
              onToggle: (val) =>
                  _toggleStringItem(_personalHistoryHabits, val),
            ),
            const SizedBox(height: 16),
            const Divider(height: 1, color: Color(BrandHex.tint5)),
            const SizedBox(height: 14),
            Row(
              children: const [
                Icon(
                  Icons.error_outline_rounded,
                  color: Color(0xFFD97706),
                  size: 18,
                ),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Current Symptoms & Complaints',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: _headingInk,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _fieldLabel('Select Presenting Complaints'),
            const SizedBox(height: 4),
            _checkboxList(
              options: AssessmentFormConstants.presentingComplaintOptions,
              selected: _presentingComplaints,
              enabled: _isEditing,
              onToggle: (val) =>
                  _toggleStringItem(_presentingComplaints, val),
            ),
            if (_presentingComplaints.contains('Other')) ...[
              const SizedBox(height: 10),
              _fieldLabel('Specify Other Presenting Complaints'),
              _textField(
                controller: _otherComplaintCtrl,
                hint: 'Enter specify other presenting complaints',
                enabled: _isEditing,
              ),
            ],
            const SizedBox(height: 12),
            _fieldLabel('Additional details on Current Symptoms'),
            _textField(
              controller: _currentSymptomsCtrl,
              hint: 'Enter additional details on current symptoms...',
              enabled: _isEditing,
              maxLines: 3,
            ),
          ],
        ),
        const SizedBox(height: 16),
        _sectionCard(
          icon: Icons.description_outlined,
          title: '24-Hour Recall (Typical Day)',
          subtitle: 'Detailed record of your daily food intake',
          children: [
            _twoCol(
              left: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _fieldLabel('Breakfast'),
                  _textField(
                    controller: _breakfastCtrl,
                    hint: 'Enter breakfast',
                    enabled: _isEditing,
                  ),
                ],
              ),
              right: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _fieldLabel('Mid-Morning'),
                  _textField(
                    controller: _midMorningCtrl,
                    hint: 'Enter mid-morning',
                    enabled: _isEditing,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _twoCol(
              left: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _fieldLabel('Lunch'),
                  _textField(
                    controller: _lunchCtrl,
                    hint: 'Enter lunch',
                    enabled: _isEditing,
                  ),
                ],
              ),
              right: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _fieldLabel('Evening Snack'),
                  _textField(
                    controller: _eveningSnackCtrl,
                    hint: 'Enter evening snack',
                    enabled: _isEditing,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _fieldLabel('Dinner'),
            _textField(
              controller: _dinnerCtrl,
              hint: 'Enter dinner',
              enabled: _isEditing,
            ),
            const SizedBox(height: 12),
            _fieldLabel('Additional Remarks'),
            _textField(
              controller: _remarksCtrl,
              hint: 'Enter additional remarks...',
              enabled: _isEditing,
              maxLines: 3,
            ),
          ],
        ),
      ],
    );
  }

  // ── STEP 4: MEDICAL HISTORY ───────────────────────────────────────────────

  Widget _buildStep4MedicalHistory() {
    final showFemaleSection = _gender == 'Female' ||
        _femaleHistoryConditions.isNotEmpty ||
        _womensHealthCtrl.text.trim().isNotEmpty;

    return _sectionCard(
      icon: Icons.medical_services_outlined,
      title: 'Medical Information',
      subtitle: 'Health history, symptoms, and clinical details',
      children: [
        _subHeading(
          icon: Icons.medical_services_outlined,
          title: 'Medical History & Conditions',
          color: const Color(0xFFDC2626),
        ),
        const SizedBox(height: 10),
        _fieldLabel('Select Past Medical History'),
        const SizedBox(height: 4),
        _checkboxList(
          options: AssessmentFormConstants.pastMedicalHistoryOptions,
          selected: _pastMedicalConditions,
          enabled: _isEditing,
          onToggle: (val) {
            if (!_isEditing) return;
            setState(() {
              if (_pastMedicalConditions.contains(val)) {
                _pastMedicalConditions.remove(val);
                if (val == 'Other') _otherPastConditionCtrl.clear();
              } else {
                _pastMedicalConditions.add(val);
              }
            });
          },
        ),
        if (_pastMedicalConditions.contains('Other')) ...[
          const SizedBox(height: 10),
          _fieldLabel('Specify Other Medical Conditions'),
          _textField(
            controller: _otherPastConditionCtrl,
            hint: 'Enter specify other medical conditions',
            enabled: _isEditing,
          ),
        ],
        const SizedBox(height: 12),
        _fieldLabel('Past Medical History & Conditions Recorded'),
        if (_pastMedicalConditions.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 6),
            child: Text(
              'No medical history conditions recorded.',
              style: TextStyle(
                fontSize: 13,
                color: _mutedInk,
                fontStyle: FontStyle.italic,
              ),
            ),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _pastMedicalConditions.map((condition) {
              final otherText = _otherPastConditionCtrl.text.trim();
              final label = condition == 'Other' && otherText.isNotEmpty
                  ? 'Other: $otherText'
                  : condition;
              return _conditionChip(
                label: label,
                bgColor: const Color(0xFFFEF2F2),
                borderColor: const Color(0xFFFECACA),
                textColor: const Color(0xFFB91C1C),
                onRemove: _isEditing
                    ? () => setState(() {
                          _pastMedicalConditions.remove(condition);
                          if (condition == 'Other') {
                            _otherPastConditionCtrl.clear();
                          }
                        })
                    : null,
              );
            }).toList(),
          ),
        const SizedBox(height: 16),
        const Divider(height: 1, color: Color(BrandHex.tint5)),
        const SizedBox(height: 14),
        _subHeading(
          icon: Icons.medication_outlined,
          title: 'Current Medications',
          color: const Color(0xFF2563EB),
        ),
        const SizedBox(height: 10),
        _yesNoToggle(
          value: _currentMedications,
          enabled: _isEditing,
          onChanged: (v) => setState(() => _currentMedications = v),
        ),
        if (_currentMedications == 'Yes') ...[
          const SizedBox(height: 12),
          _fieldLabel('Specify Current Medications'),
          _textField(
            controller: _currentMedicationsSpecifyCtrl,
            hint: 'Enter specify current medications...',
            enabled: _isEditing,
            maxLines: 3,
          ),
        ],
        const SizedBox(height: 16),
        const Divider(height: 1, color: Color(BrandHex.tint5)),
        const SizedBox(height: 14),
        _subHeading(
          icon: Icons.monitor_heart_outlined,
          title: 'Clinical Conditions & Diseases',
          color: const Color(0xFFE11D48),
        ),
        const SizedBox(height: 10),
        _fieldLabel('Select Clinical Conditions / Diseases'),
        const SizedBox(height: 4),
        _checkboxList(
          options: AssessmentFormConstants.clinicalConditionOptions,
          selected: _clinicalConditions,
          enabled: _isEditing,
          onToggle: (val) {
            if (!_isEditing) return;
            setState(() {
              if (_clinicalConditions.contains(val)) {
                _clinicalConditions.remove(val);
                if (val == 'Other') _otherClinicalConditionCtrl.clear();
              } else {
                _clinicalConditions.add(val);
              }
            });
          },
        ),
        if (_clinicalConditions.contains('Other')) ...[
          const SizedBox(height: 10),
          _fieldLabel('Specify Other Clinical Conditions / Diseases'),
          _textField(
            controller: _otherClinicalConditionCtrl,
            hint: 'Enter specify other clinical conditions / diseases',
            enabled: _isEditing,
          ),
        ],
        if (_clinicalConditions.isNotEmpty) ...[
          const SizedBox(height: 12),
          _fieldLabel('Recorded Conditions & Profile'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _clinicalConditions.map((condition) {
              final otherText = _otherClinicalConditionCtrl.text.trim();
              final label = condition == 'Other' && otherText.isNotEmpty
                  ? 'Other: $otherText'
                  : condition;
              return _conditionChip(
                label: label,
                bgColor: const Color(0xFFFFF1F2),
                borderColor: const Color(0xFFFECDD3),
                textColor: const Color(0xFFBE123C),
                onRemove: _isEditing
                    ? () => setState(() {
                          _clinicalConditions.remove(condition);
                          if (condition == 'Other') {
                            _otherClinicalConditionCtrl.clear();
                          }
                        })
                    : null,
              );
            }).toList(),
          ),
        ],
        if (showFemaleSection) ...[
          const SizedBox(height: 16),
          const Divider(height: 1, color: Color(BrandHex.tint5)),
          const SizedBox(height: 14),
          _subHeading(
            icon: Icons.child_care_rounded,
            title: "Women's Health / Female History",
            color: const Color(0xFFDB2777),
          ),
          const SizedBox(height: 10),
          _fieldLabel('Select Menstrual & Reproductive History'),
          const SizedBox(height: 4),
          _checkboxList(
            options: AssessmentFormConstants.femaleHistoryOptions,
            selected: _femaleHistoryConditions,
            enabled: _isEditing,
            onToggle: (val) =>
                _toggleStringItem(_femaleHistoryConditions, val),
          ),
          const SizedBox(height: 12),
          _fieldLabel("Additional Details on Women's Health"),
          _textField(
            controller: _womensHealthCtrl,
            hint: "Enter additional details on women's health...",
            enabled: _isEditing,
            maxLines: 3,
          ),
        ],
        const SizedBox(height: 16),
        const Divider(height: 1, color: Color(BrandHex.tint5)),
        const SizedBox(height: 14),
        _subHeading(
          icon: Icons.favorite_border_rounded,
          title: 'Vital Signs',
          color: _forestGreen,
        ),
        const SizedBox(height: 10),
        _twoCol(
          left: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _fieldLabel('Blood Pressure (mmHg)'),
              _textField(
                controller: _bloodPressureCtrl,
                hint: 'e.g. 120/80 mmHg',
                enabled: _isEditing,
              ),
            ],
          ),
          right: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _fieldLabel('Pulse Rate (bpm)'),
              _textField(
                controller: _pulseRateCtrl,
                hint: 'Enter pulse rate (bpm)',
                enabled: _isEditing,
                keyboardType: TextInputType.number,
                errorKey: 'pulseRate',
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ── STEP 5: SYSTEM-WISE REVIEW ────────────────────────────────────────────

  Widget _buildStep5SystemWiseReview() {
    return _sectionCard(
      icon: Icons.favorite_border_rounded,
      title: 'System-wise Review',
      subtitle: 'Detailed check of all organ systems',
      children: [
        for (int i = 0; i < AssessmentFormConstants.systemWiseGroups.length; i++)
          Builder(
            builder: (_) {
              final group = AssessmentFormConstants.systemWiseGroups[i];
              final selected = _systemWiseReview[group.key]!;
              return Container(
                margin: EdgeInsets.only(
                  bottom: i ==
                          AssessmentFormConstants.systemWiseGroups.length - 1
                      ? 0
                      : 12,
                ),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFFBFDFB),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _cardBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: Color(0xFF16A34A),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            group.title,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: _headingInk,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _checkboxList(
                      options: group.options,
                      selected: selected,
                      enabled: _isEditing,
                      onToggle: (val) => _toggleStringItem(selected, val),
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }

  // ── SHARED UI BUILDING BLOCKS ─────────────────────────────────────────────

  Widget _sectionCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required List<Widget> children,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: _paleSage,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: _forestGreen, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: _headingInk,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 13,
                        color: _mutedInk,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ...children,
        ],
      ),
    );
  }

  Widget _subHeading({
    required IconData icon,
    required String title,
    required Color color,
  }) {
    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: _headingInk,
            ),
          ),
        ),
      ],
    );
  }

  Widget _fieldLabel(String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
          color: _headingInk,
        ),
      ),
    );
  }

  Widget _twoCol({required Widget left, required Widget right}) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(1.0);
        if (constraints.maxWidth < 290 || scale >= 1.35) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              left,
              const SizedBox(height: 12),
              right,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: left),
            const SizedBox(width: 12),
            Expanded(child: right),
          ],
        );
      },
    );
  }

  Widget _textField({
    required TextEditingController controller,
    required String hint,
    required bool enabled,
    TextInputType? keyboardType,
    int maxLines = 1,
    String? errorKey,
  }) {
    final errorText = errorKey != null ? _fieldErrors[errorKey] : null;
    final fieldKey = errorKey != null ? _errorFieldKeys[errorKey] : null;
    final focusNode = errorKey != null ? _errorFocusNodes[errorKey] : null;
    return TextField(
      key: fieldKey,
      controller: controller,
      focusNode: focusNode,
      enabled: enabled,
      keyboardType: keyboardType,
      minLines: maxLines > 1 ? maxLines : 1,
      maxLines: maxLines > 1 ? maxLines + 2 : 1,
      onChanged: errorKey == null
          ? null
          : (_) {
              if (_fieldErrors.containsKey(errorKey)) {
                setState(() => _fieldErrors.remove(errorKey));
              }
            },
      style: TextStyle(
        fontSize: 14.5,
        fontWeight: FontWeight.w500,
        color: enabled ? _headingInk : const Color(0xFF33473C),
      ),
      decoration: _inputDecoration(hint: hint, enabled: enabled, errorText: errorText),
    );
  }

  Widget _dateField({
    required TextEditingController controller,
    required String hint,
    required bool enabled,
    required VoidCallback onTap,
    String? errorText,
  }) {
    return TextField(
      key: _errorFieldKeys['dob'],
      controller: controller,
      focusNode: _errorFocusNodes['dob'],
      readOnly: true,
      enabled: enabled,
      onTap: enabled ? onTap : null,
      style: TextStyle(
        fontSize: 14.5,
        fontWeight: FontWeight.w500,
        color: enabled ? _headingInk : const Color(0xFF33473C),
      ),
      decoration: _inputDecoration(
        hint: hint,
        enabled: enabled,
        errorText: errorText,
      ).copyWith(
        suffixIcon: Icon(
          Icons.calendar_today_outlined,
          size: 16,
          color: enabled ? _forestGreen : _mutedInk,
        ),
      ),
    );
  }

  Widget _dropdownField({
    required String value,
    required String hint,
    required List<String> options,
    required bool enabled,
    required ValueChanged<String?> onChanged,
  }) {
    final effectiveValue = options.contains(value) ? value : null;
    return DropdownButtonFormField<String>(
      initialValue: effectiveValue,
      isExpanded: true,
      dropdownColor: Colors.white,
      icon: const Icon(Icons.keyboard_arrow_down_rounded, color: _mutedInk),
      style: const TextStyle(
        fontSize: 14.5,
        fontWeight: FontWeight.w500,
        color: _headingInk,
      ),
      decoration: _inputDecoration(hint: hint, enabled: enabled).copyWith(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      ),
      hint: Text(
        hint,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 14, color: Color(0xFF7D8B83)),
      ),
      items: options
          .map(
            (opt) => DropdownMenuItem<String>(
              value: opt,
              child: Text(opt, overflow: TextOverflow.ellipsis),
            ),
          )
          .toList(),
      onChanged: enabled ? onChanged : null,
    );
  }

  InputDecoration _inputDecoration({
    required String hint,
    required bool enabled,
    String? errorText,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(fontSize: 14, color: Color(0xFF7D8B83)),
      errorText: errorText,
      errorMaxLines: 2,
      filled: true,
      fillColor: enabled ? Colors.white : const Color(0xFFF6F8F6),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _cardBorder),
      ),
      disabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _cardBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _forestGreen, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFB42318)),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFB42318), width: 1.5),
      ),
    );
  }

  Widget _yesNoToggle({
    required String value,
    required bool enabled,
    required ValueChanged<String> onChanged,
  }) {
    return Row(
      children: ['Yes', 'No'].map((opt) {
        final selected = value == opt;
        return Padding(
          padding: EdgeInsets.only(right: opt == 'Yes' ? 10 : 0),
          child: Semantics(
            button: true,
            selected: selected,
            label: opt,
            child: Material(
              color: selected ? _forestGreen : const Color(BrandHex.tint9),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(
                  color: selected ? _forestGreen : _cardBorder,
                ),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: enabled ? () => onChanged(opt) : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 10,
                  ),
                  child: Text(
                    opt,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: selected ? Colors.white : _headingInk,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _checkboxList({
    required List<String> options,
    required List<String> selected,
    required bool enabled,
    required ValueChanged<String> onToggle,
  }) {
    return _checkboxGrid<String>(
      items: options,
      labelOf: (option) => option,
      isChecked: selected.contains,
      enabled: enabled,
      onToggle: onToggle,
    );
  }

  Widget _checkboxGrid<T>({
    required List<T> items,
    required String Function(T) labelOf,
    required bool Function(T) isChecked,
    required bool enabled,
    required ValueChanged<T> onToggle,
  }) {
    final rowCount = (items.length + 1) ~/ 2;
    return Column(
      children: List.generate(rowCount, (rowIndex) {
        final firstIndex = rowIndex * 2;
        final secondIndex = firstIndex + 1;
        final first = items[firstIndex];
        final hasSecond = secondIndex < items.length;
        return Padding(
          padding: EdgeInsets.only(bottom: rowIndex == rowCount - 1 ? 0 : 8),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _tappableCheckRow(
                    label: labelOf(first),
                    checked: isChecked(first),
                    enabled: enabled,
                    onTap: () => onToggle(first),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: hasSecond
                      ? _tappableCheckRow(
                          label: labelOf(items[secondIndex]),
                          checked: isChecked(items[secondIndex]),
                          enabled: enabled,
                          onTap: () => onToggle(items[secondIndex]),
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        );
      }),
    );
  }

  Widget _tappableCheckRow({
    required String label,
    required bool checked,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    return Semantics(
      button: true,
      checked: checked,
      enabled: enabled,
      label: label,
      child: Material(
        color: checked ? const Color(BrandHex.tint9) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(
            color: checked ? _forestGreen : _cardBorder,
            width: checked ? 1.2 : 1.0,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onTap : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            child: Center(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: checked ? _forestGreen : Colors.white,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color:
                            checked ? _forestGreen : const Color(0xFF7B8B81),
                        width: 1.5,
                      ),
                    ),
                    child: checked
                        ? const Icon(
                            Icons.check_rounded,
                            size: 13,
                            color: Colors.white,
                          )
                        : null,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: checked ? FontWeight.w700 : FontWeight.w500,
                        color: _headingInk,
                        height: 1.25,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _conditionChip({
    required String label,
    required Color bgColor,
    required Color borderColor,
    required Color textColor,
    VoidCallback? onRemove,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: textColor,
              ),
            ),
          ),
          if (onRemove != null) ...[
            const SizedBox(width: 6),
            InkWell(
              onTap: onRemove,
              child: Icon(Icons.close_rounded, size: 15, color: textColor),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBottomBar() {
    final isFirst = _currentStep == 0;
    final isLast = _currentStep == 4;

    return Container(
      decoration: const BoxDecoration(
        color: _warmIvory,
        border: Border(top: BorderSide(color: Color(BrandHex.tint10))),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (isLast && !_isEditing)
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => _goToStep(_currentStep - 1),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: _headingInk,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: const BorderSide(color: _cardBorder),
                      ),
                    ),
                    child: Text(
                      widget.previousButtonLabel,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                )
              else
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton(
                        onPressed:
                            isFirst ? null : () => _goToStep(_currentStep - 1),
                        style: ButtonStyle(
                          backgroundColor: WidgetStateProperty.resolveWith(
                            (states) => states.contains(WidgetState.disabled)
                                ? _disabledBtnBg
                                : Colors.white,
                          ),
                          foregroundColor: WidgetStateProperty.resolveWith(
                            (states) => states.contains(WidgetState.disabled)
                                ? _disabledBtnFg
                                : _headingInk,
                          ),
                          elevation: const WidgetStatePropertyAll(0),
                          padding: const WidgetStatePropertyAll(
                            EdgeInsets.symmetric(horizontal: 10, vertical: 13),
                          ),
                          shape: WidgetStatePropertyAll(
                            RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(
                                color: isFirst ? _disabledBtnBg : _cardBorder,
                              ),
                            ),
                          ),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            widget.previousButtonLabel,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: isLast
                          ? ElevatedButton(
                              onPressed: _isSaving ? null : _handleSave,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _forestGreen,
                                disabledBackgroundColor:
                                    _forestGreen.withValues(alpha: 0.6),
                                foregroundColor: Colors.white,
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 13,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  _isSaving
                                      ? 'Saving...'
                                      : widget.submitButtonLabel,
                                  style: const TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            )
                          : ElevatedButton(
                              onPressed: () => _goToStep(_currentStep + 1),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _forestGreen,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 13,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  widget.nextButtonLabel,
                                  style: const TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                    ),
                  ],
                ),
              if (_isEditing && !isLast) ...[
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: _isSaving ? null : _handleSave,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _forestGreen,
                    backgroundColor: Colors.white,
                    side: const BorderSide(color: _cardBorder),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    _isSaving ? 'Saving...' : 'Save Progress',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
