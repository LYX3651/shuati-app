package com.shuati.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.shuati.app.data.*
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch

internal suspend fun prepText(provider: AIProvider, instruction: String, input: String, effort: String): String {
    val reply = StringBuilder()
    AiClient.stream(listOf(ChatMessage("system", instruction), ChatMessage("user", input)),
        provider, maxTokens = 3600, temperature = 0.4, effort = effort).collect {
        if (it is StreamEvent.Content) reply.append(it.text)
    }
    return reply.toString().trim().ifBlank { throw AiException("未收到正文，请重试") }
}

@Composable
fun TransferPractice(ref: QRef, logID: String) {
    val scope = rememberCoroutineScope()
    var confirm by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf("") }
    var items by remember { mutableStateOf(emptyList<TransferSet.Item>()) }
    val picks = remember { mutableStateMapOf<Int, String>() }
    var running by remember { mutableStateOf<Job?>(null) }
    val p = Settings.providers.active?.takeIf { it.configured }
    Column(Modifier.fillMaxWidth().glass(20.dp).padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Row(Modifier.fillMaxWidth().clickable {
            if (running != null) running?.cancel() else if (p == null) error = "请先在设置中配置 AI 服务" else confirm = true
        }, verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Rounded.Layers, null, tint = C.Violet)
            Text(" AI 举一反三", Modifier.weight(1f), fontWeight = FontWeight.Bold, color = C.Violet)
            Text(if (running != null) "停止生成" else if (items.isEmpty()) "练 3 道变式题" else "换一组", color = C.Violet, fontSize = 14.sp)
        }
        if (running != null) LinearProgressIndicator(Modifier.fillMaxWidth())
        if (error.isNotBlank()) Text(error, color = C.Wrong, fontSize = 13.sp)
        if (items.isNotEmpty()) Text("变式练习 · 已答 ${picks.size}/3 · 不计入原题成绩", fontSize = 13.sp)
        items.forEachIndexed { i, item ->
            HorizontalDivider()
            Text("${i+1}. " + item.stem, fontWeight = FontWeight.Bold)
            val pick = picks[i]
            item.options.forEachIndexed { j, option ->
                val key = ('A' + j).toString()
                val right = item.answer == key
                val color = when {
                    pick == null -> MaterialTheme.colorScheme.onSurface
                    right -> C.Correct
                    pick == key -> C.Wrong
                    else -> MaterialTheme.colorScheme.onSurface.copy(alpha = .65f)
                }
                Row(Modifier.fillMaxWidth().background(color.copy(alpha = .07f), RoundedCornerShape(14.dp))
                    .clickable(enabled = pick == null) { picks[i] = key; Feedback.select() }.padding(12.dp)) {
                    Text("$key  ", color = color, fontWeight = FontWeight.Bold)
                    Text(option, Modifier.weight(1f), color = color)
                    if (pick != null && (right || pick == key)) Icon(if (right) Icons.Rounded.CheckCircle else Icons.Rounded.Cancel, null, tint = color)
                }
            }
            if (pick != null) Text((if (pick == item.answer) "答对了" else "正确答案 " + item.answer) + " · " + item.why, lineHeight = 22.sp, fontSize = 14.sp)
        }
    }
    if (confirm && p != null) AlertDialog(onDismissRequest = { confirm = false }, title = { Text("举一反三") },
        text = { Text("将原题、选项、答案和解析文本发给 ${p.name} 生成 3 道单选题，消耗 Token。AI 出题可能有误。") },
        dismissButton = { TextButton(onClick = { confirm = false }) { Text("取消") } },
        confirmButton = { TextButton(onClick = {
            confirm = false
            val q = QuizStore.question(ref) ?: return@TextButton
            error = ""
            QuizStore.recordAI("ask", ref, logID)
            running = scope.launch {
                try {
                    val raw = prepText(p, PrepNotebook.VARIANT, PrepNotebook.question(q), Settings.teacherEffort)
                    items = runCatching { TransferSet.read(raw, q.stem) }.getOrElse { throw AiException("模型返回的变式题格式不完整，请重新生成") }
                    picks.clear()
                } catch (e: CancellationException) { throw e }
                catch (e: Exception) { error = e.message.orEmpty().replace(p.apiKey, "••••") }
                finally { running = null }
            }
        }) { Text("生成") } })
}
