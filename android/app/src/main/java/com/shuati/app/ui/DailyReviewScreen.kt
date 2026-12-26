package com.shuati.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.shuati.app.data.*
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch

private val secondaryInk: Color @Composable get() = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.72f)

@Composable
fun DailyReviewLink() {
    val nav = LocalNav.current
    Row(Modifier.fillMaxWidth().glass(22.dp).clickable { Feedback.tap(); nav.push(Screen.DailyReview) }
        .padding(horizontal = 16.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Icon(Icons.Rounded.AutoAwesome, null, Modifier.size(36.dp)
            .background(Brush.linearGradient(listOf(C.Accent, C.Violet)), RoundedCornerShape(12.dp)).padding(8.dp), tint = Color.White)
        Text("总结今日收获", Modifier.weight(1f), fontSize = 17.sp, fontWeight = FontWeight.Bold,
            color = MaterialTheme.colorScheme.onSurface)
        Text("30 分钟内", fontSize = 12.sp, color = secondaryInk)
        Icon(Icons.Rounded.ChevronRight, null, tint = secondaryInk)
    }
}

@Composable
fun DailyReviewScreen() {
    CompositionLocalProvider(LocalContentColor provides MaterialTheme.colorScheme.onSurface) {
        Column(Modifier.fillMaxSize().navigationBarsPadding(), horizontalAlignment = Alignment.CenterHorizontally) {
            ScreenHeader("今日收获", back = true)
            Column(Modifier.widthIn(max = 720.dp).fillMaxWidth().verticalScroll(rememberScrollState()).padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(16.dp)) {
                ReviewContent()
                Spacer(Modifier.height(16.dp))
            }
        }
    }
}

@Composable
private fun ReviewContent() {
    val nav = LocalNav.current
    val scope = rememberCoroutineScope()
    val logs = QuizStore.user.studyLog
    var refresh by remember { mutableIntStateOf(0) }
    val banks = remember(logs, refresh) { ReviewBank.today(logs) }
    val providers = Settings.providers.items.filter { it.configured }
    var bankID by remember { mutableStateOf("") }
    var providerID by remember { mutableStateOf(Settings.providers.activeID) }
    val bank = banks.firstOrNull { it.id == bankID } ?: banks.firstOrNull()
    val provider = providers.firstOrNull { it.id == providerID } ?: providers.firstOrNull()
    var pending by remember { mutableStateOf<ReviewPlan?>(null) }
    var progress by remember { mutableStateOf<String?>(null) }
    var job by remember { mutableStateOf<Job?>(null) }
    var error by remember { mutableStateOf<String?>(null) }
    var report by remember(bank?.id, provider) { mutableStateOf<ReviewReport?>(null) }
    val busy = progress != null

    if (bank == null) {
        Column(Modifier.fillMaxWidth().glass(26.dp).padding(28.dp), horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Icon(Icons.Rounded.MenuBook, null, Modifier.size(38.dp), tint = C.Accent)
            Text("今天还没有学习记录", fontWeight = FontWeight.Bold, fontSize = 17.sp)
            Text("完成练习或模拟考试后，再来总结今日收获。", fontSize = 14.sp, color = secondaryInk)
        }
        return
    }

    fun title(b: ReviewBank) = if (banks.any { it.id != b.id && it.name == b.name }) "${b.name} · ${b.id}" else b.name

    Column(Modifier.fillMaxWidth().glass(26.dp).padding(horizontal = 18.dp, vertical = 4.dp)) {
        ReviewPicker(Icons.Rounded.MenuBook, "今日题库", title(bank), "${bank.count} 道题 · ${bank.rows.size} 条记录",
            banks.map { title(it) + " · ${it.count} 题" }, banks.indexOf(bank), !busy) {
            bankID = banks[it].id
            error = null
        }
        HorizontalDivider(color = secondaryInk.copy(alpha = 0.15f))
        if (provider == null) {
            TextButton({ nav.push(Screen.AiSettings) }) { Text("添加可用的 AI 服务商") }
        } else {
            ReviewPicker(Icons.Rounded.AutoAwesome, "本次服务商", provider.name,
                "${provider.model} · ${provider.endpointURL?.host.orEmpty()}",
                providers.map { "${it.name} · ${it.model}" }, providers.indexOf(provider), !busy) {
                providerID = providers[it].id
                error = null
            }
        }
    }

    if (report == null) TrainingPanel(bank)
    if (busy) {
        Row(Modifier.fillMaxWidth().glass(22.dp).padding(horizontal = 16.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            CircularProgressIndicator(Modifier.size(22.dp), strokeWidth = 2.dp)
            Text(progress.orEmpty(), Modifier.weight(1f))
            TextButton({
                job?.cancel()
                progress = null
                error = "已停止。已发送的请求可能仍会计费。"
            }) { Text("停止") }
        }
    } else {
        error?.let { Text(it, Modifier.fillMaxWidth().glass(20.dp).padding(16.dp), fontSize = 14.sp) }
        report?.let { ReportContent(it); TrainingPanel(bank) }
        if (provider != null) {
            GlassButton(if (report == null) "一键总结" else "重新生成", Icons.Rounded.AutoAwesome,
                Modifier.fillMaxWidth(), prominent = true) {
                if (System.currentTimeMillis() !in bank.day until bank.end) {
                    refresh++
                    report = null
                    error = "日期已变更，请重新选择题库。"
                } else {
                    error = null
                    pending = ReviewPlan(bank, provider, Settings.reviewEffort)
                }
            }
        }
        Text("按本地日期筛选今天的日志，重复作答一起分析。先用 5 分钟看总结，剩余时间按题量和思考时长安排。仅在确认后发送，本次选择不改变默认服务商。",
            Modifier.padding(horizontal = 4.dp), fontSize = 13.sp, lineHeight = 20.sp, color = secondaryInk)
    }

    pending?.let { plan ->
        val chosen = plan.provider
        AlertDialog(onDismissRequest = { pending = null }, title = { Text("确认发送给 AI？") },
            text = {
                Text("此功能会大幅消耗 Token，请谨慎选择。\n\n「${plan.bank.name}」今天的 ${plan.bank.count} 道题、${plan.bank.rows.size} 条记录将发送给 ${chosen.name}（${chosen.model} · ${chosen.endpointURL?.host.orEmpty()}）。\n\n包含日志中的题干、所选与参考答案、结果、用时和是否提问。预计 ${plan.requests} 次请求，不含追问原文。")
            },
            confirmButton = {
                TextButton({
                    pending = null
                    val fresh = ReviewBank.today(QuizStore.user.studyLog).firstOrNull { it.id == plan.bank.id }
                    if (chosen != provider || fresh != plan.bank) {
                        refresh++
                        error = "日期、记录或配置已变更，请重新确认。"
                    } else {
                        report = null
                        job = scope.launch {
                            try {
                                report = plan.generate { progress = it }
                                progress = null
                            } catch (e: CancellationException) {
                                throw e
                            } catch (e: Exception) {
                                progress = null
                                error = (e.message ?: "请求失败，请检查服务商配置。").replace(chosen.apiKey, "••••")
                            }
                        }
                    }
                }) { Text("确认并发送") }
            },
            dismissButton = { TextButton({ pending = null }) { Text("取消") } })
    }
}

@Composable
private fun ReviewPicker(icon: ImageVector, caption: String, title: String, detail: String,
                         choices: List<String>, selected: Int, enabled: Boolean, choose: (Int) -> Unit) {
    var expanded by remember { mutableStateOf(false) }
    Box {
        Row(Modifier.fillMaxWidth().clickable(enabled) { expanded = true }.padding(vertical = 14.dp),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
            Icon(icon, null, Modifier.size(42.dp).background(C.Accent.copy(alpha = 0.12f), CircleShape).padding(10.dp), tint = C.Accent)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Text(caption, fontSize = 12.sp, lineHeight = 16.sp, color = secondaryInk)
                Text(title, fontSize = 17.sp, fontWeight = FontWeight.Bold, maxLines = 2, overflow = TextOverflow.Ellipsis)
                Text(detail, fontSize = 13.sp, lineHeight = 18.sp, color = secondaryInk, maxLines = 2, overflow = TextOverflow.Ellipsis)
            }
            Icon(Icons.Rounded.UnfoldMore, null, tint = secondaryInk)
        }
        DropdownMenu(expanded, { expanded = false }) {
            choices.forEachIndexed { i, text ->
                DropdownMenuItem(text = { Text(text) }, trailingIcon = {
                    if (selected == i) Icon(Icons.Rounded.Check, "已选")
                }, onClick = { expanded = false; Feedback.select(); choose(i) })
            }
        }
    }
}

@Composable
private fun TrainingPanel(bank: ReviewBank) {
    val rows = bank.rows
    val right = remember(bank) { rows.filter { it.result == "right" } }
    val wrong = remember(bank) { rows.filter { it.result == "wrong" } }
    val asked = remember(bank) { rows.filter { bank.asked(it) } }
    val graded = right.size + wrong.size
    val ratio = if (graded == 0) 0f else right.size.toFloat() / graded
    var selected by remember(bank) { mutableStateOf("") }
    var page by remember(bank) { mutableIntStateOf(0) }
    fun choose(label: String) {
        Feedback.select()
        page = 0
        selected = if (selected == label) "" else label
    }
    Column(Modifier.fillMaxWidth().glass(24.dp).padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Rounded.BarChart, null, tint = C.Accent, modifier = Modifier.size(21.dp))
            Text("今日训练", Modifier.weight(1f).padding(start = 6.dp), fontWeight = FontWeight.Bold, fontSize = 17.sp)
            Text("点指标看记录", fontSize = 12.sp, color = secondaryInk)
        }
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
            Box(Modifier.size(84.dp), contentAlignment = Alignment.Center) {
                Ring(ratio, Modifier.fillMaxSize(), 8.dp)
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    Text(if (graded == 0) "—" else "${Math.round(ratio * 100)}%", fontSize = 19.sp, fontWeight = FontWeight.Bold)
                    Text("正确率", fontSize = 11.sp, color = secondaryInk)
                }
            }
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Metric("答对", "${right.size} 次", Icons.Rounded.CheckCircle, C.Correct, selected, ::choose)
                    Metric("答错", "${wrong.size} 次", Icons.Rounded.Cancel, C.Wrong, selected, ::choose)
                }
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Metric("思考用时", durationText(rows.sumOf { it.durationMs.coerceAtLeast(0) }), Icons.Rounded.Timer, C.Accent, selected, ::choose)
                    Metric("问过 AI", "${asked.size} 条", Icons.Rounded.AutoAwesome, C.Violet, selected, ::choose)
                }
            }
        }
        if (selected.isNotEmpty()) {
            HorizontalDivider(color = secondaryInk.copy(alpha = 0.15f))
            val records = when (selected) {
                "答对" -> right
                "答错" -> wrong
                "问过 AI" -> asked
                else -> remember(bank) { rows.sortedByDescending { it.durationMs } }
            }
            val row = records.getOrNull(page)
            if (row == null) Text("该指标下暂无记录", fontSize = 14.sp, color = secondaryInk)
            else {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    val time = java.text.SimpleDateFormat("HH:mm:ss", java.util.Locale.CHINA).format(java.util.Date(row.at))
                    Text(time + " · " + durationText(row.durationMs), Modifier.weight(1f), fontSize = 12.sp)
                    IconButton({ page-- }, enabled = page > 0) { Icon(Icons.Rounded.ChevronLeft, "上一条") }
                    Text("${page + 1}/${records.size}", fontSize = 12.sp)
                    IconButton({ page++ }, enabled = page < records.lastIndex) { Icon(Icons.Rounded.ChevronRight, "下一条") }
                }
                Text(row.stem, fontSize = 15.sp, fontWeight = FontWeight.Bold)
                Text("作答：" + row.choice.ifEmpty { "未作答" }, fontSize = 14.sp)
                if (row.expected.isNotEmpty()) Text("参考答案：" + row.expected, fontSize = 14.sp, color = secondaryInk)
            }
        }
    }
}

@Composable
private fun RowScope.Metric(label: String, value: String, icon: ImageVector, color: Color, selected: String, choose: (String) -> Unit) {
    val shape = RoundedCornerShape(12.dp)
    Column(Modifier.weight(1f).background(color.copy(alpha = if (selected == label) 0.20f else 0.08f), shape)
        .border(1.dp, if (selected == label) color else Color.Transparent, shape)
        .clickable { choose(label) }.padding(8.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            Icon(icon, null, Modifier.size(15.dp), tint = color)
            Text(label, fontSize = 12.sp, lineHeight = 16.sp, color = secondaryInk)
        }
        Text(value, fontSize = 14.sp, lineHeight = 18.sp, fontWeight = FontWeight.Bold)
    }
}

@Composable
private fun ReportContent(report: ReviewReport) {
    var focus by remember(report) { mutableStateOf(false) }
    var completed by remember(report) { mutableStateOf(emptySet<Int>()) }
    Column(Modifier.fillMaxWidth().glass(24.dp).padding(18.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Row(Modifier.fillMaxWidth().background(C.Accent.copy(alpha = 0.08f), RoundedCornerShape(16.dp)).padding(4.dp)) {
            listOf("今日收获", "需要加强").forEachIndexed { i, label ->
                val active = focus == (i == 1)
                Row(Modifier.weight(1f).background(if (active) C.Accent else Color.Transparent, RoundedCornerShape(12.dp))
                    .clickable { focus = i == 1 }.padding(vertical = 10.dp), horizontalArrangement = Arrangement.Center,
                    verticalAlignment = Alignment.CenterVertically) {
                    val ink = if (active) Color.White else secondaryInk
                    Icon(if (i == 0) Icons.Rounded.AutoAwesome else Icons.Rounded.TrackChanges, null, Modifier.size(16.dp), tint = ink)
                    Text(" " + label, color = ink, fontWeight = FontWeight.Bold, fontSize = 14.sp)
                }
            }
        }
        Text(if (focus) report.notes.focus else report.notes.gain, lineHeight = 25.sp)
    }
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("重点复习 · ${completed.size}/${report.items.size}", Modifier.weight(1f), fontWeight = FontWeight.Bold, fontSize = 17.sp)
            Text("含总结约 ${report.minutes} 分钟", fontSize = 12.sp, color = secondaryInk)
        }
        LinearProgressIndicator(progress = { completed.size.toFloat() / report.items.size.coerceAtLeast(1) },
            modifier = Modifier.fillMaxWidth(), color = C.Correct, trackColor = C.Accent.copy(alpha = 0.12f))
    }
    report.items.forEach { item ->
        var open by remember(item) { mutableStateOf(false) }
        Column(Modifier.fillMaxWidth().glass(22.dp).padding(18.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("题号 " + (QRef.fromKey(item.row.key)?.questionId ?: item.id.toString()), Modifier.weight(1f),
                    fontWeight = FontWeight.Bold, fontSize = 14.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text("${item.attempts} 条记录 · 错 ${item.errors} 次 · ${item.minutes} 分钟", color = secondaryInk, fontSize = 12.sp)
            }
            Text(item.row.stem, fontSize = 17.sp, fontWeight = FontWeight.Bold)
            Text(item.why, color = secondaryInk, fontSize = 14.sp)
            val done = item.id in completed
            Row(Modifier.fillMaxWidth().clickable {
                Feedback.select()
                completed = if (done) completed - item.id else completed + item.id
            }.heightIn(min = 44.dp), verticalAlignment = Alignment.CenterVertically) {
                Icon(if (done) Icons.Rounded.CheckCircle else Icons.Rounded.RadioButtonUnchecked, null, tint = if (done) C.Correct else C.Accent)
                Text(if (done) " 已复习" else " 标为已复习", fontWeight = FontWeight.Bold, fontSize = 14.sp)
            }
            Row(Modifier.fillMaxWidth().clickable { open = !open }.heightIn(min = 44.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(if (open) "收起答案" else "回顾答案", Modifier.weight(1f), fontSize = 14.sp)
                Icon(if (open) Icons.Rounded.ExpandLess else Icons.Rounded.ExpandMore, null)
            }
            if (open) {
                if (item.row.choice.isNotEmpty()) Text((if (item.errors > 0) "最近错答：" else "我的答案：") + item.row.choice)
                Text("参考答案：" + item.row.expected.ifEmpty { "日志中没有参考答案" })
            }
        }
    }
}
