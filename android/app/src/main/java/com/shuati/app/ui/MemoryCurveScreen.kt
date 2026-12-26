package com.shuati.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.shuati.app.data.*
import kotlinx.coroutines.delay
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

private val memoryInk: Color @Composable get() = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.7f)

@Composable
fun MemoryLink(bankId: String = "") {
    val nav = LocalNav.current
    Row(Modifier.fillMaxWidth().glass(22.dp).clickable { Feedback.tap(); nav.push(Screen.Memory(bankId)) }
        .padding(horizontal = 16.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Icon(Icons.Rounded.Timeline, null, Modifier.size(36.dp).background(C.Accent, RoundedCornerShape(12.dp)).padding(8.dp), tint = Color.White)
        Text("记忆曲线", Modifier.weight(1f), fontSize = 17.sp, fontWeight = FontWeight.Bold, color = MaterialTheme.colorScheme.onSurface)
        Text("到期复习", fontSize = 12.sp, color = memoryInk)
        Icon(Icons.Rounded.ChevronRight, null, tint = memoryInk)
    }
}

@Composable
fun MemoryCurveScreen(initialBank: String) {
    val nav = LocalNav.current
    val banks = QuizStore.banks
    var choice by rememberSaveable { mutableStateOf(initialBank) }
    val bankId = choice.takeIf { QuizStore.bank(it) != null } ?: banks.singleOrNull()?.id.orEmpty()
    var expanded by remember { mutableStateOf(false) }
    var rules by rememberSaveable { mutableStateOf(false) }
    var now by remember { mutableLongStateOf(System.currentTimeMillis()) }
    var selected by rememberSaveable(bankId) { mutableIntStateOf(0) }
    val user = QuizStore.user
    val plan = remember(user, banks, bankId, now) { MemoryPlan(user, banks, bankId, now) }
    LaunchedEffect(plan) {
        while (true) {
            delay(30_000)
            val time = System.currentTimeMillis()
            if (time >= plan.days[1] || time < plan.days[0]) { selected = 0; now = time; break }
            if (plan.nextDue?.let { it.due <= time } == true) { now = time; break }
        }
    }
    fun label(bank: QuestionBank) = if (banks.any { it.id != bank.id && it.title == bank.title }) bank.title + " · " + bank.id else bank.title
    CompositionLocalProvider(LocalContentColor provides MaterialTheme.colorScheme.onSurface) {
        Column(Modifier.fillMaxSize().navigationBarsPadding(), horizontalAlignment = Alignment.CenterHorizontally) {
            ScreenHeader("记忆曲线", back = true)
            LazyColumn(Modifier.widthIn(max = 720.dp).fillMaxWidth(), contentPadding = PaddingValues(16.dp),
                verticalArrangement = Arrangement.spacedBy(16.dp)) {
                if (bankId.isEmpty()) {
                    val counts = plan.ready.groupingBy { it.ref.bankId }.eachCount()
                    item { Text(if (banks.isEmpty()) "请先导入题库" else "选择一本题库复习", fontWeight = FontWeight.Bold, fontSize = 21.sp) }
                    items(banks, key = { it.id }) { bank ->
                        Row(Modifier.fillMaxWidth().glass(20.dp).clickable { choice = bank.id; now = System.currentTimeMillis() }
                            .padding(16.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                            Icon(Icons.Rounded.MenuBook, null, tint = C.Accent)
                            Text(label(bank), Modifier.weight(1f), fontWeight = FontWeight.Bold, maxLines = 2, overflow = TextOverflow.Ellipsis)
                            Text((counts[bank.id] ?: 0).toString() + " 题到期", color = C.Accent, fontSize = 14.sp)
                            Icon(Icons.Rounded.ChevronRight, null, tint = memoryInk)
                        }
                    }
                } else item {
                    Box {
                        Row(Modifier.fillMaxWidth().glass(20.dp).clickable { expanded = true }.padding(16.dp),
                            horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
                            Icon(Icons.Rounded.MenuBook, null, tint = C.Accent)
                            Text(QuizStore.bank(bankId)?.let { label(it) } ?: "选择题库", Modifier.weight(1f),
                                fontWeight = FontWeight.Bold, maxLines = 2, overflow = TextOverflow.Ellipsis)
                            Icon(Icons.Rounded.UnfoldMore, null, tint = memoryInk)
                        }
                        DropdownMenu(expanded, { expanded = false }) {
                            if (banks.size > 1) DropdownMenuItem(text = { Text("查看各题库到期数") }, onClick = { choice = ""; expanded = false; selected = 0 })
                            banks.forEach { bank ->
                                DropdownMenuItem(text = { Text(label(bank)) }, onClick = { choice = bank.id; expanded = false; selected = 0 })
                            }
                        }
                    }
                }
                if (bankId.isNotEmpty()) item {
                    MemoryOverview(plan) {
                        Feedback.tap()
                        now = System.currentTimeMillis()
                        selected = 0
                        QuizStore.makeSession(bankId, QuizMode.Memory)?.let { nav.push(Screen.Quiz(it)) }
                    }
                }
                if (bankId.isNotEmpty() && plan.total > 0) {
                    item {
                        MemoryChart(plan, selected) { Feedback.select(); selected = it }
                    }
                    item {
                        val day = SimpleDateFormat("M月d日", Locale.CHINA).format(Date(plan.days[selected]))
                        if (plan.week[selected].isEmpty()) Text("这一天暂无复习安排", color = memoryInk, fontSize = 14.sp)
                        else Text(if (selected == 0) "今日安排 · 含逾期" else "计划复习 · $day", fontWeight = FontWeight.Bold, fontSize = 17.sp)
                    }
                    items(plan.week[selected], key = { "review:" + it.ref.key }) { item -> MemoryRow(item, plan.now) }
                }
                item {
                    Column(Modifier.fillMaxWidth().glass(20.dp).clickable { rules = !rules }.padding(16.dp),
                        verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text("间隔如何调整？", Modifier.weight(1f), fontWeight = FontWeight.Bold)
                            Icon(if (rules) Icons.Rounded.ExpandLess else Icons.Rounded.ExpandMore, null, tint = memoryInk)
                        }
                        if (rules) Text("答错后 10 分钟再练。答对后按 1、2、4、7、15、30、60 天拉长间隔。提前答对不升级；到期答对但用时达到 90 秒，沿用当前间隔。只看答案、未答或单独向 AI 提问不改计划。\n\n先复习最早到期的题，同一时间优先错题、问过 AI 的题。每轮最多 20 题，计划随作答自动更新。",
                            fontSize = 14.sp, lineHeight = 22.sp, color = memoryInk)
                    }
                }
            }
        }
    }
}

@Composable
private fun MemoryOverview(plan: MemoryPlan, start: () -> Unit) {
    Column(Modifier.fillMaxWidth().glass(26.dp).padding(18.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Rounded.Timeline, null, tint = C.Accent)
            Text(" 现在可复习", Modifier.weight(1f), fontWeight = FontWeight.Bold, fontSize = 17.sp)
            Text("跟踪 ${plan.total} 题", color = memoryInk, fontSize = 12.sp)
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(plan.ready.size.toString(), fontSize = 44.sp, fontWeight = FontWeight.Black, color = C.Accent)
            Text(" 题", Modifier.weight(1f), fontWeight = FontWeight.Bold)
            Text("逾期 ${plan.overdue} · 今天稍后 ${plan.later}", fontSize = 13.sp, color = memoryInk)
        }
        val next = plan.nextDue
        if (plan.ready.isNotEmpty()) {
            GlassButton("开始复习 · ${plan.batch.size} 题", Icons.Rounded.PlayArrow, Modifier.fillMaxWidth(), prominent = true) { start() }
        } else if (next != null) {
            Text("下次复习 · " + next.timeText(plan.now), color = C.Accent, fontWeight = FontWeight.Bold)
        } else {
            Text("还没有已评分的题目。完成练习、考试或主观题自评后，这里会自动排好复习时间。", color = memoryInk, fontSize = 14.sp)
        }
    }
}

@Composable
private fun MemoryChart(plan: MemoryPlan, selected: Int, choose: (Int) -> Unit) {
    val peak = plan.week.maxOf { it.size }.coerceAtLeast(1)
    Column(Modifier.fillMaxWidth().glass(24.dp).padding(16.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Rounded.BarChart, null, tint = C.Accent)
            Text(" 七天复习计划", Modifier.weight(1f), fontWeight = FontWeight.Bold, fontSize = 17.sp)
            Text("点日期看题目", fontSize = 12.sp, color = memoryInk)
        }
        Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            plan.week.forEachIndexed { i, entries ->
                val active = selected == i
                val ink = if (active) C.Accent else memoryInk
                Column(Modifier.weight(1f).background(if (active) C.Accent.copy(alpha = 0.13f) else Color.Transparent, RoundedCornerShape(12.dp))
                    .clickable { choose(i) }.padding(vertical = 8.dp), horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(7.dp)) {
                    Text(entries.size.toString(), color = ink, fontWeight = FontWeight.Bold, fontSize = 12.sp, maxLines = 1)
                    Box(Modifier.height(62.dp), contentAlignment = Alignment.BottomCenter) {
                        val tint = if (entries.isEmpty()) memoryInk.copy(alpha = 0.18f) else if (active) C.Accent else C.Violet.copy(alpha = 0.5f)
                        Box(Modifier.width(14.dp).height((62f * entries.size / peak).coerceAtLeast(4f).dp).background(tint, RoundedCornerShape(8.dp)))
                    }
                    Text(if (i == 0) "今天" else SimpleDateFormat("d日", Locale.CHINA).format(Date(plan.days[i])),
                        color = ink, fontSize = 12.sp, maxLines = 1)
                }
            }
        }
    }
}

@Composable
private fun MemoryRow(item: MemoryItem, now: Long) {
    var open by rememberSaveable(item.ref.key) { mutableStateOf(false) }
    Column(Modifier.fillMaxWidth().glass(20.dp).clickable { open = !open }.padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(item.bank + " · " + item.ref.questionId, Modifier.weight(1f), fontSize = 12.sp, color = memoryInk,
                maxLines = 1, overflow = TextOverflow.Ellipsis)
            val retry = item.slot.step == 0
            Text(if (retry) "错题回顾" else "间隔 " + item.slot.interval, fontWeight = FontWeight.Bold, fontSize = 12.sp,
                color = if (retry) C.Wrong else C.Violet)
        }
        Text(item.stem, maxLines = if (open) Int.MAX_VALUE else 2, overflow = TextOverflow.Ellipsis)
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Rounded.Schedule, null, Modifier.size(16.dp), tint = memoryInk)
            Text(" " + item.slot.timeText(now), Modifier.weight(1f), fontSize = 12.sp, color = memoryInk)
            Icon(if (open) Icons.Rounded.ExpandLess else Icons.Rounded.ExpandMore, null, tint = memoryInk)
        }
    }
}
