import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/constants/api_constants.dart';
import '../../../core/services/api_service.dart';
import '../member_bottom_nav.dart';
import 'nutrition_theme.dart';

/// Screen for logging an assigned meal slot or an alternative food.
class LogMealScreen extends StatefulWidget {
  final AssignedMealSlot slot;
  final DateTime initialDate;
  final MealLogSaver? onSaveMeal;
  final MealImagePicker? onPickImage;

  const LogMealScreen({
    super.key,
    required this.slot,
    required this.initialDate,
    this.onSaveMeal,
    this.onPickImage,
  });

  @override
  State<LogMealScreen> createState() => _LogMealScreenState();
}

class _LogMealScreenState extends State<LogMealScreen> {
  late DateTime _selectedDate;
  int? _selectedOptionIndex;
  final TextEditingController _otherNameCtrl = TextEditingController();
  final TextEditingController _otherCalCtrl = TextEditingController();

  XFile? _pickedPhoto;
  Uint8List? _photoBytes;
  bool _isSaving = false;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    _selectedDate = widget.initialDate;
  }

  @override
  void dispose() {
    _otherNameCtrl.dispose();
    _otherCalCtrl.dispose();
    super.dispose();
  }

  int get _otherOptionIndex => widget.slot.items.length;
  bool get _isOtherSelected => _selectedOptionIndex == _otherOptionIndex;

  Future<void> _changeDate() async {
    final picked = await NutritionTheme.pickClinicDate(
      context,
      initialDate: _selectedDate,
    );
    if (picked != null && mounted) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _showPhotoPickerSheet() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => Container(
        decoration: const BoxDecoration(
          color: NutritionTheme.warmIvory,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: NutritionTheme.sageBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  const Icon(
                    Icons.add_a_photo_rounded,
                    color: NutritionTheme.forestGreen,
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Add meal photo',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: NutritionTheme.darkGreenText,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(sheetCtx),
                    icon: const Icon(
                      Icons.close_rounded,
                      color: NutritionTheme.mutedText,
                    ),
                    tooltip: 'Close',
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _sheetOptionTile(
                icon: Icons.camera_alt_rounded,
                title: 'Take Photo',
                subtitle: 'Open camera to capture your meal',
                onTap: () => Navigator.pop(sheetCtx, ImageSource.camera),
              ),
              const SizedBox(height: 10),
              _sheetOptionTile(
                icon: Icons.photo_library_rounded,
                title: 'Upload Photo',
                subtitle: 'Choose an image from your gallery',
                onTap: () => Navigator.pop(sheetCtx, ImageSource.gallery),
              ),
            ],
          ),
        ),
      ),
    );

    if (source == null || !mounted) return;

    try {
      final XFile? file = widget.onPickImage != null
          ? await widget.onPickImage!(source)
          : await ImagePicker().pickImage(
              source: source,
              imageQuality: 80,
              maxWidth: 1200,
            );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() {
        _pickedPhoto = file;
        _photoBytes = bytes;
        _errorMsg = null;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _errorMsg = 'Could not load selected photo.');
      }
    }
  }

  Widget _sheetOptionTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Material(
      color: NutritionTheme.warmWhite,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: NutritionTheme.sageBorder),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: NutritionTheme.paleSage,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: NutritionTheme.forestGreen, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: NutritionTheme.darkGreenText,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: NutritionTheme.mutedText,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: NutritionTheme.forestGreen,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<Map<String, dynamic>?> _defaultSaveMeal(
    Map<String, dynamic> payload, {
    XFile? photo,
  }) async {
    if (photo != null) {
      final bytes = _photoBytes ?? await photo.readAsBytes();
      final filename = photo.name.isNotEmpty ? photo.name : 'meal_photo.jpg';
      final formMap = <String, dynamic>{};
      payload.forEach((k, v) {
        if (v != null) formMap[k] = v.toString();
      });
      formMap['photo'] = MultipartFile.fromBytes(bytes, filename: filename);
      final res = await ApiService.postFormData(
        ApiConstants.nutraMemberMealLog,
        formData: FormData.fromMap(formMap),
      );
      if (res.data is Map && res.data['success'] == false) return null;
      final data = res.data is Map ? res.data['data'] : null;
      if (data is Map) return Map<String, dynamic>.from(data);
      return payload;
    }

    final res = await ApiService.post(
      ApiConstants.nutraMemberMealLog,
      data: payload,
    );
    if (res.data is Map && res.data['success'] == false) return null;
    final data = res.data is Map ? res.data['data'] : null;
    if (data is Map) return Map<String, dynamic>.from(data);
    return payload;
  }

  Future<void> _handleSave() async {
    if (_isSaving) return;

    final idx = _selectedOptionIndex;
    if (idx == null) {
      setState(() => _errorMsg = 'Please choose an option before saving.');
      return;
    }

    final bool isOther = _isOtherSelected;
    if (isOther && _otherNameCtrl.text.trim().isEmpty) {
      setState(() => _errorMsg = 'Please enter the food you ate.');
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMsg = null;
    });

    final String dateKey = NutritionTheme.toDateKey(_selectedDate);
    final String normalizedType =
        NutritionTheme.normalizeMealType(widget.slot.mealType);

    late final Map<String, dynamic> payload;
    if (isOther) {
      final altName = _otherNameCtrl.text.trim();
      final altCalories = NutritionTheme.toInt(_otherCalCtrl.text);
      payload = <String, dynamic>{
        'mealType': normalizedType,
        'name': altName,
        'calories': altCalories,
        'protein': 0,
        'carbs': 0,
        'fat': 0,
        'date': dateKey,
        if (widget.slot.planId.isNotEmpty) 'planId': widget.slot.planId,
        if (widget.slot.planName.isNotEmpty) 'planName': widget.slot.planName,
        'checkStatus': 'other',
        'alternativeFoodName': altName,
      };
    } else {
      final chosen = widget.slot.items[idx];
      payload = <String, dynamic>{
        'mealType': normalizedType,
        'name': chosen.name,
        'calories': chosen.calories,
        'protein': chosen.protein,
        'carbs': chosen.carbs,
        'fat': chosen.fat,
        'date': dateKey,
        if (widget.slot.planId.isNotEmpty) 'planId': widget.slot.planId,
        if (widget.slot.planName.isNotEmpty) 'planName': widget.slot.planName,
        'checkStatus': 'assigned',
      };
    }

    try {
      final saved = widget.onSaveMeal != null
          ? await widget.onSaveMeal!(payload, photo: _pickedPhoto)
          : await _defaultSaveMeal(payload, photo: _pickedPhoto);

      if (!mounted) return;
      if (saved != null) {
        final mergedResult = <String, dynamic>{
          ...payload,
          ...saved,
          'date': saved['date'] ?? dateKey,
          'mealType': saved['mealType'] ?? normalizedType,
          'name': saved['name'] ?? payload['name'],
          'calories': saved['calories'] ?? payload['calories'],
          'protein': saved['protein'] ?? payload['protein'],
          'carbs': saved['carbs'] ?? payload['carbs'],
          'fat': saved['fat'] ?? payload['fat'],
          'checkStatus': saved['checkStatus'] ?? payload['checkStatus'],
        };
        Navigator.of(context).pop(mergedResult);
      } else {
        setState(() {
          _isSaving = false;
          _errorMsg = 'Failed to save meal. Please tap Save meal to retry.';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorMsg = 'Could not save meal. Please check your connection and retry.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final slotLabel =
        NutritionTheme.formatMealTypeLabel(widget.slot.mealType);

    return Scaffold(
      backgroundColor: NutritionTheme.warmIvory,
      bottomNavigationBar: const MemberBottomNav(activeIndex: 3),
      appBar: AppBar(
        backgroundColor: NutritionTheme.forestGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(),
          tooltip: 'Back',
        ),
        title: const Text(
          'Log a meal',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 20,
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 48),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Top context card: Meal slot + Date pill
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: NutritionTheme.paleSage,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: NutritionTheme.sageBorder),
              ),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                runSpacing: 8,
                children: [
                  Text(
                    slotLabel,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: NutritionTheme.darkGreenText,
                    ),
                  ),
                  Material(
                    color: NutritionTheme.warmWhite,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      onTap: _isSaving ? null : _changeDate,
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: NutritionTheme.sageBorder),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.calendar_today_outlined,
                              size: 16,
                              color: NutritionTheme.forestGreen,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              NutritionTheme.formatShortDate(_selectedDate),
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: NutritionTheme.darkGreenText,
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 18,
                              color: NutritionTheme.darkGreenText,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // Heading: What did you eat?
            const Text(
              'What did you eat?',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: NutritionTheme.darkGreenText,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Choose one option.',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: NutritionTheme.mutedText,
              ),
            ),
            const SizedBox(height: 14),

            // Option cards for each assigned food item
            ...widget.slot.items.asMap().entries.map((entry) {
              final i = entry.key;
              final item = entry.value;
              final selected = _selectedOptionIndex == i;
              return _optionCard(
                selected: selected,
                onTap: _isSaving
                    ? null
                    : () => setState(() {
                          _selectedOptionIndex = i;
                          _errorMsg = null;
                        }),
                leading: FoodThumbnail(
                  imageUrl: item.imageUrl,
                  size: 54,
                  radius: 10,
                ),
                title: item.name,
                subtitle: item.quantity.isNotEmpty
                    ? '${item.calories} kcal · ${item.quantity}'
                    : '${item.calories} kcal',
              );
            }),

            // Alternative food option
            _optionCard(
              selected: _isOtherSelected,
              onTap: _isSaving
                  ? null
                  : () => setState(() {
                        _selectedOptionIndex = _otherOptionIndex;
                        _errorMsg = null;
                      }),
              leading: Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: NutritionTheme.paleSage,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.edit_note_rounded,
                  color: NutritionTheme.forestGreen,
                  size: 28,
                ),
              ),
              title: 'Something else',
              subtitle: 'Log another food instead',
              extraContent: _isOtherSelected
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: 12),
                        TextField(
                          controller: _otherNameCtrl,
                          enabled: !_isSaving,
                          style: const TextStyle(
                            color: NutritionTheme.darkGreenText,
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                          decoration: _fieldDecoration('Enter food name'),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _otherCalCtrl,
                          enabled: !_isSaving,
                          keyboardType: TextInputType.number,
                          style: const TextStyle(
                            color: NutritionTheme.darkGreenText,
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                          decoration:
                              _fieldDecoration('Estimated calories (kcal, optional)'),
                        ),
                      ],
                    )
                  : null,
            ),

            const SizedBox(height: 6),

            // Add photo (optional)
            Material(
              color: NutritionTheme.warmWhite,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                onTap: _isSaving ? null : _showPhotoPickerSheet,
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 54),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: NutritionTheme.sageBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.camera_alt_outlined,
                            color: NutritionTheme.forestGreen,
                            size: 22,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text.rich(
                              TextSpan(
                                children: [
                                  const TextSpan(
                                    text: 'Add photo ',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: NutritionTheme.darkGreenText,
                                    ),
                                  ),
                                  const TextSpan(
                                    text: '(optional)',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w500,
                                      color: NutritionTheme.mutedText,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (_pickedPhoto != null)
                            IconButton(
                              onPressed: _isSaving
                                  ? null
                                  : () => setState(() {
                                        _pickedPhoto = null;
                                        _photoBytes = null;
                                      }),
                              icon: const Icon(
                                Icons.close_rounded,
                                size: 20,
                                color: NutritionTheme.mutedText,
                              ),
                              tooltip: 'Remove photo',
                            ),
                        ],
                      ),
                      if (_photoBytes != null) ...[
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Image.memory(
                                _photoBytes!,
                                width: 64,
                                height: 64,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => Container(
                                  width: 64,
                                  height: 64,
                                  color: NutritionTheme.paleSage,
                                  child: const Icon(
                                    Icons.image_outlined,
                                    color: NutritionTheme.forestGreen,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                _pickedPhoto?.name.isNotEmpty == true
                                    ? _pickedPhoto!.name
                                    : 'Photo attached',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: NutritionTheme.mutedText,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),

            if (_errorMsg != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: NutritionTheme.errorBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: NutritionTheme.errorBorder),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      color: NutritionTheme.errorText,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _errorMsg!,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: NutritionTheme.errorText,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 18),

            // Save meal button
            SizedBox(
              height: 52,
              child: ElevatedButton.icon(
                onPressed: _isSaving ? null : _handleSave,
                icon: _isSaving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.check_rounded, size: 20),
                label: Text(
                  _isSaving ? 'Saving...' : 'Save meal',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: NutritionTheme.forestGreen,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor:
                      NutritionTheme.forestGreen.withValues(alpha: 0.65),
                  disabledForegroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _optionCard({
    required bool selected,
    required VoidCallback? onTap,
    required Widget leading,
    required String title,
    required String subtitle,
    Widget? extraContent,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: selected
            ? NutritionTheme.selectedCardBg
            : NutritionTheme.warmWhite,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: selected
                    ? NutritionTheme.forestGreen
                    : NutritionTheme.sageBorder,
                width: selected ? 1.6 : 1.1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: selected
                            ? NutritionTheme.forestGreen
                            : Colors.white,
                        border: Border.all(
                          color: selected
                              ? NutritionTheme.forestGreen
                              : const Color(0xFF8BA393),
                          width: 1.8,
                        ),
                      ),
                      child: selected
                          ? const Icon(
                              Icons.check_rounded,
                              size: 16,
                              color: Colors.white,
                            )
                          : null,
                    ),
                    const SizedBox(width: 12),
                    leading,
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: NutritionTheme.darkGreenText,
                              height: 1.25,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                              color: NutritionTheme.mutedText,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                ?extraContent,
              ],
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration _fieldDecoration(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(
          color: NutritionTheme.mutedText,
          fontSize: 13.5,
        ),
        filled: true,
        fillColor: Colors.white,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: NutritionTheme.sageBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: NutritionTheme.sageBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(
            color: NutritionTheme.forestGreen,
            width: 1.8,
          ),
        ),
      );
}
