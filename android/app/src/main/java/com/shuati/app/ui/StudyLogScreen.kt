package com.shuati.app.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.shuati.app.data.QuizStore
import com.shuati.app.data.StudyClock
import com.shuati.app.data.StudyLogEntry
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

@Composable
internal fun TrackStudyTime(clock: StudyClock, index: Int, visible: Boolean) {
    val top = LocalNav.current.top
    val active = visible && when (top) {
        is Screen.Quiz -> top.session.clock === clock
        is Screen.ExamRun -> top.session.clock === clock
        else -> false
    }
    DisposableEffect(clock, index, active) {
        clock.show(index, active)
        onDispose { clock.show(index, false) }
    }
}

@Composable
fun StudyLogScreen() {
    var filter by remember { mutableIntStateOf(0) }
    var query by remember { mutableStateOf("") }
    var confirm by remember { mutableStateOf(false) }
    val log = QuizStore.user.studyLog
    val formatter = remember { SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.CHINA) }
    val visible = remember(log, filter, query) {
        val term = query.trim()
        log.filter { row ->
            val matches = when (filter) {
                1 -> row.result == "right"
                2 -> row.result == "wrong"
                3 -> row.asked
                else -> true
            }
            matches && (term.isEmpty() || listOf(row.bank, row.key, row.stem, row.choice).any { it.contains(term, true) })
        }.sortedByDescending { it.lastActivity }
    }

    Column(Modifier.fillMaxSize().navigationBarsPadding()) {
        ScreenHeader("使用日志", back = true)
        OutlinedTextField(query, { query = it }, Modifier.fillMaxWidth().padding(horizontal = 16.dp),
            placeholder = { Text("搜索题库、题号、题干或所选答案") }, singleLine = true)
        Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp), horizontalArrangement = Arrangement.SpaceBetween) {
            listOf("全部", "答对", "答错", "问过 AI").forEachIndexed { i, title ->
                FilterChip(selected = filter == i, onClick = { filter = i }, label = { Text(title) })
            }
        }
        Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp), horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = androidx.compose.ui.Alignment.CenterVertically) {
            Text("${visible.size} 条 · 按最近活动排序", fontSize = 13.sp)
            TextButton({ confirm = true }, enabled = log.isNotEmpty()) { Text("清空日志") }
        }
        LazyColumn(modifier = Modifier.weight(1f), contentPadding = PaddingValues(16.dp, 4.dp, 16.dp, 24.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)) {
            if (visible.isEmpty()) item {
                Text(if (log.isEmpty()) "开始练习后，每次作答都会记录在这里。" else "没有符合条件的记录")
            }
            items(visible) { row -> StudyRow(row, formatter) }
            item {
                Text("保留最近 5,000 条。思考时长累计前台看题时间；自评题计至查看答案，考试计至最后一次选择。仅记录 AI 操作，不记录追问原文。", fontSize = 13.sp)
            }
        }
    }
    if (confirm) AlertDialog(
        onDismissRequest = { confirm = false },
        title = { Text("清空全部使用日志？") },
        text = { Text("不会清除做题统计、错题或收藏。") },
        confirmButton = { TextButton({ QuizStore.clearStudyLog(); confirm = false }) { Text("清空", color = C.Wrong) } },
        dismissButton = { TextButton({ confirm = false }) { Text("取消") } }
    )
}

@Composable
private fun StudyRow(row: StudyLogEntry, formatter: SimpleDateFormat) {
    var open by remember(row.id) { mutableStateOf(false) }
    val muted = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.7f)
    val wrong = row.attempts - row.correctCount
    val (title, color) = when (row.result) {
        "right" -> "第 ${row.correctCount} 次答对" to C.Correct
        "wrong" -> "第 $wrong 次答错" to C.Wrong
        "skip" -> "未作答" to C.Violet
        "ai" -> "单题讲解" to C.Violet
        else -> "查看答案" to C.Violet
    }
    Column(Modifier.fillMaxWidth().glass(20.dp).clickable { open = !open }.padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Text(formatter.format(Date(row.at)) + " · " + row.mode, color = muted, fontSize = 12.sp)
        Text(row.stem, fontWeight = FontWeight.Bold, maxLines = if (open) Int.MAX_VALUE else 2)
        Text(row.bank + if (open) " · " + row.key else "", fontSize = 13.sp, color = muted)
        Text(title, color = color, fontWeight = FontWeight.Bold)
        if (row.choice.isNotEmpty()) Text("我的答案：" + row.choice, maxLines = if (open) Int.MAX_VALUE else 2)
        val ai = if (row.asked) "已提问 AI" else if (row.ai.isEmpty()) "未提问 AI" else "仅查看 AI 缓存"
        val time = if (row.result == "ai") "" else String.format(Locale.CHINA, "思考 %.1f 秒 · ", row.durationMs / 1000.0)
        Text(time + ai + if (open) "  ▴" else "  ▾", color = muted, fontSize = 13.sp)
        if (open) {
            if (row.expected.isNotEmpty()) Text("参考答案：" + row.expected)
            Text("累计 ${row.attempts} 次 · 答对 ${row.correctCount} 次 · 答错 $wrong 次")
            row.ai.forEach { event ->
                val label = when (event.kind) {
                    "cache" -> "查看 AI 缓存"
                    "retry" -> "重新生成"
                    "follow" -> "继续追问"
                    else -> "请求 AI 讲解"
                }
                Text(formatter.format(Date(event.at)) + "  " + label, color = muted, fontSize = 13.sp)
            }
        }
    }
}
