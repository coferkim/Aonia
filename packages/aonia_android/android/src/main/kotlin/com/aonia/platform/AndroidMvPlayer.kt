package com.aonia.platform

import android.app.Activity
import android.app.Dialog
import android.content.Context
import android.content.pm.ActivityInfo
import android.content.res.ColorStateList
import android.content.res.Configuration
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.ColorFilter
import android.graphics.CornerPathEffect
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PixelFormat
import android.graphics.RectF
import android.graphics.Typeface
import android.graphics.drawable.Drawable
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.RippleDrawable
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.text.TextUtils
import android.util.TypedValue
import android.view.GestureDetector
import android.view.Gravity
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.OrientationEventListener
import android.view.SurfaceView
import android.view.View
import android.view.ViewGroup
import android.view.Window
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.view.WindowManager
import android.view.animation.DecelerateInterpolator
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ProgressBar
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
import kotlin.math.min
import kotlin.math.roundToInt

@OptIn(UnstableApi::class)
internal class AndroidMvPlayer(
    private val channel: MethodChannel,
) : MethodChannel.MethodCallHandler {

    private companion object {
        const val TICK_MS = 200L
        const val HIDE_CHROME_MS = 3400L
        const val DOUBLE_TAP_SEEK_MS = 10_000L
        val SPEEDS = floatArrayOf(0.5f, 0.75f, 1.0f, 1.25f, 1.5f, 2.0f)
        const val DEFAULT_SPEED_INDEX = 2 // 1.0x
        const val LOCK_NONE = 0
        const val LOCK_PORTRAIT = 1
        const val LOCK_LANDSCAPE = 2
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
    private var speedIndex: Int = DEFAULT_SPEED_INDEX
    private var chromeVisible: Boolean = true
    private var isBuffering: Boolean = true
    private var scrubbing: Boolean = false
    private var savedOrientation: Int = ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED
    private var orientationApplied: Boolean = false
    private var manualOrientationLock: Int = LOCK_NONE
    private var lockMatchedSinceMs: Long = 0L
    private var orientationListener: OrientationEventListener? = null
    private var notifyingDismiss: Boolean = false

    private var safeLeft: Int = 0
    private var safeTop: Int = 0
    private var safeRight: Int = 0
    private var safeBottom: Int = 0

    private var rootView: FrameLayout? = null
    private var aspectContainer: AspectRatioFrame? = null
    private var surfaceView: SurfaceView? = null
    private var topBar: LinearLayout? = null
    private var bottomBar: LinearLayout? = null
    private var centerPlayBtn: FrameLayout? = null
    private var centerPlayIcon: ImageView? = null
    private var titleView: TextView? = null
    private var subtitleView: TextView? = null
    private var bottomPlayBtn: ImageView? = null
    private var scrubBar: MvScrubBar? = null
    private var scrubPreviewPill: TextView? = null
    private var seekFeedbackPill: TextView? = null
    private var timeView: TextView? = null
    private var resolutionChip: LinearLayout? = null
    private var resolutionLabel: TextView? = null
    private var resolutionChevron: ImageView? = null
    private var speedChip: TextView? = null
    private var fullscreenBtn: ImageView? = null
    private var spinner: ProgressBar? = null
    private var errorCard: LinearLayout? = null
    private var errorText: TextView? = null
    private var retryButton: LinearLayout? = null
    private var pickerScrim: FrameLayout? = null
    private var pickerCard: LinearLayout? = null

    private val progressTicker = object : Runnable {
        override fun run() {
            val player = exoPlayer ?: return
            updateProgressUi(player)
            mainHandler.postDelayed(this, TICK_MS)
        }
    }

    private val hideChromeTask = Runnable {
        val player = exoPlayer
        if (player != null &&
            player.isPlaying &&
            !scrubbing &&
            pickerScrim?.visibility != View.VISIBLE &&
            errorCard?.visibility != View.VISIBLE
        ) {
            setChromeVisible(false)
        }
    }

    private val hideSeekFeedbackTask = Runnable {
        seekFeedbackPill?.let { badge ->
            badge.animate()
                .alpha(0f)
                .setDuration(200L)
                .withEndAction { badge.visibility = View.GONE }
                .start()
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

    private fun dp(host: Context, value: Float): Int =
        TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP,
            value,
            host.resources.displayMetrics,
        ).roundToInt()

    private fun isLandscape(host: Context): Boolean {
        val root = rootView
        if (root != null && root.width > 0 && root.height > 0) {
            return root.width > root.height
        }
        return host.resources.configuration.orientation == Configuration.ORIENTATION_LANDSCAPE
    }

    private fun ensureDialog(host: Activity) {
        if (dialog?.isShowing == true) {
            applyAccentColors()
            return
        }
        dismiss(notify = false)
        savedOrientation = host.requestedOrientation
        orientationApplied = true
        manualOrientationLock = LOCK_NONE
        lockMatchedSinceMs = 0L
        speedIndex = DEFAULT_SPEED_INDEX
        chromeVisible = true
        isBuffering = true
        safeLeft = 0
        safeTop = 0
        safeRight = 0
        safeBottom = 0

        // Enable natural sensor-driven portrait <-> landscape rotation immediately on open.
        host.requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_SENSOR
        installOrientationListener(host)

        val density = host.resources.displayMetrics.density
        val d = { v: Float -> dp(host, v) }

        val root = FrameLayout(host).apply {
            setBackgroundColor(Color.BLACK)
            layoutParams = ViewGroup.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT,
            )
            isClickable = true
            isFocusable = true
        }
        rootView = root

        // Full-bleed video canvas centered with exact aspect ratio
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

        // Gesture detector: single-tap toggles chrome, double-tap seeks -10s / play-pause / +10s
        val gestureDetector = GestureDetector(
            host,
            object : GestureDetector.SimpleOnGestureListener() {
                override fun onDown(e: MotionEvent): Boolean = true

                override fun onSingleTapConfirmed(e: MotionEvent): Boolean {
                    if (pickerScrim?.visibility == View.VISIBLE) {
                        hidePicker()
                        return true
                    }
                    setChromeVisible(!chromeVisible)
                    return true
                }

                override fun onDoubleTap(e: MotionEvent): Boolean {
                    if (pickerScrim?.visibility == View.VISIBLE) return false
                    val width = root.width.coerceAtLeast(1)
                    val ratio = e.x / width.toFloat()
                    when {
                        ratio < 0.30f -> seekRelative(-DOUBLE_TAP_SEEK_MS, Gravity.START)
                        ratio > 0.70f -> seekRelative(DOUBLE_TAP_SEEK_MS, Gravity.END)
                        else -> togglePlayback()
                    }
                    return true
                }
            },
        )
        root.setOnTouchListener { _, event ->
            gestureDetector.onTouchEvent(event)
            true
        }

        // Center frosted circular Play/Pause/Replay button
        val centerIcon = ImageView(host).apply {
            scaleType = ImageView.ScaleType.FIT_CENTER
            setImageDrawable(MvIconDrawable(IconKind.PAUSE, Color.WHITE, density))
            layoutParams = FrameLayout.LayoutParams(d(26f), d(26f), Gravity.CENTER)
        }
        val centerBtn = FrameLayout(host).apply {
            background = circularGlassDrawable(d(1f))
            contentDescription = "播放或暂停"
            layoutParams = FrameLayout.LayoutParams(d(58f), d(58f), Gravity.CENTER)
            visibility = View.GONE
            isClickable = true
            setOnClickListener {
                togglePlayback()
                scheduleHideChrome()
            }
            addView(centerIcon)
        }
        root.addView(centerBtn)
        centerPlayBtn = centerBtn
        centerPlayIcon = centerIcon

        // Loading spinner
        val loadingIndicator = ProgressBar(host).apply {
            isIndeterminate = true
            layoutParams = FrameLayout.LayoutParams(d(42f), d(42f), Gravity.CENTER)
        }
        root.addView(loadingIndicator)
        spinner = loadingIndicator

        // Double-tap seek feedback pill (-10s / +10s)
        val seekBadge = TextView(host).apply {
            setTextColor(Color.WHITE)
            textSize = 13f
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
            setPadding(d(14f), d(7f), d(14f), d(7f))
            background = frostedPillDrawable(Color.parseColor("#B8000000"), Color.parseColor("#2EFFFFFF"), d(999f))
            visibility = View.GONE
            alpha = 0f
            layoutParams = FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
                Gravity.CENTER,
            )
        }
        root.addView(seekBadge)
        seekFeedbackPill = seekBadge

        // Scrubbing timestamp preview pill above the scrubber
        val previewPill = TextView(host).apply {
            setTextColor(Color.WHITE)
            textSize = 13f
            typeface = Typeface.create(Typeface.MONOSPACE, Typeface.BOLD)
            gravity = Gravity.CENTER
            setPadding(d(14f), d(6f), d(14f), d(6f))
            background = frostedPillDrawable(Color.parseColor("#CC12141B"), Color.parseColor("#2AFFFFFF"), d(999f))
            visibility = View.GONE
            layoutParams = FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
                Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL,
            ).apply {
                bottomMargin = d(96f)
            }
        }
        root.addView(previewPill)
        scrubPreviewPill = previewPill

        // Clean error card with vector error icon & vector retry button
        val errCard = LinearLayout(host).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            background = frostedPillDrawable(Color.parseColor("#E014171F"), Color.parseColor("#24FFFFFF"), d(20f))
            setPadding(d(24f), d(20f), d(24f), d(18f))
            visibility = View.GONE
            isClickable = true
            layoutParams = FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
                Gravity.CENTER,
            ).apply {
                leftMargin = d(28f)
                rightMargin = d(28f)
            }
        }
        val errIcon = ImageView(host).apply {
            setImageDrawable(MvIconDrawable(IconKind.ERROR, Color.parseColor("#E0E4EE"), density))
            layoutParams = LinearLayout.LayoutParams(d(28f), d(28f)).apply {
                bottomMargin = d(10f)
            }
        }
        val errMsg = TextView(host).apply {
            setTextColor(Color.parseColor("#F5F6FA"))
            textSize = 14f
            gravity = Gravity.CENTER
            maxWidth = d(270f)
            setLineSpacing(d(3f).toFloat(), 1f)
        }
        val retryBtn = LinearLayout(host).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
            setPadding(d(18f), d(9f), d(20f), d(9f))
            background = pillDrawable(accentColor, d(999f))
            isClickable = true
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
            ).apply { topMargin = d(14f) }
            addView(
                ImageView(host).apply {
                    setImageDrawable(MvIconDrawable(IconKind.RETRY, Color.WHITE, density))
                    layoutParams = LinearLayout.LayoutParams(d(15f), d(15f)).apply {
                        rightMargin = d(6f)
                    }
                },
            )
            addView(
                TextView(host).apply {
                    text = "重试"
                    setTextColor(Color.WHITE)
                    textSize = 13f
                    typeface = Typeface.DEFAULT_BOLD
                },
            )
            setOnClickListener {
                if (currentMvId.isNotEmpty()) {
                    showError(null)
                    showLoading(true)
                    channel.invokeMethod("retry", mapOf("mvId" to currentMvId))
                }
            }
        }
        errCard.addView(errIcon)
        errCard.addView(errMsg)
        errCard.addView(retryBtn)
        root.addView(errCard)
        errorCard = errCard
        errorText = errMsg
        retryButton = retryBtn

        // Top edge-to-edge gradient scrim bar (Back chevron + Title + Subtitle)
        val topContainer = LinearLayout(host).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            background = GradientDrawable(
                GradientDrawable.Orientation.TOP_BOTTOM,
                intArrayOf(
                    Color.parseColor("#CC000000"),
                    Color.parseColor("#66000000"),
                    Color.TRANSPARENT,
                ),
            )
            isClickable = true
            layoutParams = FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
                Gravity.TOP,
            )
        }

        val backBtn = ImageView(host).apply {
            setImageDrawable(MvIconDrawable(IconKind.BACK, Color.WHITE, density))
            scaleType = ImageView.ScaleType.CENTER_INSIDE
            setPadding(d(9f), d(9f), d(9f), d(9f))
            background = circularRippleDrawable()
            contentDescription = "返回"
            layoutParams = LinearLayout.LayoutParams(d(42f), d(42f))
            setOnClickListener { dismiss(notify = true) }
        }
        topContainer.addView(backBtn)

        val metaCol = LinearLayout(host).apply {
            orientation = LinearLayout.VERTICAL
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f).apply {
                leftMargin = d(6f)
                rightMargin = d(12f)
            }
        }
        val titleTxt = TextView(host).apply {
            setTextColor(Color.WHITE)
            textSize = 16f
            typeface = Typeface.DEFAULT_BOLD
            maxLines = 1
            ellipsize = TextUtils.TruncateAt.END
            setShadowLayer(4f, 0f, 1f, Color.parseColor("#88000000"))
        }
        val subTxt = TextView(host).apply {
            setTextColor(Color.parseColor("#CCEBEEF5"))
            textSize = 12f
            maxLines = 1
            ellipsize = TextUtils.TruncateAt.END
            setShadowLayer(3f, 0f, 1f, Color.parseColor("#77000000"))
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
            ).apply { topMargin = d(1.5f) }
        }
        metaCol.addView(titleTxt)
        metaCol.addView(subTxt)
        topContainer.addView(metaCol)
        titleView = titleTxt
        subtitleView = subTxt

        root.addView(topContainer)
        topBar = topContainer

        // Bottom edge-to-edge gradient scrim bar (Scrub bar + [Play] [Time] ... [1080P v] [1.0x] [Fullscreen])
        val bottomContainer = LinearLayout(host).apply {
            orientation = LinearLayout.VERTICAL
            background = GradientDrawable(
                GradientDrawable.Orientation.BOTTOM_TOP,
                intArrayOf(
                    Color.parseColor("#D8000000"),
                    Color.parseColor("#7A000000"),
                    Color.TRANSPARENT,
                ),
            )
            isClickable = true
            layoutParams = FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
                Gravity.BOTTOM,
            )
        }

        val scrub = MvScrubBar(host).apply {
            accentColor = this@AndroidMvPlayer.accentColor
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                d(30f),
            )
            listener = object : MvScrubBar.Listener {
                override fun onScrubStart() {
                    scrubbing = true
                    mainHandler.removeCallbacks(hideChromeTask)
                    scrubPreviewPill?.visibility = View.VISIBLE
                }

                override fun onScrubMove(fraction: Float) {
                    val duration = exoPlayer?.duration ?: C.TIME_UNSET
                    if (duration > 0L) {
                        val pos = (duration * fraction).toLong().coerceIn(0L, duration)
                        val label = "${formatMs(pos)} / ${formatMs(duration)}"
                        timeView?.text = label
                        scrubPreviewPill?.text = label
                    }
                }

                override fun onScrubEnd(fraction: Float) {
                    scrubbing = false
                    scrubPreviewPill?.visibility = View.GONE
                    val player = exoPlayer
                    val duration = player?.duration ?: C.TIME_UNSET
                    if (player != null && duration > 0L) {
                        val target = (duration * fraction).toLong().coerceIn(0L, duration)
                        player.seekTo(target)
                    }
                    scheduleHideChrome()
                }
            }
        }
        bottomContainer.addView(scrub)
        scrubBar = scrub

        val controlsRow = LinearLayout(host).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                d(42f),
            )
        }

        val playIconBtn = ImageView(host).apply {
            setImageDrawable(MvIconDrawable(IconKind.PAUSE, Color.WHITE, density))
            scaleType = ImageView.ScaleType.CENTER_INSIDE
            setPadding(d(10f), d(10f), d(10f), d(10f))
            background = circularRippleDrawable()
            contentDescription = "暂停"
            layoutParams = LinearLayout.LayoutParams(d(40f), d(40f))
            setOnClickListener {
                togglePlayback()
                scheduleHideChrome()
            }
        }
        controlsRow.addView(playIconBtn)
        bottomPlayBtn = playIconBtn

        val timeTxt = TextView(host).apply {
            text = "00:00 / 00:00"
            setTextColor(Color.parseColor("#EBEFF8"))
            textSize = 12.5f
            typeface = Typeface.create(Typeface.MONOSPACE, Typeface.NORMAL)
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f).apply {
                leftMargin = d(4f)
            }
        }
        controlsRow.addView(timeTxt)
        timeView = timeTxt

        // Resolution chip (1080P + mini down chevron)
        val resText = TextView(host).apply {
            setTextColor(Color.WHITE)
            textSize = 12f
            typeface = Typeface.DEFAULT_BOLD
        }
        val resChev = ImageView(host).apply {
            setImageDrawable(MvIconDrawable(IconKind.CHEVRON_DOWN, Color.parseColor("#CCFFFFFF"), density))
            layoutParams = LinearLayout.LayoutParams(d(11f), d(11f)).apply {
                leftMargin = d(3f)
            }
        }
        val resChip = LinearLayout(host).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
            setPadding(d(10f), d(5f), d(9f), d(5f))
            background = frostedPillDrawable(Color.parseColor("#26FFFFFF"), Color.parseColor("#24FFFFFF"), d(999f))
            visibility = View.GONE
            isClickable = true
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
            ).apply { rightMargin = d(8f) }
            addView(resText)
            addView(resChev)
            setOnClickListener { showResolutionPicker(host) }
        }
        controlsRow.addView(resChip)
        resolutionChip = resChip
        resolutionLabel = resText
        resolutionChevron = resChev

        // Speed chip (1.0x)
        val spdChip = TextView(host).apply {
            text = formatSpeed(SPEEDS[speedIndex])
            setTextColor(Color.WHITE)
            textSize = 12f
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
            setPadding(d(10f), d(5f), d(10f), d(5f))
            background = frostedPillDrawable(Color.parseColor("#26FFFFFF"), Color.parseColor("#24FFFFFF"), d(999f))
            isClickable = true
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
            ).apply { rightMargin = d(4f) }
            setOnClickListener { showSpeedPicker(host) }
        }
        controlsRow.addView(spdChip)
        speedChip = spdChip

        // Bottom-right standard Fullscreen Enter / Exit vector icon button
        val fsBtn = ImageView(host).apply {
            scaleType = ImageView.ScaleType.CENTER_INSIDE
            setPadding(d(9f), d(9f), d(9f), d(9f))
            background = circularRippleDrawable()
            layoutParams = LinearLayout.LayoutParams(d(40f), d(40f))
            setOnClickListener {
                toggleOrientationManual(host)
                scheduleHideChrome()
            }
        }
        controlsRow.addView(fsBtn)
        fullscreenBtn = fsBtn

        bottomContainer.addView(controlsRow)
        root.addView(bottomContainer)
        bottomBar = bottomContainer

        // Dark translucent picker overlay for Clarity & Speed
        val scrim = FrameLayout(host).apply {
            setBackgroundColor(Color.parseColor("#66000000"))
            visibility = View.GONE
            isClickable = true
            layoutParams = FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT,
            )
            setOnClickListener { hidePicker() }
        }
        val card = LinearLayout(host).apply {
            orientation = LinearLayout.VERTICAL
            background = frostedPillDrawable(Color.parseColor("#EC14171F"), Color.parseColor("#28FFFFFF"), d(20f))
            setPadding(d(8f), d(12f), d(8f), d(10f))
            isClickable = true
        }
        scrim.addView(card)
        root.addView(scrim)
        pickerScrim = scrim
        pickerCard = card

        // Safe-area insets (cutouts + status/nav bars) for both portrait & landscape
        root.setOnApplyWindowInsetsListener { _, insets ->
            extractSafeInsets(insets)
            applyChromeInsets(host)
            insets
        }

        // Sync fullscreen vector icon & insets smoothly whenever screen rotates
        root.addOnLayoutChangeListener { _, left, top, right, bottom, oldLeft, oldTop, oldRight, oldBottom ->
            val w = right - left
            val h = bottom - top
            val oldW = oldRight - oldLeft
            val oldH = oldBottom - oldTop
            if (w != oldW || h != oldH) {
                updateFullscreenIcon(host)
                applyChromeInsets(host)
                dialog?.window?.let { hideSystemBars(it) }
            }
        }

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
            setOnKeyListener { _, keyCode, event ->
                if (keyCode == KeyEvent.KEYCODE_BACK &&
                    event.action == KeyEvent.ACTION_UP &&
                    pickerScrim?.visibility == View.VISIBLE
                ) {
                    hidePicker()
                    true
                } else {
                    false
                }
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
        applyChromeInsets(host)
        updateFullscreenIcon(host)
        modal.show()
        root.requestApplyInsets()
    }

    private fun installOrientationListener(host: Activity) {
        orientationListener?.disable()
        orientationListener = object : OrientationEventListener(host) {
            override fun onOrientationChanged(orientation: Int) {
                if (orientation == ORIENTATION_UNKNOWN || manualOrientationLock == LOCK_NONE) {
                    return
                }
                val isPhysicallyPortrait = orientation <= 30 || orientation >= 330
                val isPhysicallyLandscape =
                    (orientation in 60..120) || (orientation in 240..300)
                val matchesTarget =
                    (manualOrientationLock == LOCK_LANDSCAPE && isPhysicallyLandscape) ||
                        (manualOrientationLock == LOCK_PORTRAIT && isPhysicallyPortrait)
                val now = System.currentTimeMillis()
                if (matchesTarget) {
                    if (lockMatchedSinceMs == 0L) {
                        lockMatchedSinceMs = now
                    } else if (now - lockMatchedSinceMs >= 350L) {
                        manualOrientationLock = LOCK_NONE
                        lockMatchedSinceMs = 0L
                        if (!host.isFinishing && dialog?.isShowing == true) {
                            host.requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_SENSOR
                        }
                    }
                } else {
                    lockMatchedSinceMs = 0L
                }
            }
        }.also { listener ->
            if (listener.canDetectOrientation()) listener.enable()
        }
    }

    private fun toggleOrientationManual(host: Activity) {
        val enteringLandscape = !isLandscape(host)
        lockMatchedSinceMs = 0L
        if (enteringLandscape) {
            manualOrientationLock = LOCK_LANDSCAPE
            host.requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE
        } else {
            manualOrientationLock = LOCK_PORTRAIT
            host.requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_SENSOR_PORTRAIT
        }
        updateFullscreenIcon(host, forceLandscape = enteringLandscape)
    }

    private fun updateFullscreenIcon(host: Context, forceLandscape: Boolean? = null) {
        val landscape = forceLandscape ?: isLandscape(host)
        val density = host.resources.displayMetrics.density
        fullscreenBtn?.apply {
            setImageDrawable(
                MvIconDrawable(
                    if (landscape) IconKind.FULLSCREEN_EXIT else IconKind.FULLSCREEN_ENTER,
                    Color.WHITE,
                    density,
                ),
            )
            contentDescription = if (landscape) "退出横屏" else "横屏全屏"
        }
    }

    private fun extractSafeInsets(insets: WindowInsets) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val cutout = insets.getInsets(WindowInsets.Type.displayCutout())
            val bars = insets.getInsetsIgnoringVisibility(WindowInsets.Type.systemBars())
            safeLeft = max(cutout.left, 0)
            safeRight = max(cutout.right, 0)
            safeTop = max(cutout.top, bars.top / 2)
            safeBottom = max(cutout.bottom, bars.bottom / 2)
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            val cutout = insets.displayCutout
            safeLeft = cutout?.safeInsetLeft ?: 0
            safeTop = cutout?.safeInsetTop ?: 0
            safeRight = cutout?.safeInsetRight ?: 0
            safeBottom = cutout?.safeInsetBottom ?: 0
        }
    }

    private fun applyChromeInsets(host: Context) {
        val d = { v: Float -> dp(host, v) }
        val landscape = isLandscape(host)
        val sideL = safeLeft + d(if (landscape) 18f else 10f)
        val sideR = safeRight + d(if (landscape) 18f else 12f)
        val topPad = max(safeTop, d(if (landscape) 8f else 14f)) + d(4f)
        val bottomPad = max(safeBottom, d(if (landscape) 10f else 16f))

        topBar?.setPadding(sideL, topPad, sideR, d(28f))
        bottomBar?.setPadding(sideL, d(28f), sideR, bottomPad)
        (scrubPreviewPill?.layoutParams as? FrameLayout.LayoutParams)?.let { lp ->
            lp.bottomMargin = bottomPad + d(82f)
            scrubPreviewPill?.layoutParams = lp
        }
        positionPickerCard(host)
    }

    private fun positionPickerCard(host: Context) {
        val card = pickerCard ?: return
        val d = { v: Float -> dp(host, v) }
        val landscape = isLandscape(host)
        card.layoutParams = if (landscape) {
            FrameLayout.LayoutParams(
                d(216f),
                ViewGroup.LayoutParams.WRAP_CONTENT,
                Gravity.END or Gravity.CENTER_VERTICAL,
            ).apply {
                rightMargin = safeRight + d(18f)
                topMargin = d(12f)
                bottomMargin = d(12f)
            }
        } else {
            FrameLayout.LayoutParams(
                d(280f),
                ViewGroup.LayoutParams.WRAP_CONTENT,
                Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL,
            ).apply {
                bottomMargin = max(safeBottom, d(16f)) + d(18f)
            }
        }
    }

    private fun showResolutionPicker(host: Activity) {
        val options = availableResolutions
        if (options.size <= 1) return
        val items = options.map { res ->
            PickerChoice(
                label = "${res}P",
                detail = resolutionHint(res),
                selected = res == currentResolution,
                onSelect = {
                    if (res != currentResolution && currentMvId.isNotEmpty()) {
                        showLoading(true)
                        showError(null)
                        channel.invokeMethod(
                            "switchResolution",
                            mapOf("mvId" to currentMvId, "resolution" to res),
                        )
                    }
                },
            )
        }
        showPicker(host, "选择清晰度", items)
    }

    private fun showSpeedPicker(host: Activity) {
        val items = SPEEDS.mapIndexed { idx, rate ->
            PickerChoice(
                label = formatSpeed(rate),
                detail = if (idx == DEFAULT_SPEED_INDEX) "正常" else null,
                selected = idx == speedIndex,
                onSelect = {
                    speedIndex = idx
                    exoPlayer?.playbackParameters = PlaybackParameters(rate)
                    speedChip?.text = formatSpeed(rate)
                },
            )
        }
        showPicker(host, "播放倍速", items)
    }

    private fun showPicker(host: Activity, heading: String, choices: List<PickerChoice>) {
        val scrim = pickerScrim ?: return
        val card = pickerCard ?: return
        val density = host.resources.displayMetrics.density
        val d = { v: Float -> dp(host, v) }

        mainHandler.removeCallbacks(hideChromeTask)
        card.removeAllViews()
        positionPickerCard(host)

        card.addView(
            TextView(host).apply {
                text = heading
                setTextColor(Color.parseColor("#99EBEEF5"))
                textSize = 12f
                typeface = Typeface.DEFAULT_BOLD
                setPadding(d(14f), d(2f), d(14f), d(8f))
            },
        )

        choices.forEach { choice ->
            val row = LinearLayout(host).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER_VERTICAL
                setPadding(d(14f), d(11f), d(14f), d(11f))
                background = if (choice.selected) {
                    pillDrawable(Color.argb(38, Color.red(accentColor), Color.green(accentColor), Color.blue(accentColor)), d(12f))
                } else {
                    roundedRippleDrawable(d(12f))
                }
                layoutParams = LinearLayout.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT,
                    ViewGroup.LayoutParams.WRAP_CONTENT,
                ).apply { bottomMargin = d(2f) }
                setOnClickListener {
                    hidePicker()
                    choice.onSelect()
                    scheduleHideChrome()
                }
            }
            val labelTxt = TextView(host).apply {
                text = choice.label
                setTextColor(if (choice.selected) accentColor else Color.WHITE)
                textSize = 14f
                typeface = if (choice.selected) Typeface.DEFAULT_BOLD else Typeface.DEFAULT
                layoutParams = LinearLayout.LayoutParams(
                    ViewGroup.LayoutParams.WRAP_CONTENT,
                    ViewGroup.LayoutParams.WRAP_CONTENT,
                )
            }
            row.addView(labelTxt)
            if (!choice.detail.isNullOrBlank()) {
                row.addView(
                    TextView(host).apply {
                        text = choice.detail
                        setTextColor(Color.parseColor("#88D4D8E4"))
                        textSize = 11.5f
                        layoutParams = LinearLayout.LayoutParams(
                            ViewGroup.LayoutParams.WRAP_CONTENT,
                            ViewGroup.LayoutParams.WRAP_CONTENT,
                        ).apply { leftMargin = d(8f) }
                    },
                )
            }
            row.addView(View(host).apply { layoutParams = LinearLayout.LayoutParams(0, 1, 1f) })
            if (choice.selected) {
                row.addView(
                    ImageView(host).apply {
                        setImageDrawable(MvIconDrawable(IconKind.CHECK, accentColor, density))
                        layoutParams = LinearLayout.LayoutParams(d(16f), d(16f))
                    },
                )
            }
            card.addView(row)
        }

        scrim.animate().cancel()
        scrim.alpha = 0f
        scrim.visibility = View.VISIBLE
        scrim.animate().alpha(1f).setDuration(150L).start()
    }

    private fun hidePicker() {
        val scrim = pickerScrim ?: return
        if (scrim.visibility != View.VISIBLE) return
        scrim.animate().cancel()
        scrim.animate()
            .alpha(0f)
            .setDuration(130L)
            .withEndAction { scrim.visibility = View.GONE }
            .start()
        scheduleHideChrome()
    }

    private fun togglePlayback() {
        val player = exoPlayer ?: return
        if (player.playbackState == Player.STATE_ENDED) {
            player.seekTo(0L)
            player.play()
        } else if (player.isPlaying) {
            player.pause()
        } else {
            player.play()
        }
        updatePlayButtonUi(player)
    }

    private fun seekRelative(deltaMs: Long, gravitySide: Int) {
        val player = exoPlayer ?: return
        val duration = player.duration
        if (duration <= 0L) return
        val target = (player.currentPosition + deltaMs).coerceIn(0L, duration)
        player.seekTo(target)
        updateProgressUi(player)
        val badge = seekFeedbackPill ?: return
        val host = badge.context
        val d = { v: Float -> dp(host, v) }
        badge.text = if (deltaMs < 0) "« 10s" else "10s »"
        badge.layoutParams = FrameLayout.LayoutParams(
            ViewGroup.LayoutParams.WRAP_CONTENT,
            ViewGroup.LayoutParams.WRAP_CONTENT,
            Gravity.CENTER_VERTICAL or gravitySide,
        ).apply {
            leftMargin = if (gravitySide == Gravity.START) d(44f) + safeLeft else 0
            rightMargin = if (gravitySide == Gravity.END) d(44f) + safeRight else 0
        }
        badge.animate().cancel()
        mainHandler.removeCallbacks(hideSeekFeedbackTask)
        badge.visibility = View.VISIBLE
        badge.alpha = 1f
        mainHandler.postDelayed(hideSeekFeedbackTask, 650L)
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
                        if (isPlaying) {
                            scheduleHideChrome()
                        } else {
                            mainHandler.removeCallbacks(hideChromeTask)
                            if (!isBuffering) setChromeVisible(true)
                        }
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

    private fun applyAccentColors() {
        val tint = ColorStateList.valueOf(accentColor)
        spinner?.indeterminateTintList = tint
        scrubBar?.accentColor = accentColor
        retryButton?.background = pillDrawable(accentColor, 999)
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
        resolutionChip?.apply {
            if (availableResolutions.isNotEmpty()) {
                resolutionLabel?.text = "${currentResolution}P"
                resolutionChevron?.visibility =
                    if (availableResolutions.size > 1) View.VISIBLE else View.GONE
                visibility = View.VISIBLE
            } else {
                visibility = View.GONE
            }
        }
        applyAccentColors()
    }

    private fun updatePlayButtonUi(player: Player) {
        val ctx = bottomPlayBtn?.context ?: return
        val density = ctx.resources.displayMetrics.density
        val kind = when {
            player.playbackState == Player.STATE_ENDED -> IconKind.REPLAY
            player.isPlaying -> IconKind.PAUSE
            else -> IconKind.PLAY
        }
        val desc = when (kind) {
            IconKind.REPLAY -> "重新播放"
            IconKind.PAUSE -> "暂停"
            else -> "播放"
        }
        bottomPlayBtn?.apply {
            setImageDrawable(MvIconDrawable(kind, Color.WHITE, density))
            contentDescription = desc
        }
        centerPlayIcon?.setImageDrawable(MvIconDrawable(kind, Color.WHITE, density))
        centerPlayBtn?.contentDescription = desc
        syncCenterPlayVisibility()
    }

    private fun syncCenterPlayVisibility() {
        val btn = centerPlayBtn ?: return
        val shouldShow = chromeVisible && !isBuffering && errorCard?.visibility != View.VISIBLE
        btn.visibility = if (shouldShow) View.VISIBLE else View.GONE
        btn.alpha = if (shouldShow) 1f else 0f
    }

    private fun updateProgressUi(player: Player) {
        if (scrubbing) return
        val duration = player.duration
        val position = player.currentPosition.coerceAtLeast(0L)
        if (duration > 0L) {
            val fraction = (position.toFloat() / duration.toFloat()).coerceIn(0f, 1f)
            val buffered = (player.bufferedPosition.coerceAtLeast(0L).toFloat() / duration.toFloat())
                .coerceIn(0f, 1f)
            scrubBar?.setProgress(fraction, buffered)
            timeView?.text = "${formatMs(position)} / ${formatMs(duration)}"
        } else {
            scrubBar?.setProgress(0f, 0f)
            timeView?.text = "${formatMs(position)} / --:--"
        }
    }

    private fun showLoading(show: Boolean) {
        isBuffering = show
        spinner?.visibility = if (show) View.VISIBLE else View.GONE
        syncCenterPlayVisibility()
    }

    private fun showError(message: String?) {
        if (message == null) {
            errorCard?.visibility = View.GONE
        } else {
            errorText?.text = message
            errorCard?.visibility = View.VISIBLE
        }
        syncCenterPlayVisibility()
    }

    private fun setChromeVisible(visible: Boolean) {
        chromeVisible = visible
        val targetAlpha = if (visible) 1f else 0f
        val interp = DecelerateInterpolator()
        topBar?.let { bar ->
            bar.animate().cancel()
            if (visible) bar.visibility = View.VISIBLE
            bar.animate()
                .alpha(targetAlpha)
                .translationY(if (visible) 0f else -16f)
                .setDuration(190L)
                .setInterpolator(interp)
                .withEndAction { if (!chromeVisible) bar.visibility = View.GONE }
                .start()
        }
        bottomBar?.let { bar ->
            bar.animate().cancel()
            if (visible) bar.visibility = View.VISIBLE
            bar.animate()
                .alpha(targetAlpha)
                .translationY(if (visible) 0f else 16f)
                .setDuration(190L)
                .setInterpolator(interp)
                .withEndAction { if (!chromeVisible) bar.visibility = View.GONE }
                .start()
        }
        centerPlayBtn?.let { btn ->
            btn.animate().cancel()
            val showCenter = visible && !isBuffering && errorCard?.visibility != View.VISIBLE
            if (showCenter) btn.visibility = View.VISIBLE
            btn.animate()
                .alpha(if (showCenter) 1f else 0f)
                .scaleX(if (showCenter) 1f else 0.92f)
                .scaleY(if (showCenter) 1f else 0.92f)
                .setDuration(170L)
                .setInterpolator(interp)
                .withEndAction {
                    if (!chromeVisible || isBuffering || errorCard?.visibility == View.VISIBLE) {
                        btn.visibility = View.GONE
                    }
                }
                .start()
        }
        if (visible) scheduleHideChrome() else mainHandler.removeCallbacks(hideChromeTask)
    }

    private fun scheduleHideChrome() {
        mainHandler.removeCallbacks(hideChromeTask)
        val player = exoPlayer
        if (player != null &&
            player.isPlaying &&
            !scrubbing &&
            pickerScrim?.visibility != View.VISIBLE &&
            errorCard?.visibility != View.VISIBLE
        ) {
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
        mainHandler.removeCallbacks(hideSeekFeedbackTask)
        orientationListener?.disable()
        orientationListener = null
        manualOrientationLock = LOCK_NONE
        lockMatchedSinceMs = 0L
        exoPlayer?.let { player ->
            runCatching {
                player.clearVideoSurface()
                player.release()
            }
        }
        exoPlayer = null
        if (orientationApplied) {
            orientationApplied = false
            activity?.let { host ->
                if (!host.isFinishing) host.requestedOrientation = savedOrientation
            }
        }
        rootView = null
        aspectContainer = null
        surfaceView = null
        topBar = null
        bottomBar = null
        centerPlayBtn = null
        centerPlayIcon = null
        titleView = null
        subtitleView = null
        bottomPlayBtn = null
        scrubBar = null
        scrubPreviewPill = null
        seekFeedbackPill = null
        timeView = null
        resolutionChip = null
        resolutionLabel = null
        resolutionChevron = null
        speedChip = null
        fullscreenBtn = null
        spinner = null
        errorCard = null
        errorText = null
        retryButton = null
        pickerScrim = null
        pickerCard = null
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

    private fun circularGlassDrawable(strokePx: Int): Drawable {
        val base = GradientDrawable().apply {
            shape = GradientDrawable.OVAL
            setColor(Color.parseColor("#78000000"))
            setStroke(strokePx, Color.parseColor("#38FFFFFF"))
        }
        return RippleDrawable(ColorStateList.valueOf(Color.parseColor("#44FFFFFF")), base, base)
    }

    private fun circularRippleDrawable(): Drawable {
        val mask = GradientDrawable().apply {
            shape = GradientDrawable.OVAL
            setColor(Color.WHITE)
        }
        return RippleDrawable(ColorStateList.valueOf(Color.parseColor("#38FFFFFF")), null, mask)
    }

    private fun roundedRippleDrawable(radiusPx: Int): Drawable {
        val mask = GradientDrawable().apply {
            shape = GradientDrawable.RECTANGLE
            cornerRadius = radiusPx.toFloat()
            setColor(Color.WHITE)
        }
        return RippleDrawable(ColorStateList.valueOf(Color.parseColor("#2AFFFFFF")), null, mask)
    }

    private fun frostedPillDrawable(fillColor: Int, strokeColor: Int, radiusPx: Int): GradientDrawable =
        GradientDrawable().apply {
            shape = GradientDrawable.RECTANGLE
            cornerRadius = radiusPx.toFloat()
            setColor(fillColor)
            setStroke(1, strokeColor)
        }

    private fun pillDrawable(color: Int, radiusPx: Int): GradientDrawable =
        GradientDrawable().apply {
            shape = GradientDrawable.RECTANGLE
            cornerRadius = radiusPx.toFloat()
            setColor(color)
        }

    private fun resolutionHint(res: Int): String = when {
        res >= 1080 -> "超清"
        res >= 720 -> "高清"
        res >= 480 -> "标清"
        else -> "流畅"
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

    private data class PickerChoice(
        val label: String,
        val detail: String?,
        val selected: Boolean,
        val onSelect: () -> Unit,
    )

    private enum class IconKind {
        BACK,
        PLAY,
        PAUSE,
        REPLAY,
        FULLSCREEN_ENTER,
        FULLSCREEN_EXIT,
        CHEVRON_DOWN,
        RETRY,
        ERROR,
        CHECK,
    }

    private class MvIconDrawable(
        private val kind: IconKind,
        tint: Int,
        private val density: Float,
    ) : Drawable() {

        private val strokePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            color = tint
            strokeCap = Paint.Cap.ROUND
            strokeJoin = Paint.Join.ROUND
        }

        private val fillPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.FILL
            color = tint
        }

        private val path = Path()
        private val oval = RectF()

        override fun draw(canvas: Canvas) {
            val b = bounds
            if (b.isEmpty) return
            val w = b.width().toFloat()
            val h = b.height().toFloat()
            val cx = b.exactCenterX()
            val cy = b.exactCenterY()
            val s = min(w, h)
            val left = cx - s * 0.5f
            val top = cy - s * 0.5f

            when (kind) {
                IconKind.BACK -> {
                    strokePaint.strokeWidth = 2.2f * density
                    path.reset()
                    path.moveTo(left + s * 0.62f, top + s * 0.20f)
                    path.lineTo(left + s * 0.34f, cy)
                    path.lineTo(left + s * 0.62f, top + s * 0.80f)
                    canvas.drawPath(path, strokePaint)
                }
                IconKind.PLAY -> {
                    fillPaint.pathEffect = CornerPathEffect(2.0f * density)
                    path.reset()
                    // Slight optical shift right (+0.05) so the play triangle feels centered in circles
                    path.moveTo(left + s * 0.30f, top + s * 0.18f)
                    path.lineTo(left + s * 0.84f, cy)
                    path.lineTo(left + s * 0.30f, top + s * 0.82f)
                    path.close()
                    canvas.drawPath(path, fillPaint)
                    fillPaint.pathEffect = null
                }
                IconKind.PAUSE -> {
                    val barW = s * 0.17f
                    val barH = s * 0.62f
                    val gap = s * 0.18f
                    val barTop = cy - barH * 0.5f
                    val r = barW * 0.45f
                    oval.set(cx - gap * 0.5f - barW, barTop, cx - gap * 0.5f, barTop + barH)
                    canvas.drawRoundRect(oval, r, r, fillPaint)
                    oval.set(cx + gap * 0.5f, barTop, cx + gap * 0.5f + barW, barTop + barH)
                    canvas.drawRoundRect(oval, r, r, fillPaint)
                }
                IconKind.REPLAY -> {
                    strokePaint.strokeWidth = 2.1f * density
                    val r = s * 0.31f
                    oval.set(cx - r, cy - r, cx + r, cy + r)
                    canvas.drawArc(oval, -55f, 290f, false, strokePaint)
                    val ax = cx + r * 0.57f
                    val ay = cy - r * 0.82f
                    path.reset()
                    path.moveTo(ax - s * 0.16f, ay + s * 0.02f)
                    path.lineTo(ax + s * 0.03f, ay + s * 0.04f)
                    path.lineTo(ax - s * 0.01f, ay - s * 0.15f)
                    canvas.drawPath(path, strokePaint)
                }
                IconKind.FULLSCREEN_ENTER -> {
                    strokePaint.strokeWidth = 2.0f * density
                    val pad = s * 0.19f
                    val arm = s * 0.22f
                    val l = left + pad
                    val t = top + pad
                    val r = left + s - pad
                    val bt = top + s - pad
                    path.reset()
                    // Top-left
                    path.moveTo(l, t + arm); path.lineTo(l, t); path.lineTo(l + arm, t)
                    // Top-right
                    path.moveTo(r - arm, t); path.lineTo(r, t); path.lineTo(r, t + arm)
                    // Bottom-left
                    path.moveTo(l, bt - arm); path.lineTo(l, bt); path.lineTo(l + arm, bt)
                    // Bottom-right
                    path.moveTo(r - arm, bt); path.lineTo(r, bt); path.lineTo(r, bt - arm)
                    canvas.drawPath(path, strokePaint)
                }
                IconKind.FULLSCREEN_EXIT -> {
                    strokePaint.strokeWidth = 2.0f * density
                    val pad = s * 0.17f
                    val inset = s * 0.38f
                    val l = left + pad
                    val t = top + pad
                    val r = left + s - pad
                    val bt = top + s - pad
                    val il = left + inset
                    val it = top + inset
                    val ir = left + s - inset
                    val ib = top + s - inset
                    path.reset()
                    // Top-left inward corner
                    path.moveTo(il, t); path.lineTo(il, it); path.lineTo(l, it)
                    // Top-right inward corner
                    path.moveTo(ir, t); path.lineTo(ir, it); path.lineTo(r, it)
                    // Bottom-left inward corner
                    path.moveTo(l, ib); path.lineTo(il, ib); path.lineTo(il, bt)
                    // Bottom-right inward corner
                    path.moveTo(r, ib); path.lineTo(ir, ib); path.lineTo(ir, bt)
                    canvas.drawPath(path, strokePaint)
                }
                IconKind.CHEVRON_DOWN -> {
                    strokePaint.strokeWidth = 1.6f * density
                    path.reset()
                    path.moveTo(left + s * 0.22f, top + s * 0.36f)
                    path.lineTo(cx, top + s * 0.66f)
                    path.lineTo(left + s * 0.78f, top + s * 0.36f)
                    canvas.drawPath(path, strokePaint)
                }
                IconKind.RETRY -> {
                    strokePaint.strokeWidth = 1.8f * density
                    val r = s * 0.34f
                    oval.set(cx - r, cy - r, cx + r, cy + r)
                    canvas.drawArc(oval, -45f, 285f, false, strokePaint)
                    val ax = cx + r * 0.71f
                    val ay = cy - r * 0.71f
                    path.reset()
                    path.moveTo(ax - s * 0.19f, ay + s * 0.04f)
                    path.lineTo(ax + s * 0.04f, ay + s * 0.05f)
                    path.lineTo(ax + s * 0.01f, ay - s * 0.18f)
                    canvas.drawPath(path, strokePaint)
                }
                IconKind.ERROR -> {
                    strokePaint.strokeWidth = 2.0f * density
                    val r = s * 0.40f
                    canvas.drawCircle(cx, cy, r, strokePaint)
                    canvas.drawLine(cx, cy - s * 0.18f, cx, cy + s * 0.04f, strokePaint)
                    canvas.drawCircle(cx, cy + s * 0.18f, 1.3f * density, fillPaint)
                }
                IconKind.CHECK -> {
                    strokePaint.strokeWidth = 2.1f * density
                    path.reset()
                    path.moveTo(left + s * 0.20f, cy + s * 0.02f)
                    path.lineTo(left + s * 0.42f, top + s * 0.74f)
                    path.lineTo(left + s * 0.82f, top + s * 0.28f)
                    canvas.drawPath(path, strokePaint)
                }
            }
        }

        override fun setAlpha(alpha: Int) {
            strokePaint.alpha = alpha
            fillPaint.alpha = alpha
            invalidateSelf()
        }

        override fun setColorFilter(colorFilter: ColorFilter?) {
            strokePaint.colorFilter = colorFilter
            fillPaint.colorFilter = colorFilter
            invalidateSelf()
        }

        @Deprecated("Deprecated in Java")
        override fun getOpacity(): Int = PixelFormat.TRANSLUCENT
    }

    private class MvScrubBar(context: Context) : View(context) {
        interface Listener {
            fun onScrubStart()
            fun onScrubMove(fraction: Float)
            fun onScrubEnd(fraction: Float)
        }

        var listener: Listener? = null
        var accentColor: Int = Color.parseColor("#E11D48")
            set(value) {
                field = value
                activePaint.color = value
                haloPaint.color = Color.argb(76, Color.red(value), Color.green(value), Color.blue(value))
                invalidate()
            }

        private var progressFraction: Float = 0f
        private var bufferedFraction: Float = 0f
        private var dragging: Boolean = false

        private val density = context.resources.displayMetrics.density
        private val trackPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#40FFFFFF")
        }
        private val bufferedPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#6BFFFFFF")
        }
        private val activePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = accentColor
        }
        private val haloPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.argb(76, 225, 29, 72)
        }
        private val thumbPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE
            setShadowLayer(4f * density, 0f, 1f * density, Color.parseColor("#55000000"))
        }
        private val rect = RectF()

        fun setProgress(progress: Float, buffered: Float) {
            if (dragging) return
            progressFraction = progress.coerceIn(0f, 1f)
            bufferedFraction = buffered.coerceIn(0f, 1f)
            invalidate()
        }

        private fun horizontalInset(): Float = 10f * density

        private fun fractionForX(x: Float): Float {
            val inset = horizontalInset()
            val span = (width - inset * 2f).coerceAtLeast(1f)
            return ((x - inset) / span).coerceIn(0f, 1f)
        }

        override fun onTouchEvent(event: MotionEvent): Boolean {
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    parent?.requestDisallowInterceptTouchEvent(true)
                    dragging = true
                    progressFraction = fractionForX(event.x)
                    listener?.onScrubStart()
                    listener?.onScrubMove(progressFraction)
                    invalidate()
                    return true
                }
                MotionEvent.ACTION_MOVE -> {
                    if (!dragging) return false
                    progressFraction = fractionForX(event.x)
                    listener?.onScrubMove(progressFraction)
                    invalidate()
                    return true
                }
                MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                    if (!dragging) return false
                    dragging = false
                    progressFraction = fractionForX(event.x)
                    listener?.onScrubEnd(progressFraction)
                    invalidate()
                    return true
                }
            }
            return super.onTouchEvent(event)
        }

        override fun onDraw(canvas: Canvas) {
            val inset = horizontalInset()
            val usable = (width - inset * 2f).coerceAtLeast(1f)
            val cy = height * 0.5f
            val trackH = (if (dragging) 4.5f else 3f) * density
            val r = trackH * 0.5f

            // Background track
            rect.set(inset, cy - r, inset + usable, cy + r)
            canvas.drawRoundRect(rect, r, r, trackPaint)

            // Buffered bar
            if (bufferedFraction > 0.001f) {
                rect.set(inset, cy - r, inset + usable * bufferedFraction, cy + r)
                canvas.drawRoundRect(rect, r, r, bufferedPaint)
            }

            // Active progress bar
            val thumbX = inset + usable * progressFraction
            if (progressFraction > 0.001f) {
                rect.set(inset, cy - r, thumbX, cy + r)
                canvas.drawRoundRect(rect, r, r, activePaint)
            }

            // Thumb with subtle expanding glow while dragging
            if (dragging) {
                canvas.drawCircle(thumbX, cy, 12.5f * density, haloPaint)
            }
            val thumbRadius = (if (dragging) 7f else 5.2f) * density
            canvas.drawCircle(thumbX, cy, thumbRadius, thumbPaint)
        }
    }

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
