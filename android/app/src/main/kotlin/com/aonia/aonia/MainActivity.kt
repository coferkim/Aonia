package com.aonia.aonia

import android.Manifest
import android.app.DownloadManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.ActivityInfo
import android.content.pm.PackageManager
import android.graphics.PixelFormat
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.provider.DocumentsContract
import io.flutter.plugin.common.MethodChannel
import com.ryanheise.audioservice.AudioServiceActivity
import com.ryanheise.audioservice.AudioServicePlugin
import io.flutter.embedding.engine.FlutterEngine
import java.io.File

class MainActivity : AudioServiceActivity() {
    private val photos = PhotoPicker(this)
    private val updates by lazy { AndroidUpdate(this) }
    private val recognitionDelegate = lazy { Recognition(this) }
    private val recognition by recognitionDelegate
    private val securityVerifyDelegate = lazy { SecurityVerify(this) }
    private val securityVerify by securityVerifyDelegate
    private val activityChannels = mutableListOf<MethodChannel>()
    private val pickDownloadDirCode = 18947
    private var pendingDirResult: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        // The media service and each Activity use the same engine and live player.
        AudioServicePlugin.getFlutterEngine(this)
        super.onCreate(savedInstanceState)
        // Keep standard 32-bit sRGB composition so older and aftermarket
        // replacement displays avoid wide-gamut / HDR overdrive smearing.
        window.setFormat(PixelFormat.RGBA_8888)
        if (Build.VERSION.SDK_INT >= 26) {
            window.colorMode = ActivityInfo.COLOR_MODE_DEFAULT
        }
    }

    override fun getCachedEngineId(): String = AudioServicePlugin.getFlutterEngineId()
    override fun shouldDestroyEngineWithHost() = false
    override fun shouldRestoreAndSaveState() = false

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == recognition.permissionCode) recognition.granted()
    }

    override fun onPostResume() {
        super.onPostResume()
        if (packageName.endsWith(".designpreview")) return
        if (android.os.Build.VERSION.SDK_INT < 33) return
        val permission = android.Manifest.permission.POST_NOTIFICATIONS
        val preferences = getSharedPreferences("startup-permissions", Context.MODE_PRIVATE)
        if (checkSelfPermission(permission) == android.content.pm.PackageManager.PERMISSION_GRANTED || preferences.getBoolean("notifications", false)) return
        preferences.edit().putBoolean("notifications", true).apply()
        requestPermissions(arrayOf(permission), 18944)
    }

    @Deprecated("Android activity result bridge")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (photos.onResult(requestCode, resultCode, data)) return
        if (requestCode == pickDownloadDirCode) {
            val reply = pendingDirResult
            pendingDirResult = null
            val treeUri = if (resultCode == RESULT_OK) data?.data else null
            if (treeUri != null) {
                val flags = Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
                runCatching { contentResolver.takePersistableUriPermission(treeUri, flags) }
                reply?.success(treeUri.toString())
            } else {
                reply?.success(null)
            }
            return
        }
        recognition.onResult(requestCode, resultCode, data)
        updates.onResult(requestCode, resultCode, data)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        fun channel(name: String) = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "aonia/$name")
            .also { activityChannels.add(it) }
        channel("photos").setMethodCallHandler { call, result ->
            if (call.method == "pick") photos.pick(result) else result.notImplemented()
        }
        val recognitionChannel = channel("recognition")
        recognitionChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "capture" -> {
                    val token = call.arguments as? Int
                    if (token == null) result.error("invalid", "无效的识别请求", null)
                    else recognition.capture(result) { fingerprint ->
                        recognitionChannel.invokeMethod("candidate", mapOf("token" to token, "fingerprint" to fingerprint))
                    }
                }
                "captureMic" -> {
                    val token = call.arguments as? Int
                    if (token == null) result.error("invalid", "无效的识别请求", null)
                    else recognition.captureMic(result) { fingerprint ->
                        recognitionChannel.invokeMethod("candidate", mapOf("token" to token, "fingerprint" to fingerprint))
                    }
                }
                "cancel" -> { recognition.cancel(); result.success(null) }
                else -> result.notImplemented()
            }
        }
        channel("update").setMethodCallHandler { call, result ->
            if (call.method == "install") updates.install(call.argument<String>("version").orEmpty(), result)
            else result.notImplemented()
        }
        channel("security-verify").setMethodCallHandler { call, result ->
            when (call.method) {
                "open" -> {
                    val url = call.argument<String>("url").orEmpty()
                    val title = call.argument<String>("title").orEmpty()
                    val rawCookies = call.argument<Map<*, *>>("cookies").orEmpty()
                    val cookies = buildMap {
                        for ((k, v) in rawCookies) {
                            if (k is String && v is String && k.isNotBlank()) put(k, v)
                        }
                    }
                    securityVerify.open(url, title, cookies, result)
                }
                "close" -> {
                    securityVerify.dismiss(completed = false)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        channel("display").setMethodCallHandler { call, result ->
            when (call.method) {
                "info" -> {
                    val activeDisplay = if (android.os.Build.VERSION.SDK_INT >= 30) display else @Suppress("DEPRECATION") windowManager.defaultDisplay
                    if (activeDisplay == null) {
                        result.success(mapOf("maxHz" to 60, "modes" to listOf(60)))
                    } else if (android.os.Build.VERSION.SDK_INT >= 23) {
                        val current = activeDisplay.mode
                        val rates = activeDisplay.supportedModes
                            .filter { it.physicalWidth == current.physicalWidth && it.physicalHeight == current.physicalHeight }
                            .map { kotlin.math.round(it.refreshRate).toInt() }
                            .filter { it >= 60 }
                            .distinct()
                            .sorted()
                        val maxHz = rates.maxOrNull() ?: kotlin.math.round(activeDisplay.refreshRate).toInt().coerceAtLeast(60)
                        result.success(mapOf("maxHz" to maxHz, "modes" to rates))
                    } else {
                        val hz = kotlin.math.round(activeDisplay.refreshRate).toInt().coerceAtLeast(60)
                        result.success(mapOf("maxHz" to hz, "modes" to listOf(hz)))
                    }
                }
                "setRefreshRate" -> {
                    val requested = (call.arguments as? Number)?.toFloat() ?: 60f
                    val activeDisplay = if (android.os.Build.VERSION.SDK_INT >= 30) display else @Suppress("DEPRECATION") windowManager.defaultDisplay
                    val attrs = window.attributes
                    if (activeDisplay != null && android.os.Build.VERSION.SDK_INT >= 23) {
                        val current = activeDisplay.mode
                        val sameSize = activeDisplay.supportedModes.filter {
                            it.physicalWidth == current.physicalWidth && it.physicalHeight == current.physicalHeight
                        }
                        val preferred = sameSize
                            .filter { it.refreshRate <= requested + 0.5f }
                            .maxByOrNull { it.refreshRate }
                            ?: sameSize.minByOrNull { kotlin.math.abs(it.refreshRate - requested) }
                        if (preferred != null) attrs.preferredDisplayModeId = preferred.modeId
                    }
                    attrs.preferredRefreshRate = requested
                    window.attributes = attrs
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        channel("download").setMethodCallHandler { call, result ->
            val manager = getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
            when (call.method) {
                "save" -> {
                    val uri = Uri.parse(call.argument<String>("url") ?: "")
                    val name = call.argument<String>("name") ?: ""
                    val host = uri.host.orEmpty().lowercase()
                    val scheme = uri.scheme.orEmpty().lowercase()
                    if ((scheme != "https" && scheme != "http") || !listOf("music.126.net", "music.163.com", "music.127.net").any { host == it || host.endsWith(".$it") } || name.isBlank() || name.contains('/') || name.contains('\\')) {
                        result.error("invalid", "Invalid download", null); return@setMethodCallHandler
                    }
                    try {
                        val request = DownloadManager.Request(uri).setTitle(name)
                            .setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED)
                        if (android.os.Build.VERSION.SDK_INT >= 29) request.setDestinationInExternalPublicDir(Environment.DIRECTORY_DOWNLOADS, name)
                        else request.setDestinationInExternalFilesDir(this, Environment.DIRECTORY_DOWNLOADS, name)
                        val id = manager.enqueue(request)
                        result.success(id)
                    } catch (error: Exception) {
                        result.error("download", "System download unavailable", null)
                    }
                }
                "query" -> {
                    val id = (call.argument<Number>("id"))?.toLong()
                    if (id == null) { result.success(null); return@setMethodCallHandler }
                    try {
                        val cursor = manager.query(DownloadManager.Query().setFilterById(id))
                        cursor.use { c ->
                            if (c == null || !c.moveToFirst()) {
                                result.success(null)
                                return@setMethodCallHandler
                            }
                            val statusInt = c.getInt(c.getColumnIndexOrThrow(DownloadManager.COLUMN_STATUS))
                            val downloaded = c.getLong(c.getColumnIndexOrThrow(DownloadManager.COLUMN_BYTES_DOWNLOADED_SO_FAR)).coerceAtLeast(0L)
                            val total = c.getLong(c.getColumnIndexOrThrow(DownloadManager.COLUMN_TOTAL_SIZE_BYTES))
                            val status = when (statusInt) {
                                DownloadManager.STATUS_SUCCESSFUL -> "success"
                                DownloadManager.STATUS_FAILED -> "failed"
                                DownloadManager.STATUS_PAUSED -> "paused"
                                DownloadManager.STATUS_PENDING -> "pending"
                                else -> "running"
                            }
                            result.success(mapOf("status" to status, "downloaded" to downloaded, "total" to total))
                        }
                    } catch (_: Exception) {
                        result.success(null)
                    }
                }
                "cancel" -> {
                    val id = (call.argument<Number>("id"))?.toLong()
                    if (id != null) runCatching { manager.remove(id) }
                    result.success(null)
                }
                "pickDirectory" -> {
                    if (pendingDirResult != null) {
                        result.error("busy", "目录选择已在进行中", null)
                        return@setMethodCallHandler
                    }
                    try {
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
                            addFlags(
                                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION or
                                    Intent.FLAG_GRANT_PREFIX_URI_PERMISSION
                            )
                        }
                        pendingDirResult = result
                        @Suppress("DEPRECATION")
                        startActivityForResult(intent, pickDownloadDirCode)
                    } catch (_: Exception) {
                        pendingDirResult = null
                        result.error("picker", "系统不支持文件夹选择器", null)
                    }
                }
                "saveToTree" -> {
                    val treeStr = call.argument<String>("treeUri").orEmpty()
                    val name = call.argument<String>("name").orEmpty()
                    val mime = call.argument<String>("mime").orEmpty().ifBlank { "application/octet-stream" }
                    val sourcePath = call.argument<String>("sourcePath").orEmpty()
                    if (treeStr.isBlank() || name.isBlank() || name.contains('/') || name.contains('\\') || sourcePath.isBlank()) {
                        result.error("invalid", "无效的保存参数", null)
                        return@setMethodCallHandler
                    }
                    Thread {
                        try {
                            val sourceFile = File(sourcePath)
                            if (!sourceFile.exists() || !sourceFile.isFile) {
                                runOnUiThread { result.error("missing", "下载缓存文件不存在", null) }
                                return@Thread
                            }
                            val treeUri = Uri.parse(treeStr)
                            val docId = DocumentsContract.getTreeDocumentId(treeUri)
                            val parentUri = DocumentsContract.buildDocumentUriUsingTree(treeUri, docId)
                            val created = DocumentsContract.createDocument(contentResolver, parentUri, mime, name)
                                ?: throw IllegalStateException("无法在所选目录创建文件，请重新选择下载目录")
                            val out = contentResolver.openOutputStream(created)
                                ?: throw IllegalStateException("无法写入所选目录")
                            out.use { output ->
                                sourceFile.inputStream().use { input ->
                                    input.copyTo(output, 65536)
                                }
                                output.flush()
                            }
                            runCatching { sourceFile.delete() }
                            runOnUiThread { result.success(created.toString()) }
                        } catch (error: Exception) {
                            runOnUiThread {
                                result.error("save", error.message ?: "无法写入所选下载目录，请重新授权", null)
                            }
                        }
                    }.start()
                }
                else -> result.notImplemented()
            }
        }
        channel("notifications").setMethodCallHandler { call, result ->
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val roomId = call.argument<String>("roomId").orEmpty()
            val notifyId = 7100 + (roomId.hashCode() and 0x0fff)
            when (call.method) {
                "notifyTogetherInvite" -> {
                    val title = call.argument<String>("title")?.takeIf { it.isNotBlank() } ?: "收到一起听邀请"
                    val body = call.argument<String>("body")?.takeIf { it.isNotBlank() } ?: "好友邀请你一起听歌"
                    if (Build.VERSION.SDK_INT >= 33 &&
                        checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
                    ) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    try {
                        val channelId = "aonia_together_invites"
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            val ch = NotificationChannel(
                                channelId,
                                "一起听邀请",
                                NotificationManager.IMPORTANCE_HIGH
                            ).apply {
                                description = "好友邀请一起听歌时弹出提醒"
                                enableVibration(true)
                            }
                            manager.createNotificationChannel(ch)
                        }
                        val openIntent = Intent(this, MainActivity::class.java).apply {
                            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
                        }
                        val pendingFlags = PendingIntent.FLAG_UPDATE_CURRENT or
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0
                        val pendingIntent = PendingIntent.getActivity(this, notifyId, openIntent, pendingFlags)
                        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            Notification.Builder(this, channelId)
                        } else {
                            @Suppress("DEPRECATION")
                            Notification.Builder(this)
                                .setPriority(Notification.PRIORITY_HIGH)
                                .setDefaults(Notification.DEFAULT_ALL)
                        }
                        val notification = builder
                            .setSmallIcon(R.drawable.ic_stat_music)
                            .setContentTitle(title)
                            .setContentText(body)
                            .setCategory(Notification.CATEGORY_SOCIAL)
                            .setAutoCancel(true)
                            .setContentIntent(pendingIntent)
                            .build()
                        manager.notify(notifyId, notification)
                        result.success(true)
                    } catch (_: Exception) {
                        result.success(false)
                    }
                }
                "cancelTogetherInvite" -> {
                    runCatching { manager.cancel(notifyId) }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        if (recognitionDelegate.isInitialized()) recognition.cancel()
        if (securityVerifyDelegate.isInitialized()) securityVerify.dismiss(completed = false)
        photos.cancel()
        pendingDirResult?.success(null)
        pendingDirResult = null
        activityChannels.forEach { it.setMethodCallHandler(null) }
        activityChannels.clear()
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
