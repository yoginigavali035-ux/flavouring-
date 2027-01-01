import 'package:nutraite/core/brand/brand.dart';
import 'package:flutter/material.dart';
import '../../../core/constants/api_constants.dart';
import '../../../core/services/api_service.dart';
import '../member_navigation.dart';
import 'notification_router.dart';

typedef NotificationsPageFetcher = Future<List<dynamic>> Function(int page);
typedef NotificationActionCallback = Future<void> Function(
  Map<String, dynamic> notification,
);

/// Shared notifications screen used across Member, Trainer & Receptionist
/// logins — backed by the same real `/api/notifications` endpoints.
class NotificationsScreen extends StatefulWidget {
  /// Drawer to show for the current role. Defaults to the member drawer.
  final Widget? drawer;
  /// Optional header gradient colors for non-member roles. Defaults to solid clinic forest green.
  final List<Color>? headerColors;
  final String? roleOverride;
  final NotificationsPageFetcher? onFetchNotifications;
  final Future<void> Function(String id)? onMarkAsRead;
  final Future<void> Function()? onMarkAllRead;
  final NotificationActionCallback? onOpenNotification;
  final NotificationUrlLauncher? onLaunchUrl;

  const NotificationsScreen({
    super.key,
    this.drawer,
    this.headerColors,
    this.roleOverride,
    this.onFetchNotifications,
    this.onMarkAsRead,
    this.onMarkAllRead,
    this.onOpenNotification,
    this.onLaunchUrl,
  });

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  // Clinic palette (same values as the Patients module / AdminTokens).
  static const _forestGreen = Color(BrandHex.primary);
  static const _dark = Color(BrandHex.ink);
  static const _gray = Color(BrandHex.inkSubtle);
  static const _bg = Color(0xFFF7F7F2);
  static const _cardBg = Colors.white;
  static const _cardBorder = Color(BrandHex.tint3);
  static const _paleSage = Color(BrandHex.tint1);
  static const _teal = Color(BrandHex.staffDeep);
  static const _tealSoft = Color(BrandHex.staffTintSoft);
  static const _success = Color(BrandHex.primaryMid);
  static const _warning = Color(0xFFD97706);
  static const _warningSoft = Color(0xFFFDF1E1);
  static const _error = Color(0xFFB42318);
  static const _errorSoft = Color(0xFFFDECEA);

  final _scrollCtrl = ScrollController();
  final List<dynamic> _items = [];

  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  int _page = 1;

  @override
  void initState() {
    super.initState();
    _fetch(reset: true);
    _scrollCtrl.addListener(() {
      if (_scrollCtrl.position.pixels >= _scrollCtrl.position.maxScrollExtent - 200 &&
          !_isLoadingMore && _hasMore && !_isLoading) {
        _fetch();
      }
    });
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetch({bool reset = false}) async {
    if (reset) {
      setState(() { _isLoading = true; _page = 1; _hasMore = true; _items.clear(); });
    } else {
      setState(() => _isLoadingMore = true);
    }

    try {
      if (widget.onFetchNotifications != null) {
        final data = await widget.onFetchNotifications!(_page);
        if (!mounted) return;
        setState(() {
          _items.addAll(data);
          _page += 1;
          _hasMore = false;
        });
      } else {
        final res = await ApiService.get(
          ApiConstants.notifications,
          queryParams: {'page': _page, 'limit': 20},
        );
        if (res.data['success'] == true) {
          final data = (res.data['data'] as List?) ?? [];
          final pagination = res.data['pagination'] as Map<String, dynamic>?;
          setState(() {
            _items.addAll(data);
            _page += 1;
            if (pagination != null) {
              _hasMore = (pagination['page'] ?? 1) < (pagination['pages'] ?? 1);
            } else {
              _hasMore = data.length >= 20;
            }
          });
        }
      }
    } catch (e) {
      debugPrint('Error fetching notifications: $e');
    } finally {
      if (mounted) setState(() { _isLoading = false; _isLoadingMore = false; });
    }
  }

  Future<void> _markAsRead(dynamic n) async {
    if (n['isRead'] == true) return;
    setState(() => n['isRead'] = true);
    try {
      final id = (n['_id'] ?? n['id'] ?? '').toString();
      if (id.isEmpty) return;
      if (widget.onMarkAsRead != null) {
        await widget.onMarkAsRead!(id);
      } else {
        await ApiService.put(ApiConstants.notificationMarkRead(id));
      }
    } catch (e) {
      debugPrint('Error marking notification as read: $e');
    }
  }

  Future<void> _handleTapNotification(dynamic raw) async {
    if (raw is! Map) return;
    final notification = Map<String, dynamic>.from(raw);
    await _markAsRead(raw);
    if (!mounted) return;
    if (widget.onOpenNotification != null) {
      await widget.onOpenNotification!(notification);
    } else {
      await NotificationRouter.openNotification(
        context,
        notification,
        roleOverride: widget.roleOverride,
        onLaunchUrl: widget.onLaunchUrl,
      );
    }
  }

  Future<void> _markAllRead() async {
    final hadUnread = _items.any((n) => n['isRead'] != true);
    if (!hadUnread) return;
    setState(() {
      for (final n in _items) { n['isRead'] = true; }
    });
    try {
      if (widget.onMarkAllRead != null) {
        await widget.onMarkAllRead!();
      } else {
        await ApiService.put(ApiConstants.notificationsMarkAllRead);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: _forestGreen,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            content: const Text('All notifications marked as read'),
          ),
        );
      }
    } catch (e) {
      debugPrint('Error marking all as read: $e');
    }
  }

  // ── helpers ──────────────────────────────────────────────────────────────

  IconData _iconFor(String type) {
    if (type.startsWith('nutra.water')) return Icons.water_drop_outlined;
    if (type.startsWith('nutra.meal')) return Icons.restaurant_menu_outlined;
    switch (type) {
      case 'success': return Icons.check_circle_outline_rounded;
      case 'warning': return Icons.warning_amber_rounded;
      case 'error': return Icons.error_outline_rounded;
      case 'task': return Icons.task_alt_rounded;
      case 'message': return Icons.chat_bubble_outline_rounded;
      case 'email': return Icons.email_outlined;
      case 'calendar': return Icons.event_rounded;
      case 'call': return Icons.call_outlined;
      case 'team': return Icons.groups_outlined;
      case 'mention': return Icons.alternate_email_rounded;
      case 'system': return Icons.videocam_rounded;
      default: return Icons.notifications_none_rounded;
    }
  }

  Color _colorFor(String type) {
    switch (type) {
      case 'success': return _success;
      case 'warning': return _warning;
      case 'error': return _error;
      case 'calendar':
      case 'system':
      case 'call': return _teal;
      default: return _forestGreen;
    }
  }

  Color _softFor(Color c) {
    if (c == _teal) return _tealSoft;
    if (c == _warning) return _warningSoft;
    if (c == _error) return _errorSoft;
    return _paleSage;
  }

  String _timeAgo(String? raw) {
    if (raw == null || raw.isEmpty) return '';
    final dt = DateTime.tryParse(raw);
    if (dt == null) return '';
    final diff = DateTime.now().difference(dt.toLocal());
    if (diff.inSeconds < 60) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    if (diff.inDays < 30) return '${(diff.inDays / 7).floor()}w ago';
    return '${(diff.inDays / 30).floor()}mo ago';
  }

  bool get _hasUnread => _items.any((n) => n['isRead'] != true);

  // ── build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final customHeader = widget.headerColors;
    return Scaffold(
      backgroundColor: _bg,
      drawer: widget.drawer ?? const NutraMemberDrawer(currentRoute: 'Notifications'),
      appBar: AppBar(
        flexibleSpace: customHeader == null
            ? null
            : Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: customHeader,
                  ),
                ),
              ),
        foregroundColor: Colors.white,
        backgroundColor: customHeader == null ? _forestGreen : Colors.transparent,
        elevation: 0,
        leading: Builder(builder: (ctx) => IconButton(
          icon: const Icon(Icons.menu_rounded, color: Colors.white),
          onPressed: () => Scaffold.of(ctx).openDrawer(),
        )),
        titleSpacing: 4,
        title: const Text(
          'Notifications',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 19,
          ),
        ),
        actions: [
          if (_hasUnread)
            TextButton(
              onPressed: _markAllRead,
              child: const Text(
                'Mark all read',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: _forestGreen))
          : RefreshIndicator(
              onRefresh: () => _fetch(reset: true),
              color: _forestGreen,
              child: _items.isEmpty ? _emptyState() : _list(),
            ),
    );
  }

  Widget _emptyState() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        SizedBox(height: MediaQuery.of(context).size.height * 0.18),
        Center(
          child: Column(children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: const BoxDecoration(color: _paleSage, shape: BoxShape.circle),
              child: const Icon(Icons.notifications_none_rounded, color: _forestGreen, size: 36),
            ),
            const SizedBox(height: 14),
            const Text('No notifications yet', style: TextStyle(color: _dark, fontSize: 15, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            const Text("We'll let you know when something arrives", style: TextStyle(color: _gray, fontSize: 13)),
          ]),
        ),
      ],
    );
  }

  Widget _list() {
    return ListView.separated(
      controller: _scrollCtrl,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      itemCount: _items.length + (_hasMore ? 1 : 0),
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, i) {
        if (i >= _items.length) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(child: CircularProgressIndicator(color: _forestGreen, strokeWidth: 2)),
          );
        }
        final n = _items[i];
        final type = n['type']?.toString() ?? 'info';
        final color = _colorFor(type);
        final unread = n['isRead'] != true;
        final notifMap = n is Map
            ? Map<String, dynamic>.from(n)
            : const <String, dynamic>{};
        final actionLabel = NotificationRouter.actionLabelFor(notifMap);

        return Material(
          color: unread ? _cardBg : _cardBg.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            onTap: () => _handleTapNotification(n),
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: unread ? _forestGreen.withValues(alpha: 0.35) : _cardBorder,
                ),
                boxShadow: [BoxShadow(color: _forestGreen.withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, 3))],
              ),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  width: 42, height: 42,
                  decoration: BoxDecoration(
                    color: _softFor(color),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(_iconFor(type), color: color, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(
                      child: Text(n['title']?.toString() ?? 'Notification',
                          style: TextStyle(fontSize: 13, fontWeight: unread ? FontWeight.w800 : FontWeight.w600, color: _dark),
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                    if (unread) Container(
                      width: 8, height: 8,
                      margin: const EdgeInsets.only(left: 6, top: 3),
                      decoration: const BoxDecoration(color: _forestGreen, shape: BoxShape.circle),
                    ),
                  ]),
                  const SizedBox(height: 4),
                  Text(n['message']?.toString() ?? '',
                      style: const TextStyle(fontSize: 12, color: _gray, height: 1.35),
                      maxLines: 3, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Text(_timeAgo(n['createdAt']?.toString()),
                          style: TextStyle(fontSize: 10, color: _gray.withValues(alpha: 0.7), fontWeight: FontWeight.w600)),
                      const Spacer(),
                      Text(
                        actionLabel,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: _forestGreen,
                        ),
                      ),
                      const SizedBox(width: 2),
                      const Icon(Icons.chevron_right_rounded, size: 16, color: _forestGreen),
                    ],
                  ),
                ])),
              ]),
            ),
          ),
        );
      },
    );
  }
}
