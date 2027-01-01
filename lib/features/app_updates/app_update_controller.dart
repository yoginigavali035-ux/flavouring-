import 'package:nutraite/core/brand/brand.dart';
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_update_models.dart';
import 'app_update_service.dart';

/// State container managing all 8 lifecycle states of the App Updates workflow.
class AppUpdateController extends ChangeNotifier {
  AppUpdateController({
    required AppUpdateGateway service,
    this.autoOpenInstallerOnComplete = true,
  }) : _service = service;

  final AppUpdateGateway _service;

  /// When true, verified downloads immediately launch the Android installer if
  /// `canRequestPackageInstalls()` is granted; otherwise stays on `downloaded`
  /// with an explicit "Install Update" button.
  final bool autoOpenInstallerOnComplete;

  AppUpdateStatus _status = AppUpdateStatus.initial;
  AppUpdateFailureStage _failureStage = AppUpdateFailureStage.none;
  PackageInfo? _installedInfo;
  AppUpdateInfo? _availableUpdate;
  String? _downloadedApkPath;
  String? _errorMessage;
  String? _infoMessage;
  bool _installPermissionGranted = true;
  bool _awaitingPermissionReturn = false;
  int _receivedBytes = 0;
  int _totalBytes = 0;
  CancelToken? _cancelToken;
  StreamSubscription<ApkInstallResult>? _installResultSub;
  bool _disposed = false;

  AppUpdateStatus get status => _status;
  AppUpdateFailureStage get failureStage => _failureStage;
  PackageInfo? get installedInfo => _installedInfo;
  AppUpdateInfo? get availableUpdate => _availableUpdate;
  String? get downloadedApkPath => _downloadedApkPath;
  String? get errorMessage => _errorMessage;
  String? get infoMessage => _infoMessage;
  bool get installPermissionGranted => _installPermissionGranted;
  bool get isBusy =>
      _status == AppUpdateStatus.checking ||
      _status == AppUpdateStatus.downloading;
  int get receivedBytes => _receivedBytes;
  int get totalBytes => _totalBytes;

  double? get downloadProgress {
    if (_status == AppUpdateStatus.downloaded ||
        _status == AppUpdateStatus.installing) {
      return 1.0;
    }
    if (_totalBytes <= 0) return null;
    return (_receivedBytes / _totalBytes).clamp(0.0, 1.0);
  }

  int get downloadPercent {
    final progress = downloadProgress;
    if (progress == null) return 0;
    return (progress * 100).round().clamp(0, 100);
  }

  String get installedVersionLabel {
    final v = _installedInfo?.version.trim() ?? '';
    return v.isEmpty ? '—' : v;
  }

  String get installedBuildLabel {
    final b = _installedInfo?.buildNumber.trim() ?? '';
    return b.isEmpty ? '—' : b;
  }

  Future<void> initialize() async {
    _installResultSub ??= _service.installResults.listen(
      _handleInstallCallback,
    );
    try {
      final info = await _service.loadPackageInfo();
      if (_disposed) return;
      _installedInfo = info;
      _safeNotify();
      unawaited(_refreshInstallPermission());
    } catch (e) {
      if (_disposed) return;
      _errorMessage = 'Unable to read installed app information.';
      _failureStage = AppUpdateFailureStage.check;
      _status = AppUpdateStatus.error;
      _safeNotify();
    }
  }

  Future<void> _refreshInstallPermission() async {
    final granted = await _service.canRequestPackageInstalls();
    if (_disposed) return;
    if (granted != _installPermissionGranted) {
      _installPermissionGranted = granted;
      _safeNotify();
    }
  }

  Future<void> onAppResumed() async {
    if (_disposed) return;
    final granted = await _service.canRequestPackageInstalls();
    if (_disposed) return;
    final changed = granted != _installPermissionGranted;
    _installPermissionGranted = granted;
    if (granted && _awaitingPermissionReturn) {
      _awaitingPermissionReturn = false;
      _infoMessage =
          'Install permission enabled. You can install the update now.';
      if (_downloadedApkPath != null && _status == AppUpdateStatus.downloaded) {
        _safeNotify();
        await installDownloadedUpdate();
        return;
      }
    }
    if (changed) {
      _safeNotify();
    }
  }

  Future<void> checkForUpdates() async {
    if (_status == AppUpdateStatus.checking ||
        _status == AppUpdateStatus.downloading) {
      return;
    }

    _status = AppUpdateStatus.checking;
    _errorMessage = null;
    _infoMessage = null;
    _failureStage = AppUpdateFailureStage.none;
    _downloadedApkPath = null;
    _safeNotify();

    try {
      final installed = _installedInfo ?? await _service.loadPackageInfo();
      if (_disposed) return;
      _installedInfo = installed;

      final result = await _service.checkForUpdates(installed);
      if (_disposed) return;

      _availableUpdate = result.latestRelease;
      if (result.hasUpdate &&
          result.latestRelease != null &&
          await _isKnownNotNewer(result.latestRelease!)) {
        if (_disposed) return;
        // This exact package was already downloaded and found to be the same
        // or an older build than the installed app, so Android cannot install
        // it. Do not offer it again until a different package is published.
        _availableUpdate = null;
        _infoMessage = _notNewerInfo;
        _status = AppUpdateStatus.upToDate;
      } else if (result.hasUpdate && result.latestRelease != null) {
        _status = AppUpdateStatus.updateAvailable;
      } else {
        _status = AppUpdateStatus.upToDate;
      }
      _safeNotify();
    } on AppUpdateException catch (e) {
      if (_disposed) return;
      _failureStage = e.stage;
      _errorMessage = e.message;
      _status = AppUpdateStatus.error;
      _safeNotify();
    } catch (e) {
      if (_disposed) return;
      _failureStage = AppUpdateFailureStage.check;
      _errorMessage = 'Could not check for updates: $e';
      _status = AppUpdateStatus.error;
      _safeNotify();
    }
  }

  Future<void> downloadUpdate() async {
    final update = _availableUpdate;
    if (update == null) return;
    if (_status == AppUpdateStatus.downloading) return;

    _cancelToken?.cancel('Restarting download');
    final cancelToken = CancelToken();
    _cancelToken = cancelToken;

    _status = AppUpdateStatus.downloading;
    _errorMessage = null;
    _infoMessage = null;
    _failureStage = AppUpdateFailureStage.none;
    _downloadedApkPath = null;
    _receivedBytes = 0;
    _totalBytes = update.fileSizeBytes ?? 0;
    _safeNotify();

    try {
      final path = await _service.downloadApk(
        update,
        cancelToken: cancelToken,
        onProgress: (received, total) {
          if (_disposed) return;
          _receivedBytes = received;
          if (total > 0) {
            _totalBytes = total;
          }
          _safeNotify();
        },
      );
      if (_disposed) return;

      final installedPkg =
          _installedInfo?.packageName ?? Brand.applicationId;
      final verification = await _service.verifyApk(
        path,
        expectedPackageName: installedPkg,
        expectedSizeBytes: update.fileSizeBytes,
      );
      if (_disposed) return;

      if (_isNotNewerThanInstalled(verification)) {
        await _rememberNotNewer(update);
        if (_disposed) return;
        _availableUpdate = null;
        _failureStage = AppUpdateFailureStage.none;
        _errorMessage = null;
        _infoMessage = _notNewerInfo;
        _status = AppUpdateStatus.upToDate;
        _safeNotify();
        return;
      }

      final verificationError = _validateVerification(verification);
      if (verificationError != null) {
        _failureStage = AppUpdateFailureStage.verification;
        _errorMessage = verificationError;
        _status = AppUpdateStatus.error;
        _safeNotify();
        return;
      }

      _downloadedApkPath = path;
      _totalBytes =
          verification.fileSize ??
          (_totalBytes > 0 ? _totalBytes : _receivedBytes);
      _receivedBytes = _totalBytes;
      _installPermissionGranted = await _service.canRequestPackageInstalls();
      if (_disposed) return;

      _status = AppUpdateStatus.downloaded;
      _infoMessage = 'APK downloaded and verified successfully.';
      _safeNotify();

      if (autoOpenInstallerOnComplete && _installPermissionGranted) {
        await installDownloadedUpdate();
      }
    } on AppUpdateException catch (e) {
      if (_disposed) return;
      if (cancelToken.isCancelled) {
        // Return cleanly to Update Available if user cancelled download.
        _status = _availableUpdate != null
            ? AppUpdateStatus.updateAvailable
            : AppUpdateStatus.initial;
        _errorMessage = null;
        _infoMessage = 'Download cancelled.';
        _safeNotify();
        return;
      }
      _failureStage = e.stage;
      _errorMessage = e.message;
      _status = AppUpdateStatus.error;
      _safeNotify();
    } catch (e) {
      if (_disposed) return;
      _failureStage = AppUpdateFailureStage.download;
      _errorMessage = 'Failed to download APK: $e';
      _status = AppUpdateStatus.error;
      _safeNotify();
    } finally {
      if (identical(_cancelToken, cancelToken)) {
        _cancelToken = null;
      }
    }
  }

  void cancelDownload() {
    final token = _cancelToken;
    if (token != null && !token.isCancelled) {
      token.cancel('Cancelled by user');
    }
  }

  Future<void> installDownloadedUpdate() async {
    final apkPath = _downloadedApkPath;
    if (apkPath == null || apkPath.isEmpty) {
      _failureStage = AppUpdateFailureStage.install;
      _errorMessage =
          'No verified APK is ready to install. Please download again.';
      _status = AppUpdateStatus.error;
      _safeNotify();
      return;
    }

    final installedPkg = _installedInfo?.packageName ?? Brand.applicationId;
    final verification = await _service.verifyApk(
      apkPath,
      expectedPackageName: installedPkg,
      expectedSizeBytes: _availableUpdate?.fileSizeBytes,
    );
    if (_disposed) return;

    if (_isNotNewerThanInstalled(verification)) {
      final update = _availableUpdate;
      if (update != null) await _rememberNotNewer(update);
      if (_disposed) return;
      _downloadedApkPath = null;
      _availableUpdate = null;
      _failureStage = AppUpdateFailureStage.none;
      _errorMessage = null;
      _infoMessage = _notNewerInfo;
      _status = AppUpdateStatus.upToDate;
      _safeNotify();
      return;
    }

    final verificationError = _validateVerification(verification);
    if (verificationError != null) {
      _downloadedApkPath = null;
      _failureStage = AppUpdateFailureStage.verification;
      _errorMessage = verificationError;
      _status = AppUpdateStatus.error;
      _safeNotify();
      return;
    }

    final canInstall = await _service.canRequestPackageInstalls();
    if (_disposed) return;
    _installPermissionGranted = canInstall;
    if (!canInstall) {
      _status = AppUpdateStatus.downloaded;
      _infoMessage =
          'Allow "Install unknown apps" for ${Brand.appName} in Settings, then tap Install Update.';
      _safeNotify();
      await requestInstallPermission();
      return;
    }

    final result = await _service.installApk(apkPath);
    if (_disposed) return;

    switch (result.outcome) {
      case ApkInstallOutcome.started:
        _status = AppUpdateStatus.installing;
        _errorMessage = null;
        _infoMessage =
            'Android package installer has been opened. Tap "Install" on the system prompt to complete your update.';
        _safeNotify();
        break;
      case ApkInstallOutcome.permissionRequired:
        _installPermissionGranted = false;
        _status = AppUpdateStatus.downloaded;
        _infoMessage =
            result.errorMessage ??
            'Please allow ${Brand.appName} to install updates from this source.';
        _safeNotify();
        await requestInstallPermission();
        break;
      case ApkInstallOutcome.invalidApk:
        _downloadedApkPath = null;
        _failureStage = AppUpdateFailureStage.verification;
        _errorMessage =
            result.errorMessage ??
            'Downloaded APK package is corrupted or invalid.';
        _status = AppUpdateStatus.error;
        _safeNotify();
        break;
      case ApkInstallOutcome.cancelled:
        _status = AppUpdateStatus.downloaded;
        _failureStage = AppUpdateFailureStage.none;
        _errorMessage = null;
        _infoMessage =
            result.errorMessage ??
            'Installation was cancelled. Tap "Install Update" to try again.';
        _safeNotify();
        break;
      case ApkInstallOutcome.error:
        _failureStage = AppUpdateFailureStage.install;
        _errorMessage =
            result.errorMessage ??
            'Unable to open the Android package installer.';
        _status = AppUpdateStatus.error;
        _safeNotify();
        break;
    }
  }

  static const String _notNewerPrefsKey = 'app_update_not_newer_package';
  static const String _notNewerInfo =
      'The update package currently published is not newer than the app '
      'installed on this phone, so there is nothing to install. You will see '
      'the update here as soon as a newer package is published.';

  /// True when the downloaded package's build is the same as or older than the
  /// installed build (Android refuses such an install).
  bool _isNotNewerThanInstalled(ApkVerificationResult verification) {
    // The native verifier reports these as invalid packages.
    const notNewerCodes = {
      'INSTALL_FAILED_VERSION_DOWNGRADE',
      'VERSION_CODE_NOT_HIGHER',
    };
    if (notNewerCodes.contains(verification.errorCode)) return true;
    if (!verification.isValid) return false;
    final installedBuild = parseBuildInt(_installedInfo?.buildNumber);
    final apkBuild = verification.versionCode;
    return installedBuild != null &&
        apkBuild != null &&
        apkBuild <= installedBuild;
  }

  /// Identifies one published package; a re-uploaded APK (new build entry or
  /// different file size) gets a different key and is offered again.
  String _packageKey(AppUpdateInfo update) => [
    _installedInfo?.buildNumber ?? '',
    update.latestVersion,
    update.latestBuildNumber,
    update.versionId ?? '',
    update.buildId ?? '',
    update.fileSizeBytes ?? '',
    update.apkUrl,
  ].join('|');

  Future<void> _rememberNotNewer(AppUpdateInfo update) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_notNewerPrefsKey, _packageKey(update));
    } catch (_) {}
  }

  Future<bool> _isKnownNotNewer(AppUpdateInfo update) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_notNewerPrefsKey) == _packageKey(update);
    } catch (_) {
      return false;
    }
  }

  String? _validateVerification(ApkVerificationResult verification) {
    if (!verification.isValid) {
      return verification.errorMessage ?? 'Downloaded APK failed verification.';
    }
    final installedBuild = parseBuildInt(_installedInfo?.buildNumber);
    final apkBuild = verification.versionCode;
    if (installedBuild != null &&
        apkBuild != null &&
        apkBuild <= installedBuild) {
      return apkBuild < installedBuild
          ? 'Downloaded APK build ($apkBuild) is older than installed build ($installedBuild) [INSTALL_FAILED_VERSION_DOWNGRADE].'
          : 'Downloaded APK build ($apkBuild) must be higher than installed build ($installedBuild) to install an update.';
    }
    if (verification.installedSha256 != null &&
        verification.apkSha256 != null &&
        verification.installedSha256!.isNotEmpty &&
        verification.apkSha256!.isNotEmpty &&
        verification.installedSha256 != verification.apkSha256) {
      return 'Package conflicts with installed app: signing certificate mismatch [INSTALL_FAILED_UPDATE_INCOMPATIBLE]. Re-sign the release using the existing ${Brand.appName} keystore.';
    }
    return null;
  }

  void _handleInstallCallback(ApkInstallResult result) {
    if (_disposed) return;
    switch (result.outcome) {
      case ApkInstallOutcome.started:
        _status = AppUpdateStatus.installing;
        _errorMessage = null;
        _infoMessage = 'Update installed successfully.';
        _safeNotify();
        break;
      case ApkInstallOutcome.cancelled:
        _status = _downloadedApkPath != null
            ? AppUpdateStatus.downloaded
            : (_availableUpdate != null
                  ? AppUpdateStatus.updateAvailable
                  : AppUpdateStatus.initial);
        _failureStage = AppUpdateFailureStage.none;
        _errorMessage = null;
        _infoMessage =
            result.errorMessage ??
            'Installation was cancelled. Tap "Install Update" to try again.';
        _safeNotify();
        break;
      case ApkInstallOutcome.permissionRequired:
        _installPermissionGranted = false;
        _status = AppUpdateStatus.downloaded;
        _infoMessage = result.errorMessage;
        _safeNotify();
        break;
      case ApkInstallOutcome.invalidApk:
        _downloadedApkPath = null;
        _failureStage = AppUpdateFailureStage.verification;
        _errorMessage =
            result.errorMessage ?? 'Downloaded APK is corrupted or invalid.';
        _status = AppUpdateStatus.error;
        _safeNotify();
        break;
      case ApkInstallOutcome.error:
        _failureStage = AppUpdateFailureStage.install;
        _errorMessage =
            result.errorMessage ?? 'Android package installation failed.';
        _status = AppUpdateStatus.error;
        _safeNotify();
        break;
    }
  }

  Future<void> requestInstallPermission() async {
    _awaitingPermissionReturn = true;
    final opened = await _service.openUnknownAppSourcesSettings();
    if (_disposed) return;
    if (!opened) {
      _awaitingPermissionReturn = false;
      _failureStage = AppUpdateFailureStage.install;
      _errorMessage =
          'Could not open Android install-permission settings. Enable "Install unknown apps" for ${Brand.appName} in System Settings.';
      _status = AppUpdateStatus.error;
      _safeNotify();
    }
  }

  Future<void> retry() async {
    switch (_failureStage) {
      case AppUpdateFailureStage.download:
      case AppUpdateFailureStage.verification:
        if (_availableUpdate != null) {
          await downloadUpdate();
        } else {
          await checkForUpdates();
        }
        break;
      case AppUpdateFailureStage.install:
        if (_downloadedApkPath != null) {
          await installDownloadedUpdate();
        } else {
          await checkForUpdates();
        }
        break;
      case AppUpdateFailureStage.none:
      case AppUpdateFailureStage.check:
        await checkForUpdates();
        break;
    }
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _installResultSub?.cancel();
    _cancelToken?.cancel('Disposed');
    super.dispose();
  }
}
