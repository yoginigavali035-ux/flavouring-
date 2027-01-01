import 'package:nutraite/core/brand/brand.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../../../core/constants/api_constants.dart';
import '../../../../core/services/api_service.dart';
import '../models/feedback_model.dart';

typedef FeedbackSubmitter = Future<FeedbackModel?> Function(
  Map<String, dynamic> payload,
);
typedef FeedbackTrainersFetcher = Future<List<TrainerDropdownModel>> Function();

class SubmitFeedbackTab extends StatefulWidget {
  final List<String> categories;
  final FeedbackSubmitter? onSubmitFeedback;
  final FeedbackTrainersFetcher? onFetchTrainers;
  final Future<void> Function(FeedbackModel? created)? onSubmissionSuccess;

  const SubmitFeedbackTab({
    super.key,
    this.categories = defaultCategories,
    this.onSubmitFeedback,
    this.onFetchTrainers,
    this.onSubmissionSuccess,
  });

  static const List<String> defaultCategories = [
    'Service',
    'General',
    'Trainer',
    'Facility',
    'Meal Plan',
  ];

  @override
  State<SubmitFeedbackTab> createState() => _SubmitFeedbackTabState();
}

class _SubmitFeedbackTabState extends State<SubmitFeedbackTab>
    with AutomaticKeepAliveClientMixin {
  static const Color _forestGreen = Color(BrandHex.primary);
  static const Color _deepTeal = Color(0xFF0A6C56);
  static const Color _mintFill = Color(BrandHex.tintFresh);
  static const Color _cardBg = Colors.white;
  static const Color _borderColor = Color(BrandHex.tint7);
  static const Color _errorRed = Color(0xFFB42318);
  static const Color _headingInk = Color(BrandHex.ink);
  static const Color _mutedInk = Color(0xFF5D6C63);

  String _type = 'Feedback';
  late String _category;
  String _selectedTrainerId = '';

  final TextEditingController _subjectCtrl = TextEditingController();
  final TextEditingController _messageCtrl = TextEditingController();

  List<TrainerDropdownModel> _trainers = const [];
  bool _isLoadingTrainers = false;
  bool _isSubmitting = false;

  String? _subjectError;
  String? _messageError;
  String? _submitError;
  String? _confirmationBanner;

  @override
  bool get wantKeepAlive => true;

  List<String> get _availableCategories =>
      widget.categories.isNotEmpty
          ? widget.categories
          : SubmitFeedbackTab.defaultCategories;

  bool get _isComplaint => _type == 'Complaint';

  @override
  void initState() {
    super.initState();
    _category = _availableCategories.contains('Service')
        ? 'Service'
        : _availableCategories.first;
    _fetchTrainers();
  }

  @override
  void didUpdateWidget(covariant SubmitFeedbackTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_availableCategories.contains(_category)) {
      _category = _availableCategories.contains('Service')
          ? 'Service'
          : _availableCategories.first;
    }
  }

  @override
  void dispose() {
    _subjectCtrl.dispose();
    _messageCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchTrainers() async {
    setState(() => _isLoadingTrainers = true);
    try {
      final trainers = await (widget.onFetchTrainers?.call() ??
          _fetchTrainersFromApi());
      if (!mounted) return;
      setState(() {
        _trainers = trainers.where((t) => t.id.isNotEmpty && t.name.isNotEmpty).toList();
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _trainers = const []);
    } finally {
      if (mounted) {
        setState(() => _isLoadingTrainers = false);
      }
    }
  }

  Future<List<TrainerDropdownModel>> _fetchTrainersFromApi() async {
    final res = await ApiService.get(ApiConstants.nutraTrainers);
    final payload = res.data;
    if (payload is Map && payload['success'] == true && payload['data'] is List) {
      return (payload['data'] as List)
          .whereType<Map>()
          .map((e) => TrainerDropdownModel.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }
    return const [];
  }

  Future<FeedbackModel?> _submitToApi(Map<String, dynamic> payload) async {
    final res = await ApiService.post(
      ApiConstants.nutraMemberFeedbackSubmit,
      data: payload,
    );
    final body = res.data;
    if (body is Map && body['success'] == false) {
      final errors = body['errors'];
      final msg = errors is List && errors.isNotEmpty
          ? errors.join(', ')
          : (body['message']?.toString() ?? 'Failed to submit. Please try again.');
      throw Exception(msg);
    }
    if (body is Map && body['data'] is Map) {
      return FeedbackModel.fromJson(Map<String, dynamic>.from(body['data'] as Map));
    }
    return null;
  }

  String _extractErrorMessage(Object error) {
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map) {
        final errors = data['errors'];
        if (errors is List && errors.isNotEmpty) {
          return errors.map((e) => e.toString()).join(', ');
        }
        if (data['message'] != null &&
            data['message'].toString().trim().isNotEmpty) {
          return data['message'].toString().trim();
        }
      }
      if (error.type == DioExceptionType.connectionError ||
          error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.receiveTimeout ||
          error.type == DioExceptionType.sendTimeout) {
        return 'Network error. Please check your connection and try again.';
      }
    }
    final cleaned = error.toString().replaceFirst('Exception: ', '').trim();
    return cleaned.isNotEmpty
        ? cleaned
        : 'Failed to submit. Please try again.';
  }

  Future<void> _handleSubmit() async {
    if (_isSubmitting) return;

    final subject = _subjectCtrl.text.trim();
    final message = _messageCtrl.text.trim();

    String? subjectErr;
    String? messageErr;
    if (subject.isEmpty) {
      subjectErr = 'Please enter a subject.';
    }
    if (message.isEmpty) {
      messageErr = 'Please enter a message.';
    }

    if (subjectErr != null || messageErr != null) {
      setState(() {
        _subjectError = subjectErr;
        _messageError = messageErr;
        _submitError = null;
        _confirmationBanner = null;
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _subjectError = null;
      _messageError = null;
      _submitError = null;
      _confirmationBanner = null;
    });

    final payload = <String, dynamic>{
      'type': _type,
      'category': _category,
      'trainerId': _category == 'Trainer' ? _selectedTrainerId : '',
      'subject': subject,
      'description': message,
    };

    try {
      final created = await (widget.onSubmitFeedback?.call(payload) ??
          _submitToApi(payload));

      if (!mounted) return;
      final submittedType = _type;
      _subjectCtrl.clear();
      _messageCtrl.clear();
      setState(() {
        _selectedTrainerId = '';
        _isSubmitting = false;
        _confirmationBanner = '$submittedType submitted successfully.';
      });

      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('$submittedType submitted successfully.'),
            backgroundColor: _forestGreen,
            behavior: SnackBarBehavior.floating,
          ),
        );

      await widget.onSubmissionSuccess?.call(created);
    } catch (e) {
      if (!mounted) return;
      final msg = _extractErrorMessage(e);
      setState(() {
        _isSubmitting = false;
        _submitError = msg;
      });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(msg),
            backgroundColor: _errorRed,
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(16, 16, 16, 28 + (bottomInset > 0 ? 12 : 0)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_confirmationBanner != null) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: _mintFill,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFA7D9BC)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.check_circle_outline_rounded,
                    color: _forestGreen,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _confirmationBanner!,
                      style: const TextStyle(
                        color: _forestGreen,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: _cardBg,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: _borderColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Submission type',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: _headingInk,
                  ),
                ),
                const SizedBox(height: 10),
                _buildTypeSelector(),
                const SizedBox(height: 16),

                const Text(
                  'Category',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: _headingInk,
                  ),
                ),
                const SizedBox(height: 8),
                _buildCategoryField(),

                if (_category == 'Trainer') ...[
                  const SizedBox(height: 14),
                  const Text(
                    'Select trainer (optional)',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: _headingInk,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _buildTrainerField(),
                ],

                const SizedBox(height: 16),
                const Text(
                  'Subject',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: _headingInk,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _subjectCtrl,
                  textInputAction: TextInputAction.next,
                  onChanged: (_) {
                    if (_subjectError != null || _submitError != null) {
                      setState(() {
                        _subjectError = null;
                        _submitError = null;
                      });
                    }
                  },
                  style: const TextStyle(
                    fontSize: 15,
                    color: _headingInk,
                    fontWeight: FontWeight.w500,
                  ),
                  decoration: _fieldDecoration(
                    hintText: _isComplaint
                        ? 'e.g. Missed appointment'
                        : 'e.g. Meal plan suggestions',
                    errorText: _subjectError,
                  ),
                ),

                const SizedBox(height: 16),
                const Text(
                  'Message',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: _headingInk,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _messageCtrl,
                  minLines: 4,
                  maxLines: 6,
                  textInputAction: TextInputAction.newline,
                  onChanged: (_) {
                    if (_messageError != null || _submitError != null) {
                      setState(() {
                        _messageError = null;
                        _submitError = null;
                      });
                    }
                  },
                  style: const TextStyle(
                    fontSize: 15,
                    color: _headingInk,
                    fontWeight: FontWeight.w500,
                  ),
                  decoration: _fieldDecoration(
                    hintText: _isComplaint
                        ? 'Tell us what happened.'
                        : 'What worked well or could improve?',
                    errorText: _messageError,
                  ),
                ),

                if (_submitError != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _submitError!,
                    style: const TextStyle(
                      color: _errorRed,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],

                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _isSubmitting ? null : _handleSubmit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _deepTeal,
                      disabledBackgroundColor: _deepTeal.withValues(alpha: 0.6),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: _isSubmitting
                        ? const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              ),
                              SizedBox(width: 10),
                              Text(
                                'Submitting...',
                                style: TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          )
                        : Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.send_outlined, size: 18),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  _isComplaint
                                      ? 'Submit complaint'
                                      : 'Submit feedback',
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const Icon(
                Icons.shield_outlined,
                size: 16,
                color: _mutedInk,
              ),
              const SizedBox(width: 6),
              const Flexible(
                child: Text(
                  'Shared only with clinic administrators.',
                  softWrap: true,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: _mutedInk,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTypeSelector() {
    return Container(
      decoration: BoxDecoration(
        color: _cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _borderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: ['Feedback', 'Complaint'].map((option) {
          final isSelected = _type == option;
          return Expanded(
            child: Semantics(
              button: true,
              selected: isSelected,
              label: option,
              child: Material(
                color: isSelected ? _mintFill : _cardBg,
                child: InkWell(
                  onTap: () {
                    if (_type != option) {
                      setState(() {
                        _type = option;
                        _confirmationBanner = null;
                      });
                    }
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 11,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (isSelected) ...[
                          const Icon(
                            Icons.check_rounded,
                            size: 17,
                            color: _forestGreen,
                          ),
                          const SizedBox(width: 5),
                        ],
                        Flexible(
                          child: Text(
                            option,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight:
                                  isSelected ? FontWeight.w700 : FontWeight.w500,
                              color: isSelected ? _forestGreen : _mutedInk,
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
        }).toList(),
      ),
    );
  }

  Widget _buildCategoryField() {
    return DropdownButtonFormField<String>(
      initialValue: _category,
      isExpanded: true,
      icon: const Icon(
        Icons.keyboard_arrow_down_rounded,
        color: _mutedInk,
      ),
      dropdownColor: _cardBg,
      style: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: _headingInk,
      ),
      decoration: _fieldDecoration(hintText: 'Service').copyWith(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
      ),
      items: _availableCategories
          .map(
            (cat) => DropdownMenuItem<String>(
              value: cat,
              child: Text(cat),
            ),
          )
          .toList(),
      onChanged: (val) {
        if (val != null) {
          setState(() {
            _category = val;
            if (val != 'Trainer') {
              _selectedTrainerId = '';
            }
          });
        }
      },
    );
  }

  Widget _buildTrainerField() {
    if (_isLoadingTrainers) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        decoration: BoxDecoration(
          color: _cardBg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _borderColor),
        ),
        child: const Row(
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: _forestGreen,
              ),
            ),
            SizedBox(width: 10),
            Text(
              'Loading trainers...',
              style: TextStyle(fontSize: 14, color: _mutedInk),
            ),
          ],
        ),
      );
    }

    if (_trainers.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xFFF7F7F2),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _borderColor),
        ),
        child: const Text(
          'No trainer directory loaded. You can still submit without choosing one.',
          style: TextStyle(fontSize: 13, color: _mutedInk),
        ),
      );
    }

    return DropdownButtonFormField<String>(
      initialValue: _selectedTrainerId.isEmpty ? null : _selectedTrainerId,
      isExpanded: true,
      icon: const Icon(
        Icons.keyboard_arrow_down_rounded,
        color: _mutedInk,
      ),
      dropdownColor: _cardBg,
      hint: const Text(
        'Choose trainer...',
        style: TextStyle(fontSize: 14.5, color: _mutedInk),
      ),
      style: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w500,
        color: _headingInk,
      ),
      decoration: _fieldDecoration(hintText: 'Choose trainer...').copyWith(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
      ),
      items: _trainers
          .map(
            (t) => DropdownMenuItem<String>(
              value: t.id,
              child: Text(t.name),
            ),
          )
          .toList(),
      onChanged: (val) => setState(() => _selectedTrainerId = val ?? ''),
    );
  }

  InputDecoration _fieldDecoration({
    required String hintText,
    String? errorText,
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: const TextStyle(
        color: Color(0xFF7D8A82),
        fontSize: 14.5,
        fontWeight: FontWeight.w400,
      ),
      errorText: errorText,
      errorMaxLines: 2,
      filled: true,
      fillColor: _cardBg,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _borderColor),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _forestGreen, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _errorRed),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _errorRed, width: 1.5),
      ),
    );
  }
}
