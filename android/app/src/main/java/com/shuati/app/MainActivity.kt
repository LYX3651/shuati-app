package com.shuati.app

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import com.shuati.app.data.Feedback
import com.shuati.app.data.QuizStore
import com.shuati.app.data.Settings
import com.shuati.app.ui.AppRoot
import com.shuati.app.ui.ShuatiTheme
import com.shuati.app.ui.OpeningAnimation
import androidx.compose.foundation.layout.Box

class MainActivity : ComponentActivity() {
    private companion object { var launched = false }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        preferHighRefreshRate()
        Settings.init(this)
        QuizStore.init(this)
        Feedback.init(this)
        if (savedInstanceState == null) handleIntent(intent)
        val coldStart = !launched && savedInstanceState == null
        launched = true
        setContent {
            ShuatiTheme {
                Box {
                    AppRoot()
                    if (coldStart) OpeningAnimation()
                }
            }
        }
    }

    /** 高刷屏：选择分辨率相同、刷新率最高的显示模式（部分系统默认把应用限制在 60Hz） */
    private fun preferHighRefreshRate() {
        runCatching {
            val d = if (Build.VERSION.SDK_INT >= 30) display else {
                @Suppress("DEPRECATION")
                windowManager.defaultDisplay
            }
            d ?: return
            val cur = d.mode
            val best = d.supportedModes
                .filter { it.physicalWidth == cur.physicalWidth && it.physicalHeight == cur.physicalHeight }
                .maxByOrNull { it.refreshRate } ?: return
            if (best.refreshRate > cur.refreshRate + 1f || best.modeId != cur.modeId) {
                window.attributes = window.attributes.apply { preferredDisplayModeId = best.modeId }
            }
        }
    }

    override fun onResume() {
        super.onResume()
        com.shuati.app.data.StudyTime.resume()
    }

    override fun onPause() {
        com.shuati.app.data.StudyTime.pause()
        super.onPause()
        QuizStore.flushSave()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handleIntent(intent)
    }

    private fun handleIntent(intent: Intent?) {
        intent ?: return
        val uris = mutableListOf<Uri>()
        when (intent.action) {
            Intent.ACTION_VIEW -> intent.data?.let { uris += it }
            Intent.ACTION_SEND -> {
                val u: Uri? = if (Build.VERSION.SDK_INT >= 33) intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
                else @Suppress("DEPRECATION") intent.getParcelableExtra(Intent.EXTRA_STREAM)
                u?.let { uris += it }
            }
            Intent.ACTION_SEND_MULTIPLE -> {
                val list: List<Uri>? = if (Build.VERSION.SDK_INT >= 33) intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java)
                else @Suppress("DEPRECATION") intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM)
                list?.let { uris += it }
            }
        }
        if (uris.isNotEmpty()) QuizStore.importUris(uris)
    }
}
