package com.shuati.app.ui

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.widget.Toast
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Download
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.ContextCompat
import com.shuati.app.data.Feedback
import com.shuati.app.data.QuizStore
import com.shuati.app.data.ShareCard
import com.shuati.app.data.ShareMetric
import com.shuati.app.data.ShareResolution
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

@Composable
fun ShareScreen() {
    val context = LocalContext.current
    val prefs = remember { context.getSharedPreferences("share", Context.MODE_PRIVATE) }
    var chosen by remember { mutableStateOf(ShareCard.loadMetrics(prefs)) }
    var resolution by remember { mutableStateOf(ShareCard.loadResolution(prefs)) }
    var saving by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val metrics = ShareMetric.entries.filter { it in chosen }
    val user = QuizStore.user
    val exams = QuizStore.exams
    val tiles = remember(chosen, user, exams) { ShareCard.tiles(metrics) }
    val preview = remember(tiles) { ShareCard.render(tiles, 540).asImageBitmap() }
    val onSurface = MaterialTheme.colorScheme.onSurface

    fun toggle(m: ShareMetric) {
        chosen = if (m in chosen) chosen - m else chosen + m
        prefs.edit().putString("metrics", chosen.joinToString(",") { it.name }).apply()
    }

    fun doSave() {
        saving = true
        val size = resolution.px
        scope.launch {
            val ok = withContext(Dispatchers.Default) { ShareCard.save(context, ShareCard.render(tiles, size)) }
            saving = false
            Toast.makeText(context, if (ok) "已保存到相册" else "保存失败，请检查存储权限", Toast.LENGTH_SHORT).show()
        }
    }

    val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        if (granted) doSave() else Toast.makeText(context, "需要存储权限才能保存图片", Toast.LENGTH_SHORT).show()
    }

    Column(Modifier.fillMaxSize()) {
        ScreenHeader("分享今日学习", back = true)
        Column(
            Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(bottom = 32.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            Image(preview, "分享图预览", Modifier.fillMaxWidth().aspectRatio(1f).clip(RoundedCornerShape(22.dp)))

            Column(Modifier.fillMaxWidth().glass(24.dp).padding(horizontal = 16.dp, vertical = 8.dp)) {
                Text("显示的数据", fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = onSurface.copy(alpha = 0.6f),
                    modifier = Modifier.padding(vertical = 8.dp))
                ShareMetric.entries.forEach { m ->
                    Row(Modifier.fillMaxWidth().clickable { toggle(m) }.padding(vertical = 2.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text(m.title, fontSize = 15.sp, color = onSurface, modifier = Modifier.weight(1f))
                        Switch(checked = m in chosen, onCheckedChange = { toggle(m) })
                    }
                }
                Text("第一项放大显示，其余自动排版。选择会被记住，下次可直接保存。", fontSize = 12.sp,
                    color = onSurface.copy(alpha = 0.5f), modifier = Modifier.padding(vertical = 8.dp))
            }

            Column(Modifier.fillMaxWidth().glass(24.dp).padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text("分辨率", fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = onSurface.copy(alpha = 0.6f))
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    ShareResolution.entries.forEach { r ->
                        val on = r == resolution
                        Box(
                            Modifier.weight(1f).clip(RoundedCornerShape(14.dp))
                                .background(if (on) C.Accent else onSurface.copy(alpha = 0.08f))
                                .clickable {
                                    resolution = r
                                    prefs.edit().putString("resolution", r.name).apply()
                                }
                                .padding(vertical = 10.dp),
                            contentAlignment = Alignment.Center
                        ) {
                            Text(r.title, fontSize = 14.sp, fontWeight = FontWeight.SemiBold, color = if (on) Color.White else onSurface)
                        }
                    }
                }
            }

            GlassButton(if (saving) "正在保存…" else "保存到相册", Icons.Rounded.Download, Modifier.fillMaxWidth()) {
                if (saving) return@GlassButton
                if (metrics.isEmpty()) {
                    Toast.makeText(context, "请至少选择一项数据", Toast.LENGTH_SHORT).show()
                    return@GlassButton
                }
                Feedback.tap()
                if (Build.VERSION.SDK_INT < 29 &&
                    ContextCompat.checkSelfPermission(context, Manifest.permission.WRITE_EXTERNAL_STORAGE) != PackageManager.PERMISSION_GRANTED
                ) permission.launch(Manifest.permission.WRITE_EXTERNAL_STORAGE)
                else doSave()
            }
        }
    }
}
