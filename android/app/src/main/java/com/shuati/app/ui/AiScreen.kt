package com.shuati.app.ui

import android.content.Intent
import android.net.Uri
import androidx.compose.ui.platform.LocalContext
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material.icons.rounded.Psychology
import androidx.compose.material.icons.rounded.ExpandLess
import androidx.compose.material.icons.rounded.ExpandMore
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material.icons.rounded.Description
import com.shuati.app.data.ToolActivity
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.Send
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.Cancel
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.ContentCopy
import androidx.compose.material.icons.rounded.Star
import androidx.compose.material.icons.rounded.Key
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material.icons.rounded.Stop
import androidx.compose.material.icons.rounded.Warning
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextField
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.shuati.app.data.AiChat
import com.shuati.app.data.ExamReport
import com.shuati.app.data.QuizStore
import com.shuati.app.data.Feedback
import com.shuati.app.data.QRef
import com.shuati.app.data.Question
import com.shuati.app.data.QuestionType
import com.shuati.app.data.Settings

@Composable
fun AiScreen(question: Question?, ref: QRef?, answer: List<String>?, examId: String? = null, logID: String? = null) {
    val nav = LocalNav.current
    val chat = remember { if (examId != null) AiChat.forExam(examId) else AiChat(question!!, ref!!, answer, logID) }
    val clipboard = LocalClipboardManager.current
    var input by remember { mutableStateOf("") }
    val listState = rememberLazyListState()
    val configured = Settings.aiConfigured

    LaunchedEffect(ref) {
        if (examId == null && question != null && ref != null) QuizStore.setFavorite(ref, true)
    }
    LaunchedEffect(configured) { if (configured) chat.begin() }
    DisposableEffect(Unit) { onDispose { chat.dispose() } }

    val visible = chat.visible
    LaunchedEffect(visible.size, visible.lastOrNull()?.content?.length, visible.lastOrNull()?.activities?.size) {
        // 首次讲解时保留题干和选项，追问时再跟随输出。
        if (question != null && visible.size <= 1) return@LaunchedEffect
        val last = listState.layoutInfo.totalItemsCount - 1
        if (visible.isNotEmpty() && last >= 0 && chat.streaming) listState.animateScrollToItem(last)
    }

    Column(Modifier.fillMaxSize().imePadding()) {
        ScreenHeader(if (examId != null) "AI 考试分析" else "AI 讲解", back = true) {
            CircleGlassButton(Icons.Rounded.ContentCopy, enabled = !chat.firstAnswer.isNullOrEmpty()) {
                chat.firstAnswer?.let { clipboard.setText(AnnotatedString(it)); Feedback.tap() }
            }
            CircleGlassButton(Icons.Rounded.Refresh, enabled = configured && !chat.streaming) { Feedback.tap(); chat.regenerate() }
        }
        LazyColumn(
            Modifier.weight(1f),
            state = listState,
            contentPadding = androidx.compose.foundation.layout.PaddingValues(16.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            if (question == null) {
                val r = examId?.let { QuizStore.exam(it) }
                if (r != null) item {
                    Column(Modifier.fillMaxWidth().glass(22.dp, C.Violet.copy(alpha = 0.06f)).padding(16.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text("考试分析", color = C.Violet, fontWeight = FontWeight.Bold, fontSize = 13.sp)
                            Spacer(Modifier.weight(1f))
                            Text("${r.score} 分", fontWeight = FontWeight.Black, fontSize = 18.sp, color = C.Accent)
                        }
                        Text(r.title, fontSize = 14.sp, fontWeight = FontWeight.Medium)
                        Text(
                            "答对 ${r.correctCount}/${r.total} · 用时 ${ExamReport.duration(r.usedSeconds)}", fontSize = 12.sp,
                            color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f)
                        )
                    }
                }
            } else item {
                AiQuestionSummary(question, answer, ref != null && QuizStore.isFavorite(ref))
            }
            if (!configured) {
                item {
                    Column(Modifier.fillMaxWidth().glass(24.dp, C.Violet.copy(alpha = 0.1f)).padding(18.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Icon(Icons.Rounded.Key, null, tint = C.Violet)
                            Text(" 尚未配置 AI 接口", fontWeight = FontWeight.Bold)
                        }
                        Spacer(Modifier.height(6.dp))
                        Text(
                            "AI 讲解使用你自己的 API，支持 DeepSeek、通义千问、Kimi、智谱等所有 OpenAI 兼容接口。",
                            fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.65f)
                        )
                        Spacer(Modifier.height(12.dp))
                        GlassButton("去配置", Icons.Rounded.Key, prominent = true, color = C.Violet) { nav.push(Screen.AiSettings) }
                    }
                }
            }
            items(visible, key = { it.id }) { m ->
                if (m.role == "user") {
                    Row(Modifier.fillMaxWidth()) {
                        Spacer(Modifier.weight(1f))
                        Text(
                            m.content, color = Color.White, fontSize = 15.sp,
                            modifier = Modifier.widthIn(max = 300.dp).clip(RoundedCornerShape(20.dp)).background(C.Hero)
                                .padding(horizontal = 16.dp, vertical = 12.dp)
                        )
                    }
                } else {
                    val streamingThis = chat.streaming && m.id == visible.lastOrNull()?.id
                    Column(Modifier.fillMaxWidth().glass(24.dp).padding(18.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Icon(Icons.Rounded.AutoAwesome, null, tint = C.Violet, modifier = Modifier.size(16.dp))
                            Text(" AI 老师", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f))
                            if (streamingThis) {
                                val status = when {
                                    m.activities.any { it.status == ToolActivity.RUNNING && it.kind == "search" } -> "正在联网搜索…"
                                    m.activities.any { it.status == ToolActivity.RUNNING } -> "正在阅读网页…"
                                    m.content.isEmpty() && m.reasoning.isNotEmpty() -> "正在深度思考…"
                                    m.content.isEmpty() -> "正在思考…"
                                    else -> "正在输出…"
                                }
                                Text("  $status", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.5f))
                            }
                        }
                        Spacer(Modifier.height(10.dp))
                        if (m.reasoning.isNotEmpty()) {
                            ReasoningBox(m.reasoning, live = streamingThis && m.content.isEmpty())
                            Spacer(Modifier.height(10.dp))
                        }
                        m.activities.forEach { a ->
                            ActivityRow(a)
                            Spacer(Modifier.height(8.dp))
                        }
                        if (m.content.isEmpty()) {
                            if (streamingThis && m.reasoning.isEmpty()) TypingDots()
                        } else {
                            RichText(m.content, streaming = streamingThis)
                        }
                    }
                }
            }
            chat.error?.let { e ->
                item {
                    Column(Modifier.fillMaxWidth().glass(22.dp, C.Wrong.copy(alpha = 0.1f)).padding(16.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Icon(Icons.Rounded.Warning, null, tint = C.Wrong)
                            Text(" 出错了", fontWeight = FontWeight.Bold, color = C.Wrong)
                        }
                        Text(e, fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.7f))
                        Spacer(Modifier.height(10.dp))
                        GlassButton("重试", Icons.Rounded.Refresh) { chat.regenerate() }
                    }
                }
            }
            item { Spacer(Modifier.height(4.dp)) }
        }
        Row(
            Modifier.navigationBarsPadding().padding(horizontal = 16.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            TextField(
                value = input, onValueChange = { input = it },
                placeholder = { Text("继续追问，例如：B 为什么不对？", fontSize = 14.sp) },
                maxLines = 4,
                modifier = Modifier.weight(1f).glass(24.dp),
                colors = TextFieldDefaults.colors(
                    focusedContainerColor = Color.Transparent, unfocusedContainerColor = Color.Transparent,
                    focusedIndicatorColor = Color.Transparent, unfocusedIndicatorColor = Color.Transparent
                )
            )
            Spacer(Modifier.width(10.dp))
            val canSend = chat.streaming || (input.isNotBlank() && configured)
            Box(
                Modifier.size(48.dp).graphicsLayer { alpha = if (canSend) 1f else 0.4f }.clip(CircleShape).background(C.Hero)
                    .bounceClick(canSend, 0.85f) {
                        if (chat.streaming) chat.stop() else {
                            Feedback.tap()
                            chat.ask(input)
                            input = ""
                        }
                    },
                contentAlignment = Alignment.Center
            ) {
                Icon(if (chat.streaming) Icons.Rounded.Stop else Icons.AutoMirrored.Rounded.Send, null, tint = Color.White)
            }
        }
    }
}

@Composable
private fun AiQuestionSummary(question: Question, answer: List<String>?, favorite: Boolean) {
    val dark = isSystemInDarkTheme()
    val correct = if (dark) Color(0xFF5CDEA6) else Color(0xFF086B4A)
    val wrong = if (dark) Color(0xFFFF8291) else Color(0xFFB51F3B)
    val primary = MaterialTheme.colorScheme.onSurface
    Column(
        Modifier.fillMaxWidth().glass(22.dp).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            TypeBadge(question.type)
            Spacer(Modifier.weight(1f))
            if (!question.type.isSubjective) {
                Text("答案 ${question.answerDisplay}", color = correct, fontWeight = FontWeight.Bold, fontSize = 13.sp)
            }
        }
        Text(question.stem, fontSize = 15.sp, lineHeight = 22.sp, fontWeight = FontWeight.SemiBold)
        question.options.forEach { option ->
            val isAnswer = option.key in question.answer
            val selected = option.key in answer.orEmpty()
            val missed = question.type == QuestionType.multiple && isAnswer && !selected && !answer.isNullOrEmpty()
            val tint = when {
                isAnswer -> correct
                selected -> wrong
                else -> primary
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Box(
                    Modifier.widthIn(min = 24.dp).heightIn(min = 24.dp).clip(CircleShape)
                        .background(tint.copy(alpha = if (isAnswer || selected) 0.12f else 0.06f)),
                    contentAlignment = Alignment.Center
                ) {
                    Text(option.key, fontSize = 13.sp, fontWeight = FontWeight.Bold, color = tint)
                }
                Text(option.text, Modifier.weight(1f), fontSize = 14.sp, lineHeight = 22.sp)
                if (missed) {
                    Text("漏选", color = correct, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                } else if (isAnswer || selected) {
                    Icon(
                        if (isAnswer) Icons.Rounded.CheckCircle else Icons.Rounded.Cancel,
                        if (isAnswer) "正确答案" else "错选",
                        tint = tint, modifier = Modifier.padding(top = 3.dp).size(18.dp)
                    )
                }
            }
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            if (!answer.isNullOrEmpty()) {
                Text(
                    "我的答案：${question.display(answer)}", fontSize = 12.sp, fontWeight = FontWeight.SemiBold,
                    color = if (question.isCorrect(answer)) correct else wrong, modifier = Modifier.weight(1f)
                )
            }
            if (favorite) {
                val dim = primary.copy(alpha = 0.7f)
                Icon(Icons.Rounded.Star, null, tint = dim, modifier = Modifier.size(14.dp))
                Text(" 已收藏", fontSize = 12.sp, color = dim)
            }
        }
    }
}

@Composable
private fun ReasoningBox(text: String, live: Boolean) {
    var expanded by remember { mutableStateOf(false) }
    val dim = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.6f)
    Column(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp))
            .background(MaterialTheme.colorScheme.onSurface.copy(alpha = 0.05f))
            .bounceClick(scaleTo = 0.99f) { expanded = !expanded }
            .padding(12.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Rounded.Psychology, null, tint = dim, modifier = Modifier.size(16.dp))
            Text(if (live) " 思考中…" else " 思考过程", fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = dim, modifier = Modifier.weight(1f))
            Icon(if (expanded) Icons.Rounded.ExpandLess else Icons.Rounded.ExpandMore, null, tint = dim, modifier = Modifier.size(18.dp))
        }
        if (expanded || live) {
            Spacer(Modifier.height(6.dp))
            Text(
                if (live && !expanded) text.takeLast(400) else text,
                fontSize = 12.sp, lineHeight = 18.sp, color = dim,
                maxLines = if (expanded) Int.MAX_VALUE else 6
            )
        }
    }
}

@Composable
private fun ActivityRow(a: ToolActivity) {
    var open by remember { mutableStateOf(false) }
    val ctx = LocalContext.current
    val dim = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.55f)
    Column(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(C.Accent.copy(alpha = 0.08f))
            .bounceClick(enabled = a.sources.isNotEmpty(), scaleTo = 0.99f) { open = !open }
            .padding(10.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(18.dp), contentAlignment = Alignment.Center) {
                when (a.status) {
                    ToolActivity.RUNNING -> CircularProgressIndicator(Modifier.size(14.dp), strokeWidth = 2.dp, color = C.Accent)
                    ToolActivity.DONE -> Icon(if (a.kind == "search") Icons.Rounded.Search else Icons.Rounded.Description, null, tint = C.Accent, modifier = Modifier.size(16.dp))
                    else -> Icon(Icons.Rounded.Warning, null, tint = C.Wrong, modifier = Modifier.size(16.dp))
                }
            }
            Spacer(Modifier.width(8.dp))
            Column(Modifier.weight(1f)) {
                Text((if (a.kind == "search") "搜索：" else "阅读：") + a.title, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, maxLines = 1)
                if (a.detail.isNotEmpty()) Text(a.detail, fontSize = 11.sp, color = dim, maxLines = 2)
            }
            if (a.sources.isNotEmpty()) Icon(if (open) Icons.Rounded.ExpandLess else Icons.Rounded.ExpandMore, null, tint = dim, modifier = Modifier.size(18.dp))
        }
        if (open) {
            a.sources.forEachIndexed { i, r ->
                Row(
                    Modifier.fillMaxWidth().padding(start = 26.dp, top = 6.dp)
                        .bounceClick(scaleTo = 0.98f) {
                            runCatching { ctx.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(r.url))) }
                        }
                ) {
                    Text("${i + 1} ", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = C.Accent)
                    Column {
                        Text(r.title, fontSize = 12.sp, fontWeight = FontWeight.Medium, maxLines = 1)
                        Text(r.site ?: (Uri.parse(r.url).host ?: r.url), fontSize = 11.sp, color = dim, maxLines = 1)
                    }
                }
            }
        }
    }
}

@Composable
private fun TypingDots() {
    val tr = rememberInfiniteTransition(label = "dots")
    Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        repeat(3) { i ->
            val s by tr.animateFloat(
                0.4f, 1f,
                infiniteRepeatable(tween(600, delayMillis = i * 200), RepeatMode.Reverse),
                label = "d$i"
            )
            Box(Modifier.size(8.dp).graphicsLayer { scaleX = s; scaleY = s; alpha = s }.clip(CircleShape).background(C.Violet))
        }
    }
}
