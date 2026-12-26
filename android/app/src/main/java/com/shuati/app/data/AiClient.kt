package com.shuati.app.data

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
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

data class ChatMessage(
    val role: String,
    val content: String,
    val hidden: Boolean = false,
    val id: Long = nextId(),
    /** 推理模型的思考过程 */
    val reasoning: String = "",
    val toolCalls: List<ToolCall> = emptyList(),
    val toolCallId: String? = null,
    /** 界面上展示的联网搜索过程 */
    val activities: List<ToolActivity> = emptyList()
) {
    fun toJson(): JSONObject {
        val o = JSONObject().put("role", role).put("content", content)
        if (toolCalls.isNotEmpty()) {
            o.put("tool_calls", JSONArray().apply {
                toolCalls.forEach {
                    put(JSONObject().put("id", it.id).put("type", "function")
                        .put("function", JSONObject().put("name", it.name).put("arguments", it.arguments)))
                }
            })
            if (reasoning.isNotEmpty()) o.put("reasoning_content", reasoning)
        }
        toolCallId?.let { o.put("tool_call_id", it) }
        return o
    }
}

open class AiException(msg: String) : Exception(msg)
class AiHttpException(val code: Int, msg: String) : AiException("请求失败（$code）：$msg")

sealed class StreamEvent {
    data class Content(val text: String) : StreamEvent()
    data class Reasoning(val text: String) : StreamEvent()
    data class Tools(val calls: List<ToolCall>) : StreamEvent()
}

internal class AnswerFilter {
    private var pending = ""
    private var hidden = false
    fun push(text: String, final: Boolean = false): String = buildString {
        for (c in text) {
            pending += c
            val marker = if (hidden) "</think>" else "<think>"
            while (!marker.startsWith(pending, ignoreCase = true)) {
                if (!hidden) append(pending.first())
                pending = pending.drop(1)
            }
            if (marker.equals(pending, ignoreCase = true)) { pending = ""; hidden = !hidden }
        }
        if (final && !hidden) { append(pending); pending = "" }
    }
}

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

    /** 兼容旧调用：只关心正文 */
    fun stream(messages: List<ChatMessage>, provider: AIProvider, maxTokens: Int? = null,
               temperature: Double = Settings.aiTemperature.toDouble(), effort: String = ""): Flow<StreamEvent> =
        streamEvents(JSONArray().apply { messages.forEach { put(it.toJson()) } }, null, provider, maxTokens, temperature, effort)

    fun streamEvents(messages: JSONArray, tools: JSONArray?, provider: AIProvider?, maxTokens: Int? = null,
                     temperature: Double = Settings.aiTemperature.toDouble(), effort: String = ""): Flow<StreamEvent> = flow {
        if (provider == null || !provider.configured) throw AiException("还没有配置 AI 接口，请到「设置 → AI 讲解接口」填写 API 地址、密钥和模型")
        val url = endpoint(provider.baseURL) ?: throw AiException("API 地址格式不正确")
        val key = provider.apiKey.trim()
        val body = JSONObject().apply {
            put("model", provider.model.trim())
            put("stream", true)
            if (effort.isEmpty()) {
                put("temperature", temperature)
                if (maxTokens != null) put("max_tokens", maxTokens)
            } else {
                put("reasoning_effort", effort)
                if (maxTokens != null) put(if (provider.endpointURL?.host == "api.openai.com") "max_completion_tokens" else "max_tokens", 8192)
            }
            put("messages", messages)
            if (tools != null && tools.length() > 0) {
                put("tools", tools)
                put("tool_choice", "auto")
            }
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
            if (!resp.isSuccessful) throw AiHttpException(resp.code, errorMessage(src.readUtf8()))
            var got = false
            val raw = StringBuilder()
            val parts = sortedMapOf<Int, ToolCall>()

            fun collect(calls: JSONArray) {
                for (n in 0 until calls.length()) {
                    val c = calls.optJSONObject(n) ?: continue
                    val idx = if (c.has("index")) c.optInt("index") else n
                    var p = parts[idx] ?: ToolCall("", "", "")
                    c.optString("id").takeIf { it.isNotEmpty() && it != "null" }?.let { p = p.copy(id = it) }
                    c.optJSONObject("function")?.let { f ->
                        f.optString("name").takeIf { it.isNotEmpty() && it != "null" }?.let { p = p.copy(name = it) }
                        when (val a = f.opt("arguments")) {
                            is String -> p = p.copy(arguments = p.arguments + a)
                            is JSONObject -> p = p.copy(arguments = p.arguments + a.toString())
                        }
                    }
                    parts[idx] = p
                }
            }

            val filter = AnswerFilter()
            suspend fun handle(m: JSONObject) {
                (m.optString("reasoning_content").takeIf { it.isNotEmpty() && it != "null" }
                    ?: m.optString("reasoning").takeIf { it.isNotEmpty() && it != "null" })?.let {
                    got = true; emit(StreamEvent.Reasoning(it))
                }
                m.optJSONArray("tool_calls")?.let { got = true; collect(it) }
                m.optString("content").takeIf { it.isNotEmpty() && it != "null" }?.let {
                    got = true
                    val visible = filter.push(it)
                    if (visible.isNotEmpty()) emit(StreamEvent.Content(visible))
                }
            }

            while (currentCoroutineContext().isActive) {
                val line = src.readUtf8Line() ?: break
                val t = line.trim()
                if (!t.startsWith("data:")) {
                    raw.append(line).append('\n')
                    continue
                }
                val payload = t.removePrefix("data:").trim()
                if (payload == "[DONE]" || payload.isEmpty()) continue
                val c = runCatching { JSONObject(payload).optJSONArray("choices")?.optJSONObject(0) }.getOrNull() ?: continue
                (c.optJSONObject("delta") ?: c.optJSONObject("message"))?.let { handle(it) }
            }
            if (!got) {
                // 非流式返回的兼容处理
                val m = runCatching {
                    JSONObject(raw.toString()).optJSONArray("choices")?.optJSONObject(0)?.optJSONObject("message")
                }.getOrNull()
                if (m != null) handle(m)
                if (!got) throw AiException("AI 没有返回内容")
            }
            val tail = filter.push("", final = true)
            if (tail.isNotEmpty()) emit(StreamEvent.Content(tail))
            val calls = parts.values.filter { it.name.isNotEmpty() }.mapIndexed { i, c ->
                if (c.id.isEmpty()) c.copy(id = "call_${i}_${System.currentTimeMillis()}") else c
            }
            if (calls.isNotEmpty()) emit(StreamEvent.Tools(calls))
        }
    }.flowOn(Dispatchers.IO)

    fun errorMessage(s: String): String = runCatching {
        val o = JSONObject(s)
        o.optJSONObject("error")?.optString("message")?.takeIf { it.isNotEmpty() }
            ?: o.optString("error").takeIf { it.isNotEmpty() }
            ?: o.optString("message").takeIf { it.isNotEmpty() }
            ?: s.take(300)
    }.getOrElse { s.take(300).ifEmpty { "未知错误" } }

    fun prompt(q: Question, userAnswer: List<String>?): String {
        if (q.type.isSubjective) {
            val s = StringBuilder("请讲解下面这道${q.type.title}。\n\n【题目】\n${q.stem}\n")
            s.append(if (q.answer.isEmpty()) "\n（题库没有提供参考答案，请先给出准确、完整的答案）\n" else "\n【参考答案】\n${q.answerDisplay}\n")
            q.explanation?.takeIf { it.isNotBlank() }?.let { s.append("【参考解析】$it\n") }
            s.append("\n请用 Markdown 按以下结构输出，总字数控制在 500 字以内：\n### 考点\n### 答案要点\n### 解析\n### 记忆技巧")
            return s.toString()
        }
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

    /** 发送给模型的系统提示：用户自定义提示 + 格式约定 + 联网说明 */
    fun systemContent(tools: Boolean): String {
        val sb = StringBuilder(Settings.aiPrompt)
        sb.append("\n\n输出格式：使用 Markdown；数学公式用 LaTeX，行内公式写在 \$...\$ 中，独立公式写在 \$\$...\$\$ 中；对比类内容可使用 Markdown 表格；代码放在代码块中。")
        if (tools) {
            sb.append("\n\n今天是 ${AiTools.today()}。你可以调用 web_search 联网搜索、fetch_page 阅读网页。题目涉及较新的时事、政策、会议精神、法规或数据，或你不确定答案依据时，请先搜索核实再作答，并在回答末尾用「参考来源」列出所用链接（Markdown 链接格式）；常识性内容不必搜索。")
        }
        return sb.toString()
    }
}

/** AI 讲解对话状态 */
class AiChat private constructor(
    private val firstPrompt: () -> String,
    private val loadCache: () -> String?,
    private val saveCache: (String?) -> Unit,
    private val questionRef: QRef? = null,
    private val logID: String = java.util.UUID.randomUUID().toString()
) {
    /** 题目讲解 */
    constructor(question: Question, ref: QRef, userAnswer: List<String>?, logID: String? = null) : this(
        { AiClient.prompt(question, userAnswer) },
        { QuizStore.cachedAI(ref) },
        { QuizStore.setCachedAI(it, ref) }, ref, logID ?: java.util.UUID.randomUUID().toString()
    )

    companion object {
        /** 考试分析 */
        fun forExam(examId: String) = AiChat(
            { QuizStore.exam(examId)?.let { r -> ExamReport(r, QuizStore.exams).aiPrompt() } ?: "" },
            { QuizStore.exam(examId)?.aiAnalysis },
            { QuizStore.setExamAnalysis(it, examId) }
        )

        fun test(scope: CoroutineScope, provider: AIProvider, done: (Boolean, String) -> Unit) {
            scope.launch {
                val sb = StringBuilder()
                var err: String? = null
                AiClient.stream(listOf(ChatMessage("user", "请只回复：连接成功")), provider, maxTokens = 20)
                    .catch { err = it.message ?: "请求失败" }
                    .collect { if (it is StreamEvent.Content) sb.append(it.text) }
                if (err != null) done(false, err!!) else done(true, "连接成功：" + sb.toString().take(40))
            }
        }
    }

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var job: Job? = null
    private var toolsUnsupported = false

    val messages = mutableStateListOf<ChatMessage>()
    var streaming by mutableStateOf(false)
        private set
    var error by mutableStateOf<String?>(null)
        private set

    val visible: List<ChatMessage> get() = messages.filter { !it.hidden && it.role != "system" }
    val firstAnswer: String? get() = messages.firstOrNull { it.role == "assistant" && !it.hidden }?.content

    fun begin() {
        if (messages.isNotEmpty()) return
        messages += ChatMessage("system", Settings.aiPrompt, hidden = true)
        messages += ChatMessage("user", firstPrompt(), hidden = true)
        val cached = loadCache()?.let { AnswerFilter().push(it, final = true) }
        questionRef?.let { QuizStore.recordAI(if (cached.isNullOrEmpty()) "ask" else "cache", it, logID) }
        if (!cached.isNullOrEmpty()) messages += ChatMessage("assistant", cached) else run()
    }

    fun regenerate() {
        if (streaming) return
        while (messages.size > 2) messages.removeAt(messages.size - 1)
        saveCache(null)
        if (messages.isEmpty()) begin() else {
            questionRef?.let { QuizStore.recordAI("retry", it, logID) }
            run()
        }
    }

    fun ask(text: String) {
        val t = text.trim()
        if (t.isEmpty() || streaming) return
        questionRef?.let { QuizStore.recordAI("follow", it, logID) }
        messages += ChatMessage("user", t)
        run()
    }

    fun stop() {
        job?.cancel()
        job = null
        streaming = false
        messages.removeAll { it.role == "assistant" && !it.hidden && it.content.isEmpty() && it.activities.isEmpty() && it.reasoning.isEmpty() }
    }

    fun dispose() {
        stop()
    }

    private fun indexOf(id: Long) = messages.indexOfFirst { it.id == id }

    private fun update(id: Long, f: (ChatMessage) -> ChatMessage) {
        val i = indexOf(id)
        if (i >= 0) messages[i] = f(messages[i])
    }

    private var lastProvider: AIProvider? = null

    private fun run() {
        val provider = Settings.providers.active
        if (provider != lastProvider) toolsUnsupported = false
        lastProvider = provider
        error = null
        streaming = true
        val isFirst = messages.none { it.role == "assistant" && !it.hidden }
        val answer = ChatMessage("assistant", "")
        messages += answer
        val aid = answer.id
        job = scope.launch {
            var rounds = 0
            var allowTools = true
            try {
                while (true) {
                    val ai = indexOf(aid)
                    if (ai < 0) return@launch
                    val useTools = allowTools && !toolsUnsupported && WebSearch.isAvailable() && rounds < 4
                    val api = JSONArray()
                    messages.subList(0, ai).forEachIndexed { i, m ->
                        val o = m.toJson()
                        if (i == 0 && m.role == "system") o.put("content", AiClient.systemContent(useTools))
                        api.put(o)
                    }
                    val text = StringBuilder()
                    val reasoning = StringBuilder()
                    var calls = emptyList<ToolCall>()
                    try {
                        AiClient.streamEvents(api, if (useTools) AiTools.definitions() else null, provider, effort = Settings.teacherEffort).collect { ev ->
                            when (ev) {
                                is StreamEvent.Content -> {
                                    text.append(ev.text)
                                    update(aid) { it.copy(content = it.content + ev.text) }
                                }
                                is StreamEvent.Reasoning -> {
                                    if (useTools) reasoning.append(ev.text)
                                }
                                is StreamEvent.Tools -> calls = ev.calls
                            }
                        }
                    } catch (e: AiHttpException) {
                        // 部分接口不支持 tools 参数：去掉工具重试一次
                        if (useTools && text.isEmpty() && e.code in listOf(400, 404, 422, 500, 501)) {
                            toolsUnsupported = true
                            allowTools = false
                            continue
                        }
                        throw e
                    }
                    if (useTools && calls.isNotEmpty()) {
                        rounds++
                        val at = indexOf(aid)
                        if (at < 0) return@launch
                        messages.add(at, ChatMessage("assistant", text.toString(), hidden = true, reasoning = reasoning.toString(), toolCalls = calls))
                        val results = calls.map { c ->
                            async {
                                AiTools.execute(c,
                                    onStart = { act -> update(aid) { it.copy(activities = it.activities + act) } },
                                    onUpdate = { act -> update(aid) { m -> m.copy(activities = m.activities.map { if (it.id == act.id) act else it }) } })
                            }
                        }.awaitAll()
                        val pos = indexOf(aid)
                        if (pos < 0) return@launch
                        calls.forEachIndexed { k, c ->
                            messages.add(pos + k, ChatMessage("tool", results[k], hidden = true, toolCallId = c.id))
                        }
                        continue
                    }
                    break
                }
                finish(aid, isFirst, null)
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                finish(aid, isFirst, e.message ?: "请求失败")
            }
        }
    }

    private fun finish(aid: Long, isFirst: Boolean, err: String?) {
        streaming = false
        val i = indexOf(aid)
        if (i < 0) return
        val m = messages[i]
        when {
            err != null -> {
                error = err
                if (m.content.isEmpty() && m.activities.isEmpty()) messages.removeAt(i)
            }
            m.content.isEmpty() -> {
                error = "AI 没有返回内容"
                if (m.activities.isEmpty()) messages.removeAt(i)
            }
            isFirst -> saveCache(m.content)
        }
    }

}
