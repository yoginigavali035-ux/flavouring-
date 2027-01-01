// Domain models, response parsers, and version comparison utilities for App Updates.

/// Represents all 8 UI states required on `AppUpdatesPage`.
enum AppUpdateStatus {
  initial,
  checking,
  updateAvailable,
  upToDate,
  downloading,
  downloaded,
  installing,
  error,
}

/// Captures which operation failed so the Retry action can resume appropriately.
enum AppUpdateFailureStage { none, check, download, verification, install }

/// Snapshot of a published release returned by the update API.
class AppUpdateInfo {
  const AppUpdateInfo({
    required this.latestVersion,
    required this.latestBuildNumber,
    required this.apkUrl,
    required this.releaseNotes,
    required this.fileSizeBytes,
    required this.isMandatory,
    this.versionId,
    this.buildId,
    this.releaseDate,
    this.applicationId,
  });

  final String latestVersion;
  final String latestBuildNumber;
  final String apkUrl;
  final String releaseNotes;
  final int? fileSizeBytes;
  final bool isMandatory;
  final String? versionId;
  final String? buildId;
  final DateTime? releaseDate;
  final String? applicationId;

  int? get parsedBuildNumber => parseBuildInt(latestBuildNumber);

  /// Extracts individual bullet points from multi-line or structured release notes.
  List<String> get releaseNotesLines {
    final normalized = releaseNotes.trim();
    if (normalized.isEmpty) return const <String>[];
    return normalized
        .split(RegExp(r'\r?\n'))
        .map((line) => line.replaceFirst(RegExp(r'^[•\-\*]\s*'), '').trim())
        .where((line) => line.isNotEmpty)
        .toList(growable: false);
  }

  /// Human-friendly file size string (e.g. `24 MB` or `76.8 MB`).
  String? get formattedFileSize {
    final bytes = fileSizeBytes;
    if (bytes == null || bytes <= 0) return null;
    if (bytes >= 1024 * 1024) {
      final mb = bytes / (1024 * 1024);
      final rounded = (mb * 10).round() / 10;
      return rounded == rounded.roundToDouble()
          ? '${rounded.toInt()} MB'
          : '${rounded.toStringAsFixed(1)} MB';
    }
    if (bytes >= 1024) {
      final kb = (bytes / 1024).round();
      return '$kb KB';
    }
    return '$bytes B';
  }

  AppUpdateInfo copyWith({
    String? latestVersion,
    String? latestBuildNumber,
    String? apkUrl,
    String? releaseNotes,
    int? fileSizeBytes,
    bool? isMandatory,
    String? versionId,
    String? buildId,
    DateTime? releaseDate,
    String? applicationId,
  }) {
    return AppUpdateInfo(
      latestVersion: latestVersion ?? this.latestVersion,
      latestBuildNumber: latestBuildNumber ?? this.latestBuildNumber,
      apkUrl: apkUrl ?? this.apkUrl,
      releaseNotes: releaseNotes ?? this.releaseNotes,
      fileSizeBytes: fileSizeBytes ?? this.fileSizeBytes,
      isMandatory: isMandatory ?? this.isMandatory,
      versionId: versionId ?? this.versionId,
      buildId: buildId ?? this.buildId,
      releaseDate: releaseDate ?? this.releaseDate,
      applicationId: applicationId ?? this.applicationId,
    );
  }

  /// Parses either:
  /// - Acczite `/api/public/apk-platform/check-update` response
  /// - Acczite `/api/public/apk-platform/apps` single entry `{ app, latestVersion }`
  /// - Generic contract (`latestVersion`, `latestBuildNumber`, `apkUrl`, `releaseNotes`, `fileSize`, `isMandatory`)
  /// - Legacy manifest (`versionName`, `versionCode`, `apkUrl`, `notes`, `applicationId`)
  static AppUpdateCheckResult parseApiResponse({
    required Map<String, dynamic> json,
    required String installedVersion,
    required String installedBuildNumber,
    required String expectedPackageName,
    required String baseUrl,
    Uri? manifestSourceUri,
  }) {
    // Handle explicit applicationId mismatch when manifest specifies one.
    final appIdField = json['applicationId']?.toString().trim();
    if (appIdField != null &&
        appIdField.isNotEmpty &&
        expectedPackageName.isNotEmpty &&
        appIdField != expectedPackageName) {
      throw const FormatException('Release belongs to a different application');
    }

    // Extract latestVersion object if nested (Acczite backend format).
    final dynamic rawLatest = json['latestVersion'];
    final Map<String, dynamic>? latestMap = rawLatest is Map
        ? Map<String, dynamic>.from(rawLatest)
        : null;

    // Detect Acczite "no update / no published version" payload without version data.
    final bool? apiHasUpdate = json['hasUpdate'] is bool
        ? json['hasUpdate'] as bool
        : null;

    // Extract version string from nested or flat payload.
    final String latestVersionStr = _cleanVersion(
      (latestMap?['versionNumber'] ??
              latestMap?['versionName'] ??
              (rawLatest is String ? rawLatest : null) ??
              json['versionName'] ??
              json['versionNumber'] ??
              '')
          .toString(),
    );

    if (latestVersionStr.isEmpty) {
      if (apiHasUpdate == false) {
        return const AppUpdateCheckResult(
          hasUpdate: false,
          latestRelease: null,
        );
      }
      throw const FormatException('Missing latest version information');
    }

    final String buildNumberStr =
        (json['latestBuildNumber'] ??
                latestMap?['buildNumber'] ??
                json['buildNumber'] ??
                json['versionCode'] ??
                '')
            .toString()
            .trim();

    // Extract release notes (supports String or List<String>).
    final dynamic rawNotes =
        json['releaseNotes'] ??
        latestMap?['releaseNotes'] ??
        json['notes'] ??
        latestMap?['notes'];
    final String notesText;
    if (rawNotes is List) {
      notesText = rawNotes
          .where((e) => e != null && e.toString().trim().isNotEmpty)
          .map((e) => e.toString().trim())
          .join('\n');
    } else {
      notesText = (rawNotes ?? '').toString().trim();
    }

    // Pick best build from builds[] if this came from /apps or /apps/:id.
    Map<String, dynamic>? bestBuild;
    final dynamic rawBuilds = latestMap?['builds'] ?? json['builds'];
    if (rawBuilds is List && rawBuilds.isNotEmpty) {
      final builds = rawBuilds
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      bestBuild = builds.firstWhere(
        (b) => (b['architecture'] ?? '').toString() == 'Universal',
        orElse: () => builds.firstWhere(
          (b) => (b['architecture'] ?? '').toString() == '64-bit',
          orElse: () => builds.firstWhere(
            (b) => (b['architecture'] ?? '').toString() == '32-bit',
            orElse: () => builds.first,
          ),
        ),
      );
    }

    final String versionId = (json['versionId'] ?? latestMap?['_id'] ?? '')
        .toString()
        .trim();
    final String buildId = (json['buildId'] ?? bestBuild?['_id'] ?? '')
        .toString()
        .trim();

    // Resolve download URL strictly from API response without hardcoding.
    String rawApkUrl = (json['apkUrl'] ?? latestMap?['apkUrl'] ?? '')
        .toString()
        .trim();
    if (rawApkUrl.isEmpty && versionId.isNotEmpty && buildId.isNotEmpty) {
      final cleanBase = baseUrl.endsWith('/')
          ? baseUrl.substring(0, baseUrl.length - 1)
          : baseUrl;
      rawApkUrl =
          '$cleanBase/api/public/apk-platform/download/$versionId/$buildId';
    } else if (rawApkUrl.isNotEmpty) {
      rawApkUrl = _resolveDownloadUrl(
        rawApkUrl,
        baseUrl: baseUrl,
        manifestSourceUri: manifestSourceUri,
      );
    }

    final int? fileSizeBytes = _parseIntNullable(
      json['fileSize'] ??
          json['apkSize'] ??
          latestMap?['fileSize'] ??
          bestBuild?['apkSize'],
    );

    final bool isMandatory =
        json['isMandatory'] == true || latestMap?['isMandatoryUpdate'] == true;

    DateTime? releaseDate;
    final rawDate = json['releaseDate'] ?? latestMap?['releaseDate'];
    if (rawDate is String && rawDate.trim().isNotEmpty) {
      releaseDate = DateTime.tryParse(rawDate.trim());
    }

    final release = AppUpdateInfo(
      latestVersion: latestVersionStr,
      latestBuildNumber: buildNumberStr,
      apkUrl: rawApkUrl,
      releaseNotes: notesText,
      fileSizeBytes: fileSizeBytes,
      isMandatory: isMandatory,
      versionId: versionId.isEmpty ? null : versionId,
      buildId: buildId.isEmpty ? null : buildId,
      releaseDate: releaseDate,
      applicationId: appIdField,
    );

    final bool isNewer = isRemoteVersionNewer(
      installedVersion: installedVersion,
      installedBuildNumber: installedBuildNumber,
      remoteVersion: release.latestVersion,
      remoteBuildNumber: release.latestBuildNumber,
      serverHasUpdateHint: apiHasUpdate,
    );

    if (isNewer && release.apkUrl.isEmpty) {
      throw const FormatException(
        'Update does not contain an APK download URL',
      );
    }

    return AppUpdateCheckResult(hasUpdate: isNewer, latestRelease: release);
  }
}

class AppUpdateCheckResult {
  const AppUpdateCheckResult({
    required this.hasUpdate,
    required this.latestRelease,
  });

  final bool hasUpdate;
  final AppUpdateInfo? latestRelease;
}

class ApkVerificationResult {
  const ApkVerificationResult({
    required this.isValid,
    this.packageName,
    this.versionName,
    this.versionCode,
    this.installedVersionCode,
    this.fileSize,
    this.apkSha256,
    this.installedSha256,
    this.errorCode,
    this.errorMessage,
  });

  final bool isValid;
  final String? packageName;
  final String? versionName;
  final int? versionCode;
  final int? installedVersionCode;
  final int? fileSize;
  final String? apkSha256;
  final String? installedSha256;
  final String? errorCode;
  final String? errorMessage;
}

enum ApkInstallOutcome {
  started,
  permissionRequired,
  invalidApk,
  cancelled,
  error,
}

class ApkInstallResult {
  const ApkInstallResult({
    required this.outcome,
    this.errorCode,
    this.legacyStatusCode,
    this.errorMessage,
  });

  final ApkInstallOutcome outcome;
  final String? errorCode;
  final int? legacyStatusCode;
  final String? errorMessage;
}

/// Compares semantic version strings such as `1.1.0` vs `1.0.0` (ignoring leading `v`).
int compareVersionStrings(String a, String b) {
  final partsA = _parseVersionParts(a);
  final partsB = _parseVersionParts(b);
  final maxLen = partsA.length > partsB.length ? partsA.length : partsB.length;
  for (var i = 0; i < maxLen; i++) {
    final va = i < partsA.length ? partsA[i] : 0;
    final vb = i < partsB.length ? partsB[i] : 0;
    if (va != vb) return va.compareTo(vb);
  }
  return 0;
}

/// Returns true when the remote version/build is strictly newer than what is installed.
bool isRemoteVersionNewer({
  required String installedVersion,
  required String installedBuildNumber,
  required String remoteVersion,
  required String remoteBuildNumber,
  bool? serverHasUpdateHint,
}) {
  final semverCmp = compareVersionStrings(remoteVersion, installedVersion);
  if (semverCmp > 0) return true;
  if (semverCmp < 0) return false;

  // Same semantic version -> compare build numbers if both are available.
  final remoteBuild = parseBuildInt(remoteBuildNumber);
  final installedBuild = parseBuildInt(installedBuildNumber);
  if (remoteBuild != null && installedBuild != null) {
    return remoteBuild > installedBuild;
  }

  return serverHasUpdateHint ?? false;
}

int? parseBuildInt(String? value) {
  if (value == null) return null;
  final trimmed = value.trim();
  if (trimmed.isEmpty) return null;
  return int.tryParse(trimmed);
}

String _cleanVersion(String raw) {
  var cleaned = raw.trim();
  if (cleaned.toLowerCase().startsWith('v')) {
    cleaned = cleaned.substring(1).trim();
  }
  final plusIdx = cleaned.indexOf('+');
  if (plusIdx != -1) {
    cleaned = cleaned.substring(0, plusIdx).trim();
  }
  return cleaned;
}

List<int> _parseVersionParts(String version) {
  final cleaned = _cleanVersion(version).replaceAll(RegExp(r'[^0-9.]'), '');
  if (cleaned.isEmpty) return const <int>[0];
  return cleaned
      .split('.')
      .where((p) => p.isNotEmpty)
      .map((p) => int.tryParse(p) ?? 0)
      .toList(growable: false);
}

int? _parseIntNullable(dynamic value) {
  if (value is int) return value;
  if (value is double) return value.round();
  if (value is String) return int.tryParse(value.trim());
  return null;
}

String _resolveDownloadUrl(
  String rawUrl, {
  required String baseUrl,
  Uri? manifestSourceUri,
}) {
  final parsed = Uri.tryParse(rawUrl);
  if (parsed != null && parsed.hasScheme) {
    if (parsed.scheme != 'https' && parsed.scheme != 'http') {
      throw const FormatException('Invalid APK download URL scheme');
    }
    return parsed.toString();
  }
  final base = manifestSourceUri ?? Uri.tryParse(baseUrl);
  if (base == null) {
    throw const FormatException('Could not resolve relative APK download URL');
  }
  return base.resolve(rawUrl).toString();
}
