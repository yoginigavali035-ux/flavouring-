import 'package:nutraite/core/brand/brand.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class BrandSplashScreen extends StatefulWidget {
  const BrandSplashScreen({
    super.key,
    this.onAnimationComplete,
    this.errorMessage,
    this.onRetry,
  });

  static const String logoAssetPath = Brand.splashAsset;
  static const Duration entranceDuration = Duration.zero;

  // Colors matching the clinic's brand olive/forest-green palette.
  static const Color backgroundEdgeColor = Color(BrandHex.splashEdge);
  static const Color backgroundMidColor = Color(BrandHex.splashMid);
  static const Color backgroundCenterColor = Color(BrandHex.splashCenter);

  /// Called once the badge entrance finishes (or immediately under reduced motion).
  final VoidCallback? onAnimationComplete;

  /// Optional startup failure message displayed below the badge with a retry button.
  final String? errorMessage;

  /// Invoked when the user taps Retry after an essential startup failure or timeout.
  final VoidCallback? onRetry;

  /// Computes the responsive circular badge diameter for any viewport size.
  ///
  /// - Portrait phones: ~70% of screen width.
  /// - Landscape phones & tablets: stays round and comfortably sized.
  static double badgeDiameterForSize(Size viewportSize) {
    final double widthTarget = viewportSize.width * 0.70;
    final double heightLimit = viewportSize.height * 0.68;
    return math.min(math.min(widthTarget, heightLimit), 360.0);
  }

  @override
  State<BrandSplashScreen> createState() => _BrandSplashScreenState();
}

class _BrandSplashScreenState extends State<BrandSplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fadeAnimation;
  late final Animation<double> _scaleAnimation;

  ImageStream? _logoStream;
  ImageStreamListener? _logoListener;
  Size? _logoNaturalSize;

  bool _animationStarted = false;
  bool _notifiedComplete = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: BrandSplashScreen.entranceDuration,
    );

    _fadeAnimation = const AlwaysStoppedAnimation<double>(1.0);
    _scaleAnimation = const AlwaysStoppedAnimation<double>(1.0);
    // Keep controller anchored cleanly at 1.0 so Android LaunchTheme handoff has zero jump.
    _controller.value = 1.0;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolveLogoMetadata();
    _startEntranceIfNeeded();
  }

  void _resolveLogoMetadata() {
    if (_logoStream != null) return;

    const AssetImage provider = AssetImage(BrandSplashScreen.logoAssetPath);
    final ImageStream stream = provider.resolve(
      createLocalImageConfiguration(context),
    );
    _logoStream = stream;
    _logoListener = ImageStreamListener((ImageInfo info, bool _) {
      final Size resolved = Size(
        info.image.width.toDouble(),
        info.image.height.toDouble(),
      );
      if (_logoNaturalSize != resolved && mounted) {
        setState(() {
          _logoNaturalSize = resolved;
        });
      }
    });
    stream.addListener(_logoListener!);
  }

  void _startEntranceIfNeeded() {
    if (_animationStarted) return;
    _animationStarted = true;

    _controller.value = 1.0;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _notifyCompleteOnce();
    });
  }

  void _handleAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _notifyCompleteOnce();
    }
  }

  void _notifyCompleteOnce() {
    if (_notifiedComplete || !mounted) return;
    _notifiedComplete = true;
    widget.onAnimationComplete?.call();
  }

  @override
  void dispose() {
    if (_logoStream != null && _logoListener != null) {
      _logoStream!.removeListener(_logoListener!);
    }
    _controller.removeStatusListener(_handleAnimationStatus);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: BrandSplashScreen.backgroundEdgeColor,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: BrandSplashScreen.backgroundEdgeColor,
        body: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final Size viewportSize = constraints.biggest;
            final double badgeDiameter =
                BrandSplashScreen.badgeDiameterForSize(viewportSize);
            final double glowDiameter = badgeDiameter * 2.05;

            return Stack(
              fit: StackFit.expand,
              children: [
                // Forest-green background matching the brand palette.
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: Alignment.center,
                      radius: 0.95,
                      colors: [
                        BrandSplashScreen.backgroundCenterColor,
                        BrandSplashScreen.backgroundMidColor,
                        Color(BrandHex.splashEdge),
                        BrandSplashScreen.backgroundEdgeColor,
                      ],
                      stops: [0.0, 0.38, 0.72, 1.0],
                    ),
                  ),
                ),

                // Soft concentric warm-green glow behind the circular badge.
                Center(
                  child: IgnorePointer(
                    child: OverflowBox(
                      maxWidth: double.infinity,
                      maxHeight: double.infinity,
                      child: SizedBox(
                        width: glowDiameter,
                        height: glowDiameter,
                        child: const DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: RadialGradient(
                              colors: [
                                Color(0x6676A832),
                                Color(0x385C8230),
                                Color(0x153A5A1A),
                                Color(0x001E2D10),
                              ],
                              stops: [0.0, 0.44, 0.74, 1.0],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                // Centered raised 3D circular white badge with fade + scale entrance.
                Center(
                  child: FadeTransition(
                    key: const ValueKey<String>('brand_splash_fade'),
                    opacity: _fadeAnimation,
                    child: ScaleTransition(
                      key: const ValueKey<String>('brand_splash_scale'),
                      scale: _scaleAnimation,
                      child: _BrandCircularBadge(
                        diameter: badgeDiameter,
                        logoNaturalSize: _logoNaturalSize,
                      ),
                    ),
                  ),
                ),

                if (widget.errorMessage != null)
                  Positioned(
                    left: 24,
                    right: 24,
                    bottom: 48,
                    child: SafeArea(
                      top: false,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            widget.errorMessage!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          if (widget.onRetry != null) ...[
                            const SizedBox(height: 12),
                            ElevatedButton.icon(
                              onPressed: widget.onRetry,
                              icon: const Icon(Icons.refresh_rounded, size: 18),
                              label: const Text('Retry'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: const Color(BrandHex.primary),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 24,
                                  vertical: 12,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(24),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _BrandCircularBadge extends StatelessWidget {
  const _BrandCircularBadge({
    required this.diameter,
    required this.logoNaturalSize,
  });

  final double diameter;
  final Size? logoNaturalSize;

  /// The shipped asset (`910x1728`) is a full-screen portrait preview containing
  /// the clinic logo centered inside a circular badge (`cx=454, cy=854, d=636`).
  /// If replaced with a standalone rectangular/square logo, we automatically
  /// switch to padded `BoxFit.contain` with subtle edge border trimming.
  bool get _isFullScreenPortraitAsset {
    final Size? size = logoNaturalSize;
    if (size == null) return true;
    return (size.width / size.height) < 0.70;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey<String>('brand_splash_badge'),
      width: diameter,
      height: diameter,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFFFFFFF),
            Color(0xFFFAFAFA),
            Color(0xFFECEEED),
          ],
          stops: [0.0, 0.58, 1.0],
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.48),
            blurRadius: 28,
            offset: const Offset(0, 10),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.24),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipOval(
            child: _isFullScreenPortraitAsset
                ? _buildPortraitAssetArtwork()
                : _buildStandaloneLogoArtwork(),
          ),
          // Subtle 3D dome sheen & crisp edge highlight rim.
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.white.withValues(alpha: 0.14),
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.065),
                  ],
                  stops: const [0.0, 0.55, 1.0],
                ),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.80),
                  width: 1.25,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Crops cleanly onto the circular artwork region of the `910x1728` asset so
  /// proportions, colors, doctor's name, clinic name, and tagline match 1:1
  /// without any dark outer framing leaking inside the badge.
  Widget _buildPortraitAssetArtwork() {
    const double sourceWidth = 910.0;
    const double sourceHeight = 1728.0;
    const double cropDiameter = 636.0;
    const double centerOffsetX = 1.0; // (455 - 454)
    const double centerOffsetY = 10.0; // (864 - 854)

    final double scale = diameter / cropDiameter;

    return OverflowBox(
      maxWidth: double.infinity,
      maxHeight: double.infinity,
      child: Transform.translate(
        offset: Offset(centerOffsetX * scale, centerOffsetY * scale),
        child: SizedBox(
          width: sourceWidth * scale,
          height: sourceHeight * scale,
          child: Image.asset(
            BrandSplashScreen.logoAssetPath,
            fit: BoxFit.contain,
            gaplessPlayback: true,
            filterQuality: FilterQuality.high,
            semanticLabel:
                Brand.appName,
            errorBuilder: (_, _, _) => _buildFallbackWordmark(),
          ),
        ),
      ),
    );
  }

  /// Fits either the pre-rendered circular 3D splash badge (`720x720`) edge-to-edge
  /// or a rectangular/square logo cleanly inside the circle.
  Widget _buildStandaloneLogoArtwork() {
    final Size? size = logoNaturalSize;
    final bool isPreRenderedCircle =
        BrandSplashScreen.logoAssetPath ==
            Brand.splashAsset ||
        (size != null && (size.width - size.height).abs() <= 2);

    if (isPreRenderedCircle) {
      return Image.asset(
        BrandSplashScreen.logoAssetPath,
        width: diameter,
        height: diameter,
        fit: BoxFit.contain,
        gaplessPlayback: true,
        filterQuality: FilterQuality.high,
        semanticLabel:
            Brand.appName,
        errorBuilder: (_, _, _) => _buildFallbackWordmark(),
      );
    }

    final Size resolved = size!;
    final double aspectRatio = resolved.width / resolved.height;

    return Padding(
      padding: EdgeInsets.all(diameter * 0.13),
      child: Center(
        child: AspectRatio(
          aspectRatio: aspectRatio,
          child: ClipRect(
            clipper: const _BorderTrimClipper(trimFraction: 0.028),
            child: Image.asset(
              BrandSplashScreen.logoAssetPath,
              fit: BoxFit.contain,
              gaplessPlayback: true,
              filterQuality: FilterQuality.high,
              semanticLabel:
                  Brand.appName,
              errorBuilder: (_, _, _) => _buildFallbackWordmark(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFallbackWordmark() {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(20),
        child: Text(
          Brand.appName,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Color(BrandHex.primary),
            fontSize: 20,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}

class _BorderTrimClipper extends CustomClipper<Rect> {
  const _BorderTrimClipper({required this.trimFraction});

  final double trimFraction;

  @override
  Rect getClip(Size size) {
    final double dx = size.width * trimFraction;
    final double dy = size.height * trimFraction;
    return Rect.fromLTRB(dx, dy, size.width - dx, size.height - dy);
  }

  @override
  bool shouldReclip(_BorderTrimClipper oldClipper) {
    return oldClipper.trimFraction != trimFraction;
  }
}
