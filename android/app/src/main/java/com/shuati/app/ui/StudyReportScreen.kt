package com.shuati.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.shuati.app.data.*
import kotlinx.coroutines.delay
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

private val reportInk: Color @Composable get() = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.7f)

@Composable
fun ReportLink() {
    val nav = LocalNav.current
    Row(Modifier.fillMaxWidth().clickable { Feedback.select(); nav.push(Screen.Report) }.padding(top = 16.dp, bottom = 2.dp),
        verticalAlignment = Alignment.CenterVertically) {
        Icon(Icons.Rounded.BarChart, null, tint = C.Accent)
        Text(" 学习报告", Modifier.weight(1f), fontSize = 16.sp, fontWeight = FontWeight.Bold)
        Text("周报 · 月报 · 年报", fontSize = 13.sp, color = reportInk)
        Icon(Icons.Rounded.ChevronRight, null, tint = reportInk)
    }
}

@Composable
fun StudyReportScreen() {
    var now by remember { mutableLongStateOf(System.currentTimeMillis()) }
    var period by rememberSaveable { mutableStateOf(ReportPeriod.Week) }
    var anchor by rememberSaveable { mutableLongStateOf(now) }
    val user = QuizStore.user
    val exams = QuizStore.exams
    val report = remember(user, exams, period, now, anchor) { StudyReport(user, exams, period, anchor, now) }
    LaunchedEffect(Unit) {
        while (true) {
            delay(30000)
            val stamp = System.currentTimeMillis()
            if (QuizStore.dayKey(stamp) != QuizStore.dayKey(now)) {
                if (QuizStore.dayKey(anchor) == QuizStore.dayKey(now)) anchor = stamp
                now = stamp
            }
        }
    }
    CompositionLocalProvider(LocalContentColor provides MaterialTheme.colorScheme.onSurface) {
        Column(Modifier.fillMaxSize().navigationBarsPadding(), horizontalAlignment = Alignment.CenterHorizontally) {
            ScreenHeader("学习报告", back = true)
            Column(Modifier.widthIn(max = 720.dp).fillMaxWidth().verticalScroll(rememberScrollState()).padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(16.dp)) {
                Segment(ReportPeriod.entries.map { it.unit + "报" }, period.ordinal, Modifier.fillMaxWidth().glass(18.dp)) {
                    period = ReportPeriod.entries[it]
                    anchor = now
                }
                Row(Modifier.fillMaxWidth().glass(20.dp).padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                    IconButton(onClick = { anchor = report.previous; Feedback.select() }) {
                        Icon(Icons.Rounded.ChevronLeft, "上" + period.unit, tint = C.Accent)
                    }
                    Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
                        Text(report.title, fontWeight = FontWeight.Bold, fontSize = 16.sp)
                        if (!report.isCurrent) Text("回到本" + period.unit, Modifier.clickable { anchor = now }.padding(4.dp),
                            color = C.Accent, fontSize = 13.sp, fontWeight = FontWeight.Bold)
                    }
                    IconButton(enabled = !report.isCurrent, onClick = { anchor = report.next; Feedback.select() }) {
                        Icon(Icons.Rounded.ChevronRight, "下" + period.unit)
                    }
                }
                ReportSummary(report)
                key(period, report.total.date) {
                    ReportChart(report) { anchor = it; period = ReportPeriod.Month }
                }
                Breakdown(report)
            }
        }
    }
}

@Composable
private fun Segment(labels: List<String>, selected: Int, modifier: Modifier, choose: (Int) -> Unit) {
    Row(modifier.padding(4.dp)) {
        labels.forEachIndexed { i, title ->
            val active = i == selected
            Box(Modifier.weight(1f).background(if (active) C.Accent else Color.Transparent, RoundedCornerShape(13.dp))
                .clickable { if (!active) { Feedback.select(); choose(i) } }
                .padding(vertical = if (labels.size == 2) 7.dp else 11.dp), contentAlignment = Alignment.Center) {
                Text(title, fontSize = 14.sp, fontWeight = FontWeight.Bold, color = if (active) Color.White else reportInk)
            }
        }
    }
}

@Composable
private fun ReportSummary(r: StudyReport) {
    val a = r.total
    Column(Modifier.fillMaxWidth().glass(26.dp).padding(18.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Rounded.Edit, null, Modifier.size(17.dp), tint = reportInk)
                    Text(" 累计作答", fontSize = 14.sp, color = reportInk, fontWeight = FontWeight.Bold)
                }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(a.count.toString(), color = C.Accent, fontSize = 41.sp, fontWeight = FontWeight.Black)
                    Text(" 题", fontWeight = FontWeight.Bold)
                }
                Text(r.comparison, fontSize = 13.sp, color = reportInk)
            }
            Box(contentAlignment = Alignment.Center) {
                Ring(a.right.toFloat() / a.count.coerceAtLeast(1), Modifier.size(94.dp), 9.dp)
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    Text(a.accuracy, fontSize = 22.sp, fontWeight = FontWeight.Black)
                    Text("正确率", fontSize = 12.sp, color = reportInk)
                }
            }
        }
        HorizontalDivider(color = reportInk.copy(alpha = .13f))
        Row {
            Metric(Icons.Rounded.Schedule, a.duration, "学习时长", C.Accent)
            Metric(Icons.Rounded.CalendarToday, "${r.activeDays} 天", "答题天数", C.Violet)
            Metric(Icons.Rounded.LocalFireDepartment, "${r.longest} 天", "最长连答", Color(0xFFFF8A3D))
        }
        if (r.best != null) Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Rounded.Star, null, Modifier.size(16.dp), tint = C.Violet)
            Text(" 最高纪录  ·  ${r.best.label} 作答 ${r.best.count} 题", fontSize = 13.sp, color = C.Violet, fontWeight = FontWeight.Bold)
        } else Text("这段时间还没有已评分的作答。", color = reportInk, fontSize = 13.sp)
    }
}

@Composable
private fun RowScope.Metric(icon: ImageVector, value: String, title: String, tint: Color) {
    Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Icon(icon, null, Modifier.size(19.dp), tint = tint)
        Text(value, fontSize = if (value.length > 7) 14.sp else 16.sp, fontWeight = FontWeight.Bold)
        Text(title, fontSize = 12.sp, color = reportInk)
    }
}

@Composable
private fun ReportChart(r: StudyReport, month: (Long) -> Unit) {
    var selected by rememberSaveable { mutableIntStateOf(r.lastIndex) }
    var duration by rememberSaveable { mutableStateOf(false) }
    val yearly = r.period == ReportPeriod.Year
    val monthly = r.period == ReportPeriod.Month
    val point = selected.coerceIn(0, r.lastIndex)
    val row = r.slices[point]
    val values = r.slices.map { if (duration) it.ms.toFloat() else it.count.toFloat() }
    val peak = values.maxOrNull()?.coerceAtLeast(1f) ?: 1f
    fun cell(i: Int, item: ReportSlice) = Modifier.semantics {
        contentDescription = "${item.label}，${item.count} 题，${item.duration}"
    }.clickable(enabled = i <= r.lastIndex) { selected = i; Feedback.select() }
    Column(Modifier.fillMaxWidth().glass(22.dp).padding(16.dp), verticalArrangement = Arrangement.spacedBy(13.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Rounded.BarChart, null, tint = C.Accent)
            Text(if (monthly) " 学习日历" else " 学习趋势", Modifier.weight(1f), fontSize = 17.sp, fontWeight = FontWeight.Bold)
            Segment(listOf("题量","时长"), if (duration) 1 else 0,
                Modifier.width(123.dp).background(reportInk.copy(alpha = .08f), RoundedCornerShape(16.dp))) { duration = it == 1 }
        }
        if (monthly) {
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Row(horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                    for (label in "一二三四五六日") Box(Modifier.weight(1f), contentAlignment = Alignment.Center) {
                        Text(label.toString(), fontSize = 12.sp, color = reportInk)
                    }
                }
                repeat((r.leading + values.size + 6) / 7) { line ->
                    Row(horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                        repeat(7) { col ->
                            val i = line * 7 + col - r.leading
                            val item = r.slices.getOrNull(i)
                            if (item == null) Spacer(Modifier.weight(1f)) else {
                                val ratio = values[i] / peak
                                val bg = if (ratio == 0f) reportInk.copy(alpha = .06f) else C.Accent.copy(alpha = .16f + .84f * ratio)
                                val fg = when {
                                    i > r.lastIndex -> reportInk.copy(alpha = .32f)
                                    ratio > .55f -> Color.White
                                    else -> MaterialTheme.colorScheme.onSurface
                                }
                                Box(Modifier.weight(1f).height(36.dp).background(bg, RoundedCornerShape(10.dp))
                                    .border(1.5.dp, if (point == i) MaterialTheme.colorScheme.onSurface else Color.Transparent, RoundedCornerShape(10.dp))
                                    .then(cell(i, item)), contentAlignment = Alignment.Center) {
                                    Text(item.label, fontSize = 14.sp, fontWeight = FontWeight.Bold, color = fg)
                                }
                            }
                        }
                    }
                }
            }
        } else {
            Row(horizontalArrangement = Arrangement.spacedBy(if (yearly) 2.dp else 6.dp)) {
                r.slices.forEachIndexed { i, item ->
                    val active = i == point
                    val color = if (i > r.lastIndex) reportInk.copy(alpha = .3f) else if (active) C.Accent else reportInk
                    Column(Modifier.weight(1f).background(if (active) C.Accent.copy(alpha = .12f) else Color.Transparent, RoundedCornerShape(9.dp))
                        .then(cell(i, item)).padding(vertical = 7.dp), horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        if (!yearly) Text(if (i > r.lastIndex) "·" else if (duration) (item.ms / 60000).toString() else item.count.toString(),
                            color = color, maxLines = 1, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                        Box(Modifier.height(94.dp).width(if (yearly) 11.dp else 17.dp)
                            .background(reportInk.copy(alpha = .06f), RoundedCornerShape(20.dp)), contentAlignment = Alignment.BottomCenter) {
                            Box(Modifier.fillMaxWidth().fillMaxHeight(values[i] / peak)
                                .background(if (active) C.Accent else C.Violet.copy(alpha = .46f), RoundedCornerShape(20.dp)))
                        }
                        Text(if (yearly) (i+1).toString() else item.label, color = color, fontSize = 12.sp, maxLines = 1, fontWeight = FontWeight.Bold)
                    }
                }
            }
            if (!yearly && duration) Text("单位：分钟 · 不足一分钟按 0 显示", fontSize = 12.sp, color = reportInk)
        }
        HorizontalDivider(color = reportInk.copy(alpha = .13f))
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(if (yearly) row.label else SimpleDateFormat("yyyy年M月d日", Locale.CHINA).format(Date(row.date)),
                Modifier.weight(1f), fontWeight = FontWeight.Bold, fontSize = 15.sp)
            if (yearly) TextButton(onClick = { month(row.date) }) { Text("查看月报") }
            else Text("点选日期查看", fontSize = 12.sp, color = reportInk)
        }
        Text("作答 ${row.count} 题  ·  答对 ${row.right} 题  ·  ${row.duration}", fontSize = 14.sp, color = reportInk)
    }
}

@Composable
private fun Breakdown(r: StudyReport) {
    Column(Modifier.fillMaxWidth().glass(22.dp).padding(16.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Rounded.MenuBook, null, tint = C.Accent)
            Text(" 训练明细", fontWeight = FontWeight.Bold, fontSize = 17.sp)
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Rounded.Timer, null, Modifier.size(18.dp), tint = C.Accent)
            Text(" 考试 ${r.examCount} 次", Modifier.weight(1f), fontWeight = FontWeight.Bold, fontSize = 14.sp, color = C.Accent)
            Icon(Icons.Rounded.AutoAwesome, null, Modifier.size(18.dp), tint = C.Accent)
            Text(" AI 提问 ${r.requests} 次", fontWeight = FontWeight.Bold, fontSize = 14.sp, color = C.Accent)
        }
        if (r.banks.isNotEmpty()) HorizontalDivider(color = reportInk.copy(alpha = .13f))
        r.banks.take(5).forEach { bank ->
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(bank.label, Modifier.weight(1f), maxLines = 2, overflow = TextOverflow.Ellipsis, fontWeight = FontWeight.Bold, fontSize = 15.sp)
                    Text("${bank.count} 题  ·  ${bank.accuracy}", color = reportInk, fontSize = 12.sp)
                }
                LinearProgressIndicator(progress = { bank.count.toFloat() / r.banks.first().count }, modifier = Modifier.fillMaxWidth(), color = C.Violet)
            }
        }
        Text("题库按作答量列出前五，右侧为正确率。题库明细与 AI 提问仅统计保留的日志；查看缓存不算提问。",
            fontSize = 13.sp, lineHeight = 20.sp, color = reportInk)
    }
}
