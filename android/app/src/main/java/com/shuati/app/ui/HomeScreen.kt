package com.shuati.app.ui

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.AddCircle
import androidx.compose.material.icons.rounded.Cancel
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.Checklist
import androidx.compose.material.icons.rounded.Download
import androidx.compose.material.icons.rounded.Edit
import androidx.compose.material.icons.rounded.GpsFixed
import androidx.compose.material.icons.rounded.HelpOutline
import androidx.compose.material.icons.rounded.Inbox
import androidx.compose.material.icons.rounded.LocalFireDepartment
import androidx.compose.material.icons.rounded.MenuBook
import androidx.compose.material.icons.rounded.Share
import androidx.compose.material.icons.rounded.Star
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.shuati.app.data.Feedback
import com.shuati.app.data.FormatHelp
import com.shuati.app.data.QuestionBank
import com.shuati.app.data.QuizStore
import kotlinx.coroutines.delay
import java.util.Calendar

// region 通用

@Composable
fun ScreenHeader(title: String, back: Boolean = false, large: Boolean = !back, actions: @Composable RowScope.() -> Unit = {}) {
    val nav = LocalNav.current
    Row(
        Modifier.fillMaxWidth().statusBarsPadding().padding(horizontal = 16.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        if (back) {
            CircleGlassButton(Icons.AutoMirrored.Rounded.ArrowBack) { Feedback.tap(); nav.pop() }
            Spacer(Modifier.width(12.dp))
        }
        Text(
            title,
            fontSize = if (large) 32.sp else 19.sp,
            fontWeight = if (large) FontWeight.Black else FontWeight.Bold,
            maxLines = 1, overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f)
        )
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically, content = actions)
    }
}

/** 列表项依次弹入的动画 */
@Composable
fun Modifier.appear(index: Int = 0): Modifier {
    var shown by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        delay(40L * index.coerceAtMost(10))
        shown = true
    }
    val p by animateFloatAsState(if (shown) 1f else 0f, spring(dampingRatio = 0.75f, stiffness = 260f), label = "appear")
    return graphicsLayer {
        alpha = p.coerceIn(0f, 1f)
        translationY = (1f - p) * 60f
        scaleX = 0.96f + 0.04f * p
        scaleY = 0.96f + 0.04f * p
    }
}

@Composable
fun rememberImporter(): () -> Unit {
    val launcher = rememberLauncherForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { uris ->
        if (uris.isNotEmpty()) QuizStore.importUris(uris)
    }
    return { launcher.launch(arrayOf("*/*")) }
}

// endregion

@Composable
fun HomeScreen() {
    val nav = LocalNav.current
    val doImport = rememberImporter()
    val banks = QuizStore.banks
    Column(Modifier.fillMaxSize()) {
        ScreenHeader("刷题") {
            CircleGlassButton(Icons.Rounded.Share) { Feedback.tap(); nav.push(Screen.Share) }
            CircleGlassButton(Icons.Rounded.HelpOutline) { Feedback.tap(); nav.push(Screen.Format) }
            CircleGlassButton(Icons.Rounded.Download) { Feedback.tap(); doImport() }
        }
        LazyColumn(
            contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 4.dp, bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            item { Dashboard(Modifier.appear(0)) }
            item { MemoryLink() }
            item { DailyReviewLink() }
            item {
                Row(Modifier.fillMaxWidth().padding(top = 6.dp, start = 4.dp, end = 4.dp), verticalAlignment = Alignment.Bottom) {
                    Text("我的题库", fontSize = 22.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                    Text("${banks.size} 个 · ${QuizStore.totalQuestions} 题", fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f))
                }
            }
            if (banks.isEmpty()) {
                item { EmptyBanks(doImport, Modifier.appear(1)) }
            } else {
                itemsIndexed(banks, key = { _, b -> b.id }) { i, b ->
                    BankCard(b, Modifier.appear(i + 1)) { Feedback.tap(); nav.push(Screen.Bank(b.id)) }
                }
                item {
                    GlassButton("导入新题库", Icons.Rounded.AddCircle, Modifier.fillMaxWidth()) { Feedback.tap(); doImport() }
                }
            }
        }
    }
}

@Composable
private fun Dashboard(modifier: Modifier = Modifier) {
    val acc = QuizStore.overallAccuracy
    val streak = QuizStore.streakDays
    Column(modifier.fillMaxWidth().glass(30.dp).padding(18.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(104.dp), contentAlignment = Alignment.Center) {
                Ring(acc, Modifier.fillMaxSize(), 12.dp)
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    Text("${(acc * 100).toInt()}%", fontSize = 25.sp, fontWeight = FontWeight.Black)
                    Text("正确率", fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f))
                }
            }
            Spacer(Modifier.width(18.dp))
            Column(Modifier.weight(1f)) {
                Text(greeting(), fontSize = 18.sp, fontWeight = FontWeight.Bold)
                Spacer(Modifier.height(6.dp))
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Rounded.LocalFireDepartment, null, tint = Color(0xFFFF8A3D), modifier = Modifier.size(18.dp))
                    Spacer(Modifier.width(4.dp))
                    Text(
                        if (streak > 0) "已连续学习 $streak 天" else "今天开始打卡吧",
                        fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.65f)
                    )
                }
                Spacer(Modifier.height(10.dp))
                WeekBars(QuizStore.lastSevenDays())
            }
        }
        Spacer(Modifier.height(16.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            StatPill("${QuizStore.todayCount}", "今日做题", Icons.Rounded.Edit, C.Accent, Modifier.weight(1f))
            StatPill("${QuizStore.wrongCount}", "错题", Icons.Rounded.Cancel, C.Wrong, Modifier.weight(1f))
            StatPill("${QuizStore.favoriteCount}", "收藏", Icons.Rounded.Star, C.Gold, Modifier.weight(1f))
        }
        Spacer(Modifier.height(10.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            DurationPill(QuizStore.todayStudyMinutes.toDouble(), "今日时长", C.Accent, Modifier.weight(1f))
            DurationPill(QuizStore.totalStudyMinutes.toDouble(), "总计时长", C.Accent.copy(alpha = 0.8f), Modifier.weight(1f))
        }
        ReportLink()
    }
}

@Composable
private fun WeekBars(data: List<Pair<String, Int>>) {
    val max = (data.maxOfOrNull { it.second } ?: 1).coerceAtLeast(1)
    Row(horizontalArrangement = Arrangement.spacedBy(7.dp), verticalAlignment = Alignment.Bottom) {
        data.forEachIndexed { i, (label, v) ->
            val h by animateFloatAsState(v.toFloat() / max, spring(dampingRatio = 0.6f), label = "bar")
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Box(
                    Modifier.width(10.dp).height((4 + 26 * h).dp).clip(CircleShape)
                        .background(if (i == data.size - 1) C.Hero else Brush.linearGradient(listOf(C.Accent.copy(alpha = 0.35f), C.Accent.copy(alpha = 0.35f))))
                )
                Text(label, fontSize = 9.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.5f))
            }
        }
    }
}

private fun greeting(): String = when (Calendar.getInstance().get(Calendar.HOUR_OF_DAY)) {
    in 5..10 -> "早上好，开始刷题吧 ☀️"
    in 11..13 -> "中午好，来几道题 🍵"
    in 14..18 -> "下午好，保持专注 ✨"
    else -> "晚上好，今天也很棒 🌙"
}

@Composable
private fun BankCard(bank: QuestionBank, modifier: Modifier = Modifier, onClick: () -> Unit) {
    val s = QuizStore.stats(bank.id)
    val dim = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f)
    Column(modifier.fillMaxWidth().bounceClick { onClick() }.glass(26.dp).padding(18.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Box(
                Modifier.size(52.dp).clip(RoundedCornerShape(16.dp)).background(C.Hero),
                contentAlignment = Alignment.Center
            ) { Icon(Icons.Rounded.MenuBook, null, tint = Color.White, modifier = Modifier.size(26.dp)) }
            Spacer(Modifier.width(14.dp))
            Column(Modifier.weight(1f)) {
                Text(bank.title, fontWeight = FontWeight.Bold, fontSize = 17.sp, maxLines = 2, overflow = TextOverflow.Ellipsis)
                Text(bank.subtitle ?: "共 ${bank.questions.size} 道题", fontSize = 12.sp, color = dim, maxLines = 1)
            }
            Icon(Icons.Rounded.ChevronRight, null, tint = dim)
        }
        Spacer(Modifier.height(14.dp))
        GradientBar(s.progress)
        Spacer(Modifier.height(12.dp))
        Row {
            Meta(Icons.Rounded.Checklist, "${s.answered}/${s.total}", dim)
            Spacer(Modifier.weight(1f))
            Meta(Icons.Rounded.GpsFixed, "${(s.accuracy * 100).toInt()}%", dim)
            Spacer(Modifier.weight(1f))
            Meta(Icons.Rounded.Cancel, "${s.wrongBook}", if (s.wrongBook > 0) C.Wrong else dim)
        }
    }
}

@Composable
private fun Meta(icon: androidx.compose.ui.graphics.vector.ImageVector, text: String, color: Color) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Icon(icon, null, tint = color, modifier = Modifier.size(15.dp))
        Spacer(Modifier.width(4.dp))
        Text(text, fontSize = 12.sp, color = color, fontWeight = FontWeight.Medium)
    }
}

@Composable
private fun EmptyBanks(doImport: () -> Unit, modifier: Modifier = Modifier) {
    val nav = LocalNav.current
    Column(modifier.fillMaxWidth().glass(30.dp).padding(30.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        Icon(Icons.Rounded.Inbox, null, tint = C.Violet, modifier = Modifier.size(56.dp))
        Spacer(Modifier.height(12.dp))
        Text("还没有题库", fontSize = 19.sp, fontWeight = FontWeight.Bold)
        Spacer(Modifier.height(6.dp))
        Text(
            "导入 .zip 题库压缩包即可开始刷题，\n也可以在文件管理器或微信中用本应用打开。",
            fontSize = 14.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f),
            textAlign = androidx.compose.ui.text.style.TextAlign.Center
        )
        Spacer(Modifier.height(16.dp))
        GlassButton("导入题库", Icons.Rounded.Download, prominent = true) { doImport() }
        Spacer(Modifier.height(8.dp))
        Text("题库格式说明", fontSize = 13.sp, color = C.Accent, modifier = Modifier.bounceClick { nav.push(Screen.Format) }.padding(6.dp))
    }
}

@Composable
fun FormatScreen() {
    Column(Modifier.fillMaxSize()) {
        ScreenHeader("题库格式", back = true)
        Column(
            Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(bottom = 40.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            MarkdownText(FormatHelp.TEXT, Modifier.glass(24.dp).padding(18.dp))
            SelectionContainer {
                Text(
                    FormatHelp.EXAMPLE, fontFamily = FontFamily.Monospace, fontSize = 12.sp,
                    modifier = Modifier.fillMaxWidth().glass(18.dp).padding(14.dp)
                )
            }
        }
    }
}
