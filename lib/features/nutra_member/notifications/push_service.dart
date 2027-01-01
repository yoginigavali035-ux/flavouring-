import 'package:nutraite/core/brand/brand.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/services/api_service.dart';
import 'dashboard_notification_popup.dart';
import 'notification_router.dart';

/// Notifications that arrive when the app is in the background or closed.
///
/// The server already sends a Firebase push with every notification it saves;
/// it only needs to know this phone. So after sign-in the phone's Firebase
/// token is registered against the account, and on sign-out it is taken off
/// again. Android draws the push itself when the app is not open.
///
/// Needs `android/app/google-services.json`. Without that file the app runs as
/// before, and notifications only show while a dashboard is open.
class PushService {
  PushService._();

  static final PushService instance = PushService._();

  /// Lets a tapped notification open its screen from outside any page.
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  // The channel ids are the ones the server names in every push. Android sends
  // a push for an unknown channel to a quiet default one.
  static const AndroidNotificationChannel _updates = AndroidNotificationChannel(
    'clinika_updates',
    'Clinic updates',
    description: 'Appointments, sessions, meal plans and other updates.',
    importance: Importance.high,
  );
  static const AndroidNotificationChannel _messages =
      AndroidNotificationChannel(
        'clinika_messages',
        'Messages',
        description: 'New chat messages.',
        importance: Importance.high,
      );

  static const String _replaceTokenKey = 'push_token_needs_replacing';
  static const Duration _timeout = Duration(seconds: 6);

  final FlutterLocalNotificationsPlugin _tray =
      FlutterLocalNotificationsPlugin();

  /// Completes with false when this build has no Firebase set up.
  Future<bool>? _ready;
  Future<void> _queue = Future<void>.value();

  String? _session;
  bool _sessionKnown = false;
  bool _dashboardShown = false;
  bool _askedPermission = false;
  Map<String, dynamic>? _tapped;
  String? _token;
  String? _registered;

  /// Call once at launch. Returns at once and never throws.
  void init() {
    if (kIsWeb) return;
    _ready ??= _init();
  }

  Future<bool> _init() async {
    try {
      await Firebase.initializeApp();
    } catch (e) {
      debugPrint('[Push] off, this build has no Firebase set up: $e');
      return false;
    }
    try {
      await _tray.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings(
            '@drawable/ic_stat_notification',
          ),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
        onDidReceiveNotificationResponse: (r) => _openPayload(r.payload),
      );
      final android = _tray
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await android?.createNotificationChannel(_updates);
      await android?.createNotificationChannel(_messages);

      FirebaseMessaging.onMessage.listen(_showWhileOpen);
      FirebaseMessaging.onMessageOpenedApp.listen(
        (m) => openTapped(_fromPush(m)),
      );
      FirebaseMessaging.instance.onTokenRefresh.listen((_) {
        if (_dashboardShown) _enqueue(_register);
      });

      // A tap that started the app from closed.
      final launch = await _tray.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp ?? false) {
        _openPayload(launch?.notificationResponse?.payload);
      }
      final initial = await FirebaseMessaging.instance.getInitialMessage();
      if (initial != null) openTapped(_fromPush(initial));
    } catch (e) {
      debugPrint('[Push] setup incomplete: $e');
    }
    return true;
  }

  /// Follows sign-in and sign-out. [session] is the login token, or null.
  void onSession(String? session) {
    _sessionKnown = true;
    if (session == null) {
      _dashboardShown = false;
      _tapped = null;
    }
    _session = session;
  }

  /// A signed-in dashboard is on screen, or the app came back to one: register
  /// this phone if that is still due, and open a notification tapped earlier.
  void onDashboardShown() {
    _dashboardShown = true;
    _enqueue(_register);
    _openTappedNow();
  }

  void _enqueue(Future<void> Function() job) {
    _queue = _queue
        .then((_) => job())
        .catchError((Object e) => debugPrint('[Push] $e'));
  }

  Future<void> _register() async {
    final session = _session;
    final ready = _ready;
    if (session == null || ready == null || !await ready) return;
    final messaging = FirebaseMessaging.instance;

    // Registered whatever the answer is, so that allowing notifications later
    // in the phone's settings is enough to start receiving them.
    if (!_askedPermission) {
      _askedPermission = true;
      await messaging.requestPermission();
    }

    // The last sign-out could not finish (no internet). Take a new token, or
    // the previous account's notifications would keep coming to this phone.
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_replaceTokenKey) ?? false) {
      await messaging.deleteToken();
      await prefs.remove(_replaceTokenKey);
    }

    final token = await messaging.getToken();
    if (token == null || session != _session) return;
    final registration = '$session $token';
    if (registration == _registered) return;
    _token = token;
    await ApiService.post(
      ApiConstants.notificationsDeviceToken,
      data: {
        'token': token,
        'platform': Platform.isIOS ? 'ios' : 'android',
        'firebaseProjectId': Firebase.app().options.projectId,
      },
    );
    _registered = registration;
    debugPrint('[Push] phone registered');
  }

  /// Stops this account's notifications on this phone. Runs at the start of a
  /// sign-out, while the session can still be used.
  Future<void> signOut() async {
    final ready = _ready;
    if (ready == null || !await ready) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_replaceTokenKey, true);
      final token =
          _token ??
          await FirebaseMessaging.instance.getToken().timeout(_timeout);
      _token = null;
      _registered = null;
      if (token != null) {
        await ApiService.delete(
          ApiConstants.notificationsDeviceToken,
          data: {'token': token},
        ).timeout(_timeout);
      }
    } catch (e) {
      debugPrint('[Push] server not told about sign-out: $e');
    }
    _enqueue(() async {
      await FirebaseMessaging.instance.deleteToken().timeout(_timeout * 2);
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_replaceTokenKey);
    });
    try {
      await _tray.cancelAll();
    } catch (_) {}
  }

  /// Android does not draw a push while the app is open. On a dashboard the
  /// app's own pop-up shows it; on any other screen it goes to the tray.
  Future<void> _showWhileOpen(RemoteMessage message) async {
    if (_session == null) return;
    if (DashboardNotificationHost.refreshVisible()) return;
    final notification = _fromPush(message);
    final title = notification['title'] as String;
    final body = notification['message'] as String;
    if (title.isEmpty && body.isEmpty) return;
    final type = notification['type'];
    final channel = type == 'message' || type == 'chat' ? _messages : _updates;
    final trayKey = (message.data['trayKey'] ?? '').toString();
    try {
      await _tray.show(
        // The same tray entry the server's push would use.
        id: 0,
        title: title,
        body: body,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            channel.id,
            channel.name,
            channelDescription: channel.description,
            importance: Importance.high,
            priority: Priority.high,
            color: const Color(BrandHex.primary),
            tag: trayKey.isNotEmpty ? trayKey : 'n:${notification['_id']}',
            styleInformation: BigTextStyleInformation(body),
          ),
          iOS: const DarwinNotificationDetails(),
        ),
        payload: jsonEncode(notification),
      );
    } catch (e) {
      debugPrint('[Push] could not show the notification: $e');
    }
  }

  /// The push in the shape `/api/notifications` returns, which is what
  /// [NotificationRouter] understands.
  static Map<String, dynamic> _fromPush(RemoteMessage message) => {
    '_id': (message.data['_id'] ?? '').toString(),
    'type': (message.data['type'] ?? '').toString(),
    'actionUrl': (message.data['actionUrl'] ?? '').toString(),
    'title': message.notification?.title ?? '',
    'message': message.notification?.body ?? '',
  };

  void _openPayload(String? payload) {
    if (payload == null || payload.isEmpty) return;
    try {
      openTapped(Map<String, dynamic>.from(jsonDecode(payload) as Map));
    } catch (_) {}
  }

  /// Opens the screen a tapped notification is about, waiting for the
  /// dashboard when the tap is what started the app.
  @visibleForTesting
  void openTapped(Map<String, dynamic> notification) {
    if (_sessionKnown && _session == null) return;
    _tapped = notification;
    _openTappedNow();
  }

  void _openTappedNow() {
    final notification = _tapped;
    final context = navigatorKey.currentState?.overlay?.context;
    if (notification == null || !_dashboardShown || context == null) return;
    _tapped = null;
    final id = (notification['_id'] ?? '').toString();
    if (id.isNotEmpty) {
      DashboardNotificationHost.markHandled(id);
      unawaited(
        ApiService.put(
          ApiConstants.notificationMarkRead(id),
        ).then<void>((_) {}, onError: (_) {}),
      );
    }
    unawaited(NotificationRouter.openNotification(context, notification));
  }

  @visibleForTesting
  void resetForTesting() {
    _session = null;
    _sessionKnown = false;
    _dashboardShown = false;
    _tapped = null;
  }
}
