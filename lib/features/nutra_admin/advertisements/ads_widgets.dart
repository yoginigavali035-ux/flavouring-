import 'dart:io' show File;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../ui/admin_panels.dart';
import '../ui/admin_ui.dart';
import 'ads_logic.dart';

// ── Media ──────────────────────────────────────────────────────────────────

/// Square thumbnail: the image itself, or a play tile for videos.
class AdThumb extends StatelessWidget {
  const AdThumb({super.key, required this.ad, this.size = 72});
  final Map<String, dynamic> ad;
  final double size;

  @override
  Widget build(BuildContext context) {
    final url = adFileUrl(ad);
    final video = adType(ad) == 'video';
    Widget placeholder(IconData i) => Container(
      color: AdminTokens.oliveSoft,
      alignment: Alignment.center,
      child: Icon(i, color: AdminTokens.olive, size: size * 0.42),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: size,
        height: size,
        child: video
            ? Container(
                color: AdminTokens.olive,
                alignment: Alignment.center,
                child: Icon(
                  Icons.play_circle_fill_rounded,
                  color: Colors.white,
                  size: size * 0.46,
                ),
              )
            : url.isEmpty
            ? placeholder(Icons.image_outlined)
            : Image.network(
                url,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) =>
                    placeholder(Icons.broken_image_outlined),
                loadingBuilder: (_, child, p) =>
                    p == null ? child : placeholder(Icons.image_outlined),
              ),
      ),
    );
  }
}

/// Inline video player with play / pause. Falls back to [fallback] when the
/// platform cannot play it (web blobs, missing codec, tests).
class AdVideoPreview extends StatefulWidget {
  const AdVideoPreview({
    super.key,
    this.filePath,
    this.url,
    required this.fallback,
  });
  final String? filePath;
  final String? url;
  final Widget fallback;

  /// Tests switch this off (no video plugin there).
  static bool enabled = true;

  @override
  State<AdVideoPreview> createState() => _AdVideoPreviewState();
}

class _AdVideoPreviewState extends State<AdVideoPreview> {
  VideoPlayerController? _c;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    if (!AdVideoPreview.enabled) return setState(() => _failed = true);
    try {
      final VideoPlayerController c;
      if (widget.filePath != null && !kIsWeb) {
        c = VideoPlayerController.file(File(widget.filePath!));
      } else if (widget.url != null && widget.url!.isNotEmpty) {
        c = VideoPlayerController.networkUrl(Uri.parse(widget.url!));
      } else {
        throw StateError('no source');
      }
      _c = c;
      await c.initialize();
      c.addListener(_tick);
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _tick() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _c?.removeListener(_tick);
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    if (_failed) return widget.fallback;
    if (c == null || !c.value.isInitialized) {
      return Container(
        height: 180,
        decoration: BoxDecoration(
          color: AdminTokens.olive,
          borderRadius: BorderRadius.circular(12),
        ),
        alignment: Alignment.center,
        child: const SizedBox(
          width: 26,
          height: 26,
          child: CircularProgressIndicator(
            color: Colors.white,
            strokeWidth: 2.4,
          ),
        ),
      );
    }
    final playing = c.value.isPlaying;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: AspectRatio(
        aspectRatio: c.value.aspectRatio <= 0 ? 16 / 9 : c.value.aspectRatio,
        child: Stack(
          fit: StackFit.expand,
          children: [
            VideoPlayer(c),
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => playing ? c.pause() : c.play(),
                child: AnimatedOpacity(
                  opacity: playing ? 0 : 1,
                  duration: adminDuration(context, 180),
                  child: Container(
                    color: Colors.black26,
                    alignment: Alignment.center,
                    child: Icon(
                      Icons.play_circle_fill_rounded,
                      color: Colors.white,
                      size: 56,
                      semanticLabel: playing ? 'Pause video' : 'Play video',
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: VideoProgressIndicator(
                c,
                allowScrubbing: true,
                colors: const VideoProgressColors(
                  playedColor: Colors.white,
                  bufferedColor: Colors.white38,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Small pieces ──────────────────────────────────────────────────────────

class AdTypeBadge extends StatelessWidget {
  const AdTypeBadge({super.key, required this.type});
  final String type;

  @override
  Widget build(BuildContext context) {
    final video = type == 'video';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AdminTokens.background,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AdminTokens.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            video ? Icons.videocam_outlined : Icons.image_outlined,
            size: 13,
            color: AdminTokens.olive,
          ),
          const SizedBox(width: 4),
          Text(
            video ? 'Video' : 'Image',
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AdminTokens.text,
            ),
          ),
        ],
      ),
    );
  }
}

/// Active / Inactive pill; cross-fades when the status changes.
class AdStatusPill extends StatelessWidget {
  const AdStatusPill({super.key, required this.active});
  final bool active;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: adminDuration(context, 220),
    transitionBuilder: (c, a) => FadeTransition(
      opacity: a,
      child: ScaleTransition(scale: a, child: c),
    ),
    child: Container(
      key: ValueKey(active),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: active ? AdminTokens.successSoft : AdminTokens.background,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: active ? Colors.transparent : AdminTokens.border,
        ),
      ),
      child: Text(
        active ? 'Active' : 'Inactive',
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: active ? AdminTokens.olive : AdminTokens.sub,
        ),
      ),
    ),
  );
}

class _Meta extends StatelessWidget {
  const _Meta(this.icon, this.label);
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 14, color: AdminTokens.sub),
      const SizedBox(width: 4),
      Text(
        label,
        style: const TextStyle(
          fontSize: 12,
          color: AdminTokens.sub,
          fontWeight: FontWeight.w600,
        ),
      ),
    ],
  );
}

/// 44 px circular action with tooltip + semantics.
class AdAction extends StatelessWidget {
  const AdAction({
    super.key,
    required this.icon,
    required this.label,
    required this.fg,
    required this.bg,
    required this.onPressed,
    this.busy = false,
  });
  final IconData icon;
  final String label;
  final Color fg, bg;
  final VoidCallback onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) => AdminPressScale(
    child: Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        child: Material(
          color: bg,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: busy ? null : onPressed,
            child: SizedBox(
              width: 44,
              height: 44,
              child: Center(
                child: busy
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: fg,
                        ),
                      )
                    : AnimatedSwitcher(
                        duration: adminDuration(context, 200),
                        child: Icon(
                          icon,
                          key: ValueKey(icon),
                          size: 21,
                          color: fg,
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

// ── Stats ─────────────────────────────────────────────────────────────────

class AdStatsGrid extends StatelessWidget {
  const AdStatsGrid({super.key, required this.stats});
  final AdStats stats;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final scale = mq.textScaler.scale(1).clamp(1.0, 1.4);
    final items = [
      ('Total Ads', stats.total, Icons.campaign_outlined, 'ads_stat_total'),
      (
        'Active',
        stats.active,
        Icons.check_circle_outline_rounded,
        'ads_stat_active',
      ),
      ('Images', stats.images, Icons.image_outlined, 'ads_stat_images'),
      ('Videos', stats.videos, Icons.videocam_outlined, 'ads_stat_videos'),
    ];
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      itemCount: items.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: mq.size.width >= 700 ? 4 : 2,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        mainAxisExtent: 66 * scale,
      ),
      itemBuilder: (_, i) {
        final (label, value, icon, key) = items[i];
        return Container(
          key: ValueKey(key),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(AdminTokens.radius),
            border: Border.all(color: AdminTokens.border),
            boxShadow: AdminTokens.shadow,
          ),
          child: Row(
            children: [
              AdminIconBox(icon, size: 38),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AdminTokens.sub,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      '$value',
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: AdminTokens.text,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ── Card ──────────────────────────────────────────────────────────────────

class AdCard extends StatelessWidget {
  const AdCard({
    super.key,
    required this.ad,
    required this.onView,
    required this.onEdit,
    required this.onToggle,
    required this.onDelete,
    this.toggling = false,
  });

  final Map<String, dynamic> ad;
  final VoidCallback onView, onEdit, onToggle, onDelete;
  final bool toggling;

  @override
  Widget build(BuildContext context) {
    final id = adId(ad);
    final active = adActive(ad);
    final desc = adDescription(ad);
    return Container(
      key: ValueKey('ad_card_$id'),
      decoration: AdminTokens.cardDecoration(),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(AdminTokens.radius),
          onTap: onView,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AdThumb(ad: ad),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              AdTypeBadge(type: adType(ad)),
                              AdStatusPill(active: active),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            adTitle(ad),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: AdminTokens.text,
                              height: 1.25,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (desc.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    desc,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AdminTokens.sub,
                      height: 1.4,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Wrap(
                  spacing: 14,
                  runSpacing: 6,
                  children: [
                    _Meta(
                      Icons.calendar_today_outlined,
                      adDate(ad['createdAt']),
                    ),
                    _Meta(
                      Icons.visibility_outlined,
                      '${adCount(ad['views'])} views',
                    ),
                    _Meta(
                      Icons.touch_app_outlined,
                      '${adCount(ad['clicks'])} clicks',
                    ),
                  ],
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Divider(height: 1, color: AdminTokens.border),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    AdAction(
                      key: ValueKey('ad_view_$id'),
                      icon: Icons.visibility_outlined,
                      label: 'View advertisement',
                      fg: AdminTokens.olive,
                      bg: AdminTokens.oliveSoft,
                      onPressed: onView,
                    ),
                    const SizedBox(width: 10),
                    AdAction(
                      key: ValueKey('ad_edit_$id'),
                      icon: Icons.edit_outlined,
                      label: 'Edit advertisement',
                      fg: Colors.white,
                      bg: AdminTokens.olive,
                      onPressed: onEdit,
                    ),
                    const SizedBox(width: 10),
                    AdAction(
                      key: ValueKey('ad_toggle_$id'),
                      icon: active
                          ? Icons.toggle_on_rounded
                          : Icons.toggle_off_rounded,
                      label: active
                          ? 'Deactivate advertisement'
                          : 'Activate advertisement',
                      fg: active ? AdminTokens.success : AdminTokens.sub,
                      bg: active
                          ? AdminTokens.successSoft
                          : AdminTokens.background,
                      busy: toggling,
                      onPressed: onToggle,
                    ),
                    const SizedBox(width: 10),
                    AdAction(
                      key: ValueKey('ad_delete_$id'),
                      icon: Icons.delete_outline_rounded,
                      label: 'Delete advertisement',
                      fg: AdminTokens.error,
                      bg: AdminTokens.errorSoft,
                      onPressed: onDelete,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Details ───────────────────────────────────────────────────────────────

Future<void> showAdDetails(
  BuildContext context,
  Map<String, dynamic> ad, {
  required VoidCallback onEdit,
  required Future<void> Function(String url) onOpenUrl,
}) {
  return showAdminPanel<void>(
    context,
    label: 'Close advertisement',
    builder: (wide) => Builder(
      builder: (ctx) {
        final url = adFileUrl(ad);
        final video = adType(ad) == 'video';
        final desc = adDescription(ad);
        Widget row(String l, String v) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              Text(
                l,
                style: const TextStyle(fontSize: 13, color: AdminTokens.sub),
              ),
              const Spacer(),
              Text(
                v,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AdminTokens.text,
                ),
              ),
            ],
          ),
        );
        final openBtn = OutlinedButton.icon(
          key: const ValueKey('ad_open_video'),
          style: adminSecondaryButtonStyle(foreground: AdminTokens.olive),
          onPressed: url.isEmpty ? null : () => onOpenUrl(url),
          icon: const Icon(Icons.open_in_new_rounded, size: 18),
          label: const Text('Open Video'),
        );
        final media = video
            ? AdVideoPreview(
                url: url,
                fallback: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  decoration: BoxDecoration(
                    color: AdminTokens.olive,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.play_circle_fill_rounded,
                    color: Colors.white,
                    size: 56,
                  ),
                ),
              )
            : ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: url.isEmpty
                    ? Container(
                        height: 180,
                        color: AdminTokens.oliveSoft,
                        child: const Center(
                          child: Icon(
                            Icons.image_outlined,
                            color: AdminTokens.olive,
                            size: 44,
                          ),
                        ),
                      )
                    : Image.network(
                        url,
                        width: double.infinity,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => Container(
                          height: 180,
                          color: AdminTokens.oliveSoft,
                          child: const Center(
                            child: Icon(
                              Icons.broken_image_outlined,
                              color: AdminTokens.olive,
                              size: 44,
                            ),
                          ),
                        ),
                      ),
              );
        return AdminPanelSurface(
          wide: wide,
          maxWidth: 560,
          child: Column(
            key: const ValueKey('ad_details'),
            mainAxisSize: MainAxisSize.min,
            children: [
              AdminPanelHeader(
                icon: Icons.campaign_outlined,
                title: adTitle(ad),
                handle: !wide,
                onClose: () => Navigator.pop(ctx),
              ),
              const Divider(height: 1, color: AdminTokens.border),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        children: [
                          AdTypeBadge(type: adType(ad)),
                          AdStatusPill(active: adActive(ad)),
                        ],
                      ),
                      const SizedBox(height: 12),
                      media,
                      if (video) ...[
                        const SizedBox(height: 10),
                        SizedBox(width: double.infinity, child: openBtn),
                      ],
                      if (desc.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        const Text(
                          'Description',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: AdminTokens.text,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          desc,
                          style: const TextStyle(
                            fontSize: 13.5,
                            color: AdminTokens.sub,
                            height: 1.45,
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                        decoration: BoxDecoration(
                          color: AdminTokens.background,
                          borderRadius: BorderRadius.circular(
                            AdminTokens.fieldRadius,
                          ),
                          border: Border.all(color: AdminTokens.border),
                        ),
                        child: Column(
                          children: [
                            row('Views', '${adCount(ad['views'])}'),
                            row('Clicks', '${adCount(ad['clicks'])}'),
                            row('Created', adDate(ad['createdAt'])),
                            if (ad['displayEndDate'] != null)
                              row('Display ends', adDate(ad['displayEndDate'])),
                            if (adCount(ad['fileSize']) > 0)
                              row(
                                'File size',
                                formatBytes(adCount(ad['fileSize'])),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      key: const ValueKey('ad_details_edit'),
                      style: adminPrimaryButtonStyle(),
                      onPressed: () {
                        Navigator.pop(ctx);
                        onEdit();
                      },
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: const Text('Edit Advertisement'),
                    ),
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
