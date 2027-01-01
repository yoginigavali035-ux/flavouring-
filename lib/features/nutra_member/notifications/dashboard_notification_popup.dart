import 'package:nutraite/core/brand/brand.dart';
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/providers/auth_provider.dart';
import '../../../core/services/api_service.dart';
import 'notification_router.dart';
import 'push_service.dart';

typedef LatestNotificationsFetcher = Future<List<dynamic>> Function();
typedef NotificationReadMarker = Future<void> Function(String id);

/// Wraps a dashboard screen to poll `/api/notifications`, surface new unread
/// notifications as an interactive pop-up banner on the dashboard, and route
/// taps directly to the notification target.
class DashboardNotificationHost extends StatefulWidget {
  final Widget child;
  final bool enabled;
  final String? roleOverride;
  final Duration pollInterval;
  final Duration popupDuration;
  final ValueChanged<int>? onUnreadCountChanged;
  final LatestNotificationsFetcher? onFetchNotifications;
  final NotificationReadMarker? onMarkAsRead;
  final Future<void> Function(Map<String, dynamic> notification)?
      onOpenNotification;

  const DashboardNotificationHost({
    super.key,
    required this.child,
    this.enabled = true,
    this.roleOverride,
    this.pollInterval = const Duration(seconds: 10),
    this.popupDuration = const Duration(seconds: 6),
    this.onUnreadCountChanged,
    this.onFetchNotifications,
    this.onMarkAsRead,
    this.onOpenNotification,
  });

  static void clearSessionCacheForTesting() =>
      _DashboardNotificationHostState.clearSessionCacheForTesting();

  /// Checks for new notifications at once on the dashboard the user is looking
  /// at. Returns false when no dashboard is on screen to show them.
  static bool refreshVisible() =>
      _DashboardNotificationHostState.refreshVisible();

  /// Already opened from the phone's notification tray, so not popped up again.
  static void markHandled(String id) =>
      _DashboardNotificationHostState._handledIds.add(id);

  @override
  State<DashboardNotificationHost> createState() =>
      _DashboardNotificationHostState();
}

class _DashboardNotificationHostState extends State<DashboardNotificationHost>
    with WidgetsBindingObserver {
  static const Color _forestGreen = Color(BrandHex.primary);
  static const Color _warmWhite = Color(0xFFFCFDF9);
  static const Color _darkText = Color(BrandHex.ink);
  static const Color _mutedText = Color(BrandHex.inkMuted);
  static const Color _paleSage = Color(BrandHex.tint1);

  // Keeps session-wide track of already popped IDs so navigating between
  // screens does not repeatedly pop older notifications.
  static final Map<String, Set<String>> _sessionSeenByUser = {};
  static final Set<String> _handledIds = {};
  static final Set<_DashboardNotificationHostState> _hosts = {};

  static bool refreshVisible() {
    for (final host in _hosts) {
      if (!host.widget.enabled) continue;
      final onTop = ModalRoute.of(host.context)?.isCurrent ?? true;
      if (onTop && Visibility.of(host.context)) {
        unawaited(host.checkNow());
        return true;
      }
    }
    return false;
  }

  /// Clears cached seen IDs (used across independent test cases).
  static void clearSessionCacheForTesting() {
    _sessionSeenByUser.clear();
    _handledIds.clear();
  }

  Timer? _pollTimer;
  Timer? _dismissTimer;
  bool _isChecking = false;
  Map<String, dynamic>? _activePopup;
  bool _isOpening = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _hosts.add(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) PushService.instance.onDashboardShown();
    });
    if (widget.enabled) {
      unawaited(checkNow());
      _startPolling();
    }
  }

  @override
  void didUpdateWidget(covariant DashboardNotificationHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.enabled && !oldWidget.enabled) {
      unawaited(checkNow());
      _startPolling();
    } else if (!widget.enabled && oldWidget.enabled) {
      _pollTimer?.cancel();
      _pollTimer = null;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    PushService.instance.onDashboardShown();
    if (widget.enabled) unawaited(checkNow());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _hosts.remove(this);
    _pollTimer?.cancel();
    _dismissTimer?.cancel();
    super.dispose();
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(widget.pollInterval, (_) {
      if (mounted && widget.enabled) {
        unawaited(checkNow());
      }
    });
  }

  String _userScopeKey() {
    try {
      final auth = Provider.of<AuthProvider>(context, listen: false);
      final uid = (auth.nutraUser?['_id'] ??
              auth.nutraUser?['id'] ??
              auth.currentRole ??
              'anon')
          .toString()
          .trim();
      if (uid.isNotEmpty) return uid;
    } catch (_) {}
    return widget.roleOverride?.trim().isNotEmpty == true
        ? widget.roleOverride!.trim()
        : 'anon';
  }

  Future<Set<String>> _loadSeenIds(String scopeKey) async {
    final mem = _sessionSeenByUser[scopeKey];
    if (mem != null) return mem;

    final loaded = <String>{};
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('nutra_seen_popup_notifs_$scopeKey');
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          loaded.addAll(decoded.map((e) => e.toString()));
        }
      }
    } catch (_) {}
    _sessionSeenByUser[scopeKey] = loaded;
    return loaded;
  }

  Future<void> _persistSeenIds(String scopeKey, Set<String> seen) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final trimmed = seen.length > 80
          ? seen.skip(seen.length - 80).toList()
          : seen.toList();
      await prefs.setString(
        'nutra_seen_popup_notifs_$scopeKey',
        jsonEncode(trimmed),
      );
    } catch (_) {}
  }

  Future<void> checkNow() async {
    if (!widget.enabled || _isChecking || !mounted) return;
    _isChecking = true;

    try {
      final List<dynamic> items;
      if (widget.onFetchNotifications != null) {
        items = await widget.onFetchNotifications!();
      } else {
        final res = await ApiService.get(
          ApiConstants.notifications,
          queryParams: {'limit': 8, 'sort': '-createdAt'},
        );
        if (res.data is! Map || res.data['success'] != true) return;
        items = (res.data['data'] as List?) ?? const [];
      }

      if (!mounted) return;

      final unreadList = items
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .where((n) => n['isRead'] != true)
          .toList();

      widget.onUnreadCountChanged?.call(unreadList.length);
      if (unreadList.isEmpty) return;

      final scopeKey = _userScopeKey();
      final seen = await _loadSeenIds(scopeKey);
      if (!mounted) return;

      Map<String, dynamic>? newestUnseen;
      bool addedAny = false;
      for (final n in unreadList) {
        final id = (n['_id'] ?? n['id'] ?? '').toString().trim();
        final dedupKey = id.isNotEmpty
            ? id
            : '${n['title'] ?? ''}_${n['createdAt'] ?? n['message'] ?? ''}';
        if (!seen.contains(dedupKey)) {
          if (!_handledIds.contains(id)) newestUnseen ??= n;
          seen.add(dedupKey);
          addedAny = true;
        }
      }

      if (addedAny) {
        unawaited(_persistSeenIds(scopeKey, seen));
      }

      if (newestUnseen != null && mounted) {
        _showPopup(newestUnseen);
      }
    } catch (_) {
      // Background polling ignores transient connectivity errors cleanly.
    } finally {
      _isChecking = false;
    }
  }

  void _showPopup(Map<String, dynamic> notification) {
    _dismissTimer?.cancel();
    setState(() => _activePopup = notification);
    _dismissTimer = Timer(widget.popupDuration, () {
      if (mounted) {
        setState(() => _activePopup = null);
      }
    });
  }

  void _dismissPopup() {
    _dismissTimer?.cancel();
    if (mounted) {
      setState(() => _activePopup = null);
    }
  }

  Future<void> _handleOpenPopup(Map<String, dynamic> notification) async {
    if (_isOpening) return;
    _isOpening = true;
    _dismissPopup();

    try {
      final id = (notification['_id'] ?? notification['id'] ?? '').toString();
      if (notification['isRead'] != true && id.isNotEmpty) {
        if (widget.onMarkAsRead != null) {
          await widget.onMarkAsRead!(id);
        } else {
          unawaited(
            ApiService.put(
              ApiConstants.notificationMarkRead(id),
            ).then<void>((_) {}, onError: (_) {}),
          );
        }
      }

      if (!mounted) return;
      if (widget.onOpenNotification != null) {
        await widget.onOpenNotification!(notification);
      } else {
        await NotificationRouter.openNotification(
          context,
          notification,
          roleOverride: widget.roleOverride,
        );
      }
    } finally {
      _isOpening = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final popup = _activePopup;
    final topPad = MediaQuery.paddingOf(context).top;

    return Stack(
      children: [
        widget.child,
        if (popup != null)
          Positioned(
            top: topPad + 8,
            left: 12,
            right: 12,
            child: Material(
              key: const ValueKey('dashboard_notification_popup'),
              color: Colors.transparent,
              elevation: 8,
              borderRadius: BorderRadius.circular(16),
              child: Dismissible(
                key: ValueKey(
                  'popup_${popup['_id'] ?? popup['id'] ?? popup['title']}',
                ),
                direction: DismissDirection.up,
                onDismissed: (_) => _dismissPopup(),
                child: InkWell(
                  onTap: () => _handleOpenPopup(popup),
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: _warmWhite,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: _forestGreen, width: 1.2),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.14),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: _paleSage,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.notifications_active_rounded,
                            color: _forestGreen,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                (popup['title'] ?? 'Notification').toString(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  color: _darkText,
                                ),
                              ),
                              if ((popup['message'] ?? '')
                                  .toString()
                                  .trim()
                                  .isNotEmpty) ...[
                                const SizedBox(height: 3),
                                Text(
                                  popup['message'].toString(),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: _mutedText,
                                    height: 1.3,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: _forestGreen,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  NotificationRouter.actionLabelFor(popup),
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Dismiss notification',
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 28,
                            minHeight: 28,
                          ),
                          icon: Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: _mutedText.withValues(alpha: 0.8),
                          ),
                          onPressed: _dismissPopup,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
