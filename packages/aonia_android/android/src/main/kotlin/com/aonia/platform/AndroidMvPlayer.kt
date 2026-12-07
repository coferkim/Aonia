package com.aonia.platform

import android.app.Activity
import android.app.Dialog
import android.content.Context
import android.content.pm.ActivityInfo
import android.content.res.ColorStateList
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.text.TextUtils
import android.util.TypedValue
import android.view.Gravity
import android.view.SurfaceView
import android.view.View
import android.view.ViewGroup
import android.view.Window
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.PopupMenu
import android.widget.ProgressBar
import android.widget.SeekBar
import android.widget.TextView
import androidx.annotation.OptIn
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.PlaybackException
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.Player
import androidx.media3.common.VideoSize
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DefaultDataSource
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlin.math.max
import kotlin.math.roundToInt

@OptIn(UnstableApi::class)
internal class AndroidMvPlayer(
    private val channel: MethodChannel,
) : MethodChannel.MethodCallHandler {

    private companion object {
        const val TICK_MS = 250L
        const val HIDE_CHROME_MS = 3500L
        val SPEEDS = floatArrayOf(1.0f, 1.25f, 1.5f, 2.0f, 0.75f)
        const val USER_AGENT =
            "Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36"
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private var activity: Activity? = null
    private var dialog: Dialog? = null
    private var exoPlayer: ExoPlayer? = null

    private var currentMvId: String = ""
    private var currentTitle: String = "MV"
    private var currentArtist: String = ""
    private var currentPublishTime: String = ""
    private var currentPlayCount: Long = 0L
    private var currentResolution: Int = 1080
    private var availableResolutions: List<Int> = emptyList()
    private var accentColor: Int = Color.parseColor("#E11D48")
    private var speedIndex: Int = 0
    private var chromeVisible: Boolean = true
    private var scrubbing: Boolean = false
    private var landscapeForced: Boolean = false
    private var savedOrientation: Int = ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED
    private var notifyingDismiss: Boolean = false

    private var aspectContainer: AspectRatioFrame? = null
    private var surfaceView: SurfaceView? = null
    private var topBar: View? = null
    private var bottomBar: View? = null
    private var titleView: TextView? = null
    private var subtitleView: TextView? = null
    private var resolutionPill: TextView? = null
    private var rotatePill: TextView? = null
    private var playButton: TextView? = null
    private var seekBar: SeekBar? = null
    private var timeView: TextView? = null
    private var speedPill: TextView? = null
    private var spinner: ProgressBar? = null
    private var errorCard: LinearLayout? = null
    private var errorText: TextView? = null

    private val progressTicker = object : Runnable {
        override fun run() {
            val player = exoPlayer ?: return
            updateProgressUi(player)
            mainHandler.postDelayed(this, TICK_MS)
        }
    }

    private val hideChromeTask = Runnable {
        val player = exoPlayer
        if (player != null && player.isPlaying && errorCard?.visibility != View.VISIBLE) {
            setChromeVisible(false)
        }
    }

    fun setActivity(current: Activity?) {
        if (current == null) dismiss(notify = false)
        activity = current
    }

    fun release() {
        dismiss(notify = false)
        activity = null
    }

    private fun isAllowedMvUrl(raw: String): Boolean {
        val uri = runCatching { Uri.parse(raw) }.getOrNull() ?: return false
        val scheme = uri.scheme?.lowercase() ?: return false
        if (scheme != "http" && scheme != "https") return false
        if (!uri.userInfo.isNullOrEmpty()) return false
        if (uri.port != -1 && uri.port != 80 && uri.port != 443) return false
        val host = uri.host?.lowercase() ?: return false
        val domains = listOf("126.net", "127.net", "163.com", "163yun.com", "netease.com")
        return domains.any { host == it || host.endsWith(".$it") }
    }

    private fun parseAccent(raw: String?): Int {
        if (raw.isNullOrBlank()) return accentColor
        return runCatching { Color.parseColor(raw) }.getOrDefault(accentColor)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "open" -> {
                val hostActivity = activity
                if (hostActivity == null || hostActivity.isFinishing) {
                    result.error("unavailable", "当前界面暂不支持播放 MV", null)
                    return
                }
                currentMvId = call.argument<String>("mvId") ?: ""
                currentTitle = call.argument<String>("title")?.ifBlank { "MV" } ?: "MV"
                currentArtist = call.argument<String>("artist") ?: ""
                currentPublishTime = ""
                currentPlayCount = 0L
                availableResolutions = emptyList()
                accentColor = parseAccent(call.argument<String>("accent"))
                hostActivity.runOnUiThread {
                    ensureDialog(hostActivity)
                    updateMetadataUi()
                    showLoading(true)
                    showError(null)
                    setChromeVisible(true)
                    result.success(true)
                }
            }
            "load" -> {
                val url = call.argument<String>("url") ?: ""
                if (!isAllowedMvUrl(url)) {
                    result.error("invalid", "MV 视频地址不受支持", null)
                    return
                }
                val hostActivity = activity
                if (hostActivity == null || hostActivity.isFinishing) {
                    result.error("unavailable", "当前界面暂不支持播放 MV", null)
                    return
                }
                currentMvId = call.argument<String>("mvId") ?: currentMvId
                currentTitle = call.argument<String>("title")?.ifBlank { currentTitle } ?: currentTitle
                currentArtist = call.argument<String>("artist") ?: currentArtist
                currentPublishTime = call.argument<String>("publishTime") ?: ""
                currentPlayCount = (call.argument<Number>("playCount"))?.toLong() ?: 0L
                currentResolution = (call.argument<Number>("resolution"))?.toInt() ?: 1080
                val rawList = call.argument<List<*>>("resolutions")
                availableResolutions = rawList
                    ?.mapNotNull { (it as? Number)?.toInt() }
                    ?.filter { it > 0 }
                    ?.distinct()
                    ?.sortedDescending()
                    ?: listOf(currentResolution)
                accentColor = parseAccent(call.argument<String>("accent"))
                hostActivity.runOnUiThread {
                    ensureDialog(hostActivity)
                    updateMetadataUi()
                    playUrl(hostActivity, url, resumePositionMs = 0L)
                    result.success(true)
                }
            }
            "setStream" -> {
                val url = call.argument<String>("url") ?: ""
                if (!isAllowedMvUrl(url)) {
                    result.error("invalid", "MV 视频地址不受支持", null)
                    return
                }
                val hostActivity = activity
                if (hostActivity == null || hostActivity.isFinishing) {
                    result.error("unavailable", "当前界面暂不支持播放 MV", null)
                    return
                }
                currentResolution = (call.argument<Number>("resolution"))?.toInt() ?: currentResolution
                hostActivity.runOnUiThread {
                    val resumeMs = exoPlayer?.currentPosition?.coerceAtLeast(0L) ?: 0L
                    ensureDialog(hostActivity)
                    updateMetadataUi()
                    playUrl(hostActivity, url, resumePositionMs = resumeMs)
                    result.success(true)
                }
            }
            "setError" -> {
                val message = call.argument<String>("message")?.ifBlank { null } ?: "暂时无法加载该 MV"
                val hostActivity = activity
                if (hostActivity == null || hostActivity.isFinishing) {
                    result.success(false)
                    return
                }
                hostActivity.runOnUiThread {
                    if (dialog != null) {
                        showLoading(false)
                        showError(message)
                        setChromeVisible(true)
                    }
                    result.success(true)
                }
            }
            "close" -> {
                activity?.runOnUiThread { dismiss(notify = false) } ?: dismiss(notify = false)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun ensureDialog(host: Activity) {
        if (dialog?.isShowing == true) {
            applyAccentColors()
            return
        }
        dismiss(notify = false)
        savedOrientation = host.requestedOrientation
        landscapeForced = false
        speedIndex = 0
        chromeVisible = true

        val dp = { value: Int ->
            TypedValue.applyDimension(
                TypedValue.COMPLEX_UNIT_DIP,
                value.toFloat(),
                host.resources.displayMetrics,
            ).roundToInt()
        }

        val root = FrameLayout(host).apply {
            setBackgroundColor(Color.parseColor("#0A0B0F"))
            layoutParams = ViewGroup.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT,
            )
            isClickable = true
            setOnClickListener {
                setChromeVisible(!chromeVisible)
            }
        }

        val ratioFrame = AspectRatioFrame(host).apply {
            layoutParams = FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT,
                Gravity.CENTER,
            )
        }
        val surface = SurfaceView(host).apply {
            layoutParams = FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT,
            )
        }
        ratioFrame.addView(surface)
        root.addView(ratioFrame)
        aspectContainer = ratioFrame
        surfaceView = surface

        val loadingIndicator = ProgressBar(host).apply {
            isIndeterminate = true
            layoutParams = FrameLayout.LayoutParams(
                dp(42),
                dp(42),
                Gravity.CENTER,
            )
        }
        root.addView(loadingIndicator)
        spinner = loadingIndicator

        val errCard = LinearLayout(host).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            background = glassCardDrawable(dp(22), alpha = 218)
            setPadding(dp(24), dp(20), dp(24), dp(18))
            visibility = View.GONE
            layoutParams = FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
                Gravity.CENTER,
            ).apply {
                leftMargin = dp(24)
                rightMargin = dp(24)
            }
            isClickable = true
        }
        val errMsg = TextView(host).apply {
            setTextColor(Color.parseColor("#F5F6FA"))
            textSize = 14f
            gravity = Gravity.CENTER
            maxWidth = dp(280)
        }
        val retryBtn = TextView(host).apply {
            text = "重试"
            setTextColor(Color.WHITE)
            textSize = 13f
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
            setPadding(dp(22), dp(9), dp(22), dp(9))
            background = pillDrawable(accentColor, dp(999))
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
            ).apply { topMargin = dp(14) }
            setOnClickListener {
                if (currentMvId.isNotEmpty()) {
                    showError(null)
                    showLoading(true)
                    channel.invokeMethod("retry", mapOf("mvId" to currentMvId))
                }
            }
        }
        errCard.addView(errMsg)
        errCard.addView(retryBtn)
        root.addView(errCard)
        errorCard = errCard
        errorText = errMsg

        val topContainer = LinearLayout(host).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            background = glassCardDrawable(dp(22), alpha = 192)
            setPadding(dp(10), dp(8), dp(10), dp(8))
            layoutParams = FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
                Gravity.TOP,
            ).apply {
                setMargins(dp(14), dp(18), dp(14), 0)
            }
            isClickable = true
        }

        val closeBtn = TextView(host).apply {
            text = "✕"
            setTextColor(Color.WHITE)
            textSize = 15f
            gravity = Gravity.CENTER
            background = pillDrawable(Color.parseColor("#2AFFFFFF"), dp(999))
            layoutParams = LinearLayout.LayoutParams(dp(36), dp(36))
            setOnClickListener { dismiss(notify = true) }
        }
        topContainer.addView(closeBtn)

        val metaCol = LinearLayout(host).apply {
            orientation = LinearLayout.VERTICAL
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f).apply {
                leftMargin = dp(12)
                rightMargin = dp(8)
            }
        }
        val titleTxt = TextView(host).apply {
            setTextColor(Color.WHITE)
            textSize = 15f
            typeface = Typeface.DEFAULT_BOLD
            maxLines = 1
            ellipsize = TextUtils.TruncateAt.END
        }
        val subTxt = TextView(host).apply {
            setTextColor(Color.parseColor("#B8BCC8"))
            textSize = 11.5f
            maxLines = 1
            ellipsize = TextUtils.TruncateAt.END
        }
        metaCol.addView(titleTxt)
        metaCol.addView(subTxt)
        topContainer.addView(metaCol)
        titleView = titleTxt
        subtitleView = subTxt

        val resBtn = TextView(host).apply {
            setTextColor(Color.WHITE)
            textSize = 12f
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
            setPadding(dp(11), dp(6), dp(11), dp(6))
            background = pillDrawable(Color.parseColor("#24FFFFFF"), dp(999))
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
            ).apply { rightMargin = dp(6) }
            setOnClickListener { anchor ->
                showResolutionMenu(host, anchor)
            }
        }
        topContainer.addView(resBtn)
        resolutionPill = resBtn

        val rotBtn = TextView(host).apply {
            text = "横屏"
            setTextColor(Color.WHITE)
            textSize = 12f
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
            setPadding(dp(11), dp(6), dp(11), dp(6))
            background = pillDrawable(Color.parseColor("#24FFFFFF"), dp(999))
            setOnClickListener {
                landscapeForced = !landscapeForced
                host.requestedOrientation = if (landscapeForced) {
                    ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE
                } else {
                    ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED
                }
                text = if (landscapeForced) "竖屏" else "横屏"
                scheduleHideChrome()
            }
        }
        topContainer.addView(rotBtn)
        rotatePill = rotBtn

        root.addView(topContainer)
        topBar = topContainer

        val bottomContainer = LinearLayout(host).apply {
            orientation = LinearLayout.VERTICAL
            background = glassCardDrawable(dp(24), alpha = 204)
            setPadding(dp(14), dp(10), dp(14), dp(10))
            layoutParams = FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
                Gravity.BOTTOM,
            ).apply {
                setMargins(dp(14), 0, dp(14), dp(20))
            }
            isClickable = true
        }

        val seek = SeekBar(host).apply {
            max = 1000
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
            )
            setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
                override fun onProgressChanged(bar: SeekBar, progress: Int, fromUser: Boolean) {
                    if (!fromUser) return
                    val duration = exoPlayer?.duration ?: C.TIME_UNSET
                    if (duration > 0L) {
                        val pos = (duration * progress / 1000L)
                        timeView?.text = "${formatMs(pos)} / ${formatMs(duration)}"
                    }
                }

                override fun onStartTrackingTouch(bar: SeekBar) {
                    scrubbing = true
                    mainHandler.removeCallbacks(hideChromeTask)
                }

                override fun onStopTrackingTouch(bar: SeekBar) {
                    scrubbing = false
                    val player = exoPlayer
                    val duration = player?.duration ?: C.TIME_UNSET
                    if (player != null && duration > 0L) {
                        val target = (duration * bar.progress / 1000L).coerceIn(0L, duration)
                        player.seekTo(target)
                    }
                    scheduleHideChrome()
                }
            })
        }
        bottomContainer.addView(seek)
        seekBar = seek

        val controlsRow = LinearLayout(host).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
            ).apply { topMargin = dp(4) }
        }

        val playBtn = TextView(host).apply {
            text = "❚❚"
            setTextColor(Color.WHITE)
            textSize = 13f
            gravity = Gravity.CENTER
            background = pillDrawable(accentColor, dp(999))
            layoutParams = LinearLayout.LayoutParams(dp(36), dp(36))
            setOnClickListener {
                val player = exoPlayer ?: return@setOnClickListener
                if (player.playbackState == Player.STATE_ENDED) {
                    player.seekTo(0L)
                    player.play()
                } else if (player.isPlaying) {
                    player.pause()
                } else {
                    player.play()
                }
                updatePlayButtonUi(player)
                scheduleHideChrome()
            }
        }
        controlsRow.addView(playBtn)
        playButton = playBtn

        val timeTxt = TextView(host).apply {
            text = "00:00 / 00:00"
            setTextColor(Color.parseColor("#E4E6EE"))
            textSize = 12f
            typeface = Typeface.MONOSPACE
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f).apply {
                leftMargin = dp(12)
            }
        }
        controlsRow.addView(timeTxt)
        timeView = timeTxt

        val spdBtn = TextView(host).apply {
            text = "1.0x"
            setTextColor(Color.WHITE)
            textSize = 12f
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
            setPadding(dp(11), dp(6), dp(11), dp(6))
            background = pillDrawable(Color.parseColor("#24FFFFFF"), dp(999))
            setOnClickListener {
                speedIndex = (speedIndex + 1) % SPEEDS.size
                val rate = SPEEDS[speedIndex]
                exoPlayer?.playbackParameters = PlaybackParameters(rate)
                text = formatSpeed(rate)
                scheduleHideChrome()
            }
        }
        controlsRow.addView(spdBtn)
        speedPill = spdBtn

        bottomContainer.addView(controlsRow)
        root.addView(bottomContainer)
        bottomBar = bottomContainer

        val modal = Dialog(host, android.R.style.Theme_Black_NoTitleBar_Fullscreen).apply {
            requestWindowFeature(Window.FEATURE_NO_TITLE)
            setContentView(root)
            setCancelable(true)
            setCanceledOnTouchOutside(false)
            window?.let { win ->
                win.setLayout(
                    ViewGroup.LayoutParams.MATCH_PARENT,
                    ViewGroup.LayoutParams.MATCH_PARENT,
                )
                win.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                    win.attributes = win.attributes.apply {
                        layoutInDisplayCutoutMode =
                            WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
                    }
                }
                hideSystemBars(win)
            }
            setOnDismissListener {
                cleanupPlayback()
                if (notifyingDismiss) {
                    notifyingDismiss = false
                } else {
                    channel.invokeMethod("closed", null)
                }
            }
        }
        dialog = modal
        applyAccentColors()
        modal.show()
    }

    private fun playUrl(host: Activity, url: String, resumePositionMs: Long) {
        showError(null)
        showLoading(true)
        val player = exoPlayer ?: createPlayer(host).also { created ->
            exoPlayer = created
            surfaceView?.let { created.setVideoSurfaceView(it) }
        }
        player.setMediaItem(MediaItem.fromUri(Uri.parse(url)), resumePositionMs)
        player.playbackParameters = PlaybackParameters(SPEEDS[speedIndex])
        player.prepare()
        player.playWhenReady = true
        mainHandler.removeCallbacks(progressTicker)
        mainHandler.post(progressTicker)
    }

    private fun createPlayer(host: Activity): ExoPlayer {
        val httpFactory = DefaultHttpDataSource.Factory()
            .setUserAgent(USER_AGENT)
            .setAllowCrossProtocolRedirects(true)
            .setConnectTimeoutMs(12_000)
            .setReadTimeoutMs(15_000)
            .setDefaultRequestProperties(
                mapOf(
                    "Referer" to "https://music.163.com/",
                    "Origin" to "https://music.163.com",
                ),
            )
        val dataSourceFactory = DefaultDataSource.Factory(host.applicationContext, httpFactory)
        val mediaSourceFactory = DefaultMediaSourceFactory(dataSourceFactory)
        val audioAttributes = AudioAttributes.Builder()
            .setUsage(C.USAGE_MEDIA)
            .setContentType(C.AUDIO_CONTENT_TYPE_MOVIE)
            .build()
        return ExoPlayer.Builder(host.applicationContext)
            .setMediaSourceFactory(mediaSourceFactory)
            .setAudioAttributes(audioAttributes, true)
            .setHandleAudioBecomingNoisy(true)
            .build()
            .apply {
                addListener(object : Player.Listener {
                    override fun onVideoSizeChanged(videoSize: VideoSize) {
                        if (videoSize.width > 0 && videoSize.height > 0) {
                            val ratio = (videoSize.width * videoSize.pixelWidthHeightRatio) / videoSize.height
                            aspectContainer?.setAspectRatio(ratio)
                        }
                    }

                    override fun onPlaybackStateChanged(playbackState: Int) {
                        when (playbackState) {
                            Player.STATE_BUFFERING -> showLoading(true)
                            Player.STATE_READY -> {
                                showLoading(false)
                                showError(null)
                                updatePlayButtonUi(this@apply)
                                updateProgressUi(this@apply)
                                scheduleHideChrome()
                            }
                            Player.STATE_ENDED -> {
                                showLoading(false)
                                updatePlayButtonUi(this@apply)
                                setChromeVisible(true)
                            }
                            else -> Unit
                        }
                    }

                    override fun onIsPlayingChanged(isPlaying: Boolean) {
                        updatePlayButtonUi(this@apply)
                        if (isPlaying) scheduleHideChrome() else mainHandler.removeCallbacks(hideChromeTask)
                    }

                    override fun onPlayerError(error: PlaybackException) {
                        showLoading(false)
                        val detail = error.errorCodeName.ifBlank { "播放出错" }
                        showError("MV 播放失败（$detail），请重试或切换清晰度")
                        setChromeVisible(true)
                    }
                })
            }
    }

    private fun showResolutionMenu(host: Activity, anchor: View) {
        val options = availableResolutions
        if (options.size <= 1) return
        mainHandler.removeCallbacks(hideChromeTask)
        val popup = PopupMenu(host, anchor)
        options.forEachIndexed { idx, res ->
            val label = if (res == currentResolution) "${res}P  ✓" else "${res}P"
            popup.menu.add(0, idx, idx, label)
        }
        popup.setOnMenuItemClickListener { item ->
            val chosen = options.getOrNull(item.itemId) ?: return@setOnMenuItemClickListener false
            if (chosen != currentResolution && currentMvId.isNotEmpty()) {
                showLoading(true)
                showError(null)
                channel.invokeMethod(
                    "switchResolution",
                    mapOf("mvId" to currentMvId, "resolution" to chosen),
                )
            }
            scheduleHideChrome()
            true
        }
        popup.setOnDismissListener { scheduleHideChrome() }
        popup.show()
    }

    private fun applyAccentColors() {
        val tint = ColorStateList.valueOf(accentColor)
        spinner?.indeterminateTintList = tint
        seekBar?.progressTintList = tint
        seekBar?.thumbTintList = tint
        seekBar?.progressBackgroundTintList = ColorStateList.valueOf(Color.parseColor("#44FFFFFF"))
        playButton?.background = pillDrawable(accentColor, 999)
    }

    private fun updateMetadataUi() {
        titleView?.text = currentTitle
        val parts = buildList {
            if (currentArtist.isNotBlank()) add(currentArtist)
            if (currentPublishTime.isNotBlank()) add(currentPublishTime)
            if (currentPlayCount > 0L) add(formatPlayCount(currentPlayCount))
        }
        subtitleView?.apply {
            text = parts.joinToString(" · ")
            visibility = if (parts.isEmpty()) View.GONE else View.VISIBLE
        }
        resolutionPill?.apply {
            if (availableResolutions.isNotEmpty()) {
                text = "${currentResolution}P"
                visibility = View.VISIBLE
            } else {
                visibility = View.GONE
            }
        }
        applyAccentColors()
    }

    private fun updatePlayButtonUi(player: Player) {
        playButton?.text = if (player.isPlaying) "❚❚" else "▶"
    }

    private fun updateProgressUi(player: Player) {
        if (scrubbing) return
        val duration = player.duration
        val position = player.currentPosition.coerceAtLeast(0L)
        if (duration > 0L) {
            val progress = ((position * 1000L) / duration).toInt().coerceIn(0, 1000)
            seekBar?.progress = progress
            val buffered = ((player.bufferedPosition.coerceAtLeast(0L) * 1000L) / duration)
                .toInt()
                .coerceIn(0, 1000)
            seekBar?.secondaryProgress = buffered
            timeView?.text = "${formatMs(position)} / ${formatMs(duration)}"
        } else {
            seekBar?.progress = 0
            timeView?.text = "${formatMs(position)} / --:--"
        }
    }

    private fun showLoading(show: Boolean) {
        spinner?.visibility = if (show) View.VISIBLE else View.GONE
    }

    private fun showError(message: String?) {
        if (message == null) {
            errorCard?.visibility = View.GONE
        } else {
            errorText?.text = message
            errorCard?.visibility = View.VISIBLE
        }
    }

    private fun setChromeVisible(visible: Boolean) {
        chromeVisible = visible
        val targetAlpha = if (visible) 1f else 0f
        listOfNotNull(topBar, bottomBar).forEach { bar ->
            bar.animate().cancel()
            if (visible) bar.visibility = View.VISIBLE
            bar.animate()
                .alpha(targetAlpha)
                .setDuration(180L)
                .withEndAction {
                    if (!chromeVisible) bar.visibility = View.GONE
                }
                .start()
        }
        if (visible) scheduleHideChrome() else mainHandler.removeCallbacks(hideChromeTask)
    }

    private fun scheduleHideChrome() {
        mainHandler.removeCallbacks(hideChromeTask)
        val player = exoPlayer
        if (player != null && player.isPlaying && errorCard?.visibility != View.VISIBLE) {
            mainHandler.postDelayed(hideChromeTask, HIDE_CHROME_MS)
        }
    }

    private fun dismiss(notify: Boolean) {
        val activeDialog = dialog
        if (activeDialog != null) {
            notifyingDismiss = !notify
            dialog = null
            runCatching { activeDialog.dismiss() }
            if (notify) channel.invokeMethod("closed", null)
        }
        cleanupPlayback()
    }

    private fun cleanupPlayback() {
        mainHandler.removeCallbacks(progressTicker)
        mainHandler.removeCallbacks(hideChromeTask)
        exoPlayer?.let { player ->
            runCatching {
                player.clearVideoSurface()
                player.release()
            }
        }
        exoPlayer = null
        if (landscapeForced) {
            landscapeForced = false
            activity?.let { host ->
                if (!host.isFinishing) host.requestedOrientation = savedOrientation
            }
        }
        aspectContainer = null
        surfaceView = null
        topBar = null
        bottomBar = null
        titleView = null
        subtitleView = null
        resolutionPill = null
        rotatePill = null
        playButton = null
        seekBar = null
        timeView = null
        speedPill = null
        spinner = null
        errorCard = null
        errorText = null
    }

    private fun hideSystemBars(window: Window) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            window.setDecorFitsSystemWindows(false)
            window.insetsController?.let { controller ->
                controller.hide(WindowInsets.Type.statusBars() or WindowInsets.Type.navigationBars())
                controller.systemBarsBehavior =
                    WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
            }
        } else {
            @Suppress("DEPRECATION")
            window.decorView.systemUiVisibility = (
                View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY or
                    View.SYSTEM_UI_FLAG_FULLSCREEN or
                    View.SYSTEM_UI_FLAG_HIDE_NAVIGATION or
                    View.SYSTEM_UI_FLAG_LAYOUT_STABLE or
                    View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN or
                    View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
                )
        }
    }

    private fun glassCardDrawable(radiusPx: Int, alpha: Int): GradientDrawable =
        GradientDrawable().apply {
            shape = GradientDrawable.RECTANGLE
            cornerRadius = radiusPx.toFloat()
            setColor(Color.argb(alpha, 20, 22, 30))
            setStroke(2, Color.argb(46, 255, 255, 255))
        }

    private fun pillDrawable(color: Int, radiusPx: Int): GradientDrawable =
        GradientDrawable().apply {
            shape = GradientDrawable.RECTANGLE
            cornerRadius = radiusPx.toFloat()
            setColor(color)
        }

    private fun formatMs(ms: Long): String {
        val totalSec = max(0L, ms / 1000L)
        val hours = totalSec / 3600L
        val mins = (totalSec % 3600L) / 60L
        val secs = totalSec % 60L
        return if (hours > 0L) {
            String.format("%d:%02d:%02d", hours, mins, secs)
        } else {
            String.format("%02d:%02d", mins, secs)
        }
    }

    private fun formatPlayCount(count: Long): String = when {
        count >= 100_000_000L -> String.format("%.1f亿次播放", count / 100_000_000.0)
        count >= 10_000L -> String.format("%.1f万次播放", count / 10_000.0)
        else -> "${count}次播放"
    }

    private fun formatSpeed(rate: Float): String =
        if (rate == rate.toInt().toFloat()) "${rate.toInt()}.0x" else "${rate}x"

    private class AspectRatioFrame(context: Context) : FrameLayout(context) {
        private var videoAspectRatio: Float = 16f / 9f

        fun setAspectRatio(ratio: Float) {
            if (ratio > 0.05f && ratio != videoAspectRatio) {
                videoAspectRatio = ratio
                requestLayout()
            }
        }

        override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
            val maxWidth = MeasureSpec.getSize(widthMeasureSpec)
            val maxHeight = MeasureSpec.getSize(heightMeasureSpec)
            if (maxWidth <= 0 || maxHeight <= 0 || videoAspectRatio <= 0f) {
                super.onMeasure(widthMeasureSpec, heightMeasureSpec)
                return
            }
            val viewAspect = maxWidth.toFloat() / maxHeight.toFloat()
            val targetWidth: Int
            val targetHeight: Int
            if (videoAspectRatio > viewAspect) {
                targetWidth = maxWidth
                targetHeight = (maxWidth / videoAspectRatio).roundToInt().coerceAtMost(maxHeight)
            } else {
                targetHeight = maxHeight
                targetWidth = (maxHeight * videoAspectRatio).roundToInt().coerceAtMost(maxWidth)
            }
            super.onMeasure(
                MeasureSpec.makeMeasureSpec(targetWidth, MeasureSpec.EXACTLY),
                MeasureSpec.makeMeasureSpec(targetHeight, MeasureSpec.EXACTLY),
            )
        }
    }
}
