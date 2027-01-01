import 'package:nutraite/core/brand/brand.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'recipe_model.dart';
import 'recipe_theme.dart';

typedef RecipeVideoSurfaceBuilder = Widget Function(
  BuildContext context,
  ParsedRecipeVideo parsed,
  bool isFullscreen,
  VoidCallback onToggleFullscreen,
);

/// Dedicated video playback screen for Recipe Maker supporting YouTube (watch,
/// youtu.be, Shorts, embed), direct video streams (.mp4/.m3u8/.webm/.mov), and
/// web video links with playback controls and portrait/landscape fullscreen.
class RecipeVideoScreen extends StatefulWidget {
  const RecipeVideoScreen({
    super.key,
    required this.recipeTitle,
    required this.videoUrl,
    this.surfaceBuilderOverride,
  });

  final String recipeTitle;
  final String videoUrl;
  final RecipeVideoSurfaceBuilder? surfaceBuilderOverride;

  @override
  State<RecipeVideoScreen> createState() => _RecipeVideoScreenState();
}

class _RecipeVideoScreenState extends State<RecipeVideoScreen> {
  late final ParsedRecipeVideo _parsed;
  bool _isFullscreen = false;

  // Direct MP4 / stream playback state
  VideoPlayerController? _videoController;
  bool _directLoading = false;
  String? _directError;
  bool _isMuted = false;

  // WebView (YouTube mobile web fallback & External Video Guide) state
  WebViewController? _webController;
  bool _webLoading = true;
  String? _webError;

  @override
  void initState() {
    super.initState();
    _parsed = parseRecipeVideoUrl(widget.videoUrl);
    if (widget.surfaceBuilderOverride == null) {
      _initializePlayer();
    }
  }

  Future<void> _initializePlayer() async {
    if (!_parsed.isPlayable || _parsed.uri == null) return;

    if (_parsed.type == RecipeVideoType.directVideo) {
      await _initDirectVideo(_parsed.uri!);
    } else if (_parsed.type == RecipeVideoType.youtube) {
      _initYoutubeWebView(_parsed.youtubeId!);
    } else if (_parsed.type == RecipeVideoType.externalWeb) {
      _initExternalWebView(_parsed.uri!);
    }
  }

  Future<void> _initDirectVideo(Uri uri) async {
    setState(() {
      _directLoading = true;
      _directError = null;
    });
    final controller = VideoPlayerController.networkUrl(uri);
    _videoController = controller;
    controller.addListener(_onDirectControllerTick);
    try {
      await controller.initialize();
      if (!mounted) return;
      await controller.play();
      if (mounted) {
        setState(() => _directLoading = false);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _directLoading = false;
        _directError = 'Could not load video stream ($e).';
      });
    }
  }

  void _onDirectControllerTick() {
    if (!mounted) return;
    final c = _videoController;
    if (c != null && c.value.hasError && _directError == null) {
      setState(() {
        _directError =
            c.value.errorDescription ?? 'Playback error occurred while streaming video.';
      });
      return;
    }
    setState(() {});
  }

  void _initYoutubeWebView(String videoId) {
    setState(() {
      _webLoading = true;
      _webError = null;
    });

    try {
      final controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(Colors.black)
        ..setNavigationDelegate(
          NavigationDelegate(
            onPageFinished: (_) {
              if (mounted && _webLoading) {
                setState(() => _webLoading = false);
              }
            },
            onWebResourceError: (error) {
              if (mounted && error.isForMainFrame == true) {
                setState(() {
                  _webLoading = false;
                  _webError =
                      'Failed to load YouTube video: ${error.description}';
                });
              }
            },
          ),
        );

      _webController = controller;
      final watchUri = Uri.parse('https://m.youtube.com/watch?v=$videoId');
      unawaited(controller.loadRequest(watchUri));
    } catch (e) {
      setState(() {
        _webLoading = false;
        _webError = 'Embedded video player is unavailable on this platform ($e).';
      });
    }
  }

  void _initExternalWebView(Uri uri) {
    setState(() {
      _webLoading = true;
      _webError = null;
    });
    try {
      final controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(Colors.black)
        ..setNavigationDelegate(
          NavigationDelegate(
            onPageFinished: (_) {
              if (mounted) setState(() => _webLoading = false);
            },
            onWebResourceError: (error) {
              if (mounted && error.isForMainFrame == true) {
                setState(() {
                  _webLoading = false;
                  _webError = 'Could not load video page (${error.description}).';
                });
              }
            },
          ),
        );
      _webController = controller;
      unawaited(controller.loadRequest(uri));
    } catch (e) {
      setState(() {
        _webLoading = false;
        _webError = 'In-app video view unavailable ($e).';
      });
    }
  }

  Future<void> _toggleFullscreen() async {
    final next = !_isFullscreen;
    setState(() => _isFullscreen = next);
    if (next) {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      await SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else {
      await _restoreSystemOrientation();
    }
  }

  Future<void> _restoreSystemOrientation() async {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    await SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
  }

  Future<void> _openExternally() async {
    final uri = _parsed.uri;
    if (uri == null) return;
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open video in an external application.'),
          backgroundColor: RecipeTheme.red,
        ),
      );
    }
  }

  String _formatDuration(Duration d) {
    final totalSeconds = d.inSeconds;
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    _videoController?.removeListener(_onDirectControllerTick);
    _videoController?.dispose();
    if (_isFullscreen) {
      unawaited(_restoreSystemOrientation());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screenTitle = _isFullscreen ? '' : 'Recipe Video';

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: _isFullscreen
          ? null
          : AppBar(
              backgroundColor: RecipeTheme.darkGreen,
              foregroundColor: Colors.white,
              elevation: 0,
              title: Text(
                screenTitle,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 18,
                ),
              ),
              actions: [
                if (_parsed.isPlayable) ...[
                  IconButton(
                    tooltip: 'Fullscreen Landscape',
                    icon: const Icon(Icons.fullscreen_rounded),
                    onPressed: _toggleFullscreen,
                  ),
                  IconButton(
                    tooltip: 'Open externally',
                    icon: const Icon(Icons.open_in_new_rounded),
                    onPressed: _openExternally,
                  ),
                ],
              ],
            ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: _buildPlayerBody(context),
            ),
            if (!_isFullscreen) _buildBottomMetaBar(),
          ],
        ),
      ),
    );
  }

  Widget _buildPlayerBody(BuildContext context) {
    if (widget.surfaceBuilderOverride != null) {
      return widget.surfaceBuilderOverride!(
        context,
        _parsed,
        _isFullscreen,
        _toggleFullscreen,
      );
    }

    if (!_parsed.isPlayable) {
      return _buildInvalidUrlState();
    }

    if (_parsed.type == RecipeVideoType.directVideo) {
      return _buildDirectVideoView();
    }

    return _buildWebPlayerView();
  }

  Widget _buildInvalidUrlState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: RecipeTheme.cardDecoration(),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: const BoxDecoration(
                  color: RecipeTheme.redBg,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.videocam_off_outlined,
                  color: RecipeTheme.red,
                  size: 28,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Video Unavailable',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: RecipeTheme.primaryText,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _parsed.errorMessage ??
                    'This recipe does not have a valid playable video URL.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13.5,
                  color: RecipeTheme.secondaryText,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => Navigator.of(context).pop(),
                style: ElevatedButton.styleFrom(
                  backgroundColor: RecipeTheme.darkGreen,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text('Back to Recipe'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDirectVideoView() {
    if (_directError != null) {
      return _buildPlaybackErrorCard(
        _directError!,
        onRetry: () {
          _videoController?.dispose();
          _videoController = null;
          if (_parsed.uri != null) {
            unawaited(_initDirectVideo(_parsed.uri!));
          }
        },
      );
    }

    final c = _videoController;
    if (_directLoading || c == null || !c.value.isInitialized) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: RecipeTheme.freshGreen),
            SizedBox(height: 12),
            Text(
              'Loading recipe video...',
              style: TextStyle(color: Colors.white70, fontSize: 13),
            ),
          ],
        ),
      );
    }

    final val = c.value;
    final durationMs = val.duration.inMilliseconds.clamp(1, 1 << 30);
    final posMs = val.position.inMilliseconds.clamp(0, durationMs);

    return Column(
      children: [
        Expanded(
          child: Center(
            child: AspectRatio(
              aspectRatio: val.aspectRatio > 0 ? val.aspectRatio : 16 / 9,
              child: GestureDetector(
                onTap: () => val.isPlaying ? c.pause() : c.play(),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    VideoPlayer(c),
                    AnimatedOpacity(
                      opacity: val.isPlaying ? 0.0 : 1.0,
                      duration: const Duration(milliseconds: 200),
                      child: Container(
                        width: 62,
                        height: 62,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          val.isPlaying
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: 36,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Container(
          color: Colors.black87,
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                  trackHeight: 3,
                  activeTrackColor: RecipeTheme.freshGreen,
                  inactiveTrackColor: Colors.white24,
                  thumbColor: RecipeTheme.freshGreen,
                ),
                child: Slider(
                  value: posMs.toDouble(),
                  min: 0,
                  max: durationMs.toDouble(),
                  onChanged: (v) => c.seekTo(Duration(milliseconds: v.round())),
                ),
              ),
              Row(
                children: [
                  IconButton(
                    icon: Icon(
                      val.isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      color: Colors.white,
                    ),
                    onPressed: () => val.isPlaying ? c.pause() : c.play(),
                  ),
                  IconButton(
                    icon: Icon(
                      _isMuted
                          ? Icons.volume_off_rounded
                          : Icons.volume_up_rounded,
                      color: Colors.white70,
                      size: 20,
                    ),
                    onPressed: () {
                      final nextMuted = !_isMuted;
                      setState(() => _isMuted = nextMuted);
                      c.setVolume(nextMuted ? 0.0 : 1.0);
                    },
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${_formatDuration(val.position)} / ${_formatDuration(val.duration)}',
                    style: const TextStyle(color: Colors.white, fontSize: 12.5),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: Icon(
                      _isFullscreen
                          ? Icons.fullscreen_exit_rounded
                          : Icons.fullscreen_rounded,
                      color: Colors.white,
                    ),
                    onPressed: _toggleFullscreen,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildWebPlayerView() {
    if (_webError != null) {
      return _buildPlaybackErrorCard(
        _webError!,
        onRetry: _initializePlayer,
      );
    }

    final controller = _webController;
    if (controller == null) {
      return const Center(
        child: CircularProgressIndicator(color: RecipeTheme.freshGreen),
      );
    }

    return Stack(
      children: [
        WebViewWidget(controller: controller),
        if (_webLoading)
          const Center(
            child: CircularProgressIndicator(
              color: RecipeTheme.freshGreen,
            ),
          ),
      ],
    );
  }

  Widget _buildPlaybackErrorCard(
    String message, {
    required VoidCallback onRetry,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: RecipeTheme.cardDecoration(),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline_rounded,
                color: RecipeTheme.red,
                size: 38,
              ),
              const SizedBox(height: 10),
              const Text(
                'Playback Error',
                style: TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  color: RecipeTheme.primaryText,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  color: RecipeTheme.secondaryText,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  ElevatedButton.icon(
                    onPressed: onRetry,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: RecipeTheme.darkGreen,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Retry'),
                  ),
                  if (_parsed.uri != null)
                    OutlinedButton.icon(
                      onPressed: _openExternally,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: RecipeTheme.darkGreen,
                        side: const BorderSide(color: RecipeTheme.border),
                      ),
                      icon: const Icon(Icons.open_in_new_rounded, size: 17),
                      label: const Text('Open Externally'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBottomMetaBar() {
    return Container(
      width: double.infinity,
      color: const Color(BrandHex.ink),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: RecipeTheme.darkGreen,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              _parsed.typeBadgeLabel,
              style: const TextStyle(
                color: RecipeTheme.freshGreen,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              widget.recipeTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
