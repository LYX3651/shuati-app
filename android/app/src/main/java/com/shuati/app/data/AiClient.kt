package com.shuati.app.data

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.catch
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.flow.flowOn
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONArray
import org.json.JSONObject
import java.util.concurrent.TimeUnit

data class ChatMessage(val role: String, val content: String, val hidden: Boolean = false, val id: Long = System.nanoTime())

class AiException(msg: String) : Exception(msg)

/** OpenAI 兼容的流式对话 */
object AiClient {
    private val client = OkHttpClient.Builder()
        .connectTimeout(30, TimeUnit.SECONDS)
        .readTimeout(120, TimeUnit.SECONDS)
        .build()

    fun endpoint(base: String): String? {
        var s = base.trim().trimEnd('/')
        if (s.isEmpty()) return null
        if (!s.startsWith("http://", true) && !s.startsWith("https://", true)) s = "https://$s"
        return if (s.endsWith("/chat/completions", true)) s else "$s/chat/completions"
    }

    fun stream(messages: List<ChatMessage>, maxTokens: Int? = null): Flow<String> = flow {
        if (!Settings.aiConfigured) throw AiException("还没有配置 AI 接口，请到「设置 → AI 讲解接口」填写 API 地址、密钥和模型")
        val url = endpoint(Settings.aiBaseURL) ?: throw AiException("API 地址格式不正确")
        val key = Settings.aiKey.trim()
        val body = JSONObject().apply {
            put("model", Settings.aiModel.trim())
            put("stream", true)
            put("temperature", Settings.aiTemperature.toDouble())
            if (maxTokens != null) put("max_tokens", maxTokens)
            put("messages", JSONArray().apply {
                messages.forEach { put(JSONObject().put("role", it.role).put("content", it.content)) }
            })
        }
        val builder = Request.Builder().url(url)
            .post(body.toString().toRequestBody("application/json".toMediaType()))
            .header("Authorization", "Bearer $key")
            .header("Accept", "text/event-stream")
        if (url.contains("anthropic.com")) {
            builder.header("x-api-key", key).header("anthropic-version", "2023-06-01")
        }
        val call = client.newCall(builder.build())
        currentCoroutineContext()[Job]?.invokeOnCompletion { call.cancel() }
        call.execute().use { resp ->
            val src = resp.body?.source() ?: throw AiException("AI 没有返回内容")
            if (!resp.isSuccessful) {
                throw AiException("请求失败（${resp.code}）：${errorMessage(src.readUtf8())}")
            }
            var got = false
            val raw = StringBuilder()
            while (currentCoroutineContext().isActive) {
                val line = src.readUtf8Line() ?: break
                val t = line.trim()
                if (!t.startsWith("data:")) {
                    raw.append(line).append('\n')
                    continue
                }
                val payload = t.removePrefix("data:").trim()
                if (payload == "[DONE]" || payload.isEmpty()) continue
                val delta = runCatching {
                    val o = JSONObject(payload)
                    val c = o.optJSONArray("choices")?.optJSONObject(0)
                    c?.optJSONObject("delta")?.optString("content", "")?.takeIf { it.isNotEmpty() && it != "null" }
                        ?: c?.optJSONObject("message")?.optString("content", "")?.takeIf { it.isNotEmpty() && it != "null" }
                }.getOrNull()
                if (!delta.isNullOrEmpty()) {
                    got = true
                    emit(delta)
                }
            }
            if (!got) {
                // 非流式返回的兼容处理
                val content = runCatching {
                    JSONObject(raw.toString()).optJSONArray("choices")?.optJSONObject(0)
                        ?.optJSONObject("message")?.optString("content")
                }.getOrNull()
                if (!content.isNullOrEmpty()) emit(content) else throw AiException("AI 没有返回内容")
            }
        }
    }.flowOn(Dispatchers.IO)

    private fun errorMessage(s: String): String = runCatching {
        val o = JSONObject(s)
        o.optJSONObject("error")?.optString("message")?.takeIf { it.isNotEmpty() }
            ?: o.optString("error").takeIf { it.isNotEmpty() }
            ?: o.optString("message").takeIf { it.isNotEmpty() }
            ?: s.take(300)
    }.getOrElse { s.take(300).ifEmpty { "未知错误" } }

    fun prompt(q: Question, userAnswer: List<String>?): String {
        val sb = StringBuilder("请讲解下面这道${q.type.title}。\n\n【题干】\n${q.stem}\n\n【选项】\n")
        q.options.forEach { sb.append("${it.key}. ${it.text}\n") }
        sb.append("\n【正确答案】${q.answerDisplay}\n")
        if (!userAnswer.isNullOrEmpty()) {
            sb.append("【我的答案】${q.display(userAnswer)}${if (q.isCorrect(userAnswer)) "（答对了）" else "（答错了）"}\n")
        }
        q.explanation?.takeIf { it.isNotBlank() }?.let { sb.append("【参考解析】$it\n") }
        sb.append("\n请用 Markdown 按以下结构输出，总字数控制在 500 字以内：\n### 考点\n### 正确答案解析\n### 错误选项分析\n### 记忆技巧")
        if (!userAnswer.isNullOrEmpty() && !q.isCorrect(userAnswer)) sb.append("\n另外请特别指出我选错的原因和容易混淆的地方。")
        return sb.toString()
    }
}

/** AI 讲解对话状态 */
class AiChat(private val question: Question, private val ref: QRef, private val userAnswer: List<String>?) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var job: Job? = null

    val messages = mutableStateListOf<ChatMessage>()
    var streaming by mutableStateOf(false)
        private set
    var error by mutableStateOf<String?>(null)
        private set

    val visible: List<ChatMessage> get() = messages.filter { !it.hidden && it.role != "system" }
    val firstAnswer: String? get() = messages.firstOrNull { it.role == "assistant" }?.content

    fun begin() {
        if (messages.isNotEmpty()) return
        messages += ChatMessage("system", Settings.aiPrompt, hidden = true)
        messages += ChatMessage("user", AiClient.prompt(question, userAnswer), hidden = true)
        val cached = QuizStore.cachedAI(ref)
        if (!cached.isNullOrEmpty()) messages += ChatMessage("assistant", cached) else run()
    }

    fun regenerate() {
        if (streaming) return
        while (messages.size > 2) messages.removeAt(messages.size - 1)
        QuizStore.setCachedAI(null, ref)
        if (messages.isEmpty()) begin() else run()
    }

    fun ask(text: String) {
        val t = text.trim()
        if (t.isEmpty() || streaming) return
        messages += ChatMessage("user", t)
        run()
    }

    fun stop() {
        job?.cancel()
        streaming = false
        messages.removeAll { it.role == "assistant" && it.content.isEmpty() }
    }

    fun dispose() {
        stop()
    }

    private fun run() {
        error = null
        streaming = true
        val history = messages.toList()
        val first = messages.none { it.role == "assistant" }
        val msg = ChatMessage("assistant", "")
        messages += msg
        job = scope.launch {
            val sb = StringBuilder()
            AiClient.stream(history)
                .catch { e ->
                    error = e.message ?: "请求失败"
                }
                .collect { delta ->
                    sb.append(delta)
                    val i = messages.indexOfFirst { it.id == msg.id }
                    if (i >= 0) messages[i] = messages[i].copy(content = sb.toString())
                }
            streaming = false
            val i = messages.indexOfFirst { it.id == msg.id }
            if (sb.isEmpty()) {
                if (i >= 0) messages.removeAt(i)
            } else if (first && error == null) {
                QuizStore.setCachedAI(sb.toString(), ref)
            }
        }
    }

    companion object {
        fun test(scope: CoroutineScope, done: (Boolean, String) -> Unit) {
            scope.launch {
                val sb = StringBuilder()
                var err: String? = null
                AiClient.stream(listOf(ChatMessage("user", "请只回复：连接成功")), maxTokens = 20)
                    .catch { err = it.message ?: "请求失败" }
                    .collect { sb.append(it) }
                if (err != null) done(false, err!!) else done(true, "连接成功：" + sb.toString().take(40))
            }
        }
    }
}
