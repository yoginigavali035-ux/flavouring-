import 'package:nutraite/core/brand/brand.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/services/api_service.dart';
import '../../core/constants/api_constants.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/providers/text_scale_provider.dart';
import '../../core/services/health_connect_service.dart';
import '../../core/services/org_features_service.dart';
import 'member_blood_test_screen.dart';
import 'member_navigation.dart';
import 'water_tracker_screen.dart';
import 'activity_log_screen.dart';
import 'assessment_form_screen.dart';
import 'workouts/workout_plan_screen.dart';
import 'member_bottom_nav.dart';
import 'classes/classes_screen.dart';
import 'store/store_screen.dart';
import 'membership/membership_screen.dart';
import 'health/health_screen.dart';
import 'sessions/sessions_screen.dart';
import 'sessions/book_appointment_screen.dart';
import 'notifications/notifications_screen.dart';
import 'notifications/dashboard_notification_popup.dart';
import 'nutrition/nutrition_screen.dart';

class MemberDashboardScreen extends StatefulWidget {
  final Map<String, dynamic>? initialProfile;
  final Map<String, dynamic>? initialHealthData;
  final Map<String, dynamic>? initialWaterData;
  final Map<String, dynamic>? initialActivityData;
  final List<dynamic>? initialMealLogs;
  final Map<String, dynamic>? initialTrainer;
  final List<dynamic>? initialSessions;
  final Map<String, dynamic>? initialPlans;
  final bool autoFetch;
  final Future<OrgFeatureAccess> Function()? onFetchAccess;
  final Future<Map<String, dynamic>> Function()? onFetchBloodTests;
  final BloodTestReportUploader? onUploadBloodTestReport;
  final bool? initialBloodTestTrackingEnabled;
  final List<dynamic>? initialBloodTestReports;
  final List<dynamic>? initialAdvertisements;
  final Future<List<dynamic>> Function()? onFetchAdvertisements;
  final HealthConnectBridge? healthConnectService;

  const MemberDashboardScreen({
    super.key,
    this.initialProfile,
    this.initialHealthData,
    this.initialWaterData,
    this.initialActivityData,
    this.initialMealLogs,
    this.initialTrainer,
    this.initialSessions,
    this.initialPlans,
    this.autoFetch = true,
    this.onFetchAccess,
    this.onFetchBloodTests,
    this.onUploadBloodTestReport,
    this.initialBloodTestTrackingEnabled,
    this.initialBloodTestReports,
    this.initialAdvertisements,
    this.onFetchAdvertisements,
    this.healthConnectService,
  });

  @override
  State<MemberDashboardScreen> createState() => _MemberDashboardScreenState();
}

class _MemberDashboardScreenState extends State<MemberDashboardScreen>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final ScrollController _scrollCtrl = ScrollController();
  final GlobalKey _bloodTestCardKey = GlobalKey();
  String _error = '';
  double _textScaleChoice = 1.0;
  String? _lastIdentityKey;
  int _fetchEpoch = 0;

  Map<String, dynamic> _dashboardData = {};
  Map<String, dynamic>? _profile;
  Map<String, dynamic>? _healthData;
  Map<String, dynamic>? _waterData;
  Map<String, dynamic>? _activityData;
  List<dynamic> _mealLogs = [];
  List<dynamic> _sessions = [];
  int _unreadNotifications = 0;

  // Admin Advertisements Carousel state
  List<dynamic> _advertisements = const [];
  int _currentAdIndex = 0;
  late final PageController _adPageCtrl;
  Timer? _adTimer;
  bool _isAdModalOpen = false;

  // Blood Test Tracking & Reports state (resolved from Organization Access)
  bool _bloodTestTrackingEnabled = false;
  bool _reportsLoaded = false;
  bool _reportsLoadFailed = false;
  List<dynamic> _bloodTestReports = const [];
  List<String> _assignedBloodTests = const [];
  bool _reportsCardAnimated = false;

  // Health Connect Steps state (Step 2 + Step 3: permission + today's Google Fit steps)
  StepsConnectionStatus? _stepsConnectionStatus;
  bool _isRequestingStepsPermission = false;
  bool _isReadingGoogleFitSteps = false;
  int? _googleFitSteps;
  TodayStepsReadStatus _stepsReadStatus = TodayStepsReadStatus.idle;
  int _healthConnectEpoch = 0;

  HealthConnectBridge get _healthConnect =>
      widget.healthConnectService ?? HealthConnectService.instance;

  // Clinic Theme Palette
  static const Color _forestGreen = Color(BrandHex.primary);
  static const Color _paleSage = Color(BrandHex.tint9);
  static const Color _progressTrack = Color(BrandHex.tint1);
  static const Color _warmIvory = Color(0xFFF7F8F1);
  static const Color _darkGreenText = Color(BrandHex.ink);
  static const Color _mutedText = Color(0xFF5B6E64);
  // Theme surfaces (mint cards on a soft cream page).
  static const Color _creamBg = Color(0xFFF6F8F1);
  static const Color _mintCard = Color(BrandHex.tint9);
  static const Color _mintDeep = Color(BrandHex.tint10);
  static const Color _cardBorder = Color(BrandHex.tint6);

  late AnimationController _animCtrl;
  late Animation<double> _fadeAnim;
  late AnimationController _reportsCardAnimCtrl;
  late Animation<double> _reportsCardFadeAnim;
  late Animation<Offset> _reportsCardSlideAnim;
  late Animation<double> _flaskTiltAnim;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _adPageCtrl = PageController();
    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _fadeAnim = CurvedAnimation(parent: _animCtrl, curve: Curves.easeOut);
    _animCtrl.forward();

    _reportsCardAnimCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _reportsCardFadeAnim = CurvedAnimation(
      parent: _reportsCardAnimCtrl,
      curve: const Interval(0.0, 0.40, curve: Curves.easeOut),
    );
    _reportsCardSlideAnim =
        Tween<Offset>(begin: const Offset(0, 8), end: Offset.zero).animate(
          CurvedAnimation(
            parent: _reportsCardAnimCtrl,
            curve: const Interval(0.0, 0.40, curve: Curves.easeOutCubic),
          ),
        );
    _flaskTiltAnim = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(
          begin: 0.0,
          end: -0.14,
        ).chain(CurveTween(curve: Curves.easeOut)),
        weight: 28,
      ),
      TweenSequenceItem(
        tween: Tween(
          begin: -0.14,
          end: 0.11,
        ).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 30,
      ),
      TweenSequenceItem(
        tween: Tween(
          begin: 0.11,
          end: -0.04,
        ).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 22,
      ),
      TweenSequenceItem(
        tween: Tween(
          begin: -0.04,
          end: 0.0,
        ).chain(CurveTween(curve: Curves.easeOut)),
        weight: 20,
      ),
    ]).animate(_reportsCardAnimCtrl);

    _scrollCtrl.addListener(_checkReportsCardVisibility);

    _loadTextScaleChoice();

    if (widget.initialProfile != null) _profile = widget.initialProfile;
    if (widget.initialHealthData != null)
      _healthData = widget.initialHealthData;
    if (widget.initialWaterData != null) _waterData = widget.initialWaterData;
    if (widget.initialActivityData != null)
      _activityData = widget.initialActivityData;
    if (widget.initialMealLogs != null) _mealLogs = widget.initialMealLogs!;
    if (widget.initialSessions != null) _sessions = widget.initialSessions!;
    if (widget.initialPlans != null) {
      _dashboardData = {'currentPlans': widget.initialPlans};
    }
    if (widget.initialBloodTestTrackingEnabled != null) {
      _bloodTestTrackingEnabled = widget.initialBloodTestTrackingEnabled!;
    }
    if (widget.initialBloodTestReports != null) {
      _bloodTestReports = List<dynamic>.from(widget.initialBloodTestReports!);
      _reportsLoaded = true;
    }
    if (widget.initialAdvertisements != null) {
      _advertisements = widget.initialAdvertisements!
          .where((a) => a is Map && a['isActive'] != false)
          .toList();
      if (_advertisements.length > 1) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _startAdAutoScroll(),
        );
      }
    }

    unawaited(_refreshHealthConnectStatus());

    if (widget.autoFetch) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _fetchDashboard());
    } else if (_bloodTestTrackingEnabled) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _checkReportsCardVisibility(),
      );
    }
  }

  String _currentIdentityKey() {
    try {
      final user = context.read<AuthProvider>().nutraUser;
      final uid = (user?['_id'] ?? user?['id'] ?? user?['memberId'] ?? '')
          .toString()
          .trim();
      final orgId =
          (user?['currentOrgId'] ?? user?['organizationAssigned'] ?? '')
              .toString()
              .trim();
      return '$uid|$orgId';
    } catch (_) {
      return '|';
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final key = _currentIdentityKey();
    if (_lastIdentityKey != null && _lastIdentityKey != key) {
      _clearMemberSessionData();
      _lastIdentityKey = key;
      if (widget.autoFetch) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _fetchDashboard());
      }
    } else {
      _lastIdentityKey ??= key;
    }
  }

  void _clearMemberSessionData() {
    _fetchEpoch++;
    OrgFeaturesService.clearCache();
    _reportsCardAnimCtrl.reset();
    _dashboardData = {};
    _profile = null;
    _healthData = null;
    _waterData = null;
    _activityData = null;
    _mealLogs = [];
    _sessions = [];
    _unreadNotifications = 0;
    _bloodTestTrackingEnabled = false;
    _reportsLoaded = false;
    _reportsLoadFailed = false;
    _bloodTestReports = const [];
    _assignedBloodTests = const [];
    _reportsCardAnimated = false;
    _adTimer?.cancel();
    _advertisements = const [];
    _currentAdIndex = 0;
    _healthConnectEpoch++;
    _isRequestingStepsPermission = false;
    _isReadingGoogleFitSteps = false;
    _googleFitSteps = null;
    _stepsReadStatus = TodayStepsReadStatus.idle;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refreshHealthConnectStatus());
    }
  }

  Future<void> _refreshHealthConnectStatus({
    bool readStepsIfConnected = true,
  }) async {
    if (!_healthConnect.isAndroidSupported) {
      if (mounted) {
        setState(() {
          _stepsConnectionStatus = null;
          _isReadingGoogleFitSteps = false;
          _googleFitSteps = null;
          _stepsReadStatus = TodayStepsReadStatus.idle;
        });
      }
      return;
    }

    final int epoch = ++_healthConnectEpoch;
    final status = await _healthConnect.resolveStepsConnectionStatus();
    if (!mounted || epoch != _healthConnectEpoch) return;

    if (status != StepsConnectionStatus.connected) {
      setState(() {
        _stepsConnectionStatus = status;
        _isReadingGoogleFitSteps = false;
        _googleFitSteps = null;
        _stepsReadStatus = TodayStepsReadStatus.idle;
      });
      return;
    }

    setState(() {
      _stepsConnectionStatus = status;
      if (readStepsIfConnected) {
        _isReadingGoogleFitSteps = true;
      }
    });

    if (readStepsIfConnected) {
      await _readTodayGoogleFitSteps(epoch);
    }
  }

  Future<void> _readTodayGoogleFitSteps(int epoch) async {
    final result = await _healthConnect.readTodayGoogleFitSteps();
    if (!mounted || epoch != _healthConnectEpoch) return;

    switch (result.status) {
      case TodayStepsReadStatus.ok:
        setState(() {
          _isReadingGoogleFitSteps = false;
          _stepsConnectionStatus = StepsConnectionStatus.connected;
          _googleFitSteps = result.steps;
          _stepsReadStatus = TodayStepsReadStatus.ok;
        });
        break;
      case TodayStepsReadStatus.noEntries:
        setState(() {
          _isReadingGoogleFitSteps = false;
          _stepsConnectionStatus = StepsConnectionStatus.connected;
          _googleFitSteps = null;
          _stepsReadStatus = TodayStepsReadStatus.noEntries;
        });
        break;
      case TodayStepsReadStatus.permissionRevoked:
        setState(() {
          _isReadingGoogleFitSteps = false;
          _stepsConnectionStatus = StepsConnectionStatus.connectRequired;
          _googleFitSteps = null;
          _stepsReadStatus = TodayStepsReadStatus.idle;
        });
        break;
      case TodayStepsReadStatus.installRequired:
        setState(() {
          _isReadingGoogleFitSteps = false;
          _stepsConnectionStatus = StepsConnectionStatus.installRequired;
          _googleFitSteps = null;
          _stepsReadStatus = TodayStepsReadStatus.idle;
        });
        break;
      case TodayStepsReadStatus.updateRequired:
        setState(() {
          _isReadingGoogleFitSteps = false;
          _stepsConnectionStatus = StepsConnectionStatus.updateRequired;
          _googleFitSteps = null;
          _stepsReadStatus = TodayStepsReadStatus.idle;
        });
        break;
      case TodayStepsReadStatus.unavailable:
        setState(() {
          _isReadingGoogleFitSteps = false;
          _stepsConnectionStatus = StepsConnectionStatus.unavailable;
          _googleFitSteps = null;
          _stepsReadStatus = TodayStepsReadStatus.idle;
        });
        break;
      case TodayStepsReadStatus.failed:
      case TodayStepsReadStatus.idle:
      case TodayStepsReadStatus.loading:
        setState(() {
          _isReadingGoogleFitSteps = false;
          _stepsConnectionStatus = StepsConnectionStatus.connected;
          _googleFitSteps = null;
          _stepsReadStatus = TodayStepsReadStatus.failed;
        });
        break;
    }
  }

  Future<void> _handleStepsActionTap() async {
    final status = _stepsConnectionStatus;
    if (status == null || _isRequestingStepsPermission) return;

    if (status == StepsConnectionStatus.installRequired ||
        status == StepsConnectionStatus.updateRequired) {
      final opened = await _healthConnect.openHealthConnectStore();
      if (!opened && mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text(
                'Open Google Play Store to install or update Health Connect.',
              ),
            ),
          );
      }
      return;
    }

    if (status != StepsConnectionStatus.connectRequired) return;

    setState(() => _isRequestingStepsPermission = true);
    final StepsPermissionRequestResult permResult;
    try {
      final availability = await _healthConnect.checkAvailability();
      if (!mounted) return;
      if (availability != HealthConnectAvailability.available) {
        await _refreshHealthConnectStatus();
        return;
      }

      permResult = await _healthConnect.requestStepsPermissionDetailed();
      if (!mounted) return;
      await _refreshHealthConnectStatus();
    } finally {
      if (mounted) {
        setState(() => _isRequestingStepsPermission = false);
      }
    }
    if (!mounted) return;

    if (_stepsConnectionStatus == StepsConnectionStatus.connectRequired) {
      if (permResult.dialogSuppressed || permResult.errorMessage != null) {
        await _showHealthConnectSettingsDialog();
      } else {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              persist: false,
              duration: const Duration(seconds: 4),
              content: const Text('Steps permission was not granted.'),
              action: SnackBarAction(
                label: 'Settings',
                onPressed: () {
                  unawaited(_healthConnect.openHealthConnectSettings());
                },
              ),
            ),
          );
      }
    }
  }

  Future<void> _showHealthConnectSettingsDialog() async {
    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text(
          'Allow Steps in Health Connect',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            color: _darkGreenText,
            fontSize: 18,
          ),
        ),
        content: const Text(
          'This phone did not open the Health Connect permission popup. '
          'Open Health Connect, select ${Brand.appName}, and turn on Steps read access. '
          'Also make sure Google Fit is syncing with Health Connect.',
          style: TextStyle(fontSize: 13.5, color: _mutedText, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text(
              'Close',
              style: TextStyle(color: _mutedText, fontWeight: FontWeight.w700),
            ),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(dialogCtx);
              await _healthConnect.openHealthConnectSettings();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: _forestGreen,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text(
              'Open Health Connect',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showGoogleFitSyncGuideSheet() async {
    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text(
          'Sync Google Fit Steps',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            color: _darkGreenText,
            fontSize: 18,
          ),
        ),
        content: const Text(
          '${Brand.appName} reads your steps from Google Fit through Health Connect.\n\n'
          '1. Open the Google Fit app → Profile → Settings.\n'
          '2. Turn on "Sync Fit with Health Connect".\n'
          '3. Return here and tap Refresh.',
          style: TextStyle(fontSize: 13.5, color: _mutedText, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text(
              'Close',
              style: TextStyle(color: _mutedText, fontWeight: FontWeight.w700),
            ),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(dialogCtx);
              await _healthConnect.openHealthConnectSettings();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: _forestGreen,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text(
              'Open Health Connect',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  void _checkReportsCardVisibility() {
    if (!mounted || !_bloodTestTrackingEnabled || _reportsCardAnimated) return;
    final ctx = _bloodTestCardKey.currentContext;
    if (ctx == null) return;
    final renderObj = ctx.findRenderObject();
    if (renderObj is! RenderBox || !renderObj.hasSize) return;
    final top = renderObj.localToGlobal(Offset.zero).dy;
    final bottom = top + renderObj.size.height;
    final viewportHeight = MediaQuery.sizeOf(context).height;
    if (top < viewportHeight - 12 && bottom > 0) {
      _reportsCardAnimated = true;
      final disableMotion = MediaQuery.disableAnimationsOf(context);
      if (disableMotion) {
        _reportsCardAnimCtrl.value = 1.0;
      } else {
        _reportsCardAnimCtrl.forward(from: 0.0);
      }
      if (mounted) setState(() {});
    }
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
      final val = prefs.getDouble('nutra_member_text_scale') ?? 1.0;
      if (mounted) {
        setState(() => _textScaleChoice = val);
      }
    } catch (_) {}
  }

  Future<void> _saveTextScaleChoice(double scale) async {
    setState(() => _textScaleChoice = scale);
    final controller = GlobalTextScaleScope.maybeController(context);
    if (controller != null) {
      await controller.setScale(
        scale,
        legacyPrefKey: 'nutra_member_text_scale',
      );
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble('nutra_member_text_scale', scale);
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
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _adTimer?.cancel();
    _adPageCtrl.dispose();
    _scrollCtrl.removeListener(_checkReportsCardVisibility);
    _scrollCtrl.dispose();
    _reportsCardAnimCtrl.dispose();
    _animCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchDashboard() async {
    final epoch = ++_fetchEpoch;
    final identityKey = _currentIdentityKey();
    _lastIdentityKey = identityKey;
    unawaited(_refreshHealthConnectStatus());
    setState(() => _error = '');
    try {
      // 1. Resolve Organization Access first before showing the blood test card or fetching reports.
      final accessFuture = widget.onFetchAccess != null
          ? widget.onFetchAccess!()
          : OrgFeaturesService.getMemberAccess(
              forceRefresh: true,
              scopeKey: identityKey,
            );

      final adsFuture = widget.onFetchAdvertisements != null
          ? widget.onFetchAdvertisements!().catchError((_) => <dynamic>[])
          : _safeGet(ApiConstants.gymAdvertisements);

      final results = await Future.wait<dynamic>([
        accessFuture,
        _safeGet('/api/nutra/member/dashboard'),
        _safeGet('/api/nutra/member/profile'),
        _safeGet('/api/nutra/member/health'),
        _safeGet('/api/nutra/member/water'),
        _safeGet('/api/nutra/member/nutrition/meal'),
        _safeGet('/api/nutra/member/sessions?filter=upcoming'),
        _safeGet('/api/nutra/member/activity'),
        _safeGet(ApiConstants.notificationsUnreadCount),
        adsFuture,
      ]);

      if (!mounted || epoch != _fetchEpoch) return;

      final access = results[0] as OrgFeatureAccess;
      if (results[1]?.data?['success'] == true) {
        _dashboardData = results[1]!.data['data'] ?? {};
      }
      if (results[2]?.data?['success'] == true) {
        _profile = results[2]!.data['data'];
        if (_profile != null && mounted) {
          context.read<AuthProvider>().updateMemberProfileCache(_profile!);
        }
      }
      if (results[3]?.data?['success'] == true) {
        _healthData = results[3]!.data['data'];
      }
      if (results[4]?.data?['success'] == true) {
        _waterData = results[4]!.data['data'];
      }
      if (results[5]?.data?['success'] == true) {
        _mealLogs = results[5]!.data['data'] ?? [];
      }
      if (results[6]?.data?['success'] == true) {
        _sessions = results[6]!.data['data'] ?? [];
      }
      if (results[7]?.data?['success'] == true) {
        _activityData = results[7]!.data['data'];
      }
      if (results[8]?.data?['success'] == true) {
        _unreadNotifications =
            (results[8]!.data['data']?['count'] as num?)?.toInt() ?? 0;
      }

      final dynamic rawAdsResult = results[9];
      List<dynamic>? parsedAds;
      if (rawAdsResult is List) {
        parsedAds = rawAdsResult;
      } else if (rawAdsResult?.data is Map &&
          rawAdsResult.data['data'] is List) {
        parsedAds = rawAdsResult.data['data'] as List;
      }
      if (parsedAds != null) {
        _advertisements = parsedAds
            .where((a) => a is Map && a['isActive'] != false)
            .toList();
        if (_currentAdIndex >= _advertisements.length) {
          _currentAdIndex = 0;
        }
        if (_adPageCtrl.hasClients && _advertisements.isNotEmpty) {
          _adPageCtrl.jumpToPage(_currentAdIndex);
        }
        if (_advertisements.length > 1) {
          _startAdAutoScroll(forceRestart: true);
        } else {
          _adTimer?.cancel();
        }
      }

      if (!access.bloodTestTracking) {
        _bloodTestTrackingEnabled = false;
        _reportsLoaded = false;
        _reportsLoadFailed = false;
        _bloodTestReports = const [];
        _assignedBloodTests = const [];
        _reportsCardAnimated = false;
        _reportsCardAnimCtrl.reset();
        setState(() {});
        return;
      }

      // Access confirmed enabled -> show card and fetch report count.
      final bool wasEnabled = _bloodTestTrackingEnabled;
      _bloodTestTrackingEnabled = true;
      if (!wasEnabled) {
        _reportsLoaded = false;
        _reportsLoadFailed = false;
        _reportsCardAnimated = false;
        _reportsCardAnimCtrl.reset();
      }
      if (mounted) {
        setState(() {});
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _checkReportsCardVisibility(),
        );
      }

      await _refreshBloodTestReports(epoch: epoch);
    } catch (_) {
      if (mounted && epoch == _fetchEpoch) {
        _error = 'Some data could not be loaded. Pull to refresh.';
      }
    } finally {
      if (mounted && epoch == _fetchEpoch) {
        setState(() {});
      }
    }
  }

  Future<void> _refreshBloodTestReports({int? epoch}) async {
    final activeEpoch = epoch ?? _fetchEpoch;
    if (!_bloodTestTrackingEnabled) return;

    try {
      List<dynamic>? loadedReports;
      List<String> loadedAssigned = const [];

      if (widget.onFetchBloodTests != null) {
        final payload = await widget.onFetchBloodTests!();
        final data = payload['data'] is Map
            ? Map<String, dynamic>.from(payload['data'] as Map)
            : payload;
        final rawReports =
            data['bloodTestReports'] ??
            data['uploadedReports'] ??
            data['reports'] ??
            data['uploads'];
        if (rawReports is List) {
          loadedReports = List<dynamic>.from(rawReports);
        }
        final nestedTests = data['bloodTests'] is Map
            ? data['bloodTests'] as Map
            : null;
        final rawAssigned =
            nestedTests?['assignedTests'] ?? data['assignedTests'];
        if (rawAssigned is List) {
          loadedAssigned = rawAssigned
              .map<String>(
                (t) => t is Map
                    ? (t['name'] ?? t['test'] ?? t['testName'] ?? '').toString()
                    : t.toString(),
              )
              .where((t) => t.trim().isNotEmpty)
              .toList();
        }
      } else {
        Map<String, dynamic>? profileMap = _profile != null
            ? Map<String, dynamic>.from(_profile!)
            : null;
        final profileRes = await _safeGet(ApiConstants.nutraMemberProfile);
        if (profileRes?.data is Map && profileRes.data['data'] is Map) {
          profileMap = Map<String, dynamic>.from(
            profileRes.data['data'] as Map,
          );
          _profile = profileMap;
        }

        final dynamic directReports =
            profileMap?['bloodTestReports'] ??
            profileMap?['uploadedReports'] ??
            profileMap?['reports'];
        if (directReports is List) {
          loadedReports = List<dynamic>.from(directReports);
        } else {
          final memberId = (profileMap?['_id'] ?? profileMap?['id'] ?? '')
              .toString();
          if (memberId.isNotEmpty) {
            final detailRes = await _safeGet(
              ApiConstants.nutraMemberDetail(memberId),
            );
            if (detailRes?.data is Map && detailRes.data['data'] is Map) {
              final detailData = detailRes.data['data'] as Map;
              final detailReports =
                  detailData['bloodTestReports'] ?? detailData['reports'];
              if (detailReports is List) {
                loadedReports = List<dynamic>.from(detailReports);
              }
            }
          }
          // Treat successful profile resolution with no reports field as empty only after profile succeeded
          loadedReports ??= profileMap != null ? const [] : null;
        }

        final nestedTests = profileMap?['bloodTests'] is Map
            ? profileMap!['bloodTests'] as Map
            : null;
        final rawAssigned = nestedTests?['assignedTests'];
        if (rawAssigned is List) {
          loadedAssigned = rawAssigned
              .map<String>(
                (t) => t is Map
                    ? (t['name'] ?? t['test'] ?? t['testName'] ?? '').toString()
                    : t.toString(),
              )
              .where((t) => t.trim().isNotEmpty)
              .toList();
        }
      }

      if (!mounted || activeEpoch != _fetchEpoch) return;
      setState(() {
        if (loadedReports != null) {
          _bloodTestReports = loadedReports;
          _reportsLoaded = true;
          _reportsLoadFailed = false;
        } else {
          _reportsLoadFailed = true;
        }
        _assignedBloodTests = loadedAssigned;
      });
    } catch (_) {
      if (mounted && activeEpoch == _fetchEpoch) {
        setState(() => _reportsLoadFailed = true);
      }
    }
  }

  Future<dynamic> _safeGet(String path) async {
    try {
      return await ApiService.get(path);
    } catch (_) {
      return null;
    }
  }

  // -- Getters ---------------------------------------------------------------

  String get _userName {
    final auth = context.read<AuthProvider>();
    final user = auth.nutraUser;
    final name = _profile?['name'] ?? user?['name'] ?? '';
    return name.isNotEmpty ? name : 'Member';
  }

  String get _membershipStatus {
    final s =
        _profile?['status'] ??
        _dashboardData['membership']?['status'] ??
        _dashboardData['status'];
    if (s != null && s.toString().isNotEmpty) {
      final raw = s.toString();
      if (raw.toLowerCase() == 'active') return 'Active Patient';
      return raw.substring(0, 1).toUpperCase() + raw.substring(1);
    }
    return 'Active Patient';
  }

  String get _greeting {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  double get _weightVal =>
      double.tryParse(_profile?['weight']?.toString() ?? '0') ?? 0;
  String get _weightStr => _weightVal > 0
      ? '${_weightVal.toStringAsFixed(_weightVal.truncateToDouble() == _weightVal ? 0 : 1)} kg'
      : '— kg';

  double get _bmiVal =>
      double.tryParse(
        (_profile?['bmi'] ?? _healthData?['bmi'] ?? '0').toString(),
      ) ??
      0;
  String get _bmiStr => _bmiVal > 0 ? _bmiVal.toStringAsFixed(1) : '—';
  String get _bmiCat =>
      _healthData?['category'] ??
      (_bmiVal > 0 ? _bmiCategory(_bmiVal) : 'Not recorded');

  String _bmiCategory(double b) {
    if (b < 18.5) return 'Underweight';
    if (b < 25.0) return 'Normal';
    if (b < 30.0) return 'Overweight';
    return 'Obese';
  }

  int get _totalCal => _mealLogs.fold(
    0,
    (s, m) => s + (int.tryParse(m['calories']?.toString() ?? '0') ?? 0),
  );

  int get _waterGlasses => (_waterData?['totalGlasses'] ?? 0) as int;
  int get _waterGoal => (_waterData?['goal'] ?? 8) as int;
  int get _steps => (_activityData?['steps'] ?? 0) as int;
  int get _burned => (_activityData?['caloriesBurned'] ?? 0) as int;
  int get _upcomingSessionsCount => _sessions.length;
  static const int _calGoal = 2000;
  static const int _stepsGoal = 10000;

  String get _stepsDisplayText {
    final goalFormatted = NumberFormat('#,###').format(_stepsGoal);
    if (_stepsConnectionStatus == StepsConnectionStatus.connected) {
      if (_stepsReadStatus == TodayStepsReadStatus.failed) {
        return '— / $goalFormatted';
      }
      if (_stepsReadStatus == TodayStepsReadStatus.noEntries) {
        return '0 / $goalFormatted';
      }
      if (_googleFitSteps != null) {
        return '$_googleFitSteps / $goalFormatted';
      }
      return '— / $goalFormatted';
    }
    return '$_steps / $goalFormatted';
  }

  double get _stepsProgressValue {
    if (_stepsGoal <= 0) return 0.0;
    if (_stepsConnectionStatus == StepsConnectionStatus.connected) {
      if (_stepsReadStatus == TodayStepsReadStatus.ok &&
          _googleFitSteps != null) {
        return (_googleFitSteps! / _stepsGoal).clamp(0.0, 1.0);
      }
      return 0.0;
    }
    return (_steps / _stepsGoal).clamp(0.0, 1.0);
  }

  // -- Build -----------------------------------------------------------------

  static const List<BoxShadow> _softShadow = [
    BoxShadow(color: Color(0x0F014024), blurRadius: 14, offset: Offset(0, 4)),
  ];

  /// Rounded theme card used by every dashboard section.
  Widget _themedCard({
    required Widget child,
    Color color = Colors.white,
    Gradient? gradient,
    EdgeInsetsGeometry padding = const EdgeInsets.all(16),
    double radius = 18,
    bool shadow = true,
  }) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: gradient == null ? color : null,
        gradient: gradient,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: _cardBorder),
        boxShadow: shadow ? _softShadow : null,
      ),
      child: child,
    );
  }

  Widget _sectionTitle(String text) => Text(
    text,
    style: const TextStyle(
      fontSize: 18,
      fontWeight: FontWeight.w800,
      color: _darkGreenText,
      letterSpacing: -0.3,
    ),
  );

  @override
  Widget build(BuildContext context) {
    context.watch<AuthProvider>();
    final phoneScale = MediaQuery.textScalerOf(context).scale(1.0);
    final double effectiveScale = GlobalTextScaleScope.isActive(context)
        ? phoneScale
        : phoneScale * _textScaleChoice;
    final bottomSafePad = MediaQuery.paddingOf(context).bottom;

    return _applyLocalFallbackTextScale(
      context,
      DashboardNotificationHost(
        enabled: widget.autoFetch,
        roleOverride: 'nutra_member',
        onUnreadCountChanged: (count) {
          if (mounted && _unreadNotifications != count) {
            setState(() => _unreadNotifications = count);
          }
        },
        child: Scaffold(
          key: _scaffoldKey,
          drawer: const NutraMemberDrawer(currentRoute: 'Dashboard'),
          backgroundColor: _creamBg,
          bottomNavigationBar: const MemberBottomNav(activeIndex: -1),
          body: FadeTransition(
            opacity: _fadeAnim,
            child: RefreshIndicator(
              color: _forestGreen,
              backgroundColor: Colors.white,
              onRefresh: _fetchDashboard,
              child: CustomScrollView(
                key: const PageStorageKey<String>('member_dashboard_scroll'),
                controller: _scrollCtrl,
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  _sliverHeader(),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        20,
                        18,
                        20,
                        48 + bottomSafePad,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_error.isNotEmpty) ...[
                            _errorBanner(),
                            const SizedBox(height: 14),
                          ],
                          // 1. Greeting directly on page
                          _greetingSection(effectiveScale),
                          const SizedBox(height: 18),
                          // 2. Primary Actions: Online Consultation & Book Appointment
                          _primaryActionsRow(effectiveScale),
                          // 3. Advertisements (when active)
                          if (_advertisements.isNotEmpty) ...[
                            const SizedBox(height: 24),
                            _advertisementsSection(),
                          ],
                          const SizedBox(height: 18),
                          // 4. Today's Goals
                          _todaysGoalsSection(),
                          const SizedBox(height: 18),
                          // 5. Health Overview (2x2 tiles on a mint card)
                          _healthOverviewSection(effectiveScale),
                          if (_bloodTestTrackingEnabled) ...[
                            const SizedBox(height: 14),
                            // 6. Blood Test Tracking & Reports
                            _bloodTestReportsCard(effectiveScale),
                          ],
                          const SizedBox(height: 22),
                          // 7. Quick Actions (2 per row, mint tiles)
                          _quickActionsSection(effectiveScale),
                          const SizedBox(height: 16),
                          // 8. My Membership Plan (Full width card)
                          _membershipPlanCard(effectiveScale),
                        ],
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
  }

  Future<void> _refreshUnreadNotifications() async {
    try {
      final res = await ApiService.get(ApiConstants.notificationsUnreadCount);
      if (res.data is Map && res.data['success'] == true && mounted) {
        final count = res.data['count'] ?? res.data['unreadCount'] ?? 0;
        setState(() {
          _unreadNotifications = count is int
              ? count
              : int.tryParse(count.toString()) ?? 0;
        });
      }
    } catch (_) {}
  }

  // ── 1. Forest Green App Bar ──────────────────────────────────────────────

  Widget _sliverHeader() {
    return SliverAppBar(
      backgroundColor: _forestGreen,
      pinned: true,
      elevation: 0,
      expandedHeight: 64,
      toolbarHeight: 64,
      automaticallyImplyLeading: false,
      titleSpacing: 0,
      title: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(
          children: [
            // Hamburger menu button
            _headerIconButton(
              icon: Icons.menu_rounded,
              tooltip: 'Menu',
              onTap: () => _scaffoldKey.currentState?.openDrawer(),
            ),
            // Clinic Logo inside circular white badge
            Container(
              width: 32,
              height: 32,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
              padding: const EdgeInsets.all(4),
              child: Image.asset(
                Brand.logoAsset,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => Image.asset(
                  Brand.logoAsset,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const Icon(
                    Icons.local_hospital_rounded,
                    color: _forestGreen,
                    size: 20,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 7),
            // App Title — scales down smoothly so full name stays visible without ellipsis
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    Brand.appName,
                    style: const TextStyle(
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
            const SizedBox(width: 4),
            // Aa Text-Size Selector Button
            _textScaleButton(),
            // Notification Bell with Badge
            Stack(
              clipBehavior: Clip.none,
              children: [
                _headerIconButton(
                  icon: Icons.notifications_none_rounded,
                  tooltip: 'Notifications',
                  onTap: () =>
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const NotificationsScreen(),
                        ),
                      ).then((_) {
                        if (mounted && widget.autoFetch) {
                          _refreshUnreadNotifications();
                        }
                      }),
                ),
                if (_unreadNotifications > 0)
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(
                        color: Color(0xFFEF4444),
                        shape: BoxShape.circle,
                      ),
                      constraints: const BoxConstraints(
                        minWidth: 8,
                        minHeight: 8,
                      ),
                    ),
                  ),
              ],
            ),
            // Refresh Button
            _headerIconButton(
              icon: Icons.refresh_rounded,
              tooltip: 'Refresh',
              onTap: _fetchDashboard,
            ),
          ],
        ),
      ),
    );
  }

  Widget _headerIconButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            child: Center(child: Icon(icon, color: Colors.white, size: 24)),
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
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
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
    showModalBottomSheet(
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
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Text Size',
                          style: TextStyle(
                            color: _darkGreenText,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.close_rounded,
                            color: _mutedText,
                          ),
                          onPressed: () => Navigator.pop(sheetContext),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Choose your preferred reading size across the member dashboard.',
                      style: TextStyle(color: _mutedText, fontSize: 13),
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
                    // Live Preview Box
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: _warmIvory,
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
                                color: _mutedText,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${Brand.appName} Member',
                              style: TextStyle(
                                color: _darkGreenText,
                                fontSize: 18 * tempScale,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              "Online Consultation • Today's Goals",
                              style: TextStyle(
                                color: _forestGreen,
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
                          backgroundColor: _forestGreen,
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
                ? _forestGreen.withValues(alpha: 0.12)
                : const Color(0xFFF1F5F2),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? _forestGreen : const Color(0xFFE2E8F0),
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
                  color: selected ? _forestGreen : _darkGreenText,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected ? _forestGreen : _mutedText,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _errorBanner() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFCA5A5)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.info_outline_rounded,
            color: Color(0xFFDC2626),
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _error,
              style: const TextStyle(color: Color(0xFFDC2626), fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  // ── 2. Greeting Section (Direct on Page) ──────────────────────────────────

  Widget _greetingSection(double effectiveScale) {
    final dateStr = DateFormat('EEE, d MMM').format(DateTime.now());

    return _themedCard(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      radius: 20,
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(BrandHex.tint4), Color(0xFFF7FBF4)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$_greeting,',
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: _mutedText,
              letterSpacing: -0.1,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            _userName,
            style: TextStyle(
              fontSize: 27 * (effectiveScale > 1.25 ? 0.88 : 1.0),
              fontWeight: FontWeight.w800,
              color: _darkGreenText,
              letterSpacing: -0.6,
              height: 1.15,
            ),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                _membershipStatus,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: _mutedText,
                ),
              ),
              const Text(
                '•',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: _mutedText,
                ),
              ),
              Text(
                dateStr,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: _mutedText,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── 3. Primary Actions (Online Consultation & Book Appointment) ──────────

  Widget _primaryActionsRow(double effectiveScale) {
    final bool singleCol = effectiveScale >= 1.45;
    final card1 = _primaryActionButton(
      title: 'Online\nConsultation',
      bgColor: _forestGreen,
      textColor: Colors.white,
      icon: const Icon(Icons.videocam_outlined, color: Colors.white, size: 26),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const SessionsScreen()),
      ),
    );
    final card2 = _primaryActionButton(
      title: 'Book\nAppointment',
      bgColor: _mintCard,
      textColor: _darkGreenText,
      icon: const Icon(
        Icons.calendar_today_outlined,
        color: _forestGreen,
        size: 22,
      ),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const BookAppointmentScreen()),
      ),
    );

    if (singleCol) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [card1, const SizedBox(height: 10), card2],
      );
    }

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: card1),
          const SizedBox(width: 12),
          Expanded(child: card2),
        ],
      ),
    );
  }

  Widget _primaryActionButton({
    required String title,
    required Color bgColor,
    required Color textColor,
    required Widget icon,
    required VoidCallback onTap,
  }) {
    final bool filled = bgColor == _forestGreen;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        boxShadow: filled
            ? const [
                BoxShadow(
                  color: Color(0x33014024),
                  blurRadius: 14,
                  offset: Offset(0, 6),
                ),
              ]
            : _softShadow,
      ),
      child: Material(
        color: bgColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: filled ? BorderSide.none : const BorderSide(color: _cardBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 80),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: textColor,
                      height: 1.2,
                      letterSpacing: -0.2,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                icon,
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── 4. Today's Goals ─────────────────────────────────────────────────────

  Widget _todaysGoalsSection() {
    return _themedCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            decoration: const BoxDecoration(
              color: _mintCard,
              borderRadius: BorderRadius.vertical(top: Radius.circular(17)),
            ),
            child: _sectionTitle("Today's Goals"),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Water Row
                _goalRow(
                  icon: const Icon(
                    Icons.water_drop_outlined,
                    color: _forestGreen,
                    size: 24,
                  ),
                  title: 'Water',
                  currentStr: '$_waterGlasses / $_waterGoal glasses',
                  progress: _waterGoal > 0
                      ? (_waterGlasses / _waterGoal).clamp(0.0, 1.0)
                      : 0.0,
                ),
                const SizedBox(height: 16),
                // Calories Row
                _goalRow(
                  icon: const Icon(
                    Icons.restaurant_outlined,
                    color: _forestGreen,
                    size: 24,
                  ),
                  title: 'Calories',
                  currentStr:
                      '$_totalCal / ${NumberFormat('#,###').format(_calGoal)} kcal',
                  progress: _calGoal > 0
                      ? (_totalCal / _calGoal).clamp(0.0, 1.0)
                      : 0.0,
                ),
                const SizedBox(height: 16),
                // Steps Row
                _goalRow(
                  icon: const _OutlineRunnerIcon(),
                  title: 'Steps',
                  titleAction: _buildStepsConnectionBadge(),
                  currentStr: _stepsDisplayText,
                  progress: _stepsProgressValue,
                  statusNote: _buildStepsStatusNote(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget? _buildStepsStatusNote() {
    if (_stepsConnectionStatus != StepsConnectionStatus.connected) {
      return null;
    }

    if (_isReadingGoogleFitSteps && _googleFitSteps == null) {
      return const Text(
        'Syncing Google Fit steps...',
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: _mutedText,
        ),
      );
    }

    if (_stepsReadStatus == TodayStepsReadStatus.noEntries) {
      return InkWell(
        onTap: _showGoogleFitSyncGuideSheet,
        borderRadius: BorderRadius.circular(6),
        child: const Text(
          'No Google Fit steps synced yet',
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: _mutedText,
            decoration: TextDecoration.underline,
            decorationColor: _mutedText,
          ),
        ),
      );
    }

    if (_stepsReadStatus == TodayStepsReadStatus.failed) {
      return Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 2,
        children: [
          const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.error_outline_rounded,
                size: 13.5,
                color: Color(0xFFB91C1C),
              ),
              SizedBox(width: 4),
              Flexible(
                child: Text(
                  "Couldn't read Google Fit steps",
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFFB91C1C),
                  ),
                ),
              ),
            ],
          ),
          InkWell(
            onTap: _isReadingGoogleFitSteps
                ? null
                : () => unawaited(_refreshHealthConnectStatus()),
            borderRadius: BorderRadius.circular(6),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: Text(
                'Retry',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: _forestGreen,
                ),
              ),
            ),
          ),
        ],
      );
    }

    return null;
  }

  Widget? _buildStepsConnectionBadge() {
    final status = _stepsConnectionStatus;
    if (status == null || status == StepsConnectionStatus.checking) {
      return null;
    }

    switch (status) {
      case StepsConnectionStatus.connected:
        return Container(
          key: const ValueKey<String>('steps_connection_action'),
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
          decoration: BoxDecoration(
            color: _paleSage,
            borderRadius: BorderRadius.circular(999),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.check_rounded, size: 13.5, color: _forestGreen),
              SizedBox(width: 4),
              Flexible(
                child: Text(
                  'Connected',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: _forestGreen,
                  ),
                ),
              ),
            ],
          ),
        );

      case StepsConnectionStatus.connectRequired:
        return Material(
          color: Colors.transparent,
          child: InkWell(
            key: const ValueKey<String>('steps_connection_action'),
            onTap: _isRequestingStepsPermission ? null : _handleStepsActionTap,
            borderRadius: BorderRadius.circular(999),
            child: Ink(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: _forestGreen,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_isRequestingStepsPermission)
                    const SizedBox(
                      width: 11,
                      height: 11,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.8,
                        color: Colors.white,
                      ),
                    )
                  else
                    const Icon(
                      Icons.link_rounded,
                      size: 13,
                      color: Colors.white,
                    ),
                  const SizedBox(width: 4),
                  const Flexible(
                    child: Text(
                      'Connect steps',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );

      case StepsConnectionStatus.installRequired:
      case StepsConnectionStatus.updateRequired:
        final label = status == StepsConnectionStatus.installRequired
            ? 'Install Health Connect'
            : 'Update Health Connect';
        return Material(
          color: Colors.transparent,
          child: InkWell(
            key: const ValueKey<String>('steps_connection_action'),
            onTap: _handleStepsActionTap,
            borderRadius: BorderRadius.circular(999),
            child: Ink(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(BrandHex.tint9),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: _forestGreen.withValues(alpha: 0.45)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.system_update_rounded,
                    size: 13,
                    color: _forestGreen,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      label,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: _forestGreen,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );

      case StepsConnectionStatus.unavailable:
        return Container(
          key: const ValueKey<String>('steps_connection_action'),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: const Color(0xFFF1F5F2),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: const Color(BrandHex.tint7)),
          ),
          child: const Text(
            'Health Connect unavailable',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: _mutedText,
            ),
          ),
        );

      case StepsConnectionStatus.checking:
        return null;
    }
  }

  Widget _goalRow({
    required Widget icon,
    required String title,
    required String currentStr,
    required double progress,
    Widget? titleAction,
    Widget? statusNote,
  }) {
    final Widget progressBar = ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: Container(
        height: 8,
        color: _progressTrack,
        child: Align(
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: progress.clamp(0.0, 1.0),
            child: Container(
              decoration: BoxDecoration(
                color: _forestGreen,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
        ),
      ),
    );

    final Widget titleGroup = Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 4,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: _darkGreenText,
            letterSpacing: -0.2,
          ),
        ),
        ?titleAction,
      ],
    );

    final Widget valueText = Text(
      currentStr,
      style: const TextStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.w500,
        color: _mutedText,
      ),
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(width: 28, child: Center(child: icon)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [titleGroup, valueText],
                ),
              ),
              const SizedBox(height: 7),
              progressBar,
              if (statusNote != null) ...[
                const SizedBox(height: 5),
                statusNote,
              ],
            ],
          ),
        ),
      ],
    );
  }

  // ── 5. Health Overview ───────────────────────────────────────────────────

  Widget _healthOverviewSection(double effectiveScale) {
    final bool singleCol = effectiveScale >= 1.45;
    final weightCell = _healthMetricCell(
      label: 'Weight',
      value: _weightStr,
      subtitle: _weightVal > 0 ? 'Recorded' : 'Not recorded',
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const HealthScreen()),
      ),
    );
    final bmiCell = _healthMetricCell(
      label: 'BMI',
      value: _bmiStr,
      subtitle: _bmiVal > 0 ? _bmiCat : 'Not recorded',
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const HealthScreen()),
      ),
    );
    final sessionsCell = _healthMetricCell(
      label: 'Sessions',
      value: '$_upcomingSessionsCount',
      subtitle: null,
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const SessionsScreen()),
      ),
    );
    final burnedCell = _healthMetricCell(
      label: 'Calories Burned',
      value: '$_burned kcal',
      subtitle: null,
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const HealthScreen()),
      ),
    );

    return _themedCard(
      color: _mintCard,
      radius: 20,
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: _sectionTitle('Health Overview'),
          ),
          const SizedBox(height: 12),
          if (singleCol) ...[
            weightCell,
            const SizedBox(height: 10),
            bmiCell,
            const SizedBox(height: 10),
            sessionsCell,
            const SizedBox(height: 10),
            burnedCell,
          ] else ...[
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: weightCell),
                  const SizedBox(width: 10),
                  Expanded(child: bmiCell),
                ],
              ),
            ),
            const SizedBox(height: 10),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: sessionsCell),
                  const SizedBox(width: 10),
                  Expanded(child: burnedCell),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _healthMetricCell({
    required String label,
    required String value,
    String? subtitle,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: _cardBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: _mutedText,
                ),
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: _darkGreenText,
                    letterSpacing: -0.4,
                  ),
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: _mutedText,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // ── 5b. Blood Test Tracking & Reports Card ──────────────────────────────

  String get _reportCountText {
    if (_reportsLoadFailed) return 'Reports unavailable';
    if (!_reportsLoaded) return 'Loading reports...';
    final count = _bloodTestReports.length;
    return '$count report${count == 1 ? '' : 's'} uploaded';
  }

  Future<void> _openManageReports() async {
    await Navigator.push<int>(
      context,
      MaterialPageRoute(
        builder: (_) => MemberBloodTestScreen(
          assignedTests: _assignedBloodTests,
          uploadedCount: _bloodTestReports.length,
          initialReports: _reportsLoaded ? _bloodTestReports : null,
          onFetchReports: widget.onFetchBloodTests,
          onUploadReport: widget.onUploadBloodTestReport,
          onRefresh: () => _refreshBloodTestReports(),
        ),
      ),
    );
    if (mounted) {
      await _refreshBloodTestReports();
    }
  }

  Widget _bloodTestReportsCard(double effectiveScale) {
    final bool disableMotion = MediaQuery.disableAnimationsOf(context);
    final Widget flaskWidget = AnimatedBuilder(
      animation: _flaskTiltAnim,
      builder: (_, child) => Transform.rotate(
        angle: disableMotion ? 0.0 : _flaskTiltAnim.value,
        child: child,
      ),
      child: const _GreenFlaskIcon(size: 26),
    );

    final Widget countRow = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!_reportsLoaded && !_reportsLoadFailed) ...[
          const SizedBox(
            width: 11,
            height: 11,
            child: CircularProgressIndicator(
              strokeWidth: 1.8,
              color: _forestGreen,
            ),
          ),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Text(
            _reportCountText,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: _mutedText,
            ),
          ),
        ),
      ],
    );

    final Widget manageAction = _actionChevronLink(
      'Manage reports',
      fontSize: 13,
    );

    final Widget rowBody = Material(
      key: _bloodTestCardKey,
      color: _mintCard,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: _cardBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _openManageReports,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          child: LayoutBuilder(
            builder: (_, constraints) {
              final bool stackAction =
                  constraints.maxWidth < 300 || effectiveScale >= 1.25;
              final Widget titleAndCount = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Blood Test Tracking & Reports',
                    softWrap: true,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: _darkGreenText,
                      letterSpacing: -0.2,
                      height: 1.22,
                    ),
                  ),
                  const SizedBox(height: 3),
                  countRow,
                  if (stackAction) ...[const SizedBox(height: 8), manageAction],
                ],
              );

              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  SizedBox(width: 28, child: Center(child: flaskWidget)),
                  const SizedBox(width: 12),
                  Expanded(child: titleAndCount),
                  if (!stackAction) ...[
                    const SizedBox(width: 10),
                    manageAction,
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );

    if (disableMotion) {
      return rowBody;
    }

    return AnimatedBuilder(
      animation: _reportsCardAnimCtrl,
      builder: (_, child) {
        final double opacity = _reportsCardAnimated
            ? _reportsCardFadeAnim.value
            : 0.0;
        final Offset offset = _reportsCardAnimated
            ? _reportsCardSlideAnim.value
            : const Offset(0, 8);
        return Opacity(
          opacity: opacity.clamp(0.0, 1.0),
          child: Transform.translate(offset: offset, child: child),
        );
      },
      child: rowBody,
    );
  }

  // ── 6. Quick Actions ─────────────────────────────────────────────────────

  Widget _quickActionsSection(double effectiveScale) {
    final bool singleCol = effectiveScale >= 1.45;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Quick Actions'),
        const SizedBox(height: 12),
        // Row 1: Meal Plans | Workouts
        _buildActionRow(
          singleCol: singleCol,
          left: _quickActionItem(
            title: 'Meal Plans',
            icon: const _OutlineBowlIcon(),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const NutritionScreen()),
            ),
          ),
          right: _quickActionItem(
            title: 'Workouts',
            icon: const _OutlineDumbbellIcon(),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const WorkoutPlanScreen()),
            ),
          ),
        ),
        const SizedBox(height: 10),
        // Row 2: Classes | Store
        _buildActionRow(
          singleCol: singleCol,
          left: _quickActionItem(
            title: 'Classes',
            icon: const Icon(
              Icons.calendar_today_outlined,
              color: _forestGreen,
              size: 22,
            ),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ClassesScreen()),
            ),
          ),
          right: _quickActionItem(
            title: 'Store',
            icon: const Icon(
              Icons.shopping_bag_outlined,
              color: _forestGreen,
              size: 22,
            ),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const StoreScreen()),
            ),
          ),
        ),
        const SizedBox(height: 10),
        // Row 3: My Health | My Sessions
        _buildActionRow(
          singleCol: singleCol,
          left: _quickActionItem(
            title: 'My Health',
            icon: const _OutlineHeartPulseIcon(),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const HealthScreen()),
            ),
          ),
          right: _quickActionItem(
            title: 'My Sessions',
            icon: const _OutlineCalendarClockIcon(),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SessionsScreen()),
            ),
          ),
        ),
        const SizedBox(height: 10),
        // Row 4: Hydration and Activity | Assessment Form
        _buildActionRow(
          singleCol: singleCol,
          left: _quickActionItem(
            title: 'Hydration and Activity',
            icon: const Icon(
              Icons.water_drop_outlined,
              color: _forestGreen,
              size: 22,
            ),
            onTap: () => _showHydrationActivitySheet(context),
          ),
          right: _quickActionItem(
            title: 'Assessment Form',
            icon: const Icon(
              Icons.assignment_turned_in_outlined,
              color: _forestGreen,
              size: 22,
            ),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const AssessmentFormScreen()),
            ),
          ),
        ),
      ],
    );
  }

  void _showHydrationActivitySheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Hydration & Activity',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: _darkGreenText,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, color: _mutedText),
                  onPressed: () => Navigator.pop(sheetCtx),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Material(
              color: Colors.transparent,
              child: ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE0F2FE),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.water_drop_rounded,
                    color: Color(0xFF0284C7),
                  ),
                ),
                title: const Text(
                  'Hydration Tracker',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: _darkGreenText,
                  ),
                ),
                subtitle: const Text(
                  'Log water glasses and track hydration targets',
                ),
                trailing: const Icon(
                  Icons.chevron_right_rounded,
                  color: _mutedText,
                ),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const WaterTrackerScreen(),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Material(
              color: Colors.transparent,
              child: ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFDCFCE7),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.directions_run_rounded,
                    color: Color(0xFF16A34A),
                  ),
                ),
                title: const Text(
                  'Activity Log',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: _darkGreenText,
                  ),
                ),
                subtitle: const Text(
                  'Record steps, workouts, and calories burned',
                ),
                trailing: const Icon(
                  Icons.chevron_right_rounded,
                  color: _mutedText,
                ),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const ActivityLogScreen(),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionRow({
    required bool singleCol,
    required Widget left,
    required Widget right,
  }) {
    if (singleCol) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [left, const SizedBox(height: 10), right],
      );
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: left),
          const SizedBox(width: 10),
          Expanded(child: right),
        ],
      ),
    );
  }

  Widget _quickActionItem({
    required String title,
    required Widget icon,
    required VoidCallback onTap,
  }) {
    return Material(
      color: _mintCard,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: _cardBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox(width: 26, child: Center(child: icon)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: _darkGreenText,
                    letterSpacing: -0.15,
                    height: 1.2,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── 7. My Membership Plan (Full-Width Row) ───────────────────────────────

  Widget _membershipPlanCard(double effectiveScale) {
    final bool stackAction = effectiveScale >= 1.35;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _cardBorder),
        boxShadow: _softShadow,
        gradient: const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [_mintDeep, Color(BrandHex.tintPale)],
        ),
      ),
      child: Material(
        color: Colors.transparent,
        clipBehavior: Clip.antiAlias,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const MembershipScreen(initialTab: 0),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
            child: stackAction
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(
                            Icons.badge_outlined,
                            color: _forestGreen,
                            size: 26,
                          ),
                          SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'My Membership Plan',
                              style: TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w800,
                                color: _darkGreenText,
                                letterSpacing: -0.2,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Padding(
                        padding: const EdgeInsets.only(left: 38),
                        child: _viewPlanButton(),
                      ),
                    ],
                  )
                : Row(
                    children: [
                      const Icon(
                        Icons.badge_outlined,
                        color: _forestGreen,
                        size: 26,
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Text(
                          'My Membership Plan',
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            color: _darkGreenText,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _viewPlanButton(),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _viewPlanButton() => _actionChevronLink('View plan');

  Widget _actionChevronLink(String label, {double fontSize = 13.5}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(
            label,
            style: TextStyle(
              color: _forestGreen,
              fontWeight: FontWeight.w700,
              fontSize: fontSize,
            ),
          ),
        ),
        const SizedBox(width: 2),
        const Icon(Icons.chevron_right_rounded, color: _forestGreen, size: 18),
      ],
    );
  }

  // ── Admin Advertisements Carousel ────────────────────────────────────────

  void _startAdAutoScroll({bool forceRestart = false}) {
    if (forceRestart) {
      _adTimer?.cancel();
      _adTimer = null;
    }
    if (!mounted || _advertisements.length <= 1 || _isAdModalOpen) return;
    _adTimer ??= Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || _advertisements.length <= 1 || _isAdModalOpen) return;
      final next = (_currentAdIndex + 1) % _advertisements.length;
      if (_adPageCtrl.hasClients) {
        _adPageCtrl.animateToPage(
          next,
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeInOut,
        );
      }
    });
  }

  void _pauseAdAutoScroll() {
    _adTimer?.cancel();
    _adTimer = null;
  }

  void _resumeAdAutoScroll() {
    if (!mounted || _advertisements.length <= 1 || _isAdModalOpen) return;
    _startAdAutoScroll();
  }

  String _resolveAdMediaUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.startsWith('http://') ||
        trimmed.startsWith('https://') ||
        trimmed.startsWith('assets/')) {
      return trimmed;
    }
    final base = ApiConstants.imageBaseUrl.replaceAll(RegExp(r'/+$'), '');
    final cleaned = trimmed.replaceAll(RegExp(r'^/+'), '');
    return '$base/$cleaned';
  }

  Widget _advertisementsSection() {
    if (_advertisements.isEmpty) {
      return const SizedBox.shrink();
    }

    final int total = _advertisements.length;
    final int safeIndex = _currentAdIndex.clamp(0, total - 1);
    final bool isMultiple = total > 1;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Expanded(
              child: Text(
                'Advertisements',
                style: TextStyle(
                  color: _darkGreenText,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Text(
              '${safeIndex + 1}/$total',
              style: const TextStyle(
                color: _mutedText,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Listener(
          onPointerDown: (_) => _pauseAdAutoScroll(),
          onPointerUp: (_) => _resumeAdAutoScroll(),
          onPointerCancel: (_) => _resumeAdAutoScroll(),
          child: LayoutBuilder(
            builder: (_, constraints) {
              final double bannerHeight = (constraints.maxWidth * 9 / 16).clamp(
                160.0,
                220.0,
              );
              return SizedBox(
                height: bannerHeight,
                child: PageView.builder(
                  controller: _adPageCtrl,
                  itemCount: total,
                  physics: isMultiple
                      ? const BouncingScrollPhysics()
                      : const NeverScrollableScrollPhysics(),
                  onPageChanged: (i) {
                    setState(() => _currentAdIndex = i);
                    _startAdAutoScroll(forceRestart: true);
                  },
                  itemBuilder: (context, index) {
                    return _buildAdBannerSlide(_advertisements[index]);
                  },
                ),
              );
            },
          ),
        ),
        if (isMultiple) ...[
          const SizedBox(height: 10),
          _buildAdProgressDots(total, safeIndex),
        ],
      ],
    );
  }

  Widget _buildAdBannerSlide(dynamic ad) {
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

    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: GestureDetector(
        onTap: () {
          if (isVideo) {
            _openAd(ad);
          } else {
            _openFullScreenImage(ad);
          }
        },
        child: _buildAdMedia(ad, isVideo, fileUrl, duration, isPortrait),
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
    final thumbUrl = _resolveAdMediaUrl((ad['thumbnailUrl'] ?? '').toString());
    final resolvedFile = _resolveAdMediaUrl(fileUrl);

    if (isVideo) {
      return Stack(
        fit: StackFit.expand,
        alignment: Alignment.center,
        children: [
          if (thumbUrl.startsWith('assets/'))
            Image.asset(thumbUrl, fit: BoxFit.cover)
          else if (thumbUrl.isNotEmpty)
            Image.network(
              thumbUrl,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => _buildVideoFallbackPoster(),
            )
          else if (resolvedFile.isNotEmpty &&
              !resolvedFile.toLowerCase().endsWith('.mp4') &&
              !resolvedFile.toLowerCase().endsWith('.mov'))
            Image.network(
              resolvedFile,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => _buildVideoFallbackPoster(),
            )
          else
            _buildVideoFallbackPoster(),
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
                color: _forestGreen,
                size: 34,
              ),
            ),
          ),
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
                ),
              ),
            ),
          ),
        ],
      );
    }

    final imgUrl = thumbUrl.isNotEmpty ? thumbUrl : resolvedFile;
    if (isPortrait) {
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
              child: imgUrl.startsWith('assets/')
                  ? Image.asset(imgUrl, fit: BoxFit.contain)
                  : imgUrl.isNotEmpty
                  ? Image.network(
                      imgUrl,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => _buildBannerFallback(ad),
                    )
                  : _buildBannerFallback(ad),
            ),
          ),
        ),
      );
    }

    if (imgUrl.startsWith('assets/')) {
      return Image.asset(imgUrl, fit: BoxFit.cover);
    }
    if (imgUrl.isNotEmpty) {
      return Image.network(
        imgUrl,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _buildBannerFallback(ad),
      );
    }

    return _buildBannerFallback(ad);
  }

  Widget _buildVideoFallbackPoster() {
    return Container(
      color: _forestGreen,
      child: const Center(
        child: Icon(Icons.restaurant_rounded, color: Colors.white54, size: 40),
      ),
    );
  }

  Widget _buildBannerFallback(dynamic ad) {
    final title = (ad['title'] ?? '').toString().trim();
    final desc =
        (ad['description'] ?? 'Consult with certified nutritionists today.')
            .toString()
            .trim();
    return Container(
      color: _paleSage,
      padding: const EdgeInsets.all(16),
      child: Center(
        child: SingleChildScrollView(
          physics: const NeverScrollableScrollPhysics(),
          child: SizedBox(
            width: double.infinity,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (title.isNotEmpty)
                  Text(
                    title,
                    style: const TextStyle(
                      color: _darkGreenText,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.2,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                if (desc.isNotEmpty) ...[
                  if (title.isNotEmpty) const SizedBox(height: 6),
                  Text(
                    desc,
                    style: const TextStyle(
                      color: _mutedText,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAdProgressDots(int total, int current) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(total, (i) {
        final bool isActive = i == current;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          margin: const EdgeInsets.symmetric(horizontal: 4),
          width: isActive ? 8 : 6,
          height: isActive ? 8 : 6,
          decoration: BoxDecoration(
            color: isActive ? _forestGreen : const Color(0xFFCFD8D0),
            shape: BoxShape.circle,
          ),
        );
      }),
    );
  }

  void _openAd(dynamic ad) {
    final resolved = _resolveAdMediaUrl((ad['fileUrl'] ?? '').toString());
    final uri = Uri.tryParse(resolved);
    if (uri == null || resolved.isEmpty) {
      _openFullScreenImage(ad);
      return;
    }
    _isAdModalOpen = true;
    _pauseAdAutoScroll();
    launchUrl(uri, mode: LaunchMode.externalApplication).whenComplete(() {
      if (mounted) {
        _isAdModalOpen = false;
        _startAdAutoScroll(forceRestart: true);
      }
    });
  }

  void _openFullScreenImage(dynamic ad) {
    _isAdModalOpen = true;
    _pauseAdAutoScroll();
    final title = (ad['title'] ?? 'Advertisement').toString();
    final desc = (ad['description'] ?? '').toString();
    final imgUrl = _resolveAdMediaUrl(
      (ad['fileUrl'] ?? ad['thumbnailUrl'] ?? '').toString(),
    );

    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.85),
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        insetPadding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: _darkGreenText,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    icon: const Icon(
                      Icons.close_rounded,
                      color: _darkGreenText,
                    ),
                  ),
                ],
              ),
            ),
            if (imgUrl.isNotEmpty)
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 360),
                child: imgUrl.startsWith('assets/')
                    ? Image.asset(imgUrl, fit: BoxFit.contain)
                    : Image.network(
                        imgUrl,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => _buildBannerFallback(ad),
                      ),
              ),
            if (desc.isNotEmpty)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  desc,
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: _mutedText,
                    height: 1.4,
                  ),
                ),
              ),
          ],
        ),
      ),
    ).whenComplete(() {
      if (mounted) {
        _isAdModalOpen = false;
        _startAdAutoScroll(forceRestart: true);
      }
    });
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  Flat Forest-Green Outline Icons
// ─────────────────────────────────────────────────────────────────────────────

Paint _dashboardStrokePaint([double width = 1.75]) => Paint()
  ..color = const Color(BrandHex.primary)
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeJoin = StrokeJoin.round
  ..strokeCap = StrokeCap.round;

/// Outline runner icon for Today's Goals -> Steps.
class _OutlineRunnerIcon extends StatelessWidget {
  const _OutlineRunnerIcon();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 24,
      height: 24,
      child: CustomPaint(painter: _OutlineRunnerPainter()),
    );
  }
}

class _OutlineRunnerPainter extends CustomPainter {
  const _OutlineRunnerPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = _dashboardStrokePaint(1.75);

    // Head
    canvas.drawCircle(Offset(w * 0.62, h * 0.22), w * 0.09, paint);
    // Torso & legs
    final body = Path()
      ..moveTo(w * 0.54, h * 0.36)
      ..lineTo(w * 0.44, h * 0.60)
      ..lineTo(w * 0.24, h * 0.78)
      ..moveTo(w * 0.44, h * 0.60)
      ..lineTo(w * 0.64, h * 0.72)
      ..lineTo(w * 0.60, h * 0.90)
      // Arms
      ..moveTo(w * 0.28, h * 0.48)
      ..lineTo(w * 0.46, h * 0.40)
      ..lineTo(w * 0.68, h * 0.46)
      ..lineTo(w * 0.80, h * 0.36);
    canvas.drawPath(body, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Outline bowl-with-steam icon for Meal Plans.
class _OutlineBowlIcon extends StatelessWidget {
  const _OutlineBowlIcon();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 22,
      height: 22,
      child: CustomPaint(painter: _OutlineBowlPainter()),
    );
  }
}

class _OutlineBowlPainter extends CustomPainter {
  const _OutlineBowlPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = _dashboardStrokePaint(1.65);

    // Steam curls
    for (final x in [0.33, 0.50, 0.67]) {
      final steam = Path()
        ..moveTo(w * x, h * 0.32)
        ..quadraticBezierTo(w * (x - 0.05), h * 0.23, w * x, h * 0.14);
      canvas.drawPath(steam, paint);
    }

    // Bowl rim and rounded base
    final bowl = Path()
      ..moveTo(w * 0.12, h * 0.46)
      ..lineTo(w * 0.88, h * 0.46)
      ..cubicTo(w * 0.88, h * 0.80, w * 0.66, h * 0.86, w * 0.50, h * 0.86)
      ..cubicTo(w * 0.34, h * 0.86, w * 0.12, h * 0.80, w * 0.12, h * 0.46)
      ..close();
    canvas.drawPath(bowl, paint);
    canvas.drawLine(
      Offset(w * 0.32, h * 0.88),
      Offset(w * 0.68, h * 0.88),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Outline horizontal dumbbell icon for Workouts.
class _OutlineDumbbellIcon extends StatelessWidget {
  const _OutlineDumbbellIcon();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 22,
      height: 22,
      child: CustomPaint(painter: _OutlineDumbbellPainter()),
    );
  }
}

class _OutlineDumbbellPainter extends CustomPainter {
  const _OutlineDumbbellPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = _dashboardStrokePaint(1.65);

    // Center bar and side ends
    canvas.drawLine(
      Offset(w * 0.32, h * 0.50),
      Offset(w * 0.68, h * 0.50),
      paint,
    );
    canvas.drawLine(
      Offset(w * 0.06, h * 0.50),
      Offset(w * 0.12, h * 0.50),
      paint,
    );
    canvas.drawLine(
      Offset(w * 0.88, h * 0.50),
      Offset(w * 0.94, h * 0.50),
      paint,
    );

    // Weight plates
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.12, h * 0.30, w * 0.09, h * 0.40),
        const Radius.circular(2),
      ),
      paint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.22, h * 0.24, w * 0.10, h * 0.52),
        const Radius.circular(2),
      ),
      paint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.68, h * 0.24, w * 0.10, h * 0.52),
        const Radius.circular(2),
      ),
      paint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.79, h * 0.30, w * 0.09, h * 0.40),
        const Radius.circular(2),
      ),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Outline heart with pulse waveform icon for My Health.
class _OutlineHeartPulseIcon extends StatelessWidget {
  const _OutlineHeartPulseIcon();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 22,
      height: 22,
      child: CustomPaint(painter: _OutlineHeartPulsePainter()),
    );
  }
}

class _OutlineHeartPulsePainter extends CustomPainter {
  const _OutlineHeartPulsePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = _dashboardStrokePaint(1.65);

    final heart = Path()
      ..moveTo(w * 0.50, h * 0.86)
      ..cubicTo(w * 0.14, h * 0.64, w * 0.08, h * 0.36, w * 0.24, h * 0.22)
      ..cubicTo(w * 0.36, h * 0.12, w * 0.48, h * 0.20, w * 0.50, h * 0.29)
      ..cubicTo(w * 0.52, h * 0.20, w * 0.64, h * 0.12, w * 0.76, h * 0.22)
      ..cubicTo(w * 0.92, h * 0.36, w * 0.86, h * 0.64, w * 0.50, h * 0.86)
      ..close();
    canvas.drawPath(heart, paint);

    final pulse = Path()
      ..moveTo(w * 0.24, h * 0.50)
      ..lineTo(w * 0.37, h * 0.50)
      ..lineTo(w * 0.44, h * 0.38)
      ..lineTo(w * 0.53, h * 0.61)
      ..lineTo(w * 0.60, h * 0.45)
      ..lineTo(w * 0.66, h * 0.50)
      ..lineTo(w * 0.76, h * 0.50);
    canvas.drawPath(pulse, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Outline calendar with small clock badge for My Sessions.
class _OutlineCalendarClockIcon extends StatelessWidget {
  const _OutlineCalendarClockIcon();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 22,
      height: 22,
      child: CustomPaint(painter: _OutlineCalendarClockPainter()),
    );
  }
}

class _OutlineCalendarClockPainter extends CustomPainter {
  const _OutlineCalendarClockPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = _dashboardStrokePaint(1.6);

    // Calendar frame (open bottom-right corner for clock badge)
    final cal = Path()
      ..moveTo(w * 0.52, h * 0.84)
      ..lineTo(w * 0.16, h * 0.84)
      ..quadraticBezierTo(w * 0.10, h * 0.84, w * 0.10, h * 0.76)
      ..lineTo(w * 0.10, h * 0.28)
      ..quadraticBezierTo(w * 0.10, h * 0.20, w * 0.18, h * 0.20)
      ..lineTo(w * 0.74, h * 0.20)
      ..quadraticBezierTo(w * 0.82, h * 0.20, w * 0.82, h * 0.28)
      ..lineTo(w * 0.82, h * 0.52);
    canvas.drawPath(cal, paint);

    // Top rings and header divider
    canvas.drawLine(
      Offset(w * 0.28, h * 0.12),
      Offset(w * 0.28, h * 0.25),
      paint,
    );
    canvas.drawLine(
      Offset(w * 0.64, h * 0.12),
      Offset(w * 0.64, h * 0.25),
      paint,
    );
    canvas.drawLine(
      Offset(w * 0.10, h * 0.38),
      Offset(w * 0.82, h * 0.38),
      paint,
    );

    // Bottom-right clock circle
    final clockCenter = Offset(w * 0.73, h * 0.73);
    canvas.drawCircle(clockCenter, w * 0.18, paint);
    canvas.drawLine(clockCenter, Offset(w * 0.73, h * 0.64), paint);
    canvas.drawLine(clockCenter, Offset(w * 0.80, h * 0.77), paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Outline forest-green conical flask icon for Blood Test Tracking & Reports.
class _GreenFlaskIcon extends StatelessWidget {
  final double size;
  const _GreenFlaskIcon({this.size = 26});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _GreenFlaskPainter()),
    );
  }
}

class _GreenFlaskPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final outline = _dashboardStrokePaint(w * 0.072);

    final flaskPath = Path()
      ..moveTo(w * 0.38, h * 0.14)
      ..lineTo(w * 0.38, h * 0.36)
      ..lineTo(w * 0.16, h * 0.78)
      ..quadraticBezierTo(w * 0.12, h * 0.87, w * 0.22, h * 0.87)
      ..lineTo(w * 0.78, h * 0.87)
      ..quadraticBezierTo(w * 0.88, h * 0.87, w * 0.84, h * 0.78)
      ..lineTo(w * 0.62, h * 0.36)
      ..lineTo(w * 0.62, h * 0.14);

    canvas.drawPath(flaskPath, outline);
    canvas.drawLine(
      Offset(w * 0.32, h * 0.14),
      Offset(w * 0.68, h * 0.14),
      outline,
    );
    canvas.drawLine(
      Offset(w * 0.27, h * 0.58),
      Offset(w * 0.73, h * 0.58),
      outline,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
