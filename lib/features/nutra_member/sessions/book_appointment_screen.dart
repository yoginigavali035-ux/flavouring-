import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/providers/auth_provider.dart';
import '../../../core/services/api_service.dart';
import 'models/appointment_provider_model.dart';
import 'sessions_theme.dart';

/// Session types offered when requesting an appointment (same as the web).
const List<String> appointmentSessionTypes = <String>[
  'Consultation',
  'Assessment',
  'Check-in',
  'Other',
];

/// Body for `POST /api/nutra/session/book` when a member requests an
/// appointment. Mirrors the web member flow: no date or time is sent — the
/// chosen specialist sets them when accepting the request.
Map<String, dynamic> buildAppointmentRequestPayload({
  required String trainerId,
  required String memberId,
  required String title,
  required String type,
  required String notes,
}) => <String, dynamic>{
  'trainerId': trainerId,
  'memberIds': <String>[memberId],
  'title': title.trim(),
  'type': type,
  'notes': notes.trim(),
  'isAppointment': true,
};

/// Member "Request appointment" flow:
/// 1. choose a specialist, 2. describe the consultation and submit.
/// The specialist accepts the request and schedules the date and time.
class BookAppointmentScreen extends StatefulWidget {
  final AppointmentProvidersFetcher? onFetchProviders;
  final SessionBookingSubmitter? onBookSession;

  /// Overrides the logged-in member's user id (tests); defaults to
  /// `AuthProvider.nutraUser['_id']`, the id the web sends.
  final String? memberId;

  const BookAppointmentScreen({
    super.key,
    this.onFetchProviders,
    this.onBookSession,
    this.memberId,
  });

  @override
  State<BookAppointmentScreen> createState() => _BookAppointmentScreenState();
}

class _BookAppointmentScreenState extends State<BookAppointmentScreen> {
  int _step = 1; // 1: Select specialist, 2: Consultation details
  bool _isLoadingProviders = true;
  String? _providersError;
  List<AppointmentProviderModel> _providers = [];
  AppointmentProviderModel? _selectedProvider;

  final TextEditingController _titleCtrl = TextEditingController(
    text: 'Consultation Request',
  );
  final TextEditingController _notesCtrl = TextEditingController();
  String _sessionType = appointmentSessionTypes.first;
  bool _isSubmitting = false;
  String _submitError = '';

  @override
  void initState() {
    super.initState();
    _titleCtrl.addListener(_onTitleChanged);
    _fetchProviders();
  }

  @override
  void dispose() {
    _titleCtrl.removeListener(_onTitleChanged);
    _titleCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  void _onTitleChanged() {
    if (mounted) setState(() => _submitError = '');
  }

  Future<void> _fetchProviders() async {
    if (mounted) {
      setState(() {
        _isLoadingProviders = true;
        _providersError = null;
      });
    }
    try {
      List<dynamic> raw;
      if (widget.onFetchProviders != null) {
        raw = await widget.onFetchProviders!();
      } else {
        final res = await ApiService.get(
          ApiConstants.nutraAppointmentProviders,
        );
        if (res.data is Map && res.data['success'] == false) {
          throw Exception(
            res.data['message']?.toString() ?? 'Failed to load specialists.',
          );
        }
        raw = (res.data is Map && res.data['data'] is List)
            ? res.data['data'] as List
            : <dynamic>[];
      }
      if (!mounted) return;
      setState(() {
        _providers = raw
            .whereType<Map>()
            .map(
              (e) => AppointmentProviderModel.fromJson(
                Map<String, dynamic>.from(e),
              ),
            )
            .toList();
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _providersError = SessionsTheme.extractErrorMessage(
            e,
            fallback: 'Could not load specialists. Please try again.',
          );
        });
      }
    } finally {
      if (mounted) setState(() => _isLoadingProviders = false);
    }
  }

  String? _resolveMemberId() {
    final override = widget.memberId?.trim();
    if (override != null && override.isNotEmpty) return override;
    try {
      final user = Provider.of<AuthProvider>(context, listen: false).nutraUser;
      final id = (user?['_id'] ?? user?['id'])?.toString().trim();
      return (id == null || id.isEmpty) ? null : id;
    } catch (_) {
      return null;
    }
  }

  Future<void> _submitRequest() async {
    final provider = _selectedProvider;
    if (provider == null || _isSubmitting) return;

    if (provider.id.trim().isEmpty) {
      setState(() => _submitError = 'Please select a valid specialist.');
      return;
    }
    if (_titleCtrl.text.trim().isEmpty) {
      setState(() => _submitError = 'Please enter a focus or title.');
      return;
    }
    final memberId = _resolveMemberId();
    if (memberId == null) {
      setState(
        () => _submitError = 'Please sign in again to request an appointment.',
      );
      return;
    }

    setState(() {
      _isSubmitting = true;
      _submitError = '';
    });

    final payload = buildAppointmentRequestPayload(
      trainerId: provider.id,
      memberId: memberId,
      title: _titleCtrl.text,
      type: _sessionType,
      notes: _notesCtrl.text,
    );

    try {
      Map<String, dynamic>? body;
      if (widget.onBookSession != null) {
        body = await widget.onBookSession!(payload);
      } else {
        final res = await ApiService.post(
          ApiConstants.nutraSessionBook,
          data: payload,
        );
        if (res.data is Map) body = Map<String, dynamic>.from(res.data as Map);
      }

      if (body == null || body['success'] == false) {
        final msg = (body?['message'] ?? body?['error'] ?? body?['msg'] ?? '')
            .toString()
            .trim();
        throw Exception(
          msg.isNotEmpty ? msg : 'Request failed. Please try again.',
        );
      }

      final inner = body['data'] is Map
          ? Map<String, dynamic>.from(body['data'] as Map)
          : <String, dynamic>{};
      final status = SessionsTheme.formatBookingStatus(
        (inner['status'] ?? body['status'] ?? 'REQUESTED').toString(),
      );
      if (mounted) Navigator.of(context).pop(status);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _submitError = SessionsTheme.extractErrorMessage(
          e,
          fallback: 'Request failed. Please try again.',
        );
      });
    }
  }

  void _backToSpecialists() {
    if (_isSubmitting) return;
    setState(() {
      _step = 1;
      _submitError = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _step == 1 && !_isSubmitting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _backToSpecialists();
      },
      child: Scaffold(
        backgroundColor: SessionsTheme.warmIvory,
        appBar: AppBar(
          backgroundColor: SessionsTheme.forestGreen,
          foregroundColor: Colors.white,
          elevation: 0,
          centerTitle: true,
          leading: IconButton(
            tooltip: 'Back',
            icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
            onPressed: () {
              if (_step == 2) {
                _backToSpecialists();
              } else {
                Navigator.of(context).pop();
              }
            },
          ),
          title: const Text(
            'Request appointment',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 19,
            ),
          ),
          actions: [
            if (_step == 1)
              IconButton(
                tooltip: 'Refresh',
                icon: const Icon(Icons.refresh_rounded, color: Colors.white),
                onPressed: _fetchProviders,
              ),
          ],
        ),
        body: _step == 1 ? _buildStep1() : _buildStep2(),
      ),
    );
  }

  // ── Step 1: choose specialist ─────────────────────────────────────────────

  Widget _buildStep1() {
    if (_isLoadingProviders) {
      return const Center(
        child: CircularProgressIndicator(color: SessionsTheme.forestGreen),
      );
    }

    if (_providersError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: SessionsTheme.warmWhite,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: SessionsTheme.errorBorder),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.cloud_off_rounded,
                  size: 40,
                  color: SessionsTheme.errorText,
                ),
                const SizedBox(height: 10),
                Text(
                  _providersError!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: SessionsTheme.darkGreenText,
                  ),
                ),
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  onPressed: _fetchProviders,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: SessionsTheme.forestGreen,
                    foregroundColor: Colors.white,
                    elevation: 0,
                  ),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
      children: [
        const Text(
          'Choose specialist',
          style: TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.w800,
            color: SessionsTheme.darkGreenText,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Pick who you would like to consult. They will schedule the date '
          'and time after accepting your request.',
          style: TextStyle(fontSize: 13.5, color: SessionsTheme.mutedText),
        ),
        const SizedBox(height: 16),
        if (_providers.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
            decoration: BoxDecoration(
              color: SessionsTheme.warmWhite,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: SessionsTheme.cardBorder),
            ),
            child: Column(
              children: [
                const Icon(
                  Icons.person_search_outlined,
                  size: 42,
                  color: SessionsTheme.forestGreen,
                ),
                const SizedBox(height: 12),
                const Text(
                  'No specialists available',
                  style: TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: SessionsTheme.darkGreenText,
                  ),
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: _fetchProviders,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: SessionsTheme.darkGreenText,
                    side: const BorderSide(color: SessionsTheme.sageBorder),
                  ),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Retry'),
                ),
              ],
            ),
          )
        else
          for (int i = 0; i < _providers.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            _providerCard(_providers[i]),
          ],
      ],
    );
  }

  Widget _providerCard(AppointmentProviderModel p) {
    final initials = SessionsTheme.initialsForName(p.name);
    return InkWell(
      onTap: () => setState(() {
        _selectedProvider = p;
        _submitError = '';
        _step = 2;
      }),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: SessionsTheme.warmWhite,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: SessionsTheme.cardBorder),
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: SessionsTheme.paleSage,
                borderRadius: BorderRadius.circular(14),
              ),
              alignment: Alignment.center,
              child: Text(
                initials,
                style: const TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  color: SessionsTheme.forestGreen,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.name,
                    softWrap: true,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: SessionsTheme.darkGreenText,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: SessionsTheme.heroMintBg,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: SessionsTheme.sageBorder),
                    ),
                    child: Text(
                      p.type,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: SessionsTheme.forestGreen,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(
              Icons.chevron_right_rounded,
              color: SessionsTheme.mutedText,
            ),
          ],
        ),
      ),
    );
  }

  // ── Step 2: consultation details ─────────────────────────────────────────

  InputDecoration _fieldDecoration(String hint) => InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(
      fontSize: 14.5,
      fontWeight: FontWeight.w500,
      color: SessionsTheme.mutedText,
    ),
    filled: true,
    fillColor: SessionsTheme.purposeFieldBg,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: SessionsTheme.sageBorder),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: SessionsTheme.sageBorder),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(
        color: SessionsTheme.forestGreen,
        width: 1.6,
      ),
    ),
  );

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: SessionsTheme.darkGreenText,
      ),
    ),
  );

  Widget _buildStep2() {
    final p = _selectedProvider!;
    final canSubmit = !_isSubmitting && _titleCtrl.text.trim().isNotEmpty;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        // Selected specialist with quick Change action
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: SessionsTheme.heroMintBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: SessionsTheme.sageBorder),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: SessionsTheme.warmWhite,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: SessionsTheme.sageBorder),
                ),
                alignment: Alignment.center,
                child: Text(
                  SessionsTheme.initialsForName(p.name),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: SessionsTheme.forestGreen,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Requesting',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: SessionsTheme.mutedText,
                      ),
                    ),
                    Text(
                      p.name,
                      softWrap: true,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: SessionsTheme.darkGreenText,
                      ),
                    ),
                    Text(
                      p.type,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: SessionsTheme.forestGreen,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: _isSubmitting ? null : _backToSpecialists,
                style: TextButton.styleFrom(
                  foregroundColor: SessionsTheme.forestGreen,
                ),
                child: const Text(
                  'Change',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // How scheduling works
        Container(
          key: const ValueKey('appointment_schedule_note'),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: SessionsTheme.warmWhite,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: SessionsTheme.cardBorder),
          ),
          child: const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.event_available_outlined,
                color: SessionsTheme.forestGreen,
                size: 22,
              ),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'You don\'t pick a time. Your specialist reviews the '
                  'request and schedules the date and time. It will appear '
                  'under Scheduled in My appointments once accepted.',
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.35,
                    color: SessionsTheme.darkGreenText,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        const Text(
          'Consultation details',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: SessionsTheme.darkGreenText,
          ),
        ),
        const SizedBox(height: 14),

        _label('Focus / title *'),
        TextField(
          key: const ValueKey('appointment_title_field'),
          controller: _titleCtrl,
          enabled: !_isSubmitting,
          textInputAction: TextInputAction.next,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 14.5,
            color: SessionsTheme.darkGreenText,
          ),
          decoration: _fieldDecoration(
            'e.g. Diet Plan Review, Weight Loss Consultation',
          ),
        ),
        const SizedBox(height: 16),

        _label('Session type'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final type in appointmentSessionTypes)
              ChoiceChip(
                label: Text(type),
                selected: _sessionType == type,
                onSelected: _isSubmitting
                    ? null
                    : (_) => setState(() => _sessionType = type),
                showCheckmark: false,
                selectedColor: SessionsTheme.forestGreen,
                backgroundColor: SessionsTheme.warmWhite,
                side: BorderSide(
                  color: _sessionType == type
                      ? SessionsTheme.forestGreen
                      : SessionsTheme.sageBorder,
                ),
                labelStyle: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13.5,
                  color: _sessionType == type
                      ? Colors.white
                      : SessionsTheme.darkGreenText,
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),

        _label('Focus notes / goals'),
        TextField(
          key: const ValueKey('appointment_notes_field'),
          controller: _notesCtrl,
          enabled: !_isSubmitting,
          minLines: 3,
          maxLines: 5,
          textCapitalization: TextCapitalization.sentences,
          style: const TextStyle(
            fontWeight: FontWeight.w500,
            fontSize: 14.5,
            color: SessionsTheme.darkGreenText,
          ),
          decoration: _fieldDecoration(
            'Add any specific questions, issues, or details…',
          ),
        ),

        if (_submitError.isNotEmpty) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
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
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _submitError,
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
        ],
        const SizedBox(height: 22),

        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _isSubmitting
                    ? null
                    : () => Navigator.of(context).pop(),
                style: OutlinedButton.styleFrom(
                  foregroundColor: SessionsTheme.darkGreenText,
                  side: const BorderSide(color: SessionsTheme.sageBorder),
                  minimumSize: const Size(0, 50),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Text(
                  'Cancel',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton(
                key: const ValueKey('appointment_submit_button'),
                onPressed: canSubmit ? _submitRequest : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: SessionsTheme.forestGreen,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: SessionsTheme.disabledButtonBg,
                  disabledForegroundColor: Colors.white,
                  elevation: 0,
                  minimumSize: const Size(0, 50),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _isSubmitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Text(
                        'Submit request',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
