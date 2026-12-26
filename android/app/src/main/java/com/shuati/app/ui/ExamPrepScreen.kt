package com.shuati.app.ui

import android.Manifest
import android.app.DatePickerDialog
import android.app.TimePickerDialog
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings as AndroidSettings
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.shuati.app.data.*
import kotlinx.coroutines.*
import java.text.DateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

private val ink: Color @Composable get() = MaterialTheme.colorScheme.onSurface.copy(alpha = .7f)

@Composable
fun PrepLink(id: String) {
    val nav = LocalNav.current
    Row(Modifier.fillMaxWidth().glass(22.dp).clickable { Feedback.tap(); nav.push(Screen.Prep(id)) }
        .padding(horizontal = 16.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Icon(Icons.Rounded.Map, null, Modifier.size(36.dp).background(C.Violet, RoundedCornerShape(12.dp)).padding(8.dp), tint = Color.White)
        Text("备考中心", fontSize = 17.sp, fontWeight = FontWeight.Bold)
        Text("知识地图 · 倒计时 · 资料", Modifier.weight(1f), fontSize = 12.sp, color = ink)
        Icon(Icons.Rounded.ChevronRight, null, tint = ink)
    }
}

@Composable
private fun Countdown(exam: Long) {
    var now by remember { mutableLongStateOf(System.currentTimeMillis()) }
    LaunchedEffect(exam) {
        while (now < exam) { delay(1000); now = System.currentTimeMillis() }
    }
    val s = (exam - now + 999) / 1000
    Text(if (s <= 0) "考试时间已到" else String.format(Locale.CHINA, "%d 天  %02d:%02d:%02d", s/86400, s/3600%24, s/60%60, s%60),
        fontSize = 30.sp, fontWeight = FontWeight.Black, color = C.Accent)
    Text(DateFormat.getDateTimeInstance(DateFormat.MEDIUM, DateFormat.SHORT).format(Date(exam)), fontSize = 14.sp, color = ink)
}

@Composable
private fun ExamCard(bank: QuestionBank, exam: Long?, busy: Boolean, save: (Long?) -> Boolean) {
    val context = LocalContext.current
    var status by rememberSaveable { mutableStateOf("") }
    var remove by remember { mutableStateOf(false) }
    fun schedule(time: Long?) {
        status = runCatching { ExamAlerts.schedule(context, bank.id, bank.title, time) }
            .getOrElse { "提醒设置失败，请检查系统权限并重新保存" }
    }
    val permissions = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) {
        schedule(PrepNotebook.load(context, bank.id).exam)
    }
    fun pickTime() {
        val date = Calendar.getInstance().apply { timeInMillis = exam ?: System.currentTimeMillis() + 86400000 }
        DatePickerDialog(context, { _, year, month, day ->
            TimePickerDialog(context, { _, hour, minute ->
                date.clear()
                date.set(year, month, day, hour, minute, 0)
                val target = date.timeInMillis
                if (target <= System.currentTimeMillis()) status = "请选择未来的时间"
                else if (save(target)) {
                    schedule(target)
                    if (Build.VERSION.SDK_INT >= 33 && !ExamAlerts.allowed(context) && ExamAlerts.upcoming(target).isNotEmpty())
                        permissions.launch(Manifest.permission.POST_NOTIFICATIONS)
                } else status = "考试时间保存失败"
            }, date[Calendar.HOUR_OF_DAY], date[Calendar.MINUTE], true).show()
        }, date[Calendar.YEAR], date[Calendar.MONTH], date[Calendar.DAY_OF_MONTH]).apply {
            datePicker.minDate = System.currentTimeMillis()
        }.show()
    }
    Column(Modifier.fillMaxWidth().glass(24.dp).padding(18.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(bank.title, color = ink, fontSize = 13.sp, maxLines = 2, overflow = TextOverflow.Ellipsis)
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Rounded.Alarm, null, tint = C.Accent)
            Text(" 考试倒计时", Modifier.weight(1f), fontWeight = FontWeight.Bold, fontSize = 17.sp)
            TextButton(onClick = { pickTime() }, enabled = !busy) { Text(if (exam == null) "设置时间" else "修改") }
            if (exam != null) IconButton(onClick = { remove = true }, enabled = !busy) { Icon(Icons.Rounded.DeleteOutline, "取消考试", tint = C.Wrong) }
        }
        if (exam != null) Countdown(exam)
        Text(status.ifEmpty { "考前 1 小时、30 分钟本机提醒 · 仅提醒未来时点" }, fontSize = 13.sp, color = ink)
        if (Build.VERSION.SDK_INT >= 31 && exam != null && status.contains("精确闹钟"))
            TextButton(onClick = {
                runCatching { context.startActivity(Intent(AndroidSettings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:" + context.packageName))) }
                    .onFailure { status = "请在系统设置中开启闹钟和提醒权限" }
            }) { Text("允许精确提醒") }
    }
    if (remove) PrepConfirm("移除倒计时和两次提醒？", "已添加的备考资料和讲义会保留。", "移除", { remove = false }) {
        remove = false
        if (save(null)) schedule(null)
    }
}

@Composable
private fun PrepConfirm(title: String, message: String, button: String, cancel: () -> Unit, submit: () -> Unit) {
    AlertDialog(onDismissRequest = cancel, title = { Text(title) }, text = { Text(message) },
        dismissButton = { TextButton(onClick = cancel) { Text("取消") } },
        confirmButton = { TextButton(onClick = submit) { Text(button) } })
}

@Composable
fun ExamPrepScreen(id: String) {
    val bank = QuizStore.bank(id) ?: return
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var book by remember(id) { mutableStateOf(PrepNotebook.load(context, id)) }
    var materials by rememberSaveable { mutableStateOf(false) }
    var open by rememberSaveable { mutableStateOf<String?>(null) }
    var weak by rememberSaveable { mutableStateOf(false) }
    var notice by remember { mutableStateOf("") }
    var pending by remember { mutableStateOf<PrepImport?>(null) }
    var confirm by remember { mutableStateOf("") }
    var importing by remember { mutableStateOf(false) }
    var generating by remember { mutableStateOf<Job?>(null) }
    val busy = importing || generating != null
    val user = QuizStore.user
    val groups = remember(bank, user) { TopicGroup.map(bank, user.records) }
    val provider = Settings.providers.active?.takeIf { it.configured }
    fun save(updated: PrepNotebook): Boolean {
        if (QuizStore.bank(id) == null) return false
        return runCatching { updated.save(context, id); book = updated }.onFailure { notice = "保存失败，请检查可用空间" }.isSuccess
    }
    suspend fun accept(file: PrepImport, key: String) {
        val source = file.source(key)
        if (book.sources.any { it.text == source.text }) notice = "本题库已有相同内容"
        else save(book.copy(sources = book.sources + source))
    }
    fun read(block: suspend () -> Unit) {
        notice = ""
        importing = true
        scope.launch {
            try { block() }
            catch (e: CancellationException) { throw e }
            catch (e: Exception) { notice = e.message ?: "读取失败" }
            finally { importing = false }
        }
    }
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) read {
            val file = PrepImport.read(context, uri)
            if (file.local) accept(file, "")
            else if (WebSearch.deepKey().isBlank()) notice = "请在设置中选择 DeepSeek 官方 AI 服务，或在联网搜索的 DeepSeek 项填入 Key。"
            else pending = file
        }
    }
    CompositionLocalProvider(LocalContentColor provides MaterialTheme.colorScheme.onSurface) {
        Column(Modifier.fillMaxSize().navigationBarsPadding(), horizontalAlignment = Alignment.CenterHorizontally) {
            ScreenHeader("备考中心", back = true)
            LazyColumn(Modifier.widthIn(max = 720.dp).fillMaxWidth(), contentPadding = PaddingValues(16.dp),
                verticalArrangement = Arrangement.spacedBy(16.dp)) {
                item("exam") { ExamCard(bank, book.exam, busy) { save(book.copy(exam = it)) } }
                item("switch") {
                    Row(Modifier.fillMaxWidth().glass(18.dp).padding(4.dp)) {
                        listOf("知识点掌握地图", "备考资料").forEachIndexed { i, label ->
                            val active = materials == (i == 1)
                            Box(Modifier.weight(1f).background(if (active) C.Accent else Color.Transparent, RoundedCornerShape(14.dp))
                                .clickable { materials = i == 1 }.padding(vertical = 12.dp), contentAlignment = Alignment.Center) {
                                Text(label, fontWeight = FontWeight.Bold, fontSize = 14.sp, color = if (active) Color.White else ink)
                            }
                        }
                    }
                }
                if (!materials) {
                    val low = groups.filter { it.state == "需加强" }
                    val learned = groups.count { it.state == "已掌握" }
                    item {
                        Row(Modifier.fillMaxWidth().glass(22.dp).padding(16.dp), verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                            Box(contentAlignment = Alignment.Center) {
                                Ring(learned.toFloat() / groups.size.coerceAtLeast(1), Modifier.size(72.dp), 8.dp)
                                Text("$learned/${groups.size}", fontWeight = FontWeight.Bold, fontSize = 14.sp)
                            }
                            Column {
                                Text("掌握情况", fontSize = 18.sp, fontWeight = FontWeight.Bold)
                                Text("已掌握 $learned  ·  需加强 ${low.size}", fontSize = 14.sp)
                                Text(if (weak) "查看全部" else "只看需加强", Modifier.clickable { weak = !weak; open = null }.padding(vertical = 6.dp),
                                    fontSize = 14.sp, color = C.Accent, fontWeight = FontWeight.Bold)
                            }
                        }
                    }
                    item { Text("按知识点分组，缺少标签时用章节或题型。每题取最近一次成绩：低于 60% 需加强，全部练过且正确率达 80% 视为掌握。", color = ink, fontSize = 13.sp, lineHeight = 20.sp) }
                    if (weak && low.isEmpty()) item { Text("暂无需加强的分组", color = ink) }
                    items(if (weak) low else groups, key = { "topic:" + it.name }) { group ->
                        TopicCard(id, group, open == group.name) { open = if (open == group.name) null else group.name }
                    }
                } else {
                    item {
                        Column(Modifier.fillMaxWidth().glass(22.dp).padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Icon(Icons.Rounded.Folder, null, tint = C.Accent)
                                Text(" 本题库资料", Modifier.weight(1f), fontWeight = FontWeight.Bold, fontSize = 17.sp)
                                Text("${book.sources.size}/8", color = ink, fontSize = 13.sp)
                            }
                            Text("TXT、MD 本机读取。Word、PPT、图片、PDF 需确认后上传至 DeepSeek OCR。每份限 20 MB、12 万字。识别文本和讲义仅保存在本机，不含在全局备份中。", color = ink, fontSize = 13.sp, lineHeight = 20.sp)
                            book.sources.forEach { s ->
                                HorizontalDivider()
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Column(Modifier.weight(1f).clickable { open = if (open == s.id) null else s.id }) {
                                        Text(s.name, maxLines = 2, overflow = TextOverflow.Ellipsis)
                                        Text("${s.text.length} 字 · 点按预览", fontSize = 13.sp, color = ink)
                                    }
                                    IconButton(onClick = { confirm = s.id }, enabled = !busy) { Icon(Icons.Rounded.DeleteOutline, "删除资料", tint = C.Wrong) }
                                }
                                if (open == s.id) Text(s.text.take(500), fontSize = 13.sp, lineHeight = 19.sp)
                            }
                            if (importing) LinearProgressIndicator(Modifier.fillMaxWidth())
                            else if (book.sources.size < 8) GlassButton("添加资料", Icons.Rounded.AddCircle, Modifier.fillMaxWidth(), enabled = !busy) {
                                picker.launch(arrayOf("*/*"))
                            }
                            if (notice.isNotEmpty()) Text(notice, color = C.Wrong, fontSize = 13.sp)
                        }
                    }
                    item {
                        Column(Modifier.fillMaxWidth().glass(22.dp).padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Icon(Icons.Rounded.AutoAwesome, null, tint = C.Violet)
                                Text(" 考前冲刺讲义", fontWeight = FontWeight.Bold, fontSize = 17.sp)
                            }
                            Text(if (book.sources.isEmpty()) "没有上传资料，将按本题库、解析和掌握情况生成。" else "优先参考已添加资料，结合本题库的薄弱点与解析。",
                                color = ink, fontSize = 14.sp)
                            if (generating != null) {
                                LinearProgressIndicator(Modifier.fillMaxWidth())
                                TextButton(onClick = { generating?.cancel() }) { Text("停止生成") }
                            } else GlassButton(if (book.guide.isEmpty()) "生成备考资料" else "重新生成", Icons.Rounded.AutoAwesome,
                                Modifier.fillMaxWidth(), prominent = true, enabled = !busy) {
                                if (provider == null) notice = "请先在设置中配置 AI 服务" else confirm = "generate"
                            }
                            if (book.guide.isNotEmpty()) {
                                HorizontalDivider()
                                book.generated?.let { Text("上次生成 · " + DateFormat.getDateTimeInstance().format(Date(it)), fontSize = 12.sp, color = ink) }
                                SelectionContainer { Text(book.guide, lineHeight = 25.sp) }
                                TextButton(onClick = { confirm = "clear" }, enabled = !busy) { Text("删除讲义", color = C.Wrong) }
                            }
                        }
                    }
                }
            }
        }
    }
    pending?.let { file ->
        PrepConfirm("上传至 DeepSeek OCR？", "将上传《${file.name}》完整文件进行文字识别，可能产生费用。原文件不在本机重复保存。", "上传识别", { pending = null }) {
            pending = null
            read { accept(file, WebSearch.deepKey()) }
        }
    }
    when (confirm) {
        "" -> Unit
        "clear" -> PrepConfirm("删除讲义？", "资料和考试时间将保留。", "删除", { confirm = "" }) {
            save(book.copy(guide = "", generated = null)); confirm = ""
        }
        "generate" -> if (provider != null) PrepConfirm("生成冲刺讲义？",
            "将本题库的掌握统计、题目及解析节选和 ${book.sources.size} 份资料的文字节选发给 ${provider.name}（${provider.endpointURL?.host}）。长资料抽取开头、中部、结尾，题目错题优先。可能大量消耗 Token，生成内容请核对。",
            "生成", { confirm = "" }) {
            confirm = ""
            notice = ""
            generating = scope.launch {
                try {
                    val text = prepText(provider, PrepNotebook.GUIDE, book.prompt(bank, user.records), Settings.reviewEffort)
                    ensureActive()
                    save(book.copy(guide = text, generated = System.currentTimeMillis()))
                } catch (e: CancellationException) { throw e }
                catch (e: Exception) { notice = (e.message ?: "生成失败").replace(provider.apiKey, "••••") }
                finally { generating = null }
            }
        }
        else -> PrepConfirm("删除这份资料？", "已有讲义不会自动删除。", "删除", { confirm = "" }) {
            save(book.copy(sources = book.sources.filterNot { it.id == confirm })); confirm = ""
        }
    }
}

@Composable
private fun TopicCard(id: String, group: TopicGroup, open: Boolean, toggle: () -> Unit) {
    val nav = LocalNav.current
    val color = when (group.state) { "需加强" -> C.Wrong; "未练习" -> ink; "已掌握" -> C.Correct; else -> C.Accent }
    Column(Modifier.fillMaxWidth().glass(20.dp).clickable { toggle() }.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(group.name, Modifier.weight(1f), fontWeight = FontWeight.Bold, fontSize = 17.sp)
            Text(group.state, color = color, fontSize = 13.sp, fontWeight = FontWeight.Bold)
            Icon(if (open) Icons.Rounded.ExpandLess else Icons.Rounded.ExpandMore, null, tint = ink)
        }
        LinearProgressIndicator(progress = { group.accuracy / 100f }, modifier = Modifier.fillMaxWidth(), color = color)
        Row {
            Text("已练 ${group.seen}/${group.questions.size} · 最近答对 ${group.right}", Modifier.weight(1f), fontSize = 13.sp, color = ink)
            Text(if (group.seen == 0) "暂无成绩" else "正确率 ${group.accuracy}%", fontSize = 13.sp, fontWeight = FontWeight.Bold, color = ink)
        }
        if (open) {
            val ranked = group.questions.sortedBy { when (QuizStore.record(QRef(id, it.id))?.correct) { false -> 0; null -> 1; true -> 2 } }
            ranked.take(3).forEach { Text("#${it.id}  ${it.stem}", maxLines = 2, overflow = TextOverflow.Ellipsis, fontSize = 14.sp) }
            GlassButton("专项练习 · ${ranked.size} 题", Icons.Rounded.PlayArrow, Modifier.fillMaxWidth(), prominent = true) {
                QuizStore.makeSession(id, QuizMode.Custom, custom = ranked.map { QRef(id, it.id) }, title = group.name)?.let { nav.push(Screen.Quiz(it)) }
            }
        }
    }
}
