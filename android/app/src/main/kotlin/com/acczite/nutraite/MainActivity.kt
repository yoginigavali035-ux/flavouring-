package com.acczite.nutraite

import android.Manifest
import android.app.PendingIntent
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.content.pm.Signature
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.provider.MediaStore
import android.media.AudioManager
import android.media.MediaScannerConnection
import androidx.activity.result.contract.ActivityResultContracts
import androidx.core.content.ContextCompat
import androidx.core.content.pm.PackageInfoCompat
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.IOException
import java.io.RandomAccessFile
import java.security.MessageDigest
import android.os.SystemClock
import android.provider.Settings
import android.util.Log
import android.view.View
import android.view.ViewTreeObserver
import androidx.activity.result.ActivityResultLauncher
import androidx.health.connect.client.HealthConnectClient
import androidx.health.connect.client.PermissionController
import androidx.health.connect.client.permission.HealthPermission
import androidx.health.connect.client.records.StepsRecord
import androidx.health.connect.client.records.metadata.DataOrigin
import androidx.health.connect.client.request.AggregateRequest
import androidx.health.connect.client.time.TimeRangeFilter
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch

class MainActivity : FlutterFragmentActivity() {

    companion object {
        private const val HEALTH_CONNECT_CHANNEL = "com.acczite.nutraite/health_connect"
        private const val STARTUP_CHANNEL = "com.acczite.nutraite/startup"
        private const val DOWNLOADS_CHANNEL = "com.acczite.nutraite/downloads"
        private const val APP_UPDATES_CHANNEL = "com.acczite.nutraite/app_updates"
        private const val MEDIA_PERMISSIONS_CHANNEL = "com.acczite.nutraite/media_permissions"
        private const val ACTION_APK_INSTALL_STATUS = "com.acczite.nutraite.APK_INSTALL_STATUS"
        private const val EXTRA_LEGACY_STATUS = "android.content.pm.extra.LEGACY_STATUS"
        private const val COLD_SPLASH_DURATION_MS = 3000L
        private const val NATIVE_HOLD_DURATION_MS = 3060L
        private const val HEALTH_CONNECT_PACKAGE = "com.google.android.apps.healthdata"
        private const val GOOGLE_FIT_PACKAGE = "com.google.android.apps.fitness"
        private const val SUPPRESSED_DIALOG_THRESHOLD_MS = 350L

        @Volatile
        private var processLaunchElapsedMs: Long = 0L

        @Volatile
        private var coldSplashCompleted: Boolean = false
    }

    private val mainScope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val readStepsPermission: String = HealthPermission.getReadPermission(StepsRecord::class)
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var pendingPermissionWantsDetails: Boolean = false
    private var pendingPermissionStartedAtMs: Long = 0L

    private val requestPermissionLauncher: ActivityResultLauncher<Set<String>> =
        registerForActivityResult(PermissionController.createRequestPermissionResultContract()) { granted ->
            handlePermissionResult(granted)
        }

    private var pendingDownload: Triple<ByteArray, Pair<String, String>, MethodChannel.Result>? = null
    private var appUpdatesChannel: MethodChannel? = null

    private val storagePermissionLauncher: ActivityResultLauncher<String> =
        registerForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
            val pending = pendingDownload ?: return@registerForActivityResult
            pendingDownload = null
            if (granted) {
                completeDownload(pending.first, pending.second.first, pending.second.second, pending.third)
            } else {
                pending.third.error("PERMISSION_DENIED", "Storage permission is needed to save to Downloads.", null)
            }
        }

    // Camera + microphone for the in-app video call (the WebView can only
    // grant getUserMedia when the app itself holds these runtime permissions).
    private var pendingMediaPermissionResult: MethodChannel.Result? = null

    private val mediaPermissionLauncher: ActivityResultLauncher<Array<String>> =
        registerForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { _ ->
            val pending = pendingMediaPermissionResult ?: return@registerForActivityResult
            pendingMediaPermissionResult = null
            pending.success(callPermissionState())
        }

    private fun hasPermission(permission: String): Boolean =
        ContextCompat.checkSelfPermission(this, permission) == PackageManager.PERMISSION_GRANTED

    // Audio routing saved while the in-app video call is open.
    private var savedAudioMode: Int? = null
    private var savedSpeakerOn = false
    private var savedMicMute = false

    /**
     * Puts the phone in voice-call audio mode while the in-app video call is
     * open: the call's microphone is captured on the voice-communication path
     * (echo cancelled, never left muted) and the other person is heard on the
     * loudspeaker. Restores the previous routing when the call closes.
     */
    @Suppress("DEPRECATION")
    private fun setCallAudioMode(active: Boolean) {
        val am = getSystemService(AUDIO_SERVICE) as? AudioManager ?: return
        try {
            if (active) {
                if (savedAudioMode == null) {
                    savedAudioMode = am.mode
                    savedSpeakerOn = am.isSpeakerphoneOn
                    savedMicMute = am.isMicrophoneMute
                }
                am.mode = AudioManager.MODE_IN_COMMUNICATION
                am.isMicrophoneMute = false
                if (!am.isWiredHeadsetOn && !am.isBluetoothScoOn) {
                    am.isSpeakerphoneOn = true
                }
            } else {
                val mode = savedAudioMode ?: return
                am.isSpeakerphoneOn = savedSpeakerOn
                am.isMicrophoneMute = savedMicMute
                am.mode = mode
                savedAudioMode = null
            }
        } catch (e: Exception) {
            Log.w("VideoCallAudio", "setCallAudioMode($active) failed", e)
        }
    }

    private fun callPermissionState(): Map<String, Boolean> = mapOf(
        "camera" to hasPermission(Manifest.permission.CAMERA),
        "microphone" to hasPermission(Manifest.permission.RECORD_AUDIO)
    )

    private fun requestCallPermissions(result: MethodChannel.Result) {
        val missing = listOf(Manifest.permission.CAMERA, Manifest.permission.RECORD_AUDIO)
            .filterNot { hasPermission(it) }
        if (missing.isEmpty()) {
            result.success(callPermissionState())
            return
        }
        if (pendingMediaPermissionResult != null) {
            result.error("BUSY", "A permission request is already in progress.", null)
            return
        }
        pendingMediaPermissionResult = result
        mediaPermissionLauncher.launch(missing.toTypedArray())
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        val nowElapsed = SystemClock.elapsedRealtime()
        if (processLaunchElapsedMs == 0L) {
            processLaunchElapsedMs = nowElapsed
        }
        val shouldHoldColdSplash = savedInstanceState == null && !coldSplashCompleted

        super.onCreate(savedInstanceState)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            splashScreen.setOnExitAnimationListener { splashScreenView ->
                splashScreenView.remove()
            }
        }

        if (shouldHoldColdSplash) {
            val content: View = findViewById(android.R.id.content)
            val wakeUpRunnable = Runnable {
                content.requestLayout()
            }
            val preDrawListener = object : ViewTreeObserver.OnPreDrawListener {
                override fun onPreDraw(): Boolean {
                    val elapsed = SystemClock.elapsedRealtime() - processLaunchElapsedMs
                    if (coldSplashCompleted || elapsed >= NATIVE_HOLD_DURATION_MS) {
                        coldSplashCompleted = true
                        content.removeCallbacks(wakeUpRunnable)
                        if (content.viewTreeObserver.isAlive) {
                            content.viewTreeObserver.removeOnPreDrawListener(this)
                        }
                        Log.d("Startup", "native_splash_exit_ms=$elapsed")
                        return true
                    }
                    val remaining = (NATIVE_HOLD_DURATION_MS - elapsed).coerceAtLeast(16L)
                    content.removeCallbacks(wakeUpRunnable)
                    content.postDelayed(wakeUpRunnable, remaining)
                    return false
                }
            }
            content.viewTreeObserver.addOnPreDrawListener(preDrawListener)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            MEDIA_PERMISSIONS_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "requestCallPermissions" -> requestCallPermissions(result)
                "callPermissionState" -> result.success(callPermissionState())
                "setCallAudioMode" -> {
                    setCallAudioMode(call.argument<Boolean>("active") == true)
                    result.success(true)
                }
                "openAppSettings" -> {
                    val intent = Intent(
                        Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        Uri.fromParts("package", packageName, null)
                    ).apply {
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    startActivity(intent)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            STARTUP_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getStartupTiming" -> {
                    val now = SystemClock.elapsedRealtime()
                    val start = if (processLaunchElapsedMs == 0L) now else processLaunchElapsedMs
                    val elapsed = (now - start).coerceAtLeast(0L)
                    result.success(
                        mapOf(
                            "elapsedMs" to elapsed,
                            "splashDurationMs" to COLD_SPLASH_DURATION_MS,
                            "coldSplashCompleted" to coldSplashCompleted
                        )
                    )
                }
                "markSplashCompleted" -> {
                    coldSplashCompleted = true
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            HEALTH_CONNECT_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "checkAvailability" -> result.success(checkHealthConnectAvailability())
                "hasStepsPermission" -> {
                    mainScope.launch {
                        result.success(confirmStepsPermission())
                    }
                }
                "requestStepsPermission" -> requestReadStepsPermission(result, wantsDetails = false)
                "requestStepsPermissionDetailed" -> requestReadStepsPermission(result, wantsDetails = true)
                "openHealthConnectSettings" -> result.success(openHealthConnectSettings())
                "readTodayGoogleFitSteps" -> {
                    mainScope.launch {
                        result.success(readTodayGoogleFitSteps())
                    }
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            DOWNLOADS_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "saveToDownloads" -> {
                    val bytes = call.argument<ByteArray>("bytes")
                    val fileName = call.argument<String>("fileName") ?: "download.pdf"
                    val mimeType = call.argument<String>("mimeType") ?: "application/pdf"
                    if (bytes == null) {
                        result.error("NO_DATA", "No file content to save.", null)
                    } else if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q &&
                        ContextCompat.checkSelfPermission(this, Manifest.permission.WRITE_EXTERNAL_STORAGE) !=
                        PackageManager.PERMISSION_GRANTED
                    ) {
                        pendingDownload = Triple(bytes, Pair(fileName, mimeType), result)
                        storagePermissionLauncher.launch(Manifest.permission.WRITE_EXTERNAL_STORAGE)
                    } else {
                        completeDownload(bytes, fileName, mimeType, result)
                    }
                }
                "openDownload" -> {
                    val target = call.argument<String>("uri") ?: ""
                    val mimeType = call.argument<String>("mimeType") ?: "application/pdf"
                    try {
                        // Android 10+ saves return a MediaStore content:// uri.
                        val uri = Uri.parse(target)
                        val intent = Intent(Intent.ACTION_VIEW).apply {
                            setDataAndType(uri, mimeType)
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("OPEN_FAILED", e.message ?: "No app can open this file.", null)
                    }
                }
                else -> result.notImplemented()
            }
        }
        val channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            APP_UPDATES_CHANNEL
        )
        appUpdatesChannel = channel
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "canRequestPackageInstalls" -> {
                    result.success(canInstallUnknownApps())
                }
                "openUnknownAppSourcesSettings" -> {
                    result.success(openUnknownAppsSettings())
                }
                "verifyApk" -> {
                    val path = call.argument<String>("path") ?: ""
                    mainScope.launch(Dispatchers.IO) {
                        val verification = verifyApkArchive(path)
                        mainScope.launch(Dispatchers.Main.immediate) {
                            result.success(verification)
                        }
                    }
                }
                "installApk" -> {
                    val path = call.argument<String>("path") ?: ""
                    mainScope.launch(Dispatchers.IO) {
                        val verification = verifyApkArchive(path)
                        val valid = verification["valid"] as? Boolean ?: false
                        if (!valid) {
                            mainScope.launch(Dispatchers.Main.immediate) {
                                result.success(
                                    mapOf(
                                        "status" to "invalid_apk",
                                        "errorCode" to verification["errorCode"],
                                        "error" to (verification["error"] as? String ?: "Downloaded APK failed verification.")
                                    )
                                )
                            }
                            return@launch
                        }
                        if (!canInstallUnknownApps()) {
                            mainScope.launch(Dispatchers.Main.immediate) {
                                result.success(mapOf("status" to "permission_required"))
                            }
                            return@launch
                        }
                        val installOutcome = launchApkInstaller(path)
                        mainScope.launch(Dispatchers.Main.immediate) {
                            result.success(installOutcome)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (intent.action == ACTION_APK_INSTALL_STATUS) {
            handlePackageInstallerIntent(intent)
        }
    }

    private fun canInstallUnknownApps(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            packageManager.canRequestPackageInstalls()
        } else {
            true
        }
    }

    private fun openUnknownAppsSettings(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return true
        return try {
            val intent = Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:$packageName")
            ).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            if (intent.resolveActivity(packageManager) != null) {
                startActivity(intent)
                true
            } else {
                val appSettings = Intent(
                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.fromParts("package", packageName, null)
                ).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(appSettings)
                true
            }
        } catch (_: Exception) {
            false
        }
    }

    @Suppress("DEPRECATION")
    private fun verifyApkArchive(path: String): Map<String, Any?> {
        if (path.isBlank()) {
            return mapOf(
                "valid" to false,
                "errorCode" to "MISSING_PATH",
                "error" to "APK file path is missing."
            )
        }
        val file = File(path)
        if (!file.exists() || !file.isFile || file.length() <= 0L) {
            return mapOf(
                "valid" to false,
                "errorCode" to "EMPTY_APK",
                "error" to "Downloaded APK file is empty or missing."
            )
        }
        if (!hasCompleteZipStructure(file)) {
            return mapOf(
                "valid" to false,
                "errorCode" to "CORRUPTED_APK",
                "error" to "Downloaded APK archive is incomplete or corrupted."
            )
        }
        return try {
            val pkgInfo = getArchivePackageInfo(file.absolutePath, includeSigning = false)
                ?: return mapOf(
                    "valid" to false,
                    "errorCode" to "INVALID_APK_MANIFEST",
                    "error" to "Downloaded file is corrupted or not a valid Android APK."
                )

            if (pkgInfo.packageName != packageName) {
                return mapOf(
                    "valid" to false,
                    "errorCode" to "PACKAGE_MISMATCH",
                    "packageName" to pkgInfo.packageName,
                    "error" to "APK package (${pkgInfo.packageName}) does not match this application ($packageName)."
                )
            }

            val archiveVersionCode = PackageInfoCompat.getLongVersionCode(pkgInfo)
            val installedBasicInfo = getInstalledPackageInfo(includeSigning = false)
            val installedVersionCode = installedBasicInfo?.let { PackageInfoCompat.getLongVersionCode(it) }

            if (installedVersionCode != null && archiveVersionCode < installedVersionCode) {
                return mapOf(
                    "valid" to false,
                    "errorCode" to "INSTALL_FAILED_VERSION_DOWNGRADE",
                    "packageName" to pkgInfo.packageName,
                    "versionName" to (pkgInfo.versionName ?: ""),
                    "versionCode" to archiveVersionCode,
                    "installedVersionCode" to installedVersionCode,
                    "fileSize" to file.length(),
                    "error" to "Downloaded APK build ($archiveVersionCode) is older than installed build ($installedVersionCode) [INSTALL_FAILED_VERSION_DOWNGRADE]."
                )
            }
            if (installedVersionCode != null && archiveVersionCode == installedVersionCode) {
                return mapOf(
                    "valid" to false,
                    "errorCode" to "VERSION_CODE_NOT_HIGHER",
                    "packageName" to pkgInfo.packageName,
                    "versionName" to (pkgInfo.versionName ?: ""),
                    "versionCode" to archiveVersionCode,
                    "installedVersionCode" to installedVersionCode,
                    "fileSize" to file.length(),
                    "error" to "Downloaded APK build ($archiveVersionCode) must be higher than installed build ($installedVersionCode) to install an update."
                )
            }

            val archiveSignedInfo = getArchivePackageInfo(file.absolutePath, includeSigning = true)
            val installedSignedInfo = getInstalledPackageInfo(includeSigning = true)
            val archiveCerts = archiveSignedInfo?.let { extractSigningSha256Set(it) } ?: emptySet()
            val installedCerts = installedSignedInfo?.let { extractSigningSha256Set(it) } ?: emptySet()

            val archiveSha = archiveCerts.firstOrNull()
            val installedSha = installedCerts.firstOrNull()

            if (installedCerts.isNotEmpty() && archiveCerts.isNotEmpty() &&
                installedCerts.intersect(archiveCerts).isEmpty()
            ) {
                return mapOf(
                    "valid" to false,
                    "errorCode" to "INSTALL_FAILED_UPDATE_INCOMPATIBLE",
                    "packageName" to pkgInfo.packageName,
                    "versionName" to (pkgInfo.versionName ?: ""),
                    "versionCode" to archiveVersionCode,
                    "installedVersionCode" to installedVersionCode,
                    "apkSha256" to archiveSha,
                    "installedSha256" to installedSha,
                    "fileSize" to file.length(),
                    "error" to "Package conflicts with installed app: signing certificate mismatch (installed ${shortFingerprint(installedSha)}, APK ${shortFingerprint(archiveSha)}) [INSTALL_FAILED_UPDATE_INCOMPATIBLE]. Re-sign the release with the existing ${getString(R.string.app_name)} keystore."
                )
            }

            mapOf(
                "valid" to true,
                "packageName" to pkgInfo.packageName,
                "versionName" to (pkgInfo.versionName ?: ""),
                "versionCode" to archiveVersionCode,
                "installedVersionCode" to installedVersionCode,
                "apkSha256" to archiveSha,
                "installedSha256" to installedSha,
                "fileSize" to file.length()
            )
        } catch (e: Exception) {
            mapOf(
                "valid" to false,
                "errorCode" to "VERIFICATION_EXCEPTION",
                "error" to (e.message ?: "Unable to verify downloaded APK.")
            )
        }
    }

    @Suppress("DEPRECATION")
    private fun getArchivePackageInfo(apkPath: String, includeSigning: Boolean): PackageInfo? {
        val flagBits = if (!includeSigning) {
            0
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            PackageManager.GET_SIGNING_CERTIFICATES
        } else {
            PackageManager.GET_SIGNATURES
        }
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            packageManager.getPackageArchiveInfo(
                apkPath,
                PackageManager.PackageInfoFlags.of(flagBits.toLong())
            )
        } else {
            packageManager.getPackageArchiveInfo(apkPath, flagBits)
        }
    }

    @Suppress("DEPRECATION")
    private fun getInstalledPackageInfo(includeSigning: Boolean): PackageInfo? {
        val flagBits = if (!includeSigning) {
            0
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            PackageManager.GET_SIGNING_CERTIFICATES
        } else {
            PackageManager.GET_SIGNATURES
        }
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                packageManager.getPackageInfo(
                    packageName,
                    PackageManager.PackageInfoFlags.of(flagBits.toLong())
                )
            } else {
                packageManager.getPackageInfo(packageName, flagBits)
            }
        } catch (_: Exception) {
            null
        }
    }

    @Suppress("DEPRECATION")
    private fun extractSigningSha256Set(pkgInfo: PackageInfo): Set<String> {
        val signatures: Array<Signature>? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            val info = pkgInfo.signingInfo
            if (info == null) {
                null
            } else if (info.hasMultipleSigners()) {
                info.apkContentsSigners
            } else {
                info.signingCertificateHistory
            }
        } else {
            pkgInfo.signatures
        }
        if (signatures == null || signatures.isEmpty()) return emptySet()
        return signatures.mapNotNull { sig ->
            try {
                val digest = MessageDigest.getInstance("SHA-256").digest(sig.toByteArray())
                digest.joinToString("") { byte -> "%02X".format(byte) }
            } catch (_: Exception) {
                null
            }
        }.toSet()
    }

    private fun shortFingerprint(sha256: String?): String {
        if (sha256.isNullOrBlank()) return "unknown"
        return if (sha256.length <= 12) sha256 else "${sha256.take(8)}...${sha256.takeLast(4)}"
    }

    private fun hasCompleteZipStructure(file: File): Boolean {
        return try {
            val length = file.length()
            if (length < 22L) return false
            RandomAccessFile(file, "r").use { raf ->
                val header = ByteArray(4)
                raf.readFully(header)
                if (header[0] != 0x50.toByte() || header[1] != 0x4B.toByte() ||
                    header[2] != 0x03.toByte() || header[3] != 0x04.toByte()
                ) {
                    return false
                }
                // ZIP End of Central Directory (PK\x05\x06) must exist within trailing 64KB + 22 bytes.
                val searchWindow = minOf(length, 65557L).toInt()
                raf.seek(length - searchWindow)
                val tail = ByteArray(searchWindow)
                raf.readFully(tail)
                for (i in searchWindow - 22 downTo 0) {
                    if (tail[i] == 0x50.toByte() &&
                        tail[i + 1] == 0x4B.toByte() &&
                        tail[i + 2] == 0x05.toByte() &&
                        tail[i + 3] == 0x06.toByte()
                    ) {
                        return true
                    }
                }
                false
            }
        } catch (_: Exception) {
            false
        }
    }

    private fun launchApkInstaller(path: String): Map<String, Any?> {
        val file = File(path)
        var session: PackageInstaller.Session? = null
        return try {
            val packageInstaller = packageManager.packageInstaller
            val params = PackageInstaller.SessionParams(
                PackageInstaller.SessionParams.MODE_FULL_INSTALL
            ).apply {
                setAppPackageName(packageName)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_REQUIRED)
                }
            }
            val sessionId = packageInstaller.createSession(params)
            session = packageInstaller.openSession(sessionId)
            session.openWrite("base.apk", 0L, file.length()).use { out ->
                FileInputStream(file).use { input ->
                    val buffer = ByteArray(64 * 1024)
                    while (true) {
                        val read = input.read(buffer)
                        if (read < 0) break
                        out.write(buffer, 0, read)
                    }
                    session.fsync(out)
                }
            }

            val callbackIntent = Intent(this, MainActivity::class.java).apply {
                action = ACTION_APK_INSTALL_STATUS
            }
            val pendingFlags = PendingIntent.FLAG_UPDATE_CURRENT or
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0
            val statusIntent = PendingIntent.getActivity(
                this,
                sessionId,
                callbackIntent,
                pendingFlags
            )
            session.commit(statusIntent.intentSender)
            session.close()
            session = null
            mapOf("status" to "started", "sessionId" to sessionId)
        } catch (e: Exception) {
            try {
                session?.abandon()
            } catch (_: Exception) {
            }
            mapOf(
                "status" to "error",
                "errorCode" to "INSTALL_SESSION_ERROR",
                "error" to (e.message ?: "Unable to start Android package installer.")
            )
        }
    }

    private fun handlePackageInstallerIntent(intent: Intent) {
        val status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, Int.MIN_VALUE)
        if (status == Int.MIN_VALUE) return

        val legacyStatus = intent.getIntExtra(EXTRA_LEGACY_STATUS, 0)
        val rawMessage = intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE)?.trim().orEmpty()

        when (status) {
            PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                val confirmIntent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    intent.getParcelableExtra(Intent.EXTRA_INTENT, Intent::class.java)
                } else {
                    @Suppress("DEPRECATION")
                    intent.getParcelableExtra(Intent.EXTRA_INTENT)
                }
                if (confirmIntent != null) {
                    try {
                        confirmIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(confirmIntent)
                    } catch (e: Exception) {
                        notifyFlutterInstallResult(
                            mapOf(
                                "status" to "failed",
                                "code" to status,
                                "errorCode" to "CONFIRM_PROMPT_FAILED",
                                "legacyStatus" to legacyStatus,
                                "message" to (e.message ?: "Unable to open Android confirmation prompt.")
                            )
                        )
                    }
                } else {
                    notifyFlutterInstallResult(
                        mapOf(
                            "status" to "failed",
                            "code" to status,
                            "errorCode" to "MISSING_CONFIRM_INTENT",
                            "legacyStatus" to legacyStatus,
                            "message" to "Android installer confirmation intent was missing."
                        )
                    )
                }
            }
            PackageInstaller.STATUS_SUCCESS -> {
                notifyFlutterInstallResult(mapOf("status" to "success", "code" to status))
            }
            PackageInstaller.STATUS_FAILURE_ABORTED -> {
                notifyFlutterInstallResult(
                    mapOf(
                        "status" to "aborted",
                        "code" to status,
                        "errorCode" to "INSTALL_CANCELLED",
                        "legacyStatus" to legacyStatus,
                        "message" to (if (rawMessage.isNotEmpty()) rawMessage else "Installation was cancelled.")
                    )
                )
            }
            else -> {
                val errorCode = mapInstallerErrorCode(status, rawMessage)
                val friendlyMessage = buildInstallerFailureMessage(errorCode, rawMessage, legacyStatus)
                Log.e("AppUpdates", "PackageInstaller failed status=$status legacy=$legacyStatus code=$errorCode msg=$rawMessage")
                notifyFlutterInstallResult(
                    mapOf(
                        "status" to "failed",
                        "code" to status,
                        "errorCode" to errorCode,
                        "legacyStatus" to legacyStatus,
                        "message" to friendlyMessage
                    )
                )
            }
        }
    }

    private fun mapInstallerErrorCode(status: Int, rawMessage: String): String {
        val upper = rawMessage.uppercase()
        if (upper.contains("INSTALL_FAILED_UPDATE_INCOMPATIBLE")) {
            return "INSTALL_FAILED_UPDATE_INCOMPATIBLE"
        }
        if (upper.contains("INSTALL_FAILED_VERSION_DOWNGRADE")) {
            return "INSTALL_FAILED_VERSION_DOWNGRADE"
        }
        return when (status) {
            PackageInstaller.STATUS_FAILURE_CONFLICT -> "INSTALL_FAILED_CONFLICT"
            PackageInstaller.STATUS_FAILURE_INVALID -> "INSTALL_FAILED_INVALID_APK"
            PackageInstaller.STATUS_FAILURE_INCOMPATIBLE -> "INSTALL_FAILED_INCOMPATIBLE"
            PackageInstaller.STATUS_FAILURE_STORAGE -> "INSTALL_FAILED_INSUFFICIENT_STORAGE"
            PackageInstaller.STATUS_FAILURE_BLOCKED -> "INSTALL_FAILED_BLOCKED"
            else -> "INSTALL_FAILED_$status"
        }
    }

    private fun buildInstallerFailureMessage(
        errorCode: String,
        rawMessage: String,
        legacyStatus: Int
    ): String {
        val base = when (errorCode) {
            "INSTALL_FAILED_UPDATE_INCOMPATIBLE", "INSTALL_FAILED_CONFLICT" ->
                "Package conflicts with the installed app (signature or package mismatch)."
            "INSTALL_FAILED_VERSION_DOWNGRADE" ->
                "Update build number must be higher than the currently installed build."
            "INSTALL_FAILED_INVALID_APK" ->
                "The downloaded APK file is invalid or corrupted."
            "INSTALL_FAILED_INCOMPATIBLE" ->
                "This APK is not compatible with your Android device."
            "INSTALL_FAILED_INSUFFICIENT_STORAGE" ->
                "Insufficient device storage to install the update."
            "INSTALL_FAILED_BLOCKED" ->
                "Installation was blocked by Android security or permission policy."
            else -> "Android package installation failed."
        }
        val details = listOfNotNull(
            rawMessage.takeIf { it.isNotEmpty() },
            errorCode,
            if (legacyStatus != 0) "code $legacyStatus" else null
        ).joinToString(" · ")
        return if (details.isEmpty()) base else "$base ($details)"
    }

    private fun notifyFlutterInstallResult(payload: Map<String, Any?>) {
        mainScope.launch(Dispatchers.Main.immediate) {
            try {
                appUpdatesChannel?.invokeMethod("onInstallResult", payload)
            } catch (_: Exception) {
            }
        }
    }

    /** Writes [bytes] to the public Downloads folder and returns its uri and final name. */
    private fun completeDownload(bytes: ByteArray, fileName: String, mimeType: String, result: MethodChannel.Result) {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val values = ContentValues().apply {
                    put(MediaStore.Downloads.DISPLAY_NAME, fileName)
                    put(MediaStore.Downloads.MIME_TYPE, mimeType)
                    put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
                    put(MediaStore.Downloads.IS_PENDING, 1)
                }
                val resolver = contentResolver
                val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                    ?: throw IOException("Could not create the file in Downloads.")
                resolver.openOutputStream(uri)?.use { it.write(bytes) }
                    ?: throw IOException("Could not write the file.")
                values.clear()
                values.put(MediaStore.Downloads.IS_PENDING, 0)
                resolver.update(uri, values, null, null)
                var savedName = fileName
                resolver.query(uri, arrayOf(MediaStore.Downloads.DISPLAY_NAME), null, null, null)?.use { c ->
                    if (c.moveToFirst()) savedName = c.getString(0) ?: fileName
                }
                result.success(mapOf("uri" to uri.toString(), "fileName" to savedName))
            } else {
                @Suppress("DEPRECATION")
                val dir = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS)
                if (!dir.exists()) dir.mkdirs()
                val dot = fileName.lastIndexOf('.')
                val stem = if (dot > 0) fileName.substring(0, dot) else fileName
                val ext = if (dot > 0) fileName.substring(dot) else ""
                var file = File(dir, fileName)
                var n = 1
                while (file.exists()) {
                    file = File(dir, "$stem ($n)$ext")
                    n++
                }
                FileOutputStream(file).use { it.write(bytes) }
                MediaScannerConnection.scanFile(this, arrayOf(file.absolutePath), arrayOf(mimeType), null)
                result.success(mapOf("uri" to file.absolutePath, "fileName" to file.name))
            }
        } catch (e: Exception) {
            result.error("SAVE_FAILED", e.message ?: "Could not save the file.", null)
        }
    }

    override fun onDestroy() {
        setCallAudioMode(false)
        val pending = pendingPermissionResult
        val wantsDetails = pendingPermissionWantsDetails
        pendingPermissionResult = null
        pendingPermissionWantsDetails = false
        if (pending != null) {
            if (wantsDetails) {
                pending.success(mapOf("granted" to false, "dialogSuppressed" to false))
            } else {
                pending.success(false)
            }
        }
        mainScope.cancel()
        super.onDestroy()
    }

    private fun checkHealthConnectAvailability(): Map<String, Any> {
        val sdkStatus = try {
            HealthConnectClient.getSdkStatus(this)
        } catch (_: Exception) {
            HealthConnectClient.SDK_UNAVAILABLE
        }
        val status = when (sdkStatus) {
            HealthConnectClient.SDK_AVAILABLE -> "available"
            HealthConnectClient.SDK_UNAVAILABLE_PROVIDER_UPDATE_REQUIRED -> {
                if (isHealthConnectPackageInstalled()) "update_required" else "install_required"
            }
            else -> "unavailable"
        }
        return mapOf(
            "status" to status,
            "sdkStatus" to sdkStatus
        )
    }

    private fun isHealthConnectPackageInstalled(): Boolean {
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                packageManager.getPackageInfo(
                    HEALTH_CONNECT_PACKAGE,
                    PackageManager.PackageInfoFlags.of(0)
                )
            } else {
                @Suppress("DEPRECATION")
                packageManager.getPackageInfo(HEALTH_CONNECT_PACKAGE, 0)
            }
            true
        } catch (_: PackageManager.NameNotFoundException) {
            false
        } catch (_: Exception) {
            false
        }
    }

    private suspend fun confirmStepsPermission(fallbackGranted: Boolean = false): Boolean {
        val sdkStatus = try {
            HealthConnectClient.getSdkStatus(this)
        } catch (_: Exception) {
            HealthConnectClient.SDK_UNAVAILABLE
        }
        if (sdkStatus != HealthConnectClient.SDK_AVAILABLE) return false

        return try {
            val client = HealthConnectClient.getOrCreate(this)
            val grantedPermissions = client.permissionController.getGrantedPermissions()
            grantedPermissions.contains(readStepsPermission)
        } catch (_: Exception) {
            fallbackGranted
        }
    }

    private fun requestReadStepsPermission(result: MethodChannel.Result, wantsDetails: Boolean) {
        val sdkStatus = try {
            HealthConnectClient.getSdkStatus(this)
        } catch (_: Exception) {
            HealthConnectClient.SDK_UNAVAILABLE
        }
        if (sdkStatus != HealthConnectClient.SDK_AVAILABLE) {
            if (wantsDetails) {
                result.success(mapOf("granted" to false, "dialogSuppressed" to false))
            } else {
                result.success(false)
            }
            return
        }
        if (pendingPermissionResult != null) {
            result.error(
                "IN_PROGRESS",
                "Health Connect permission request is already in progress.",
                null
            )
            return
        }

        mainScope.launch {
            if (confirmStepsPermission()) {
                if (wantsDetails) {
                    result.success(mapOf("granted" to true, "dialogSuppressed" to false))
                } else {
                    result.success(true)
                }
                return@launch
            }
            pendingPermissionResult = result
            pendingPermissionWantsDetails = wantsDetails
            pendingPermissionStartedAtMs = SystemClock.elapsedRealtime()
            try {
                requestPermissionLauncher.launch(setOf(readStepsPermission))
            } catch (e: Exception) {
                pendingPermissionResult = null
                pendingPermissionWantsDetails = false
                if (wantsDetails) {
                    result.success(
                        mapOf(
                            "granted" to false,
                            "dialogSuppressed" to true,
                            "error" to (e.message ?: "Could not open Health Connect permission dialog.")
                        )
                    )
                } else {
                    result.error(
                        "LAUNCH_FAILED",
                        e.message ?: "Could not open Health Connect permission dialog.",
                        null
                    )
                }
            }
        }
    }

    private fun handlePermissionResult(granted: Set<String>) {
        val pending = pendingPermissionResult
        val wantsDetails = pendingPermissionWantsDetails
        val elapsedMs = SystemClock.elapsedRealtime() - pendingPermissionStartedAtMs
        pendingPermissionResult = null
        pendingPermissionWantsDetails = false
        if (pending == null) return

        mainScope.launch {
            val confirmed = confirmStepsPermission(
                fallbackGranted = granted.contains(readStepsPermission)
            )
            if (wantsDetails) {
                val suppressed = !confirmed && elapsedMs < SUPPRESSED_DIALOG_THRESHOLD_MS
                pending.success(
                    mapOf(
                        "granted" to confirmed,
                        "dialogSuppressed" to suppressed
                    )
                )
            } else {
                pending.success(confirmed)
            }
        }
    }

    private fun openHealthConnectSettings(): Boolean {
        val candidates = mutableListOf<Intent>()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            candidates.add(
                Intent("android.health.connect.action.MANAGE_HEALTH_PERMISSIONS").apply {
                    putExtra(Intent.EXTRA_PACKAGE_NAME, packageName)
                }
            )
        }
        candidates.add(
            Intent(HealthConnectClient.ACTION_HEALTH_CONNECT_SETTINGS).apply {
                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                    setPackage(HEALTH_CONNECT_PACKAGE)
                }
            }
        )
        candidates.add(Intent(HealthConnectClient.ACTION_HEALTH_CONNECT_SETTINGS))
        candidates.add(
            Intent(
                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Uri.fromParts("package", packageName, null)
            )
        )

        for (intent in candidates) {
            try {
                if (intent.resolveActivity(packageManager) != null) {
                    startActivity(intent)
                    return true
                }
            } catch (_: Exception) {
                // Try the next fallback settings intent.
            }
        }
        return false
    }

    private suspend fun readTodayGoogleFitSteps(): Map<String, Any> {
        val availability = checkHealthConnectAvailability()
        val availabilityStatus = availability["status"] as? String ?: "unavailable"
        if (availabilityStatus != "available") {
            return mapOf("status" to availabilityStatus)
        }

        val client = try {
            HealthConnectClient.getOrCreate(this)
        } catch (e: Exception) {
            return mapOf(
                "status" to "error",
                "error" to (e.message ?: "Unable to initialize Health Connect client.")
            )
        }

        val hasPermission = try {
            client.permissionController.getGrantedPermissions().contains(readStepsPermission)
        } catch (e: SecurityException) {
            return mapOf(
                "status" to "permission_denied",
                "error" to (e.message ?: "Steps permission is required.")
            )
        } catch (e: Exception) {
            return mapOf(
                "status" to "error",
                "error" to (e.message ?: "Unable to verify Steps permission.")
            )
        }

        if (!hasPermission) {
            return mapOf("status" to "permission_denied")
        }

        return try {
            val zoneId = ZoneId.systemDefault()
            val now = Instant.now()
            val startOfDay = LocalDate.now(zoneId).atStartOfDay(zoneId).toInstant()
            val endTime = if (now.isAfter(startOfDay)) now else startOfDay.plusMillis(1)

            val response = client.aggregate(
                AggregateRequest(
                    metrics = setOf(StepsRecord.COUNT_TOTAL),
                    timeRangeFilter = TimeRangeFilter.between(startOfDay, endTime),
                    dataOriginFilter = setOf(DataOrigin(GOOGLE_FIT_PACKAGE))
                )
            )

            val totalSteps: Long? = response[StepsRecord.COUNT_TOTAL]
            if (totalSteps == null) {
                mapOf(
                    "status" to "no_entries",
                    "steps" to 0L
                )
            } else {
                mapOf(
                    "status" to "ok",
                    "steps" to totalSteps
                )
            }
        } catch (e: SecurityException) {
            mapOf(
                "status" to "permission_denied",
                "error" to (e.message ?: "Steps permission was revoked.")
            )
        } catch (e: Exception) {
            mapOf(
                "status" to "error",
                "error" to (e.message ?: "Failed to read today's Google Fit steps.")
            )
        }
    }
}
