package com.shuati.app.ui

import android.annotation.SuppressLint
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.webkit.JavascriptInterface
import android.webkit.WebResourceRequest
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import org.json.JSONArray
import org.json.JSONObject

/**
 * AI 回复富文本：Markdown + 表格 + 代码块 + LaTeX 公式。
 * 渲染页面与 iOS 共用（仓库根目录 web/，打包为 assets）。
 */
@Composable
fun RichText(text: String, modifier: Modifier = Modifier, streaming: Boolean = false, fontSize: Int = 16) {
    val dark = MaterialTheme.colorScheme.background.luminance() < 0.5f
    var heightPx by remember { mutableIntStateOf(1) }
    val holder = remember { RichTextHolder { h -> heightPx = h } }
    AndroidView(
        factory = { ctx -> holder.create(ctx) },
        update = { holder.update(text, streaming, fontSize, dark) },
        onRelease = { holder.destroy() },
        modifier = modifier.fillMaxWidth().height(maxOf(heightPx, 1).dp)
    )
}

private class RichTextHolder(private val onHeight: (Int) -> Unit) {
    private val main = Handler(Looper.getMainLooper())
    private var web: WebView? = null
    private var ready = false
    private var pending: Pair<String, String>? = null
    private var lastSent: Pair<String, String>? = null
    private var scheduled = false
    private var lastFlush = 0L

    @SuppressLint("SetJavaScriptEnabled")
    fun create(ctx: Context): WebView {
        val wv = WebView(ctx)
        wv.setBackgroundColor(Color.TRANSPARENT)
        wv.isVerticalScrollBarEnabled = false
        wv.isHorizontalScrollBarEnabled = false
        wv.overScrollMode = WebView.OVER_SCROLL_NEVER
        wv.settings.apply {
            javaScriptEnabled = true
            allowFileAccess = true
            domStorageEnabled = false
            textZoom = 100
            cacheMode = WebSettings.LOAD_NO_CACHE
            if (Build.VERSION.SDK_INT in 29..32) {
                @Suppress("DEPRECATION")
                forceDark = WebSettings.FORCE_DARK_OFF
            }
        }
        wv.addJavascriptInterface(Bridge(), "NativeBridge")
        wv.webViewClient = object : WebViewClient() {
            override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
                val u = request.url
                if (u.scheme == "http" || u.scheme == "https") {
                    openLink(view.context, u.toString())
                    return true
                }
                return false
            }
        }
        wv.loadUrl("file:///android_asset/render.html")
        web = wv
        return wv
    }

    fun update(text: String, streaming: Boolean, fontSize: Int, dark: Boolean) {
        val opts = "{\"dark\":$dark,\"fontSize\":$fontSize,\"streaming\":$streaming}"
        if (lastSent?.first == text && lastSent?.second == opts) return
        pending = text to opts
        if (!ready) return
        // 流式输出时限流，避免每个字都重新排版
        val wait = (if (streaming) 80L else 0L) - (SystemClock.uptimeMillis() - lastFlush)
        if (wait <= 0) {
            flush()
        } else if (!scheduled) {
            scheduled = true
            main.postDelayed({ scheduled = false; flush() }, wait)
        }
    }

    private fun flush() {
        val p = pending ?: return
        val wv = web ?: return
        if (!ready) return
        pending = null
        lastSent = p
        lastFlush = SystemClock.uptimeMillis()
        val arg = JSONArray().put(p.first).toString()
        wv.evaluateJavascript("window.setContent($arg[0], ${p.second});", null)
    }

    fun destroy() {
        main.removeCallbacksAndMessages(null)
        web?.apply {
            removeJavascriptInterface("NativeBridge")
            stopLoading()
            destroy()
        }
        web = null
    }

    private fun openLink(ctx: Context, url: String) {
        runCatching {
            ctx.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }
    }

    private inner class Bridge {
        @JavascriptInterface
        fun post(json: String) {
            val o = runCatching { JSONObject(json) }.getOrNull() ?: return
            main.post {
                when (o.optString("type")) {
                    "ready" -> {
                        ready = true
                        if (pending == null) pending = lastSent
                        flush()
                    }
                    "height" -> onHeight(o.optDouble("value", 1.0).toInt())
                    "link" -> web?.let { openLink(it.context, o.optString("url")) }
                    "copy" -> web?.let {
                        val cm = it.context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                        cm.setPrimaryClip(ClipData.newPlainText("code", o.optString("text")))
                    }
                }
            }
        }
    }
}
