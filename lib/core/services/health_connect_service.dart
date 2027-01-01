import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// Health Connect SDK availability states returned by the Android bridge.
enum HealthConnectAvailability {
  available,
  installRequired,
  updateRequired,
  unavailable,
}

/// High-level Steps connection state displayed in Today's Goals -> Steps.
enum StepsConnectionStatus {
  checking,
  connectRequired,
  connected,
  installRequired,
  updateRequired,
  unavailable,
}

/// Outcome of reading today's Google Fit step count from Health Connect.
enum TodayStepsReadStatus {
  idle,
  loading,
  ok,
  noEntries,
  permissionRevoked,
  installRequired,
  updateRequired,
  unavailable,
  failed,
}

/// Structured result for [HealthConnectBridge.readTodayGoogleFitSteps].
class TodayGoogleFitStepsResult {
  final TodayStepsReadStatus status;
  final int? steps;
  final String? errorMessage;

  const TodayGoogleFitStepsResult({
    required this.status,
    this.steps,
    this.errorMessage,
  });
}

/// Detailed result from requesting Steps permission on Android.
class StepsPermissionRequestResult {
  final bool granted;
  final bool dialogSuppressed;
  final String? errorMessage;

  const StepsPermissionRequestResult({
    required this.granted,
    this.dialogSuppressed = false,
    this.errorMessage,
  });
}

/// Callback interface allowing tests to drive Steps connection and reads without hardware.
abstract class HealthConnectBridge {
  bool get isAndroidSupported;
  Future<HealthConnectAvailability> checkAvailability();
  Future<bool> hasStepsPermission();
  Future<bool> requestStepsPermission();
  Future<StepsPermissionRequestResult> requestStepsPermissionDetailed();
  Future<StepsConnectionStatus> resolveStepsConnectionStatus();
  Future<TodayGoogleFitStepsResult> readTodayGoogleFitSteps();
  Future<bool> openHealthConnectStore();
  Future<bool> openHealthConnectSettings();
}

/// Bridges Flutter to Android Health Connect via [MethodChannel].
class HealthConnectService implements HealthConnectBridge {
  static const String channelName = 'com.acczite.nutraite/health_connect';
  static const MethodChannel defaultChannel = MethodChannel(channelName);
  static final Uri healthConnectMarketUri = Uri.parse(
    'market://details'
    '?id=com.google.android.apps.healthdata'
    '&url=healthconnect%3A%2F%2Fonboarding',
  );
  static final Uri healthConnectStoreUri = Uri.parse(
    'https://play.google.com/store/apps/details'
    '?id=com.google.android.apps.healthdata'
    '&url=healthconnect%3A%2F%2Fonboarding',
  );

  static final HealthConnectService instance = HealthConnectService();

  final MethodChannel _channel;
  final bool Function()? _isAndroidOverride;
  final Future<bool> Function(Uri uri)? _launchUri;

  HealthConnectService({
    MethodChannel? channel,
    bool Function()? isAndroidOverride,
    Future<bool> Function(Uri uri)? launchUri,
  })  : _channel = channel ?? defaultChannel,
        _isAndroidOverride = isAndroidOverride,
        _launchUri = launchUri;

  @override
  bool get isAndroidSupported =>
      _isAndroidOverride?.call() ??
      (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);

  @override
  Future<HealthConnectAvailability> checkAvailability() async {
    if (!isAndroidSupported) {
      return HealthConnectAvailability.unavailable;
    }
    try {
      final raw = await _channel.invokeMethod<dynamic>('checkAvailability');
      return parseAvailability(raw);
    } on MissingPluginException {
      return HealthConnectAvailability.unavailable;
    } on PlatformException {
      return HealthConnectAvailability.unavailable;
    }
  }

  @override
  Future<bool> hasStepsPermission() async {
    if (!isAndroidSupported) {
      return false;
    }
    try {
      final granted = await _channel.invokeMethod<bool>('hasStepsPermission');
      return granted == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<bool> requestStepsPermission() async {
    if (!isAndroidSupported) {
      return false;
    }
    try {
      final granted =
          await _channel.invokeMethod<bool>('requestStepsPermission');
      return granted == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<StepsPermissionRequestResult> requestStepsPermissionDetailed() async {
    if (!isAndroidSupported) {
      return const StepsPermissionRequestResult(granted: false);
    }
    try {
      final raw = await _channel
          .invokeMethod<dynamic>('requestStepsPermissionDetailed');
      if (raw is Map) {
        return StepsPermissionRequestResult(
          granted: raw['granted'] == true,
          dialogSuppressed: raw['dialogSuppressed'] == true,
          errorMessage: raw['error']?.toString(),
        );
      }
      if (raw is bool) {
        return StepsPermissionRequestResult(granted: raw);
      }
      return const StepsPermissionRequestResult(granted: false);
    } on MissingPluginException {
      // Fallback for older platform mocks implementing only requestStepsPermission.
      final granted = await requestStepsPermission();
      return StepsPermissionRequestResult(granted: granted);
    } on PlatformException catch (e) {
      return StepsPermissionRequestResult(
        granted: false,
        dialogSuppressed: true,
        errorMessage: e.message,
      );
    }
  }

  @override
  Future<StepsConnectionStatus> resolveStepsConnectionStatus() async {
    if (!isAndroidSupported) {
      return StepsConnectionStatus.unavailable;
    }
    final availability = await checkAvailability();
    switch (availability) {
      case HealthConnectAvailability.available:
        final granted = await hasStepsPermission();
        return granted
            ? StepsConnectionStatus.connected
            : StepsConnectionStatus.connectRequired;
      case HealthConnectAvailability.installRequired:
        return StepsConnectionStatus.installRequired;
      case HealthConnectAvailability.updateRequired:
        return StepsConnectionStatus.updateRequired;
      case HealthConnectAvailability.unavailable:
        return StepsConnectionStatus.unavailable;
    }
  }

  @override
  Future<TodayGoogleFitStepsResult> readTodayGoogleFitSteps() async {
    if (!isAndroidSupported) {
      return const TodayGoogleFitStepsResult(
        status: TodayStepsReadStatus.unavailable,
      );
    }
    try {
      final raw =
          await _channel.invokeMethod<dynamic>('readTodayGoogleFitSteps');
      return parseTodayStepsResult(raw);
    } on MissingPluginException catch (e) {
      return TodayGoogleFitStepsResult(
        status: TodayStepsReadStatus.failed,
        errorMessage: e.message,
      );
    } on PlatformException catch (e) {
      return TodayGoogleFitStepsResult(
        status: TodayStepsReadStatus.failed,
        errorMessage: e.message,
      );
    }
  }

  @override
  Future<bool> openHealthConnectStore() async {
    if (_launchUri != null) {
      return _launchUri(healthConnectStoreUri);
    }
    try {
      if (await launchUrl(
        healthConnectMarketUri,
        mode: LaunchMode.externalApplication,
      )) {
        return true;
      }
    } catch (_) {
      // Fall through to Play Store HTTPS URL.
    }
    try {
      return await launchUrl(
        healthConnectStoreUri,
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> openHealthConnectSettings() async {
    if (!isAndroidSupported) {
      return false;
    }
    try {
      final opened =
          await _channel.invokeMethod<bool>('openHealthConnectSettings');
      return opened == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @visibleForTesting
  static HealthConnectAvailability parseAvailability(dynamic raw) {
    final String status = raw is Map
        ? (raw['status'] ?? '').toString().trim().toLowerCase()
        : (raw ?? '').toString().trim().toLowerCase();

    switch (status) {
      case 'available':
        return HealthConnectAvailability.available;
      case 'install_required':
        return HealthConnectAvailability.installRequired;
      case 'update_required':
        return HealthConnectAvailability.updateRequired;
      case 'unavailable':
      default:
        return HealthConnectAvailability.unavailable;
    }
  }

  @visibleForTesting
  static TodayGoogleFitStepsResult parseTodayStepsResult(dynamic raw) {
    if (raw is! Map) {
      return const TodayGoogleFitStepsResult(
        status: TodayStepsReadStatus.failed,
        errorMessage: 'Unexpected Health Connect response.',
      );
    }
    final status = (raw['status'] ?? '').toString().trim().toLowerCase();
    final rawSteps = raw['steps'];
    final int? parsedSteps =
        rawSteps is num ? rawSteps.toInt() : int.tryParse('$rawSteps');
    final String? error = raw['error']?.toString();

    switch (status) {
      case 'ok':
        if (parsedSteps == null || parsedSteps < 0) {
          return const TodayGoogleFitStepsResult(
            status: TodayStepsReadStatus.failed,
            errorMessage: 'Invalid step count.',
          );
        }
        return TodayGoogleFitStepsResult(
          status: TodayStepsReadStatus.ok,
          steps: parsedSteps,
        );
      case 'no_entries':
        return const TodayGoogleFitStepsResult(
          status: TodayStepsReadStatus.noEntries,
        );
      case 'permission_denied':
        return TodayGoogleFitStepsResult(
          status: TodayStepsReadStatus.permissionRevoked,
          errorMessage: error,
        );
      case 'install_required':
        return const TodayGoogleFitStepsResult(
          status: TodayStepsReadStatus.installRequired,
        );
      case 'update_required':
        return const TodayGoogleFitStepsResult(
          status: TodayStepsReadStatus.updateRequired,
        );
      case 'unavailable':
        return const TodayGoogleFitStepsResult(
          status: TodayStepsReadStatus.unavailable,
        );
      case 'error':
      default:
        return TodayGoogleFitStepsResult(
          status: TodayStepsReadStatus.failed,
          errorMessage: error ?? 'Failed to read Google Fit steps.',
        );
    }
  }
}
