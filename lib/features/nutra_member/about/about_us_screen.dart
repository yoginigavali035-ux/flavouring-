import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/org_features_service.dart';
import '../member_navigation.dart';
import '../sessions/book_appointment_screen.dart';

typedef OrgProfileFetcher = Future<Map<String, dynamic>?> Function();
typedef MemberAccessChecker = Future<OrgFeatureAccess> Function();

class AboutUsScreen extends StatefulWidget {
  final OrgProfileFetcher? onFetchOrgProfile;
  final MemberAccessChecker? onCheckAccess;
  final WidgetBuilder? bookAppointmentBuilder;
  final bool? canBookAppointmentsOverride;

  const AboutUsScreen({
    super.key,
    this.onFetchOrgProfile,
    this.onCheckAccess,
    this.bookAppointmentBuilder,
    this.canBookAppointmentsOverride,
  });

  @override
  State<AboutUsScreen> createState() => _AboutUsScreenState();
}

class _AboutUsScreenState extends State<AboutUsScreen> {
  static const Color _forestGreen = Color(BrandHex.primary);
  static const Color _warmIvory = Color(0xFFF7F7F2);
  static const Color _headingInk = Color(BrandHex.ink);
  static const Color _bodyInk = Color(0xFF33473C);
  static const Color _mutedInk = Color(BrandHex.inkSubtle);
  static const Color _cardBorder = Color(BrandHex.tint3);
  static const Color _paleSage = Color(BrandHex.tint1);
  static const Color _paleSageBorder = Color(BrandHex.tint2);
  static const Color _sageIconTile = Color(BrandHex.tint6);
  static const Color _softDivider = Color(BrandHex.tint5);

  bool _isLoading = true;
  String? _error;
  Map<String, dynamic>? _published;
  List<Map<String, dynamic>> _gallery = [];
  int? _expandedFaqIndex;
  bool _canBookAppointments = true;
  String? _bookingRestrictionMessage;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData({bool forceRefresh = false}) async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });

    await Future.wait([
      _fetchOrgProfile(),
      _loadBookingPermission(forceRefresh: forceRefresh),
    ]);

    if (mounted) {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _loadBookingPermission({bool forceRefresh = false}) async {
    if (widget.canBookAppointmentsOverride != null) {
      _canBookAppointments = widget.canBookAppointmentsOverride!;
      _bookingRestrictionMessage = _canBookAppointments
          ? null
          : 'Appointment booking is currently restricted for your account.';
      return;
    }

    try {
      final access = await (widget.onCheckAccess?.call() ??
          OrgFeaturesService.getMemberAccess(forceRefresh: forceRefresh));
      if (!mounted) return;
      _canBookAppointments = !access.selfServiceLocked;
      _bookingRestrictionMessage = access.selfServiceLocked
          ? 'Your trial period has ended. Activate a plan to book an appointment.'
          : null;
    } catch (_) {
      // Do not falsely lock booking if the optional feature-access call fails.
      _canBookAppointments = true;
      _bookingRestrictionMessage = null;
    }
  }

  Future<void> _fetchOrgProfile() async {
    try {
      Map<String, dynamic>? body;
      if (widget.onFetchOrgProfile != null) {
        body = await widget.onFetchOrgProfile!();
      } else {
        final res = await ApiService.get(ApiConstants.nutraOrgProfile);
        if (res.data is Map) {
          body = Map<String, dynamic>.from(res.data as Map);
        }
      }

      if (!mounted) return;

      if (body == null || body['success'] == false) {
        _error = body?['message']?.toString() ??
            'Failed to load clinic information.';
        _published = null;
        _gallery = [];
        return;
      }

      final bool isPublished = body['isPublished'] == true;
      final rawPublished = body['published'];
      final rawGallery = body['gallery'];

      if (isPublished && rawPublished is Map) {
        _published = Map<String, dynamic>.from(rawPublished);
        _gallery = rawGallery is List
            ? rawGallery
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .where(
                  (e) => _fullMediaUrl(e['filePath']?.toString()).isNotEmpty,
                )
                .toList()
            : [];
        final faqs = _activeList(_published!['faqs']);
        if (_expandedFaqIndex == null && faqs.isNotEmpty) {
          final bookingIdx = faqs.indexWhere(
            (f) => _isBookingFaq((f['question'] ?? '').toString()),
          );
          _expandedFaqIndex = bookingIdx >= 0 ? bookingIdx : 0;
        } else if (_expandedFaqIndex != null &&
            _expandedFaqIndex! >= faqs.length) {
          _expandedFaqIndex = faqs.isNotEmpty ? 0 : null;
        }
      } else {
        _published = null;
        _gallery = [];
      }
    } catch (_) {
      if (mounted) {
        _error = 'Unable to load clinic details. Pull to refresh.';
        _published = null;
        _gallery = [];
      }
    }
  }

  String _fullMediaUrl(String? raw) {
    final s = (raw ?? '').trim();
    if (s.isEmpty) return '';
    if (s.startsWith('http://') || s.startsWith('https://')) return s;
    final clean = s.startsWith('/') ? s : '/$s';
    return '${ApiConstants.imageBaseUrl}$clean';
  }

  String _formatTime12h(String? raw) {
    final s = (raw ?? '').trim();
    if (s.isEmpty) return '';
    final lower = s.toLowerCase();
    if (lower.contains('am') || lower.contains('pm')) {
      return s.replaceFirst(RegExp(r'^0(?=[1-9]:)'), '');
    }
    final parts = s.split(':');
    if (parts.length < 2) return s;
    final hourParsed = int.tryParse(parts[0]);
    if (hourParsed == null) return s;
    final ampm = hourParsed >= 12 ? 'PM' : 'AM';
    var h = hourParsed % 12;
    if (h == 0) h = 12;
    return '$h:${parts[1]} $ampm';
  }

  String _stripHtml(String raw) {
    return raw
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'</p>|</div>|</li>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
  }

  List<Map<String, dynamic>> _activeList(dynamic raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .where((e) => e['isActive'] != false)
        .toList();
  }

  IconData _mapLucideIcon(String? name, IconData fallback) {
    switch (name) {
      case 'Leaf':
        return Icons.restaurant_outlined;
      case 'Dumbbell':
        return Icons.fitness_center_rounded;
      case 'Heart':
        return Icons.favorite_border_rounded;
      case 'Users':
        return Icons.groups_rounded;
      case 'Award':
        return Icons.emoji_events_outlined;
      case 'TrendingUp':
        return Icons.trending_up_rounded;
      case 'HelpCircle':
        return Icons.help_outline_rounded;
      case 'MessageSquare':
        return Icons.chat_bubble_outline_rounded;
      case 'Compass':
        return Icons.explore_outlined;
      default:
        return fallback;
    }
  }

  String _serviceDisplayTitle(String raw) {
    final normalized = raw.trim().toLowerCase();
    if (normalized == 'personalized nutrition plans' ||
        normalized == 'personalized meal plans') {
      return 'Personalized meal plans';
    }
    if (normalized == 'professional trainer assistance' ||
        normalized == 'one-on-one coaching' ||
        normalized == '1-on-1 coaching') {
      return 'One-on-one coaching';
    }
    return raw.trim();
  }

  String _serviceDisplayDescription(String rawDesc, String displayTitle) {
    final clean = rawDesc.trim();
    if (displayTitle == 'Personalized meal plans' &&
        (clean.isEmpty ||
            clean.toLowerCase() ==
                'custom-tailored meal plans curated by expert nutritionists.')) {
      return 'Meals tailored to your routine and goals.';
    }
    if (displayTitle == 'One-on-one coaching' &&
        (clean.isEmpty ||
            clean.toLowerCase() ==
                'one-on-one personal coaching and workout design.')) {
      return 'A trainer helps you plan your workouts.';
    }
    return clean;
  }

  IconData _serviceIcon(Map<String, dynamic> srv, String displayTitle) {
    if (displayTitle == 'Personalized meal plans') {
      return Icons.restaurant_outlined;
    }
    if (displayTitle == 'One-on-one coaching') {
      return Icons.fitness_center_rounded;
    }
    return _mapLucideIcon(srv['icon']?.toString(), Icons.eco_outlined);
  }

  String _statDisplayLabel(String rawLabel) {
    final lower = rawLabel.trim().toLowerCase();
    if (lower == 'happy members' || lower == 'members') {
      return 'Members';
    }
    if (lower == 'expert coaches' || lower == 'coaches') {
      return 'Coaches';
    }
    return rawLabel.trim();
  }

  String _valueDisplayTitle(String rawTitle) {
    final lower = rawTitle.trim().toLowerCase();
    if (lower == 'customer centricity' ||
        lower == 'your goals come first' ||
        lower.contains('customer')) {
      return 'Your goals come first';
    }
    return rawTitle.trim();
  }

  String _valueDisplayDescription(String rawDesc, String displayTitle) {
    final clean = rawDesc.trim();
    if (displayTitle == 'Your goals come first' &&
        (clean.isEmpty ||
            clean.toLowerCase() ==
                'we put your health and goals at the absolute center of our choices.')) {
      return 'We listen to what matters to you and plan your care around it.';
    }
    return clean;
  }

  bool _isBookingFaq(String question) {
    final q = question.trim().toLowerCase();
    return q.contains('book') && (q.contains('session') || q.contains('appointment'));
  }

  String _faqDisplayAnswer(String rawAnswer, {required bool isBooking}) {
    final clean = rawAnswer.trim();
    if (isBooking &&
        (clean.isEmpty ||
            clean.toLowerCase() ==
                'go to the sessions tab and click on book appointment.')) {
      return 'Open My Sessions and tap Book Appointment to choose a specialist and time.';
    }
    return clean;
  }

  Future<void> _openClinicGallery() async {
    if (_gallery.isEmpty) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => _ClinicGalleryScreen(
          images: _gallery
              .map(
                (item) => _GalleryPhoto(
                  url: _fullMediaUrl(item['filePath']?.toString()),
                  caption: (item['caption'] ?? item['title'] ?? '')
                      .toString()
                      .trim(),
                ),
              )
              .where((photo) => photo.url.isNotEmpty)
              .toList(),
        ),
      ),
    );
  }

  Future<void> _openBookAppointment() async {
    if (!_canBookAppointments) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: const Color(0xFFB42318),
            content: Text(
              _bookingRestrictionMessage ??
                  'Appointment booking is not available for your account.',
            ),
          ),
        );
      return;
    }

    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (ctx) =>
            widget.bookAppointmentBuilder?.call(ctx) ??
            const BookAppointmentScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _warmIvory,
      drawer: const NutraMemberDrawer(currentRoute: 'AboutUs'),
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
        title: const Text(
          'About Us',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 19,
            letterSpacing: -0.2,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
            tooltip: 'Refresh',
            onPressed: () => _loadData(forceRefresh: true),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: _forestGreen),
            )
          : RefreshIndicator(
              onRefresh: () => _loadData(forceRefresh: true),
              color: _forestGreen,
              backgroundColor: Colors.white,
              child: _error != null
                  ? _buildErrorState()
                  : (_published == null
                      ? _buildEmptyState()
                      : _buildPublishedContent()),
            ),
    );
  }

  Widget _buildErrorState() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(20),
      children: [
        const SizedBox(height: 48),
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _cardBorder),
          ),
          child: Column(
            children: [
              const Icon(
                Icons.error_outline_rounded,
                size: 44,
                color: Color(0xFFB91C1C),
              ),
              const SizedBox(height: 12),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: _headingInk,
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => _loadData(forceRefresh: true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _forestGreen,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  minimumSize: const Size(120, 46),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  'Retry',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyState() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(20),
      children: [
        const SizedBox(height: 48),
        Container(
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _cardBorder),
          ),
          child: const Column(
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 44,
                color: _forestGreen,
              ),
              SizedBox(height: 14),
              Text(
                'Profile Not Available',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: _headingInk,
                ),
              ),
              SizedBox(height: 6),
              Text(
                'The clinic has not published their profile details yet. Please check back later.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  color: _mutedInk,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPublishedContent() {
    final data = _published!;
    final settings = data['sectionSettings'] is Map
        ? Map<String, dynamic>.from(data['sectionSettings'] as Map)
        : <String, dynamic>{};

    final rawName = (data['companyName'] ?? '').toString().trim();
    final companyName = rawName.isNotEmpty ? rawName : Brand.appName;
    final tagline = (data['tagline'] ?? '').toString().trim();
    final introRaw = _stripHtml((data['description'] ?? '').toString());
    final intro = (settings['description'] != false && introRaw.isNotEmpty)
        ? introRaw
        : tagline;
    final logoUrl = _fullMediaUrl(data['logoUrl']?.toString());
    final openingTime = _formatTime12h(data['openingTime']?.toString());
    final closingTime = _formatTime12h(data['closingTime']?.toString());

    final stats = _activeList(data['statistics']);
    final services = _activeList(data['services']);
    final coreValues = _activeList(data['coreValues']);
    final faqs = _activeList(data['faqs']);

    final hasHours = openingTime.isNotEmpty || closingTime.isNotEmpty;
    final hoursText = openingTime.isNotEmpty && closingTime.isNotEmpty
        ? '$openingTime – $closingTime'
        : (openingTime.isNotEmpty ? openingTime : closingTime);

    final showStats = settings['statistics'] != false && stats.isNotEmpty;
    final showServices = settings['services'] != false && services.isNotEmpty;
    final showValues = settings['coreValues'] != false && coreValues.isNotEmpty;
    final showGallery = settings['gallery'] != false && _gallery.isNotEmpty;
    final showFaqs = settings['faqs'] != false && faqs.isNotEmpty;

    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
        // 1. Clinic Header & Hours Card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: _paleSage,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _paleSageBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 82,
                    height: 82,
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: _paleSageBorder),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: logoUrl.isNotEmpty
                        ? Image.network(
                            logoUrl,
                            fit: BoxFit.contain,
                            errorBuilder: (_, _, _) => const Icon(
                              Icons.spa_outlined,
                              color: _forestGreen,
                              size: 34,
                            ),
                          )
                        : const Icon(
                            Icons.spa_outlined,
                            color: _forestGreen,
                            size: 34,
                          ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          companyName,
                          style: const TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                            color: _headingInk,
                            height: 1.2,
                            letterSpacing: -0.3,
                          ),
                        ),
                        if (intro.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            intro,
                            style: const TextStyle(
                              fontSize: 13.5,
                              color: _bodyInk,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              if (hasHours) ...[
                const SizedBox(height: 14),
                const Divider(height: 1, color: Color(BrandHex.tint8)),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        Icon(
                          Icons.access_time_rounded,
                          size: 18,
                          color: _headingInk,
                        ),
                        SizedBox(width: 8),
                        Text(
                          'Clinic hours',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: _bodyInk,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      hoursText,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: _headingInk,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),

        // Statistics side by side (Members / Coaches)
        if (showStats) ...[
          const SizedBox(height: 14),
          for (int i = 0; i < stats.length; i += 2) ...[
            if (i > 0) const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: _cardBorder),
              ),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: _buildStatCell(stats[i])),
                    if (i + 1 < stats.length) ...[
                      Container(
                        width: 1,
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        color: _cardBorder,
                      ),
                      Expanded(child: _buildStatCell(stats[i + 1])),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ],

        // 2. How we help (Services)
        if (showServices) ...[
          const SizedBox(height: 22),
          _sectionHeader('How we help'),
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _cardBorder),
            ),
            child: Column(
              children: List.generate(services.length, (idx) {
                final srv = services[idx];
                final title = _serviceDisplayTitle(
                  (srv['title'] ?? '').toString(),
                );
                final desc = _serviceDisplayDescription(
                  (srv['description'] ?? '').toString(),
                  title,
                );
                final icon = _serviceIcon(srv, title);

                return Column(
                  children: [
                    if (idx > 0)
                      const Divider(height: 1, color: _softDivider),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: _paleSage,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(icon, color: _forestGreen, size: 22),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  style: const TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w800,
                                    color: _headingInk,
                                  ),
                                ),
                                if (desc.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    desc,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      color: _mutedInk,
                                      height: 1.4,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              }),
            ),
          ),
        ],

        // 3. Our approach (Values + Gallery row)
        if (showValues || showGallery) ...[
          const SizedBox(height: 22),
          _sectionHeader('Our approach'),
          const SizedBox(height: 12),
          if (showValues)
            for (final val in coreValues) ...[
              Builder(
                builder: (_) {
                  final title = _valueDisplayTitle(
                    (val['title'] ?? '').toString(),
                  );
                  final desc = _valueDisplayDescription(
                    (val['description'] ?? '').toString(),
                    title,
                  );
                  final icon = _mapLucideIcon(
                    val['icon']?.toString(),
                    Icons.favorite_border_rounded,
                  );
                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: _paleSage,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: _paleSageBorder),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: _sageIconTile,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(icon, color: _forestGreen, size: 22),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                style: const TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                  color: _headingInk,
                                ),
                              ),
                              if (desc.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  desc,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    color: _bodyInk,
                                    height: 1.4,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          if (showGallery)
            Material(
              color: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: const BorderSide(color: _cardBorder),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: _openClinicGallery,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: _paleSage,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.photo_library_outlined,
                          color: _forestGreen,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 14),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Clinic gallery',
                              style: TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w800,
                                color: _headingInk,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'View photos',
                              style: TextStyle(
                                fontSize: 13.5,
                                color: _mutedInk,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: _headingInk,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],

        // 4. Common questions (FAQs + Booking action)
        if (showFaqs) ...[
          const SizedBox(height: 22),
          _sectionHeader('Common questions'),
          const SizedBox(height: 12),
          for (int i = 0; i < faqs.length; i++) ...[
            Builder(
              builder: (_) {
                final question = (faqs[i]['question'] ?? '').toString().trim();
                final isBooking = _isBookingFaq(question);
                final answer = _faqDisplayAnswer(
                  (faqs[i]['answer'] ?? '').toString(),
                  isBooking: isBooking,
                );
                final isExpanded = _expandedFaqIndex == i;

                return Container(
                  margin: EdgeInsets.only(bottom: i == faqs.length - 1 ? 0 : 10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: _cardBorder),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      InkWell(
                        onTap: () => setState(() {
                          _expandedFaqIndex = isExpanded ? null : i;
                        }),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  question,
                                  style: const TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w800,
                                    color: _headingInk,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Icon(
                                isExpanded
                                    ? Icons.keyboard_arrow_up_rounded
                                    : Icons.keyboard_arrow_down_rounded,
                                color: _headingInk,
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (isExpanded) ...[
                        const Divider(height: 1, color: _softDivider),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                answer,
                                style: const TextStyle(
                                  fontSize: 14,
                                  color: _bodyInk,
                                  height: 1.45,
                                ),
                              ),
                              if (isBooking) ...[
                                const SizedBox(height: 14),
                                if (_canBookAppointments)
                                  ElevatedButton.icon(
                                    onPressed: _openBookAppointment,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: _forestGreen,
                                      foregroundColor: Colors.white,
                                      elevation: 0,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 13,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                    icon: const Icon(
                                      Icons.calendar_today_outlined,
                                      size: 18,
                                    ),
                                    label: const Text(
                                      'Book Appointment',
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  )
                                else
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: _warmIvory,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: _cardBorder),
                                    ),
                                    child: Text(
                                      _bookingRestrictionMessage ??
                                          'Appointment booking is not available for your current account.',
                                      style: const TextStyle(
                                        fontSize: 13,
                                        color: _mutedInk,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ],
        ],
      ],
    ),
    );
  }

  Widget _buildStatCell(Map<String, dynamic> stat) {
    final label = _statDisplayLabel((stat['label'] ?? '').toString());
    final value = (stat['value'] ?? '').toString().trim();
    final icon = _mapLucideIcon(
      stat['icon']?.toString(),
      label == 'Members' ? Icons.groups_rounded : Icons.emoji_events_outlined,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: _forestGreen, size: 24),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w800,
                color: _headingInk,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: _mutedInk,
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionHeader(String title) {
    return Row(
      children: [
        Container(
          width: 3.5,
          height: 20,
          decoration: BoxDecoration(
            color: _forestGreen,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: _headingInk,
              letterSpacing: -0.2,
            ),
          ),
        ),
      ],
    );
  }
}

class _GalleryPhoto {
  final String url;
  final String caption;

  const _GalleryPhoto({required this.url, required this.caption});
}

class _ClinicGalleryScreen extends StatelessWidget {
  final List<_GalleryPhoto> images;

  const _ClinicGalleryScreen({required this.images});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F7F2),
      appBar: AppBar(
        backgroundColor: const Color(BrandHex.primary),
        foregroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
          tooltip: 'Back',
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text(
          'Clinic gallery',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 19,
          ),
        ),
      ),
      body: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: images.length,
        separatorBuilder: (_, _) => const SizedBox(height: 14),
        itemBuilder: (_, index) {
          final photo = images[index];
          return Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(BrandHex.tint3)),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AspectRatio(
                  aspectRatio: 16 / 10,
                  child: Image.network(
                    photo.url,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => Container(
                      color: const Color(BrandHex.tint1),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.photo_outlined,
                        color: Color(BrandHex.primary),
                        size: 36,
                      ),
                    ),
                  ),
                ),
                if (photo.caption.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Text(
                      photo.caption,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Color(BrandHex.ink),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
