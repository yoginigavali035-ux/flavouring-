import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../ui/admin_panels.dart';
import '../ui/admin_ui.dart';
import 'plans_api.dart';
import 'plans_logic.dart';
import 'plans_widgets.dart';

const _cycleIcons = {
  'Monthly': Icons.calendar_view_month_rounded,
  'Quarterly': Icons.date_range_rounded,
  'Half-Yearly': Icons.event_note_rounded,
  'Yearly': Icons.calendar_today_rounded,
  'Lifetime': Icons.all_inclusive_rounded,
  'Custom': Icons.tune_rounded,
};

/// Opens Create (no [existing]) or Edit. Resolves true when saved.
Future<bool> showPlanForm(
  BuildContext context, {
  required MembershipPlansApi api,
  Map<String, dynamic>? existing,
}) async {
  final r = await showAdminPanel<bool>(
    context,
    label: 'Close plan form',
    builder: (wide) => PlanForm(api: api, existing: existing, wide: wide),
  );
  return r ?? false;
}

class PlanForm extends StatefulWidget {
  const PlanForm({super.key, required this.api, this.existing, this.wide = false});
  final MembershipPlansApi api;
  final Map<String, dynamic>? existing;
  final bool wide;

  @override
  State<PlanForm> createState() => _PlanFormState();
}

class _PlanFormState extends State<PlanForm> {
  final _name = TextEditingController();
  final _price = TextEditingController();
  final _customDays = TextEditingController();
  final _classes = TextEditingController();
  final _pt = TextEditingController();
  final _access = TextEditingController(text: '24/7');
  final _desc = TextEditingController();
  final _terms = TextEditingController();
  final _feature = TextEditingController();

  String _cycle = 'Monthly';
  List<String> _features = [];
  Map<String, String> _errors = {};
  String? _featureError;
  String? _serverError;
  bool _submitting = false;
  bool _saved = false;

  bool get _editing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final p = widget.existing;
    if (p == null) return;
    _name.text = planName(p);
    final price = p['price'];
    _price.text = price == null ? '' : (price is num && price % 1 == 0 ? price.toInt().toString() : price.toString());
    _cycle = kBillingCycles.contains(planCycle(p)) ? planCycle(p) : 'Monthly';
    _customDays.text = planCustomDays(p)?.toString() ?? '';
    _classes.text = p['classesPerMonth']?.toString() ?? '';
    _pt.text = p['personalTrainingSessions']?.toString() ?? '';
    _access.text = (p['accessHours'] ?? '24/7').toString();
    _desc.text = (p['description'] ?? '').toString();
    _terms.text = (p['termsAndConditions'] ?? '').toString();
    _features = planFeatures(p);
  }

  @override
  void dispose() {
    for (final c in [_name, _price, _customDays, _classes, _pt, _access, _desc, _terms, _feature]) {
      c.dispose();
    }
    super.dispose();
  }

  void _addFeature() {
    final err = featureError(_feature.text, _features);
    setState(() {
      _featureError = err;
      if (err == null) {
        _features = [..._features, _feature.text.trim()];
        _feature.clear();
      }
    });
  }

  void _clearError(String key) {
    if (_errors.containsKey(key)) setState(() => _errors = {..._errors}..remove(key));
  }

  Future<void> _submit() async {
    if (_submitting) return;
    // A feature typed but not yet added is kept, as before.
    final pending = _feature.text.trim();
    final features = pending.isNotEmpty && featureError(pending, _features) == null
        ? [..._features, pending]
        : _features;
    final values = PlanFormValues(
      name: _name.text,
      cycle: _cycle,
      price: _price.text,
      customDays: _customDays.text,
      classes: _classes.text,
      ptSessions: _pt.text,
      accessHours: _access.text,
      description: _desc.text,
      terms: _terms.text,
      features: features,
    );
    final errors = validatePlanForm(values);
    setState(() {
      _errors = errors;
      _serverError = null;
    });
    if (errors.isNotEmpty) return;

    setState(() => _submitting = true);
    try {
      final payload = buildPlanPayload(values);
      if (_editing) {
        await widget.api.updatePlan(planId(widget.existing!), payload);
      } else {
        await widget.api.createPlan(payload);
      }
      if (!mounted) return;
      setState(() {
        _features = features;
        _feature.clear();
        _saved = true;
      });
      if (!adminReduceMotion(context)) await Future<void>.delayed(const Duration(milliseconds: 450));
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _serverError = planErrorMessage(e, fallback: 'Could not ${_editing ? 'update' : 'create'} the plan. Please retry.');
      });
    }
  }

  // ── UI ────────────────────────────────────────────────────────────────────

  Widget _gap([double h = 14]) => SizedBox(height: h);

  Widget _text(
    String key,
    TextEditingController c,
    String hint,
    IconData icon, {
    TextInputType? type,
    List<TextInputFormatter>? formatters,
    int maxLines = 1,
    String? errorKey,
  }) => TextField(
    key: ValueKey('plan_${key}_input'),
    controller: c,
    enabled: !_submitting,
    keyboardType: type,
    inputFormatters: formatters,
    maxLines: maxLines,
    minLines: 1,
    textInputAction: maxLines > 1 ? TextInputAction.newline : TextInputAction.next,
    onChanged: (_) => _clearError(errorKey ?? key),
    style: const TextStyle(fontSize: 14, color: AdminTokens.text, fontWeight: FontWeight.w600),
    decoration: adminInput(hint: hint, icon: icon, error: _errors[errorKey ?? key], fill: AdminTokens.background),
  );

  Widget _hint(String t) => Padding(
    padding: const EdgeInsets.only(top: 5, left: 2),
    child: Text(t, style: const TextStyle(fontSize: 11.5, color: AdminTokens.sub)),
  );

  Widget _pair(Widget a, Widget b) {
    if (MediaQuery.sizeOf(context).width < 360) return Column(children: [a, _gap(), b]);
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: a), const SizedBox(width: 12), Expanded(child: b)]);
  }

  @override
  Widget build(BuildContext context) {
    final digits = [FilteringTextInputFormatter.digitsOnly];
    final signed = [FilteringTextInputFormatter.allow(RegExp(r'^-?\d*'))];
    final money = [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))];

    final fields = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_serverError != null) ...[
          Container(
            key: const ValueKey('plan_form_error'),
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AdminTokens.errorSoft,
              borderRadius: BorderRadius.circular(AdminTokens.fieldRadius),
              border: Border.all(color: AdminTokens.error.withValues(alpha: 0.3)),
            ),
            child: Row(children: [
              const Icon(Icons.error_outline_rounded, color: AdminTokens.error, size: 18),
              const SizedBox(width: 8),
              Expanded(child: Text(_serverError!, style: const TextStyle(color: AdminTokens.error, fontSize: 13))),
            ]),
          ),
          _gap(),
        ],
        const AdminFieldLabel('Plan Name', required: true),
        _text('name', _name, 'e.g. Gold Monthly', Icons.badge_outlined),
        _gap(),
        const AdminFieldLabel('Membership Plan Duration', required: true),
        AdminSelectField<String>(
          key: const ValueKey('plan_cycle_dropdown'),
          value: _cycle,
          icon: _cycleIcons[_cycle],
          fill: AdminTokens.background,
          error: _errors['cycle'],
          options: [for (final c in kBillingCycles) AdminOption(c, c, icon: _cycleIcons[c])],
          onChanged: _submitting ? null : (v) => setState(() {
            _cycle = v;
            _errors = {..._errors}..remove('cycle')..remove('customDays');
          }),
        ),
        _hint(cycleAccessHint(_cycle)),
        AdminAnimatedSize(
          child: _cycle == 'Custom'
              ? Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const AdminFieldLabel('Duration (days)', required: true),
                    _text('custom_days', _customDays, 'e.g. 45', Icons.timelapse_rounded, type: TextInputType.number, formatters: digits, errorKey: 'customDays'),
                  ]),
                )
              : const SizedBox(width: double.infinity),
        ),
        _gap(),
        const AdminFieldLabel('Price (₹)', required: true),
        _text('price', _price, 'Enter amount', Icons.currency_rupee_rounded,
            type: const TextInputType.numberWithOptions(decimal: true), formatters: money),
        _gap(),
        _pair(
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const AdminFieldLabel('Total Classes'),
            _text('classes', _classes, 'Unlimited', Icons.event_available_rounded, type: const TextInputType.numberWithOptions(signed: true), formatters: signed),
          ]),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const AdminFieldLabel('PT Sessions'),
            _text('pt', _pt, '0', Icons.fitness_center_rounded, type: TextInputType.number, formatters: digits, errorKey: 'ptSessions'),
          ]),
        ),
        _hint('Leave Total Classes blank or enter -1 for unlimited.'),
        _gap(),
        const AdminFieldLabel('Access Hours'),
        _text('access', _access, 'e.g. 24/7 or 6 AM – 10 PM', Icons.schedule_rounded),
        _gap(),
        const AdminFieldLabel('Description'),
        _text('description', _desc, 'Brief description of this plan…', Icons.description_outlined, maxLines: 3),
        _gap(),
        const AdminFieldLabel('Terms & Conditions'),
        _text('terms', _terms, 'Cancellation policies, legal terms…', Icons.gavel_rounded, maxLines: 4),
        _hint('Shown to members when they purchase this plan.'),
        _gap(18),
        const AdminFieldLabel('Features'),
        AdminAnimatedSize(
          child: Column(
            key: const ValueKey('plan_features_list'),
            children: [
              for (var i = 0; i < _features.length; i++)
                PlanFeatureTile(
                  key: ValueKey('plan_feature_$i'),
                  label: _features[i],
                  onRemove: _submitting ? null : () => setState(() => _features = [..._features]..removeAt(i)),
                ),
            ],
          ),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('plan_feature_input'),
                controller: _feature,
                enabled: !_submitting,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _addFeature(),
                onChanged: (_) {
                  if (_featureError != null) setState(() => _featureError = null);
                },
                style: const TextStyle(fontSize: 14, color: AdminTokens.text, fontWeight: FontWeight.w600),
                decoration: adminInput(hint: 'Add a feature…', icon: Icons.star_border_rounded, error: _featureError, fill: AdminTokens.background),
              ),
            ),
            const SizedBox(width: 8),
            AdminPressScale(
              child: FilledButton(
                key: const ValueKey('plan_feature_add'),
                style: adminPrimaryButtonStyle().copyWith(minimumSize: const WidgetStatePropertyAll(Size(64, 46))),
                onPressed: _submitting ? null : _addFeature,
                child: const Text('Add'),
              ),
            ),
          ],
        ),
      ],
    );

    final footer = Container(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AdminTokens.border)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton(
                key: const ValueKey('plan_form_cancel'),
                style: adminSecondaryButtonStyle(),
                onPressed: _submitting ? null : () => Navigator.of(context).pop(false),
                child: const Text('Cancel'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: AdminPressScale(
                child: FilledButton(
                  key: const ValueKey('plan_form_submit'),
                  style: adminPrimaryButtonStyle(),
                  onPressed: _submitting ? null : _submit,
                  child: AnimatedSwitcher(
                    duration: adminDuration(context, 200),
                    transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                    child: _saved
                        ? const Row(
                            key: ValueKey('saved'),
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.check_circle_rounded, size: 20, color: Colors.white),
                              SizedBox(width: 8),
                              Text('Saved'),
                            ],
                          )
                        : _submitting
                            ? const SizedBox(
                                key: ValueKey('busy'),
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                              )
                            : Text(_editing ? 'Update Plan' : 'Create Plan', key: const ValueKey('label')),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    return PopScope(
      canPop: !_submitting,
      child: Padding(
        padding: EdgeInsets.only(bottom: widget.wide ? 0 : MediaQuery.viewInsetsOf(context).bottom),
        child: AdminPanelSurface(
          wide: widget.wide,
          child: Column(
            key: const ValueKey('plan_form'),
            mainAxisSize: MainAxisSize.min,
            children: [
              AdminPanelHeader(
                icon: _editing ? Icons.edit_outlined : Icons.add_rounded,
                title: _editing ? 'Edit Membership Plan' : 'Create Membership Plan',
                subtitle: _editing ? planName(widget.existing!) : 'Fields marked * are required',
                onClose: _submitting ? null : () => Navigator.of(context).pop(false),
              ),
              const Divider(height: 1, color: AdminTokens.border),
              Flexible(
                child: SingleChildScrollView(
                  key: const ValueKey('plan_form_scroll'),
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
                  child: fields,
                ),
              ),
              footer,
            ],
          ),
        ),
      ),
    );
  }
}
