package com.shuati.app.data

import android.content.Context
import android.content.SharedPreferences
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue

data class AIPreset(val name: String, val baseURL: String, val model: String)

/** 设置（SharedPreferences 持久化，Compose 可观察） */
object Settings {
    const val DEFAULT_PROMPT = "你是一位耐心、专业的考试辅导老师。请用简洁清晰的中文讲解题目，重点说明考点、正确答案的依据，以及每个错误选项错在哪里，最后给出便于记忆的技巧。"

    val presets = listOf(
        AIPreset("DeepSeek", "https://api.deepseek.com/v1", "deepseek-chat"),
        AIPreset("通义千问", "https://dashscope.aliyuncs.com/compatible-mode/v1", "qwen-plus"),
        AIPreset("Kimi (月之暗面)", "https://api.moonshot.cn/v1", "moonshot-v1-8k"),
        AIPreset("智谱 GLM", "https://open.bigmodel.cn/api/paas/v4", "glm-4-flash"),
        AIPreset("硅基流动", "https://api.siliconflow.cn/v1", "deepseek-ai/DeepSeek-V3"),
        AIPreset("豆包 (火山方舟)", "https://ark.cn-beijing.volces.com/api/v3", "填写接入点ID"),
        AIPreset("OpenAI", "https://api.openai.com/v1", "gpt-4o-mini"),
        AIPreset("Claude", "https://api.anthropic.com/v1", "claude-sonnet-5-5")
    )

    private lateinit var prefs: SharedPreferences

    fun init(context: Context) {
        if (::prefs.isInitialized) return
        prefs = context.getSharedPreferences("settings", Context.MODE_PRIVATE)
        soundEnabledState.value = prefs.getBoolean("sound", true)
        hapticsEnabledState.value = prefs.getBoolean("haptics", true)
        autoRemoveState.value = prefs.getInt("autoRemove", 2)
        autoNextState.value = prefs.getBoolean("autoNext", false)
        baseUrlState.value = prefs.getString("aiBaseURL", "https://api.deepseek.com/v1") ?: ""
        modelState.value = prefs.getString("aiModel", "deepseek-chat") ?: ""
        keyState.value = prefs.getString("aiKey", "") ?: ""
        promptState.value = prefs.getString("aiPrompt", DEFAULT_PROMPT) ?: DEFAULT_PROMPT
        temperatureState.value = prefs.getFloat("aiTemp", 0.7f)
        webSearchState.value = prefs.getBoolean("webSearch", true)
        animatedState.value = prefs.getBoolean("animatedBackground", true)
        engineState.value = runCatching { SearchEngine.valueOf(prefs.getString("searchEngine", "bocha") ?: "bocha") }.getOrDefault(SearchEngine.bocha)
        searchKeyState.value = prefs.getString("searchKey_" + engineState.value.name, "") ?: ""
    }

    private val soundEnabledState = mutableStateOf(true)
    private val hapticsEnabledState = mutableStateOf(true)
    private val autoRemoveState = mutableStateOf(2)
    private val autoNextState = mutableStateOf(false)
    private val baseUrlState = mutableStateOf("")
    private val modelState = mutableStateOf("")
    private val keyState = mutableStateOf("")
    private val promptState = mutableStateOf(DEFAULT_PROMPT)
    private val temperatureState = mutableStateOf(0.7f)
    private val webSearchState = mutableStateOf(true)
    private val animatedState = mutableStateOf(true)
    private val engineState = mutableStateOf(SearchEngine.bocha)
    private val searchKeyState = mutableStateOf("")

    var soundEnabled: Boolean
        get() = soundEnabledState.value
        set(v) { soundEnabledState.value = v; prefs.edit().putBoolean("sound", v).apply() }
    var hapticsEnabled: Boolean
        get() = hapticsEnabledState.value
        set(v) { hapticsEnabledState.value = v; prefs.edit().putBoolean("haptics", v).apply() }
    var autoRemoveThreshold: Int
        get() = autoRemoveState.value
        set(v) { autoRemoveState.value = v; prefs.edit().putInt("autoRemove", v).apply() }
    var autoNextOnCorrect: Boolean
        get() = autoNextState.value
        set(v) { autoNextState.value = v; prefs.edit().putBoolean("autoNext", v).apply() }
    var aiBaseURL: String
        get() = baseUrlState.value
        set(v) { baseUrlState.value = v; prefs.edit().putString("aiBaseURL", v).apply() }
    var aiModel: String
        get() = modelState.value
        set(v) { modelState.value = v; prefs.edit().putString("aiModel", v).apply() }
    var aiKey: String
        get() = keyState.value
        set(v) { keyState.value = v; prefs.edit().putString("aiKey", v).apply() }
    var aiPrompt: String
        get() = promptState.value
        set(v) { promptState.value = v; prefs.edit().putString("aiPrompt", v).apply() }
    var aiTemperature: Float
        get() = temperatureState.value
        set(v) { temperatureState.value = v; prefs.edit().putFloat("aiTemp", v).apply() }

    var animatedBackground: Boolean
        get() = animatedState.value
        set(v) { animatedState.value = v; prefs.edit().putBoolean("animatedBackground", v).apply() }

    /** 允许 AI 联网搜索 */
    var webSearchEnabled: Boolean
        get() = webSearchState.value
        set(v) { webSearchState.value = v; prefs.edit().putBoolean("webSearch", v).apply() }
    var searchEngine: SearchEngine
        get() = engineState.value
        set(v) {
            engineState.value = v
            prefs.edit().putString("searchEngine", v.name).apply()
            searchKeyState.value = prefs.getString("searchKey_" + v.name, "") ?: ""
        }
    var searchKey: String
        get() = searchKeyState.value
        set(v) { searchKeyState.value = v; prefs.edit().putString("searchKey_" + engineState.value.name, v).apply() }

    val aiConfigured: Boolean
        get() = aiKey.isNotBlank() && aiBaseURL.isNotBlank() && aiModel.isNotBlank()

    /** 导出全部设置（含 Key），字段与 iOS 版一致 */
    fun backup() = BackupSettings(
        soundEnabled = soundEnabled, hapticsEnabled = hapticsEnabled, autoRemoveThreshold = autoRemoveThreshold,
        autoNextOnCorrect = autoNextOnCorrect, animatedBackground = animatedBackground,
        aiBaseURL = aiBaseURL, aiModel = aiModel, aiSystemPrompt = aiPrompt,
        aiTemperature = Math.round(aiTemperature * 100) / 100.0, aiKey = aiKey,
        webSearchEnabled = webSearchEnabled, searchEngine = searchEngine.name,
        searchKeys = SearchEngine.values().associate { it.name to (prefs.getString("searchKey_" + it.name, "") ?: "") }
    )

    fun apply(b: BackupSettings) {
        b.soundEnabled?.let { soundEnabled = it }
        b.hapticsEnabled?.let { hapticsEnabled = it }
        b.autoRemoveThreshold?.let { autoRemoveThreshold = it }
        b.autoNextOnCorrect?.let { autoNextOnCorrect = it }
        b.animatedBackground?.let { animatedBackground = it }
        b.aiBaseURL?.let { aiBaseURL = it }
        b.aiModel?.let { aiModel = it }
        b.aiSystemPrompt?.let { aiPrompt = it }
        b.aiTemperature?.let { aiTemperature = it.toFloat() }
        b.aiKey?.let { aiKey = it }
        b.webSearchEnabled?.let { webSearchEnabled = it }
        b.searchKeys?.forEach { (k, v) ->
            if (SearchEngine.values().any { it.name == k }) prefs.edit().putString("searchKey_$k", v).apply()
        }
        // 重新选择一次，让界面读到新的 Key
        searchEngine = SearchEngine.values().firstOrNull { it.name == b.searchEngine } ?: searchEngine
    }

    fun apply(p: AIPreset) {
        aiBaseURL = p.baseURL
        aiModel = p.model
    }
}
