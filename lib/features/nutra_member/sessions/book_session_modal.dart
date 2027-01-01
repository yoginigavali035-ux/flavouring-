import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/services/api_service.dart';
import 'sessions_theme.dart';

class BookSessionModal extends StatefulWidget {
  final VoidCallback onSuccess;
  final ValueChanged<String>? onBookingStatus;
  final MemberTrainerFetcher? onFetchTrainer;
  final SessionBookingSubmitter? onSubmitBooking;
  final DateTime? currentDateOverride;

  const BookSessionModal({
    super.key,
    required this.onSuccess,
    this.onBookingStatus,
    this.onFetchTrainer,
    this.onSubmitBooking,
    this.currentDateOverride,
  });

  @override
  State<BookSessionModal> createState() => _BookSessionModalState();
}

class _BookSessionModalState extends State<BookSessionModal> {
  DateTime? _selectedDate;
  TimeOfDay? _selectedTime;
  bool _isBooking = false;
  bool _isFetchingTrainer = true;
  String _trainerId = '';
  String _trainerName = '';
  String _errorMsg = '';
  String _successMsg = '';
  final TextEditingController _noteCtrl = TextEditingController(
    text: 'Nutrition Coaching Session',
  );

  @override
  void initState() {
    super.initState();
    _fetchTrainer();
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  DateTime get _today => widget.currentDateOverride ?? DateTime.now();

  bool get _isFormValid =>
      !_isFetchingTrainer &&
      _noteCtrl.text.trim().isNotEmpty &&
      _selectedDate != null &&
      _selectedTime != null &&
      _trainerId.isNotEmpty;

  Future<void> _fetchTrainer() async {
    if (mounted) {
      setState(() {
        _isFetchingTrainer = true;
        _errorMsg = '';
      });
    }
    try {
      dynamic trainerData;
      if (widget.onFetchTrainer != null) {
        final raw = await widget.onFetchTrainer!();
        trainerData = raw?['data'] ?? raw;
      } else {
        final res = await ApiService.get(ApiConstants.nutraMemberTrainer);
        if (res.data is Map && res.data['success'] == true) {
          trainerData = res.data['data'];
        }
      }

      if (trainerData is List && trainerData.isNotEmpty) {
        trainerData = trainerData.first;
      }
      if (trainerData is Map) {
        _trainerId =
            (trainerData['_id'] ??
                    trainerData['id'] ??
                    trainerData['trainerId'] ??
                    trainerData['trainer_id'] ??
                    '')
                .toString()
                .trim();
        _trainerName =
            (trainerData['name'] ??
                    trainerData['fullName'] ??
                    trainerData['full_name'] ??
                    trainerData['trainerName'] ??
                    trainerData['firstName'] ??
                    '')
                .toString()
                .trim();
      }
    } catch (_) {
      _errorMsg = 'Could not load your assigned coach. Please try again.';
    } finally {
      if (mounted) setState(() => _isFetchingTrainer = false);
    }
  }

  Future<void> _pickDate() async {
    final now = _today;
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? now.add(const Duration(days: 1)),
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 90)),
      builder: SessionsTheme.pickerBuilder,
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedDate = picked;
        _errorMsg = '';
      });
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _selectedTime ?? const TimeOfDay(hour: 10, minute: 0),
      builder: SessionsTheme.pickerBuilder,
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedTime = picked;
        _errorMsg = '';
      });
    }
  }

  Future<void> _confirmBooking() async {
    if (_isBooking || !_isFormValid) return;

    setState(() {
      _isBooking = true;
      _errorMsg = '';
      _successMsg = '';
    });

    try {
      final dateStr = DateFormat('yyyy-MM-dd').format(_selectedDate!);
      final hour = _selectedTime!.hour.toString().padLeft(2, '0');
      final minute = _selectedTime!.minute.toString().padLeft(2, '0');
      final startDt = DateTime(
        _selectedDate!.year,
        _selectedDate!.month,
        _selectedDate!.day,
        _selectedTime!.hour,
        _selectedTime!.minute,
      );
      final endDt = startDt.add(const Duration(minutes: 30));
      final endHour = endDt.hour.toString().padLeft(2, '0');
      final endMinute = endDt.minute.toString().padLeft(2, '0');

      final payload = <String, dynamic>{
        'trainerId': _trainerId,
        'startTime': '${dateStr}T$hour:$minute:00',
        'endTime': '${dateStr}T$endHour:$endMinute:00',
        'title': _noteCtrl.text.trim(),
        'type': 'Consultation',
      };

      Map<String, dynamic>? body;
      if (widget.onSubmitBooking != null) {
        body = await widget.onSubmitBooking!(payload);
      } else {
        final res = await ApiService.post(
          ApiConstants.nutraSessionBook,
          data: payload,
        );
        if (res.data is Map) {
          body = Map<String, dynamic>.from(res.data as Map);
        }
      }

      if (!mounted) return;
      if (body == null || body['success'] == false) {
        final msg = (body?['message'] ?? body?['error'] ?? body?['msg'] ?? '')
            .toString()
            .trim();
        setState(() {
          _errorMsg = msg.isNotEmpty
              ? msg
              : 'Booking failed. Please try again.';
        });
        return;
      }

      final inner = body['data'] is Map
          ? Map<String, dynamic>.from(body['data'] as Map)
          : <String, dynamic>{};
      final rawStatus = (inner['status'] ?? body['status'] ?? 'REQUESTED')
          .toString();
      final statusLabel = SessionsTheme.formatBookingStatus(rawStatus);

      widget.onBookingStatus?.call(statusLabel);
      widget.onSuccess();
      if (mounted) {
        Navigator.of(context).pop(statusLabel);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMsg = SessionsTheme.extractErrorMessage(
            e,
            fallback: 'Error booking session. Please try again.',
          );
        });
      }
    } finally {
      if (mounted) setState(() => _isBooking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isFetchingTrainer) {
      return Container(
        decoration: const BoxDecoration(
          color: SessionsTheme.warmWhite,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.symmetric(vertical: 56),
        child: const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: SessionsTheme.forestGreen),
            SizedBox(height: 14),
            Text(
              'Loading coach details...',
              style: TextStyle(color: SessionsTheme.mutedText, fontSize: 14),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.88,
        ),
        decoration: const BoxDecoration(
          color: SessionsTheme.warmWhite,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: SessionsTheme.sageBorder,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),

                // Header
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: SessionsTheme.forestGreen,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.videocam_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Book session',
                            style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                              color: SessionsTheme.darkGreenText,
                            ),
                          ),
                          Text(
                            _trainerName.isNotEmpty
                                ? '1-to-1 video coaching · $_trainerName'
                                : '1-to-1 video coaching',
                            style: const TextStyle(
                              fontSize: 13,
                              color: SessionsTheme.mutedText,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      icon: const Icon(
                        Icons.close_rounded,
                        color: SessionsTheme.darkGreenText,
                      ),
                      onPressed: _isBooking
                          ? null
                          : () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                if (_trainerId.isEmpty && _errorMsg.isEmpty)
                  Container(
                    margin: const EdgeInsets.only(bottom: 14),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: SessionsTheme.errorBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: SessionsTheme.errorBorder),
                    ),
                    child: const Text(
                      'No coach is assigned to your account yet. Please contact the clinic.',
                      style: TextStyle(
                        color: SessionsTheme.errorText,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),

                if (_errorMsg.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(bottom: 14),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: SessionsTheme.errorBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: SessionsTheme.errorBorder),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.error_outline_rounded,
                          color: SessionsTheme.errorText,
                          size: 18,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _errorMsg,
                            style: const TextStyle(
                              color: SessionsTheme.errorText,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                if (_successMsg.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(bottom: 14),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: SessionsTheme.mintSelectedFill,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: SessionsTheme.sageBorder),
                    ),
                    child: Text(
                      _successMsg,
                      style: const TextStyle(
                        color: SessionsTheme.forestGreen,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),

                // Session purpose
                const Text(
                  'Session purpose',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: SessionsTheme.darkGreenText,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _noteCtrl,
                  onChanged: (_) => setState(() => _errorMsg = ''),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14.5,
                    color: SessionsTheme.darkGreenText,
                  ),
                  decoration: InputDecoration(
                    hintText: 'e.g. Diet plan review',
                    hintStyle: const TextStyle(color: SessionsTheme.mutedText),
                    filled: true,
                    fillColor: SessionsTheme.purposeFieldBg,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 14,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                        color: SessionsTheme.sageBorder,
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                        color: SessionsTheme.sageBorder,
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                        color: SessionsTheme.forestGreen,
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Date
                const Text(
                  'Date',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: SessionsTheme.darkGreenText,
                  ),
                ),
                const SizedBox(height: 8),
                InkWell(
                  onTap: _isBooking ? null : _pickDate,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: SessionsTheme.warmWhite,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _selectedDate != null
                            ? SessionsTheme.forestGreen
                            : SessionsTheme.sageBorder,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.calendar_today_outlined,
                          size: 19,
                          color: _selectedDate != null
                              ? SessionsTheme.forestGreen
                              : SessionsTheme.mutedText,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _selectedDate == null
                                ? 'Choose date'
                                : DateFormat(
                                    'EEE, d MMM yyyy',
                                  ).format(_selectedDate!),
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: _selectedDate == null
                                  ? FontWeight.w500
                                  : FontWeight.w700,
                              color: _selectedDate == null
                                  ? SessionsTheme.mutedText
                                  : SessionsTheme.darkGreenText,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Time
                const Text(
                  'Time',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: SessionsTheme.darkGreenText,
                  ),
                ),
                const SizedBox(height: 8),
                InkWell(
                  onTap: _isBooking ? null : _pickTime,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: SessionsTheme.warmWhite,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _selectedTime != null
                            ? SessionsTheme.forestGreen
                            : SessionsTheme.sageBorder,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.schedule_rounded,
                          size: 19,
                          color: _selectedTime != null
                              ? SessionsTheme.forestGreen
                              : SessionsTheme.mutedText,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _selectedTime == null
                                ? 'Choose time'
                                : _selectedTime!.format(context),
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: _selectedTime == null
                                  ? FontWeight.w500
                                  : FontWeight.w700,
                              color: _selectedTime == null
                                  ? SessionsTheme.mutedText
                                  : SessionsTheme.darkGreenText,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 22),

                // Confirm booking CTA (disabled until required fields are valid; guards duplicate taps)
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: (_isBooking || !_isFormValid)
                        ? null
                        : _confirmBooking,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: SessionsTheme.forestGreen,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: SessionsTheme.disabledButtonBg,
                      disabledForegroundColor: Colors.white.withValues(
                        alpha: 0.9,
                      ),
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: _isBooking
                        ? const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2,
                                ),
                              ),
                              SizedBox(width: 10),
                              Flexible(
                                child: Text(
                                  'Sending request...',
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          )
                        : const Text(
                            'Confirm booking',
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
