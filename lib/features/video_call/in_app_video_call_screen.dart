import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

import '../../core/providers/auth_provider.dart';
import '../nutra_admin/ui/admin_ui.dart';
import 'video_call_links.dart';

/// Opens the Nutricare call room inside the app; replaceable in tests (the
/// real screen needs a platform WebView).
typedef InAppVideoCallOpener =
    Future<void> Function(
      BuildContext context, {
      required String url,
      required String title,
    });

InAppVideoCallOpener openInAppVideoCall = _pushCallScreen;

void _trace(String msg) {
  if (kDebugMode) debugPrint('[VideoCall] $msg');
}

/// Launches [url] using the in-app WebView room for Nutricare video-coaching
/// links, falling back to an external launcher only for third-party meetings.
Future<bool> launchVideoCallUrl(
  BuildContext context, {
  required String url,
  required String title,
}) async {
  final trimmed = url.trim();
  if (trimmed.isEmpty) return false;
  if (isInAppVideoCallUrl(trimmed)) {
    await openInAppVideoCall(context, url: trimmed, title: title);
    return true;
  }
  final uri = Uri.tryParse(trimmed);
  if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
    return false;
  }
  try {
    if (!await canLaunchUrl(uri)) return false;
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

Future<String> _resolveAppToken(BuildContext context) async {
  String? token;
  try {
    token = context.read<AuthProvider>().nutraToken;
  } catch (_) {}
  if (token == null || token.isEmpty) {
    try {
      final prefs = await SharedPreferences.getInstance();
      token = prefs.getString('nutra_token');
    } catch (_) {}
  }
  return (token ?? '').trim();
}

Future<void> _pushCallScreen(
  BuildContext context, {
  required String url,
  required String title,
}) async {
  final token = await _resolveAppToken(context);
  _trace('push url=$url tokenLen=${token.length} mounted=${context.mounted}');
  if (!context.mounted) return;
  await Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) =>
          InAppVideoCallScreen(url: url, title: title, token: token),
    ),
  );
}

const MethodChannel _mediaPermissions = MethodChannel(
  'com.acczite.nutraite/media_permissions',
);

/// Asks for camera + microphone (Android). Returns null where the platform
/// prompts on its own (iOS asks when the room starts the camera).
Future<Map<String, bool>?> requestCallMediaPermissions() async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
  try {
    final raw = await _mediaPermissions.invokeMapMethod<String, bool>(
      'requestCallPermissions',
    );
    return raw;
  } on MissingPluginException {
    return null;
  } on PlatformException {
    return null;
  }
}

/// Voice-call audio routing on Android while the call screen is open (mic on
/// the voice-communication path, loudspeaker on); restored when it closes.
Future<void> setCallAudioMode(bool active) async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
  try {
    await _mediaPermissions.invokeMethod<bool>('setCallAudioMode', {
      'active': active,
    });
  } catch (_) {}
}

/// Opens system app settings so a user who denied camera/microphone can grant
/// permissions and tap Try again.
Future<bool> openCallPermissionSettings() async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return false;
  try {
    final opened = await _mediaPermissions.invokeMethod<bool>(
      'openAppSettings',
    );
    return opened == true;
  } catch (_) {
    return false;
  }
}

/// The video-coaching room (same room as members and the web app) in an
/// in-app WebView, signed in with the current app session.
class InAppVideoCallScreen extends StatefulWidget {
  const InAppVideoCallScreen({
    super.key,
    required this.url,
    required this.title,
    required this.token,
  });

  /// Absolute room URL returned by the join API.
  final String url;
  final String title;

  /// Current app session token; the room is opened only with a valid one.
  final String token;

  @override
  State<InAppVideoCallScreen> createState() => _InAppVideoCallScreenState();
}

class _InAppVideoCallScreenState extends State<InAppVideoCallScreen> {
  static const Duration _loadTimeout = Duration(seconds: 25);

  WebViewController? _controller;
  Timer? _loadTimer;
  bool _loading = true;
  bool _reachedCall = false;
  bool _closing = false;
  bool _retriedTokenSync = false;
  bool _flipping = false;
  Timer? _flipTimer;
  String _statusText = 'Connecting to the call…';
  String? _error;
  String? _permissionNote;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _loadTimer?.cancel();
    _flipTimer?.cancel();
    unawaited(setCallAudioMode(false));
    super.dispose();
  }

  void _armLoadTimeout() {
    _loadTimer?.cancel();
    _loadTimer = Timer(_loadTimeout, () {
      if (!mounted || _closing || _reachedCall || _error != null) return;
      setState(() {
        _loading = false;
        _error =
            'The video call took too long to connect. Check your network and try again.';
      });
    });
  }

  Future<void> _start() async {
    _loadTimer?.cancel();
    setState(() {
      _error = null;
      _loading = true;
      _reachedCall = false;
      _retriedTokenSync = false;
      _statusText = 'Checking camera & microphone…';
      _permissionNote = null;
    });

    final token = widget.token.trim();
    _trace('start url=${widget.url}');
    if (token.isEmpty) {
      setState(() {
        _loading = false;
        _error =
            'Your session has expired. Please sign in to the app again to join the call.';
      });
      return;
    }

    if (widget.url.trim().isEmpty || !isInAppVideoCallUrl(widget.url)) {
      setState(() {
        _loading = false;
        _error = 'Invalid video call room link. Please refresh and try again.';
      });
      return;
    }

    final perms = await requestCallMediaPermissions();
    _trace('perms $perms');
    await setCallAudioMode(true);
    if (!mounted || _closing) return;
    if (!mounted || _closing) return;
    if (perms != null) {
      final cam = perms['camera'] == true;
      final mic = perms['microphone'] == true;
      _permissionNote = (cam && mic)
          ? null
          : 'Allow ${[if (!cam) 'camera', if (!mic) 'microphone'].join(' and ')} access in Settings '
                'so others can ${!cam && !mic ? 'see and hear' : (!cam ? 'see' : 'hear')} you.';
    }

    final controller = _controller ?? _createController();
    setState(() {
      _controller = controller;
      _statusText = 'Authenticating call room…';
    });

    // Wait one frame so WebViewWidget is mounted before loading the bootstrap page.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || _closing) return;

    _armLoadTimeout();
    await controller.loadHtmlString(
      videoCallBootstrapHtml(token: token, callUrl: widget.url),
      baseUrl: videoCallOrigin(widget.url),
    );
  }

  WebViewController _createController() {
    final PlatformWebViewControllerCreationParams params;
    if (WebViewPlatform.instance is WebKitWebViewPlatform) {
      // iOS: play camera streams inline, no tap needed to start audio.
      params = WebKitWebViewControllerCreationParams(
        allowsInlineMediaPlayback: true,
        mediaTypesRequiringUserAction: const <PlaybackMediaTypes>{},
      );
    } else {
      params = const PlatformWebViewControllerCreationParams();
    }

    final controller =
        WebViewController.fromPlatformCreationParams(
            params,
            onPermissionRequest: (request) {
              // Only grant camera/microphone; anything else is refused.
              final allowed =
                  request.types.isNotEmpty &&
                  request.types.every(
                    (t) =>
                        t == WebViewPermissionResourceType.camera ||
                        t == WebViewPermissionResourceType.microphone,
                  );
              allowed ? request.grant() : request.deny();
            },
          )
          ..setJavaScriptMode(JavaScriptMode.unrestricted)
          ..setBackgroundColor(const Color(0xFF0F172A))
          ..addJavaScriptChannel(
            'NutraCallBridge',
            onMessageReceived: (msg) {
              _trace('bridge "${msg.message}" reachedCall=$_reachedCall');
              if (msg.message.startsWith('flip:')) {
                _onFlipResult(msg.message);
              } else if (msg.message == 'close' && _reachedCall) {
                _close();
              }
            },
          )
          ..setOnJavaScriptAlertDialog((request) async {
            if (!mounted || _closing) return;
            await showDialog<void>(
              context: context,
              builder: (ctx) => AlertDialog(
                backgroundColor: AdminTokens.background,
                surfaceTintColor: Colors.transparent,
                content: Text(
                  request.message,
                  style: const TextStyle(color: AdminTokens.text),
                ),
                actions: [
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AdminTokens.olive,
                    ),
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('OK'),
                  ),
                ],
              ),
            );
          })
          ..setOnJavaScriptConfirmDialog((request) async {
            if (!mounted || _closing) return false;
            final isEndPrompt = request.message.toLowerCase().contains(
              'end this session',
            );
            final confirmed = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                backgroundColor: AdminTokens.background,
                surfaceTintColor: Colors.transparent,
                title: Text(
                  isEndPrompt ? 'End Session?' : 'Confirm',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AdminTokens.text,
                  ),
                ),
                content: Text(
                  request.message,
                  style: const TextStyle(color: AdminTokens.sub),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(false),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(color: AdminTokens.sub),
                    ),
                  ),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: isEndPrompt
                          ? const Color(0xFFDC2626)
                          : AdminTokens.olive,
                    ),
                    onPressed: () => Navigator.of(ctx).pop(true),
                    child: Text(isEndPrompt ? 'End Session' : 'Confirm'),
                  ),
                ],
              ),
            );
            return confirmed == true;
          })
          ..setNavigationDelegate(
            NavigationDelegate(
              onNavigationRequest: (req) {
                _trace('navRequest main=${req.isMainFrame} ${req.url}');
                if (!req.isMainFrame) return NavigationDecision.navigate;
                return _onNavigation(req.url)
                    ? NavigationDecision.navigate
                    : NavigationDecision.prevent;
              },
              onPageStarted: (url) {
                _trace('pageStarted $url');
                if (!mounted || _closing) return;
                if (Uri.tryParse(
                      url,
                    )?.path.contains('/nutra/video-coaching/') ==
                    true) {
                  setState(() => _statusText = 'Loading video call room…');
                }
              },
              onUrlChange: (change) {
                final url = change.url;
                _trace('urlChange $url');
                if (url != null) _onNavigation(url);
              },
              onPageFinished: (url) async {
                _trace('pageFinished $url');
                if (!mounted || _closing) return;
                final nav = classifyCallNavigation(
                  widget.url,
                  url,
                  reachedCall: _reachedCall,
                );
                if (nav == CallNavigation.inCall &&
                    Uri.tryParse(
                          url,
                        )?.path.contains('/nutra/video-coaching/') ==
                        true) {
                  // Verify token survived the bootstrap transition on all Android WebViews.
                  if (!_retriedTokenSync) {
                    try {
                      final hasToken = await _controller
                          ?.runJavaScriptReturningResult(
                            'Boolean(localStorage.getItem("token"))',
                          );
                      final stored =
                          hasToken == true ||
                          hasToken?.toString().toLowerCase() == 'true';
                      if (!stored && mounted && !_closing) {
                        _retriedTokenSync = true;
                        final t = jsonEncode(widget.token.trim());
                        await _controller?.runJavaScript(
                          'try{localStorage.setItem("token",$t);'
                          'localStorage.removeItem("user");'
                          'localStorage.removeItem("activeOrganizationId");'
                          'location.reload();}catch(e){}',
                        );
                        return;
                      }
                    } catch (_) {}
                  }
                  if (!mounted || _closing) return;
                  await _installCallExitHook();
                  if (!mounted || _closing) return;
                  _loadTimer?.cancel();
                  setState(() {
                    _reachedCall = true;
                    _loading = false;
                  });
                }
              },
              onHttpError: (error) {
                if (!mounted || _closing) return;
                if (error.request?.uri.path.contains(
                      '/nutra/video-coaching/',
                    ) !=
                    true) {
                  return;
                }
                final code = error.response?.statusCode ?? 0;
                _trace('httpError $code ${error.request?.uri}');
                if (code < 400) return;
                _loadTimer?.cancel();
                setState(() {
                  _loading = false;
                  _error = (code == 401 || code == 403)
                      ? 'Your session could not be verified for this call. '
                            'Please sign out and sign in to the app again, then rejoin.'
                      : 'Could not open the video call room (HTTP $code). Please try again.';
                });
              },
              onWebResourceError: (err) {
                _trace(
                  'resourceError main=${err.isForMainFrame} ${err.errorCode} ${err.description} ${err.url}',
                );
                if (err.isForMainFrame != true || !mounted || _closing) return;
                _loadTimer?.cancel();
                setState(() {
                  _loading = false;
                  _error =
                      'Could not connect to the video call. Check your internet connection and try again.';
                });
              },
            ),
          );

    final platform = controller.platform;
    if (platform is AndroidWebViewController) {
      platform.setMediaPlaybackRequiresUserGesture(false);
      platform.setOnConsoleMessage((msg) {
        if (kDebugMode) {
          debugPrint('[VideoCallWebView][${msg.level.name}] ${msg.message}');
        }
      });
    }
    return controller;
  }

  /// Intercepts web room exit calls (`window.close()`, `navigate(-1)` via
  /// `history.back()`/`history.go(-1)`) so ending or leaving the call closes the
  /// in-app screen instead of navigating back to `videoCallBootstrapHtml` and
  /// reloading the call room.
  Future<void> _installCallExitHook() async {
    try {
      await _controller?.runJavaScript(videoCallMediaHookJs);
    } catch (_) {}
    try {
      await _controller?.runJavaScript(
        'try{'
        'if(!window.__NUTRA_EXIT_HOOK__){'
        'window.__NUTRA_EXIT_HOOK__=true;'
        'var postClose=function(){try{NutraCallBridge.postMessage("close");}catch(e){}};'
        'window.close=postClose;'
        'window.history.back=function(){postClose();};'
        'var origGo=window.history.go.bind(window.history);'
        'window.history.go=function(d){if(typeof d==="number"&&d<0){postClose();return;}return origGo(d);};'
        'window.addEventListener("popstate",function(){'
        'if(location.pathname.indexOf("/nutra/video-coaching/")===-1){postClose();}'
        '});'
        '}'
        '}catch(e){}',
      );
    } catch (_) {}
  }

  /// Switches between the front and back camera inside the live call.
  Future<void> _flipCamera() async {
    final controller = _controller;
    if (controller == null || _flipping || !_reachedCall) return;
    setState(() => _flipping = true);
    _flipTimer?.cancel();
    // Safety net if the page never reports back.
    _flipTimer = Timer(const Duration(seconds: 10), () {
      if (mounted && _flipping) setState(() => _flipping = false);
    });
    try {
      await controller.runJavaScript(videoCallFlipCameraJs);
    } catch (_) {
      _onFlipResult('flip:error:unavailable');
    }
  }

  void _onFlipResult(String message) {
    _flipTimer?.cancel();
    if (!mounted) return;
    setState(() => _flipping = false);
    if (message.startsWith('flip:ok:')) return;
    final reason = message.substring('flip:error:'.length);
    final text = switch (reason) {
      'not-ready' => 'Turn your camera on in the call, then switch camera.',
      'single' => 'This device has only one camera.',
      _ => 'Could not switch camera. Please try again.',
    };
    _trace('flip failed: $reason');
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  /// Returns whether the navigation may proceed.
  bool _onNavigation(String url) {
    if (_closing) return true; // let the page unload while the screen closes
    final nav = classifyCallNavigation(
      widget.url,
      url,
      reachedCall: _reachedCall,
    );
    _trace('classify $url -> ${nav.name} reachedCall=$_reachedCall');
    switch (nav) {
      case CallNavigation.inCall:
        // Do not mark the room as reached here: Android reports the bootstrap
        // page (the bare origin) *after* the request for the room URL, and a
        // premature "reached" turned that report into "left the call", closing
        // the screen instantly. The room counts as reached once it has
        // finished loading (onPageFinished).
        return true;
      case CallNavigation.loginRedirect:
        // Never show the web login page inside the app.
        _loadTimer?.cancel();
        if (mounted) {
          setState(() {
            _loading = false;
            _error =
                'Your session could not be verified for this call. '
                'Please sign out and sign in to the app again, then rejoin.';
          });
        }
        _controller?.loadHtmlString(
          '<html><body style="background:#F7F7F2"></body></html>',
        );
        return false;
      case CallNavigation.leftCall:
        if (_reachedCall) {
          // The room ended or was left (web navigates away): close the screen.
          _close();
          return false;
        }
        // Unexpected redirect before the room ever opened — show an error
        // instead of silently popping back to the caller screen.
        _loadTimer?.cancel();
        final path = Uri.tryParse(url)?.path;
        if (mounted) {
          setState(() {
            _loading = false;
            _error =
                'Could not open the video call room'
                '${path != null && path.isNotEmpty ? ' (redirected to $path)' : ''}. '
                'Please try again.';
          });
        }
        return false;
    }
  }

  Future<void> _close() async {
    if (_closing) return;
    _trace('close (error=$_error) ${StackTrace.current}');
    _closing = true;
    _loadTimer?.cancel();
    // Stop active media tracks & sockets cleanly before unloading the WebView
    // so camera/microphone hardware is released immediately.
    try {
      await _controller?.runJavaScript(
        'try{'
        'if(window.__LOCAL_STREAM__&&window.__LOCAL_STREAM__.getTracks){'
        'window.__LOCAL_STREAM__.getTracks().forEach(function(t){try{t.stop();}catch(e){}});'
        '}'
        'document.querySelectorAll("video,audio").forEach(function(el){'
        'try{if(el.srcObject&&el.srcObject.getTracks){el.srcObject.getTracks().forEach(function(t){t.stop();});}el.srcObject=null;}catch(e){}'
        '});'
        '}catch(e){}',
      );
    } catch (_) {}
    try {
      await _controller?.loadHtmlString('<html></html>');
    } catch (_) {}
    unawaited(setCallAudioMode(false));
    // pop() (not maybePop) so the leave guard below does not block it.
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _confirmLeave() async {
    if (_error != null || !_reachedCall) {
      await _close();
      return;
    }
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AdminTokens.background,
        surfaceTintColor: Colors.transparent,
        title: const Text(
          'Leave the call?',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            color: AdminTokens.text,
          ),
        ),
        content: const Text(
          'Use End Call in the call to end the session for everyone. Leaving here only disconnects you.',
          style: TextStyle(color: AdminTokens.sub),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Stay', style: TextStyle(color: AdminTokens.sub)),
          ),
          FilledButton(
            key: const ValueKey('video_call_leave_confirm'),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Leave'),
          ),
        ],
      ),
    );
    if (leave == true) await _close();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return PopScope(
      canPop: _closing,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF0F172A),
        appBar: AppBar(
          backgroundColor: AdminTokens.headerStart,
          foregroundColor: Colors.white,
          elevation: 0,
          leading: IconButton(
            tooltip: 'Leave call',
            icon: const Icon(Icons.close_rounded),
            onPressed: _confirmLeave,
          ),
          actions: [
            if (_reachedCall && _error == null)
              IconButton(
                key: const ValueKey('video_call_flip_camera'),
                tooltip: 'Switch camera',
                onPressed: _flipping ? null : _flipCamera,
                icon: _flipping
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.cameraswitch_rounded),
              ),
          ],
          title: Text(
            widget.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
        ),
        body: _error != null
            ? _errorView(_error!)
            : Column(
                children: [
                  if (_permissionNote != null)
                    MaterialBanner(
                      backgroundColor: AdminTokens.warningSoft,
                      leading: const Icon(
                        Icons.videocam_off_outlined,
                        color: AdminTokens.warning,
                      ),
                      content: Text(
                        _permissionNote!,
                        style: const TextStyle(color: AdminTokens.text),
                      ),
                      actions: [
                        TextButton(
                          onPressed: openCallPermissionSettings,
                          child: const Text('Settings'),
                        ),
                        TextButton(
                          onPressed: () =>
                              setState(() => _permissionNote = null),
                          child: const Text('Dismiss'),
                        ),
                      ],
                    ),
                  Expanded(
                    child: Stack(
                      children: [
                        if (controller != null)
                          WebViewWidget(controller: controller),
                        if (_loading)
                          ColoredBox(
                            color: const Color(0xFF0F172A),
                            child: Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const CircularProgressIndicator(
                                    color: Colors.white,
                                  ),
                                  const SizedBox(height: 14),
                                  Text(
                                    _statusText,
                                    style: const TextStyle(
                                      color: Colors.white70,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _errorView(String message) => ColoredBox(
    color: AdminTokens.background,
    child: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.videocam_off_outlined,
              size: 48,
              color: AdminTokens.error,
            ),
            const SizedBox(height: 12),
            Text(
              message,
              key: const ValueKey('video_call_error'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 15,
                color: AdminTokens.text,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 18),
            Wrap(
              spacing: 12,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                OutlinedButton(onPressed: _close, child: const Text('Close')),
                if (widget.token.isNotEmpty && isInAppVideoCallUrl(widget.url))
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AdminTokens.olive,
                    ),
                    onPressed: _start,
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Try again'),
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
