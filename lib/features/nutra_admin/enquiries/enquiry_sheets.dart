import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../ui/admin_panels.dart';
import '../ui/admin_ui.dart';
import 'enquiry_api.dart';
import 'enquiry_logic.dart';

// ── Shared bits ──────────────────────────────────────────────────────────────

/// True when the user's text size needs single-column forms.
bool _largeText(BuildContext c) => MediaQuery.textScalerOf(c).scale(14) / 14 > 1.3;

Map<String, dynamic> _map(Map e) => Map<String, dynamic>.from(e);

String _name(Map e) {
  final n = (e['fullName'] ?? '').toString().trim();
  return n.isEmpty ? 'Visitor' : n;
}

ThemeData _pickerTheme(BuildContext c) => Theme.of(c).copyWith(
  colorScheme: const ColorScheme.light(
    primary: AdminTokens.olive,
    onPrimary: Colors.white,
    surface: Colors.white,
    onSurface: AdminTokens.text,
  ),
  textButtonTheme: TextButtonThemeData(
    style: TextButton.styleFrom(
      foregroundColor: AdminTokens.olive,
      textStyle: const TextStyle(fontWeight: FontWeight.w700),
    ),
  ),
);

Future<DateTime?> _pickDate(BuildContext c, DateTime initial, {DateTime? first, DateTime? last}) {
  final f = first ?? DateTime(2020);
  final l = last ?? DateTime(DateTime.now().year + 10);
  var init = initial;
  if (init.isBefore(f)) init = f;
  if (init.isAfter(l)) init = l;
  return showDatePicker(
    context: c,
    initialDate: init,
    firstDate: f,
    lastDate: l,
    builder: (ctx, child) => Theme(data: _pickerTheme(ctx), child: child!),
  );
}

Future<TimeOfDay?> _pickTime(BuildContext c, TimeOfDay initial) => showTimePicker(
  context: c,
  initialTime: initial,
  builder: (ctx, child) => Theme(data: _pickerTheme(ctx), child: child!),
);

/// Two fields side by side, or stacked when space / text size is tight.
class _Pair extends StatelessWidget {
  const _Pair(this.a, this.b);
  final Widget a, b;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      if (_largeText(context) || box.maxWidth < 340) {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [a, const SizedBox(height: 14), b]);
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: a),
          const SizedBox(width: 12),
          Expanded(child: b),
        ],
      );
    },
  );
}

class _Field extends StatelessWidget {
  const _Field(this.label, this.child, {this.required = false});
  final String label;
  final Widget child;
  final bool required;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      AdminFieldLabel(label, required: required),
      child,
    ],
  );
}

/// Read-only value styled like an input.
class _ValueBox extends StatelessWidget {
  const _ValueBox(this.text, {super.key, this.color = AdminTokens.text, this.bg = AdminTokens.background});
  final String text;
  final Color color, bg;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 46),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    alignment: Alignment.centerLeft,
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(AdminTokens.fieldRadius),
      border: Border.all(color: AdminTokens.border),
    ),
    child: Text(
      text,
      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: color),
    ),
  );
}

/// Tappable date / time field.
class _PickerBox extends StatelessWidget {
  const _PickerBox({super.key, required this.text, required this.icon, required this.onTap, this.error});
  final String text;
  final IconData icon;
  final VoidCallback? onTap;
  final String? error;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(AdminTokens.fieldRadius),
    child: InputDecorator(
      decoration: adminInput(icon: icon, error: error),
      child: Text(
        text,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AdminTokens.text),
      ),
    ),
  );
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.icon, required this.child});
  final String title;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AdminTokens.background,
      borderRadius: BorderRadius.circular(AdminTokens.radius),
      border: Border.all(color: AdminTokens.border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 18, color: AdminTokens.olive),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AdminTokens.text),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        child,
      ],
    ),
  );
}

/// Label-over-value tiles, two per row when there is room.
class _InfoGrid extends StatelessWidget {
  const _InfoGrid(this.items);
  final List<(String, String)> items;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final two = !_largeText(context) && box.maxWidth >= 300;
      final w = two ? (box.maxWidth - 12) / 2 : box.maxWidth;
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final (label, value) in items)
            SizedBox(
              width: w,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label.toUpperCase(),
                    style: const TextStyle(
                      fontSize: 10.5,
                      letterSpacing: 0.4,
                      fontWeight: FontWeight.w700,
                      color: AdminTokens.muted,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: value == 'N/A' ? AdminTokens.muted : AdminTokens.text,
                    ),
                  ),
                ],
              ),
            ),
        ],
      );
    },
  );
}

class _StatusPill extends StatelessWidget {
  const _StatusPill(this.status);
  final String status;

  @override
  Widget build(BuildContext context) {
    final s = status.toLowerCase();
    final (bg, fg) = switch (s) {
      'follow-up' => (AdminTokens.warningSoft, AdminTokens.warning),
      'not interested' || 'cold' => (AdminTokens.errorSoft, AdminTokens.error),
      _ => (AdminTokens.oliveSoft, AdminTokens.olive),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Text(
        status,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: fg),
      ),
    );
  }
}

Widget _footer(List<Widget> children) => Container(
  padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
  decoration: const BoxDecoration(
    color: Colors.white,
    border: Border(top: BorderSide(color: AdminTokens.border)),
  ),
  child: SafeArea(top: false, child: Row(children: children)),
);

// ── WhatsApp ─────────────────────────────────────────────────────────────────

/// Swappable for tests.
Future<bool> Function(Uri uri) enquiryUrlLauncher = (uri) => launchUrl(uri, mode: LaunchMode.externalApplication);

/// Opens a WhatsApp chat with the enquirer.
Future<void> openEnquiryWhatsApp(BuildContext context, Map e) async {
  final number = whatsappNumber(e['mobileNumber']);
  if (number == null) {
    showAdminSnack(context, 'This enquiry has no valid phone number for WhatsApp', error: true);
    return;
  }
  final appt = e['appointment'];
  final when = appt is Map && appt['scheduledDate'] != null
      ? ' Your consultation is scheduled for ${formatDate(appt['scheduledDate'])}'
            '${appt['timeSlot'] != null ? ' at ${appt['timeSlot']}' : ''}.'
      : '';
  final text = 'Hi ${_name(e)}, thank you for your enquiry at ${Brand.appName}.$when';
  var ok = false;
  try {
    ok = await enquiryUrlLauncher(whatsappUri(number, text: text));
  } catch (_) {
    ok = false;
  }
  if (!ok && context.mounted) {
    showAdminSnack(context, 'Could not open WhatsApp. Is it installed?', error: true);
  }
}

// ── Details ──────────────────────────────────────────────────────────────────

/// Full enquiry details (Visitor, Enquiry, Scheduled Appointment).
Future<void> showEnquiryDetails(
  BuildContext context,
  Map enquiry, {
  List staff = const [],
  VoidCallback? onWhatsApp,
  VoidCallback? onSchedule,
  VoidCallback? onConvert,
  VoidCallback? onFollowUp,
}) {
  final e = _map(enquiry);
  return showAdminPanel<void>(
    context,
    builder: (wide) => _DetailsSheet(
      e: e,
      wide: wide,
      staff: staff,
      onWhatsApp: onWhatsApp,
      onSchedule: onSchedule,
      onConvert: onConvert,
      onFollowUp: onFollowUp,
    ),
  );
}

class _DetailsSheet extends StatelessWidget {
  const _DetailsSheet({
    required this.e,
    required this.wide,
    required this.staff,
    this.onWhatsApp,
    this.onSchedule,
    this.onConvert,
    this.onFollowUp,
  });
  final Map<String, dynamic> e;
  final bool wide;
  final List staff;
  final VoidCallback? onWhatsApp, onSchedule, onConvert, onFollowUp;

  @override
  Widget build(BuildContext context) {
    final appt = e['appointment'] is Map ? Map<String, dynamic>.from(e['appointment']) : const <String, dynamic>{};
    final hasAppt = appt['scheduledDate'] != null;
    final converted = isEnquiryConverted(e);
    void then(VoidCallback? f) {
      if (f == null) return;
      Navigator.pop(context);
      f();
    }

    final actions = <Widget>[
      if (onFollowUp != null && !converted)
        _quick(const Key('details_followup'), Icons.event_repeat_rounded, 'Follow-up', () => then(onFollowUp)),
      if (onSchedule != null && !converted)
        _quick(
          const Key('details_schedule'),
          Icons.event_available_rounded,
          hasAppt ? 'Reschedule' : 'Schedule',
          () => then(onSchedule),
        ),
      if (onWhatsApp != null) _quick(const Key('details_whatsapp'), Icons.chat_rounded, 'WhatsApp', onWhatsApp!),
      if (onConvert != null && !converted)
        _quick(const Key('details_convert'), Icons.person_add_alt_1_rounded, 'Convert', () => then(onConvert)),
    ];

    return AdminPanelSurface(
      key: const Key('enquiry_details_sheet'),
      wide: wide,
      maxWidth: 620,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AdminPanelHeader(
            icon: Icons.visibility_outlined,
            title: 'Enquiry Details',
            subtitle: _name(e),
            handle: !wide,
            onClose: () => Navigator.pop(context),
          ),
          const Divider(height: 1, color: AdminTokens.border),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        _name(e),
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AdminTokens.text),
                      ),
                      _StatusPill(orNA(e['status']) == 'N/A' ? 'New' : e['status'].toString()),
                    ],
                  ),
                  if (actions.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Wrap(spacing: 8, runSpacing: 8, children: actions),
                  ],
                  const SizedBox(height: 16),
                  _SectionCard(
                    title: 'Visitor Information',
                    icon: Icons.person_outline_rounded,
                    child: _InfoGrid([
                      ('Name', orNA(e['fullName'])),
                      ('Phone', orNA(e['mobileNumber'])),
                      ('Email', orNA(e['email'])),
                      ('Gender', orNA(e['gender'])),
                      ('DOB', formatDate(e['dateOfBirth'])),
                      ('City', orNA(e['city'])),
                    ]),
                  ),
                  const SizedBox(height: 12),
                  _SectionCard(
                    title: 'Enquiry Details',
                    icon: Icons.assignment_outlined,
                    child: _InfoGrid([
                      ('Enquiry Type', orNA(e['inquiryType'] ?? e['EnquiryType'])),
                      ('Fitness Goal', orNA(e['fitnessGoal'])),
                      ('Preferred Membership', orNA(e['preferredMembership'])),
                      ('Preferred Workout Time', orNA(e['preferredWorkoutTime'])),
                      ('Follow-up Date', formatDate(e['followUpDate'])),
                      ('Status', orNA(e['status'])),
                      ('Added By / Source', addedBy(e, staff: staff)),
                      ('Enquiry Date', formatDate(e['createdAt'])),
                    ]),
                  ),
                  const SizedBox(height: 12),
                  _SectionCard(
                    title: 'Scheduled Appointment',
                    icon: Icons.event_available_rounded,
                    child: _InfoGrid([
                      ('Consultation Mode', hasAppt ? orNA(e['consultationMode']) : 'N/A'),
                      ('Date', formatDate(appt['scheduledDate'])),
                      ('Time', orNA(appt['timeSlot'])),
                      if (orNA(appt['location']) != 'N/A') ('Location', orNA(appt['location'])),
                      if (orNA(appt['notes']) != 'N/A') ('Notes', orNA(appt['notes'])),
                    ]),
                  ),
                  if (orNA(e['message']) != 'N/A') ...[
                    const SizedBox(height: 12),
                    _SectionCard(
                      title: 'Message',
                      icon: Icons.notes_rounded,
                      child: Text(
                        e['message'].toString(),
                        style: const TextStyle(fontSize: 14, color: AdminTokens.text, height: 1.4),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          _footer([
            Expanded(
              child: OutlinedButton(
                key: const Key('enquiry_details_close'),
                style: adminSecondaryButtonStyle(),
                onPressed: () => Navigator.pop(context),
                child: const Text('Close'),
              ),
            ),
          ]),
        ],
      ),
    );
  }

  Widget _quick(Key key, IconData icon, String label, VoidCallback onTap) => OutlinedButton.icon(
    key: key,
    style: adminSecondaryButtonStyle(foreground: AdminTokens.olive),
    onPressed: onTap,
    icon: Icon(icon, size: 18),
    label: Text(label),
  );
}

// ── Convert to member ────────────────────────────────────────────────────────

/// Website "Convert to Member" form. Resolves to the success message, or null
/// when cancelled.
Future<String?> showConvertToMemberSheet(
  BuildContext context,
  Map enquiry, {
  EnquiryApi api = const EnquiryApi(),
  List plans = const [],
  List trainers = const [],
  List goals = const [],
  DateTime? today,
}) {
  final e = _map(enquiry);
  if (isEnquiryConverted(e)) {
    showAdminSnack(context, 'This enquiry is already converted to a member', error: true);
    return Future.value(null);
  }
  return showAdminPanel<String>(
    context,
    dismissible: false,
    builder: (wide) => _ConvertSheet(
      e: e,
      wide: wide,
      api: api,
      plans: [
        for (final p in plans.whereType<Map>())
          if (p['isActive'] != false) _map(p),
      ],
      trainers: [for (final t in trainers.whereType<Map>()) _map(t)],
      goals: goals,
      today: today,
    ),
  );
}

class _ConvertSheet extends StatefulWidget {
  const _ConvertSheet({
    required this.e,
    required this.wide,
    required this.api,
    required this.plans,
    required this.trainers,
    required this.goals,
    this.today,
  });
  final Map<String, dynamic> e;
  final bool wide;
  final EnquiryApi api;
  final List<Map<String, dynamic>> plans, trainers;
  final List goals;
  final DateTime? today;

  @override
  State<_ConvertSheet> createState() => _ConvertSheetState();
}

class _ConvertSheetState extends State<_ConvertSheet> {
  late List<Map<String, dynamic>> _plans = widget.plans;
  late List<Map<String, dynamic>> _trainers = widget.trainers;
  late List<String> _goals = _goalNames(widget.goals);
  bool _loadingPlans = false;
  String? _planError;

  String? _planId;
  String _goal = '';
  DiscountType _discountType = DiscountType.amount;
  final _discount = TextEditingController(text: '0');
  final _paid = TextEditingController(text: '0');
  String _mode = paymentModes.first;
  late DateTime _start = DateUtils.dateOnly(widget.today ?? DateTime.now());
  DateTime? _end;
  DateTime? _nextPay;
  String _trainer = '';
  Map<String, String> _errors = const {};
  bool _submitting = false;

  static List<String> _goalNames(List g) => [
    for (final x in g)
      if ((x is Map ? (x['name'] ?? x['title']) : x)?.toString().trim().isNotEmpty == true)
        (x is Map ? (x['name'] ?? x['title']) : x).toString().trim(),
  ];

  @override
  void initState() {
    super.initState();
    _goal = (widget.e['fitnessGoal'] ?? '').toString().trim();
    if (_goal.isEmpty && _goals.isNotEmpty) _goal = _goals.first;
    if (_plans.isNotEmpty) {
      _selectPlan(_planIdOf(_plans.first));
    } else {
      _loadPlans();
    }
    if (_trainers.isEmpty) _loadTrainers();
    if (_goals.isEmpty) _loadGoals();
    _discount.addListener(_refresh);
    _paid.addListener(_refresh);
  }

  void _refresh() => setState(() {});

  @override
  void dispose() {
    _discount.dispose();
    _paid.dispose();
    super.dispose();
  }

  static String _planIdOf(Map p) => (p['_id'] ?? p['id'] ?? p['name'] ?? '').toString();

  Map<String, dynamic>? get _plan => _plans.where((p) => _planIdOf(p) == _planId).firstOrNull;

  Future<void> _loadPlans() async {
    setState(() {
      _loadingPlans = true;
      _planError = null;
    });
    try {
      final p = await widget.api.fetchPlans();
      if (!mounted) return;
      setState(() {
        _plans = p;
        _loadingPlans = false;
      });
      if (p.isNotEmpty) _selectPlan(_planIdOf(p.first));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingPlans = false;
        _planError = enquiryErrorMessage(e, fallback: 'Could not load membership plans');
      });
    }
  }

  Future<void> _loadTrainers() async {
    try {
      final t = await widget.api.fetchTrainers();
      if (mounted) setState(() => _trainers = t);
    } catch (_) {}
  }

  Future<void> _loadGoals() async {
    try {
      final g = _goalNames(await widget.api.fetchGoals());
      if (mounted) {
        setState(() {
          _goals = g;
          if (_goal.isEmpty && g.isNotEmpty) _goal = g.first;
        });
      }
    } catch (_) {}
  }

  /// Plan or start changed: recompute end and next-due like the website.
  void _recalcDates() {
    final days = planDurationDays(_plan);
    _end = _start.add(Duration(days: days));
    _nextPay = _end;
  }

  void _selectPlan(String id) => setState(() {
    _planId = id;
    _recalcDates();
    _errors = Map.of(_errors)..remove('plan');
  });

  double? _num(TextEditingController c) => c.text.trim().isEmpty ? 0 : double.tryParse(c.text.trim());

  ConversionTotals get _totals => conversionTotals(
    price: planPrice(_plan),
    type: _discountType,
    discount: (_num(_discount) ?? 0).clamp(0, double.infinity).toDouble(),
    paid: (_num(_paid) ?? 0).clamp(0, double.infinity).toDouble(),
  );

  Future<void> _submit() async {
    if (_submitting) return;
    final errors = validateConversion(
      plan: _plan,
      type: _discountType,
      discount: _num(_discount),
      paid: _num(_paid),
      start: _start,
      end: _end,
    );
    setState(() => _errors = errors);
    if (errors.isNotEmpty) {
      showAdminSnack(context, errors.values.first, error: true);
      return;
    }
    setState(() => _submitting = true);
    try {
      final msg = await widget.api.convert(
        enquiryId(widget.e),
        convertPayload(
          plan: _plan!,
          goal: _goal,
          type: _discountType,
          discount: _num(_discount)!,
          paid: _num(_paid)!,
          paymentMode: _mode,
          start: _start,
          end: _end!,
          nextPayment: _nextPay,
          trainerId: _trainer,
        ),
      );
      if (mounted) Navigator.pop(context, msg);
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      showAdminSnack(context, enquiryErrorMessage(e, fallback: 'Failed to convert enquiry'), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.e;
    final t = _totals;
    final df = DateFormat('dd MMM yyyy');
    final goalOptions = {..._goals, if (_goal.isNotEmpty) _goal}.toList();

    return AdminPanelSurface(
      key: const Key('convert_sheet'),
      wide: widget.wide,
      maxWidth: 640,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AdminPanelHeader(
            icon: Icons.person_add_alt_1_rounded,
            title: 'Convert to Member',
            subtitle: _name(e),
            handle: !widget.wide,
            onClose: _submitting ? null : () => Navigator.pop(context),
          ),
          const Divider(height: 1, color: AdminTokens.border),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _SectionCard(
                    title: 'Visitor Information',
                    icon: Icons.person_outline_rounded,
                    child: _InfoGrid([
                      ('Name', orNA(e['fullName'])),
                      ('Phone', orNA(e['mobileNumber'])),
                      ('Email', orNA(e['email'])),
                      ('Fitness Goal', orNA(e['fitnessGoal'])),
                    ]),
                  ),
                  const SizedBox(height: 16),
                  _Field('Membership Plan', _planField(), required: true),
                  const SizedBox(height: 14),
                  _Field(
                    'Fitness Goal',
                    AdminSelectField<String>(
                      key: const Key('convert_goal'),
                      value: _goal.isEmpty ? null : _goal,
                      hint: goalOptions.isEmpty ? 'No goals available' : 'Select goal',
                      icon: Icons.flag_outlined,
                      options: [for (final g in goalOptions) AdminOption(g, g)],
                      onChanged: (v) => setState(() => _goal = v),
                    ),
                  ),
                  const SizedBox(height: 14),
                  _Pair(
                    _Field('Plan Amount', _ValueBox(money(t.price), key: const Key('convert_plan_amount'))),
                    _Field('Discount', _discountField()),
                  ),
                  const SizedBox(height: 14),
                  _amountBanner(
                    'Final Amount',
                    money(t.finalAmount),
                    const Key('convert_final_amount'),
                    AdminTokens.olive,
                    AdminTokens.oliveSoft,
                  ),
                  const SizedBox(height: 14),
                  _Pair(
                    _Field(
                      'Paid Amount (₹)',
                      TextField(
                        key: const Key('convert_paid'),
                        controller: _paid,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                        decoration: adminInput(hint: '0', icon: Icons.currency_rupee_rounded, error: _errors['paid']),
                      ),
                    ),
                    _Field(
                      'Payment Mode',
                      AdminSelectField<String>(
                        key: const Key('convert_payment_mode'),
                        value: _mode,
                        icon: Icons.payments_outlined,
                        options: [for (final m in paymentModes) AdminOption(m, m)],
                        onChanged: (v) => setState(() => _mode = v),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  _Pair(
                    _Field(
                      'Plan Start Date',
                      _PickerBox(
                        key: const Key('convert_start'),
                        text: df.format(_start),
                        icon: Icons.event_rounded,
                        error: _errors['start'],
                        onTap: () async {
                          final d = await _pickDate(context, _start);
                          if (d != null) {
                            setState(() {
                              _start = d;
                              _recalcDates();
                            });
                          }
                        },
                      ),
                      required: true,
                    ),
                    _Field(
                      'Plan End Date',
                      _PickerBox(
                        key: const Key('convert_end'),
                        text: _end == null ? 'Select date' : df.format(_end!),
                        icon: Icons.event_busy_rounded,
                        error: _errors['end'],
                        onTap: () async {
                          final d = await _pickDate(context, _end ?? _start, first: _start);
                          if (d != null) setState(() => _end = d);
                        },
                      ),
                      required: true,
                    ),
                  ),
                  const SizedBox(height: 14),
                  _Field(
                    'Next Payment Due',
                    _PickerBox(
                      key: const Key('convert_next_due'),
                      text: _nextPay == null ? 'Not set' : df.format(_nextPay!),
                      icon: Icons.schedule_rounded,
                      onTap: () async {
                        final d = await _pickDate(context, _nextPay ?? _end ?? _start, first: _start);
                        if (d != null) setState(() => _nextPay = d);
                      },
                    ),
                  ),
                  const SizedBox(height: 14),
                  _amountBanner(
                    'Due Amount',
                    money(t.due),
                    const Key('convert_due_amount'),
                    t.due > 0 ? AdminTokens.error : AdminTokens.sub,
                    t.due > 0 ? AdminTokens.errorSoft : AdminTokens.background,
                  ),
                  const SizedBox(height: 14),
                  _Field(
                    'Assign Trainer',
                    AdminSelectField<String>(
                      key: const Key('convert_trainer'),
                      value: _trainer,
                      icon: Icons.sports_gymnastics_rounded,
                      options: [
                        const AdminOption('', 'Not assigned'),
                        for (final tr in _trainers)
                          if ((tr['_id'] ?? tr['id']) != null)
                            AdminOption(
                              (tr['_id'] ?? tr['id']).toString(),
                              (tr['fullName'] ?? tr['name'] ?? tr['email'] ?? 'Trainer').toString(),
                            ),
                      ],
                      onChanged: (v) => setState(() => _trainer = v),
                    ),
                  ),
                ],
              ),
            ),
          ),
          _footer([
            Expanded(
              child: OutlinedButton(
                style: adminSecondaryButtonStyle(),
                onPressed: _submitting ? null : () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: FilledButton(
                key: const Key('convert_submit'),
                style: adminPrimaryButtonStyle(),
                onPressed: _submitting || _plans.isEmpty ? null : _submit,
                child: _submitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const FittedBox(child: Text('Convert to Member')),
              ),
            ),
          ]),
        ],
      ),
    );
  }

  Widget _planField() {
    if (_loadingPlans) {
      return const _ValueBox('Loading plans…', color: AdminTokens.sub);
    }
    if (_planError != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _ValueBox(_planError!, color: AdminTokens.error, bg: AdminTokens.errorSoft),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _loadPlans,
              icon: const Icon(Icons.refresh_rounded, size: 18, color: AdminTokens.olive),
              label: const Text('Retry', style: TextStyle(color: AdminTokens.olive)),
            ),
          ),
        ],
      );
    }
    if (_plans.isEmpty) {
      return const _ValueBox('No active membership plans. Create one in Membership Plans.', color: AdminTokens.sub);
    }
    return AdminSelectField<String>(
      key: const Key('convert_plan'),
      value: _planId,
      hint: 'Select plan',
      icon: Icons.card_membership_rounded,
      error: _errors['plan'],
      options: [for (final p in _plans) AdminOption(_planIdOf(p), '${p['name'] ?? 'Plan'} — ${money(planPrice(p))}')],
      onChanged: _selectPlan,
    );
  }

  Widget _discountField() => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Container(
        height: 46,
        decoration: BoxDecoration(
          color: AdminTokens.background,
          borderRadius: BorderRadius.circular(AdminTokens.fieldRadius),
          border: Border.all(color: AdminTokens.border),
        ),
        padding: const EdgeInsets.all(3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _typeChip(DiscountType.amount, '₹', const Key('convert_discount_amount')),
            _typeChip(DiscountType.percentage, '%', const Key('convert_discount_pct')),
          ],
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: TextField(
          key: const Key('convert_discount'),
          controller: _discount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
          decoration: adminInput(hint: '0', error: _errors['discount']),
        ),
      ),
    ],
  );

  Widget _typeChip(DiscountType type, String label, Key key) {
    final sel = _discountType == type;
    return Semantics(
      selected: sel,
      button: true,
      label: type == DiscountType.amount ? 'Discount in rupees' : 'Discount in percent',
      child: GestureDetector(
        key: key,
        onTap: () => setState(() => _discountType = type),
        child: AnimatedContainer(
          duration: adminDuration(context, 160),
          constraints: const BoxConstraints(minWidth: 36),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: sel ? AdminTokens.olive : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
          ),
          child: Text(
            label,
            style: TextStyle(fontWeight: FontWeight.w800, color: sel ? Colors.white : AdminTokens.sub),
          ),
        ),
      ),
    );
  }

  Widget _amountBanner(String label, String value, Key key, Color fg, Color bg) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(AdminTokens.fieldRadius),
      border: Border.all(color: fg.withValues(alpha: 0.25)),
    ),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 4,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: AdminTokens.text),
        ),
        Text(
          value,
          key: key,
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: fg),
        ),
      ],
    ),
  );
}

// ── Schedule appointment ─────────────────────────────────────────────────────

/// Website "Schedule Consultation" form. Resolves to the success message, or
/// null when cancelled.
Future<String?> showScheduleAppointmentSheet(
  BuildContext context,
  Map enquiry, {
  EnquiryApi api = const EnquiryApi(),
  DateTime? now,
}) {
  final e = _map(enquiry);
  return showAdminPanel<String>(
    context,
    dismissible: false,
    builder: (wide) => _AppointmentSheet(e: e, wide: wide, api: api, now: now),
  );
}

class _AppointmentSheet extends StatefulWidget {
  const _AppointmentSheet({required this.e, required this.wide, required this.api, this.now});
  final Map<String, dynamic> e;
  final bool wide;
  final EnquiryApi api;
  final DateTime? now;

  @override
  State<_AppointmentSheet> createState() => _AppointmentSheetState();
}

class _AppointmentSheetState extends State<_AppointmentSheet> {
  late String _mode;
  late DateTime _date;
  TimeOfDay _start = const TimeOfDay(hour: 10, minute: 0);
  TimeOfDay _end = const TimeOfDay(hour: 10, minute: 30);
  final _location = TextEditingController();
  final _notes = TextEditingController();
  Map<String, String> _errors = const {};
  bool _saving = false;

  DateTime get _now => widget.now ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    final e = widget.e;
    final appt = e['appointment'] is Map ? Map<String, dynamic>.from(e['appointment']) : const <String, dynamic>{};
    final mode = (e['consultationMode'] ?? '').toString();
    _mode = consultationModes.contains(mode) ? mode : consultationModes.first;
    final existing = parseDate(appt['scheduledDate']);
    final tomorrow = DateUtils.dateOnly(_now).add(const Duration(days: 1));
    _date = existing != null && !DateUtils.dateOnly(existing).isBefore(DateUtils.dateOnly(_now))
        ? DateUtils.dateOnly(existing)
        : tomorrow;
    final slot = parseTimeSlot(appt['timeSlot']);
    if (slot != null) {
      _start = slot.$1;
      _end = slot.$2;
    }
    _location.text = (appt['location'] ?? '').toString();
    _notes.text = (appt['notes'] ?? '').toString();
  }

  @override
  void dispose() {
    _location.dispose();
    _notes.dispose();
    super.dispose();
  }

  Map<String, String> _validate() => validateAppointment(mode: _mode, date: _date, start: _start, end: _end, now: _now);

  Future<void> _save() async {
    if (_saving) return;
    final errors = _validate();
    setState(() => _errors = errors);
    if (errors.isNotEmpty) {
      showAdminSnack(context, errors.values.first, error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      final msg = await widget.api.scheduleAppointment(
        enquiryId(widget.e),
        appointmentPayload(
          mode: _mode,
          date: _date,
          start: _start,
          end: _end,
          location: _location.text,
          notes: _notes.text,
        ),
      );
      if (mounted) Navigator.pop(context, msg);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showAdminSnack(context, enquiryErrorMessage(e, fallback: 'Failed to schedule appointment'), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.e;
    final mins = (_end.hour * 60 + _end.minute) - (_start.hour * 60 + _start.minute);
    final slotOk = mins > 0;

    return AdminPanelSurface(
      key: const Key('appt_sheet'),
      wide: widget.wide,
      maxWidth: 600,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AdminPanelHeader(
            icon: Icons.event_available_rounded,
            title: 'Schedule Consultation',
            subtitle: _name(e),
            handle: !widget.wide,
            onClose: _saving ? null : () => Navigator.pop(context),
          ),
          const Divider(height: 1, color: AdminTokens.border),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _SectionCard(
                    title: 'Enquirer',
                    icon: Icons.person_outline_rounded,
                    child: _InfoGrid([
                      ('Name', orNA(e['fullName'])),
                      ('Phone', orNA(e['mobileNumber'])),
                      ('Goal', orNA(e['fitnessGoal'])),
                    ]),
                  ),
                  const SizedBox(height: 16),
                  _Field(
                    'Consultation Mode',
                    AdminSelectField<String>(
                      key: const Key('appt_mode'),
                      value: _mode,
                      icon: Icons.video_call_outlined,
                      error: _errors['mode'],
                      options: const [
                        AdminOption('Online Video Call', 'Online Video Call', icon: Icons.videocam_outlined),
                        AdminOption('Offline In-Person', 'Offline In-Person', icon: Icons.storefront_outlined),
                        AdminOption('Phone Call', 'Phone Call', icon: Icons.call_outlined),
                      ],
                      onChanged: (v) => setState(() => _mode = v),
                    ),
                    required: true,
                  ),
                  const SizedBox(height: 14),
                  _Field(
                    'Date',
                    _PickerBox(
                      key: const Key('appt_date'),
                      text: DateFormat('EEE, dd MMM yyyy').format(_date),
                      icon: Icons.event_rounded,
                      error: _errors['date'],
                      onTap: () async {
                        final d = await _pickDate(context, _date, first: DateUtils.dateOnly(_now));
                        if (d != null) setState(() => _date = d);
                      },
                    ),
                    required: true,
                  ),
                  const SizedBox(height: 14),
                  _Pair(
                    _Field(
                      'Start Time',
                      _PickerBox(
                        key: const Key('appt_start'),
                        text: format12h(_start),
                        icon: Icons.schedule_rounded,
                        error: _errors['start'],
                        onTap: () async {
                          final t = await _pickTime(context, _start);
                          if (t == null) return;
                          setState(() {
                            final dur = mins > 0 ? mins : 30;
                            _start = t;
                            // Keep the slot length when the start moves.
                            final endMin = t.hour * 60 + t.minute + dur;
                            if (endMin < 24 * 60) _end = TimeOfDay(hour: endMin ~/ 60, minute: endMin % 60);
                          });
                        },
                      ),
                      required: true,
                    ),
                    _Field(
                      'End Time',
                      _PickerBox(
                        key: const Key('appt_end'),
                        text: format12h(_end),
                        icon: Icons.schedule_rounded,
                        error: _errors['end'],
                        onTap: () async {
                          final t = await _pickTime(context, _end);
                          if (t != null) setState(() => _end = t);
                        },
                      ),
                      required: true,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    key: const Key('appt_slot'),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: slotOk ? AdminTokens.oliveSoft : AdminTokens.errorSoft,
                      borderRadius: BorderRadius.circular(AdminTokens.fieldRadius),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          slotOk ? Icons.access_time_filled_rounded : Icons.error_outline_rounded,
                          size: 18,
                          color: slotOk ? AdminTokens.olive : AdminTokens.error,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text.rich(
                            TextSpan(
                              text: 'Selected Time Slot: ',
                              children: [
                                TextSpan(
                                  text: slotOk
                                      ? '${timeSlot(_start, _end)} ($mins min)'
                                      : 'End time must be after start time',
                                  style: const TextStyle(fontWeight: FontWeight.w800),
                                ),
                              ],
                            ),
                            style: TextStyle(fontSize: 13, color: slotOk ? AdminTokens.olive : AdminTokens.error),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_mode == 'Offline In-Person') ...[
                    const SizedBox(height: 14),
                    _Field(
                      'Location / Clinic Address',
                      TextField(
                        key: const Key('appt_location'),
                        controller: _location,
                        decoration: adminInput(hint: 'Clinic address', icon: Icons.place_outlined),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  _Field(
                    'Notes / Session Reason',
                    TextField(
                      key: const Key('appt_notes'),
                      controller: _notes,
                      minLines: 3,
                      maxLines: 5,
                      decoration: adminInput(hint: 'Reason for consultation, notes for the client…'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          _footer([
            Expanded(
              child: OutlinedButton(
                style: adminSecondaryButtonStyle(),
                onPressed: _saving ? null : () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: FilledButton(
                key: const Key('appt_submit'),
                style: adminPrimaryButtonStyle(),
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const FittedBox(child: Text('Schedule Appointment')),
              ),
            ),
          ]),
        ],
      ),
    );
  }
}
