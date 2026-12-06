package com.aonia.aonia

import android.annotation.SuppressLint
import android.app.Activity
import android.app.Dialog
import android.graphics.Color
import android.net.Uri
import android.util.TypedValue
import android.view.Gravity
import android.view.ViewGroup
import android.view.Window
import android.webkit.CookieManager
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import io.flutter.plugin.common.MethodChannel

class SecurityVerify(private val activity: Activity) {
    private var activeDialog: Dialog? = null
    private var activeWebView: WebView? = null
    private var pendingResult: MethodChannel.Result? = null

    private fun allowedUrl(raw: String): Boolean {
        val uri = Uri.parse(raw)
        if (uri.scheme != "https") return false
        val host = uri.host?.lowercase().orEmpty()
        if (host.isEmpty()) return false
        val allowed = listOf("music.163.com", "163.com", "126.net", "127.net", "163yun.com", "yidun.com")
        return allowed.any { host == it || host.endsWith(".$it") }
    }

    private fun dp(value: Int): Int = TypedValue.applyDimension(
        TypedValue.COMPLEX_UNIT_DIP,
        value.toFloat(),
        activity.resources.displayMetrics
    ).toInt()

    @SuppressLint("SetJavaScriptEnabled")
    fun open(url: String, title: String, cookies: Map<String, String>, result: MethodChannel.Result) {
        if (!allowedUrl(url)) {
            result.error("invalid", "仅支持在安全验证窗口打开网易云官方验证页面", null)
            return
        }
        dismiss(completed = false)
        pendingResult = result

        activity.runOnUiThread {
            try {
                val cookieManager = CookieManager.getInstance()
                cookieManager.setAcceptCookie(true)
                for ((k, v) in cookies) {
                    if (k.isNotBlank()) {
                        cookieManager.setCookie("https://music.163.com", "$k=$v; Path=/; Domain=.music.163.com")
                    }
                }
                cookieManager.flush()

                val dialog = Dialog(activity)
                dialog.requestWindowFeature(Window.FEATURE_NO_TITLE)
                dialog.setCancelable(true)

                val root = LinearLayout(activity).apply {
                    orientation = LinearLayout.VERTICAL
                    setBackgroundColor(Color.WHITE)
                }

                val bar = LinearLayout(activity).apply {
                    orientation = LinearLayout.HORIZONTAL
                    gravity = Gravity.CENTER_VERTICAL
                    setPadding(dp(14), dp(8), dp(10), dp(8))
                    setBackgroundColor(Color.parseColor("#F5F6F8"))
                }

                val heading = TextView(activity).apply {
                    text = title.ifBlank { "网易云安全验证" }
                    textSize = 16f
                    setTextColor(Color.parseColor("#1A1D24"))
                    layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
                }

                val doneBtn = Button(activity).apply {
                    text = "已完成"
                    setOnClickListener { dismiss(completed = true) }
                }

                bar.addView(heading)
                bar.addView(doneBtn)

                val webView = WebView(activity).apply {
                    settings.javaScriptEnabled = true
                    settings.domStorageEnabled = true
                    settings.useWideViewPort = true
                    settings.loadWithOverviewMode = true
                    cookieManager.setAcceptThirdPartyCookies(this, true)
                    webViewClient = object : WebViewClient() {
                        override fun shouldOverrideUrlLoading(view: WebView?, request: WebResourceRequest?): Boolean {
                            val target = request?.url?.toString().orEmpty()
                            return !allowedUrl(target)
                        }
                    }
                    layoutParams = LinearLayout.LayoutParams(
                        ViewGroup.LayoutParams.MATCH_PARENT,
                        0,
                        1f
                    )
                }

                root.addView(bar)
                root.addView(webView)
                dialog.setContentView(root)
                dialog.window?.setLayout(
                    ViewGroup.LayoutParams.MATCH_PARENT,
                    ViewGroup.LayoutParams.MATCH_PARENT
                )
                dialog.setOnDismissListener {
                    val reply = pendingResult
                    pendingResult = null
                    activeWebView?.destroy()
                    activeWebView = null
                    activeDialog = null
                    reply?.success(true)
                }

                activeDialog = dialog
                activeWebView = webView
                dialog.show()
                webView.loadUrl(url)
            } catch (e: Exception) {
                val reply = pendingResult
                pendingResult = null
                reply?.error("webview", "无法打开安全验证页面", null)
            }
        }
    }

    fun dismiss(completed: Boolean = false) {
        val reply = pendingResult
        pendingResult = null
        val dialog = activeDialog
        activeDialog = null
        val webView = activeWebView
        activeWebView = null
        activity.runOnUiThread {
            webView?.destroy()
            dialog?.setOnDismissListener(null)
            if (dialog?.isShowing == true) dialog.dismiss()
        }
        reply?.success(completed)
    }
}
