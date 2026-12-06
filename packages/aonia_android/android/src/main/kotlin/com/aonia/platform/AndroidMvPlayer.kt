package com.aonia.platform

import android.app.Activity
import android.app.Dialog
import android.graphics.Color
import android.net.Uri
import android.view.Gravity
import android.view.ViewGroup
import android.view.Window
import android.widget.FrameLayout
import android.widget.MediaController
import android.widget.TextView
import android.widget.VideoView
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

internal class AndroidMvPlayer : MethodChannel.MethodCallHandler {
    private var activity: Activity? = null
    private var dialog: Dialog? = null
    private var videoView: VideoView? = null

    fun setActivity(current: Activity?) {
        if (current == null) dismiss()
        activity = current
    }

    fun release() {
        dismiss()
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

    private fun dismiss() {
        videoView?.stopPlayback()
        videoView = null
        dialog?.dismiss()
        dialog = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "open", "setError" -> result.success(true)
            "close" -> {
                dismiss()
                result.success(null)
            }
            "load", "setStream" -> {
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
                val title = call.argument<String>("title") ?: "MV"
                hostActivity.runOnUiThread {
                    openDialog(hostActivity, title, url)
                    result.success(true)
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun openDialog(host: Activity, title: String, url: String) {
        dismiss()
        val root = FrameLayout(host).apply {
            setBackgroundColor(Color.parseColor("#0B0C10"))
            layoutParams = ViewGroup.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT,
            )
        }
        val player = VideoView(host).apply {
            layoutParams = FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT,
                Gravity.CENTER,
            )
        }
        val controller = MediaController(host)
        controller.setAnchorView(player)
        player.setMediaController(controller)
        player.setVideoURI(Uri.parse(url), mapOf("Referer" to "https://music.163.com/"))
        player.setOnPreparedListener { player.start() }
        root.addView(player)

        val closeButton = TextView(host).apply {
            text = "关闭  ·  $title"
            setTextColor(Color.WHITE)
            textSize = 14f
            setPadding(36, 22, 36, 22)
            setBackgroundColor(Color.parseColor("#880B0C10"))
            layoutParams = FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
                Gravity.TOP or Gravity.START,
            )
            setOnClickListener { dismiss() }
        }
        root.addView(closeButton)

        val modal = Dialog(host, android.R.style.Theme_Black_NoTitleBar_Fullscreen).apply {
            requestWindowFeature(Window.FEATURE_NO_TITLE)
            setContentView(root)
            setOnDismissListener {
                videoView?.stopPlayback()
                videoView = null
                dialog = null
            }
        }
        videoView = player
        dialog = modal
        modal.show()
    }
}
