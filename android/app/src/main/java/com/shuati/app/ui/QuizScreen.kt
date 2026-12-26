package com.shuati.app.ui

import android.graphics.BitmapFactory
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.Cancel
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.ChevronLeft
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Flag
import androidx.compose.material.icons.rounded.GridView
import androidx.compose.material.icons.rounded.Lightbulb
import androidx.compose.material.icons.rounded.MenuBook
import androidx.compose.material.icons.rounded.Replay
import androidx.compose.material.icons.rounded.Send
import androidx.compose.material.icons.rounded.Star
import androidx.compose.material.icons.rounded.StarBorder
import androidx.compose.material.icons.rounded.Visibility
import androidx.compose.material.icons.rounded.Warning
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.shuati.app.data.Feedback
import com.shuati.app.data.OptionState
import com.shuati.app.data.QOption
import com.shuati.app.data.QuestionType
import com.shuati.app.data.QuizSession
import com.shuati.app.data.QuizStore
import com.shuati.app.data.Settings
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun QuizScreen(session: QuizSession) {
    val nav = LocalNav.current
    val scope = rememberCoroutineScope()
    val shake = remember { Animatable(0f) }
    var forward by remember { mutableStateOf(true) }
    var sparkle by remember { mutableIntStateOf(0) }
    var bigConfetti by remember { mutableIntStateOf(0) }
    var showSheet by remember { mutableStateOf(false) }
    var showSummary by remember { mutableStateOf(false) }

    TrackStudyTime(session.clock, session.index, !showSheet && !showSummary)

    if (session.count == 0) {
        LaunchedEffect(Unit) { nav.pop() }
        return
    }

    fun goNext() {
        if (session.isLast) {
            if (session.allAnswered || session.recite) {
                if (!showSummary) { Feedback.complete(); bigConfetti++; showSummary = true }
            }
            return
        }
        Feedback.swipe(); forward = true; session.next()
    }

    fun goPrev() {
        if (session.isFirst) return
        Feedback.swipe(); forward = false; session.previous()
    }

    fun finish() {
        if (showSummary) return
        if (session.answeredCount == 0 && !session.recite) { nav.pop(); return }
        Feedback.complete()
        bigConfetti++
        showSummary = true
    }

    fun react(ok: Boolean) {
        if (ok) {
            Feedback.correct()
            sparkle++
            if (Settings.autoNextOnCorrect && !session.isLast) {
                val at = session.index
                scope.launch { delay(900); if (session.index == at) goNext() }
            }
        } else {
            Feedback.wrong()
            scope.launch {
                for (x in listOf(-16f, 14f, -10f, 8f, -4f, 0f)) shake.animateTo(x, tween(55))
            }
        }
        if (session.allAnswered) scope.launch { delay(1000); finish() }
    }

    Box(Modifier.fillMaxSize()) {
        Column(Modifier.fillMaxSize().statusBarsPadding()) {
            // 顶栏
            Row(Modifier.padding(horizontal = 16.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                CircleGlassButton(Icons.Rounded.Close) { Feedback.tap(); nav.pop() }
                Spacer(Modifier.width(10.dp))
                Column(Modifier.weight(1f).height(44.dp).glass(22.dp).padding(horizontal = 14.dp), verticalArrangement = Arrangement.Center) {
                    Text(session.title, fontSize = 14.sp, fontWeight = FontWeight.SemiBold, maxLines = 1)
                    Row {
                        Text("${session.index + 1}", color = C.Accent, fontWeight = FontWeight.Bold, fontSize = 12.sp)
                        Text(" / ${session.count}", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f))
                        if (session.currentReciting) Text(" · 背题", color = C.Violet, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                    }
                }
                Spacer(Modifier.width(10.dp))
                CircleGlassButton(Icons.Rounded.GridView) { Feedback.tap(); showSheet = true }
                Spacer(Modifier.width(10.dp))
                val fav = QuizStore.isFavorite(session.currentRef)
                val favScale by animateFloatAsState(if (fav) 1.15f else 1f, spring(dampingRatio = 0.35f, stiffness = 500f), label = "fav")
                CircleGlassButton(
                    if (fav) Icons.Rounded.Star else Icons.Rounded.StarBorder,
                    Modifier.scale(favScale), tint = if (fav) C.Gold else null
                ) {
                    if (QuizStore.toggleFavorite(session.currentRef)) Feedback.favorite() else Feedback.tap()
                }
            }
            GradientBar(session.progress, Modifier.padding(horizontal = 20.dp, vertical = 6.dp), 6.dp)

            Box(
                Modifier
                    .weight(1f)
                    .pointerInput(session) {
                        var total = 0f
                        detectHorizontalDragGestures(
                            onDragStart = { total = 0f },
                            onDragEnd = {
                                if (total < -120f) goNext() else if (total > 120f) goPrev()
                            },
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
                    label = "question"
                ) { i ->
                    Column(
                        Modifier
                            .fillMaxSize()
                            .verticalScroll(rememberScrollState())
                            .offset { IntOffset(shake.value.dp.roundToPx(), 0) }
                            .padding(horizontal = 16.dp)
                            .padding(top = 10.dp, bottom = 110.dp)
                    ) {
                        QuestionPage(session, i,
                            onTap = { key ->
                                val multi = session.current.type == QuestionType.multiple
                                val r = session.tapOption(key)
                                if (r != null) react(r) else if (multi && !session.currentAnswered && !session.currentReciting) Feedback.select()
                            },
                            onSubmit = { session.submitPending()?.let { react(it) } },
                            onReveal = { Feedback.tap(); session.reveal() },
                            onRate = { ok -> session.selfRate(ok)?.let { react(it) } },
                            onAi = {
                                Feedback.tap()
                                nav.push(Screen.Ai(QuizStore.question(session.ref(i)) ?: session.question(i), session.ref(i), session.teacherAnswer(i), logID = session.clock.logID(i)))
                            }
                        )
                    }
                }
            }
        }

        // 底栏
        Row(
            Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(horizontal = 16.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            CircleGlassButton(Icons.Rounded.ChevronLeft, size = 52.dp, enabled = !session.isFirst) { goPrev() }
            Spacer(Modifier.width(12.dp))
            Row(
                Modifier.weight(1f).height(52.dp).glass(26.dp),
                horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically
            ) {
                Icon(Icons.Rounded.CheckCircle, null, tint = C.Correct, modifier = Modifier.size(18.dp))
                Text(" ${session.correctCount}", fontWeight = FontWeight.Bold, color = C.Correct)
                Spacer(Modifier.width(18.dp))
                Icon(Icons.Rounded.Cancel, null, tint = C.Wrong, modifier = Modifier.size(18.dp))
                Text(" ${session.wrongCount}", fontWeight = FontWeight.Bold, color = C.Wrong)
            }
            Spacer(Modifier.width(12.dp))
            AnimatedContent(session.isLast, label = "last") { last ->
                if (last) GlassButton("完成", Icons.Rounded.Flag, prominent = true) { finish() }
                else CircleGlassButton(Icons.Rounded.ChevronRight, size = 52.dp) { goNext() }
            }
        }

        Confetti(sparkle, 36, originY = 0.45f, durationMs = 1400)
        Confetti(bigConfetti, 160, originY = 0.3f, durationMs = 2800)

        AnimatedVisibility(
            visible = showSummary,
            enter = fadeIn() + scaleIn(initialScale = 0.85f, animationSpec = spring(dampingRatio = 0.7f)),
            exit = fadeOut() + scaleOut(targetScale = 0.9f)
        ) {
            Summary(
                session,
                onRetry = {
                    val w = session.wrongRefsInSession
                    if (w.isNotEmpty()) { Feedback.tap(); forward = true; showSummary = false; session.restart(w) }
                },
                onReview = { showSummary = false },
                onClose = { nav.pop() }
            )
        }
    }

    if (showSheet) {
        ModalBottomSheet(onDismissRequest = { showSheet = false }) {
            AnswerSheet(session) { i ->
                showSheet = false
                forward = i >= session.index
                session.jump(i)
            }
        }
    }
}

@Composable
private fun QuestionPage(session: QuizSession, i: Int, onTap: (String) -> Unit, onSubmit: () -> Unit, onReveal: () -> Unit, onRate: (Boolean) -> Unit, onAi: () -> Unit) {
    val q = session.question(i)
    val ref = session.ref(i)
    val answered = session.isAnswered(i)
    val reciting = session.isReciting(i)
    val reveal = session.isRevealed(i)
    val dim = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f)

    Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Column(Modifier.fillMaxWidth().glass(28.dp).padding(20.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                TypeBadge(q.type)
                q.chapter?.let {
                    Spacer(Modifier.width(8.dp))
                    Text(it, fontSize = 12.sp, color = dim, maxLines = 1, modifier = Modifier.weight(1f, fill = false))
                }
                Spacer(Modifier.weight(1f))
                QuizStore.wrongEntry(ref)?.let {
                    Icon(Icons.Rounded.Warning, null, tint = C.Wrong, modifier = Modifier.size(14.dp))
                    Text(" 错 ${it.wrongCount} 次", fontSize = 11.sp, color = C.Wrong, fontWeight = FontWeight.Bold)
                }
            }
            Spacer(Modifier.height(14.dp))
            SelectionContainer {
                Text(q.stem, fontSize = 19.sp, fontWeight = FontWeight.SemiBold, lineHeight = 29.sp)
            }
            val img = QuizStore.imageFile(q, ref.bankId)
            if (img != null) {
                val bmp = remember(img.path) { runCatching { BitmapFactory.decodeFile(img.path)?.asImageBitmap() }.getOrNull() }
                if (bmp != null) {
                    Spacer(Modifier.height(12.dp))
                    Image(
                        bmp, null,
                        Modifier.fillMaxWidth().aspectRatio(bmp.width.toFloat() / bmp.height.coerceAtLeast(1)).clip(RoundedCornerShape(14.dp)),
                        contentScale = ContentScale.Fit
                    )
                }
            }
        }

        q.options.forEach { opt ->
            OptionRow(opt, session.optionState(opt.key, i), q.type == QuestionType.judge, session.originalLabel(opt.key, i)) { onTap(opt.key) }
        }

        AnimatedVisibility(reciting && !reveal, enter = fadeIn() + expandVertically(), exit = fadeOut() + shrinkVertically()) {
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                GlassButton("查看答案", Icons.Rounded.Visibility, Modifier.fillMaxWidth(), prominent = true, color = C.Violet) { onReveal() }
                Spacer(Modifier.height(8.dp))
                Text("先想一想答案，再点开核对", fontSize = 12.sp, color = dim)
            }
        }

        AnimatedVisibility(q.type == QuestionType.multiple && !reveal && !reciting, enter = fadeIn() + expandVertically(), exit = fadeOut() + shrinkVertically()) {
            GlassButton(
                "提交答案", Icons.Rounded.Send, Modifier.fillMaxWidth(), prominent = true, color = C.Violet,
                enabled = session.pending[i]?.isNotEmpty() == true
            ) { onSubmit() }
        }

        AnimatedVisibility(reveal, enter = fadeIn(tween(300)) + slideInVertically { it / 4 }, exit = fadeOut()) {
            Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
                if (q.type.isSubjective) {
                    ReferenceAnswerCard(q.referenceAnswer)
                    if (answered) {
                        RatedBanner(session.results[i] == true)
                    } else {
                        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                            GlassButton("没掌握", Icons.Rounded.Close, Modifier.weight(1f), prominent = true, color = C.Wrong) { onRate(false) }
                            GlassButton("掌握了", Icons.Rounded.Check, Modifier.weight(1f), prominent = true, color = C.Correct) { onRate(true) }
                        }
                    }
                } else {
                    ResultBanner(session.results[i], q.answerDisplay, session.answers[i]?.let { q.display(it) })
                }
                if (session.mode == com.shuati.app.data.QuizMode.Memory && answered) {
                    QuizStore.record(ref)?.memory?.let { slot ->
                        Text("下次复习 · " + slot.timeText(System.currentTimeMillis()),
                            Modifier.fillMaxWidth().glass(18.dp).padding(14.dp), fontWeight = FontWeight.SemiBold)
                    }
                }
                q.explanation?.takeIf { it.isNotBlank() }?.let { e ->
                    Column(Modifier.fillMaxWidth().glass(24.dp).padding(18.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Icon(Icons.Rounded.Lightbulb, null, tint = C.Gold)
                            Text(" 解析", fontWeight = FontWeight.Bold, color = C.Gold, fontSize = 16.sp)
                        }
                        Spacer(Modifier.height(8.dp))
                        SelectionContainer { Text(e, fontSize = 15.sp, lineHeight = 24.sp) }
                    }
                }
                GlassButton(
                    if (QuizStore.cachedAI(ref) == null) "AI 深度讲解" else "查看 AI 讲解",
                    Icons.Rounded.AutoAwesome, Modifier.fillMaxWidth(), prominent = true, color = C.Violet
                ) { onAi() }
                key(ref.key) { TransferPractice(ref, session.clock.logID(i)) }
            }
        }
    }
}

/** 填空题 / 简答题的参考答案 */
@Composable
fun ReferenceAnswerCard(answer: String) {
    Column(Modifier.fillMaxWidth().glass(24.dp, C.Correct.copy(alpha = 0.10f)).padding(18.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Rounded.CheckCircle, null, tint = C.Correct)
            Text(" 参考答案", fontWeight = FontWeight.Bold, color = C.Correct, fontSize = 16.sp)
        }
        Spacer(Modifier.height(8.dp))
        SelectionContainer { Text(answer, fontSize = 16.sp, lineHeight = 26.sp, fontWeight = FontWeight.Medium) }
    }
}

@Composable
private fun RatedBanner(mastered: Boolean) {
    val color = if (mastered) C.Correct else C.Wrong
    Row(Modifier.fillMaxWidth().glass(22.dp, color.copy(alpha = 0.14f)).padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
        Icon(if (mastered) Icons.Rounded.CheckCircle else Icons.Rounded.MenuBook, null, tint = color)
        Text(if (mastered) "  已标记为掌握" else "  没掌握，已加入错题本", fontWeight = FontWeight.Bold, color = color)
    }
}

@Composable
fun OptionRow(option: QOption, state: OptionState, isJudge: Boolean, original: String? = null, onClick: () -> Unit) {
    val target = when (state) {
        OptionState.Normal -> Color.Transparent
        OptionState.Selected -> C.Accent.copy(alpha = 0.18f)
        OptionState.Correct -> C.Correct.copy(alpha = 0.22f)
        OptionState.Wrong -> C.Wrong.copy(alpha = 0.22f)
        OptionState.Missed -> C.Correct.copy(alpha = 0.10f)
    }
    val border = when (state) {
        OptionState.Normal -> Color.Transparent
        OptionState.Selected -> C.Accent
        OptionState.Correct -> C.Correct
        OptionState.Wrong -> C.Wrong
        OptionState.Missed -> C.Correct.copy(alpha = 0.6f)
    }
    val tint by animateColorAsState(target, tween(250), label = "tint")
    val edge by animateColorAsState(border, tween(250), label = "edge")
    val scale by animateFloatAsState(if (state == OptionState.Correct) 1.02f else 1f, spring(dampingRatio = 0.4f, stiffness = 500f), label = "s")
    val badge: Brush = when (state) {
        OptionState.Normal -> Brush.linearGradient(listOf(MaterialTheme.colorScheme.onSurface.copy(alpha = 0.08f), MaterialTheme.colorScheme.onSurface.copy(alpha = 0.08f)))
        OptionState.Selected -> C.Hero
        OptionState.Correct -> Brush.linearGradient(listOf(C.Correct, C.Correct.copy(alpha = 0.8f)))
        OptionState.Wrong -> Brush.linearGradient(listOf(C.Wrong, C.Wrong.copy(alpha = 0.8f)))
        OptionState.Missed -> Brush.linearGradient(listOf(C.Correct.copy(alpha = 0.6f), C.Correct.copy(alpha = 0.6f)))
    }
    Row(
        Modifier
            .fillMaxWidth()
            .scale(scale)
            .bounceClick(scaleTo = 0.97f) { onClick() }
            .glass(20.dp, tint)
            .border(2.dp, edge, RoundedCornerShape(20.dp))
            .padding(horizontal = 14.dp, vertical = 13.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Box(Modifier.size(36.dp).clip(CircleShape).background(badge), contentAlignment = Alignment.Center) {
            AnimatedContent(state, transitionSpec = { scaleIn(spring(dampingRatio = 0.4f)) togetherWith scaleOut() }, label = "badge") { st ->
                when (st) {
                    OptionState.Correct, OptionState.Missed -> Icon(Icons.Rounded.Check, null, tint = Color.White, modifier = Modifier.size(20.dp))
                    OptionState.Wrong -> Icon(Icons.Rounded.Close, null, tint = Color.White, modifier = Modifier.size(20.dp))
                    else -> Text(
                        if (isJudge) option.text.take(1) else option.key,
                        fontWeight = FontWeight.Bold, fontSize = 16.sp,
                        color = if (st == OptionState.Selected) Color.White else MaterialTheme.colorScheme.onSurface
                    )
                }
            }
        }
        Spacer(Modifier.width(14.dp))
        Text(
            option.text, fontSize = 16.sp, lineHeight = 23.sp,
            fontWeight = if (state == OptionState.Normal) FontWeight.Normal else FontWeight.SemiBold,
            modifier = Modifier.weight(1f)
        )
        if (original != null) Text("原 $original", Modifier.padding(start = 8.dp), fontSize = 12.sp,
            fontWeight = FontWeight.Bold, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.72f))
    }
}

@Composable
fun ResultBanner(correct: Boolean?, answer: String, mine: String?) {
    val color = when (correct) { true -> C.Correct; false -> C.Wrong; null -> C.Violet }
    val icon = when (correct) { true -> Icons.Rounded.CheckCircle; false -> Icons.Rounded.Cancel; null -> Icons.Rounded.MenuBook }
    val pop = remember { Animatable(0.3f) }
    LaunchedEffect(Unit) { pop.animateTo(1f, spring(dampingRatio = 0.4f, stiffness = 400f)) }
    Row(Modifier.fillMaxWidth().glass(22.dp, color.copy(alpha = 0.14f)).padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
        Icon(icon, null, tint = color, modifier = Modifier.size(34.dp).scale(pop.value))
        Spacer(Modifier.width(14.dp))
        Column {
            Text(
                when (correct) { true -> "回答正确！"; false -> "回答错误，已加入错题本"; null -> "背题模式" },
                fontWeight = FontWeight.Bold, fontSize = 16.sp
            )
            Row {
                Text("正确答案：$answer", color = C.Correct, fontWeight = FontWeight.SemiBold, fontSize = 14.sp)
                if (correct == false && mine != null) {
                    Spacer(Modifier.width(10.dp))
                    Text("你的答案：$mine", color = C.Wrong, fontWeight = FontWeight.SemiBold, fontSize = 14.sp)
                }
            }
        }
    }
}

@Composable
private fun AnswerSheet(session: QuizSession, onPick: (Int) -> Unit) {
    Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp).padding(bottom = 24.dp)) {
        Text("答题卡 · 已做 ${session.answeredCount}/${session.count}", fontSize = 18.sp, fontWeight = FontWeight.Bold)
        Spacer(Modifier.height(12.dp))
        LazyVerticalGrid(GridCells.Adaptive(52.dp), Modifier.height(380.dp), verticalArrangement = Arrangement.spacedBy(10.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            items(session.count) { i ->
                val r = session.results[i]
                val bg = when (r) { true -> C.Correct; false -> C.Wrong; null -> MaterialTheme.colorScheme.onSurface.copy(alpha = 0.08f) }
                Box(
                    Modifier.size(48.dp).clip(CircleShape).background(bg)
                        .then(if (i == session.index) Modifier.border(2.5.dp, C.Accent, CircleShape) else Modifier)
                        .bounceClick(scaleTo = 0.85f) { Feedback.tap(); onPick(i) },
                    contentAlignment = Alignment.Center
                ) {
                    Text("${i + 1}", fontWeight = FontWeight.Bold, color = if (r != null) Color.White else MaterialTheme.colorScheme.onSurface)
                }
            }
        }
    }
}

@Composable
private fun Summary(session: QuizSession, onRetry: () -> Unit, onReview: () -> Unit, onClose: () -> Unit) {
    var shown by remember { mutableFloatStateOf(0f) }
    LaunchedEffect(Unit) { delay(200); shown = if (session.recite) 1f else session.accuracy }
    Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.3f)).bounceClick(scaleTo = 1f) { onReview() }, contentAlignment = Alignment.Center) {
        Column(
            Modifier.padding(24.dp).fillMaxWidth().glass(36.dp).bounceClick(scaleTo = 1f) { }.padding(24.dp),
            horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(18.dp)
        ) {
            val acc = session.accuracy
            Text(
                when {
                    session.recite -> "背题完成 📖"
                    acc >= 0.9f -> "太厉害了！🏆"
                    acc >= 0.7f -> "表现不错！🎉"
                    acc >= 0.5f -> "继续加油 💪"
                    else -> "多练练错题吧 📚"
                }, fontSize = 24.sp, fontWeight = FontWeight.Black
            )
            Box(Modifier.size(170.dp), contentAlignment = Alignment.Center) {
                Ring(shown, Modifier.fillMaxSize(), 16.dp)
                val pct by animateFloatAsState(shown, tween(1100), label = "pct")
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    Text("${(pct * 100).toInt()}%", fontSize = 40.sp, fontWeight = FontWeight.Black)
                    Text("正确率", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f))
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                StatPill("${session.answeredCount}", "已答", Icons.Rounded.Send, C.Accent, Modifier.weight(1f))
                StatPill("${session.correctCount}", "答对", Icons.Rounded.Check, C.Correct, Modifier.weight(1f))
                StatPill("${session.wrongCount}", "答错", Icons.Rounded.Close, C.Wrong, Modifier.weight(1f))
            }
            if (session.wrongCount > 0) {
                GlassButton("重做本轮错题（${session.wrongCount}）", Icons.Rounded.Replay, Modifier.fillMaxWidth(), prominent = true, color = C.Wrong) { onRetry() }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                GlassButton("回顾题目", modifier = Modifier.weight(1f)) { onReview() }
                GlassButton("完成", modifier = Modifier.weight(1f), prominent = true) { onClose() }
            }
        }
    }
}
