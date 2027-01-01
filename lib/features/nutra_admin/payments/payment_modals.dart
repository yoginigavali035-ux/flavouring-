import 'package:nutraite/core/brand/brand.dart';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../nutra_member/membership/receipt/member_receipt_models.dart';
import '../../nutra_member/membership/receipt/member_receipt_pdf.dart';
import '../../nutra_member/membership/receipt/member_receipt_service.dart';
import '../ui/admin_ui.dart';
import 'payment_models.dart';
import 'payment_widgets.dart';

/// Opens an animated bottom sheet on mobile (`< 700`) and a centered modal dialog
/// on tablet/desktop (`>= 700`).
Future<T?> showResponsivePaymentModal<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  double desktopMaxWidth = 520,
}) {
  final width = MediaQuery.sizeOf(context).width;
  final isDesktop = width >= 700;

  if (!isDesktop) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: builder(ctx),
      ),
    );
  }

  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss modal',
    barrierColor: Colors.black.withValues(alpha: 0.45),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (ctx, _, _) => SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: desktopMaxWidth,
              maxHeight: MediaQuery.sizeOf(ctx).height * 0.9,
            ),
            child: Material(
              color: Colors.transparent,
              child: builder(ctx),
            ),
          ),
        ),
      ),
    ),
    transitionBuilder: (ctx, anim, _, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

// =============================================================================
// 1. RECORD PAYMENT MODAL
// =============================================================================

class RecordPaymentModal extends StatefulWidget {
  const RecordPaymentModal({
    super.key,
    required this.members,
    required this.onSubmit,
    required this.isDesktop,
  });

  final List<PaymentMemberOption> members;
  final Future<void> Function(RecordPaymentPayload payload) onSubmit;
  final bool isDesktop;

  @override
  State<RecordPaymentModal> createState() => _RecordPaymentModalState();
}

class _RecordPaymentModalState extends State<RecordPaymentModal> {
  final _memberSearchCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _txnCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _chequeNoCtrl = TextEditingController();
  final _bankCtrl = TextEditingController();
  DateTime? _chequeDate;

  String _selectedMemberId = '';
  String _method = kRecordPaymentMethods.first;
  String _type = kRecordPaymentTypes.first;
  bool _showDropdown = false;
  bool _submitting = false;
  bool _succeeded = false;

  String? _memberError;
  String? _amountError;
  String? _submitError;
  String? _chequeNoError;
  String? _bankError;
  String? _chequeDateError;

  bool get _isCheque => _method == 'Cheque';

  @override
  void dispose() {
    _memberSearchCtrl.dispose();
    _amountCtrl.dispose();
    _txnCtrl.dispose();
    _descCtrl.dispose();
    _chequeNoCtrl.dispose();
    _bankCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickChequeDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _chequeDate ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 1, 12, 31),
      helpText: 'Cheque date',
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: Theme.of(ctx).colorScheme.copyWith(primary: PaymentTheme.teal),
        ),
        child: child!,
      ),
    );
    if (picked != null && mounted) {
      setState(() {
        _chequeDate = picked;
        _chequeDateError = null;
      });
    }
  }

  List<PaymentMemberOption> get _filteredMembers {
    final q = _memberSearchCtrl.text.trim();
    if (q.isEmpty) return widget.members;
    return widget.members.where((m) => m.matchesQuery(q)).toList(growable: false);
  }

  Future<void> _handleSave() async {
    if (_submitting || _succeeded) return;
    final amount = double.tryParse(_amountCtrl.text.trim());

    setState(() {
      _memberError = _selectedMemberId.isEmpty ? 'Please select a member' : null;
      _amountError =
          (amount == null || amount <= 0) ? 'Please enter a valid amount' : null;
      _submitError = null;
      _chequeNoError = _isCheque && !RegExp(r'^[0-9]{6}$').hasMatch(_chequeNoCtrl.text.trim())
          ? 'Enter the 6-digit cheque number'
          : null;
      _bankError = _isCheque && _bankCtrl.text.trim().length < 2 ? 'Enter the bank name' : null;
      _chequeDateError = _isCheque && _chequeDate == null ? 'Select the cheque date' : null;
    });

    if (_memberError != null ||
        _amountError != null ||
        _chequeNoError != null ||
        _bankError != null ||
        _chequeDateError != null) {
      return;
    }

    setState(() => _submitting = true);
    try {
      await widget.onSubmit(
        RecordPaymentPayload(
          memberId: _selectedMemberId,
          amount: amount!,
          paymentMethod: _method,
          paymentType: _type,
          transactionId: _txnCtrl.text.trim(),
          description: _descCtrl.text.trim(),
          referenceNumber: _isCheque ? _chequeNoCtrl.text.trim() : '',
          notes: _isCheque
              ? chequeNotes(bankName: _bankCtrl.text, chequeDate: _chequeDate!)
              : '',
        ),
      );
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _succeeded = true;
      });
      await Future<void>.delayed(const Duration(milliseconds: 350));
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _submitError = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final matches = _filteredMembers;
    final radius = widget.isDesktop
        ? BorderRadius.circular(22)
        : const BorderRadius.vertical(top: Radius.circular(24));

    return Material(
      color: Colors.white,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!widget.isDesktop)
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: PaymentTheme.cardBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: PaymentTheme.paleMint,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: const Icon(
                    Icons.person_add_alt_1_outlined,
                    color: PaymentTheme.teal,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Record Payment',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: PaymentTheme.primaryText,
                    ),
                  ),
                ),
                IconButton(
                  key: const ValueKey('close_record_payment_btn'),
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.of(context).pop(false),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_succeeded)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
                child: Column(
                  children: [
                    Container(
                      width: 60,
                      height: 60,
                      decoration: const BoxDecoration(
                        color: PaymentTheme.paleMint,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.check_rounded,
                        color: PaymentTheme.teal,
                        size: 34,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Payment Recorded!',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: PaymentTheme.primaryText,
                      ),
                    ),
                  ],
                ),
              )
            else ...[
              _fieldLabel('Member *'),
              TextField(
                key: const ValueKey('record_member_search_input'),
                controller: _memberSearchCtrl,
                decoration: _inputDeco(
                  hint: 'Search member name or phone...',
                  icon: Icons.person_search_outlined,
                  errorText: _memberError,
                  suffixIcon: _memberSearchCtrl.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () {
                            _memberSearchCtrl.clear();
                            setState(() {
                              _selectedMemberId = '';
                              _showDropdown = true;
                            });
                          },
                        )
                      : IconButton(
                          icon: Icon(
                            _showDropdown
                                ? Icons.keyboard_arrow_up_rounded
                                : Icons.keyboard_arrow_down_rounded,
                          ),
                          onPressed: () =>
                              setState(() => _showDropdown = !_showDropdown),
                        ),
                ),
                onTap: () => setState(() => _showDropdown = true),
                onChanged: (v) {
                  setState(() {
                    _showDropdown = true;
                    _selectedMemberId = '';
                    _memberError = null;
                  });
                },
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                child: _showDropdown
                    ? Container(
                        key: const ValueKey('record_member_dropdown'),
                        constraints: const BoxConstraints(maxHeight: 185),
                        margin: const EdgeInsets.only(top: 6),
                        decoration: PaymentTheme.cardDecoration(radius: 12),
                        child: matches.isEmpty
                            ? const Padding(
                                padding: EdgeInsets.all(14),
                                child: Text(
                                  'No matching members found',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: PaymentTheme.secondaryText,
                                  ),
                                ),
                              )
                            : ListView.separated(
                                shrinkWrap: true,
                                itemCount: matches.length,
                                separatorBuilder: (_, _) => const Divider(
                                  height: 1,
                                  color: PaymentTheme.cardBorder,
                                ),
                                itemBuilder: (_, i) {
                                  final m = matches[i];
                                  return InkWell(
                                    key: ValueKey('member_option_${m.id}'),
                                    onTap: () {
                                      setState(() {
                                        _selectedMemberId = m.id;
                                        _memberSearchCtrl.text = m.name;
                                        _showDropdown = false;
                                        _memberError = null;
                                      });
                                    },
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 10,
                                      ),
                                      child: Row(
                                        children: [
                                          PaymentMemberAvatar(
                                            initial: m.initial,
                                            imageUrl: m.profileImage,
                                            radius: 16,
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  m.name,
                                                  style: const TextStyle(
                                                    fontSize: 13.5,
                                                    fontWeight: FontWeight.w700,
                                                    color: PaymentTheme.primaryText,
                                                  ),
                                                ),
                                                Text(
                                                  m.phone.isNotEmpty
                                                      ? '${m.phone} • ${m.membershipPlan}'
                                                      : m.membershipPlan,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 11.5,
                                                    color: PaymentTheme.secondaryText,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                      )
                    : const SizedBox.shrink(),
              ),
              if (_selectedMemberId.isNotEmpty && !_showDropdown) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(
                      Icons.check_circle_rounded,
                      color: PaymentTheme.teal,
                      size: 15,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      'Selected ID: ${widget.members.firstWhere((e) => e.id == _selectedMemberId, orElse: () => PaymentMemberOption(id: _selectedMemberId, name: '')).shortId}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: PaymentTheme.teal,
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 14),
              _fieldLabel('Amount (₹) *'),
              TextField(
                key: const ValueKey('record_amount_input'),
                controller: _amountCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) {
                  if (_amountError != null) setState(() => _amountError = null);
                },
                decoration: _inputDeco(
                  hint: 'Enter amount...',
                  icon: Icons.currency_rupee_rounded,
                  errorText: _amountError,
                ),
              ),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (ctx, c) {
                  final stackVertically = c.maxWidth < 420;
                  final methodField = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _fieldLabel('Payment Method *'),
                      _dropdownBox(
                        key: const ValueKey('record_method_dropdown'),
                        value: _method,
                        icon: Icons.credit_card_outlined,
                        items: kRecordPaymentMethods,
                        onChanged: (v) {
                          if (v != null) setState(() => _method = v);
                        },
                      ),
                    ],
                  );
                  final typeField = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _fieldLabel('Payment Type *'),
                      _dropdownBox(
                        key: const ValueKey('record_type_dropdown'),
                        value: _type,
                        icon: Icons.layers_outlined,
                        items: kRecordPaymentTypes,
                        onChanged: (v) {
                          if (v != null) setState(() => _type = v);
                        },
                      ),
                    ],
                  );
                  if (stackVertically) {
                    return Column(
                      children: [
                        methodField,
                        const SizedBox(height: 12),
                        typeField,
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: methodField),
                      const SizedBox(width: 10),
                      Expanded(child: typeField),
                    ],
                  );
                },
              ),
              AdminAnimatedSize(
                ms: 200,
                child: _isCheque ? _chequeSection() : const SizedBox(width: double.infinity),
              ),
              const SizedBox(height: 14),
              _fieldLabel('Transaction ID (optional)'),
              TextField(
                key: const ValueKey('record_txn_input'),
                controller: _txnCtrl,
                decoration: _inputDeco(
                  hint: 'e.g. UPI ref number...',
                  icon: Icons.tag_rounded,
                ),
              ),
              const SizedBox(height: 14),
              _fieldLabel('Description (optional)'),
              TextField(
                key: const ValueKey('record_desc_input'),
                controller: _descCtrl,
                maxLines: 2,
                decoration: _inputDeco(
                  hint: 'Add notes...',
                  icon: Icons.notes_rounded,
                ),
              ),
              if (_submitError != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: PaymentTheme.paleRose,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    _submitError!,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: PaymentTheme.red,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed:
                          _submitting ? null : () => Navigator.of(context).pop(false),
                      style: adminSecondaryButtonStyle().copyWith(
                        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 14)),
                      ),
                      child: const Text(
                        'Cancel',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      key: const ValueKey('submit_record_payment_btn'),
                      onPressed: _submitting ? null : _handleSave,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: PaymentTheme.teal,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: _submitting
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text(
                              'Record Payment',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _fieldLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: PaymentTheme.primaryText,
        ),
      ),
    );
  }

  InputDecoration _inputDeco({
    required String hint,
    required IconData icon,
    String? errorText,
    Widget? suffixIcon,
  }) => adminInput(hint: hint, icon: icon, error: errorText, suffix: suffixIcon);

  static const _methodIcons = <String, IconData>{
    'Cash': Icons.payments_outlined,
    'UPI': Icons.qr_code_2_rounded,
    'Card': Icons.credit_card_outlined,
    'Bank Transfer': Icons.account_balance_outlined,
    'Cheque': Icons.receipt_long_outlined,
    'Other': Icons.more_horiz_rounded,
  };

  Widget _dropdownBox({
    required Key key,
    required String value,
    required IconData icon,
    required List<String> items,
    required ValueChanged<String?> onChanged,
  }) {
    return AdminSelectField<String>(
      key: key,
      value: value,
      icon: _methodIcons[value] ?? icon,
      options: [for (final i in items) AdminOption(i, i, icon: _methodIcons[i])],
      onChanged: onChanged,
    );
  }

  Widget _chequeSection() {
    final dateLabel = _chequeDate == null
        ? 'Select date'
        : DateFormat('dd/MM/yyyy').format(_chequeDate!);
    final number = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _fieldLabel('Cheque Number *'),
        TextField(
          key: const ValueKey('record_cheque_number_input'),
          controller: _chequeNoCtrl,
          keyboardType: TextInputType.number,
          maxLength: 6,
          onChanged: (_) {
            if (_chequeNoError != null) setState(() => _chequeNoError = null);
          },
          decoration: _inputDeco(
            hint: '6-digit number',
            icon: Icons.numbers_rounded,
            errorText: _chequeNoError,
          ).copyWith(counterText: ''),
        ),
      ],
    );
    final date = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _fieldLabel('Cheque Date *'),
        InkWell(
          key: const ValueKey('record_cheque_date_input'),
          borderRadius: BorderRadius.circular(AdminTokens.fieldRadius),
          onTap: _pickChequeDate,
          child: InputDecorator(
            decoration: _inputDeco(
              hint: 'Select date',
              icon: Icons.event_outlined,
              errorText: _chequeDateError,
            ),
            child: Text(
              dateLabel,
              style: TextStyle(
                fontSize: 14,
                color: _chequeDate == null ? AdminTokens.muted : AdminTokens.text,
              ),
            ),
          ),
        ),
      ],
    );
    return Container(
      key: const ValueKey('record_cheque_section'),
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AdminTokens.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AdminTokens.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(Icons.receipt_long_outlined, size: 18, color: AdminTokens.teal),
              SizedBox(width: 6),
              Text(
                'Cheque details',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: AdminTokens.text),
              ),
            ],
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (ctx, c) => c.maxWidth < 380
                ? Column(children: [number, const SizedBox(height: 10), date])
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: number),
                      const SizedBox(width: 10),
                      Expanded(child: date),
                    ],
                  ),
          ),
          const SizedBox(height: 10),
          _fieldLabel('Bank Name *'),
          TextField(
            key: const ValueKey('record_cheque_bank_input'),
            controller: _bankCtrl,
            textCapitalization: TextCapitalization.words,
            onChanged: (_) {
              if (_bankError != null) setState(() => _bankError = null);
            },
            decoration: _inputDeco(
              hint: 'e.g. State Bank of India',
              icon: Icons.account_balance_outlined,
              errorText: _bankError,
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// 2. UNIFIED ANIMATED DATE / MONTH / YEAR PICKER MODAL (Panels 3, 4, 5)
// =============================================================================

class DateFilterModal extends StatefulWidget {
  const DateFilterModal({
    super.key,
    required this.initialMode,
    required this.currentFilter,
    required this.isDesktop,
  });

  final PaymentDateFilterMode initialMode;
  final PaymentDateFilter currentFilter;
  final bool isDesktop;

  @override
  State<DateFilterModal> createState() => _DateFilterModalState();
}

class _DateFilterModalState extends State<DateFilterModal> {
  late PaymentDateFilterMode _mode;

  // Date range / single day state
  late DateTime _calendarMonth;
  DateTime? _rangeStart;
  DateTime? _rangeEnd;

  // Month mode state
  late int _selectedMonthYear;
  late int _selectedMonth;

  // Year mode state
  late int _selectedYear;

  static const _monthAbbr = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _mode = widget.initialMode == PaymentDateFilterMode.none
        ? PaymentDateFilterMode.dateRange
        : widget.initialMode;

    _rangeStart = widget.currentFilter.startDate;
    _rangeEnd = widget.currentFilter.endDate;
    _calendarMonth = DateTime(
      _rangeStart?.year ?? widget.currentFilter.monthYear ?? now.year,
      _rangeStart?.month ?? widget.currentFilter.month ?? now.month,
      1,
    );

    _selectedMonthYear = widget.currentFilter.monthYear ?? now.year;
    _selectedMonth = widget.currentFilter.month ?? now.month;
    _selectedYear = widget.currentFilter.year ?? now.year;
  }

  String get _headerTitle => switch (_mode) {
        PaymentDateFilterMode.dateRange || PaymentDateFilterMode.none =>
          'Select Date Range',
        PaymentDateFilterMode.month => 'Select Month',
        PaymentDateFilterMode.year => 'Select Year',
      };

  void _onDayTapped(DateTime day) {
    setState(() {
      if (_rangeStart == null || (_rangeStart != null && _rangeEnd != null)) {
        _rangeStart = day;
        _rangeEnd = null;
      } else {
        if (day.isBefore(_rangeStart!)) {
          _rangeEnd = _rangeStart;
          _rangeStart = day;
        } else {
          _rangeEnd = day;
        }
      }
    });
  }

  void _apply() {
    switch (_mode) {
      case PaymentDateFilterMode.none:
        Navigator.of(context).pop(const PaymentDateFilter.none());
      case PaymentDateFilterMode.dateRange:
        if (_rangeStart == null) {
          Navigator.of(context).pop(const PaymentDateFilter.none());
        } else {
          Navigator.of(context).pop(
            PaymentDateFilter(
              mode: PaymentDateFilterMode.dateRange,
              startDate: _rangeStart,
              endDate: _rangeEnd ?? _rangeStart,
            ),
          );
        }
      case PaymentDateFilterMode.month:
        Navigator.of(context).pop(
          PaymentDateFilter(
            mode: PaymentDateFilterMode.month,
            monthYear: _selectedMonthYear,
            month: _selectedMonth,
          ),
        );
      case PaymentDateFilterMode.year:
        Navigator.of(context).pop(
          PaymentDateFilter(
            mode: PaymentDateFilterMode.year,
            year: _selectedYear,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final radius = widget.isDesktop
        ? BorderRadius.circular(22)
        : const BorderRadius.vertical(top: Radius.circular(24));

    return Material(
      color: Colors.white,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!widget.isDesktop)
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: PaymentTheme.cardBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: PaymentTheme.paleSage,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.calendar_month_outlined,
                    color: PaymentTheme.forestAccent,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _headerTitle,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: PaymentTheme.primaryText,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Segmented tabs: By Date | By Month | By Year
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: PaymentTheme.background,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: PaymentTheme.cardBorder),
              ),
              child: Row(
                children: [
                  _modeTab(
                    key: const ValueKey('modal_tab_by_date'),
                    label: 'By Date',
                    selected: _mode == PaymentDateFilterMode.dateRange,
                    onTap: () =>
                        setState(() => _mode = PaymentDateFilterMode.dateRange),
                  ),
                  _modeTab(
                    key: const ValueKey('modal_tab_by_month'),
                    label: 'By Month',
                    selected: _mode == PaymentDateFilterMode.month,
                    onTap: () =>
                        setState(() => _mode = PaymentDateFilterMode.month),
                  ),
                  _modeTab(
                    key: const ValueKey('modal_tab_by_year'),
                    label: 'By Year',
                    selected: _mode == PaymentDateFilterMode.year,
                    onTap: () =>
                        setState(() => _mode = PaymentDateFilterMode.year),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              child: switch (_mode) {
                PaymentDateFilterMode.dateRange ||
                PaymentDateFilterMode.none =>
                  _buildCalendarBody(),
                PaymentDateFilterMode.month => _buildMonthGridBody(),
                PaymentDateFilterMode.year => _buildYearListBody(),
              },
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: const ValueKey('date_modal_cancel_btn'),
                    onPressed: () => Navigator.of(context).pop(),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      foregroundColor: PaymentTheme.primaryText,
                      side: const BorderSide(color: PaymentTheme.cardBorder),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    key: const ValueKey('date_modal_apply_btn'),
                    onPressed: _apply,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: PaymentTheme.forestAccent,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'Apply',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _modeTab({
    required Key key,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        key: key,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: selected ? PaymentTheme.forestAccent : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.white : PaymentTheme.primaryText,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCalendarBody() {
    final firstDay = DateTime(_calendarMonth.year, _calendarMonth.month, 1);
    final daysInMonth =
        DateTime(_calendarMonth.year, _calendarMonth.month + 1, 0).day;
    final startOffset = firstDay.weekday % 7; // Sunday = 0
    final totalCells = ((startOffset + daysInMonth + 6) ~/ 7) * 7;

    return Column(
      key: const ValueKey('calendar_mode_view'),
      children: [
        Row(
          children: [
            Text(
              DateFormat('MMMM yyyy').format(_calendarMonth),
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: PaymentTheme.primaryText,
              ),
            ),
            const Spacer(),
            if (_rangeStart != null)
              TextButton(
                onPressed: () => setState(() {
                  _rangeStart = null;
                  _rangeEnd = null;
                }),
                child: const Text(
                  'Clear',
                  style: TextStyle(
                    fontSize: 12,
                    color: PaymentTheme.teal,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            IconButton(
              key: const ValueKey('calendar_prev_month'),
              icon: const Icon(Icons.chevron_left_rounded),
              onPressed: () => setState(() {
                _calendarMonth = DateTime(
                  _calendarMonth.year,
                  _calendarMonth.month - 1,
                  1,
                );
              }),
            ),
            IconButton(
              key: const ValueKey('calendar_next_month'),
              icon: const Icon(Icons.chevron_right_rounded),
              onPressed: () => setState(() {
                _calendarMonth = DateTime(
                  _calendarMonth.year,
                  _calendarMonth.month + 1,
                  1,
                );
              }),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            for (final d in const ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'])
              Expanded(
                child: Center(
                  child: Text(
                    d,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: PaymentTheme.secondaryText,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        for (var row = 0; row < totalCells ~/ 7; row++)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              children: [
                for (var col = 0; col < 7; col++)
                  Expanded(
                    child: Builder(
                      builder: (_) {
                        final cellIndex = row * 7 + col;
                        final dayNum = cellIndex - startOffset + 1;
                        if (dayNum < 1 || dayNum > daysInMonth) {
                          return const SizedBox(height: 36);
                        }
                        final day = DateTime(
                          _calendarMonth.year,
                          _calendarMonth.month,
                          dayNum,
                        );
                        final isStart = _rangeStart != null &&
                            PaymentDateFilter.isSameDay(day, _rangeStart!);
                        final isEnd = _rangeEnd != null &&
                            PaymentDateFilter.isSameDay(day, _rangeEnd!);
                        final inSpan = _rangeStart != null &&
                            _rangeEnd != null &&
                            !day.isBefore(_rangeStart!) &&
                            !day.isAfter(_rangeEnd!);
                        final selectedEdge = isStart || isEnd;

                        return GestureDetector(
                          key: ValueKey('cal_day_$dayNum'),
                          onTap: () => _onDayTapped(day),
                          child: Container(
                            height: 36,
                            decoration: BoxDecoration(
                              color: inSpan && !selectedEdge
                                  ? const Color(BrandHex.tint6)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.horizontal(
                                left: isStart
                                    ? const Radius.circular(18)
                                    : Radius.zero,
                                right: isEnd
                                    ? const Radius.circular(18)
                                    : Radius.zero,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 140),
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: selectedEdge
                                    ? PaymentTheme.forestAccent
                                    : Colors.transparent,
                                shape: BoxShape.circle,
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                '$dayNum',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: selectedEdge || inSpan
                                      ? FontWeight.w800
                                      : FontWeight.w500,
                                  color: selectedEdge
                                      ? Colors.white
                                      : PaymentTheme.primaryText,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildMonthGridBody() {
    return Column(
      key: const ValueKey('month_mode_view'),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton(
              key: const ValueKey('month_prev_year_btn'),
              icon: const Icon(Icons.chevron_left_rounded),
              onPressed: () => setState(() => _selectedMonthYear--),
            ),
            Text(
              '$_selectedMonthYear',
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: PaymentTheme.primaryText,
              ),
            ),
            IconButton(
              key: const ValueKey('month_next_year_btn'),
              icon: const Icon(Icons.chevron_right_rounded),
              onPressed: () => setState(() => _selectedMonthYear++),
            ),
          ],
        ),
        const SizedBox(height: 10),
        for (var r = 0; r < 4; r++) ...[
          Row(
            children: [
              for (var c = 0; c < 3; c++) ...[
                if (c > 0) const SizedBox(width: 8),
                Expanded(
                  child: Builder(
                    builder: (_) {
                      final mIndex = r * 3 + c + 1;
                      final selected = _selectedMonth == mIndex;
                      return GestureDetector(
                        key: ValueKey('month_cell_$mIndex'),
                        onTap: () => setState(() => _selectedMonth = mIndex),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          decoration: BoxDecoration(
                            color: selected
                                ? PaymentTheme.forestAccent
                                : PaymentTheme.background,
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(
                              color: selected
                                  ? PaymentTheme.forestAccent
                                  : PaymentTheme.cardBorder,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            _monthAbbr[mIndex - 1],
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: selected
                                  ? Colors.white
                                  : PaymentTheme.primaryText,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ],
          ),
          if (r < 3) const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _buildYearListBody() {
    final currentYear = DateTime.now().year + 1;
    final years = List<int>.generate(
      (currentYear - 2020) + 1,
      (i) => currentYear - i,
    );

    return ConstrainedBox(
      key: const ValueKey('year_mode_view'),
      constraints: const BoxConstraints(maxHeight: 250),
      child: ListView.separated(
        shrinkWrap: true,
        itemCount: years.length,
        separatorBuilder: (_, _) =>
            const Divider(height: 1, color: PaymentTheme.cardBorder),
        itemBuilder: (_, i) {
          final yr = years[i];
          final selected = yr == _selectedYear;
          return Material(
            color: selected ? const Color(BrandHex.tint6) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              key: ValueKey('year_item_$yr'),
              onTap: () => setState(() => _selectedYear = yr),
              borderRadius: BorderRadius.circular(10),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 13,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Center(
                        child: Text(
                          '$yr',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: selected
                                ? FontWeight.w800
                                : FontWeight.w600,
                            color: selected
                                ? PaymentTheme.forestDark
                                : PaymentTheme.primaryText,
                          ),
                        ),
                      ),
                    ),
                    if (selected)
                      const Icon(
                        Icons.check_rounded,
                        color: PaymentTheme.forestDark,
                        size: 20,
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

// =============================================================================
// 3. PAYMENT RECEIPT MODAL (Panel 6)
// =============================================================================

class PaymentReceiptModal extends StatelessWidget {
  const PaymentReceiptModal({
    super.key,
    required this.payment,
    required this.branding,
    required this.isDesktop,
    required this.onPrintReceipt,
  });

  final PaymentRecord payment;
  final ClinicBrandingConfig branding;
  final bool isDesktop;
  final VoidCallback onPrintReceipt;

  @override
  Widget build(BuildContext context) {
    final radius = isDesktop
        ? BorderRadius.circular(22)
        : const BorderRadius.vertical(top: Radius.circular(24));

    final showPlanBreakdown = payment.hasPlanFinancialSummary ||
        payment.effectiveDiscount > 0 ||
        payment.effectiveTotalPaid > 0;
    final due = payment.effectiveBalanceDue;
    final disc = payment.effectiveDiscount;

    return Material(
      color: Colors.white,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!isDesktop)
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: PaymentTheme.cardBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: PaymentTheme.paleMint,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.receipt_long_outlined,
                    color: PaymentTheme.teal,
                    size: 19,
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Payment Receipt',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: PaymentTheme.primaryText,
                    ),
                  ),
                ),
                IconButton(
                  key: const ValueKey('receipt_close_x_btn'),
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const Divider(height: 22, color: PaymentTheme.cardBorder),
            // Clinic header + Invoice ID
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _clinicLogoWidget(),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        branding.companyName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800,
                          color: PaymentTheme.forestDark,
                        ),
                      ),
                      if (branding.tagline.isNotEmpty)
                        Text(
                          branding.tagline,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: PaymentTheme.secondaryText,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: PaymentTheme.background,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: PaymentTheme.cardBorder),
                  ),
                  child: Text(
                    'Invoice ID: #${payment.invoiceTag}',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: PaymentTheme.primaryText,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            // Bill To + Payment Details row/wrap
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: PaymentTheme.background,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: PaymentTheme.cardBorder),
              ),
              child: LayoutBuilder(
                builder: (_, c) {
                  final stacked = c.maxWidth < 380;
                  final billTo = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Bill To',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: PaymentTheme.secondaryText,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          PaymentMemberAvatar(
                            initial: payment.initial,
                            imageUrl: payment.profileImage,
                            radius: 17,
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  payment.memberName,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                    color: PaymentTheme.primaryText,
                                  ),
                                ),
                                if (payment.memberPhone.isNotEmpty)
                                  Text(
                                    payment.memberPhone,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: PaymentTheme.secondaryText,
                                    ),
                                  ),
                                if (payment.memberEmail.isNotEmpty)
                                  Text(
                                    payment.memberEmail,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: PaymentTheme.secondaryText,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  );
                  final details = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Payment Details',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: PaymentTheme.secondaryText,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Date:',
                            style: TextStyle(
                              fontSize: 12,
                              color: PaymentTheme.secondaryText,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              formatPaymentDateTime(payment.paymentDate),
                              textAlign: TextAlign.right,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: PaymentTheme.primaryText,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Status:',
                            style: TextStyle(
                              fontSize: 12,
                              color: PaymentTheme.secondaryText,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: PaymentStatusBadge(
                              status: payment.resolvedStatus,
                            ),
                          ),
                        ],
                      ),
                    ],
                  );
                  if (stacked) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [billTo, const SizedBox(height: 12), details],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 6, child: billTo),
                      const SizedBox(width: 12),
                      Expanded(flex: 5, child: details),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 14),
            if (showPlanBreakdown)
              _buildFinanceTiles(disc: disc, due: due)
            else
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: PaymentTheme.paleMint,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: PaymentTheme.teal),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Transaction Amount',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: PaymentTheme.primaryText,
                      ),
                    ),
                    Text(
                      formatInr(payment.amount),
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: PaymentTheme.teal,
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 14),
            // Additional Information block
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: PaymentTheme.paleBlue,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFBFDBFE)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Additional Information',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: PaymentTheme.primaryText,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _receiptInfoRow('Payment Type', payment.paymentType),
                  const SizedBox(height: 5),
                  _receiptInfoRow('Payment Method', payment.paymentMethod),
                  const SizedBox(height: 5),
                  _receiptInfoRow(
                    'Transaction ID',
                    payment.transactionId.isNotEmpty
                        ? payment.transactionId
                        : '-',
                  ),
                  if (payment.displayNotes.isNotEmpty) ...[
                    const SizedBox(height: 5),
                    _receiptInfoRow('Notes', payment.displayNotes),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            Center(
              child: Text(
                'Generated on: ${DateFormat('dd/MM/yyyy, HH:mm').format(DateTime.now())}',
                style: const TextStyle(
                  fontSize: 11.5,
                  color: PaymentTheme.secondaryText,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  flex: 6,
                  child: ElevatedButton.icon(
                    key: const ValueKey('receipt_modal_print_btn'),
                    onPressed: onPrintReceipt,
                    icon: const Icon(Icons.print_outlined, size: 19),
                    label: const Text(
                      'Print Receipt',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: PaymentTheme.teal,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 4,
                  child: OutlinedButton(
                    key: const ValueKey('receipt_modal_close_btn'),
                    onPressed: () => Navigator.of(context).pop(),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      foregroundColor: PaymentTheme.primaryText,
                      side: const BorderSide(color: PaymentTheme.cardBorder),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'Close',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _clinicLogoWidget() {
    if (branding.logoUrl.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.network(
          branding.logoUrl,
          width: 40,
          height: 40,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => _assetLogo(),
        ),
      );
    }
    return _assetLogo();
  }

  Widget _assetLogo() {
    return Image.asset(
      Brand.logoAsset,
      width: 40,
      height: 40,
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) => Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: PaymentTheme.paleMint,
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Icon(
          Icons.spa_outlined,
          color: PaymentTheme.forestDark,
        ),
      ),
    );
  }

  Widget _buildFinanceTiles({required double disc, required double due}) {
    final tiles = [
      (
        label: 'Total Plan',
        value: formatInr(payment.effectivePlanTotal),
        bg: PaymentTheme.background,
        fg: PaymentTheme.primaryText,
      ),
      if (disc > 0)
        (
          label: 'Discount',
          value: '-${formatInr(disc)}',
          bg: PaymentTheme.paleAmber,
          fg: PaymentTheme.orange,
        ),
      (
        label: 'Total Paid',
        value: formatInr(payment.effectiveTotalPaid),
        bg: PaymentTheme.paleMint,
        fg: PaymentTheme.teal,
      ),
      (
        label: 'Balance Due',
        value: formatInr(due),
        bg: due > 0 ? PaymentTheme.paleRose : PaymentTheme.paleSage,
        fg: due > 0 ? PaymentTheme.red : PaymentTheme.forestDark,
      ),
    ];

    return Row(
      children: [
        for (var i = 0; i < tiles.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              decoration: BoxDecoration(
                color: tiles[i].bg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: PaymentTheme.cardBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tiles[i].label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: PaymentTheme.secondaryText,
                    ),
                  ),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      tiles[i].value,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: tiles[i].fg,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _receiptInfoRow(String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          '$label:',
          style: const TextStyle(
            fontSize: 12.5,
            color: PaymentTheme.secondaryText,
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: PaymentTheme.primaryText,
            ),
          ),
        ),
      ],
    );
  }
}

// =============================================================================
// 4. DEDICATED PRINT-FRIENDLY A4 RECEIPT SCREEN (Panel 7)
// =============================================================================

class PrintReceiptScreen extends StatefulWidget {
  const PrintReceiptScreen({
    super.key,
    required this.payment,
    required this.branding,
    this.collectedBy = 'Admin',
    this.onPrintPdf,
    this.onDownloadPdf,
  });

  final PaymentRecord payment;
  final ClinicBrandingConfig branding;
  final String collectedBy;
  final Future<bool> Function(Uint8List, String)? onPrintPdf;
  final Future<bool> Function(Uint8List, String)? onDownloadPdf;

  @override
  State<PrintReceiptScreen> createState() => _PrintReceiptScreenState();
}

class _PrintReceiptScreenState extends State<PrintReceiptScreen> {
  bool _generating = false;

  MemberReceiptData _buildReceiptData() {
    final p = widget.payment;
    final b = widget.branding;
    final startStr = p.startDate != null ? formatPaymentDate(p.startDate) : formatPaymentDate(p.paymentDate);
    final endStr = p.expiryDate != null ? formatPaymentDate(p.expiryDate) : '-';
    final nextStr = p.nextPaymentDate != null ? formatPaymentDate(p.nextPaymentDate) : '-';
    final disc = p.effectiveDiscount;
    final netPlan = p.effectiveNetPlanTotal;
    final totalPaid = p.effectiveTotalPaid;
    final dueAmt = p.effectiveBalanceDue;

    return MemberReceiptData(
      branding: b,
      memberName: p.memberName,
      memberPhone: p.memberPhone.isNotEmpty ? p.memberPhone : '-',
      memberEmail: p.memberEmail.isNotEmpty ? p.memberEmail : '-',
      memberCode: p.memberCode.isNotEmpty ? p.memberCode : p.invoiceTag,
      receiptNo: p.displayReceiptNo,
      txnNo: p.transactionId.isNotEmpty ? p.transactionId : p.displayReceiptNo,
      receiptDate: formatPaymentDate(p.paymentDate),
      paymentMode: p.paymentMethod,
      paymentStatus: p.resolvedStatus == 'Paid' ? 'COMPLETED' : p.resolvedStatus.toUpperCase(),
      paymentType: p.paymentType,
      planName: p.displayPlanTitle,
      billingCycle: '',
      planLabel: p.displayPlanTitle,
      startDate: startStr,
      endDate: endStr,
      planValue: p.effectivePlanTotal,
      discountDisplay: disc > 0 ? formatInr(disc) : '-',
      netPlanValue: netPlan,
      thisTransactionAmount: p.amount,
      totalPaid: totalPaid,
      dueAmount: dueAmt,
      nextPaymentDate: nextStr,
      transactions: [
        ReceiptTransactionRow(
          date: formatPaymentDate(p.paymentDate),
          type: p.paymentType,
          method: p.paymentMethod,
          amount: p.amount,
          isSelected: true,
        ),
      ],
      amountInWords: 'Rupees ${MemberReceiptData.numberToIndianWords(p.amount)} Only',
      authorizedSignatory: widget.collectedBy,
      termsAndConditions:
          '1. Membership fees are non-refundable and non-transferable under any circumstances.',
    );
  }

  Future<void> _handlePrintA4() async {
    if (_generating) return;
    setState(() => _generating = true);
    try {
      final data = _buildReceiptData();
      final bytes = widget.onPrintPdf != null
          ? Uint8List(0)
          : await MemberReceiptPdfBuilder.build(data);
      await MemberReceiptService.printReceiptPdf(
        bytes,
        data.sanitizedFileName,
        onPrintPdf: widget.onPrintPdf,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to generate print document: $e'),
            backgroundColor: PaymentTheme.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  Future<void> _handleSavePdf() async {
    if (_generating) return;
    setState(() => _generating = true);
    try {
      final data = _buildReceiptData();
      final bytes = widget.onDownloadPdf != null
          ? Uint8List(0)
          : await MemberReceiptPdfBuilder.build(data);
      final ok = await MemberReceiptService.downloadReceiptPdf(
        bytes,
        data.sanitizedFileName,
        onDownloadPdf: widget.onDownloadPdf,
      );
      if (mounted && ok) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Saved ${data.sanitizedFileName}'),
            backgroundColor: PaymentTheme.forestDark,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to export PDF: $e'),
            backgroundColor: PaymentTheme.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _buildReceiptData();
    final b = widget.branding;

    return Scaffold(
      backgroundColor: const Color(0xFFECEFE9),
      appBar: AppBar(
        title: const Text(
          'Print Receipt (A4)',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
        ),
        backgroundColor: PaymentTheme.forestDark,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            key: const ValueKey('print_a4_download_btn'),
            tooltip: 'Save A4 PDF',
            icon: const Icon(Icons.download_rounded),
            onPressed: _generating ? null : _handleSavePdf,
          ),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: TextButton.icon(
              key: const ValueKey('print_a4_trigger_btn'),
              onPressed: _generating ? null : _handlePrintA4,
              icon: _generating
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.print_rounded, color: Colors.white, size: 18),
              label: const Text(
                'Print',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            // Clean white A4 paper container — no app navigation overlays inside
            child: Container(
              key: const ValueKey('printable_a4_sheet'),
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(BrandHex.tint7)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Clinic Header
                  Center(
                    child: Column(
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Image.asset(
                              Brand.logoAsset,
                              width: 40,
                              height: 40,
                              errorBuilder: (_, _, _) => const Icon(
                                Icons.spa_outlined,
                                size: 32,
                                color: PaymentTheme.forestDark,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                b.companyName,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w800,
                                  color: PaymentTheme.primaryText,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (b.address.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(
                              b.address,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: PaymentTheme.secondaryText,
                              ),
                            ),
                          ),
                        if (b.phone.isNotEmpty)
                          Text(
                            'Phone: ${b.phone}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: PaymentTheme.secondaryText,
                            ),
                          ),
                        if (b.email.isNotEmpty)
                          Text(
                            'Email: ${b.email}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: PaymentTheme.secondaryText,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const Divider(height: 24, thickness: 1.2),
                  // Member + Receipt Metadata Row
                  LayoutBuilder(
                    builder: (_, c) {
                      final narrow = c.maxWidth < 420;
                      final memberBlock = Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            data.memberName,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: PaymentTheme.primaryText,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Phone: ${data.memberPhone}',
                            style: const TextStyle(fontSize: 12),
                          ),
                          Text(
                            'Email: ${data.memberEmail}',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ],
                      );
                      final metaBlock = Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _a4MetaRow('Receipt Number', data.receiptNo),
                          _a4MetaRow('Reference No.', data.txnNo),
                          _a4MetaRow('Date', data.receiptDate),
                          _a4MetaRow('Payment Mode', data.paymentMode),
                          _a4MetaRow(
                            'Payment Status',
                            data.paymentStatus,
                            valueColor: data.paymentStatus == 'COMPLETED'
                                ? PaymentTheme.teal
                                : PaymentTheme.orange,
                          ),
                        ],
                      );
                      if (narrow) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            memberBlock,
                            const SizedBox(height: 12),
                            metaBlock,
                          ],
                        );
                      }
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 5, child: memberBlock),
                          const SizedBox(width: 16),
                          Expanded(flex: 5, child: metaBlock),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 18),
                  const Center(
                    child: Text(
                      'Enrolled Program Details',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: PaymentTheme.primaryText,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Table(
                      defaultColumnWidth: const IntrinsicColumnWidth(),
                      border: TableBorder.all(
                        color: const Color(0xFFCCCCCC),
                        width: 0.8,
                      ),
                      children: [
                        TableRow(
                          decoration:
                              const BoxDecoration(color: Color(0xFFF3F4F6)),
                          children: [
                            for (final h in [
                              'Description',
                              'Start Date',
                              'Expiry Date',
                              'Plan Value',
                              'Discount',
                              'Net Total',
                            ])
                              _tableCell(h, header: true),
                          ],
                        ),
                        TableRow(
                          children: [
                            _tableCell(data.planLabel),
                            _tableCell(data.startDate),
                            _tableCell(data.endDate),
                            _tableCell(formatInrDecimal(data.planValue)),
                            _tableCell(data.discountDisplay),
                            _tableCell(formatInrDecimal(data.netPlanValue)),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  LayoutBuilder(
                    builder: (_, c) {
                      final stacked = c.maxWidth < 500;
                      final historySection = Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Center(
                            child: Text(
                              'Transaction History Summary',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Table(
                              defaultColumnWidth: const IntrinsicColumnWidth(),
                              border: TableBorder.all(
                                color: const Color(0xFFCCCCCC),
                                width: 0.8,
                              ),
                              children: [
                                TableRow(
                                  decoration: const BoxDecoration(
                                    color: Color(0xFFF3F4F6),
                                  ),
                                  children: [
                                    for (final h in [
                                      'Date',
                                      'Type',
                                      'Method',
                                      'This Transaction',
                                    ])
                                      _tableCell(h, header: true),
                                  ],
                                ),
                                for (final t in data.transactions)
                                  TableRow(
                                    children: [
                                      _tableCell(t.date),
                                      _tableCell(t.type),
                                      _tableCell(t.method),
                                      _tableCell(formatInrDecimal(t.amount)),
                                    ],
                                  ),
                                TableRow(
                                  decoration: const BoxDecoration(
                                    color: Color(0xFFF9FAFB),
                                  ),
                                  children: [
                                    _tableCell(''),
                                    _tableCell(''),
                                    _tableCell(
                                      'TOTAL PAID (Current Trans.)',
                                      header: true,
                                    ),
                                    _tableCell(
                                      formatInrDecimal(data.thisTransactionAmount),
                                      header: true,
                                      textColor: PaymentTheme.teal,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      );
                      final totalsBox = Container(
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: const Color(0xFFCCCCCC),
                            width: 0.8,
                          ),
                        ),
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          children: [
                            _a4TotalRow(
                              'Total Plan',
                              formatInrDecimal(data.netPlanValue),
                            ),
                            _a4TotalRow(
                              'Total Paid',
                              formatInrDecimal(data.totalPaid),
                              valueColor: PaymentTheme.teal,
                            ),
                            _a4TotalRow(
                              'Due Amount',
                              formatInrDecimal(data.dueAmount),
                              valueColor: data.dueAmount > 0
                                  ? PaymentTheme.red
                                  : PaymentTheme.teal,
                            ),
                            _a4TotalRow(
                              'Next Payment Date',
                              data.nextPaymentDate,
                            ),
                          ],
                        ),
                      );
                      if (stacked) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            historySection,
                            const SizedBox(height: 12),
                            totalsBox,
                          ],
                        );
                      }
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 6, child: historySection),
                          const SizedBox(width: 14),
                          Expanded(flex: 4, child: totalsBox),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF9FAFB),
                      border: Border.all(color: const Color(0xFFDDDDDD)),
                    ),
                    child: RichText(
                      text: TextSpan(
                        style: const TextStyle(
                          fontSize: 12,
                          color: PaymentTheme.primaryText,
                        ),
                        children: [
                          const TextSpan(
                            text: 'Amount in Words (Current Payment): ',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                          TextSpan(text: data.amountInWords),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Issued By / Authorized Signatory',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 18),
                            Container(
                              width: 140,
                              height: 1,
                              color: Colors.black54,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              data.authorizedSignatory,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Text(
                        'Authorized Stamp / Seal',
                        style: TextStyle(
                          fontSize: 11,
                          color: PaymentTheme.secondaryText,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Divider(),
                  const Text(
                    'Terms & Guidelines:',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    data.termsAndConditions,
                    style: const TextStyle(
                      fontSize: 11,
                      color: PaymentTheme.secondaryText,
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

  Widget _a4MetaRow(String label, String value, {Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        children: [
          SizedBox(
            width: 112,
            child: Text(
              '$label :',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: PaymentTheme.primaryText,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: valueColor ?? PaymentTheme.primaryText,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tableCell(
    String text, {
    bool header = false,
    Color? textColor,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: header ? FontWeight.w800 : FontWeight.w500,
          color: textColor ?? PaymentTheme.primaryText,
        ),
      ),
    );
  }

  Widget _a4TotalRow(String label, String value, {Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: valueColor ?? PaymentTheme.primaryText,
            ),
          ),
        ],
      ),
    );
  }
}
