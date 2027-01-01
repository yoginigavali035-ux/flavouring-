import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:nutraite/core/providers/auth_provider.dart';
import '../../core/constants/api_constants.dart';
import '../../core/services/api_service.dart';
import 'admin_patients_helper.dart';

typedef PatientFormSubmitCallback = Future<bool> Function(
  Map<String, dynamic> payload,
  bool isEditing,
);

class AdminCreateMemberModal extends StatefulWidget {
  final Map<String, dynamic>? member;
  final VoidCallback onSuccess;
  final List<dynamic>? initialPlans;
  final List<dynamic>? initialTrainers;
  final List<dynamic>? initialGoals;
  final bool autoFetch;
  final PatientFormSubmitCallback? onSubmitPayload;

  const AdminCreateMemberModal({
    super.key,
    this.member,
    required this.onSuccess,
    this.initialPlans,
    this.initialTrainers,
    this.initialGoals,
    this.autoFetch = true,
    this.onSubmitPayload,
  });

  @override
  State<AdminCreateMemberModal> createState() => _AdminCreateMemberModalState();
}

class _AdminCreateMemberModalState extends State<AdminCreateMemberModal> {
  final _formKey = GlobalKey<FormState>();
  final ScrollController _scrollController = ScrollController();
  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _hasAttemptedSubmit = false;

  List<dynamic> _membershipPlans = [];
  List<dynamic> _trainers = [];
  List<dynamic> _goalsList = [];

  File? _profileImage;
  final ImagePicker _picker = ImagePicker();

  final Map<String, bool> _expandedSections = {
    'personal': true,
    'address': false,
    'membership': false,
    'emergency': false,
    'health': false,
    'assignment': false,
  };

  // Required field keys & focus nodes so collapsed invalid fields open + focus cleanly
  final _firstNameKey = GlobalKey();
  final _lastNameKey = GlobalKey();
  final _mobileKey = GlobalKey();
  final _planKey = GlobalKey();
  final _startDateKey = GlobalKey();
  final _amountKey = GlobalKey();
  final _paidAmountKey = GlobalKey();

  final _firstNameFocus = FocusNode();
  final _lastNameFocus = FocusNode();
  final _mobileFocus = FocusNode();
  final _planFocus = FocusNode();
  final _startDateFocus = FocusNode();
  final _amountFocus = FocusNode();
  final _paidAmountFocus = FocusNode();

  late TextEditingController _firstNameCtrl;
  late TextEditingController _lastNameCtrl;
  late TextEditingController _emailCtrl;
  late TextEditingController _passwordCtrl;
  late TextEditingController _mobileCtrl;
  late TextEditingController _phoneCtrl;
  late TextEditingController _dobCtrl;
  late TextEditingController _addressCtrl;
  late TextEditingController _cityCtrl;
  late TextEditingController _stateCtrl;
  late TextEditingController _zipCodeCtrl;
  late TextEditingController _startDateCtrl;
  late TextEditingController _endDateCtrl;
  late TextEditingController _discountValueCtrl;
  late TextEditingController _amountCtrl;
  late TextEditingController _paidAmountCtrl;
  late TextEditingController _pendingInstallmentCtrl;
  late TextEditingController _nextPaymentDateCtrl;
  late TextEditingController _emergencyContactCtrl;
  late TextEditingController _emergencyPhoneCtrl;
  late TextEditingController _medicalConditionsCtrl;
  late TextEditingController _notesCtrl;

  String? _gender;
  String? _membershipPlan;
  String _discountType = 'Percentage';
  String _paymentMode = 'Cash';
  String? _assignTrainer;
  String? _assignTrainer2;
  String? _goals;

  @override
  void initState() {
    super.initState();
    _membershipPlans = List<dynamic>.from(widget.initialPlans ?? const []);
    _trainers = List<dynamic>.from(widget.initialTrainers ?? const []);
    _goalsList = List<dynamic>.from(widget.initialGoals ?? const []);
    _initControllers();
    if (widget.autoFetch) {
      _fetchDropdownData();
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _firstNameFocus.dispose();
    _lastNameFocus.dispose();
    _mobileFocus.dispose();
    _planFocus.dispose();
    _startDateFocus.dispose();
    _amountFocus.dispose();
    _paidAmountFocus.dispose();

    _firstNameCtrl.dispose();
    _lastNameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _mobileCtrl.dispose();
    _phoneCtrl.dispose();
    _dobCtrl.dispose();
    _addressCtrl.dispose();
    _cityCtrl.dispose();
    _stateCtrl.dispose();
    _zipCodeCtrl.dispose();
    _startDateCtrl.dispose();
    _endDateCtrl.dispose();
    _discountValueCtrl.dispose();
    _amountCtrl.dispose();
    _paidAmountCtrl.dispose();
    _pendingInstallmentCtrl.dispose();
    _nextPaymentDateCtrl.dispose();
    _emergencyContactCtrl.dispose();
    _emergencyPhoneCtrl.dispose();
    _medicalConditionsCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  void _initControllers() {
    final m = widget.member;
    final bool isEditing = m != null;

    String fName = '';
    String lName = '';
    if (isEditing && m['name'] != null) {
      final parts = m['name'].toString().trim().split(RegExp(r'\s+'));
      fName = parts.isNotEmpty ? parts[0] : '';
      lName = parts.length > 1 ? parts.sublist(1).join(' ') : '';
    } else if (isEditing && m['firstName'] != null) {
      fName = m['firstName']?.toString() ?? '';
      lName = m['lastName']?.toString() ?? '';
    }

    _firstNameCtrl = TextEditingController(text: fName);
    _lastNameCtrl = TextEditingController(text: lName);
    _emailCtrl = TextEditingController(
      text: isEditing ? (m['email'] ?? m['user']?['email'] ?? '') : '',
    );
    _passwordCtrl = TextEditingController();
    _mobileCtrl = TextEditingController(
      text: isEditing
          ? (m['mobileNumber'] ?? m['phone'] ?? m['user']?['mobileNumber'] ?? '')
          : '',
    );
    _phoneCtrl = TextEditingController(
      text: isEditing ? (m['alternateMobile'] ?? '') : '',
    );
    _dobCtrl = TextEditingController(
      text: isEditing && m['dateOfBirth'] != null
          ? _formatDate(m['dateOfBirth'].toString())
          : '',
    );
    _addressCtrl =
        TextEditingController(text: isEditing ? (m['address'] ?? '') : '');
    _cityCtrl = TextEditingController(text: isEditing ? (m['city'] ?? '') : '');
    _stateCtrl =
        TextEditingController(text: isEditing ? (m['state'] ?? '') : '');
    _zipCodeCtrl =
        TextEditingController(text: isEditing ? (m['zipCode'] ?? '') : '');
    _startDateCtrl = TextEditingController(
      text: isEditing && m['startDate'] != null
          ? _formatDate(m['startDate'].toString())
          : '',
    );
    _endDateCtrl = TextEditingController(
      text: isEditing && m['endDate'] != null
          ? _formatDate(m['endDate'].toString())
          : '',
    );
    _discountValueCtrl = TextEditingController(
      text: isEditing ? (m['discountValue']?.toString() ?? '') : '',
    );
    _amountCtrl = TextEditingController(
      text: isEditing ? (m['planAmount']?.toString() ?? '') : '',
    );
    _paidAmountCtrl = TextEditingController(
      text: isEditing ? (m['paidAmount']?.toString() ?? '') : '',
    );
    _pendingInstallmentCtrl = TextEditingController();
    _nextPaymentDateCtrl = TextEditingController(
      text: isEditing && m['nextPaymentDate'] != null
          ? _formatDate(m['nextPaymentDate'].toString())
          : '',
    );
    _emergencyContactCtrl = TextEditingController(
      text: isEditing ? (m['emergencyContactPerson'] ?? '') : '',
    );
    _emergencyPhoneCtrl = TextEditingController(
      text: isEditing ? (m['emergencyContactNumber'] ?? '') : '',
    );
    _medicalConditionsCtrl = TextEditingController(
      text: isEditing ? (m['medicalConditions'] ?? '') : '',
    );
    _notesCtrl =
        TextEditingController(text: isEditing ? (m['notes'] ?? '') : '');

    _gender = isEditing ? m['gender']?.toString() : null;
    if (isEditing) {
      final rawPlan = m['membershipPlan'];
      if (rawPlan != null && rawPlan.toString().trim().isNotEmpty) {
        _membershipPlan = rawPlan.toString().trim();
      } else if (m['membershipPlanId'] is Map) {
        _membershipPlan =
            (m['membershipPlanId']['name'] ?? m['membershipPlanId']['planName'])
                ?.toString();
      }
    }
    _discountType = isEditing && m['discountType'] != null
        ? m['discountType'].toString()
        : 'Percentage';
    _paymentMode = isEditing && m['paymentMode'] != null
        ? m['paymentMode'].toString()
        : 'Cash';
    if (isEditing) {
      final t1 = m['assignedTrainerId'] ?? m['trainerId'];
      _assignTrainer = t1 is Map
          ? (t1['_id'] ?? t1['id'] ?? t1['user']?['_id'])?.toString()
          : t1?.toString();

      final t2 = m['assignedTrainer2Id'] ?? m['trainer2Id'];
      _assignTrainer2 = t2 is Map
          ? (t2['_id'] ?? t2['id'] ?? t2['user']?['_id'])?.toString()
          : t2?.toString();
    } else {
      _assignTrainer = null;
      _assignTrainer2 = null;
    }
    _goals = isEditing ? m['fitnessGoal']?.toString() : null;
  }

  void _showImagePicker() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (_) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(
                Icons.photo_library_outlined,
                color: AdminPatientsPalette.forestGreen,
              ),
              title: const Text(
                'Choose from Gallery',
                style: TextStyle(
                  color: AdminPatientsPalette.darkText,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onTap: () {
                Navigator.pop(context);
                _pickImage(ImageSource.gallery);
              },
            ),
            ListTile(
              leading: const Icon(
                Icons.camera_alt_outlined,
                color: AdminPatientsPalette.forestGreen,
              ),
              title: const Text(
                'Take a Photo',
                style: TextStyle(
                  color: AdminPatientsPalette.darkText,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onTap: () {
                Navigator.pop(context);
                _pickImage(ImageSource.camera);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickImage(ImageSource source) async {
    final XFile? image = await _picker.pickImage(source: source);
    if (image != null && mounted) {
      setState(() {
        _profileImage = File(image.path);
      });
    }
  }

  Future<void> _selectDate(TextEditingController controller) async {
    DateTime initialDate = DateTime.now();
    if (controller.text.isNotEmpty) {
      try {
        initialDate = DateTime.parse(controller.text);
      } catch (_) {}
    }
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(1900),
      lastDate: DateTime(2101),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: AdminPatientsPalette.forestGreen,
              onPrimary: Colors.white,
              surface: Colors.white,
              onSurface: AdminPatientsPalette.darkText,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null && mounted) {
      setState(() {
        controller.text = DateFormat('yyyy-MM-dd').format(picked);
      });
    }
  }

  String _formatDate(String isoString) {
    try {
      return DateFormat('yyyy-MM-dd').format(DateTime.parse(isoString));
    } catch (_) {
      return '';
    }
  }

  Future<void> _fetchDropdownData() async {
    try {
      final plansRes = await ApiService.get(ApiConstants.nutraMembershipPlans);
      if (mounted && plansRes.data != null) {
        setState(() {
          _membershipPlans = plansRes.data['data'] ?? plansRes.data ?? [];
        });
      }
    } catch (e) {
      debugPrint('Error fetching plans: $e');
    }

    try {
      final trainersRes = await ApiService.get(ApiConstants.nutraTrainers);
      if (mounted && trainersRes.data != null) {
        setState(() {
          _trainers = trainersRes.data['data'] ?? trainersRes.data ?? [];
        });
      }
    } catch (e) {
      debugPrint('Error fetching trainers: $e');
    }

    try {
      final goalsRes = await ApiService.get(ApiConstants.nutraPlanGoals);
      if (mounted && goalsRes.data != null) {
        setState(() {
          _goalsList = goalsRes.data['data'] ?? goalsRes.data ?? [];
        });
      }
    } catch (e) {
      debugPrint('Error fetching goals: $e');
    }
  }

  Future<void> _addNewGoal() async {
    final goalController = TextEditingController();
    bool isSaving = false;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setStateDialog) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: AdminPatientsPalette.sageBorder),
          ),
          title: const Text(
            'Add New Goal',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: AdminPatientsPalette.darkText,
            ),
          ),
          content: TextFormField(
            controller: goalController,
            decoration: _inputDecoration('Enter goal name'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text(
                'Cancel',
                style: TextStyle(
                  color: AdminPatientsPalette.mutedText,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            ElevatedButton(
              onPressed: isSaving
                  ? null
                  : () async {
                      if (goalController.text.trim().isEmpty) return;
                      final messenger = ScaffoldMessenger.of(context);
                      setStateDialog(() => isSaving = true);
                      try {
                        final res = await ApiService.post(
                          ApiConstants.nutraPlanGoals,
                          data: {'name': goalController.text.trim()},
                        );
                        if (res.data['success'] == true ||
                            res.statusCode == 200 ||
                            res.statusCode == 201) {
                          if (mounted) {
                            setState(() {
                              _goalsList.add({'name': goalController.text.trim()});
                              _goals = goalController.text.trim();
                            });
                          }
                          if (ctx.mounted) {
                            Navigator.pop(ctx);
                          }
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text('Goal added successfully!'),
                              backgroundColor: AdminPatientsPalette.forestGreen,
                            ),
                          );
                        }
                      } catch (e) {
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text('Failed to add goal: $e'),
                            backgroundColor: AdminPatientsPalette.danger,
                          ),
                        );
                      } finally {
                        if (ctx.mounted) setStateDialog(() => isSaving = false);
                      }
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: AdminPatientsPalette.forestGreen,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: isSaving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : const Text(
                      'Save',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
            ),
          ],
        ),
      ),
    );
    goalController.dispose();
  }

  void _calculateAmount() {
    if (_membershipPlan == null) return;
    final plan = _membershipPlans.firstWhere(
      (p) => p['name'] == _membershipPlan,
      orElse: () => null,
    );
    if (plan == null) return;

    final double basePrice =
        double.tryParse(plan['price']?.toString() ?? '0') ?? 0;
    final double discountVal = double.tryParse(_discountValueCtrl.text) ?? 0;
    double finalAmount = basePrice;

    if (_discountType == 'Percentage') {
      finalAmount = basePrice - ((basePrice * discountVal) / 100);
    } else {
      finalAmount = basePrice - discountVal;
    }

    if (finalAmount < 0) finalAmount = 0;
    _amountCtrl.text = finalAmount.toStringAsFixed(0);
  }

  bool _isPlanSelectedValid() {
    if (_membershipPlan == null || _membershipPlan!.trim().isEmpty) {
      return false;
    }
    return _membershipPlans.any((p) => p['name'] == _membershipPlan);
  }

  /// Checks every required field across all sections (including collapsed ones),
  /// expands the section of the first failing field, and scrolls + focuses it.
  bool _validateAndFocusFirstError() {
    final bool isEditing = widget.member != null;
    setState(() => _hasAttemptedSubmit = true);

    String? targetSection;
    GlobalKey? targetKey;
    FocusNode? targetFocus;

    if (_firstNameCtrl.text.trim().isEmpty) {
      targetSection = 'personal';
      targetKey = _firstNameKey;
      targetFocus = _firstNameFocus;
    } else if (_lastNameCtrl.text.trim().isEmpty) {
      targetSection = 'personal';
      targetKey = _lastNameKey;
      targetFocus = _lastNameFocus;
    } else if (_mobileCtrl.text.trim().isEmpty) {
      targetSection = 'personal';
      targetKey = _mobileKey;
      targetFocus = _mobileFocus;
    } else if (!_isPlanSelectedValid()) {
      targetSection = 'membership';
      targetKey = _planKey;
      targetFocus = _planFocus;
    } else if (_startDateCtrl.text.trim().isEmpty) {
      targetSection = 'membership';
      targetKey = _startDateKey;
      targetFocus = _startDateFocus;
    } else if (_amountCtrl.text.trim().isEmpty) {
      targetSection = 'membership';
      targetKey = _amountKey;
      targetFocus = _amountFocus;
    } else if (!isEditing && _paidAmountCtrl.text.trim().isEmpty) {
      targetSection = 'membership';
      targetKey = _paidAmountKey;
      targetFocus = _paidAmountFocus;
    }

    if (targetSection != null) {
      setState(() {
        _expandedSections[targetSection!] = true;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _formKey.currentState?.validate();
        final ctx = targetKey?.currentContext;
        if (ctx != null) {
          Scrollable.ensureVisible(
            ctx,
            duration: const Duration(milliseconds: 220),
            alignment: 0.25,
          );
        }
        targetFocus?.requestFocus();
      });
      return false;
    }

    return _formKey.currentState?.validate() ?? true;
  }

  Future<void> _submit() async {
    if (!_validateAndFocusFirstError()) return;
    setState(() => _isLoading = true);

    try {
      final bool isEditing = widget.member != null;
      final plan = _membershipPlans.firstWhere(
        (p) => p['name'] == _membershipPlan,
        orElse: () => null,
      );
      final double originalAmt = plan != null
          ? double.tryParse(plan['price']?.toString() ?? '0') ?? 0
          : (double.tryParse(_amountCtrl.text) ?? 0);

      final payload = <String, dynamic>{
        'name': '${_firstNameCtrl.text} ${_lastNameCtrl.text}'.trim(),
        'email': _emailCtrl.text.trim(),
        'mobileNumber': _mobileCtrl.text.trim(),
        'alternateMobile': _phoneCtrl.text.trim(),
        'gender': _gender,
        'dateOfBirth': _dobCtrl.text.isNotEmpty ? _dobCtrl.text : null,
        'address': _addressCtrl.text.trim(),
        'city': _cityCtrl.text.trim(),
        'state': _stateCtrl.text.trim(),
        'zipCode': _zipCodeCtrl.text.trim(),
        'fitnessGoal': _goals,
        'medicalConditions': _medicalConditionsCtrl.text.trim(),
        'emergencyContactPerson': _emergencyContactCtrl.text.trim(),
        'emergencyContactNumber': _emergencyPhoneCtrl.text.trim(),
        'membershipPlan': _membershipPlan,
        'membershipPlanId': plan != null ? (plan['_id'] ?? plan['id']) : null,
        'startDate': _startDateCtrl.text.isNotEmpty ? _startDateCtrl.text : null,
        'endDate': _endDateCtrl.text.isNotEmpty ? _endDateCtrl.text : null,
        'nextPaymentDate': _nextPaymentDateCtrl.text.isNotEmpty
            ? _nextPaymentDateCtrl.text
            : null,
        'planAmount': double.tryParse(_amountCtrl.text) ?? 0,
        'paidAmount': double.tryParse(_paidAmountCtrl.text) ?? 0,
        'discountValue': double.tryParse(_discountValueCtrl.text) ?? 0,
        'discountType': _discountType,
        'originalAmount': originalAmt,
        'paymentMode': _paymentMode,
        'notes': _notesCtrl.text.trim(),
        'trainerId': _assignTrainer,
        'trainer2Id': _assignTrainer2,
        'status': 'Active',
        'consultationForm':
            '{"clientInformation":{"name":"","email":"","contactNumber":"","gender":"","dob":""},"dietaryInformation":{"foodAllergies":"No","foodAllergiesSpecify":"","currentDiet":"","favoriteFoods":"","dislikedFoods":""},"healthFitnessInformation":{"healthGoals":"","healthConditions":"No","healthConditionsSpecify":"","medications":"No","medicationsSpecify":"","exerciseRoutine":"","sleepHours":""},"lifestyleInformation":{"dailySchedule":"","smokeOrAlcohol":"No","smokeOrAlcoholSpecify":"","stressLevel":""},"recallReport":{"remarks":""}}'
      };

      if (_passwordCtrl.text.trim().isNotEmpty) {
        payload['password'] = _passwordCtrl.text.trim();
      }

      if (isEditing) {
        final double pending =
            double.tryParse(_pendingInstallmentCtrl.text) ?? 0;
        if (pending > 0) {
          final double currentPaid =
              double.tryParse(widget.member!['paidAmount']?.toString() ?? '0') ??
                  0;
          payload['paidAmount'] = currentPaid + pending;
        }
      }

      // Remove null values to prevent backend ObjectId cast errors
      payload.removeWhere((key, value) => value == null || value == '');

      if (widget.onSubmitPayload != null) {
        final ok = await widget.onSubmitPayload!(payload, isEditing);
        if (ok) {
          widget.onSuccess();
          if (mounted) Navigator.pop(context);
        }
        return;
      }

      dynamic finalPayload;
      if (_profileImage != null) {
        final formDataMap = {...payload};
        formDataMap.removeWhere((key, value) => value == null);
        finalPayload = FormData.fromMap(formDataMap);
        finalPayload.files.add(
          MapEntry(
            'profilePicture',
            await MultipartFile.fromFile(_profileImage!.path),
          ),
        );
      } else {
        finalPayload = payload;
      }

      final response = isEditing
          ? await ApiService.put(
              ApiConstants.nutraMemberUpdate(
                widget.member!['_id'] ?? widget.member!['id'],
              ),
              data: finalPayload,
            )
          : await ApiService.post(
              ApiConstants.nutraMembers,
              data: finalPayload,
            );

      if (response.data['success'] == true) {
        widget.onSuccess();
        if (mounted) {
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                isEditing
                    ? 'Patient updated successfully'
                    : 'Patient created successfully',
              ),
              backgroundColor: AdminPatientsPalette.forestGreen,
            ),
          );
        }
      } else {
        throw Exception(response.data['message'] ?? 'Failed to save patient');
      }
    } on DioException catch (e) {
      String errMsg = 'Error saving patient';
      if (e.response != null && e.response!.data != null) {
        if (e.response!.data is Map) {
          errMsg = e.response!.data['message'] ??
              e.response!.data['error'] ??
              e.response!.data.toString();
        } else {
          errMsg = e.response!.data.toString();
        }
      } else {
        errMsg = e.message ?? e.toString();
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errMsg),
            backgroundColor: AdminPatientsPalette.danger,
          ),
        );
      }
      debugPrint('Backend error details: ${e.response?.data}');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: AdminPatientsPalette.danger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  InputDecoration _dec(String hint, {Widget? suffix}) {
    const rad = BorderRadius.all(Radius.circular(10));
    const borderSide = BorderSide(color: AdminPatientsPalette.sageBorder);
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF7D8B83), fontSize: 13.5),
      filled: true,
      fillColor: Colors.white,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: const OutlineInputBorder(borderRadius: rad, borderSide: borderSide),
      enabledBorder:
          const OutlineInputBorder(borderRadius: rad, borderSide: borderSide),
      focusedBorder: const OutlineInputBorder(
        borderRadius: rad,
        borderSide:
            BorderSide(color: AdminPatientsPalette.forestGreen, width: 1.5),
      ),
      errorBorder: const OutlineInputBorder(
        borderRadius: rad,
        borderSide: BorderSide(color: AdminPatientsPalette.danger),
      ),
      focusedErrorBorder: const OutlineInputBorder(
        borderRadius: rad,
        borderSide: BorderSide(color: AdminPatientsPalette.danger, width: 1.5),
      ),
      suffixIcon: suffix,
    );
  }

  InputDecoration _inputDecoration(String hint) => _dec(hint);

  Widget _labeledField(
    String label,
    Widget field, {
    Key? containerKey,
  }) {
    return Container(
      key: containerKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: AdminPatientsPalette.darkText,
            ),
          ),
          const SizedBox(height: 5),
          field,
        ],
      ),
    );
  }

  Widget _responsiveTwoCol(Widget first, Widget second) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 260) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [first, const SizedBox(height: 12), second],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: first),
            const SizedBox(width: 10),
            Expanded(child: second),
          ],
        );
      },
    );
  }

  Widget _buildAccordionSection({
    required String sectionKey,
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    final isExpanded = _expandedSections[sectionKey] == true;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AdminPatientsPalette.sageBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            key: Key('section_header_$sectionKey'),
            onTap: () {
              setState(() {
                _expandedSections[sectionKey] = !isExpanded;
              });
            },
            borderRadius: BorderRadius.vertical(
              top: const Radius.circular(14),
              bottom: Radius.circular(isExpanded ? 0 : 14),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              child: Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: AdminPatientsPalette.sageSoft,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      icon,
                      size: 17,
                      color: AdminPatientsPalette.forestGreen,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AdminPatientsPalette.darkText,
                      ),
                    ),
                  ),
                  Icon(
                    isExpanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: AdminPatientsPalette.darkText,
                  ),
                ],
              ),
            ),
          ),
          if (isExpanded) ...[
            const Divider(
              height: 1,
              thickness: 1,
              color: AdminPatientsPalette.sageBorder,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPhotoPicker() {
    final existingUrl = widget.member != null
        ? AdminPatientsHelper.resolveMemberPhotoUrl(
            Map<String, dynamic>.from(widget.member!),
          )
        : null;

    Widget avatarContent() {
      if (_profileImage != null) {
        return Image.file(_profileImage!, fit: BoxFit.cover);
      }
      if (existingUrl != null) {
        return Image.network(
          existingUrl,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => const Icon(
            Icons.camera_alt_outlined,
            size: 32,
            color: AdminPatientsPalette.forestGreen,
          ),
        );
      }
      return const Icon(
        Icons.camera_alt_outlined,
        size: 32,
        color: AdminPatientsPalette.forestGreen,
      );
    }

    return Center(
      child: GestureDetector(
        key: const Key('patient_photo_picker'),
        onTap: _showImagePicker,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: 86,
              height: 86,
              decoration: const BoxDecoration(
                color: AdminPatientsPalette.sageSoft,
                shape: BoxShape.circle,
              ),
              clipBehavior: Clip.antiAlias,
              child: avatarContent(),
            ),
            Positioned(
              bottom: 0,
              right: 0,
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AdminPatientsPalette.forestGreen,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
                child: const Icon(
                  Icons.edit_outlined,
                  color: Colors.white,
                  size: 13,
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
    final bool isEditing = widget.member != null;
    final availableHeight = (MediaQuery.sizeOf(context).height -
            MediaQuery.viewInsetsOf(context).bottom -
            24)
        .clamp(260.0, 820.0);

    final planOptions = _membershipPlans
        .map((p) => p['name']?.toString() ?? '')
        .where((name) => name.isNotEmpty)
        .toSet()
        .map((name) {
      final p = _membershipPlans.firstWhere((e) => e['name'].toString() == name);
      return PatientSelectOption<String>(
        value: name,
        label: '$name (₹${p['price'] ?? 0})',
      );
    }).toList();

    final goalOptions = _goalsList
        .map((g) => g['name']?.toString() ?? '')
        .where((name) => name.isNotEmpty)
        .toSet()
        .map((name) => PatientSelectOption<String>(value: name, label: name))
        .toList();

    final trainerIds = _trainers
        .map((t) => (t['_id'] ?? t['id'] ?? t['user']?['_id'] ?? '').toString())
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();

    final trainerOptions = trainerIds.map((id) {
      final trainer = _trainers.firstWhere(
        (t) => (t['_id'] ?? t['id'] ?? t['user']?['_id'] ?? '').toString() == id,
      );
      final name = (trainer['fullName'] ??
              trainer['name'] ??
              trainer['user']?['fullName'] ??
              trainer['user']?['name'] ??
              'Trainer')
          .toString();
      return PatientSelectOption<String>(value: id, label: name);
    }).toList();

    return Dialog(
      backgroundColor: AdminPatientsPalette.background,
      insetPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 560,
          maxHeight: availableHeight,
        ),
        child: Column(
          children: [
            // ── Header ──────────────────────────────────────────────────
            Container(
              color: AdminPatientsPalette.forestGreen,
              padding: const EdgeInsets.fromLTRB(18, 12, 8, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      isEditing ? 'Edit Patient' : 'Add New Patient',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white),
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),

            // ── Body Form ───────────────────────────────────────────────
            Expanded(
              child: Form(
                key: _formKey,
                autovalidateMode: _hasAttemptedSubmit
                    ? AutovalidateMode.onUserInteraction
                    : AutovalidateMode.disabled,
                child: ListView(
                  controller: _scrollController,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                  children: [
                    _buildAccordionSection(
                      sectionKey: 'personal',
                      title: 'Personal Information',
                      icon: Icons.person_outline_rounded,
                      children: [
                        _buildPhotoPicker(),
                        const SizedBox(height: 16),
                        _responsiveTwoCol(
                          _labeledField(
                            'First Name *',
                            TextFormField(
                              key: const Key('field_first_name'),
                              controller: _firstNameCtrl,
                              focusNode: _firstNameFocus,
                              decoration: _dec('First name'),
                              validator: (v) =>
                                  (v == null || v.trim().isEmpty)
                                      ? 'Required'
                                      : null,
                            ),
                            containerKey: _firstNameKey,
                          ),
                          _labeledField(
                            'Last Name *',
                            TextFormField(
                              key: const Key('field_last_name'),
                              controller: _lastNameCtrl,
                              focusNode: _lastNameFocus,
                              decoration: _dec('Last name'),
                              validator: (v) =>
                                  (v == null || v.trim().isEmpty)
                                      ? 'Required'
                                      : null,
                            ),
                            containerKey: _lastNameKey,
                          ),
                        ),
                        const SizedBox(height: 12),
                        _labeledField(
                          'Email',
                          TextFormField(
                            controller: _emailCtrl,
                            decoration: _dec('email@clinic.com'),
                            keyboardType: TextInputType.emailAddress,
                          ),
                        ),
                        const SizedBox(height: 12),
                        _labeledField(
                          'Password',
                          TextFormField(
                            controller: _passwordCtrl,
                            obscureText: _obscurePassword,
                            decoration: _dec(
                              isEditing
                                  ? 'Leave blank to keep current password'
                                  : 'Enter password',
                              suffix: IconButton(
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_off_outlined
                                      : Icons.visibility_outlined,
                                  size: 19,
                                  color: AdminPatientsPalette.mutedText,
                                ),
                                onPressed: () => setState(
                                  () => _obscurePassword = !_obscurePassword,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        _responsiveTwoCol(
                          _labeledField(
                            'Mobile *',
                            TextFormField(
                              key: const Key('field_mobile'),
                              controller: _mobileCtrl,
                              focusNode: _mobileFocus,
                              decoration: _dec('Mobile number'),
                              keyboardType: TextInputType.phone,
                              validator: (v) =>
                                  (v == null || v.trim().isEmpty)
                                      ? 'Required'
                                      : null,
                            ),
                            containerKey: _mobileKey,
                          ),
                          _labeledField(
                            'Alternate Phone',
                            TextFormField(
                              controller: _phoneCtrl,
                              decoration: _dec('Optional'),
                              keyboardType: TextInputType.phone,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        _responsiveTwoCol(
                          _labeledField(
                            'Date of Birth',
                            TextFormField(
                              controller: _dobCtrl,
                              readOnly: true,
                              onTap: () => _selectDate(_dobCtrl),
                              decoration: _dec(
                                'YYYY-MM-DD',
                                suffix: const Icon(
                                  Icons.calendar_today_outlined,
                                  color: AdminPatientsPalette.forestGreen,
                                  size: 17,
                                ),
                              ),
                            ),
                          ),
                          _labeledField(
                            'Gender',
                            ThemedPatientDropdown<String>(
                              fieldKey: const Key('field_gender_dropdown'),
                              value: ['Male', 'Female', 'Other'].contains(_gender)
                                  ? _gender
                                  : null,
                              hint: 'Select gender',
                              options: const [
                                PatientSelectOption(value: 'Male', label: 'Male'),
                                PatientSelectOption(
                                  value: 'Female',
                                  label: 'Female',
                                ),
                                PatientSelectOption(
                                  value: 'Other',
                                  label: 'Other',
                                ),
                              ],
                              onChanged: (v) => setState(() => _gender = v),
                            ),
                          ),
                        ),
                      ],
                    ),

                    _buildAccordionSection(
                      sectionKey: 'address',
                      title: 'Address',
                      icon: Icons.location_on_outlined,
                      children: [
                        _labeledField(
                          'Address',
                          TextFormField(
                            controller: _addressCtrl,
                            maxLines: 2,
                            decoration: _dec('Street / locality'),
                          ),
                        ),
                        const SizedBox(height: 12),
                        _responsiveTwoCol(
                          _labeledField(
                            'City',
                            TextFormField(
                              controller: _cityCtrl,
                              decoration: _dec('City'),
                            ),
                          ),
                          _labeledField(
                            'State',
                            TextFormField(
                              controller: _stateCtrl,
                              decoration: _dec('State'),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        _labeledField(
                          'Zip Code',
                          TextFormField(
                            controller: _zipCodeCtrl,
                            decoration: _dec('Zip code'),
                            keyboardType: TextInputType.number,
                          ),
                        ),
                      ],
                    ),

                    _buildAccordionSection(
                      sectionKey: 'membership',
                      title: 'Membership Details',
                      icon: Icons.card_membership_outlined,
                      children: [
                        _labeledField(
                          'Membership Plan *',
                          FormField<String>(
                            initialValue: _isPlanSelectedValid()
                                ? _membershipPlan
                                : null,
                            validator: (_) =>
                                _isPlanSelectedValid() ? null : 'Required',
                            builder: (fieldState) => Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                ThemedPatientDropdown<String>(
                                  fieldKey: const Key('field_membership_plan'),
                                  focusNode: _planFocus,
                                  value: _isPlanSelectedValid()
                                      ? _membershipPlan
                                      : null,
                                  hint: 'Select plan',
                                  options: planOptions,
                                  hasError: fieldState.hasError,
                                  onChanged: (v) {
                                    setState(() {
                                      _membershipPlan = v;
                                      _calculateAmount();
                                    });
                                    fieldState.didChange(v);
                                  },
                                ),
                                if (fieldState.hasError)
                                  Padding(
                                    padding: const EdgeInsets.only(
                                      top: 5,
                                      left: 12,
                                    ),
                                    child: Text(
                                      fieldState.errorText!,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: AdminPatientsPalette.danger,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          containerKey: _planKey,
                        ),
                        const SizedBox(height: 12),
                        _responsiveTwoCol(
                          _labeledField(
                            'Discount Type',
                            ThemedPatientDropdown<String>(
                              value: ['Percentage', 'Amount']
                                      .contains(_discountType)
                                  ? _discountType
                                  : 'Percentage',
                              hint: 'Select type',
                              options: const [
                                PatientSelectOption(
                                  value: 'Percentage',
                                  label: 'Percentage',
                                ),
                                PatientSelectOption(
                                  value: 'Amount',
                                  label: 'Amount',
                                ),
                              ],
                              onChanged: (v) {
                                if (v == null) return;
                                setState(() {
                                  _discountType = v;
                                  _calculateAmount();
                                });
                              },
                            ),
                          ),
                          _labeledField(
                            'Discount Value',
                            TextFormField(
                              controller: _discountValueCtrl,
                              decoration: _dec('0'),
                              keyboardType: TextInputType.number,
                              onChanged: (_) => _calculateAmount(),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        _responsiveTwoCol(
                          _labeledField(
                            'Start Date *',
                            TextFormField(
                              key: const Key('field_start_date'),
                              controller: _startDateCtrl,
                              focusNode: _startDateFocus,
                              readOnly: true,
                              onTap: () => _selectDate(_startDateCtrl),
                              decoration: _dec(
                                'YYYY-MM-DD',
                                suffix: const Icon(
                                  Icons.calendar_today_outlined,
                                  color: AdminPatientsPalette.forestGreen,
                                  size: 17,
                                ),
                              ),
                              validator: (v) =>
                                  (v == null || v.trim().isEmpty)
                                      ? 'Required'
                                      : null,
                            ),
                            containerKey: _startDateKey,
                          ),
                          _labeledField(
                            'End Date',
                            TextFormField(
                              controller: _endDateCtrl,
                              readOnly: true,
                              onTap: () => _selectDate(_endDateCtrl),
                              decoration: _dec(
                                'YYYY-MM-DD',
                                suffix: const Icon(
                                  Icons.calendar_today_outlined,
                                  color: AdminPatientsPalette.forestGreen,
                                  size: 17,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        _responsiveTwoCol(
                          _labeledField(
                            'Final Amount *',
                            TextFormField(
                              key: const Key('field_final_amount'),
                              controller: _amountCtrl,
                              focusNode: _amountFocus,
                              decoration: _dec('0'),
                              keyboardType: TextInputType.number,
                              validator: (v) =>
                                  (v == null || v.trim().isEmpty)
                                      ? 'Required'
                                      : null,
                            ),
                            containerKey: _amountKey,
                          ),
                          isEditing
                              ? _labeledField(
                                  'Pending Installment',
                                  TextFormField(
                                    controller: _pendingInstallmentCtrl,
                                    decoration: _dec('0'),
                                    keyboardType: TextInputType.number,
                                  ),
                                )
                              : _labeledField(
                                  'Paid Amount *',
                                  TextFormField(
                                    key: const Key('field_paid_amount'),
                                    controller: _paidAmountCtrl,
                                    focusNode: _paidAmountFocus,
                                    decoration: _dec('0'),
                                    keyboardType: TextInputType.number,
                                    validator: (v) =>
                                        (v == null || v.trim().isEmpty)
                                            ? 'Required'
                                            : null,
                                  ),
                                  containerKey: _paidAmountKey,
                                ),
                        ),
                        const SizedBox(height: 12),
                        _responsiveTwoCol(
                          _labeledField(
                            'Next Payment Date',
                            TextFormField(
                              controller: _nextPaymentDateCtrl,
                              readOnly: true,
                              onTap: () => _selectDate(_nextPaymentDateCtrl),
                              decoration: _dec(
                                'YYYY-MM-DD',
                                suffix: const Icon(
                                  Icons.calendar_today_outlined,
                                  color: AdminPatientsPalette.forestGreen,
                                  size: 17,
                                ),
                              ),
                            ),
                          ),
                          _labeledField(
                            'Payment Mode',
                            ThemedPatientDropdown<String>(
                              value: [
                                'Cash',
                                'Card',
                                'UPI',
                                'Bank Transfer',
                                'Cheque',
                              ].contains(_paymentMode)
                                  ? _paymentMode
                                  : 'Cash',
                              hint: 'Select mode',
                              options: const [
                                PatientSelectOption(
                                    value: 'Cash', label: 'Cash'),
                                PatientSelectOption(
                                    value: 'Card', label: 'Card'),
                                PatientSelectOption(value: 'UPI', label: 'UPI'),
                                PatientSelectOption(
                                  value: 'Bank Transfer',
                                  label: 'Bank Transfer',
                                ),
                                PatientSelectOption(
                                    value: 'Cheque', label: 'Cheque'),
                              ],
                              onChanged: (v) {
                                if (v != null) {
                                  setState(() => _paymentMode = v);
                                }
                              },
                            ),
                          ),
                        ),
                      ],
                    ),

                    _buildAccordionSection(
                      sectionKey: 'emergency',
                      title: 'Emergency Contact',
                      icon: Icons.contact_phone_outlined,
                      children: [
                        _responsiveTwoCol(
                          _labeledField(
                            'Contact Name',
                            TextFormField(
                              controller: _emergencyContactCtrl,
                              decoration: _dec('Full name'),
                            ),
                          ),
                          _labeledField(
                            'Contact Phone',
                            TextFormField(
                              controller: _emergencyPhoneCtrl,
                              decoration: _dec('Phone number'),
                              keyboardType: TextInputType.phone,
                            ),
                          ),
                        ),
                      ],
                    ),

                    _buildAccordionSection(
                      sectionKey: 'health',
                      title: 'Health & Goals',
                      icon: Icons.favorite_border_rounded,
                      children: [
                        _labeledField(
                          'Medical Conditions',
                          TextFormField(
                            controller: _medicalConditionsCtrl,
                            maxLines: 2,
                            decoration: _dec('Existing medical conditions'),
                          ),
                        ),
                        const SizedBox(height: 12),
                        _labeledField(
                          'Primary Goal',
                          Row(
                            children: [
                              Expanded(
                                child: ThemedPatientDropdown<String>(
                                  fieldKey: const Key('field_primary_goal'),
                                  value: goalOptions.any((g) => g.value == _goals)
                                      ? _goals
                                      : null,
                                  hint: 'Select goal',
                                  options: goalOptions,
                                  onChanged: (v) => setState(() => _goals = v),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                decoration: BoxDecoration(
                                  color: AdminPatientsPalette.sageSoft,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: AdminPatientsPalette.sageBorder,
                                  ),
                                ),
                                child: IconButton(
                                  key: const Key('add_goal_button'),
                                  icon: const Icon(
                                    Icons.add,
                                    color: AdminPatientsPalette.forestGreen,
                                  ),
                                  tooltip: 'Add New Goal',
                                  onPressed: _addNewGoal,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),

                    _buildAccordionSection(
                      sectionKey: 'assignment',
                      title: 'Assignment & Notes',
                      icon: Icons.assignment_outlined,
                      children: [
                        _labeledField(
                          'Assign Trainer 1',
                          ThemedPatientDropdown<String>(
                            fieldKey: const Key('field_trainer_1'),
                            value: trainerIds.contains(_assignTrainer)
                                ? _assignTrainer
                                : null,
                            hint: 'Select primary trainer',
                            options: trainerOptions,
                            onChanged: (v) => setState(() => _assignTrainer = v),
                          ),
                        ),
                        const SizedBox(height: 12),
                        _labeledField(
                          'Assign Trainer 2',
                          ThemedPatientDropdown<String>(
                            fieldKey: const Key('field_trainer_2'),
                            value: trainerIds.contains(_assignTrainer2)
                                ? _assignTrainer2
                                : null,
                            hint: 'Select secondary trainer',
                            options: trainerOptions,
                            onChanged: (v) =>
                                setState(() => _assignTrainer2 = v),
                          ),
                        ),
                        const SizedBox(height: 12),
                        _labeledField(
                          'Admin Notes',
                          TextFormField(
                            controller: _notesCtrl,
                            maxLines: 3,
                            decoration: _dec('Additional notes'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            // ── Sticky Footer Buttons ───────────────────────────────────
            Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(
                  top: BorderSide(color: AdminPatientsPalette.sageBorder),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AdminPatientsPalette.darkText,
                        backgroundColor: Colors.white,
                        side: const BorderSide(
                          color: AdminPatientsPalette.sageBorder,
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'Cancel',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      key: const Key('save_patient_button'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AdminPatientsPalette.forestGreen,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: _isLoading ? null : _submit,
                      child: _isLoading
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2,
                              ),
                            )
                          : const Text(
                              'Save Patient',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
