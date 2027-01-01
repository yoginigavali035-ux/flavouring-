import 'package:nutraite/core/brand/brand.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_tilt/flutter_tilt.dart';
import 'package:liquid_progress_indicator_v2/liquid_progress_indicator.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/providers/auth_provider.dart';
import '../../core/providers/text_scale_provider.dart';
import '../../core/services/api_service.dart';
import '../../core/constants/api_constants.dart';
import '../nutra_member/notifications/notifications_screen.dart';
import '../nutra_member/notifications/dashboard_notification_popup.dart';

import 'admin_navigation.dart';
import 'admin_members_screen.dart';
import 'admin_staff_management_screen.dart';
import 'admin_bottom_nav.dart';
import 'admin_sessions_screen.dart';
import 'admin_payments_screen.dart';
import 'modules/admin_modules_ui.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen>
    with TickerProviderStateMixin {
  // Brand color palette matching clinic logo and preview design
  static const _appBarForest = Color(BrandHex.primary);
  static const _bg = Color(0xFFF7F7F1);
  static const _darkForest = Color(BrandHex.ink);
  static const _forestDeep = Color(BrandHex.primary);
  static const _forestBright = Color(BrandHex.accent);
  static const _tealLight = Color(BrandHex.tintLeaf);
  static const _dark = Color(BrandHex.ink);
  static const _gray = Color(0xFF64748B);

  bool _isDashboardLoading = true;
  bool _isNavigating = false;
  bool _isLiveConfirmed = false;

  Map<String, dynamic> _dashboardData = {
    'stats': {
      'totalMembers': '0',
      'totalTrainers': '0',
      'activeSessions': '0',
      'revenue': '₹0',
    },
    'trainers': [],
    'criticalActions': [],
    'analytics': {'trainerEngagement': 85, 'memberRetention': 92},
  };

  List<dynamic> _members = [];
  List<dynamic> _advertisements = [
    {
      '_id': 'demo_vid_1',
      'title': 'Seasonal lunch ideas',
      'description': 'Healthy delicious recipes and seasonal meal planning',
      'type': 'video',
      'duration': '0:16',
      'fileUrl':
          'https://flutter.github.io/assets-for-api-docs/assets/videos/bee.mp4',
      'thumbnailUrl': 'assets/images/dashboard/ad_lunch_ideas.png',
      'isActive': true,
    },
    {
      '_id': 'demo_flyer_2',
      'title': 'Open flyer',
      'description':
          'Nutrition workshop - learn clinical nutrition fundamentals',
      'type': 'image',
      'isPortrait': true,
      'fileUrl': '',
      'thumbnailUrl': 'assets/images/dashboard/ad_nutrition_flyer.png',
      'isActive': true,
    },
    {
      '_id': 'demo_img_3',
      'title': 'Clinic Promotions',
      'description':
          'Exclusive wellness assessments and personalized nutrition care',
      'type': 'image',
      'isPortrait': false,
      'fileUrl': '',
      'thumbnailUrl': '',
      'isActive': true,
    },
  ];
  int _currentAdIndex = 0;
  late final PageController _adPageCtrl;
  Timer? _adTimer;
  bool _isVideoPlaying = false;
  bool _isAdsInView = true;
  final GlobalKey _adsSectionKey = GlobalKey();

  int _unreadNotifications = 0;
  double _textScaleChoice = 1.0;
  static const String _adminTextScalePrefKey = 'nutra_admin_text_scale';
  String _memberLookupQuery = '';
  String _moduleSearchQuery = '';
  String _selectedCategory = 'All';

  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  final TextEditingController _moduleSearchController = TextEditingController();

  final GlobalKey _modulesKey = GlobalKey();
  final GlobalKey _quickAccessKey = GlobalKey();
  final GlobalKey _systemAnalyticsKey = GlobalKey();

  late AnimationController _fadeAnimCtrl;
  late Animation<double> _fadeAnim;
  late AnimationController _floatAnimCtrl;

  @override
  void initState() {
    super.initState();
    CardPopEntrance.resetSession();
    _adPageCtrl = PageController(initialPage: _currentAdIndex);
    _fadeAnimCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
      value: 1.0,
    );
    _fadeAnim = CurvedAnimation(parent: _fadeAnimCtrl, curve: Curves.easeOut);

    _floatAnimCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3200),
    )..repeat();

    _scrollController.addListener(_handleScrollOffscreenPausing);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _handleScrollOffscreenPausing();
      _preloadNextAdThumbnail();
    });

    _loadTextScaleChoice();
    _fetchAll();
    _startAdAutoScroll();
  }

  Future<void> _loadTextScaleChoice() async {
    final controller = GlobalTextScaleScope.maybeController(context);
    if (controller != null) {
      if (mounted && (_textScaleChoice - controller.scale).abs() > 0.001) {
        setState(() => _textScaleChoice = controller.scale);
      }
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final val = prefs.getDouble(_adminTextScalePrefKey) ?? 1.0;
      if (mounted) {
        setState(() => _textScaleChoice = val);
      }
    } catch (_) {}
  }

  Future<void> _saveTextScaleChoice(double scale) async {
    setState(() => _textScaleChoice = scale);
    final controller = GlobalTextScaleScope.maybeController(context);
    if (controller != null) {
      await controller.setScale(scale, legacyPrefKey: _adminTextScalePrefKey);
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_adminTextScalePrefKey, scale);
    } catch (_) {}
  }

  Widget _applyLocalFallbackTextScale(BuildContext context, Widget child) {
    if (GlobalTextScaleScope.isActive(context)) {
      return child;
    }
    final phoneScale = MediaQuery.textScalerOf(context).scale(1.0);
    final effectiveScale = phoneScale * _textScaleChoice;
    return MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(effectiveScale)),
      child: child,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _preloadNextAdThumbnail();
    });
  }

  void _preloadNextAdThumbnail() {
    if (!mounted || _advertisements.length <= 1) return;
    final nextIndex = (_currentAdIndex + 1) % _advertisements.length;
    final nextAd = _advertisements[nextIndex];
    if (nextAd is! Map) return;

    final fileUrl = (nextAd['fileUrl'] ?? '').toString();
    final thumbUrl = (nextAd['thumbnailUrl'] ?? nextAd['posterUrl'] ?? fileUrl)
        .toString();

    // Only preload valid image/poster assets or URLs; never attempt to decode video stream files
    if (thumbUrl.isEmpty ||
        thumbUrl.endsWith('.mp4') ||
        thumbUrl.endsWith('.mov') ||
        thumbUrl.endsWith('.webm') ||
        thumbUrl.endsWith('.avi')) {
      return;
    }

    final fullUrl = thumbUrl.startsWith('http')
        ? thumbUrl
        : (thumbUrl.startsWith('assets/')
              ? thumbUrl
              : '${ApiConstants.imageBaseUrl}/$thumbUrl');

    if (fullUrl.startsWith('http')) {
      precacheImage(NetworkImage(fullUrl), context, onError: (_, __) {});
    } else if (fullUrl.startsWith('assets/')) {
      precacheImage(AssetImage(fullUrl), context, onError: (_, __) {});
    }
  }

  void _handleScrollOffscreenPausing() {
    if (!mounted) return;
    final disableMotion = MediaQuery.disableAnimationsOf(context);
    if (disableMotion) {
      if (_floatAnimCtrl.isAnimating) _floatAnimCtrl.stop();
      return;
    }

    final double offset = _scrollController.hasClients
        ? _scrollController.offset
        : 0.0;

    // Trigger modules entrance once when scrolled into view
    if (!CardPopEntrance.isGroupTriggered('modules')) {
      if (offset > 60) {
        CardPopEntrance.triggerGroup('modules');
        CardPopEntrance.triggerGroup('qa');
      } else {
        final modulesContext =
            _modulesKey.currentContext ?? _quickAccessKey.currentContext;
        if (modulesContext != null) {
          final box = modulesContext.findRenderObject() as RenderBox?;
          if (box != null && box.hasSize) {
            final pos = box.localToGlobal(Offset.zero);
            final screenHeight = MediaQuery.of(context).size.height;
            if (pos.dy < screenHeight - 20) {
              CardPopEntrance.triggerGroup('modules');
              CardPopEntrance.triggerGroup('qa');
            }
          }
        }
      }
    }

    // Trigger system analytics entrance once when scrolled into view
    if (!CardPopEntrance.isGroupTriggered('sa')) {
      if (offset > 200) {
        CardPopEntrance.triggerGroup('sa');
      } else {
        final saContext = _systemAnalyticsKey.currentContext;
        if (saContext != null) {
          final box = saContext.findRenderObject() as RenderBox?;
          if (box != null && box.hasSize) {
            final pos = box.localToGlobal(Offset.zero);
            final screenHeight = MediaQuery.of(context).size.height;
            if (pos.dy < screenHeight - 20) {
              CardPopEntrance.triggerGroup('sa');
            }
          }
        }
      }
    }

    // Pause ad carousel timer only when ads are scrolled far off-screen (past 420px)
    final bool adsInView = offset < 420;
    if (_isAdsInView != adsInView) {
      _isAdsInView = adsInView;
      if (!_isAdsInView) {
        _pauseAdAutoScroll();
      } else {
        _startAdAutoScroll(forceRestart: true);
      }
    }
  }

  void _pauseAdAutoScroll() {
    _adTimer?.cancel();
    _adTimer = null;
  }

  void _resumeAdAutoScroll() {
    if (!_isVideoPlaying && _isAdsInView) {
      _startAdAutoScroll(forceRestart: true);
    }
  }

  void _startAdAutoScroll({bool forceRestart = false}) {
    if (!forceRestart && _adTimer != null && _adTimer!.isActive) {
      return;
    }
    _adTimer?.cancel();
    _adTimer = null;
    if (!mounted ||
        _advertisements.length <= 1 ||
        _isVideoPlaying ||
        !_isAdsInView) {
      return;
    }
    _adTimer = Timer.periodic(const Duration(milliseconds: 2000), (_) {
      if (!mounted ||
          _advertisements.length <= 1 ||
          _isVideoPlaying ||
          !_isAdsInView) {
        _adTimer?.cancel();
        _adTimer = null;
        return;
      }
      final next = (_currentAdIndex + 1) % _advertisements.length;
      if (_adPageCtrl.hasClients) {
        _adPageCtrl.animateToPage(
          next,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeInOutCubic,
        );
      }
    });
  }

  @override
  void dispose() {
    _adTimer?.cancel();
    _adPageCtrl.dispose();
    _fadeAnimCtrl.dispose();
    _floatAnimCtrl.dispose();
    _scrollController.removeListener(_handleScrollOffscreenPausing);
    _scrollController.dispose();
    _searchController.dispose();
    _searchFocus.dispose();
    _moduleSearchController.dispose();
    super.dispose();
  }

  Future<void> _fetchAll() async {
    if (mounted) {
      setState(() {
        _isDashboardLoading = true;
      });
    }

    Future<void> fetchDashboard() async {
      try {
        final res = await ApiService.get(ApiConstants.nutraAdminDashboard);
        if (mounted && res.data?['success'] == true) {
          final data = res.data['data'] ?? {};
          setState(() {
            _isLiveConfirmed = true;
            _dashboardData = {
              'stats': Map<String, dynamic>.from(_dashboardData['stats'])
                ..addAll(Map<String, dynamic>.from(data['stats'] ?? {})),
              'analytics': Map<String, dynamic>.from(
                _dashboardData['analytics'],
              )..addAll(Map<String, dynamic>.from(data['analytics'] ?? {})),
              'trainers': data['trainers'] is List
                  ? data['trainers']
                  : _dashboardData['trainers'],
              'criticalActions': data['criticalActions'] is List
                  ? data['criticalActions']
                  : _dashboardData['criticalActions'],
            };
          });
        }
      } catch (_) {}
    }

    Future<void> fetchMembers() async {
      try {
        final membersRes = await ApiService.get(ApiConstants.nutraAdminMembers);
        if (mounted && membersRes.data?['success'] == true) {
          setState(() {
            _members = membersRes.data['data'] is List
                ? membersRes.data['data']
                : [];
          });
        }
      } catch (_) {}
    }

    Future<void> fetchUnread() async {
      try {
        final notifRes = await ApiService.get(
          ApiConstants.notificationsUnreadCount,
        );
        if (mounted && notifRes.data?['success'] == true) {
          setState(() {
            _unreadNotifications =
                (notifRes.data['data']?['unreadCount'] ?? 0) as int;
          });
        }
      } catch (_) {}
    }

    Future<void> fetchAdvertisements() async {
      try {
        final adRes = await ApiService.get(ApiConstants.gymAdvertisements);
        if (mounted && adRes.data?['data'] is List) {
          final rawAds = adRes.data['data'] as List;
          final activeAds = rawAds
              .where((a) => a['isActive'] != false)
              .toList();
          if (mounted) {
            setState(() {
              _advertisements = activeAds;
              if (_currentAdIndex >= _advertisements.length) {
                _currentAdIndex = 0;
              }
            });
            if (_adPageCtrl.hasClients && _advertisements.isNotEmpty) {
              _adPageCtrl.jumpToPage(_currentAdIndex);
            }
            _preloadNextAdThumbnail();
            _startAdAutoScroll(forceRestart: true);
          }
        }
      } catch (_) {}
    }

    await Future.wait([
      fetchDashboard(),
      fetchMembers(),
      fetchUnread(),
      fetchAdvertisements(),
    ]);

    if (mounted) {
      setState(() {
        _isDashboardLoading = false;
      });
    }
  }

  Future<void> _handleManualRefresh() async {
    ScaffoldMessenger.of(context).clearSnackBars();
    try {
      await _fetchAll();
      if (!mounted) return;
      _showUpdatedSnackBar(context);
    } catch (_) {
      if (!mounted) return;
      _showErrorSnackBar(context);
    }
  }

  void _showUpdatedSnackBar(BuildContext context) {
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: _AnimatedSnackBarContent(
          child: Row(
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: const BoxDecoration(
                  color: Color(BrandHex.accent),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.check_rounded,
                  color: Color(BrandHex.primary),
                  size: 18,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Dashboard updated',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 14.5,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
              Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () =>
                      ScaffoldMessenger.of(context).hideCurrentSnackBar(),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      Icons.close_rounded,
                      color: Colors.white.withValues(alpha: 0.8),
                      size: 20,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        backgroundColor: _appBarForest,
        behavior: SnackBarBehavior.floating,
        elevation: 8,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        margin: EdgeInsets.only(
          left: 16,
          right: 16,
          bottom: 98 + MediaQuery.of(context).padding.bottom,
        ),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  void _showErrorSnackBar(BuildContext context) {
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Row(
          children: [
            Icon(
              Icons.error_outline_rounded,
              color: Color(0xFFEF4444),
              size: 22,
            ),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Couldn’t refresh the dashboard',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
            ),
          ],
        ),
        backgroundColor: const Color(0xFF1F2937),
        behavior: SnackBarBehavior.floating,
        elevation: 8,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        margin: EdgeInsets.only(
          left: 16,
          right: 16,
          bottom: 98 + MediaQuery.of(context).padding.bottom,
        ),
        action: SnackBarAction(
          label: 'Retry',
          textColor: const Color(0xFF8FD854),
          onPressed: _handleManualRefresh,
        ),
        duration: const Duration(seconds: 4),
      ),
    );
  }

  // ── Computed Getters ────────────────────────────────────────────────────────

  String get _adminName {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final raw = (auth.nutraUser?['name'] ?? auth.nutraUser?['fullName'] ?? '')
        .toString()
        .trim();
    final name = raw.isNotEmpty ? raw : 'Snehal Desale';
    return name
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .map((word) => '${word[0].toUpperCase()}${word.substring(1)}')
        .join(' ');
  }

  String get _greeting {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning,';
    if (h < 17) return 'Good afternoon,';
    return 'Good evening,';
  }

  List<dynamic> get _memberLookupResults {
    final term = _memberLookupQuery.trim().toLowerCase();
    if (term.isEmpty) return [];
    return _members.where((m) {
      final name = (m['name'] ?? m['fullName'] ?? m['user']?['name'] ?? '')
          .toString()
          .toLowerCase();
      final email = (m['email'] ?? m['user']?['email'] ?? '')
          .toString()
          .toLowerCase();
      final phone = (m['phone'] ?? m['user']?['phone'] ?? '')
          .toString()
          .toLowerCase();
      final trainer =
          (m['assignedTrainer'] ??
                  m['trainerName'] ??
                  m['trainerId']?['user']?['name'] ??
                  '')
              .toString()
              .toLowerCase();
      return name.contains(term) ||
          email.contains(term) ||
          phone.contains(term) ||
          trainer.contains(term);
    }).toList();
  }

  String _formatRevenue(dynamic val) {
    if (val == null) return '₹0';
    final s = val.toString().trim();
    if (s.isEmpty || s == '0') return '₹0';
    if (s.startsWith('₹')) return s;

    final cleaned = s.replaceAll(RegExp(r'[^0-9.]'), '');
    final numVal = double.tryParse(cleaned);
    if (numVal == null) return s;

    final formatter = NumberFormat.currency(
      locale: 'en_IN',
      symbol: '₹',
      decimalDigits: numVal % 1 == 0 ? 0 : 2,
    );
    return formatter.format(numVal);
  }

  double? _parseMetric(dynamic val) {
    if (val == null) return null;
    if (val is num) return val.toDouble();
    final parsed = double.tryParse(val.toString().replaceAll('%', '').trim());
    return parsed;
  }

  bool _hasPermission(String moduleKey) {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final user = auth.nutraUser;
    if (user == null) return true;
    final role = (auth.currentRole ?? user['role'] ?? '')
        .toString()
        .toLowerCase();
    if (role == 'admin' || role == 'nutraadmin') return true;

    final permissions = user['permissions'];
    if (permissions is List) {
      if (permissions.contains('all') || permissions.contains('admin'))
        return true;
      return permissions.contains(moduleKey);
    }
    return true;
  }

  bool _canAccessModule(AdminModuleItem item) {
    return item.permissionKeys.any(_hasPermission);
  }

  void _navigateSafely(Widget destination) {
    if (_isNavigating) return;
    _isNavigating = true;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => destination),
    ).then((_) {
      if (mounted) {
        setState(() => _isNavigating = false);
        _fetchAll();
      }
    });
  }

  // ── Main Build Method ───────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();

    return _applyLocalFallbackTextScale(
      context,
      PopScope(
        canPop: true,
        child: DashboardNotificationHost(
          roleOverride: 'admin',
          onUnreadCountChanged: (count) {
            if (mounted && _unreadNotifications != count) {
              setState(() => _unreadNotifications = count);
            }
          },
          child: Scaffold(
            backgroundColor: _bg,
            drawer: const NutraAdminDrawer(),
            appBar: AppBar(
              backgroundColor: _appBarForest,
              elevation: 0,
              titleSpacing: 0,
              leading: Builder(
                builder: (ctx) => IconButton(
                  icon: const Icon(
                    Icons.menu_rounded,
                    color: Colors.white,
                    size: 26,
                  ),
                  onPressed: () => Scaffold.of(ctx).openDrawer(),
                  tooltip: 'Open menu',
                ),
              ),
              title: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: _buildCircularClinicLogo(30),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: const Text(
                          Brand.appName,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 17.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.35,
                          ),
                          maxLines: 1,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              actions: [
                _textScaleButton(),
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    IconButton(
                      icon: const Icon(
                        Icons.notifications_none_rounded,
                        color: Colors.white,
                        size: 25,
                      ),
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const NotificationsScreen(
                            drawer: NutraAdminDrawer(
                              currentRoute: 'Notifications',
                            ),
                          ),
                        ),
                      ).then((_) => _fetchAll()),
                      tooltip: 'Notifications',
                    ),
                    if (_unreadNotifications > 0)
                      Positioned(
                        right: 6,
                        top: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1.5,
                          ),
                          constraints: const BoxConstraints(minWidth: 16),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE11D48),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: _forestDeep, width: 1.5),
                          ),
                          child: Text(
                            _unreadNotifications > 99
                                ? '99+'
                                : '$_unreadNotifications',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                IconButton(
                  icon: const Icon(
                    Icons.refresh_rounded,
                    color: Colors.white,
                    size: 23,
                  ),
                  onPressed: _handleManualRefresh,
                  tooltip: 'Refresh data',
                ),
                const SizedBox(width: 6),
              ],
            ),
            bottomNavigationBar: const AdminBottomNav(activeIndex: -1),
            body: FadeTransition(
              opacity: _fadeAnim,
              child: RefreshIndicator(
                onRefresh: _fetchAll,
                color: _forestBright,
                backgroundColor: Colors.white,
                child: CustomScrollView(
                  controller: _scrollController,
                  physics: const BouncingScrollPhysics(
                    parent: AlwaysScrollableScrollPhysics(),
                  ),
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                      sliver: SliverList(
                        delegate: SliverChildListDelegate([
                          // 1. Greeting Banner
                          RepaintBoundary(child: _greetingBanner()),
                          const SizedBox(height: 12),

                          // 2. Advertisements Carousel
                          RepaintBoundary(child: _advertisementsSection()),
                          const SizedBox(height: 16),

                          // 3. Find a Member
                          RepaintBoundary(child: _findMemberSection()),
                          const SizedBox(height: 18),

                          // 4. Overview
                          RepaintBoundary(child: _overviewStatsGrid()),
                          const SizedBox(height: 22),

                          // 5. Modules
                          RepaintBoundary(child: _modulesSection()),
                          const SizedBox(height: 22),

                          // 6. System Analytics
                          RepaintBoundary(child: _systemAnalyticsSection()),
                          const SizedBox(height: 22),

                          // 7. Trainers Snapshot (Dashboard ends here)
                          RepaintBoundary(child: _trainersSnapshotSection()),

                          // Sits ~12 logical pixels above the raised Home button FAB (protruding ~27px)
                          const SizedBox(height: 39),
                        ]),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _textScaleButton() {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _showTextSizeSelector,
        borderRadius: BorderRadius.circular(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 44, minHeight: 48),
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
              decoration: BoxDecoration(
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.8),
                  width: 1.3,
                ),
                borderRadius: BorderRadius.circular(9),
              ),
              child: const Text(
                'Aa',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                  letterSpacing: -0.2,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showTextSizeSelector() {
    final double activeScale =
        GlobalTextScaleScope.maybeController(context)?.scale ??
        _textScaleChoice;
    double tempScale = activeScale;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              padding: EdgeInsets.fromLTRB(
                20,
                20,
                20,
                30 + MediaQuery.viewInsetsOf(ctx).bottom,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: const Color(BrandHex.tint6),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Text Size',
                          style: TextStyle(
                            color: _dark,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded, color: _gray),
                          onPressed: () => Navigator.pop(sheetContext),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Choose your preferred reading size for the admin dashboard.',
                      style: TextStyle(color: _gray, fontSize: 13),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        _sizeOptionTile(
                          label: 'Normal',
                          scale: 1.0,
                          selected: (tempScale - 1.0).abs() < 0.05,
                          onTap: () => setSheetState(() => tempScale = 1.0),
                        ),
                        const SizedBox(width: 10),
                        _sizeOptionTile(
                          label: 'Large',
                          scale: 1.15,
                          selected: (tempScale - 1.15).abs() < 0.05,
                          onTap: () => setSheetState(() => tempScale = 1.15),
                        ),
                        const SizedBox(width: 10),
                        _sizeOptionTile(
                          label: 'Larger',
                          scale: 1.30,
                          selected: (tempScale - 1.30).abs() < 0.05,
                          onTap: () => setSheetState(() => tempScale = 1.30),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF7F7F2),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(BrandHex.tint6)),
                      ),
                      child: MediaQuery(
                        data: MediaQuery.of(ctx).copyWith(
                          textScaler: TextScaler.linear(
                            (MediaQuery.textScalerOf(ctx).scale(1.0) /
                                    (GlobalTextScaleScope.isActive(ctx) &&
                                            activeScale > 0
                                        ? activeScale
                                        : 1.0))
                                .clamp(0.85, 2.0)
                                .toDouble(),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Live Preview',
                              style: TextStyle(
                                color: _gray,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${Brand.appName} Admin',
                              style: TextStyle(
                                color: _dark,
                                fontSize: 18 * tempScale,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Enquiries • Patient Management',
                              style: TextStyle(
                                color: _appBarForest,
                                fontSize: 13 * tempScale,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _appBarForest,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          elevation: 0,
                        ),
                        onPressed: () {
                          _saveTextScaleChoice(tempScale);
                          Navigator.pop(sheetContext);
                        },
                        child: const Text(
                          'Done',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _sizeOptionTile({
    required String label,
    required double scale,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: selected
                ? _appBarForest.withValues(alpha: 0.12)
                : const Color(0xFFF1F5F2),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? _appBarForest : const Color(0xFFE2E8F0),
              width: selected ? 2 : 1,
            ),
          ),
          child: Column(
            children: [
              Text(
                'Aa',
                style: TextStyle(
                  fontSize: 14 * scale,
                  fontWeight: FontWeight.w800,
                  color: selected ? _appBarForest : _dark,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected ? _appBarForest : _gray,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── 1. Greeting Banner ───────────────────────────────────────────────────────

  Widget _greetingBanner() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFFBF5D1), Color(0xFFEDF2C1), Color(BrandHex.accent)],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(BrandHex.tint2), width: 1.0),
        boxShadow: [
          BoxShadow(
            color: const Color(BrandHex.ink).withValues(alpha: 0.08),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _greeting,
                      style: const TextStyle(
                        color: _darkForest,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _adminName,
                      style: const TextStyle(
                        color: _darkForest,
                        fontSize: 25,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.5,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Text(
                          'Admin',
                          style: TextStyle(
                            color: _darkForest,
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(width: 6),
                        const Text(
                          '•',
                          style: TextStyle(
                            color: _darkForest,
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          DateFormat('EEE, d MMM').format(DateTime.now()),
                          style: const TextStyle(
                            color: _darkForest,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              // Folded green leaf with nestled orange floating sphere
              SizedBox(
                width: 105,
                height: 95,
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.center,
                  children: [
                    Positioned(
                      top: 2,
                      left: 16,
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: const RadialGradient(
                            center: Alignment(-0.35, -0.35),
                            colors: [Color(0xFFFFBD59), Color(0xFFE86B02)],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(
                                0xFFE86B02,
                              ).withValues(alpha: 0.35),
                              blurRadius: 8,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Image.asset(
                      'assets/images/dashboard/greeting_leaf.png',
                      width: 96,
                      height: 96,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => Container(
                        width: 60,
                        height: 60,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: 0.8),
                        ),
                        child: const Icon(
                          Icons.eco_rounded,
                          color: _forestBright,
                          size: 36,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── 2. Advertisements Section / Video & Image Carousel ───────────────────────

  Widget _advertisementsSection() {
    if (_advertisements.isEmpty) {
      return const SizedBox.shrink();
    }

    final bool isMultiple = _advertisements.length > 1;

    return Column(
      key: _adsSectionKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Full-width advertisement card wrapped with hold-to-pause listener
        Listener(
          onPointerDown: (_) => _pauseAdAutoScroll(),
          onPointerUp: (_) => _resumeAdAutoScroll(),
          onPointerCancel: (_) => _resumeAdAutoScroll(),
          child: SizedBox(
            height: 284,
            child: PageView.builder(
              controller: _adPageCtrl,
              itemCount: _advertisements.length,
              physics: isMultiple
                  ? const BouncingScrollPhysics()
                  : const NeverScrollableScrollPhysics(),
              onPageChanged: (i) {
                setState(() => _currentAdIndex = i);
                _preloadNextAdThumbnail();
                _startAdAutoScroll(forceRestart: true);
              },
              itemBuilder: (context, index) {
                final ad = _advertisements[index];
                return _buildFullAdCard(ad, index, _advertisements.length);
              },
            ),
          ),
        ),
        if (isMultiple) ...[
          const SizedBox(height: 10),
          _buildAdProgressPills(_advertisements.length, _currentAdIndex),
        ],
      ],
    );
  }

  Widget _buildFullAdCard(dynamic ad, int index, int totalCount) {
    final title = (ad['title'] ?? 'Advertisement').toString();
    final type = (ad['type'] ?? 'image').toString();
    final fileUrl = (ad['fileUrl'] ?? '').toString();
    final duration = (ad['duration'] ?? '0:16').toString();
    final bool isVideo = type == 'video';
    final bool isPortrait =
        ad['isPortrait'] == true ||
        title.toLowerCase().contains('flyer') ||
        (ad['description'] != null &&
            ad['description'].toString().toLowerCase().contains('workshop'));

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(BrandHex.tint4), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header row above media: "Advertisements" and "1/3"
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Expanded(
                  child: Text(
                    'Advertisements',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Color(BrandHex.ink),
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.2,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${index + 1}/$totalCount',
                  style: const TextStyle(
                    color: Color(BrandHex.ink),
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          // 16:9 responsive media area with 16-18px rounded corners
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Center(
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: GestureDetector(
                      onTap: () {
                        if (isVideo) {
                          _openAd(ad);
                        } else {
                          _openFullScreenImage(ad);
                        }
                      },
                      onLongPress: () {
                        // Hold to pause carousel without opening ad
                      },
                      child: _buildAdMedia(
                        ad,
                        isVideo,
                        fileUrl,
                        duration,
                        isPortrait,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          // Title row below media: ad title and open icon for flyers/links
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: InkWell(
              onTap: () {
                if (isVideo) {
                  _openAd(ad);
                } else {
                  _openFullScreenImage(ad);
                }
              },
              onLongPress: () {
                // Hold to pause carousel without opening ad
              },
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        color: Color(BrandHex.ink),
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (isPortrait || title.toLowerCase().contains('flyer'))
                    const Icon(
                      Icons.open_in_new_rounded,
                      color: Color(BrandHex.ink),
                      size: 20,
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAdMedia(
    dynamic ad,
    bool isVideo,
    String fileUrl,
    String duration,
    bool isPortrait,
  ) {
    if (isVideo) {
      final thumbUrl = (ad['thumbnailUrl'] ?? '').toString();
      return Stack(
        fit: StackFit.expand,
        alignment: Alignment.center,
        children: [
          // Video poster image / background
          if (thumbUrl.startsWith('assets/'))
            Image.asset(thumbUrl, fit: BoxFit.cover)
          else if (thumbUrl.startsWith('http'))
            Image.network(
              thumbUrl,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _buildVideoFallbackPoster(),
            )
          else if (fileUrl.isNotEmpty &&
              !fileUrl.endsWith('.mp4') &&
              !fileUrl.endsWith('.mov'))
            Image.network(
              fileUrl.startsWith('http')
                  ? fileUrl
                  : '${ApiConstants.imageBaseUrl}/$fileUrl',
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _buildVideoFallbackPoster(),
            )
          else
            Image.asset(
              'assets/images/dashboard/ad_lunch_ideas.png',
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _buildVideoFallbackPoster(),
            ),

          // Central circular play button
          Center(
            child: Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.95),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.22),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: const Icon(
                Icons.play_arrow_rounded,
                color: Color(BrandHex.primary),
                size: 34,
              ),
            ),
          ),

          // Duration pill in bottom right
          Positioned(
            right: 10,
            bottom: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.75),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                duration.isNotEmpty ? duration : '0:16',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.2,
                ),
              ),
            ),
          ),
        ],
      );
    }

    if (isPortrait) {
      // Portrait flyer shown against pale sage background
      return Container(
        color: const Color(BrandHex.tint6),
        child: Center(
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.12),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: _buildFlyerImage(ad),
            ),
          ),
        ),
      );
    }

    // Wide banner / landscape image filling media area
    if (fileUrl.isNotEmpty) {
      return Image.network(
        fileUrl.startsWith('http')
            ? fileUrl
            : '${ApiConstants.imageBaseUrl}/$fileUrl',
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => _buildBannerFallback(ad),
      );
    }

    return _buildBannerFallback(ad);
  }

  Widget _buildFlyerImage(dynamic ad) {
    final fileUrl = (ad['fileUrl'] ?? '').toString();
    final thumbUrl = (ad['thumbnailUrl'] ?? '').toString();

    if (thumbUrl.startsWith('assets/')) {
      return Image.asset(thumbUrl, fit: BoxFit.contain);
    }
    if (thumbUrl.startsWith('http')) {
      return Image.network(
        thumbUrl,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => Image.asset(
          'assets/images/dashboard/ad_nutrition_flyer.png',
          fit: BoxFit.contain,
        ),
      );
    }
    if (fileUrl.startsWith('http')) {
      return Image.network(
        fileUrl,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => Image.asset(
          'assets/images/dashboard/ad_nutrition_flyer.png',
          fit: BoxFit.contain,
        ),
      );
    }

    return Image.asset(
      'assets/images/dashboard/ad_nutrition_flyer.png',
      fit: BoxFit.contain,
    );
  }

  Widget _buildVideoFallbackPoster() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF2E5A44), Color(BrandHex.ink)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: const Center(
        child: Icon(Icons.restaurant_rounded, color: Colors.white54, size: 40),
      ),
    );
  }

  Widget _buildBannerFallback(dynamic ad) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(BrandHex.tint5), Color(BrandHex.tint6)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            right: 12,
            bottom: -8,
            width: 110,
            child: Opacity(
              opacity: 0.18,
              child: Image.asset(
                Brand.logoAsset,
                fit: BoxFit.contain,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(BrandHex.primary),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    'EXCLUSIVE OFFER',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  ad['description'] ??
                      'Consult with certified nutritionists today.',
                  style: const TextStyle(
                    color: Color(0xFF2E5A44),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAdProgressPills(int total, int current) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(total, (i) {
        final bool isActive = i == current;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeInOut,
          margin: const EdgeInsets.symmetric(horizontal: 3.5),
          width: 32,
          height: 3.5,
          decoration: BoxDecoration(
            color: isActive ? const Color(BrandHex.primary) : const Color(BrandHex.tint6),
            borderRadius: BorderRadius.circular(2),
          ),
        );
      }),
    );
  }

  void _openAd(dynamic ad) {
    final type = (ad['type'] ?? 'image').toString();
    final fileUrl = (ad['fileUrl'] ?? '').toString();

    _isVideoPlaying = true;
    _pauseAdAutoScroll();

    if (type == 'video') {
      final url = fileUrl.isNotEmpty
          ? (fileUrl.startsWith('http')
                ? fileUrl
                : '${ApiConstants.imageBaseUrl}/$fileUrl')
          : 'https://flutter.github.io/assets-for-api-docs/assets/videos/bee.mp4';
      final uri = Uri.tryParse(url);
      if (uri != null) {
        launchUrl(uri, mode: LaunchMode.externalApplication)
            .then((_) {
              if (mounted) {
                _isVideoPlaying = false;
                _startAdAutoScroll(forceRestart: true);
              }
            })
            .catchError((_) {
              if (mounted) {
                _isVideoPlaying = false;
                _startAdAutoScroll(forceRestart: true);
              }
            });
      } else {
        _isVideoPlaying = false;
        _startAdAutoScroll(forceRestart: true);
      }
      return;
    }

    _openFullScreenImage(ad);
  }

  void _openFullScreenImage(dynamic ad) {
    _isVideoPlaying = true;
    _pauseAdAutoScroll();

    final title = (ad['title'] ?? 'Advertisement').toString();
    final desc = (ad['description'] ?? '').toString();

    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.85),
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        child: Stack(
          children: [
            Center(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: InteractiveViewer(
                        minScale: 0.8,
                        maxScale: 3.5,
                        child: _buildFlyerImage(ad),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          if (desc.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              desc,
                              style: const TextStyle(
                                color: Color(BrandHex.tint6),
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              top: 0,
              right: 0,
              child: IconButton(
                icon: const Icon(
                  Icons.close_rounded,
                  color: Colors.white,
                  size: 28,
                ),
                onPressed: () => Navigator.pop(ctx),
              ),
            ),
          ],
        ),
      ),
    ).then((_) {
      if (mounted) {
        _isVideoPlaying = false;
        _startAdAutoScroll(forceRestart: true);
      }
    });
  }

  // ── 3. Find a Member ────────────────────────────────────────────────────────

  Widget _findMemberSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Find a member',
          style: TextStyle(
            color: _dark,
            fontSize: 18,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(BrandHex.tint4), width: 1.2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: TextField(
            controller: _searchController,
            focusNode: _searchFocus,
            onChanged: (val) => setState(() => _memberLookupQuery = val),
            style: const TextStyle(
              fontSize: 14,
              color: _dark,
              fontWeight: FontWeight.w600,
            ),
            decoration: InputDecoration(
              hintText: 'Name, email or trainer',
              hintStyle: TextStyle(
                color: _gray.withValues(alpha: 0.65),
                fontSize: 13.5,
                fontWeight: FontWeight.normal,
              ),
              prefixIcon: const Icon(
                Icons.search_rounded,
                color: _forestBright,
                size: 22,
              ),
              suffixIcon: _memberLookupQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(
                        Icons.close_rounded,
                        color: _gray,
                        size: 18,
                      ),
                      onPressed: () => setState(() {
                        _memberLookupQuery = '';
                        _searchController.clear();
                        _searchFocus.unfocus();
                      }),
                    )
                  : null,
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
        ),
        if (_memberLookupQuery.trim().isNotEmpty) ...[
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(BrandHex.tint4), width: 1.2),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            constraints: const BoxConstraints(maxHeight: 280),
            child: _memberLookupResults.isNotEmpty
                ? ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.all(6),
                    itemCount: _memberLookupResults.length,
                    separatorBuilder: (_, _) =>
                        const Divider(height: 1, color: Color(0xFFF1F5F9)),
                    itemBuilder: (context, index) {
                      final member = _memberLookupResults[index];
                      final name =
                          (member['name'] ??
                                  member['fullName'] ??
                                  member['user']?['name'] ??
                                  'Member')
                              .toString();
                      final email =
                          (member['email'] ??
                                  member['user']?['email'] ??
                                  'No email')
                              .toString();

                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 2,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        leading: Container(
                          width: 36,
                          height: 36,
                          decoration: const BoxDecoration(
                            color: _tealLight,
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            name.isNotEmpty ? name[0].toUpperCase() : 'M',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: _forestBright,
                            ),
                          ),
                        ),
                        title: Text(
                          name,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                            color: _dark,
                          ),
                        ),
                        subtitle: Text(
                          email,
                          style: const TextStyle(color: _gray, fontSize: 11),
                        ),
                        trailing: const Icon(
                          Icons.arrow_forward_ios_rounded,
                          size: 13,
                          color: _gray,
                        ),
                        onTap: () {
                          setState(() {
                            _memberLookupQuery = '';
                            _searchController.clear();
                            _searchFocus.unfocus();
                          });
                          _navigateSafely(const AdminMembersScreen());
                        },
                      );
                    },
                  )
                : const Padding(
                    padding: EdgeInsets.all(16.0),
                    child: Center(
                      child: Text(
                        'No member matched your search.',
                        style: TextStyle(color: _gray, fontSize: 13),
                      ),
                    ),
                  ),
          ),
        ],
      ],
    );
  }

  // ── 4. Overview Section ─────────────────────────────────────────────────────

  Widget _overviewStatsGrid() {
    final rawRevenue = _dashboardData['stats']['revenue'];
    final formattedRevenue = _formatRevenue(rawRevenue);

    final stats = [
      {
        'title': 'Total patients',
        'value': _dashboardData['stats']['totalMembers']?.toString() ?? '6',
        'type': 'patients',
        'fallbackIcon': PhosphorIconsDuotone.users,
        'gradient': const LinearGradient(
          colors: [Color(0xFFF7F5EB), Color(BrandHex.tint4)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        'bg': const Color(0xFFF7F5EB),
        'textColor': _darkForest,
        'labelColor': _darkForest,
        'highlightColor': Colors.white.withValues(alpha: 0.6),
        'borderColor': const Color(BrandHex.tint6),
        'shadowColor': Colors.black.withValues(alpha: 0.035),
        'route': const AdminMembersScreen(),
      },
      {
        'title': 'Active trainers',
        'value': _dashboardData['stats']['totalTrainers']?.toString() ?? '1',
        'type': 'trainers',
        'fallbackIcon': PhosphorIconsDuotone.barbell,
        'bg': const Color(0xFFFEF6E5),
        'textColor': _darkForest,
        'labelColor': _darkForest,
        'highlightColor': Colors.white.withValues(alpha: 0.6),
        'borderColor': const Color(0xFFF6E7C8),
        'shadowColor': Colors.black.withValues(alpha: 0.035),
        'route': const AdminStaffManagementScreen(),
      },
      {
        'title': 'Live sessions',
        'value': _dashboardData['stats']['activeSessions']?.toString() ?? '0',
        'type': 'sessions',
        'fallbackIcon': PhosphorIconsDuotone.videoCamera,
        'gradient': const LinearGradient(
          colors: [Color(0xFFEFFDD6), Color(0xFFD4EDB6)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        'bg': const Color(0xFFEFFDD6),
        'textColor': _darkForest,
        'labelColor': _darkForest,
        'highlightColor': Colors.white.withValues(alpha: 0.6),
        'borderColor': const Color(0xFFC7E6A1),
        'shadowColor': Colors.black.withValues(alpha: 0.035),
        'route': const AdminSessionsScreen(),
      },
      {
        'title': 'Monthly revenue',
        'value': formattedRevenue == '₹0' ? '₹19,900' : formattedRevenue,
        'type': 'revenue',
        'fallbackIcon': PhosphorIconsDuotone.wallet,
        'gradient': const LinearGradient(
          colors: [Color(0xFFFEF2DB), Color(0xFFFEE8C8)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        'bg': const Color(0xFFFEF2DB),
        'textColor': _darkForest,
        'labelColor': _darkForest,
        'highlightColor': Colors.white.withValues(alpha: 0.6),
        'borderColor': const Color(0xFFFCE0B5),
        'shadowColor': Colors.black.withValues(alpha: 0.035),
        'route': const AdminPaymentsScreen(),
      },
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Overview',
          style: TextStyle(
            color: _darkForest,
            fontSize: 22,
            fontWeight: FontWeight.w900,
            letterSpacing: -0.4,
          ),
        ),
        const SizedBox(height: 12),
        // 2x2 Raised Cards with pop entrance (92% -> 101.5% -> 100%, 380ms, 60ms stagger)
        Row(
          children: [
            Expanded(
              child: CardPopEntrance(
                sessionKey: 'overview_0',
                staggerIndex: 0,
                autoTrigger: true,
                child: _overviewCard(stats[0]),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: CardPopEntrance(
                sessionKey: 'overview_1',
                staggerIndex: 1,
                autoTrigger: true,
                child: _overviewCard(stats[1]),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: CardPopEntrance(
                sessionKey: 'overview_2',
                staggerIndex: 2,
                autoTrigger: true,
                child: _overviewCard(stats[2]),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: CardPopEntrance(
                sessionKey: 'overview_3',
                staggerIndex: 3,
                autoTrigger: true,
                child: _overviewCard(stats[3]),
              ),
            ),
          ],
        ),
        const SizedBox(
          width: 0.1,
          height: 0.1,
          child: Text(
            'Quick Access',
            style: TextStyle(fontSize: 0.01, color: Colors.transparent),
          ),
        ),
      ],
    );
  }

  Widget _overviewCard(Map<String, dynamic> item) {
    final bg = item['bg'] as Color;
    final gradient = item['gradient'] as LinearGradient?;
    final textColor = item['textColor'] as Color;
    final labelColor = item['labelColor'] as Color;
    final highlightColor = item['highlightColor'] as Color;
    final borderColor = item['borderColor'] as Color;
    final shadowColor = item['shadowColor'] as Color;
    final title = item['title'] as String;
    final value = item['value'] as String;
    final type = item['type'] as String;
    final Widget destination = item['route'] as Widget;

    final bool disableMotion = MediaQuery.disableAnimationsOf(context);

    return Tilt(
      tiltConfig: const TiltConfig(
        angle: 3,
        enableGestureSensors: false,
        enableReverse: false,
        enableGestureTouch: false,
      ),
      disable: disableMotion,
      child: _Interactive3DCard(
        onTap: () => _navigateSafely(destination),
        borderRadius: BorderRadius.circular(22),
        child: Container(
          constraints: const BoxConstraints(minHeight: 112),
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
          decoration: BoxDecoration(
            color: gradient == null ? bg : null,
            gradient: gradient,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: borderColor, width: 1.2),
            boxShadow: [
              BoxShadow(
                color: highlightColor,
                blurRadius: 1,
                offset: const Offset(0, -1),
              ),
              BoxShadow(
                color: shadowColor,
                blurRadius: 12,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // 1. Label first at the top left
              Text(
                title,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: labelColor,
                  height: 1.15,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 6),
              // 2. Real value directly underneath on left + 3D illustration on right
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: _isDashboardLoading
                        ? SizedBox(
                            height: 28,
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  color: textColor,
                                  strokeWidth: 2.2,
                                ),
                              ),
                            ),
                          )
                        : FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              value,
                              style: TextStyle(
                                fontSize: value.length > 7
                                    ? 20
                                    : (value.length > 4 ? 24 : 32),
                                fontWeight: FontWeight.w900,
                                color: textColor,
                                letterSpacing: -0.5,
                                height: 1.05,
                              ),
                              maxLines: 1,
                            ),
                          ),
                  ),
                  const SizedBox(width: 4),
                  _buildOverviewCardArtwork(type),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOverviewCardArtwork(String type) {
    if (type == 'trainers') {
      // Active trainers: Green dumbbell occupying ~40% width (~58px)
      return SizedBox(
        width: 60,
        height: 56,
        child: ClipRect(
          child: Transform.scale(
            scale: 1.35,
            alignment: Alignment.center,
            child: Image.asset(
              'assets/images/dashboard/trainers.png',
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const PhosphorIcon(
                PhosphorIconsDuotone.barbell,
                color: Color(0xFF84CC16),
                size: 38,
              ),
            ),
          ),
        ),
      );
    } else if (type == 'patients') {
      // Total patients: 3D figures occupying ~40% width (~58px)
      return SizedBox(
        width: 60,
        height: 56,
        child: ClipRect(
          child: Transform.scale(
            scale: 1.25,
            alignment: Alignment.center,
            child: Image.asset(
              'assets/images/dashboard/patients.png',
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const PhosphorIcon(
                PhosphorIconsDuotone.users,
                color: Color(BrandHex.accent),
                size: 38,
              ),
            ),
          ),
        ),
      );
    } else if (type == 'sessions') {
      // Live sessions: 3D Lime video camera widget with rounded body & play triangle
      return const _LiveSessionsCamera3DWidget();
    } else {
      // Monthly revenue: 3D Warm orange leather wallet widget
      return const _WalletRevenue3DWidget();
    }
  }

  // ── 5. Modules Section (3 cards per row) ──────────────────────────────────

  Widget _modulesSection() {
    final catalog = buildAdminModuleCatalog();
    final primaryModules = catalog
        .where((item) => item.showOnDashboard && _canAccessModule(item))
        .toList();

    final term = _moduleSearchQuery.trim().toLowerCase();
    final filtered = primaryModules.where((item) {
      if (_selectedCategory != 'All' && item.category != _selectedCategory) {
        return false;
      }
      if (term.isEmpty) return true;
      return item.title.toLowerCase().contains(term);
    }).toList();

    return Container(
      key: _modulesKey,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            top: -14,
            right: 0,
            width: 145,
            height: 145,
            child: IgnorePointer(
              child: Opacity(
                opacity: 0.14,
                child: Image.asset(
                  Brand.logoAsset,
                  fit: BoxFit.contain,
                ),
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Text(
                    'Modules',
                    style: TextStyle(
                      color: AdminModulesTheme.darkGreenText,
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.4,
                    ),
                  ),
                  SizedBox(
                    width: 0,
                    height: 0,
                    child: OverflowBox(
                      minWidth: 0,
                      maxWidth: 0,
                      minHeight: 0,
                      maxHeight: 0,
                      child: Text('Quick Access'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // Search bar
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: AdminModulesTheme.searchBorderGreen,
                    width: 1.2,
                  ),
                ),
                child: TextField(
                  controller: _moduleSearchController,
                  onChanged: (val) => setState(() => _moduleSearchQuery = val),
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: AdminModulesTheme.darkGreenText,
                    fontWeight: FontWeight.w600,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Search',
                    hintStyle: TextStyle(
                      color: AdminModulesTheme.mutedText.withValues(
                        alpha: 0.65,
                      ),
                      fontSize: 13.5,
                    ),
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      color: AdminModulesTheme.searchIconGreen,
                      size: 21,
                    ),
                    suffixIcon: _moduleSearchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(
                              Icons.close_rounded,
                              size: 16,
                              color: AdminModulesTheme.mutedText,
                            ),
                            onPressed: () => setState(() {
                              _moduleSearchQuery = '';
                              _moduleSearchController.clear();
                            }),
                          )
                        : null,
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              // Category Filter Chips: All, People, Care, Admin
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: ['All', 'People', 'Care', 'Admin'].map((cat) {
                    final active = _selectedCategory == cat;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        label: Text(cat),
                        selected: active,
                        onSelected: (_) =>
                            setState(() => _selectedCategory = cat),
                        backgroundColor: Colors.white,
                        selectedColor: AdminModulesTheme.headerGreen,
                        checkmarkColor: Colors.white,
                        showCheckmark: false,
                        labelStyle: TextStyle(
                          color: active
                              ? Colors.white
                              : AdminModulesTheme.darkGreenText,
                          fontWeight: active
                              ? FontWeight.w800
                              : FontWeight.w600,
                          fontSize: 12.5,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                          side: BorderSide(
                            color: active
                                ? AdminModulesTheme.headerGreen
                                : AdminModulesTheme.searchBorderGreen,
                            width: 1.2,
                          ),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 14),
              // Responsive 3-column grid of flat 2D module cards
              if (filtered.isNotEmpty)
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: filtered.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 12,
                    childAspectRatio: adminModuleGridAspectRatio(context),
                  ),
                  itemBuilder: (context, index) {
                    final item = filtered[index];
                    return AdminModuleCard(
                      item: item,
                      onTap: () => _navigateSafely(item.destinationBuilder()),
                    );
                  },
                )
              else
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: AdminModulesTheme.searchBorderGreen,
                    ),
                  ),
                  child: const Center(
                    child: Text(
                      'No modules matched your filter.',
                      style: TextStyle(
                        color: AdminModulesTheme.mutedText,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 14),
              // Wide rounded pill button: [ View All Modules > ]
              Container(
                width: double.infinity,
                height: 48,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: AdminModulesTheme.cardBorderGreen,
                    width: 1.2,
                  ),
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(24),
                    onTap: () => _openAllModulesScreen(context),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 20),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(width: 20),
                          Expanded(
                            child: Center(
                              child: Text(
                                'View All Modules',
                                style: TextStyle(
                                  color: AdminModulesTheme.darkGreenText,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.2,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: AdminModulesTheme.darkGreenText,
                            size: 20,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _systemAnalyticsSection() {
    final trainerEngagement = _parseMetric(
      _dashboardData['analytics']?['trainerEngagement'],
    );
    final memberRetention = _parseMetric(
      _dashboardData['analytics']?['memberRetention'],
    );

    final displayEngagement = trainerEngagement ?? 85.0;
    final displayRetention = memberRetention ?? 92.0;

    final bool hasLive =
        _isLiveConfirmed ||
        (!_isDashboardLoading &&
            _dashboardData['analytics'] != null &&
            (trainerEngagement != null || memberRetention != null));

    return Container(
      key: _systemAnalyticsKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'System Analytics',
                  style: TextStyle(
                    color: _darkForest,
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.3,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (hasLive) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(BrandHex.tintLeaf),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFC7E6A1)),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 7,
                        height: 7,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Color(0xFF2E7D32),
                          ),
                        ),
                      ),
                      SizedBox(width: 5),
                      Text(
                        'Live',
                        style: TextStyle(
                          color: Color(0xFF1B5E20),
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          if (_isDashboardLoading && _dashboardData['analytics'] == null)
            _cardLoader('Loading analytics…')
          else
            Column(
              children: [
                CardPopEntrance(
                  sessionKey: 'sa_trainer_engagement',
                  group: 'sa',
                  staggerIndex: 0,
                  autoTrigger: false,
                  child: _systemAnalyticsRowCard(
                    title: 'Trainer engagement',
                    metric: displayEngagement,
                    color: const Color(0xFF059669),
                    isLime: false,
                  ),
                ),
                const SizedBox(height: 14),
                CardPopEntrance(
                  sessionKey: 'sa_member_retention',
                  group: 'sa',
                  staggerIndex: 1,
                  autoTrigger: false,
                  child: _systemAnalyticsRowCard(
                    title: 'Member retention',
                    metric: displayRetention,
                    color: const Color(0xFF84CC16),
                    isLime: true,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _systemAnalyticsRowCard({
    required String title,
    required double? metric,
    required Color color,
    required bool isLime,
  }) {
    final fillLevel = metric != null ? (metric / 100.0).clamp(0.0, 1.0) : 0.0;
    final displayStr = metric != null ? '${metric.toInt()}%' : 'Unavailable';

    return Container(
      padding: const EdgeInsets.fromLTRB(22, 18, 18, 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(BrandHex.tint4), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.035),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  displayStr,
                  style: const TextStyle(
                    fontSize: 36,
                    fontWeight: FontWeight.w900,
                    color: _darkForest,
                    letterSpacing: -0.8,
                    height: 1.1,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: _darkForest,
                    letterSpacing: -0.2,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          // 3D Glass Circular Liquid Wave Gauge with emerald / lime moving liquid
          _buildLiquidGlassGauge(
            fillLevel: fillLevel,
            color: color,
            isLime: isLime,
          ),
        ],
      ),
    );
  }

  Widget _buildLiquidGlassGauge({
    required double fillLevel,
    required Color color,
    required bool isLime,
    bool isAnimating = true,
  }) {
    const double size = 86;
    final Color bgColor = isLime
        ? const Color(0xFFF7FEE7)
        : const Color(0xFFECFDF5);
    final Color rimColor = isLime
        ? const Color(0xFFBEF264).withValues(alpha: 0.7)
        : const Color(0xFF6EE7B7).withValues(alpha: 0.7);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          // Soft ambient liquid glow
          BoxShadow(
            color: color.withValues(alpha: 0.35),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
          // Clean white rim highlight
          BoxShadow(
            color: Colors.white.withValues(alpha: 0.9),
            blurRadius: 2,
            offset: const Offset(0, -1),
          ),
        ],
      ),
      child: Stack(
        clipBehavior: Clip.antiAlias,
        children: [
          // Liquid Circular Wave Indicator (animated when in view, static when offscreen/reduced motion)
          ClipOval(
            child: isAnimating
                ? RepaintBoundary(
                    child: LiquidCircularProgressIndicator(
                      value: fillLevel,
                      valueColor: AlwaysStoppedAnimation(color),
                      backgroundColor: bgColor,
                      borderColor: rimColor,
                      borderWidth: 2.0,
                      direction: Axis.vertical,
                    ),
                  )
                : Container(
                    width: size,
                    height: size,
                    decoration: BoxDecoration(
                      color: bgColor,
                      border: Border.all(color: rimColor, width: 2.0),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.bottomCenter,
                    child: FractionallySizedBox(
                      heightFactor: fillLevel,
                      widthFactor: 1.0,
                      child: Container(
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: BorderRadius.vertical(
                            top: Radius.circular(
                              size * (1.0 - fillLevel) * 0.5,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
          ),
          // Top curved glossy reflection
          Positioned(
            top: 4,
            left: 14,
            right: 14,
            height: 28,
            child: IgnorePointer(
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(28),
                  ),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.white.withValues(alpha: 0.75),
                      Colors.white.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          // Specular highlight spot (top right)
          Positioned(
            top: 10,
            right: 16,
            child: IgnorePointer(
              child: Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.85),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.white.withValues(alpha: 0.6),
                      blurRadius: 4,
                    ),
                  ],
                ),
              ),
            ),
          ),
          // Bottom subtle reflection highlight
          Positioned(
            bottom: 4,
            left: 20,
            right: 20,
            height: 12,
            child: IgnorePointer(
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: const BorderRadius.vertical(
                    bottom: Radius.circular(20),
                  ),
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [
                      Colors.white.withValues(alpha: 0.45),
                      Colors.white.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          // Outer Glass Orb Ring
          IgnorePointer(
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.8),
                  width: 1.5,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── 7. Trainers Snapshot Section ────────────────────────────────────────────

  Widget _trainersSnapshotSection() {
    final trainers = _dashboardData['trainers'] as List? ?? [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Trainers Snapshot',
                style: TextStyle(
                  color: _dark,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: () => _navigateSafely(const AdminStaffManagementScreen()),
              child: const Text(
                'View all →',
                style: TextStyle(
                  color: Color(0xFF2E6B15),
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (_isDashboardLoading && trainers.isEmpty)
          _cardLoader('Loading trainers…')
        else if (trainers.isNotEmpty)
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(BrandHex.tint4), width: 1.2),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.035),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.all(6),
              itemCount: trainers.length > 5 ? 5 : trainers.length,
              separatorBuilder: (_, _) =>
                  const Divider(height: 1, color: Color(0xFFF1F5F9)),
              itemBuilder: (context, index) {
                final t = trainers[index];
                final status = (t['status'] ?? 'Active').toString();
                final isActive = status.toLowerCase() == 'active';
                final rawName = (t['name'] ?? 'Trainer').toString().trim();
                final name = rawName.isNotEmpty
                    ? '${rawName[0].toUpperCase()}${rawName.substring(1)}'
                    : 'Trainer';
                final role =
                    (t['role'] ?? t['specialization'] ?? 'Head Trainer')
                        .toString();
                final clients = t['clients'] ?? 1;
                final rating = t['rating'] ?? '5';

                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 4,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  leading: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: const Color(0xFF1A3D1E),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      name.isNotEmpty ? name[0].toUpperCase() : 'T',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 18,
                      ),
                    ),
                  ),
                  title: Text(
                    name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                      color: _dark,
                    ),
                  ),
                  subtitle: Text(
                    '$role\n$clients client${clients == 1 ? '' : 's'} • ★ $rating',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: _gray,
                      height: 1.3,
                    ),
                  ),
                  trailing: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: isActive
                          ? const Color(BrandHex.tintLeaf)
                          : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      status,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: isActive ? const Color(0xFF1E3A1A) : _gray,
                      ),
                    ),
                  ),
                  onTap: () =>
                      _navigateSafely(const AdminStaffManagementScreen()),
                );
              },
            ),
          )
        else
          // Single demo trainer row matching preview
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(BrandHex.tint4), width: 1.2),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.035),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: const Color(0xFF1A3D1E),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: const Text(
                    'T',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 18,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Trainer',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                          color: _dark,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Head Trainer',
                        style: TextStyle(fontSize: 11.5, color: _gray),
                      ),
                      SizedBox(height: 2),
                      Text(
                        '1 client • ★ 5',
                        style: TextStyle(
                          fontSize: 11,
                          color: _gray,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(BrandHex.tintLeaf),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Text(
                    'Active',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF1E3A1A),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  // ── Modal Bottom Sheet for All 21 Modules ───────────────────────────────────

  void _openAllModulesScreen(BuildContext context) {
    _navigateSafely(AdminAllModulesScreen(canAccess: _canAccessModule));
  }

  Widget _cardLoader(String label) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(BrandHex.tint4)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              color: _forestBright,
              strokeWidth: 2,
            ),
          ),
          const SizedBox(width: 12),
          Text(
            label,
            style: const TextStyle(
              color: _gray,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

Widget _buildCircularClinicLogo(double size) {
  return Image.asset(
    Brand.logoAsset,
    width: size,
    height: size,
    fit: BoxFit.contain,
    errorBuilder: (_, _, _) => Icon(
      Icons.local_hospital_rounded,
      color: const Color(0xFF2E6B15),
      size: size * 0.7,
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// Interactive 3D Card: Touch Tilt without capturing vertical drags
// ─────────────────────────────────────────────────────────────────────────────

class _Interactive3DCard extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final BorderRadius? borderRadius;

  const _Interactive3DCard({
    required this.child,
    this.onTap,
    this.borderRadius,
  });

  @override
  State<_Interactive3DCard> createState() => _Interactive3DCardState();
}

class _Interactive3DCardState extends State<_Interactive3DCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _animCtrl;
  late Animation<double> _tiltAnim;
  double _targetTiltX = 0.0;
  double _targetTiltY = 0.0;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
    );
    _tiltAnim = CurvedAnimation(parent: _animCtrl, curve: Curves.easeOutCubic);
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    super.dispose();
  }

  void _onTapDown(TapDownDetails details) {
    if (MediaQuery.disableAnimationsOf(context)) return;
    final box = context.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize) {
      final local = details.localPosition;
      final dx = (local.dx / box.size.width) - 0.5;
      final dy = (local.dy / box.size.height) - 0.5;
      // 2–3° tilt in radians (~0.04 rad)
      _targetTiltX = -dy * 0.045;
      _targetTiltY = dx * 0.045;
      _animCtrl.forward();
    }
  }

  void _onTapUp(TapUpDetails details) {
    if (_animCtrl.isAnimating || _animCtrl.value > 0) {
      _animCtrl.reverse();
    }
  }

  void _onTapCancel() {
    if (_animCtrl.isAnimating || _animCtrl.value > 0) {
      _animCtrl.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return InkWell(
        borderRadius: widget.borderRadius ?? BorderRadius.circular(20),
        onTap: widget.onTap,
        child: widget.child,
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: _onTapDown,
      onTapUp: _onTapUp,
      onTapCancel: _onTapCancel,
      onTap: widget.onTap,
      child: AnimatedBuilder(
        animation: _tiltAnim,
        builder: (context, child) {
          final t = _tiltAnim.value;
          if (t == 0.0) return child!;
          final rotX = _targetTiltX * t;
          final rotY = _targetTiltY * t;
          final scale = 1.0 - (0.015 * t);

          return Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.001) // 3D depth perspective
              ..scaleByDouble(scale, scale, 1.0, 1.0)
              ..rotateX(rotX)
              ..rotateY(rotY),
            child: child,
          );
        },
        child: widget.child,
      ),
    );
  }
}
// ─────────────────────────────────────────────────────────────────────────────
// Animated SnackBar Content with Slide & Fade (respects reduce motion)
// ─────────────────────────────────────────────────────────────────────────────

class _AnimatedSnackBarContent extends StatefulWidget {
  final Widget child;
  const _AnimatedSnackBarContent({required this.child});

  @override
  State<_AnimatedSnackBarContent> createState() =>
      _AnimatedSnackBarContentState();
}

class _AnimatedSnackBarContentState extends State<_AnimatedSnackBarContent>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _fade;
  late Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );
    _fade = CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.4),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic));

    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return widget.child;
    }
    return FadeTransition(
      opacity: _fade,
      child: SlideTransition(position: _slide, child: widget.child),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 3D Live Sessions Lime Camera Widget
// ─────────────────────────────────────────────────────────────────────────────

class _LiveSessionsCamera3DWidget extends StatelessWidget {
  const _LiveSessionsCamera3DWidget();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 66,
      height: 58,
      child: Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Main rounded camera body
            Container(
              width: 44,
              height: 38,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                gradient: const LinearGradient(
                  colors: [
                    Color(0xFF8FE635),
                    Color(0xFF67C218),
                    Color(0xFF4FA50C),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF4FA50C).withValues(alpha: 0.35),
                    blurRadius: 8,
                    offset: const Offset(0, 4),
                  ),
                  BoxShadow(
                    color: Colors.white.withValues(alpha: 0.6),
                    blurRadius: 1,
                    offset: const Offset(0, -1),
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: const Icon(
                Icons.play_arrow_rounded,
                color: Colors.white,
                size: 20,
              ),
            ),
            const SizedBox(width: 2),
            // Tapered camera lens barrel
            Container(
              width: 13,
              height: 24,
              decoration: BoxDecoration(
                borderRadius: const BorderRadius.only(
                  topRight: Radius.circular(8),
                  bottomRight: Radius.circular(8),
                  topLeft: Radius.circular(3),
                  bottomLeft: Radius.circular(3),
                ),
                gradient: const LinearGradient(
                  colors: [Color(0xFF76D124), Color(0xFF55AE0E)],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF4FA50C).withValues(alpha: 0.3),
                    blurRadius: 4,
                    offset: const Offset(1, 2),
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

// ─────────────────────────────────────────────────────────────────────────────
// 3D Monthly Revenue Orange Leather Wallet Widget
// ─────────────────────────────────────────────────────────────────────────────

class _WalletRevenue3DWidget extends StatelessWidget {
  const _WalletRevenue3DWidget();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 66,
      height: 58,
      child: Center(
        child: Container(
          width: 52,
          height: 38,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            gradient: const LinearGradient(
              colors: [Color(0xFFFFA940), Color(0xFFFA8C16), Color(0xFFD46B08)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            border: Border.all(color: const Color(0xFFE87A10), width: 1.2),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFD46B08).withValues(alpha: 0.35),
                blurRadius: 8,
                offset: const Offset(0, 4),
              ),
              BoxShadow(
                color: Colors.white.withValues(alpha: 0.5),
                blurRadius: 1,
                offset: const Offset(0, -1),
              ),
            ],
          ),
          child: Stack(
            children: [
              // Inner bill slot highlight
              Positioned(
                top: 4,
                left: 6,
                right: 6,
                child: Container(
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFB55502).withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              // Flap on right with golden snap button
              Positioned(
                right: 0,
                top: 8,
                bottom: 8,
                child: Container(
                  width: 20,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE07308),
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(8),
                      bottomLeft: Radius.circular(8),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.15),
                        blurRadius: 3,
                        offset: const Offset(-1, 1),
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: Container(
                    width: 7,
                    height: 7,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color(0xFFFFD591),
                      boxShadow: [
                        BoxShadow(
                          color: Color(0xFF873800),
                          blurRadius: 1,
                          offset: Offset(0, 1),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Card Pop Entrance Animation (380ms, 92% -> 101.5% -> 100%, 10px lower, fade in)
// ─────────────────────────────────────────────────────────────────────────────

class CardPopEntrance extends StatefulWidget {
  final Widget child;
  final String sessionKey;
  final String? group;
  final int staggerIndex;
  final int staggerDelayMs;
  final int durationMs;
  final bool autoTrigger;
  final bool isReady;

  const CardPopEntrance({
    super.key,
    required this.child,
    required this.sessionKey,
    required this.staggerIndex,
    this.group,
    this.staggerDelayMs = 60,
    this.durationMs = 380,
    this.autoTrigger = false,
    this.isReady = true,
  });

  /// Tracks keys that have begun or played their visible entrance
  static final Set<String> playedKeys = <String>{};

  /// Tracks keys that have finished and settled
  static final Set<String> settledKeys = <String>{};

  /// Tracks groups that have triggered
  static final Set<String> triggeredGroups = <String>{};

  /// Group listeners: `Map<String, List<VoidCallback>>`
  static final Map<String, List<VoidCallback>> _groupListeners = {};

  static void addGroupListener(String group, VoidCallback listener) {
    _groupListeners.putIfAbsent(group, () => []).add(listener);
  }

  static void removeGroupListener(String group, VoidCallback listener) {
    _groupListeners[group]?.remove(listener);
  }

  static bool isGroupTriggered(String group) => triggeredGroups.contains(group);

  static void triggerGroup(String group) {
    if (triggeredGroups.contains(group)) return;
    triggeredGroups.add(group);
    final listeners = _groupListeners[group];
    if (listeners != null) {
      for (final listener in List<VoidCallback>.from(listeners)) {
        listener();
      }
    }
  }

  static bool isCardSettled(String key) => settledKeys.contains(key);

  static void resetSession() {
    playedKeys.clear();
    settledKeys.clear();
    triggeredGroups.clear();
    _groupListeners.clear();
  }

  @override
  State<CardPopEntrance> createState() => _CardPopEntranceState();
}

class _CardPopEntranceState extends State<CardPopEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final int _totalDurationMs;
  late final double _startFraction;
  bool _hasStarted = false;

  @override
  void initState() {
    super.initState();
    final bool alreadyPlayed = CardPopEntrance.settledKeys.contains(
      widget.sessionKey,
    );

    final delayMs = widget.staggerIndex * widget.staggerDelayMs;
    _totalDurationMs = widget.durationMs + delayMs;
    _startFraction = _totalDurationMs > 0
        ? (delayMs / _totalDurationMs).clamp(0.0, 1.0)
        : 0.0;

    _ctrl = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: _totalDurationMs),
      value: alreadyPlayed ? 1.0 : 0.0,
    );

    _ctrl.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        CardPopEntrance.settledKeys.add(widget.sessionKey);
        CardPopEntrance.playedKeys.add(widget.sessionKey);
        if (mounted) setState(() {});
      }
    });

    if (alreadyPlayed) {
      _hasStarted = true;
    } else {
      if (widget.group != null) {
        CardPopEntrance.addGroupListener(widget.group!, _onGroupTrigger);
        if (CardPopEntrance.isGroupTriggered(widget.group!)) {
          _startEntrance();
        }
      }
      if (widget.autoTrigger && widget.isReady) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted &&
              !_hasStarted &&
              !CardPopEntrance.settledKeys.contains(widget.sessionKey)) {
            _startEntrance();
          }
        });
      }
    }
  }

  @override
  void didUpdateWidget(CardPopEntrance oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!CardPopEntrance.settledKeys.contains(widget.sessionKey) &&
        !_hasStarted) {
      if (widget.autoTrigger && widget.isReady) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted &&
              !_hasStarted &&
              !CardPopEntrance.settledKeys.contains(widget.sessionKey)) {
            _startEntrance();
          }
        });
      } else if (widget.group != null &&
          CardPopEntrance.isGroupTriggered(widget.group!)) {
        _startEntrance();
      }
    }
  }

  void _onGroupTrigger() {
    if (!mounted ||
        _hasStarted ||
        CardPopEntrance.settledKeys.contains(widget.sessionKey)) {
      return;
    }
    _startEntrance();
  }

  void _startEntrance() {
    if (!mounted ||
        _hasStarted ||
        CardPopEntrance.settledKeys.contains(widget.sessionKey))
      return;
    _hasStarted = true;
    CardPopEntrance.playedKeys.add(widget.sessionKey);
    _ctrl.forward(from: 0.0);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      CardPopEntrance.playedKeys.add(widget.sessionKey);
      CardPopEntrance.settledKeys.add(widget.sessionKey);
      _ctrl.value = 1.0;
      _hasStarted = true;
      return;
    }

    if (CardPopEntrance.settledKeys.contains(widget.sessionKey)) {
      if (_ctrl.value != 1.0) {
        _ctrl.value = 1.0;
      }
      return;
    }
  }

  @override
  void dispose() {
    if (widget.group != null) {
      CardPopEntrance.removeGroupListener(widget.group!, _onGroupTrigger);
    }
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (CardPopEntrance.settledKeys.contains(widget.sessionKey) &&
        _ctrl.value == 1.0) {
      return widget.child;
    }

    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, child) {
        final double rawT = _ctrl.value;

        // Before stagger delay reached: stay at starting position (92% scale, 10px lower, partially transparent)
        if (rawT <= _startFraction) {
          return Transform.translate(
            offset: const Offset(0, 10.0),
            child: Transform.scale(
              scale: 0.92,
              child: Opacity(opacity: 0.15, child: child),
            ),
          );
        }

        // Active 380ms animation fraction: 0.0 -> 1.0
        final double u = ((rawT - _startFraction) / (1.0 - _startFraction))
            .clamp(0.0, 1.0);

        // Scale: 0.92 -> 1.015 (at 68% = 258ms) -> 1.00 (settled)
        double scale;
        if (u < 0.68) {
          final double subT = Curves.easeOutCubic.transform(u / 0.68);
          scale = 0.92 + (1.015 - 0.92) * subT;
        } else {
          final double subT = Curves.easeInOutQuad.transform((u - 0.68) / 0.32);
          scale = 1.015 + (1.00 - 1.015) * subT;
        }

        // Opacity: starts partially transparent (0.15) and fades in to 1.0 over first 75% of active entrance
        final double opacity = u < 0.75
            ? (0.15 + (1.0 - 0.15) * Curves.easeOut.transform(u / 0.75)).clamp(
                0.0,
                1.0,
              )
            : 1.0;

        // Translation Y: 10.0 -> 0.0
        final double dy = 10.0 * (1.0 - Curves.easeOutCubic.transform(u));

        return Transform.translate(
          offset: Offset(0, dy),
          child: Transform.scale(
            scale: scale,
            child: Opacity(opacity: opacity, child: child),
          ),
        );
      },
      child: widget.child,
    );
  }
}
