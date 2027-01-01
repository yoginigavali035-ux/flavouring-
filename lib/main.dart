import 'package:nutraite/core/brand/brand.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'core/providers/auth_provider.dart';
import 'core/providers/text_scale_provider.dart';
import 'features/auth/nutra_login_screen.dart';
import 'features/nutra_admin/admin_dashboard.dart';
import 'features/nutra_member/member_dashboard.dart';
import 'features/nutra_member/notifications/push_service.dart';
import 'features/nutra_trainer/trainer_dashboard.dart';
import 'features/nutra_receptionist/receptionist_shell_screen.dart';
import 'features/splash/brand_splash_screen.dart';

final Stopwatch _startupStopwatch = Stopwatch();

void main() {
  _startupStopwatch.start();
  WidgetsFlutterBinding.ensureInitialized();
  // Start session restoration immediately during the 3-second launch interval
  // without blocking Flutter's first frame.
  final AuthProvider authProvider = AuthProvider();
  final TextScaleController textScaleController = TextScaleController();
  unawaited(textScaleController.load());
  final PushService push = PushService.instance..init();
  authProvider.beforeSignOut = push.signOut;
  authProvider.addListener(() {
    if (!authProvider.isInitialized) return;
    push.onSession(
      authProvider.nutraUser == null ? null : authProvider.nutraToken,
    );
  });
  WidgetsBinding.instance.addPostFrameCallback((_) {
    debugPrint(
      '[Startup] first_frame_ms=${_startupStopwatch.elapsedMilliseconds}',
    );
  });
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: authProvider),
        ChangeNotifierProvider<TextScaleController>.value(
          value: textScaleController,
        ),
      ],
      child: const NutraiteApp(),
    ),
  );
}

class NutraiteApp extends StatelessWidget {
  const NutraiteApp({super.key});

  @override
  Widget build(BuildContext context) {
    TextScaleController? textScaleController;
    try {
      textScaleController = context.watch<TextScaleController>();
    } catch (_) {
      textScaleController = null;
    }
    final double appScale =
        textScaleController?.scale ?? AppTextScalePresets.normal;

    return MaterialApp(
      title: Brand.appName,
      navigatorKey: PushService.navigatorKey,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primarySwatch: Colors.indigo,
        scaffoldBackgroundColor: const Color(0xFFf6f8fd),
        fontFamily: 'Inter',
        appBarTheme: const AppBarTheme(
          elevation: 0,
          backgroundColor: Colors.white,
          iconTheme: IconThemeData(color: Colors.black),
          titleTextStyle: TextStyle(
            color: Colors.black,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        final phoneScale = mq.textScaler.scale(1.0);
        final effectiveScale = (phoneScale * appScale)
            .clamp(0.85, 1.95)
            .toDouble();
        return GlobalTextScaleScope(
          scale: appScale,
          child: MediaQuery(
            data: mq.copyWith(textScaler: TextScaler.linear(effectiveScale)),
            child: child ?? const SizedBox.shrink(),
          ),
        );
      },
      home: const InitialScreen(),
    );
  }
}

class InitialScreen extends StatefulWidget {
  final Duration splashDuration;

  const InitialScreen({
    super.key,
    this.splashDuration = const Duration(seconds: 3),
  });

  @override
  State<InitialScreen> createState() => _InitialScreenState();
}

class _InitialScreenState extends State<InitialScreen>
    with WidgetsBindingObserver {
  static const MethodChannel _startupChannel = MethodChannel(
    'com.acczite.nutraite/startup',
  );

  final Stopwatch _flutterSplashClock = Stopwatch()..start();
  bool _splashCompletedForLaunch = false;
  bool _loggedDestinationReady = false;
  Timer? _splashTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _splashTimer = Timer(widget.splashDuration, _completeSplash);
    unawaited(_syncWithNativeStartupClock());
  }

  Future<void> _syncWithNativeStartupClock() async {
    try {
      final Map<dynamic, dynamic>? timing = await _startupChannel
          .invokeMapMethod<dynamic, dynamic>('getStartupTiming');
      if (!mounted || _splashCompletedForLaunch || timing == null) return;

      final bool alreadyCompleted = timing['coldSplashCompleted'] == true;
      final int nativeElapsedMs = (timing['elapsedMs'] as num?)?.toInt() ?? 0;
      final int targetMs = widget.splashDuration.inMilliseconds;

      if (alreadyCompleted || nativeElapsedMs >= targetMs) {
        _completeSplash();
        return;
      }

      final Duration remaining = Duration(
        milliseconds: (targetMs - nativeElapsedMs).clamp(0, targetMs),
      );
      _splashTimer?.cancel();
      _splashTimer = Timer(remaining, _completeSplash);
    } catch (_) {
      // Tests and non-Android platforms use the local 3,000 ms timer.
    }
  }

  void _completeSplash() {
    if (!mounted || _splashCompletedForLaunch) return;
    _splashTimer?.cancel();
    setState(() => _splashCompletedForLaunch = true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_splashCompletedForLaunch) {
      if (_flutterSplashClock.elapsed >= widget.splashDuration) {
        _completeSplash();
      } else {
        unawaited(_syncWithNativeStartupClock());
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _splashTimer?.cancel();
    super.dispose();
  }

  Widget _resolveDestination(AuthProvider authProvider) {
    if (authProvider.nutraToken != null && authProvider.nutraUser != null) {
      final role = authProvider.currentRole;
      if (role == 'nutraadmin') {
        return const AdminDashboardScreen(key: ValueKey<String>('admin_home'));
      } else if (role == 'nutramember') {
        return const MemberDashboardScreen(
          key: ValueKey<String>('member_home'),
        );
      } else if (role == 'nutratrainer') {
        return const TrainerDashboardScreen(
          key: ValueKey<String>('trainer_home'),
        );
      } else if (role == 'nutrareceptionist') {
        return const ReceptionistShellScreen(
          key: ValueKey<String>('receptionist_home'),
        );
      }
    }

    return const NutraLoginScreen(key: ValueKey<String>('login_screen'));
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);

    // Keep the single launch screen visible only until the 3,000 ms interval completes.
    if (!_splashCompletedForLaunch) {
      return const BrandSplashScreen(
        key: ValueKey<String>('brand_splash'),
      );
    }

    // If session restoration is still running after 3,000 ms, show an in-app
    // loading or retry view rather than repeating or prolonging the splash screen.
    if (!authProvider.isInitialized) {
      return _InAppSessionRestoreScreen(
        key: const ValueKey<String>('in_app_session_loading'),
        errorMessage: authProvider.initError,
        onRetry: authProvider.initError != null ? authProvider.retryInit : null,
      );
    }

    final Widget destination = _resolveDestination(authProvider);
    if (!_loggedDestinationReady) {
      _loggedDestinationReady = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        debugPrint(
          '[Startup] destination_ready_ms=${_startupStopwatch.elapsedMilliseconds} '
          'destination=${destination.runtimeType}',
        );
      });
    }

    return destination;
  }
}

class _InAppSessionRestoreScreen extends StatelessWidget {
  const _InAppSessionRestoreScreen({
    super.key,
    this.errorMessage,
    this.onRetry,
  });

  final String? errorMessage;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F7F2),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (errorMessage == null) ...[
                  const CircularProgressIndicator(color: Color(BrandHex.primary)),
                  const SizedBox(height: 16),
                  const Text(
                    'Restoring your session...',
                    style: TextStyle(
                      color: Color(BrandHex.ink),
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ] else ...[
                  const Icon(
                    Icons.wifi_off_rounded,
                    color: Color(BrandHex.primary),
                    size: 40,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    errorMessage!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(BrandHex.ink),
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (onRetry != null) ...[
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: onRetry,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Retry'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(BrandHex.primary),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
