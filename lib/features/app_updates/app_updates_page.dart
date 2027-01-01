import 'package:nutraite/core/brand/brand.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app_update_controller.dart';
import 'app_update_models.dart';
import 'app_update_service.dart';

class AppUpdatesPage extends StatefulWidget {
  const AppUpdatesPage({
    super.key,
    this.releaseUrl = const String.fromEnvironment('BRAND_RELEASE_URL'),
    this.gateway,
    this.controller,
    this.packageInfoLoader,
    this.httpClientBuilder,
    this.autoCheckOnOpen = false,
  });

  final String releaseUrl;
  final AppUpdateGateway? gateway;
  final AppUpdateController? controller;
  final UpdatePackageInfoLoader? packageInfoLoader;
  final UpdateHttpClientBuilder? httpClientBuilder;
  final bool autoCheckOnOpen;

  @override
  State<AppUpdatesPage> createState() => _AppUpdatesPageState();
}

class _AppUpdatesPageState extends State<AppUpdatesPage>
    with WidgetsBindingObserver {
  // Nutricare Clinic theme palette matching specification & mockup
  static const _darkGreen = Color(BrandHex.primarySoft);
  static const _secondaryGreen = Color(BrandHex.staffMid);
  static const _freshGreen = Color(0xFF83C83F);
  static const _background = Color(0xFFF6F5EC);
  static const _cardWhite = Colors.white;
  static const _borderColor = Color(BrandHex.tint6);
  static const _textDark = Color(BrandHex.ink);
  static const _textMuted = Color(0xFF4B6358);
  static const _paleTile = Color(BrandHex.tintLeaf);
  static const _badgeFill = Color(BrandHex.tint6);
  static const _errorBg = Color(0xFFFEE2E2);
  static const _errorFg = Color(0xFFB91C1C);
  static const _warningBg = Color(0xFFFEF3C7);
  static const _warningFg = Color(0xFF92400E);

  late final AppUpdateController _controller;
  late final bool _ownsController;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    if (widget.controller != null) {
      _controller = widget.controller!;
      _ownsController = false;
    } else {
      final gateway =
          widget.gateway ??
          DefaultAppUpdateService(
            releaseUrl: widget.releaseUrl,
            packageInfoLoader: widget.packageInfoLoader,
            httpClientBuilder: widget.httpClientBuilder,
          );
      _controller = AppUpdateController(service: gateway);
      _ownsController = true;
    }

    unawaited(_bootstrap());
  }

  Future<void> _bootstrap() async {
    await _controller.initialize();
    if (widget.autoCheckOnOpen && mounted) {
      await _controller.checkForUpdates();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_controller.onAppResumed());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<AppUpdateController>.value(
      value: _controller,
      child: Scaffold(
        backgroundColor: _background,
        appBar: AppBar(
          backgroundColor: _darkGreen,
          foregroundColor: Colors.white,
          elevation: 0,
          title: const Text(
            'App Updates',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 19,
            ),
          ),
        ),
        body: SafeArea(
          child: Consumer<AppUpdateController>(
            builder: (context, ctrl, _) {
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                children: [
                  _ClinicIdentityHeader(controller: ctrl),
                  const SizedBox(height: 12),
                  const _KeepUpdatedBannerCard(),
                  const SizedBox(height: 12),
                  _CheckUpdatesCard(controller: ctrl),
                  const SizedBox(height: 12),
                  _UpdateStatusSection(controller: ctrl),
                  const SizedBox(height: 12),
                  const _FooterGuidanceCard(),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ClinicIdentityHeader extends StatelessWidget {
  const _ClinicIdentityHeader({required this.controller});

  final AppUpdateController controller;

  @override
  Widget build(BuildContext context) {
    final installed = controller.installedInfo;
    final appName = (installed?.appName.trim().isNotEmpty ?? false)
        ? installed!.appName.trim()
        : Brand.appName;

    final versionText = installed == null
        ? 'Checking installed app version...'
        : 'Installed version: ${controller.installedVersionLabel} · Build ${controller.installedBuildLabel}';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _AppUpdatesPageState._borderColor),
            ),
            padding: const EdgeInsets.all(6),
            child: Image.asset(
              Brand.logoAsset,
              fit: BoxFit.contain,
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) => Image.asset(
                Brand.logoAsset,
                fit: BoxFit.contain,
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => const Icon(
                  Icons.local_hospital_rounded,
                  color: _AppUpdatesPageState._darkGreen,
                  size: 30,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  appName,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: _AppUpdatesPageState._textDark,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  versionText,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                    color: _AppUpdatesPageState._textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _KeepUpdatedBannerCard extends StatelessWidget {
  const _KeepUpdatedBannerCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _AppUpdatesPageState._borderColor),
        gradient: const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Color(0xFFFFFFFF), Color(BrandHex.tint4), Color(0xFFCDEBA9)],
        ),
        boxShadow: [
          BoxShadow(
            color: _AppUpdatesPageState._darkGreen.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(16, 16, 14, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Keep Your App Updated',
                  style: TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: _AppUpdatesPageState._textDark,
                  ),
                ),
                SizedBox(height: 5),
                Text(
                  'Get the latest features, improvements and bug fixes for a better experience.',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.35,
                    color: _AppUpdatesPageState._textMuted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 68,
            height: 62,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned(
                  left: 2,
                  bottom: 6,
                  child: Transform.rotate(
                    angle: -0.5,
                    child: const Icon(
                      Icons.eco_rounded,
                      color: _AppUpdatesPageState._freshGreen,
                      size: 24,
                    ),
                  ),
                ),
                Positioned(
                  right: 2,
                  bottom: 6,
                  child: Transform.rotate(
                    angle: 0.45,
                    child: const Icon(
                      Icons.eco_rounded,
                      color: Color(0xFF69B52C),
                      size: 22,
                    ),
                  ),
                ),
                Container(
                  width: 40,
                  height: 56,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color: _AppUpdatesPageState._textDark,
                      width: 2.0,
                    ),
                  ),
                  child: const Center(
                    child: Icon(
                      Icons.file_download_outlined,
                      color: _AppUpdatesPageState._darkGreen,
                      size: 22,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CheckUpdatesCard extends StatelessWidget {
  const _CheckUpdatesCard({required this.controller});

  final AppUpdateController controller;

  @override
  Widget build(BuildContext context) {
    final isChecking = controller.status == AppUpdateStatus.checking;
    final isDownloading = controller.status == AppUpdateStatus.downloading;

    return _WhiteSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _TileIconBox(icon: Icons.sync_rounded),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Check for Updates',
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: _AppUpdatesPageState._textDark,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Find out if a newer version of ${Brand.appName} is available.',
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.35,
                        color: _AppUpdatesPageState._textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 48,
            child: ElevatedButton(
              onPressed: (isChecking || isDownloading)
                  ? null
                  : controller.checkForUpdates,
              style: ElevatedButton.styleFrom(
                backgroundColor: _AppUpdatesPageState._darkGreen,
                foregroundColor: Colors.white,
                disabledBackgroundColor: _AppUpdatesPageState._darkGreen
                    .withValues(alpha: 0.55),
                disabledForegroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: isChecking
                  ? const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Colors.white,
                          ),
                        ),
                        SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            'Checking for Updates...',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    )
                  : const Text(
                      'Check for Updates',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _UpdateStatusSection extends StatelessWidget {
  const _UpdateStatusSection({required this.controller});

  final AppUpdateController controller;

  @override
  Widget build(BuildContext context) {
    switch (controller.status) {
      case AppUpdateStatus.initial:
        return _WhiteSectionCard(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              _TileIconBox(
                icon: Icons.verified_user_outlined,
                iconColor: _AppUpdatesPageState._secondaryGreen,
              ),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Update Status',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: _AppUpdatesPageState._textDark,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Tap "Check for Updates" to check the latest ${Brand.appName} release and review release notes.',
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.35,
                        color: _AppUpdatesPageState._textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );

      case AppUpdateStatus.checking:
        return _WhiteSectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: const [
                  SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: _AppUpdatesPageState._secondaryGreen,
                    ),
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Checking for the latest ${Brand.appName} release...',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: _AppUpdatesPageState._textDark,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: const LinearProgressIndicator(
                  minHeight: 6,
                  color: _AppUpdatesPageState._darkGreen,
                  backgroundColor: _AppUpdatesPageState._borderColor,
                ),
              ),
            ],
          ),
        );

      case AppUpdateStatus.upToDate:
        final latest = controller.availableUpdate;
        final ver = controller.installedVersionLabel;
        final build = controller.installedBuildLabel;
        return _WhiteSectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _StatusPill(
                label: 'Up to Date',
                bgColor: _AppUpdatesPageState._badgeFill,
                textColor: _AppUpdatesPageState._darkGreen,
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _TileIconBox(
                    icon: Icons.check_circle_outline_rounded,
                    iconColor: _AppUpdatesPageState._secondaryGreen,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'You are using the latest version',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: _AppUpdatesPageState._textDark,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          latest != null && latest.latestBuildNumber.isNotEmpty
                              ? 'Current Version: $ver (Build $build) · Latest: ${latest.latestVersion} (Build ${latest.latestBuildNumber})'
                              : 'Current Version: $ver (Build $build)',
                          style: const TextStyle(
                            fontSize: 13,
                            color: _AppUpdatesPageState._textMuted,
                          ),
                        ),
                        if (controller.infoMessage != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            controller.infoMessage!,
                            key: const ValueKey('app_update_up_to_date_note'),
                            style: const TextStyle(
                              fontSize: 12.5,
                              height: 1.35,
                              color: _AppUpdatesPageState._secondaryGreen,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        );

      case AppUpdateStatus.updateAvailable:
        final update = controller.availableUpdate!;
        return _UpdateAvailableCard(controller: controller, update: update);

      case AppUpdateStatus.downloading:
        return _DownloadingCard(controller: controller);

      case AppUpdateStatus.downloaded:
        return _DownloadCompletedCard(controller: controller);

      case AppUpdateStatus.installing:
        return _InstallationInitiatedCard(controller: controller);

      case AppUpdateStatus.error:
        return _ErrorStateCard(controller: controller);
    }
  }
}

class _UpdateAvailableCard extends StatelessWidget {
  const _UpdateAvailableCard({required this.controller, required this.update});

  final AppUpdateController controller;
  final AppUpdateInfo update;

  @override
  Widget build(BuildContext context) {
    final latestBuildSuffix = update.latestBuildNumber.isNotEmpty
        ? ' (Build ${update.latestBuildNumber})'
        : '';
    final sizeLabel = update.formattedFileSize;
    final buttonText = sizeLabel != null
        ? 'Download & Update ($sizeLabel)'
        : 'Download & Update';
    final notes = update.releaseNotesLines;

    return _WhiteSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              const _StatusPill(
                label: 'Update Available',
                bgColor: _AppUpdatesPageState._badgeFill,
                textColor: _AppUpdatesPageState._darkGreen,
              ),
              if (update.isMandatory)
                const _StatusPill(
                  label: 'Mandatory Update',
                  bgColor: _AppUpdatesPageState._warningBg,
                  textColor: _AppUpdatesPageState._warningFg,
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _TileIconBox(
                icon: Icons.cloud_download_outlined,
                iconColor: _AppUpdatesPageState._darkGreen,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'New Version: ${update.latestVersion}$latestBuildSuffix',
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: _AppUpdatesPageState._textDark,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Current Version: ${controller.installedVersionLabel} (Build ${controller.installedBuildLabel})',
                      style: const TextStyle(
                        fontSize: 13,
                        color: _AppUpdatesPageState._textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Text(
            "What's New",
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
              color: _AppUpdatesPageState._textDark,
            ),
          ),
          const SizedBox(height: 6),
          if (notes.isEmpty)
            const Text(
              'No release notes were provided by the server for this version.',
              style: TextStyle(
                fontSize: 13,
                height: 1.35,
                color: _AppUpdatesPageState._textMuted,
              ),
            )
          else
            for (final line in notes)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 5),
                      child: Icon(
                        Icons.circle,
                        size: 7,
                        color: _AppUpdatesPageState._darkGreen,
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        line,
                        style: const TextStyle(
                          fontSize: 13.5,
                          height: 1.35,
                          color: _AppUpdatesPageState._textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          if (controller.infoMessage != null) ...[
            const SizedBox(height: 10),
            Text(
              controller.infoMessage!,
              style: const TextStyle(
                fontSize: 12.5,
                color: _AppUpdatesPageState._secondaryGreen,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 16),
          SizedBox(
            height: 48,
            child: ElevatedButton.icon(
              onPressed: controller.downloadUpdate,
              style: ElevatedButton.styleFrom(
                backgroundColor: _AppUpdatesPageState._darkGreen,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: const Icon(Icons.file_download_outlined, size: 20),
              label: Text(
                buttonText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DownloadingCard extends StatelessWidget {
  const _DownloadingCard({required this.controller});

  final AppUpdateController controller;

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 MB';
    final mb = bytes / (1024 * 1024);
    if (mb >= 1) return '${mb.toStringAsFixed(1)} MB';
    return '${(bytes / 1024).round()} KB';
  }

  @override
  Widget build(BuildContext context) {
    final progress = controller.downloadProgress;
    final percent = controller.downloadPercent;
    final received = controller.receivedBytes;
    final total = controller.totalBytes;
    final sizeText = total > 0
        ? '${_formatBytes(received)} of ${_formatBytes(total)}'
        : _formatBytes(received);

    return _WhiteSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Downloading APK Update...',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: _AppUpdatesPageState._textDark,
                  ),
                ),
              ),
              _StatusPill(
                label: progress == null ? 'Downloading' : '$percent%',
                bgColor: _AppUpdatesPageState._badgeFill,
                textColor: _AppUpdatesPageState._darkGreen,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Version ${controller.availableUpdate?.latestVersion ?? ''} · $sizeText',
            style: const TextStyle(
              fontSize: 13,
              color: _AppUpdatesPageState._textMuted,
            ),
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              color: _AppUpdatesPageState._darkGreen,
              backgroundColor: _AppUpdatesPageState._borderColor,
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 44,
            child: OutlinedButton(
              onPressed: controller.cancelDownload,
              style: OutlinedButton.styleFrom(
                foregroundColor: _AppUpdatesPageState._darkGreen,
                side: const BorderSide(
                  color: _AppUpdatesPageState._borderColor,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'Cancel Download',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DownloadCompletedCard extends StatelessWidget {
  const _DownloadCompletedCard({required this.controller});

  final AppUpdateController controller;

  @override
  Widget build(BuildContext context) {
    final update = controller.availableUpdate;
    final needsPermission = !controller.installPermissionGranted;

    return _WhiteSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: const [
              _StatusPill(
                label: 'Download Completed',
                bgColor: _AppUpdatesPageState._badgeFill,
                textColor: _AppUpdatesPageState._darkGreen,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _TileIconBox(
                icon: Icons.verified_outlined,
                iconColor: _AppUpdatesPageState._secondaryGreen,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      update != null
                          ? 'Ready to Install v${update.latestVersion}'
                          : 'APK Ready to Install',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: _AppUpdatesPageState._textDark,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      controller.infoMessage ??
                          'The APK package has been verified on your device.',
                      style: const TextStyle(
                        fontSize: 13,
                        height: 1.35,
                        color: _AppUpdatesPageState._textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (needsPermission) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: _AppUpdatesPageState._warningBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Text(
                'Permission needed: Allow "Install unknown apps" for ${Brand.appName} when Settings opens, then return here to install.',
                style: TextStyle(
                  fontSize: 12.5,
                  color: _AppUpdatesPageState._warningFg,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          SizedBox(
            height: 48,
            child: ElevatedButton.icon(
              onPressed: controller.installDownloadedUpdate,
              style: ElevatedButton.styleFrom(
                backgroundColor: _AppUpdatesPageState._darkGreen,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: const Icon(Icons.system_update_alt_rounded, size: 20),
              label: const Text(
                'Install Update',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InstallationInitiatedCard extends StatelessWidget {
  const _InstallationInitiatedCard({required this.controller});

  final AppUpdateController controller;

  @override
  Widget build(BuildContext context) {
    return _WhiteSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Wrap(
            children: [
              _StatusPill(
                label: 'Installation Initiated',
                bgColor: Color(BrandHex.tint5),
                textColor: _AppUpdatesPageState._secondaryGreen,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _TileIconBox(
                icon: Icons.system_update_rounded,
                iconColor: _AppUpdatesPageState._secondaryGreen,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Follow Android Installer Prompt',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: _AppUpdatesPageState._textDark,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      controller.infoMessage ??
                          'Android\'s package installer has been opened. Tap "Install" on the system prompt to complete the update.',
                      style: const TextStyle(
                        fontSize: 13,
                        height: 1.35,
                        color: _AppUpdatesPageState._textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 46,
            child: ElevatedButton.icon(
              onPressed: controller.installDownloadedUpdate,
              style: ElevatedButton.styleFrom(
                backgroundColor: _AppUpdatesPageState._darkGreen,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: const Icon(Icons.install_mobile_rounded, size: 19),
              label: const Text(
                'Open Installer Again',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorStateCard extends StatelessWidget {
  const _ErrorStateCard({required this.controller});

  final AppUpdateController controller;

  @override
  Widget build(BuildContext context) {
    return _WhiteSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Wrap(
            children: [
              _StatusPill(
                label: 'Update Failed',
                bgColor: _AppUpdatesPageState._errorBg,
                textColor: _AppUpdatesPageState._errorFg,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: _AppUpdatesPageState._errorBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.error_outline_rounded,
                  color: _AppUpdatesPageState._errorFg,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Could Not Complete Update',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: _AppUpdatesPageState._textDark,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      controller.errorMessage ??
                          'Something went wrong while updating. Please try again.',
                      style: const TextStyle(
                        fontSize: 13,
                        height: 1.35,
                        color: _AppUpdatesPageState._textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 46,
            child: ElevatedButton.icon(
              onPressed: controller.retry,
              style: ElevatedButton.styleFrom(
                backgroundColor: _AppUpdatesPageState._darkGreen,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: const Icon(Icons.refresh_rounded, size: 19),
              label: const Text(
                'Retry',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FooterGuidanceCard extends StatelessWidget {
  const _FooterGuidanceCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFF3F5EE),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _AppUpdatesPageState._borderColor),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: const [
          Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(
              Icons.info_outline_rounded,
              color: _AppUpdatesPageState._textDark,
              size: 19,
            ),
          ),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'The app will download a new APK and guide you to install the update.',
              style: TextStyle(
                fontSize: 12.5,
                height: 1.35,
                color: _AppUpdatesPageState._textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WhiteSectionCard extends StatelessWidget {
  const _WhiteSectionCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _AppUpdatesPageState._cardWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _AppUpdatesPageState._borderColor),
        boxShadow: [
          BoxShadow(
            color: _AppUpdatesPageState._darkGreen.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _TileIconBox extends StatelessWidget {
  const _TileIconBox({
    required this.icon,
    this.iconColor = _AppUpdatesPageState._darkGreen,
  });

  final IconData icon;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        color: _AppUpdatesPageState._paleTile,
        borderRadius: BorderRadius.circular(12),
      ),
      alignment: Alignment.center,
      child: Icon(icon, color: iconColor, size: 24),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.label,
    required this.bgColor,
    required this.textColor,
  });

  final String label;
  final Color bgColor;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: textColor,
        ),
      ),
    );
  }
}
