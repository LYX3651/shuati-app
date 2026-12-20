package com.shuati.app.ui

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.Send
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.Cancel
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.ChevronLeft
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Delete
import androidx.compose.material.icons.rounded.Description
import androidx.compose.material.icons.rounded.EmojiEvents
import androidx.compose.material.icons.rounded.GridView
import androidx.compose.material.icons.rounded.Insights
import androidx.compose.material.icons.rounded.Lightbulb
import androidx.compose.material.icons.rounded.LibraryBooks
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.Psychology
import androidx.compose.material.icons.rounded.Remove
import androidx.compose.material.icons.rounded.RemoveCircle
import androidx.compose.material.icons.rounded.Replay
import androidx.compose.material.icons.rounded.Shuffle
import androidx.compose.material.icons.rounded.TrackChanges
import androidx.compose.material.icons.rounded.Timer
import androidx.compose.material.icons.rounded.UnfoldMore
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.shuati.app.data.ExamConfig
import com.shuati.app.data.ExamGroupStat
import com.shuati.app.data.ExamItem
import com.shuati.app.data.ExamRecord
import com.shuati.app.data.ExamReport
import com.shuati.app.data.ExamSession
import com.shuati.app.data.Feedback
import com.shuati.app.data.OptionState
import com.shuati.app.data.QOption
import com.shuati.app.data.QRef
import com.shuati.app.data.Question
import com.shuati.app.data.QuestionType
import com.shuati.app.data.QuizMode
import com.shuati.app.data.QuizStore
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.text.SimpleDateFormat
import java.util.Locale

private val examDateFmt = SimpleDateFormat("M月d日 HH:mm", Locale.CHINA)

fun scoreColor(score: Int): Color = when {
    score >= 80 -> C.Correct
    score >= 60 -> C.Gold
    else -> C.Wrong
}

// region 考试首页

@Composable
fun ExamHomeScreen() {
    val nav = LocalNav.current
    var bankId by rememberSaveable { mutableStateOf<String?>(null) }
    var minutes by rememberSaveable { mutableIntStateOf(8) }
    var count by rememberSaveable { mutableIntStateOf(16) }
    var shuffle by rememberSaveable { mutableStateOf(true) }
    var hint by remember { mutableStateOf<String?>(null) }
    val pool = QuizStore.examPoolCount(bankId)
    val exams = QuizStore.exams

    fun start() {
        val s = ExamSession.create(ExamConfig(bankId, minutes, count, shuffle))
        if (s == null) { hint = "没有可以抽取的客观题，请先导入包含单选、多选或判断题的题库"; return }
        Feedback.tap()
        nav.push(Screen.ExamRun(s))
    }

    Column(Modifier.fillMaxSize()) {
    ScreenHeader("考试")
    LazyColumn(
        Modifier.weight(1f),
        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = 24.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        item {
            ExamConfigCard(
                bankId, { bankId = it; count = count.coerceAtMost(maxOf(1, QuizStore.examPoolCount(it))) },
                minutes, { minutes = it; count = ExamConfig.suggestedCount(it).coerceAtMost(maxOf(pool, 1)) },
                count, { count = it }, shuffle, { shuffle = it }, pool, ::start,
                Modifier.appear(0)
            )
        }
        if (exams.isEmpty()) {
            item {
                Column(
                    Modifier.fillMaxWidth().appear(1).glass(26.dp).padding(28.dp),
                    horizontalAlignment = Alignment.CenterHorizontally
                ) {
                    Icon(Icons.Rounded.Insights, null, tint = C.Violet, modifier = Modifier.size(40.dp))
                    Spacer(Modifier.height(8.dp))
                    Text(
                        "完成考试后，这里会显示成绩趋势与薄弱知识点", fontSize = 14.sp,
                        color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f)
                    )
                }
            }
        } else {
            item {
                Column(Modifier.fillMaxWidth().appear(1).glass(26.dp).padding(16.dp)) {
                    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        StatPill("${exams.size}", "考试次数", Icons.Rounded.Description, C.Accent, Modifier.weight(1f))
                        StatPill("${QuizStore.examAverage}", "平均分", Icons.Rounded.Insights, C.Violet, Modifier.weight(1f))
                        StatPill("${QuizStore.examBest}", "最高分", Icons.Rounded.EmojiEvents, C.Gold, Modifier.weight(1f))
                    }
                    Spacer(Modifier.height(14.dp))
                    Text("最近成绩", fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f))
                    Spacer(Modifier.height(8.dp))
                    val recent = exams.take(10).reversed()
                    ScoreBars(recent, recent.lastOrNull()?.id, Modifier.fillMaxWidth().height(96.dp))
                }
            }
            itemsIndexed(exams.take(30), key = { _, r -> r.id }) { i, r ->
                ExamHistoryRow(r, Modifier.appear(i + 2)) { Feedback.tap(); nav.push(Screen.ExamReportScreen(r.id)) }
            }
        }
    }
    }

    hint?.let { h ->
        AlertDialog(
            onDismissRequest = { hint = null },
            confirmButton = { TextButton({ hint = null }) { Text("好的") } },
            text = { Text(h) }
        )
    }
}

@Composable
private fun ExamConfigCard(
    bankId: String?, onBank: (String?) -> Unit,
    minutes: Int, onMinutes: (Int) -> Unit,
    count: Int, onCount: (Int) -> Unit,
    shuffle: Boolean, onShuffle: (Boolean) -> Unit,
    pool: Int, start: () -> Unit,
    modifier: Modifier
) {
    val dim = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f)
    var menu by remember { mutableStateOf(false) }
    Column(modifier.fillMaxWidth().glass(28.dp).padding(18.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(52.dp).clip(RoundedCornerShape(16.dp)).background(C.Hero), contentAlignment = Alignment.Center) {
                Icon(Icons.Rounded.Timer, null, tint = Color.White, modifier = Modifier.size(28.dp))
            }
            Spacer(Modifier.width(12.dp))
            Column {
                Text("模拟考试", fontSize = 19.sp, fontWeight = FontWeight.Bold)
                Text("按知识点分层随机抽题 · 打乱选项 · 限时作答", fontSize = 12.sp, color = dim)
            }
        }
        Box {
            Row(
                Modifier.fillMaxWidth().glass(16.dp).bounceClick { menu = true }.padding(horizontal = 14.dp, vertical = 12.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Icon(Icons.Rounded.LibraryBooks, null, tint = dim, modifier = Modifier.size(18.dp))
                Text(" 题库", color = dim, fontSize = 14.sp)
                Spacer(Modifier.weight(1f))
                Text(
                    bankId?.let { QuizStore.bank(it)?.title } ?: "全部题库", fontSize = 14.sp, fontWeight = FontWeight.Medium,
                    maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.widthIn(max = 200.dp)
                )
                Icon(Icons.Rounded.UnfoldMore, null, tint = dim, modifier = Modifier.size(18.dp))
            }
            DropdownMenu(menu, { menu = false }) {
                DropdownMenuItem({ Text("全部题库") }, { menu = false; onBank(null) })
                QuizStore.banks.forEach { b -> DropdownMenuItem({ Text(b.title) }, { menu = false; onBank(b.id) }) }
            }
        }
        Column {
            Text("考试时长", fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = dim)
            Spacer(Modifier.height(8.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                ExamConfig.minuteRange.forEach { m ->
                    val sel = m == minutes
                    Box(
                        Modifier.weight(1f).height(38.dp).clip(CircleShape)
                            .background(if (sel) C.Hero else Brush.linearGradient(listOf(MaterialTheme.colorScheme.onSurface.copy(alpha = 0.06f), MaterialTheme.colorScheme.onSurface.copy(alpha = 0.06f))))
                            .bounceClick(scaleTo = 0.9f) { Feedback.select(); onMinutes(m) },
                        contentAlignment = Alignment.Center
                    ) {
                        Text("${m}′", fontWeight = FontWeight.Bold, color = if (sel) Color.White else MaterialTheme.colorScheme.onSurface)
                    }
                }
            }
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text("题量", fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = dim)
                AnimatedContent(count, label = "count") { Text("$it 题", fontSize = 20.sp, fontWeight = FontWeight.Bold) }
            }
            val max = minOf(60, maxOf(pool, 1))
            CircleGlassButton(Icons.Rounded.Remove, enabled = count > 1) { Feedback.select(); onCount((count - 1).coerceAtLeast(1)) }
            Spacer(Modifier.width(10.dp))
            CircleGlassButton(Icons.Rounded.Add, enabled = count < max) { Feedback.select(); onCount((count + 1).coerceAtMost(max)) }
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Rounded.Shuffle, null, tint = C.Accent, modifier = Modifier.size(20.dp))
            Text("  打乱选项顺序", fontSize = 15.sp, fontWeight = FontWeight.Medium, modifier = Modifier.weight(1f))
            Switch(shuffle, onShuffle, colors = SwitchDefaults.colors(checkedTrackColor = C.Accent))
        }
        Text(
            "题库共 $pool 题 · 平均每题约 ${minutes * 60 / maxOf(count, 1)} 秒 · 交卷后自动分析薄弱知识点",
            fontSize = 12.sp, color = dim
        )
        GlassButton("开始考试", Icons.Rounded.PlayArrow, Modifier.fillMaxWidth(), prominent = true, enabled = pool > 0) { start() }
    }
}

@Composable
fun ScoreBars(records: List<ExamRecord>, highlight: String?, modifier: Modifier = Modifier) {
    var shown by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) { delay(100); shown = true }
    Row(modifier, horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally), verticalAlignment = Alignment.Bottom) {
        records.forEach { r ->
            val h by animateFloatAsState(if (shown) r.score / 100f else 0f, spring(dampingRatio = 0.7f, stiffness = 120f), label = "bar")
            Column(Modifier.widthIn(max = 28.dp).weight(1f).fillMaxHeight(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Bottom) {
                Text("${r.score}", fontSize = 10.sp, fontWeight = FontWeight.Bold, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f))
                Spacer(Modifier.height(2.dp))
                Box(
                    Modifier.fillMaxWidth().weight(1f, fill = false).fillMaxHeight((h * 0.85f).coerceAtLeast(0.04f)).clip(RoundedCornerShape(50))
                        .background(if (r.id == highlight) C.Hero else Brush.verticalGradient(listOf(scoreColor(r.score).copy(alpha = 0.6f), scoreColor(r.score).copy(alpha = 0.4f))))
                )
            }
        }
    }
}

@Composable
private fun ExamHistoryRow(r: ExamRecord, modifier: Modifier, onClick: () -> Unit) {
    Row(modifier.fillMaxWidth().bounceClick(scaleTo = 0.98f) { onClick() }.glass(22.dp).padding(14.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(48.dp).clip(CircleShape).background(scoreColor(r.score).copy(alpha = 0.16f)), contentAlignment = Alignment.Center) {
            Text("${r.score}", fontWeight = FontWeight.Black, fontSize = 17.sp, color = scoreColor(r.score))
        }
        Spacer(Modifier.width(14.dp))
        Column(Modifier.weight(1f)) {
            Text(r.title, fontWeight = FontWeight.SemiBold, fontSize = 15.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(
                "${examDateFmt.format(r.date)} · ${r.correctCount}/${r.total} 题 · ${ExamReport.duration(r.usedSeconds)}",
                fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f), maxLines = 1
            )
        }
        if (r.aiAnalysis != null) Icon(Icons.Rounded.AutoAwesome, null, tint = C.Violet, modifier = Modifier.size(18.dp))
        Icon(Icons.Rounded.ChevronRight, null, tint = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.35f))
    }
}

// endregion

// region 答题

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ExamRunScreen(session: ExamSession) {
    val nav = LocalNav.current
    val scope = rememberCoroutineScope()
    var forward by remember { mutableStateOf(true) }
    var showSheet by remember { mutableStateOf(false) }
    var confirmSubmit by remember { mutableStateOf(false) }
    var confirmQuit by remember { mutableStateOf(false) }

    TrackStudyTime(session.clock, session.index, !showSheet && !confirmSubmit && !confirmQuit && !session.finished)

    fun submit(timedOut: Boolean) {
        if (session.finished) return
        val r = session.submit(timedOut)
        Feedback.complete()
        nav.replaceTop(Screen.ExamReportScreen(r.id, fresh = true))
    }

    fun go(i: Int) {
        if (i == session.index || i !in 0 until session.count) return
        Feedback.swipe()
        forward = i > session.index
        session.index = i
    }

    BackHandler { confirmQuit = true }
    LaunchedEffect(session) {
        while (!session.finished) {
            if (session.remainingMs() <= 0) { submit(true); break }
            delay(500)
        }
    }

    Box(Modifier.fillMaxSize()) {
        Column(Modifier.fillMaxSize().statusBarsPadding()) {
            Row(Modifier.padding(horizontal = 16.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                CircleGlassButton(Icons.Rounded.Close) { Feedback.tap(); confirmQuit = true }
                Spacer(Modifier.width(10.dp))
                Countdown(session, Modifier.weight(1f))
                Spacer(Modifier.width(10.dp))
                CircleGlassButton(Icons.Rounded.GridView) { Feedback.tap(); showSheet = true }
            }
            GradientBar(session.progress, Modifier.padding(horizontal = 20.dp, vertical = 6.dp), 6.dp)
            Box(
                Modifier.weight(1f).pointerInput(session) {
                    var total = 0f
                    detectHorizontalDragGestures(
                        onDragStart = { total = 0f },
                        onDragEnd = { if (total < -120f) go(session.index + 1) else if (total > 120f) go(session.index - 1) },
                        onHorizontalDrag = { _, d -> total += d }
                    )
                }
            ) {
                AnimatedContent(
                    targetState = session.index,
                    transitionSpec = {
                        val dir = if (forward) 1 else -1
                        (slideInHorizontally(spring(dampingRatio = 0.85f, stiffness = 400f)) { it * dir } + fadeIn()) togetherWith
                            (slideOutHorizontally(tween(250)) { -it * dir / 2 } + fadeOut(tween(200)))
                    },
                    label = "examq"
                ) { i ->
                    Column(
                        Modifier.fillMaxSize().verticalScroll(rememberScrollState())
                            .padding(horizontal = 16.dp).padding(top = 10.dp, bottom = 110.dp)
                    ) {
                        ExamQuestionPage(session, i) { key ->
                            Feedback.select()
                            if (session.tap(key) && !session.isLast) {
                                val at = session.index
                                scope.launch { delay(280); if (session.index == at && !session.finished) go(at + 1) }
                            }
                        }
                    }
                }
            }
        }
        Row(
            Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(horizontal = 16.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            CircleGlassButton(Icons.Rounded.ChevronLeft, size = 52.dp, enabled = !session.isFirst) { go(session.index - 1) }
            Spacer(Modifier.width(12.dp))
            Column(
                Modifier.weight(1f).height(52.dp).clip(RoundedCornerShape(50)).background(C.Hero)
                    .bounceClick { Feedback.tap(); confirmSubmit = true },
                horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center
            ) {
                Text("交卷", color = Color.White, fontWeight = FontWeight.Bold, fontSize = 16.sp)
                Text("已答 ${session.answeredCount}/${session.count}", color = Color.White.copy(alpha = 0.85f), fontSize = 11.sp)
            }
            Spacer(Modifier.width(12.dp))
            CircleGlassButton(Icons.Rounded.ChevronRight, size = 52.dp, enabled = !session.isLast) { go(session.index + 1) }
        }
    }

    if (showSheet) {
        ModalBottomSheet(onDismissRequest = { showSheet = false }) {
            Column(Modifier.padding(horizontal = 16.dp).padding(bottom = 24.dp)) {
                Text("答题卡 · 已答 ${session.answeredCount}/${session.count}", fontWeight = FontWeight.Bold, fontSize = 16.sp)
                Spacer(Modifier.height(12.dp))
                LazyVerticalGrid(GridCells.Fixed(6), verticalArrangement = Arrangement.spacedBy(10.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    items(session.count) { i ->
                        val done = session.isAnswered(i)
                        Box(
                            Modifier.size(44.dp).clip(CircleShape)
                                .background(if (done) C.Accent else MaterialTheme.colorScheme.onSurface.copy(alpha = 0.08f))
                                .bounceClick(scaleTo = 0.88f) { showSheet = false; go(i) },
                            contentAlignment = Alignment.Center
                        ) {
                            Text("${i + 1}", fontWeight = FontWeight.Bold, color = if (done) Color.White else MaterialTheme.colorScheme.onSurface)
                        }
                    }
                }
                Spacer(Modifier.height(16.dp))
                GlassButton("交卷", Icons.AutoMirrored.Rounded.Send, Modifier.fillMaxWidth(), prominent = true) {
                    showSheet = false; confirmSubmit = true
                }
            }
        }
    }
    if (confirmSubmit) {
        val left = session.count - session.answeredCount
        AlertDialog(
            onDismissRequest = { confirmSubmit = false },
            title = { Text("确定交卷吗？") },
            text = { Text(if (left > 0) "还有 $left 题未作答，未答题按答错计算。" else "已全部作答，交卷后查看成绩分析。") },
            confirmButton = { TextButton({ confirmSubmit = false; submit(false) }) { Text("交卷") } },
            dismissButton = { TextButton({ confirmSubmit = false }) { Text("继续答题") } }
        )
    }
    if (confirmQuit) {
        AlertDialog(
            onDismissRequest = { confirmQuit = false },
            title = { Text("退出考试？") },
            text = { Text("退出后本次考试不会保存成绩。") },
            confirmButton = { TextButton({ confirmQuit = false; nav.pop() }) { Text("退出", color = C.Wrong) } },
            dismissButton = { TextButton({ confirmQuit = false }) { Text("继续考试") } }
        )
    }
}

/** 倒计时：只有这一小块每秒重组 */
@Composable
private fun Countdown(session: ExamSession, modifier: Modifier) {
    var now by remember { mutableLongStateOf(System.currentTimeMillis()) }
    LaunchedEffect(Unit) {
        while (true) { now = System.currentTimeMillis(); delay(1000L - now % 1000L) }
    }
    val left = session.remainingMs(now) / 1000
    val urgent = left <= 60
    val pulse by animateFloatAsState(if (urgent && left % 2 == 0L) 1.06f else 1f, tween(300), label = "pulse")
    Row(
        modifier.height(44.dp).glass(22.dp, if (urgent) C.Wrong.copy(alpha = 0.15f) else null),
        horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically
    ) {
        Icon(Icons.Rounded.Timer, null, tint = if (urgent) C.Wrong else MaterialTheme.colorScheme.onSurface, modifier = Modifier.size(20.dp))
        Text(
            " %02d:%02d".format(left / 60, left % 60),
            fontSize = (20 * pulse).sp, fontWeight = FontWeight.Bold, fontFamily = FontFamily.Monospace,
            color = if (urgent) C.Wrong else MaterialTheme.colorScheme.onSurface
        )
    }
}

@Composable
private fun ExamQuestionPage(session: ExamSession, i: Int, onTap: (String) -> Unit) {
    val eq = session.questions[i]
    val q = eq.question
    val selected = session.selected(i)
    val dim = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f)
    Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Column(Modifier.fillMaxWidth().glass(28.dp).padding(20.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("第 ${i + 1} 题  ", color = C.Accent, fontWeight = FontWeight.Black, fontSize = 13.sp)
                TypeBadge(q.type)
                q.chapter?.let {
                    Spacer(Modifier.width(8.dp))
                    Text(it, fontSize = 12.sp, color = dim, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
            }
            Spacer(Modifier.height(14.dp))
            Text(q.stem, fontSize = 19.sp, fontWeight = FontWeight.SemiBold, lineHeight = 29.sp)
            QuestionImage(q, eq.ref.bankId)
            if (q.type == QuestionType.multiple) {
                Spacer(Modifier.height(10.dp))
                Text("多选题：选出所有正确答案", fontSize = 12.sp, color = C.Violet, fontWeight = FontWeight.SemiBold)
            }
        }
        q.options.forEach { o ->
            OptionRow(o, if (o.key in selected) OptionState.Selected else OptionState.Normal, q.type == QuestionType.judge) { onTap(o.key) }
        }
    }
}

// endregion

// region 报告

@Composable
fun ExamReportScreenView(recordId: String, fresh: Boolean) {
    val nav = LocalNav.current
    val rec = QuizStore.exam(recordId)
    var confirmDelete by remember { mutableStateOf(false) }
    var confetti by remember { mutableIntStateOf(0) }
    if (rec == null) {
        LaunchedEffect(Unit) { nav.pop() }
        return
    }
    val report = remember(rec, QuizStore.exams.size) { ExamReport(rec, QuizStore.exams) }
    LaunchedEffect(Unit) { if (fresh && rec.score >= 90) { delay(300); confetti++ } }

    fun practice(refs: List<QRef>, title: String) {
        val s = QuizStore.makeSession(null, QuizMode.Custom, custom = refs, title = title) ?: return
        Feedback.tap()
        nav.push(Screen.Quiz(s))
    }

    fun chapterRefs(names: Set<String>): List<QRef> {
        val bankIds = rec.items.filter { it.chapter in names }.mapNotNull { it.ref?.bankId }.toSet()
        return bankIds.flatMap { id ->
            QuizStore.bank(id)?.questions?.filter { (it.chapter ?: "") in names }?.map { QRef(id, it.id) } ?: emptyList()
        }.shuffled()
    }

    Box(Modifier.fillMaxSize()) {
        Column(Modifier.fillMaxSize()) {
            ScreenHeader("成绩分析", back = true) {
                CircleGlassButton(Icons.Rounded.Delete, tint = C.Wrong) { confirmDelete = true }
            }
            LazyColumn(
                Modifier.weight(1f),
                contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = 32.dp),
                verticalArrangement = Arrangement.spacedBy(14.dp)
            ) {
                item { ScoreCard(rec, report.previousScore, Modifier.appear(0)) }
                item {
                    Column(Modifier.appear(1), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                            StatTile("${rec.correctCount}", "答对", C.Correct, Modifier.weight(1f))
                            StatTile("${rec.wrongCount}", "答错", C.Wrong, Modifier.weight(1f))
                            StatTile("${rec.unansweredCount}", "未答", Color.Gray, Modifier.weight(1f))
                        }
                        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                            StatTile(ExamReport.duration(rec.usedSeconds), "用时", C.Accent, Modifier.weight(1f))
                            StatTile("${rec.avgSeconds.toInt()} 秒", "平均每题", C.Violet, Modifier.weight(1f))
                            StatTile("${(rec.accuracy * 100).toInt()}%", "正确率", C.Cyan, Modifier.weight(1f))
                        }
                    }
                }
                item {
                    Column(Modifier.fillMaxWidth().appear(2).glass(24.dp).padding(18.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Icon(Icons.Rounded.Psychology, null, tint = C.Accent)
                            Text(" 知识点掌握", fontWeight = FontWeight.Bold, fontSize = 17.sp, modifier = Modifier.weight(1f))
                            if (report.weak.isNotEmpty()) Text("${report.weak.size} 个薄弱", color = C.Wrong, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                        }
                        report.chapters.forEach { c ->
                            KnowledgeRow(c, showWeak = true) {
                                if (c.name != "未分类") practice(chapterRefs(setOf(c.name)), c.name)
                            }
                        }
                        Text("题型", fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f))
                        report.types.forEach { KnowledgeRow(it, showWeak = false, onPractice = null) }
                    }
                }
                item {
                    val wrongRefs = rec.items.filter { !it.correct }.mapNotNull { it.ref }.filter { QuizStore.question(it) != null }
                    val weakNames = report.weak.map { it.name }.filter { it != "未分类" }.toSet()
                    Column(Modifier.fillMaxWidth().appear(3).glass(24.dp, C.Gold.copy(alpha = 0.06f)).padding(18.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Icon(Icons.Rounded.Lightbulb, null, tint = C.Gold)
                            Text(" 复习建议", fontWeight = FontWeight.Bold, fontSize = 17.sp, color = C.Gold)
                        }
                        report.suggestions.forEach { s ->
                            Row {
                                Box(Modifier.padding(top = 8.dp).size(6.dp).clip(CircleShape).background(C.Hero))
                                Spacer(Modifier.width(8.dp))
                                Text(s, fontSize = 14.sp, lineHeight = 21.sp)
                            }
                        }
                        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                            if (wrongRefs.isNotEmpty()) GlassButton("重做错题 ${wrongRefs.size}", Icons.Rounded.Replay, Modifier.weight(1f), prominent = true, color = C.Wrong) {
                                practice(wrongRefs, "考试错题重练")
                            }
                            if (weakNames.isNotEmpty()) GlassButton("专项训练", Icons.Rounded.TrackChanges, Modifier.weight(1f)) {
                                practice(chapterRefs(weakNames).take(30), "薄弱知识点专项")
                            }
                        }
                    }
                }
                item {
                    Column(Modifier.fillMaxWidth().appear(4).glass(24.dp, C.Violet.copy(alpha = 0.06f)).padding(18.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Icon(Icons.Rounded.AutoAwesome, null, tint = C.Violet)
                            Text(" AI 深度分析", fontWeight = FontWeight.Bold, fontSize = 17.sp, color = C.Violet)
                        }
                        val a = rec.aiAnalysis
                        if (!a.isNullOrEmpty()) {
                            RichText(a)
                            GlassButton("继续追问 / 重新分析", Icons.Rounded.AutoAwesome, Modifier.fillMaxWidth()) {
                                Feedback.tap(); nav.push(Screen.Ai(null, null, null, rec.id))
                            }
                        } else {
                            Text(
                                "让 AI 根据本次错题和知识点数据，分析薄弱环节、给出训练优先级和复习计划。", fontSize = 14.sp,
                                color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.65f)
                            )
                            GlassButton("开始 AI 分析", Icons.Rounded.AutoAwesome, Modifier.fillMaxWidth(), prominent = true, color = C.Violet) {
                                Feedback.tap(); nav.push(Screen.Ai(null, null, null, rec.id))
                            }
                        }
                    }
                }
                if (report.history.size > 1) item {
                    Column(Modifier.fillMaxWidth().appear(5).glass(24.dp).padding(18.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Icon(Icons.Rounded.Insights, null, tint = C.Accent)
                            Text(" 成绩趋势", fontWeight = FontWeight.Bold, fontSize = 17.sp)
                        }
                        Spacer(Modifier.height(12.dp))
                        ScoreBars(report.history, rec.id, Modifier.fillMaxWidth().height(100.dp))
                    }
                }
                item {
                    Text("答题详情", fontWeight = FontWeight.Bold, fontSize = 17.sp, modifier = Modifier.padding(top = 4.dp, start = 4.dp))
                }
                itemsIndexed(rec.items) { i, it ->
                    ExamItemRow(it, i + 1) { Feedback.tap(); nav.push(Screen.ExamItemScreen(rec.id, i)) }
                }
            }
        }
        Confetti(confetti, 150, originY = 0.25f, durationMs = 2600)
    }

    if (confirmDelete) {
        AlertDialog(
            onDismissRequest = { confirmDelete = false },
            title = { Text("删除这次考试记录？") },
            confirmButton = {
                TextButton({ confirmDelete = false; nav.pop(); QuizStore.deleteExam(recordId) }) { Text("删除", color = C.Wrong) }
            },
            dismissButton = { TextButton({ confirmDelete = false }) { Text("取消") } }
        )
    }
}

@Composable
private fun ScoreCard(r: ExamRecord, previous: Int?, modifier: Modifier) {
    var shown by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) { delay(150); shown = true }
    val p by animateFloatAsState(if (shown) r.score / 100f else 0f, tween(1200), label = "score")
    val dim = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f)
    Column(modifier.fillMaxWidth().glass(30.dp).padding(22.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        Box(Modifier.size(170.dp), contentAlignment = Alignment.Center) {
            Ring(r.score / 100f, Modifier.fillMaxSize(), 16.dp)
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Text("${(p * 100).toInt()}", fontSize = 52.sp, fontWeight = FontWeight.Black)
                Text(r.grade, fontWeight = FontWeight.Bold, color = scoreColor(r.score))
            }
        }
        Spacer(Modifier.height(12.dp))
        Text(r.title, fontWeight = FontWeight.SemiBold, fontSize = 16.sp)
        Spacer(Modifier.height(4.dp))
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(examDateFmt.format(r.date), fontSize = 12.sp, color = dim)
            if (r.timedOut) Chip("超时自动交卷", C.Wrong)
            previous?.let { pv ->
                val d = r.score - pv
                Chip(if (d >= 0) "较上次 +$d" else "较上次 $d", if (d >= 0) C.Correct else C.Wrong)
            }
        }
    }
}

@Composable
private fun Chip(text: String, color: Color) {
    Text(
        text, fontSize = 11.sp, fontWeight = FontWeight.Bold, color = color,
        modifier = Modifier.clip(CircleShape).background(color.copy(alpha = 0.15f)).padding(horizontal = 8.dp, vertical = 3.dp)
    )
}

@Composable
private fun StatTile(value: String, label: String, color: Color, modifier: Modifier) {
    Column(modifier.glass(18.dp, color.copy(alpha = 0.08f)).padding(vertical = 12.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        Text(value, color = color, fontWeight = FontWeight.Bold, fontSize = 16.sp, maxLines = 1)
        Text(label, fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f))
    }
}

@Composable
private fun KnowledgeRow(s: ExamGroupStat, showWeak: Boolean, onPractice: (() -> Unit)?) {
    var shown by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) { delay(200); shown = true }
    val p by animateFloatAsState(if (shown) s.accuracy.toFloat() else 0f, spring(dampingRatio = 0.8f, stiffness = 100f), label = "k")
    val color = scoreColor((s.accuracy * 100).toInt())
    Column {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(s.name, fontSize = 14.sp, fontWeight = FontWeight.Medium, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false))
            if (showWeak && s.isWeak) {
                Spacer(Modifier.width(6.dp))
                Text(
                    "薄弱", fontSize = 10.sp, fontWeight = FontWeight.Black, color = Color.White,
                    modifier = Modifier.clip(CircleShape).background(C.Wrong).padding(horizontal = 6.dp, vertical = 1.dp)
                )
            }
            Spacer(Modifier.weight(1f))
            Text("${s.correct}/${s.total} · ${(s.accuracy * 100).toInt()}%", fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = color)
            if (onPractice != null && s.name != "未分类") {
                Spacer(Modifier.width(6.dp))
                Icon(Icons.Rounded.PlayArrow, "练习", tint = C.Accent, modifier = Modifier.size(26.dp).clip(CircleShape).bounceClick(scaleTo = 0.85f) { onPractice() })
            }
        }
        Spacer(Modifier.height(6.dp))
        Box(Modifier.fillMaxWidth().height(7.dp).clip(CircleShape).background(MaterialTheme.colorScheme.onSurface.copy(alpha = 0.08f))) {
            Box(Modifier.fillMaxWidth(p.coerceAtLeast(0.02f)).height(7.dp).clip(CircleShape).background(color))
        }
    }
}

@Composable
private fun ExamItemRow(it: ExamItem, number: Int, onClick: () -> Unit) {
    val q = it.ref?.let { r -> QuizStore.question(r) }
    val (icon, color) = when {
        it.correct -> Icons.Rounded.CheckCircle to C.Correct
        it.answered -> Icons.Rounded.Cancel to C.Wrong
        else -> Icons.Rounded.RemoveCircle to Color.Gray
    }
    Row(Modifier.fillMaxWidth().bounceClick(scaleTo = 0.98f) { onClick() }.glass(20.dp).padding(14.dp)) {
        Icon(icon, null, tint = color, modifier = Modifier.size(22.dp))
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Text("$number. ${q?.stem ?: "题目已删除"}", fontSize = 14.sp, maxLines = 2, overflow = TextOverflow.Ellipsis)
            Spacer(Modifier.height(4.dp))
            Row {
                Text(if (it.correct) "正确" else if (it.answered) "错误" else "未作答", fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = color)
                Text("  ${it.chapter}", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.55f), maxLines = 1, modifier = Modifier.weight(1f))
                Text("${it.seconds.toInt()} 秒", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.55f))
            }
        }
    }
}

/** 单题回看：按考试时的选项顺序展示 */
@Composable
fun ExamItemDetailScreen(examId: String, index: Int) {
    val nav = LocalNav.current
    val item = QuizStore.exam(examId)?.items?.getOrNull(index)
    val ref = item?.ref
    val q = ref?.let { QuizStore.question(it) }
    Column(Modifier.fillMaxSize()) {
        ScreenHeader("第 ${index + 1} 题", back = true)
        if (item == null || q == null || ref == null) {
            Text("题目已删除", Modifier.padding(24.dp))
            return@Column
        }
        val byKey = q.options.associateBy { it.key }
        val ordered = item.order.mapNotNull { byKey[it] }.takeIf { it.size == q.options.size } ?: q.options
        fun letter(i: Int) = ('A' + i.coerceAtMost(25)).toString()
        fun shown(keys: List<String>): String =
            if (q.type == QuestionType.judge) q.display(keys)
            else ordered.withIndex().filter { it.value.key in keys }.joinToString("") { letter(it.index) }.ifEmpty { "未作答" }
        Column(
            Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(bottom = 32.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            Column(Modifier.fillMaxWidth().glass(28.dp).padding(20.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    TypeBadge(q.type)
                    Text("  ${item.chapter}", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f), modifier = Modifier.weight(1f), maxLines = 1)
                    Text("用时 ${item.seconds.toInt()} 秒", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f))
                }
                Spacer(Modifier.height(12.dp))
                Text(q.stem, fontSize = 18.sp, fontWeight = FontWeight.SemiBold, lineHeight = 27.sp)
                QuestionImage(q, ref.bankId)
            }
            ordered.forEachIndexed { i, o ->
                val isAns = o.key in q.answer
                val mine = o.key in item.selected
                val st = when {
                    isAns && mine -> OptionState.Correct
                    isAns -> OptionState.Missed
                    mine -> OptionState.Wrong
                    else -> OptionState.Normal
                }
                OptionRow(QOption(if (q.type == QuestionType.judge) o.key else letter(i), o.text), st, q.type == QuestionType.judge) {}
            }
            ResultBanner(if (item.answered) item.correct else false, shown(q.answer), shown(item.selected))
            q.explanation?.takeIf { it.isNotBlank() }?.let { e ->
                Column(Modifier.fillMaxWidth().glass(22.dp).padding(16.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(Icons.Rounded.Lightbulb, null, tint = C.Gold)
                        Text(" 解析", fontWeight = FontWeight.Bold, color = C.Gold)
                    }
                    Spacer(Modifier.height(6.dp))
                    Text(e, fontSize = 15.sp, lineHeight = 23.sp)
                }
            }
            GlassButton("AI 讲解这道题", Icons.Rounded.AutoAwesome, Modifier.fillMaxWidth(), prominent = true, color = C.Violet) {
                Feedback.tap(); nav.push(Screen.Ai(q, ref, item.selected.ifEmpty { null }, logID = item.logID))
            }
        }
    }
}

@Composable
fun QuestionImage(q: Question, bankId: String) {
    val img = QuizStore.imageFile(q, bankId) ?: return
    val bmp = remember(img.path) { runCatching { android.graphics.BitmapFactory.decodeFile(img.path)?.asImageBitmap() }.getOrNull() }
    if (bmp != null) {
        Spacer(Modifier.height(12.dp))
        androidx.compose.foundation.Image(
            bmp, null,
            Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)),
            contentScale = androidx.compose.ui.layout.ContentScale.FillWidth
        )
    }
}

// endregion
