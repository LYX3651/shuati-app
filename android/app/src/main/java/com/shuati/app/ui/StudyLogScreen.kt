package com.shuati.app.ui

import androidx.compose.animation.animateContentSize
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.shuati.app.data.Feedback
import com.shuati.app.data.QuizStore
import com.shuati.app.data.StudyClock
import com.shuati.app.data.StudyTimer
import com.shuati.app.data.StudyLogEntry
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale
import kotlin.math.roundToInt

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
    DisposableEffect(clock, active) {
        StudyTimer.set(clock, active)
        onDispose { StudyTimer.set(clock, false) }
    }
}

private enum class HistoryFilter(val label: String) {
    ALL("全部"), RIGHT("答对"), WRONG("答错"), ASKED("问过 AI");

    fun includes(row: StudyLogEntry) = when (this) {
        ALL -> true
        RIGHT -> row.result == "right"
        WRONG -> row.result == "wrong"
        ASKED -> row.asked
    }
}

private class LogSnapshot(log: List<StudyLogEntry>) {
    val right = log.count { it.result == "right" }
    val wrong = log.count { it.result == "wrong" }
    val graded = right + wrong
    val ratio = right.toFloat() / graded.coerceAtLeast(1)
    val requests = log.sumOf { row -> row.ai.count { it.kind != "cache" } }
    val duration = log.sumOf { it.durationMs.coerceAtLeast(0L) }

    private fun format(pattern: String) = SimpleDateFormat(pattern, Locale.CHINA)
    val clock = format("HH:mm:ss")
    val full = format("yyyy-MM-dd HH:mm:ss")
    private val date = format("yyyy-MM-dd")
    private val monthDay = format("M月d日 EEE")
    private val yearDay = format("yyyy年M月d日")
    private val today = date.format(Date())
    private val yesterday = date.format(Calendar.getInstance().apply { add(Calendar.DATE, -1) }.time)

    private val days = log.sortedByDescending { it.lastActivity }.groupBy { date.format(Date(it.lastActivity)) }
    fun heading(key: String, first: StudyLogEntry): String = when (key) {
        today -> "今天"
        yesterday -> "昨天"
        else -> (if (key.take(4) == today.take(4)) monthDay else yearDay).format(Date(first.lastActivity))
    }

    fun visible(filter: HistoryFilter, query: String): Map<String, List<StudyLogEntry>> {
        val term = query.trim()
        if (filter == HistoryFilter.ALL && term.isEmpty()) return days
        return days.mapValues { (_, rows) ->
            rows.filter { row ->
                filter.includes(row) && (term.isEmpty() ||
                    listOf(row.bank, row.key, row.stem, row.choice, row.expected).any { it.contains(term, true) })
            }
        }.filterValues { it.isNotEmpty() }
    }
}

internal fun durationText(ms: Long): String {
    val seconds = ms.coerceAtLeast(0) / 1000
    return when {
        seconds >= 3600 -> "${seconds / 3600}小时${seconds % 3600 / 60}分"
        seconds >= 60 -> "${seconds / 60}分${seconds % 60}秒"
        else -> String.format(Locale.CHINA, "%.1f 秒", ms.coerceAtLeast(0) / 1000.0)
    }
}

private val muted: Color @Composable get() = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.7f)

@Composable
fun StudyLogScreen() {
    // The aurora is drawn directly, without a Material Surface to supply its content color.
    CompositionLocalProvider(LocalContentColor provides MaterialTheme.colorScheme.onSurface) {
        StudyLogContent()
    }
}

@Composable
private fun StudyLogContent() {
    var filter by rememberSaveable { mutableStateOf(HistoryFilter.ALL) }
    var query by rememberSaveable { mutableStateOf("") }
    var menu by remember { mutableStateOf(false) }
    var info by remember { mutableStateOf(false) }
    var confirm by remember { mutableStateOf(false) }
    val log = QuizStore.user.studyLog
    val snapshot = remember(log) { LogSnapshot(log) }
    val visible = remember(snapshot, filter, query) { snapshot.visible(filter, query) }
    val reset = { filter = HistoryFilter.ALL; query = "" }

    Column(Modifier.fillMaxSize().navigationBarsPadding().imePadding(), horizontalAlignment = Alignment.CenterHorizontally) {
        ScreenHeader("使用日志", back = true) {
            Box {
                CircleGlassButton(Icons.Rounded.MoreHoriz, Modifier.semantics { contentDescription = "日志选项" }) {
                    Feedback.tap()
                    menu = true
                }
                DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                    DropdownMenuItem(text = { Text("记录说明") }, leadingIcon = { Icon(Icons.Rounded.Info, null) },
                        onClick = { menu = false; info = true })
                    DropdownMenuItem(text = { Text("清空日志") }, leadingIcon = { Icon(Icons.Rounded.Delete, null) },
                        enabled = log.isNotEmpty(), onClick = { menu = false; confirm = true })
                }
            }
        }
        LazyColumn(Modifier.widthIn(max = 720.dp).fillMaxWidth().weight(1f),
            contentPadding = PaddingValues(16.dp, 8.dp, 16.dp, 32.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)) {
            if (log.isNotEmpty()) {
                item { LogOverview(snapshot) }
                item { DailyReviewLink() }
                item { LogSearch(query) { query = it } }
                item { FilterBar(filter) { filter = it } }
            }
            if (visible.isEmpty()) item { LogPlaceholder(log.isEmpty(), reset) }
            visible.forEach { (date, rows) ->
                item(key = "day:$date") {
                    Row(Modifier.fillMaxWidth().padding(start = 4.dp, end = 4.dp, top = 5.dp),
                        verticalAlignment = Alignment.CenterVertically) {
                        Text(snapshot.heading(date, rows.first()), Modifier.weight(1f), fontSize = 17.sp, fontWeight = FontWeight.Bold)
                        Text("${rows.size} 条记录", color = muted, fontSize = 14.sp)
                    }
                }
                items(rows, key = { "entry:${it.id}" }) { row -> StudyRow(row, snapshot) }
            }
        }
    }
    if (info) AlertDialog(
        onDismissRequest = { info = false }, title = { Text("记录说明") },
        text = { Text("保留最近 5,000 条，按最近活动时间分组。概览统计全部保留记录，正确率只统计已评分的作答。\n\n思考时间不含后台时间。自评题计至查看答案，考试计至最后一次选择。提问次数包括讲解、重新生成和追问，不含读取缓存。日志不记录追问原文。") },
        confirmButton = { TextButton({ info = false }) { Text("知道了") } }
    )
    if (confirm) AlertDialog(
        onDismissRequest = { confirm = false },
        title = { Text("清空全部使用日志？") },
        text = { Text("所有日志都会被删除，无法撤销。做题统计、错题和收藏不受影响。") },
        confirmButton = { TextButton({ reset(); QuizStore.clearStudyLog(); confirm = false }) { Text("清空", color = C.Wrong) } },
        dismissButton = { TextButton({ confirm = false }) { Text("取消") } }
    )
}

@Composable
private fun LogOverview(snapshot: LogSnapshot) {
    Row(Modifier.fillMaxWidth().glass(28.dp, C.Accent.copy(alpha = 0.04f)).padding(18.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(18.dp)) {
        Box(contentAlignment = Alignment.Center) {
            Ring(snapshot.ratio, Modifier.size(84.dp), 8.dp)
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Text(if (snapshot.graded > 0) "${(snapshot.ratio * 100).roundToInt()}%" else "—",
                    fontSize = 21.sp, fontWeight = FontWeight.Black)
                Text("正确率", fontSize = 11.sp, lineHeight = 14.sp, color = muted)
            }
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                Text("${snapshot.graded}", Modifier.alignByBaseline(), fontSize = 28.sp, fontWeight = FontWeight.Black)
                Text("次作答", Modifier.alignByBaseline(), fontSize = 16.sp, fontWeight = FontWeight.Bold)
            }
            Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                Metric(Icons.Rounded.CheckCircle, "${snapshot.right} 对", C.Correct)
                Metric(Icons.Rounded.Cancel, "${snapshot.wrong} 错", C.Wrong)
            }
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Metric(Icons.Rounded.Timer, durationText(snapshot.duration), C.Accent)
                Metric(Icons.Rounded.AutoAwesome, "${snapshot.requests} 次提问", C.Violet)
            }
        }
    }
}

@Composable
private fun Metric(icon: ImageVector, label: String, tint: Color) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        Icon(icon, null, Modifier.size(15.dp), tint = tint)
        Text(label, fontSize = 13.sp, lineHeight = 18.sp, fontWeight = FontWeight.Medium)
    }
}

@Composable
private fun LogSearch(query: String, change: (String) -> Unit) {
    Row(Modifier.fillMaxWidth().glass(24.dp).heightIn(min = 48.dp).padding(start = 16.dp, end = 4.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Icon(Icons.Rounded.Search, null, Modifier.size(20.dp), tint = muted)
        BasicTextField(value = query, onValueChange = change,
            modifier = Modifier.weight(1f).semantics { contentDescription = "搜索使用日志" },
            textStyle = LocalTextStyle.current.copy(color = MaterialTheme.colorScheme.onSurface, fontSize = 14.sp),
            singleLine = true, cursorBrush = SolidColor(C.Accent),
            decorationBox = { field ->
                Box(Modifier.heightIn(min = 48.dp), contentAlignment = Alignment.CenterStart) {
                    if (query.isEmpty()) Text("搜索题库、题号、题干或答案", color = muted, fontSize = 14.sp, maxLines = 1)
                    field()
                }
            })
        if (query.isNotEmpty()) IconButton({ change("") }) {
            Icon(Icons.Rounded.Cancel, "清除搜索", Modifier.size(20.dp), tint = muted)
        }
    }
}

@Composable
private fun FilterBar(filter: HistoryFilter, change: (HistoryFilter) -> Unit) {
    Row(Modifier.fillMaxWidth().glass(24.dp).selectableGroup().padding(horizontal = 4.dp)) {
        HistoryFilter.entries.forEach { item ->
            val selected = item == filter
            val fill = if (selected) Modifier.background(Brush.horizontalGradient(listOf(C.Accent, C.Violet)), CircleShape) else Modifier
            Box(Modifier.weight(1f).heightIn(min = 48.dp).clip(CircleShape)
                .selectable(selected, role = Role.Tab) { if (!selected) { Feedback.select(); change(item) } }
                .padding(vertical = 4.dp).then(fill).padding(vertical = 9.dp), contentAlignment = Alignment.Center) {
                Text(item.label, color = if (selected) Color.White else muted, fontSize = 14.sp, lineHeight = 20.sp,
                    fontWeight = if (selected) FontWeight.Bold else FontWeight.Medium, maxLines = 1)
            }
        }
    }
}

@Composable
private fun LogPlaceholder(empty: Boolean, reset: () -> Unit) {
    Column(Modifier.fillMaxWidth().glass(26.dp).padding(28.dp), horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Icon(if (empty) Icons.Rounded.History else Icons.Rounded.Search, null,
            Modifier.size(66.dp).background(C.Accent.copy(alpha = 0.12f), CircleShape).padding(16.dp), tint = C.Accent)
        Text(if (empty) "还没有学习记录" else "没有匹配的记录", fontSize = 17.sp, fontWeight = FontWeight.Bold)
        if (empty) Text("练习、考试和单题 AI 讲解都会记在这里。", fontSize = 14.sp, color = muted)
        else TextButton(reset) { Text("重置筛选") }
    }
}

@Composable
private fun StudyRow(row: StudyLogEntry, snapshot: LogSnapshot) {
    var open by rememberSaveable(row.id) { mutableStateOf(false) }
    val lines = if (open) Int.MAX_VALUE else 2
    val dark = isSystemInDarkTheme()
    val (title, icon, color) = when (row.result) {
        "right" -> Triple("第 ${row.correctCount} 次答对", Icons.Rounded.CheckCircle, if (dark) Color(0xFF67EBB6) else Color(0xFF05734F))
        "wrong" -> Triple("第 ${row.attempts - row.correctCount} 次答错", Icons.Rounded.Cancel, if (dark) Color(0xFFFFA2B0) else Color(0xFFC72942))
        "skip" -> Triple("未作答", Icons.Rounded.RemoveCircleOutline, muted)
        "ai" -> Triple("单题讲解", Icons.Rounded.AutoAwesome, if (dark) Color(0xFFD4BBFF) else Color(0xFF6E38B6))
        else -> Triple("查看答案", Icons.Rounded.Visibility, if (dark) Color(0xFFBBBEFF) else Color(0xFF4448BE))
    }
    Column(Modifier.fillMaxWidth().glass(22.dp)
        .clickable(onClickLabel = if (open) "收起详情" else "展开查看答案和学习详情") { Feedback.tap(); open = !open }
        .animateContentSize().padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(Modifier.background(color.copy(alpha = 0.11f), CircleShape).padding(9.dp, 5.dp),
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                Icon(icon, null, Modifier.size(14.dp), tint = color)
                Text(title, fontSize = 12.sp, lineHeight = 16.sp, color = color, fontWeight = FontWeight.Bold)
            }
            Text(row.mode, Modifier.weight(1f), color = muted, fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(snapshot.clock.format(Date(row.lastActivity)), color = muted, fontSize = 12.sp)
            Icon(if (open) Icons.Rounded.ExpandLess else Icons.Rounded.ExpandMore, null, Modifier.size(18.dp), tint = muted)
        }
        Text(row.stem, fontSize = 17.sp, lineHeight = 23.sp, fontWeight = FontWeight.Bold, maxLines = lines, overflow = TextOverflow.Ellipsis)
        if (row.choice.isNotEmpty()) AnswerLine("我的答案", row.choice, lines)
        if (open) {
            if (row.expected.isNotEmpty()) AnswerLine("参考答案", row.expected, lines)
            LogDetails(row, snapshot)
        }
        HorizontalDivider(color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.12f))
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            Icon(Icons.Rounded.MenuBook, null, Modifier.size(14.dp), tint = muted)
            Text(row.bank, Modifier.weight(1f), maxLines = if (open) Int.MAX_VALUE else 1,
                overflow = TextOverflow.Ellipsis, fontSize = 12.sp, lineHeight = 16.sp, color = muted)
            if (row.result != "ai") {
                Icon(Icons.Rounded.Timer, "思考", Modifier.size(14.dp), tint = muted)
                Text(durationText(row.durationMs), color = muted, fontSize = 12.sp)
                Spacer(Modifier.width(4.dp))
            }
            Icon(Icons.Rounded.AutoAwesome, null, Modifier.size(14.dp), tint = if (row.asked) C.Violet else muted)
            val ai = if (row.asked) "已提问 AI" else if (row.ai.isEmpty()) "未提问 AI" else "仅缓存"
            Text(ai, color = muted, fontSize = 12.sp)
        }
    }
}

@Composable
private fun AnswerLine(title: String, value: String, lines: Int) {
    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Text(title, color = muted, fontSize = 14.sp, lineHeight = 20.sp)
        Text(value, Modifier.weight(1f), fontSize = 14.sp, lineHeight = 20.sp, maxLines = lines, overflow = TextOverflow.Ellipsis)
    }
}

@Composable
private fun LogDetails(row: StudyLogEntry, snapshot: LogSnapshot) {
    Column(Modifier.fillMaxWidth().background(C.Accent.copy(alpha = 0.065f), RoundedCornerShape(14.dp)).padding(12.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Text("累计 ${row.attempts} 次 · 答对 ${row.correctCount} 次 · 答错 ${row.attempts - row.correctCount} 次",
            fontSize = 14.sp, fontWeight = FontWeight.Medium)
        Text(row.key, fontSize = 12.sp, lineHeight = 16.sp, color = muted)
        Text("记录时间  " + snapshot.full.format(Date(row.at)), fontSize = 12.sp, lineHeight = 16.sp, color = muted)
        row.ai.forEach { event ->
            val label = when (event.kind) {
                "cache" -> "查看 AI 缓存"
                "retry" -> "重新生成"
                "follow" -> "继续追问"
                else -> "请求 AI 讲解"
            }
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                Icon(Icons.Rounded.AutoAwesome, null, Modifier.size(14.dp), tint = C.Violet)
                Text(label, Modifier.weight(1f), color = muted, fontSize = 12.sp, lineHeight = 16.sp)
                Text(snapshot.full.format(Date(event.at)), color = muted, fontSize = 12.sp, lineHeight = 16.sp)
            }
        }
    }
}
