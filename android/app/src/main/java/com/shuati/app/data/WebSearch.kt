package com.shuati.app.data

import android.text.Html
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONArray
import org.json.JSONObject
import java.nio.charset.Charset
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicLong

private val idGen = AtomicLong(System.currentTimeMillis())
fun nextId(): Long = idGen.incrementAndGet()

enum class SearchEngine(val title: String, val keyHint: String) {
    bocha("博查 Bocha", "在 open.bochaai.com 获取，sk-..."),
    zhipu("智谱 Web Search", "在 bigmodel.cn 获取；AI 接口用智谱时可留空"),
    deepseek("DeepSeek · 搜索与网页抓取", "DeepSeek 官方 Key · 使用官方 AI 接口可留空"),
    tavily("Tavily", "在 tavily.com 获取，tvly-...")
}

data class SearchResult(val title: String, val url: String, val snippet: String, val site: String? = null, val date: String? = null)

data class ToolCall(val id: String, val name: String, val arguments: String)

/** 界面上展示的联网过程 */
data class ToolActivity(
    val kind: String,          // search / fetch
    val title: String,
    val status: Int = RUNNING,
    val detail: String = "",
    val sources: List<SearchResult> = emptyList(),
    val id: Long = nextId()
) {
    companion object {
        const val RUNNING = 0
        const val DONE = 1
        const val FAILED = 2
    }
}

object WebSearch {
    private const val UA = "Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Mobile Safari/537.36"
    private val client = OkHttpClient.Builder()
        .connectTimeout(20, TimeUnit.SECONDS)
        .readTimeout(30, TimeUnit.SECONDS)
        .build()

    fun deepKey(): String {
        val key = Settings.deepSearchKey()
        if (key.isNotEmpty()) return key
        val p = Settings.providers.active ?: return ""
        val url = p.endpointURL ?: return ""
        return if (url.scheme.equals("https", true) && url.host.equals("api.deepseek.com", true) && url.port in listOf(-1, 443)) p.apiKey.trim() else ""
    }

    fun effectiveKey(): String {
        if (Settings.searchEngine == SearchEngine.deepseek) return deepKey()
        val k = Settings.searchKey.trim()
        if (k.isNotEmpty()) return k
        val provider = Settings.providers.active ?: return ""
        val host = provider.endpointURL?.host?.lowercase() ?: return ""
        if (Settings.searchEngine == SearchEngine.zhipu && (host == "bigmodel.cn" || host.endsWith(".bigmodel.cn"))) return provider.apiKey.trim()
        return ""
    }

    fun isAvailable(): Boolean = Settings.webSearchEnabled && effectiveKey().isNotEmpty()

    suspend fun search(query: String): List<SearchResult> = withContext(Dispatchers.IO) {
        val key = effectiveKey()
        if (key.isEmpty()) throw AiException("未配置搜索 Key")
        val (url, body) = when (Settings.searchEngine) {
            SearchEngine.deepseek -> "https://api.deepseek.com/v1/tools/search" to JSONObject().put("query", query).put("count", 8)
            SearchEngine.bocha -> "https://api.bochaai.com/v1/web-search" to
                JSONObject().put("query", query).put("summary", true).put("count", 8).put("freshness", "noLimit")
            SearchEngine.zhipu -> "https://open.bigmodel.cn/api/paas/v4/web_search" to
                JSONObject().put("search_query", query.take(70)).put("search_engine", "search_std").put("count", 8).put("search_intent", false)
            SearchEngine.tavily -> "https://api.tavily.com/search" to
                JSONObject().put("query", query).put("max_results", 8).put("search_depth", "basic").put("include_answer", false)
        }
        val req = Request.Builder().url(url)
            .post(body.toString().toRequestBody("application/json".toMediaType()))
            .header("Authorization", "Bearer $key")
            .build()
        client.newCall(req).execute().use { resp ->
            val text = resp.body?.string().orEmpty()
            if (!resp.isSuccessful) throw AiHttpException(resp.code, AiClient.errorMessage(text))
            parse(text)
        }
    }

    /** 兼容多家返回格式：递归寻找包含 url/link 字段的对象数组 */
    fun parse(text: String): List<SearchResult> {
        val out = mutableListOf<SearchResult>()
        fun walk(v: Any?) {
            if (out.isNotEmpty()) return
            when (v) {
                is JSONArray -> {
                    val objs = (0 until v.length()).mapNotNull { v.optJSONObject(it) }
                    if (objs.any { it.has("url") || it.has("link") }) {
                        objs.forEach { d ->
                            val u = d.optString("url").ifEmpty { d.optString("link") }
                            if (!u.startsWith("http")) return@forEach
                            out += SearchResult(
                                title = d.optString("name").ifEmpty { d.optString("title") }.ifEmpty { u },
                                url = u,
                                snippet = d.optString("summary").ifEmpty { d.optString("content") }.ifEmpty { d.optString("snippet") },
                                site = d.optString("siteName").ifEmpty { d.optString("media") }.ifEmpty { d.optString("site_name") }.ifEmpty { null },
                                date = d.optString("datePublished").ifEmpty { d.optString("publish_date") }.ifEmpty { d.optString("date") }.ifEmpty { null }
                            )
                        }
                    } else {
                        for (i in 0 until v.length()) walk(v.opt(i))
                    }
                }
                is JSONObject -> v.keys().forEach { walk(v.opt(it)) }
            }
        }
        walk(runCatching { JSONObject(text) }.getOrNull())
        return out.take(8)
    }

    suspend fun fetchPage(url: String): String = withContext(Dispatchers.IO) {
        val u = url.trim()
        if (!u.startsWith("http://", true) && !u.startsWith("https://", true)) throw AiException("网址格式不正确")
        if (Settings.searchEngine == SearchEngine.deepseek) {
            val key = deepKey()
            if (key.isEmpty()) throw AiException("缺少 DeepSeek Key")
            val request = Request.Builder().url("https://api.deepseek.com/v1/tools/fetch")
                .post(JSONObject().put("url", u).toString().toRequestBody("application/json".toMediaType()))
                .header("Authorization", "Bearer $key").build()
            return@withContext client.newCall(request).execute().use { response ->
                if (!response.isSuccessful) throw AiHttpException(response.code, "DeepSeek 网页抓取失败")
                JSONObject(response.body?.string().orEmpty()).optString("content")
                    .ifBlank { throw AiException("DeepSeek 未取得网页正文") }
            }
        }
        val req = Request.Builder().url(u).header("User-Agent", UA).header("Accept-Language", "zh-CN,zh;q=0.9,en;q=0.6").build()
        client.newCall(req).execute().use { resp ->
            if (!resp.isSuccessful) throw AiHttpException(resp.code, "网页无法打开")
            val bytes = resp.body?.bytes() ?: ByteArray(0)
            val ct = resp.header("Content-Type").orEmpty().lowercase()
            val head = String(bytes, 0, minOf(bytes.size, 2048), Charsets.UTF_8).lowercase()
            val cs = if (ct.contains("gb") || head.contains("charset=gb") || head.contains("charset=\"gb")) Charset.forName("GB18030") else Charsets.UTF_8
            htmlToText(String(bytes, cs))
        }
    }

    fun htmlToText(html: String): String {
        var s = html
        listOf("<script[\\s\\S]*?</script>", "<style[\\s\\S]*?</style>", "<noscript[\\s\\S]*?</noscript>", "<svg[\\s\\S]*?</svg>",
            "<!--[\\s\\S]*?-->", "<head[\\s\\S]*?</head>", "<nav[\\s\\S]*?</nav>", "<footer[\\s\\S]*?</footer>")
            .forEach { s = s.replace(Regex(it, RegexOption.IGNORE_CASE), " ") }
        s = s.replace(Regex("<(br|/p|/div|/li|/h[1-6]|/tr)[^>]*>", RegexOption.IGNORE_CASE), "\n")
        s = s.replace(Regex("<[^>]+>"), " ")
        s = s.replace("&nbsp;", " ")
        s = s.lines().joinToString("\n") { line ->
            @Suppress("DEPRECATION")
            if (line.contains('&')) Html.fromHtml(line).toString() else line
        }
        s = s.replace(Regex("[ \\t\\u00A0\\u3000]+"), " ")
        s = s.replace(Regex("\\s*\\n\\s*"), "\n")
        return s.trim()
    }
}

/** 提供给 AI 的工具 */
object AiTools {
    fun definitions(): JSONArray = JSONArray()
        .put(tool("web_search", "联网搜索。当题目涉及较新的时事、政策、会议精神、法规修订、统计数据，或你对相关知识不确定时调用；常识性内容无需搜索。",
            "query", "搜索关键词，精炼准确，例如题干中的关键表述"))
        .put(tool("fetch_page", "打开网页读取正文。当搜索摘要信息不足、需要核对原文时使用。", "url", "网页地址（来自搜索结果）"))

    private fun tool(name: String, desc: String, param: String, paramDesc: String) = JSONObject()
        .put("type", "function")
        .put("function", JSONObject()
            .put("name", name)
            .put("description", desc)
            .put("parameters", JSONObject()
                .put("type", "object")
                .put("properties", JSONObject().put(param, JSONObject().put("type", "string").put("description", paramDesc)))
                .put("required", JSONArray().put(param))))

    fun today(): String = SimpleDateFormat("yyyy年M月d日", Locale.CHINA).format(Date())

    private fun arg(call: ToolCall, name: String): String =
        runCatching { JSONObject(call.arguments).optString(name) }.getOrNull()?.takeIf { it.isNotEmpty() }
            ?: call.arguments.trim('{', '}', '"', ' ', '\n')

    /** 执行工具，返回给模型的文本；onStart/onUpdate 刷新界面上的过程卡片 */
    suspend fun execute(call: ToolCall, onStart: (ToolActivity) -> Unit, onUpdate: (ToolActivity) -> Unit): String {
        when (call.name) {
            "web_search" -> {
                val q = arg(call, "query")
                var act = ToolActivity("search", q)
                onStart(act)
                return try {
                    val list = WebSearch.search(q)
                    act = act.copy(status = ToolActivity.DONE, sources = list, detail = if (list.isEmpty()) "没有找到结果" else "找到 ${list.size} 条结果")
                    onUpdate(act)
                    if (list.isEmpty()) "没有搜索到与「$q」相关的结果。" else buildString {
                        append("搜索「$q」的结果（今天是 ${today()}）：\n")
                        list.forEachIndexed { i, r ->
                            append("\n[${i + 1}] ${r.title}\n链接：${r.url}\n")
                            if (!r.date.isNullOrEmpty()) append("日期：${r.date}\n")
                            append("摘要：${r.snippet.take(600)}\n")
                        }
                    }
                } catch (e: Exception) {
                    if (e is kotlinx.coroutines.CancellationException) throw e
                    act = act.copy(status = ToolActivity.FAILED, detail = e.message ?: "搜索失败")
                    onUpdate(act)
                    "搜索失败：${e.message}。请根据已有知识作答，并说明未能联网核实。"
                }
            }
            "fetch_page" -> {
                val u = arg(call, "url")
                var act = ToolActivity("fetch", runCatching { java.net.URI(u).host }.getOrNull() ?: u)
                onStart(act)
                return try {
                    val text = WebSearch.fetchPage(u)
                    act = act.copy(status = ToolActivity.DONE, detail = "已读取 ${minOf(text.length, 6000)} 字")
                    onUpdate(act)
                    if (text.isEmpty()) "网页没有可读取的正文。" else "网页 $u 的正文（节选）：\n" + text.take(6000)
                } catch (e: Exception) {
                    if (e is kotlinx.coroutines.CancellationException) throw e
                    act = act.copy(status = ToolActivity.FAILED, detail = e.message ?: "网页读取失败")
                    onUpdate(act)
                    "网页读取失败：${e.message}"
                }
            }
            else -> return "未知工具：${call.name}"
        }
    }
}
