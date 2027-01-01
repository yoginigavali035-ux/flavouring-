import 'package:nutraite/core/brand/brand.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/constants/api_constants.dart';
import 'app_update_models.dart';

/// Google Play forbids apps that update themselves outside Play, so the in-app
/// APK updater is hidden in normal builds. Only a sideloaded build made with
/// `--dart-define=APK_UPDATES=true` shows it; that build also needs the
/// REQUEST_INSTALL_PACKAGES permission put back in AndroidManifest.xml.
const bool kApkUpdatesEnabled = bool.fromEnvironment('APK_UPDATES');

typedef UpdatePackageInfoLoader = Future<PackageInfo> Function();
typedef UpdateHttpClientBuilder = http.Client Function();

/// Clean user-facing exception for app update check, download, or install failures.
class AppUpdateException implements Exception {
  const AppUpdateException(
    this.message, {
    this.stage = AppUpdateFailureStage.check,
  });

  final String message;
  final AppUpdateFailureStage stage;

  @override
  String toString() => message;
}

/// Abstract gateway for checking releases, downloading APKs, verifying integrity,
/// and invoking Android's package installer. Allows seamless dependency injection in tests.
abstract class AppUpdateGateway {
  Future<PackageInfo> loadPackageInfo();

  Future<AppUpdateCheckResult> checkForUpdates(PackageInfo installed);

  Future<String> downloadApk(
    AppUpdateInfo release, {
    required void Function(int receivedBytes, int totalBytes) onProgress,
    CancelToken? cancelToken,
  });

  Future<ApkVerificationResult> verifyApk(
    String filePath, {
    required String expectedPackageName,
    int? expectedSizeBytes,
  });

  Future<bool> canRequestPackageInstalls();

  Future<bool> openUnknownAppSourcesSettings();

  Future<ApkInstallResult> installApk(String filePath);

  Stream<ApkInstallResult> get installResults;
}

class DefaultAppUpdateService implements AppUpdateGateway {
  DefaultAppUpdateService({
    Dio? dio,
    UpdatePackageInfoLoader? packageInfoLoader,
    UpdateHttpClientBuilder? httpClientBuilder,
    String? releaseUrl,
    String appLookupName = Brand.id,
    Duration requestTimeout = const Duration(seconds: 20),
    Future<Directory> Function()? cacheDirectoryProvider,
  }) : _dio =
           dio ??
           Dio(
             BaseOptions(
               baseUrl: ApiConstants.baseUrl,
               connectTimeout: requestTimeout,
               receiveTimeout: requestTimeout,
               headers: const {
                 'Accept': 'application/json',
                 'Cache-Control': 'no-cache',
               },
             ),
           ),
       _packageInfoLoader = packageInfoLoader ?? PackageInfo.fromPlatform,
       _httpClientBuilder = httpClientBuilder,
       _releaseUrl = (releaseUrl ?? '').trim(),
       _appLookupName = appLookupName.trim(),
       _requestTimeout = requestTimeout,
       _cacheDirectoryProvider =
           cacheDirectoryProvider ?? getTemporaryDirectory;

  static const MethodChannel _channel = MethodChannel(
    'com.acczite.nutraite/app_updates',
  );
  static final StreamController<ApkInstallResult> _installResultsController =
      StreamController<ApkInstallResult>.broadcast();
  static bool _channelHandlerRegistered = false;

  static void _ensureChannelHandlerRegistered() {
    if (_channelHandlerRegistered) return;
    _channelHandlerRegistered = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method != 'onInstallResult') return;
      final args = call.arguments is Map
          ? Map<String, dynamic>.from(call.arguments as Map)
          : const <String, dynamic>{};
      final status = (args['status'] ?? 'error').toString();
      final errorCode = args['errorCode']?.toString();
      final legacyStatus = args['legacyStatus'] is int
          ? args['legacyStatus'] as int
          : int.tryParse((args['legacyStatus'] ?? '').toString());
      final message = args['message']?.toString();

      switch (status) {
        case 'success':
          _installResultsController.add(
            const ApkInstallResult(outcome: ApkInstallOutcome.started),
          );
          break;
        case 'aborted':
          _installResultsController.add(
            ApkInstallResult(
              outcome: ApkInstallOutcome.cancelled,
              errorCode: errorCode,
              legacyStatusCode: legacyStatus,
              errorMessage: message ?? 'Installation was cancelled.',
            ),
          );
          break;
        default:
          _installResultsController.add(
            ApkInstallResult(
              outcome: ApkInstallOutcome.error,
              errorCode: errorCode,
              legacyStatusCode: legacyStatus,
              errorMessage: message ?? 'Android package installation failed.',
            ),
          );
          break;
      }
    });
  }

  @override
  Stream<ApkInstallResult> get installResults {
    _ensureChannelHandlerRegistered();
    return _installResultsController.stream;
  }

  final Dio _dio;
  final UpdatePackageInfoLoader _packageInfoLoader;
  final UpdateHttpClientBuilder? _httpClientBuilder;
  final String _releaseUrl;
  final String _appLookupName;
  final Duration _requestTimeout;
  final Future<Directory> Function() _cacheDirectoryProvider;

  bool get _isAndroidPlatform =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<PackageInfo> loadPackageInfo() => _packageInfoLoader();

  @override
  Future<AppUpdateCheckResult> checkForUpdates(PackageInfo installed) async {
    if (_releaseUrl.isNotEmpty) {
      return _checkCustomReleaseManifest(installed);
    }
    return _checkAccziteApkPlatform(installed);
  }

  Future<AppUpdateCheckResult> _checkCustomReleaseManifest(
    PackageInfo installed,
  ) async {
    final source = Uri.tryParse(_releaseUrl);
    if (source == null || source.scheme != 'https' || source.host.isEmpty) {
      throw const AppUpdateException(
        'Configured update source URL is invalid.',
        stage: AppUpdateFailureStage.check,
      );
    }

    final client = (_httpClientBuilder ?? http.Client.new)();
    try {
      var uri = source;
      const redirects = {301, 302, 303, 307, 308};
      for (var hop = 0; hop <= 5; hop++) {
        final req = http.Request('GET', uri)
          ..followRedirects = false
          ..headers.addAll(const {
            'Accept': 'application/json',
            'Cache-Control': 'no-cache',
          });
        final resp = await client.send(req).timeout(_requestTimeout);
        if (redirects.contains(resp.statusCode)) {
          final loc = resp.headers['location'];
          if (loc == null || loc.isEmpty) {
            throw const FormatException('Missing redirect target');
          }
          uri = uri.resolve(loc);
          await resp.stream.listen((_) {}).cancel();
          continue;
        }
        if (resp.statusCode != 200) {
          throw AppUpdateException(
            'Unable to reach the update server (HTTP ${resp.statusCode}).',
            stage: AppUpdateFailureStage.check,
          );
        }
        const maxMetadataBytes = 512 * 1024;
        final bytes = <int>[];
        await for (final chunk in resp.stream.timeout(_requestTimeout)) {
          if (bytes.length + chunk.length > maxMetadataBytes) {
            throw const FormatException(
              'Update metadata response was too large',
            );
          }
          bytes.addAll(chunk);
        }
        final decoded = jsonDecode(utf8.decode(bytes));
        if (decoded is! Map) {
          throw const FormatException('Invalid release payload');
        }
        return AppUpdateInfo.parseApiResponse(
          json: Map<String, dynamic>.from(decoded),
          installedVersion: installed.version,
          installedBuildNumber: installed.buildNumber,
          expectedPackageName: installed.packageName,
          baseUrl: ApiConstants.baseUrl,
          manifestSourceUri: uri,
        );
      }
      throw const FormatException('Too many release redirects');
    } on TimeoutException {
      throw const AppUpdateException(
        'Update check timed out. Please check your internet connection and retry.',
        stage: AppUpdateFailureStage.check,
      );
    } on FormatException catch (e) {
      throw AppUpdateException(
        e.message.isNotEmpty
            ? 'Received invalid update details: ${e.message}'
            : 'Received invalid update details from server.',
        stage: AppUpdateFailureStage.check,
      );
    } on AppUpdateException {
      rethrow;
    } catch (_) {
      throw const AppUpdateException(
        'Could not check for updates. Please verify your internet connection and try again.',
        stage: AppUpdateFailureStage.check,
      );
    } finally {
      client.close();
    }
  }

  Future<AppUpdateCheckResult> _checkAccziteApkPlatform(
    PackageInfo installed,
  ) async {
    try {
      final candidateNames = <String>[
        if (_appLookupName.isNotEmpty) _appLookupName,
        if (installed.appName.trim().isNotEmpty &&
            installed.appName.trim().toLowerCase() !=
                _appLookupName.toLowerCase())
          installed.appName.trim(),
      ];

      Map<String, dynamic>? checkPayload;
      for (final name in candidateNames) {
        try {
          final resp = await _dio.get<dynamic>(
            ApiConstants.publicApkCheckUpdate,
            queryParameters: <String, dynamic>{
              'appName': name,
              'currentVersion': installed.version,
            },
          );
          if (resp.data is Map) {
            final map = Map<String, dynamic>.from(resp.data as Map);
            if (map['success'] == true) {
              checkPayload = map;
              break;
            }
          }
        } on DioException catch (e) {
          // 404 simply means the appName alias wasn't found under that exact string;
          // fall through cleanly to the next candidate or /apps search.
          if (e.response?.statusCode != 404) {
            rethrow;
          }
        }
      }

      // Enrich buildNumber / release metadata from /apps search whenever missing
      // or when check-update returned 404 / omitted buildNumber.
      Map<String, dynamic>? catalogPayload;
      final bool needsCatalog =
          checkPayload == null ||
          checkPayload['latestVersion'] == null ||
          ((checkPayload['latestVersion'] is Map) &&
              ((checkPayload['latestVersion']['buildNumber'] ?? '')
                  .toString()
                  .trim()
                  .isEmpty));
      if (needsCatalog) {
        catalogPayload = await _fetchCatalogLatest(installed);
      }

      if (checkPayload != null && checkPayload['latestVersion'] != null) {
        final merged = Map<String, dynamic>.from(checkPayload);
        if (catalogPayload != null && catalogPayload['latestVersion'] is Map) {
          final catLatest = Map<String, dynamic>.from(
            catalogPayload['latestVersion'] as Map,
          );
          final latestMap = Map<String, dynamic>.from(
            merged['latestVersion'] as Map,
          );
          final catBuild = (catLatest['buildNumber'] ?? '').toString().trim();
          if ((latestMap['buildNumber'] ?? '').toString().trim().isEmpty &&
              catBuild.isNotEmpty) {
            latestMap['buildNumber'] = catBuild;
          }
          if ((latestMap['releaseNotes'] ?? '').toString().trim().isEmpty &&
              (catLatest['releaseNotes'] ?? '').toString().trim().isNotEmpty) {
            latestMap['releaseNotes'] = catLatest['releaseNotes'];
          }
          merged['latestVersion'] = latestMap;
        }
        return AppUpdateInfo.parseApiResponse(
          json: merged,
          installedVersion: installed.version,
          installedBuildNumber: installed.buildNumber,
          expectedPackageName: installed.packageName,
          baseUrl: ApiConstants.baseUrl,
        );
      }

      if (catalogPayload != null && catalogPayload['latestVersion'] is Map) {
        return AppUpdateInfo.parseApiResponse(
          json: catalogPayload,
          installedVersion: installed.version,
          installedBuildNumber: installed.buildNumber,
          expectedPackageName: installed.packageName,
          baseUrl: ApiConstants.baseUrl,
        );
      }

      // Check returned success with hasUpdate: false and no catalog entry override.
      if (checkPayload != null) {
        return AppUpdateInfo.parseApiResponse(
          json: checkPayload,
          installedVersion: installed.version,
          installedBuildNumber: installed.buildNumber,
          expectedPackageName: installed.packageName,
          baseUrl: ApiConstants.baseUrl,
        );
      }

      throw const AppUpdateException(
        'No published Android release record was found for ${Brand.appName}.',
        stage: AppUpdateFailureStage.check,
      );
    } on DioException catch (e) {
      throw AppUpdateException(
        _friendlyDioError(e, defaultMessage: 'Failed to check for updates.'),
        stage: AppUpdateFailureStage.check,
      );
    } on FormatException catch (e) {
      throw AppUpdateException(
        e.message.isNotEmpty
            ? e.message
            : 'Update metadata from the server could not be parsed.',
        stage: AppUpdateFailureStage.check,
      );
    } on AppUpdateException {
      rethrow;
    } catch (_) {
      throw const AppUpdateException(
        'Unable to check for updates right now. Please try again.',
        stage: AppUpdateFailureStage.check,
      );
    }
  }

  Future<Map<String, dynamic>?> _fetchCatalogLatest(
    PackageInfo installed,
  ) async {
    try {
      final resp = await _dio.get<dynamic>(
        ApiConstants.publicApkApps,
        queryParameters: <String, dynamic>{
          'search': _appLookupName.isNotEmpty ? _appLookupName : 'nutri',
        },
      );
      final data = resp.data;
      if (data is! Map || data['apps'] is! List) return null;
      final apps = (data['apps'] as List).whereType<Map>().toList();
      if (apps.isEmpty) return null;

      final preferredNames = <String>{
        _appLookupName.toLowerCase(),
        installed.appName.trim().toLowerCase(),
      };
      Map? chosen = apps.firstWhere((entry) {
        final app = entry['app'];
        final name = app is Map
            ? (app['name'] ?? '').toString().trim().toLowerCase()
            : '';
        return preferredNames.contains(name);
      }, orElse: () => apps.first);
      return Map<String, dynamic>.from(chosen);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<String> downloadApk(
    AppUpdateInfo release, {
    required void Function(int receivedBytes, int totalBytes) onProgress,
    CancelToken? cancelToken,
  }) async {
    final url = release.apkUrl.trim();
    final parsed = Uri.tryParse(url);
    if (parsed == null ||
        !(parsed.scheme == 'https' || parsed.scheme == 'http') ||
        parsed.host.isEmpty) {
      throw const AppUpdateException(
        'No valid APK download link was provided by the server.',
        stage: AppUpdateFailureStage.download,
      );
    }

    final rootDir = await _cacheDirectoryProvider();
    final updatesDir = Directory('${rootDir.path}/apk_updates');
    if (!await updatesDir.exists()) {
      await updatesDir.create(recursive: true);
    }

    // Remove previous update APKs so device cache stays clean.
    await _cleanupDirectory(updatesDir);

    final safeVersion = release.latestVersion.replaceAll(
      RegExp(r'[^0-9A-Za-z._-]'),
      '_',
    );
    final finalPath =
        '${updatesDir.path}/${Brand.id}_${safeVersion.isEmpty ? 'update' : safeVersion}.apk';
    final partPath = '$finalPath.part';
    final partFile = File(partPath);
    if (await partFile.exists()) {
      await partFile.delete();
    }

    try {
      await _dio.download(
        url,
        partPath,
        cancelToken: cancelToken,
        deleteOnError: true,
        options: Options(
          receiveTimeout: const Duration(minutes: 10),
          headers: const {
            'Accept':
                'application/vnd.android.package-archive, application/octet-stream, */*',
          },
        ),
        onReceiveProgress: (received, total) {
          final resolvedTotal = total > 0
              ? total
              : (release.fileSizeBytes ?? -1);
          onProgress(received, resolvedTotal);
        },
      );

      if (!await partFile.exists()) {
        throw const AppUpdateException(
          'Downloaded APK file could not be saved on your device.',
          stage: AppUpdateFailureStage.download,
        );
      }

      final actualSize = await partFile.length();
      if (actualSize <= 0) {
        await partFile.delete();
        throw const AppUpdateException(
          'Downloaded APK file is empty.',
          stage: AppUpdateFailureStage.download,
        );
      }

      if (release.fileSizeBytes != null &&
          release.fileSizeBytes! > 0 &&
          actualSize != release.fileSizeBytes) {
        await partFile.delete();
        throw AppUpdateException(
          'Download was incomplete ($actualSize of ${release.fileSizeBytes} bytes). Please retry.',
          stage: AppUpdateFailureStage.verification,
        );
      }

      // Verify both the ZIP header (PK\x03\x04) and trailing End-of-Central-Directory (PK\x05\x06).
      if (!await _hasCompleteZipApkStructure(partFile)) {
        await partFile.delete();
        throw const AppUpdateException(
          'Downloaded file is incomplete or not a valid Android APK package.',
          stage: AppUpdateFailureStage.verification,
        );
      }

      final finalFile = File(finalPath);
      if (await finalFile.exists()) {
        await finalFile.delete();
      }
      await partFile.rename(finalPath);
      return finalPath;
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        throw const AppUpdateException(
          'Download was cancelled.',
          stage: AppUpdateFailureStage.download,
        );
      }
      throw AppUpdateException(
        _friendlyDioError(
          e,
          defaultMessage:
              'APK download failed. Please check your connection and retry.',
        ),
        stage: AppUpdateFailureStage.download,
      );
    } on AppUpdateException {
      rethrow;
    } catch (e) {
      if (await partFile.exists()) {
        await partFile.delete();
      }
      throw AppUpdateException(
        'Failed to save APK update: $e',
        stage: AppUpdateFailureStage.download,
      );
    }
  }

  @override
  Future<ApkVerificationResult> verifyApk(
    String filePath, {
    required String expectedPackageName,
    int? expectedSizeBytes,
  }) async {
    final file = File(filePath);
    if (!await file.exists()) {
      return const ApkVerificationResult(
        isValid: false,
        errorMessage: 'Downloaded APK file was not found.',
      );
    }

    final length = await file.length();
    if (length <= 0) {
      return const ApkVerificationResult(
        isValid: false,
        errorMessage: 'Downloaded APK file is empty.',
      );
    }
    if (expectedSizeBytes != null &&
        expectedSizeBytes > 0 &&
        length != expectedSizeBytes) {
      return ApkVerificationResult(
        isValid: false,
        fileSize: length,
        errorMessage:
            'Downloaded APK size does not match the expected package size.',
      );
    }
    if (!await _hasCompleteZipApkStructure(file)) {
      return ApkVerificationResult(
        isValid: false,
        fileSize: length,
        errorCode: 'CORRUPTED_APK',
        errorMessage: 'Downloaded file is corrupted or incomplete APK.',
      );
    }

    if (!_isAndroidPlatform) {
      return ApkVerificationResult(
        isValid: true,
        packageName: expectedPackageName,
        fileSize: length,
      );
    }

    try {
      final result = await _channel.invokeMapMethod<String, dynamic>(
        'verifyApk',
        {'path': filePath},
      );
      final valid = result?['valid'] == true;
      return ApkVerificationResult(
        isValid: valid,
        packageName: result?['packageName']?.toString(),
        versionName: result?['versionName']?.toString(),
        versionCode: result?['versionCode'] is int
            ? result!['versionCode'] as int
            : int.tryParse((result?['versionCode'] ?? '').toString()),
        installedVersionCode: result?['installedVersionCode'] is int
            ? result!['installedVersionCode'] as int
            : int.tryParse((result?['installedVersionCode'] ?? '').toString()),
        fileSize: length,
        apkSha256: result?['apkSha256']?.toString(),
        installedSha256: result?['installedSha256']?.toString(),
        errorCode: result?['errorCode']?.toString(),
        errorMessage: valid
            ? null
            : (result?['error']?.toString() ?? 'APK verification failed.'),
      );
    } catch (e) {
      return ApkVerificationResult(
        isValid: false,
        fileSize: length,
        errorMessage: 'Unable to verify APK package: $e',
      );
    }
  }

  @override
  Future<bool> canRequestPackageInstalls() async {
    if (!_isAndroidPlatform) return false;
    try {
      final granted = await _channel.invokeMethod<bool>(
        'canRequestPackageInstalls',
      );
      return granted ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> openUnknownAppSourcesSettings() async {
    if (!_isAndroidPlatform) return false;
    try {
      final opened = await _channel.invokeMethod<bool>(
        'openUnknownAppSourcesSettings',
      );
      return opened ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<ApkInstallResult> installApk(String filePath) async {
    if (!_isAndroidPlatform) {
      return const ApkInstallResult(
        outcome: ApkInstallOutcome.error,
        errorMessage: 'APK installation is supported only on Android devices.',
      );
    }

    _ensureChannelHandlerRegistered();
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>(
        'installApk',
        {'path': filePath},
      );
      final status = (result?['status'] ?? 'error').toString();
      final errorCode = result?['errorCode']?.toString();
      switch (status) {
        case 'started':
          return const ApkInstallResult(outcome: ApkInstallOutcome.started);
        case 'permission_required':
          return const ApkInstallResult(
            outcome: ApkInstallOutcome.permissionRequired,
            errorMessage:
                'Permission to install apps from this source is required before continuing.',
          );
        case 'invalid_apk':
          return ApkInstallResult(
            outcome: ApkInstallOutcome.invalidApk,
            errorCode: errorCode,
            errorMessage:
                result?['error']?.toString() ??
                'Downloaded APK package is invalid.',
          );
        default:
          return ApkInstallResult(
            outcome: ApkInstallOutcome.error,
            errorCode: errorCode,
            errorMessage:
                result?['error']?.toString() ??
                'Could not open Android package installer.',
          );
      }
    } catch (e) {
      return ApkInstallResult(
        outcome: ApkInstallOutcome.error,
        errorMessage: 'Unable to start package installer: $e',
      );
    }
  }

  Future<bool> _hasCompleteZipApkStructure(File file) async {
    try {
      final length = await file.length();
      if (length < 22) return false;
      final raf = await file.open();
      try {
        final header = await raf.read(4);
        if (header.length < 4 ||
            header[0] != 0x50 ||
            header[1] != 0x4B ||
            header[2] != 0x03 ||
            header[3] != 0x04) {
          return false;
        }
        final searchWindow = length < 65557 ? length : 65557;
        await raf.setPosition(length - searchWindow);
        final tail = await raf.read(searchWindow);
        for (var i = tail.length - 22; i >= 0; i--) {
          if (tail[i] == 0x50 &&
              tail[i + 1] == 0x4B &&
              tail[i + 2] == 0x05 &&
              tail[i + 3] == 0x06) {
            return true;
          }
        }
        return false;
      } finally {
        await raf.close();
      }
    } catch (_) {
      return false;
    }
  }

  Future<void> _cleanupDirectory(Directory dir) async {
    try {
      await for (final entity in dir.list()) {
        if (entity is File) {
          await entity.delete();
        }
      }
    } catch (_) {
      // Best-effort cache cleanup.
    }
  }

  String _friendlyDioError(DioException e, {required String defaultMessage}) {
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.sendTimeout) {
      return 'Connection timed out. Please check your internet connection and retry.';
    }
    if (e.type == DioExceptionType.connectionError) {
      return 'No internet connection. Please connect to the internet and try again.';
    }
    final status = e.response?.statusCode;
    final data = e.response?.data;
    if (data is Map &&
        data['message'] is String &&
        (data['message'] as String).trim().isNotEmpty) {
      return (data['message'] as String).trim();
    }
    if (status != null) {
      return '$defaultMessage (HTTP $status)';
    }
    return defaultMessage;
  }
}
