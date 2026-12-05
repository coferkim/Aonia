package com.aonia.platform

import android.content.Context
import android.net.Uri
import android.os.Handler
import android.os.Looper
import androidx.annotation.OptIn
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.PlaybackException
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DefaultDataSource
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.exoplayer.DefaultRenderersFactory
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.audio.AudioSink
import androidx.media3.exoplayer.audio.DefaultAudioSink
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

@OptIn(UnstableApi::class)
internal class AndroidFxPlayer(private val context: Context) :
    MethodChannel.MethodCallHandler,
    EventChannel.StreamHandler {

    companion object {
        private const val STATE_STOPPED = 0
        private const val STATE_PLAYING = 1
        private const val STATE_PAUSED = 2
        private const val STATE_COMPLETED = 3
        private const val OPEN_TIMEOUT_MS = 10_000L
        private const val TICK_INTERVAL_MS = 200L
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val fxProcessor = PortableFxAudioProcessor()
    private var exoPlayer: ExoPlayer? = null
    private var eventSink: EventChannel.EventSink? = null
    private var released = false

    private var desiredVolume = 1.0f
    private var desiredRate = 1.0f
    private var lastEmittedState = STATE_STOPPED
    private var lastEmittedPosition = -1L
    private var lastEmittedDuration = -1L

    private var playGeneration = 0L
    private var pendingPlayGen = 0L
    private var pendingPlayResult: MethodChannel.Result? = null
    private var pendingPlayTimeout: Runnable? = null

    private val ticker = object : Runnable {
        override fun run() {
            if (released) return
            emitSnapshot(force = false)
            val player = exoPlayer
            if (player != null && player.isPlaying) {
                mainHandler.postDelayed(this, TICK_INTERVAL_MS)
            }
        }
    }

    private val listener = object : Player.Listener {
        override fun onPlaybackStateChanged(playbackState: Int) {
            if (playbackState == Player.STATE_READY) {
                completePendingPlay(ok = true, error = null)
            }
            emitSnapshot(force = true)
            scheduleTicker()
        }

        override fun onIsPlayingChanged(isPlaying: Boolean) {
            if (isPlaying) {
                completePendingPlay(ok = true, error = null)
            }
            emitSnapshot(force = true)
            scheduleTicker()
        }

        override fun onPlayerError(error: PlaybackException) {
            val message = error.message ?: "无法播放音频源"
            completePendingPlay(ok = false, error = message)
            emitSnapshot(force = true)
        }
    }

    private fun ensurePlayer(): ExoPlayer {
        exoPlayer?.let { return it }
        val renderersFactory = object : DefaultRenderersFactory(context) {
            override fun buildAudioSink(
                context: Context,
                enableFloatOutput: Boolean,
                enableAudioTrackPlaybackParams: Boolean,
            ): AudioSink = DefaultAudioSink.Builder(context)
                .setEnableFloatOutput(enableFloatOutput)
                .setEnableAudioOutputPlaybackParameters(enableAudioTrackPlaybackParams)
                .setAudioProcessors(arrayOf(fxProcessor))
                .build()
        }
        val httpFactory = DefaultHttpDataSource.Factory()
            .setAllowCrossProtocolRedirects(true)
            .setConnectTimeoutMs(10_000)
            .setReadTimeoutMs(15_000)
        val dataSourceFactory = DefaultDataSource.Factory(context, httpFactory)
        val attributes = AudioAttributes.Builder()
            .setUsage(C.USAGE_MEDIA)
            .setContentType(C.AUDIO_CONTENT_TYPE_MUSIC)
            .build()
        return ExoPlayer.Builder(context, renderersFactory)
            .setMediaSourceFactory(DefaultMediaSourceFactory(dataSourceFactory))
            .build()
            .apply {
                setAudioAttributes(attributes, /* handleAudioFocus= */ false)
                setWakeMode(C.WAKE_MODE_NETWORK)
                volume = desiredVolume
                playbackParameters = PlaybackParameters(desiredRate)
                addListener(listener)
                exoPlayer = this
            }
    }

    private fun currentStateCode(player: ExoPlayer?): Int {
        if (player == null) return STATE_STOPPED
        return when (player.playbackState) {
            Player.STATE_ENDED -> STATE_COMPLETED
            Player.STATE_IDLE -> STATE_STOPPED
            Player.STATE_BUFFERING, Player.STATE_READY ->
                if (player.playWhenReady) STATE_PLAYING else STATE_PAUSED
            else -> STATE_STOPPED
        }
    }

    private fun emitSnapshot(force: Boolean) {
        val sink = eventSink ?: return
        val player = exoPlayer
        val state = currentStateCode(player)
        val positionMs = (player?.currentPosition ?: 0L).coerceAtLeast(0L)
        val rawDuration = player?.duration ?: C.TIME_UNSET
        val durationMs = if (rawDuration != C.TIME_UNSET && rawDuration > 0L) rawDuration else 0L
        if (!force &&
            state == lastEmittedState &&
            positionMs == lastEmittedPosition &&
            durationMs == lastEmittedDuration
        ) {
            return
        }
        lastEmittedState = state
        lastEmittedPosition = positionMs
        lastEmittedDuration = durationMs
        sink.success(
            mapOf(
                "state" to state,
                "positionMs" to positionMs,
                "durationMs" to durationMs,
            )
        )
    }

    private fun scheduleTicker() {
        mainHandler.removeCallbacks(ticker)
        val player = exoPlayer
        if (!released && player != null && player.isPlaying) {
            mainHandler.postDelayed(ticker, TICK_INTERVAL_MS)
        }
    }

    private fun completePendingPlay(ok: Boolean, error: String?) {
        val result = pendingPlayResult ?: return
        pendingPlayResult = null
        pendingPlayTimeout?.let { mainHandler.removeCallbacks(it) }
        pendingPlayTimeout = null
        if (ok) {
            result.success(0)
        } else {
            result.error("playback", error ?: "无法打开音频源", null)
        }
    }

    private fun cancelPendingPlayAsSuperseded() {
        val result = pendingPlayResult ?: return
        pendingPlayResult = null
        pendingPlayTimeout?.let { mainHandler.removeCallbacks(it) }
        pendingPlayTimeout = null
        result.success(1)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (released) {
            result.error("closed", "播放器已关闭", null)
            return
        }
        when (call.method) {
            "available" -> result.success(PortableFxAudioProcessor.nativeAvailable)
            "play" -> {
                val source = call.argument<String>("source").orEmpty()
                val isFile = call.argument<Boolean>("isFile") ?: false
                if (source.isBlank()) {
                    result.error("invalid", "空的音频源", null)
                    return
                }
                mainHandler.post {
                    if (released) {
                        result.error("closed", "播放器已关闭", null)
                        return@post
                    }
                    cancelPendingPlayAsSuperseded()
                    val gen = ++playGeneration
                    pendingPlayGen = gen
                    pendingPlayResult = result
                    val timeout = Runnable {
                        if (pendingPlayGen == gen && pendingPlayResult != null) {
                            completePendingPlay(ok = true, error = null)
                        }
                    }
                    pendingPlayTimeout = timeout
                    mainHandler.postDelayed(timeout, OPEN_TIMEOUT_MS)

                    try {
                        val player = ensurePlayer()
                        val uri = if (isFile) Uri.fromFile(File(source)) else Uri.parse(source)
                        player.setMediaItem(MediaItem.fromUri(uri))
                        player.volume = desiredVolume
                        player.playbackParameters = PlaybackParameters(desiredRate)
                        player.prepare()
                        player.playWhenReady = true
                        emitSnapshot(force = true)
                    } catch (error: Exception) {
                        completePendingPlay(ok = false, error = error.message ?: "无法打开音频源")
                    }
                }
            }
            "pause" -> mainHandler.post {
                exoPlayer?.pause()
                emitSnapshot(force = true)
                result.success(null)
            }
            "resume" -> mainHandler.post {
                exoPlayer?.play()
                emitSnapshot(force = true)
                scheduleTicker()
                result.success(null)
            }
            "stop" -> mainHandler.post {
                cancelPendingPlayAsSuperseded()
                exoPlayer?.let { player ->
                    player.stop()
                    player.clearMediaItems()
                }
                fxProcessor.resetEngine()
                emitSnapshot(force = true)
                result.success(null)
            }
            "seek" -> {
                val ms = (call.arguments as? Number)?.toLong()?.coerceAtLeast(0L) ?: 0L
                mainHandler.post {
                    exoPlayer?.seekTo(ms)
                    emitSnapshot(force = true)
                    result.success(null)
                }
            }
            "setVolume" -> {
                val v = (call.arguments as? Number)?.toFloat()?.coerceIn(0f, 1f) ?: 1f
                desiredVolume = v
                mainHandler.post {
                    exoPlayer?.volume = v
                    result.success(null)
                }
            }
            "setRate" -> {
                val rate = (call.arguments as? Number)?.toFloat()?.coerceIn(0.25f, 4.0f) ?: 1f
                desiredRate = rate
                mainHandler.post {
                    exoPlayer?.playbackParameters = PlaybackParameters(rate)
                    result.success(null)
                }
            }
            "setPreset" -> {
                val preset = call.argument<Int>("preset") ?: 0
                val intensity = (call.argument<Double>("intensity") ?: 1.0).toFloat()
                fxProcessor.setPreset(preset, intensity)
                result.success(null)
            }
            "position" -> mainHandler.post {
                val pos = (exoPlayer?.currentPosition ?: 0L).coerceAtLeast(0L)
                result.success(pos)
            }
            else -> result.notImplemented()
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        mainHandler.post {
            eventSink = events
            emitSnapshot(force = true)
            scheduleTicker()
        }
    }

    override fun onCancel(arguments: Any?) {
        mainHandler.post {
            eventSink = null
            mainHandler.removeCallbacks(ticker)
        }
    }

    fun release() {
        mainHandler.post {
            if (released) return@post
            released = true
            mainHandler.removeCallbacks(ticker)
            cancelPendingPlayAsSuperseded()
            eventSink = null
            exoPlayer?.let { player ->
                player.removeListener(listener)
                player.release()
            }
            exoPlayer = null
            fxProcessor.release()
        }
    }
}
