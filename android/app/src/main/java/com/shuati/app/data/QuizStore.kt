package com.shuati.app.data

import android.content.Context
import android.net.Uri
import android.provider.OpenableColumns
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import java.io.File
import java.nio.charset.Charset
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale
import java.util.zip.ZipInputStream

/** 题库与学习数据的中心存储（单例） */
object QuizStore {
    private lateinit var appContext: Context
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val io = Dispatchers.IO
    val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }

    var banks by mutableStateOf<List<QuestionBank>>(emptyList())
        private set
    var user by mutableStateOf(UserData())
        private set
    var importNotice by mutableStateOf<ImportNotice?>(null)
    var isImporting by mutableStateOf(false)
        private set

    private var bankIndex = mapOf<String, QuestionBank>()
    private var questionIndex = mapOf<String, Map<String, Question>>()

    private val banksDir: File get() = File(appContext.filesDir, "Banks")
    private val userFile: File get() = File(appContext.filesDir, "userdata.json")

    fun init(context: Context) {
        if (::appContext.isInitialized) return
        appContext = context.applicationContext
        banksDir.mkdirs()
        runCatching { user = json.decodeFromString(UserData.serializer(), userFile.readText()) }
        loadBanks()
        seedSample()
    }

    // region 加载与保存

    private fun loadBanks() {
        val list = banksDir.listFiles()?.mapNotNull { dir ->
            val f = File(dir, "bank.json")
            if (!f.exists()) return@mapNotNull null
            runCatching { BankParser.parse(f.readText(), dir.name).copy(id = dir.name) }.getOrNull()
        } ?: emptyList()
        applyBanks(list.sortedByDescending { it.importedAt })
    }

    private fun applyBanks(list: List<QuestionBank>) {
        banks = list
        bankIndex = list.associateBy { it.id }
        questionIndex = list.associate { b -> b.id to b.questions.associateBy { it.id } }
    }

    private fun seedSample() {
        val prefs = appContext.getSharedPreferences("app", Context.MODE_PRIVATE)
        if (prefs.getBoolean("seeded", false)) return
        prefs.edit().putBoolean("seeded", true).apply()
        if (banks.isNotEmpty()) return
        val bank = runCatching { BankParser.parse(SampleBank.JSON, "示例题库") }.getOrNull() ?: return
        val b = bank.copy(importedAt = System.currentTimeMillis())
        writeBank(b)
        applyBanks(listOf(b) + banks)
    }

    private fun writeBank(b: QuestionBank) {
        val dir = File(banksDir, b.id).apply { mkdirs() }
        File(dir, "bank.json").writeText(json.encodeToString(QuestionBank.serializer(), b))
    }

    private fun saveUser() {
        val snapshot = user
        scope.launch(io) {
            runCatching {
                val tmp = File(userFile.parentFile, "userdata.tmp")
                tmp.writeText(json.encodeToString(UserData.serializer(), snapshot))
                tmp.renameTo(userFile)
            }
        }
    }

    private inline fun updateUser(block: (UserData) -> UserData) {
        user = block(user)
        saveUser()
    }

    // endregion

    // region 查询

    fun bank(id: String): QuestionBank? = bankIndex[id]
    fun question(ref: QRef): Question? = questionIndex[ref.bankId]?.get(ref.questionId)
    fun refs(bankId: String): List<QRef> = bank(bankId)?.questions?.map { QRef(bankId, it.id) } ?: emptyList()

    fun imageFile(q: Question, bankId: String): File? {
        val p = q.image?.takeIf { it.isNotBlank() } ?: return null
        val f = File(File(banksDir, bankId), p)
        return if (f.exists()) f else null
    }

    fun isFavorite(r: QRef) = user.favorites.containsKey(r.key)
    fun isWrong(r: QRef) = user.wrong.containsKey(r.key)
    fun wrongEntry(r: QRef) = user.wrong[r.key]
    fun record(r: QRef) = user.records[r.key]
    fun cachedAI(r: QRef) = user.aiCache[r.key]

    fun wrongRefs(bankId: String? = null): List<QRef> =
        user.wrong.entries.sortedByDescending { it.value.lastWrong }
            .mapNotNull { QRef.fromKey(it.key) }
            .filter { (bankId == null || it.bankId == bankId) && question(it) != null }

    fun favoriteRefs(bankId: String? = null): List<QRef> =
        user.favorites.entries.sortedByDescending { it.value }
            .mapNotNull { QRef.fromKey(it.key) }
            .filter { (bankId == null || it.bankId == bankId) && question(it) != null }

    fun stats(bankId: String): BankStats {
        val b = bank(bankId) ?: return BankStats(0, 0, 0, 0, 0)
        var answered = 0
        var correct = 0
        for (q in b.questions) {
            val r = user.records[QRef(bankId, q.id).key] ?: continue
            answered++
            if (r.correct) correct++
        }
        return BankStats(b.questions.size, answered, correct, wrongRefs(bankId).size, favoriteRefs(bankId).size)
    }

    val totalQuestions get() = banks.sumOf { it.questions.size }
    val wrongCount get() = wrongRefs().size
    val favoriteCount get() = favoriteRefs().size

    val overallAccuracy: Float
        get() {
            val attempts = user.records.values.sumOf { it.attempts }
            val correct = user.records.values.sumOf { it.correctCount }
            return if (attempts == 0) 0f else correct.toFloat() / attempts
        }

    val todayCount get() = user.daily[dayKey(System.currentTimeMillis())] ?: 0

    val streakDays: Int
        get() {
            val c = Calendar.getInstance()
            if ((user.daily[dayKey(c.timeInMillis)] ?: 0) == 0) c.add(Calendar.DAY_OF_YEAR, -1)
            var n = 0
            while ((user.daily[dayKey(c.timeInMillis)] ?: 0) > 0) {
                n++
                c.add(Calendar.DAY_OF_YEAR, -1)
            }
            return n
        }

    fun lastSevenDays(): List<Pair<String, Int>> {
        val names = arrayOf("日", "一", "二", "三", "四", "五", "六")
        return (6 downTo 0).map { off ->
            val c = Calendar.getInstance().apply { add(Calendar.DAY_OF_YEAR, -off) }
            names[c.get(Calendar.DAY_OF_WEEK) - 1] to (user.daily[dayKey(c.timeInMillis)] ?: 0)
        }
    }

    private val dayFmt = SimpleDateFormat("yyyy-MM-dd", Locale.US)
    fun dayKey(t: Long): String = dayFmt.format(t)

    fun sequenceIndex(bankId: String) = user.sequence[bankId] ?: 0

    // endregion

    // region 修改

    fun recordAnswer(ref: QRef, selected: List<String>, correct: Boolean) = updateUser { u ->
        val now = System.currentTimeMillis()
        val old = u.records[ref.key]
        val rec = AnswerRecord(selected, correct, now, (old?.attempts ?: 0) + 1, (old?.correctCount ?: 0) + if (correct) 1 else 0)
        val wrong = u.wrong.toMutableMap()
        val w = wrong[ref.key]
        if (correct) {
            if (w != null) {
                val streak = w.streak + 1
                val th = Settings.autoRemoveThreshold
                if (th > 0 && streak >= th) wrong.remove(ref.key) else wrong[ref.key] = w.copy(streak = streak)
            }
        } else {
            wrong[ref.key] = WrongEntry((w?.wrongCount ?: 0) + 1, 0, now, selected)
        }
        val day = dayKey(now)
        u.copy(
            records = u.records + (ref.key to rec),
            wrong = wrong,
            daily = u.daily + (day to (u.daily[day] ?: 0) + 1),
            dailyCorrect = if (correct) u.dailyCorrect + (day to (u.dailyCorrect[day] ?: 0) + 1) else u.dailyCorrect
        )
    }

    fun toggleFavorite(ref: QRef): Boolean {
        val now = !isFavorite(ref)
        updateUser { u -> u.copy(favorites = if (now) u.favorites + (ref.key to System.currentTimeMillis()) else u.favorites - ref.key) }
        return now
    }

    fun removeWrong(ref: QRef) = updateUser { it.copy(wrong = it.wrong - ref.key) }

    fun clearWrong(bankId: String? = null) = updateUser { u ->
        u.copy(wrong = if (bankId == null) emptyMap() else u.wrong.filterKeys { QRef.fromKey(it)?.bankId != bankId })
    }

    fun clearFavorites(bankId: String? = null) = updateUser { u ->
        u.copy(favorites = if (bankId == null) emptyMap() else u.favorites.filterKeys { QRef.fromKey(it)?.bankId != bankId })
    }

    fun clearAI() = updateUser { it.copy(aiCache = emptyMap()) }

    fun resetProgress(bankId: String) = updateUser { u ->
        u.copy(records = u.records.filterKeys { QRef.fromKey(it)?.bankId != bankId }, sequence = u.sequence - bankId)
    }

    fun resetAllRecords() = updateUser { it.copy(records = emptyMap(), sequence = emptyMap(), daily = emptyMap(), dailyCorrect = emptyMap()) }

    fun setSequenceIndex(i: Int, bankId: String) {
        if (user.sequence[bankId] == i) return
        updateUser { it.copy(sequence = it.sequence + (bankId to i)) }
    }

    fun setCachedAI(text: String?, ref: QRef) = updateUser {
        it.copy(aiCache = if (text == null) it.aiCache - ref.key else it.aiCache + (ref.key to text))
    }

    fun deleteBank(id: String) {
        File(banksDir, id).deleteRecursively()
        val keep: (String) -> Boolean = { QRef.fromKey(it)?.bankId != id }
        updateUser { u ->
            u.copy(
                records = u.records.filterKeys(keep), wrong = u.wrong.filterKeys(keep),
                favorites = u.favorites.filterKeys(keep), aiCache = u.aiCache.filterKeys(keep),
                sequence = u.sequence - id
            )
        }
        applyBanks(banks.filter { it.id != id })
    }

    fun renameBank(id: String, title: String) {
        val b = bank(id)?.copy(title = title) ?: return
        writeBank(b)
        applyBanks(banks.map { if (it.id == id) b else it })
    }

    // endregion

    // region 会话

    fun makeSession(bankId: String?, mode: QuizMode, recite: Boolean = false, custom: List<QRef>? = null, title: String? = null): QuizSession? {
        var start = 0
        val list: List<QRef> = when (mode) {
            QuizMode.Sequential -> {
                val id = bankId ?: return null
                refs(id).also { start = sequenceIndex(id).coerceIn(0, (it.size - 1).coerceAtLeast(0)) }
            }
            QuizMode.Random -> (if (bankId != null) refs(bankId) else banks.flatMap { refs(it.id) }).shuffled()
            is QuizMode.Chapter -> {
                val b = bank(bankId ?: return null) ?: return null
                b.questions.filter { it.chapter == mode.name }.map { QRef(b.id, it.id) }
            }
            QuizMode.Wrong -> custom ?: wrongRefs(bankId)
            QuizMode.Favorites -> custom ?: favoriteRefs(bankId)
            QuizMode.Custom -> (custom ?: emptyList()).filter { question(it) != null }
        }
        if (list.isEmpty()) return null
        val t = title ?: when {
            mode is QuizMode.Chapter -> mode.name
            bankId != null && (mode == QuizMode.Sequential || mode == QuizMode.Random) -> bank(bankId)?.title ?: mode.title
            bankId != null -> "${bank(bankId)?.title ?: ""} · ${mode.title}"
            else -> mode.title
        }
        return QuizSession(t, mode, bankId, list, start, recite)
    }

    // endregion

    // region 导入

    fun importUris(uris: List<Uri>) {
        if (uris.isEmpty()) return
        isImporting = true
        scope.launch {
            val imported = mutableListOf<QuestionBank>()
            val errors = mutableListOf<String>()
            withContext(io) {
                for (uri in uris) {
                    val name = displayName(uri)
                    try {
                        imported += importOne(uri, name)
                    } catch (e: Exception) {
                        errors += "$name：${e.message ?: "未知错误"}"
                    }
                }
            }
            isImporting = false
            if (imported.isNotEmpty()) {
                val ids = imported.map { it.id }.toSet()
                applyBanks(imported + banks.filter { it.id !in ids })
            }
            val total = imported.sumOf { it.questions.size }
            importNotice = if (errors.isEmpty()) {
                ImportNotice(true, "导入成功", "已导入 ${imported.size} 个题库，共 $total 道题")
            } else {
                val ok = if (imported.isEmpty()) "" else "成功导入 ${imported.size} 个题库（$total 题）。\n"
                ImportNotice(imported.isNotEmpty(), if (imported.isEmpty()) "导入失败" else "部分导入成功", ok + errors.joinToString("\n"))
            }
            if (imported.isNotEmpty()) Feedback.complete() else Feedback.wrong()
        }
    }

    private fun displayName(uri: Uri): String {
        runCatching {
            appContext.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
                if (c.moveToFirst()) return c.getString(0)
            }
        }
        return uri.lastPathSegment?.substringAfterLast('/') ?: "题库"
    }

    private fun importOne(uri: Uri, name: String): List<QuestionBank> {
        val bytes = appContext.contentResolver.openInputStream(uri)?.use { it.readBytes() }
            ?: throw Exception("无法读取文件")
        val base = name.substringBeforeLast('.')
        // ZIP 文件以 PK 开头
        val isZip = bytes.size > 4 && bytes[0] == 0x50.toByte() && bytes[1] == 0x4B.toByte()
        if (!isZip) {
            val b = BankParser.parse(String(bytes, Charsets.UTF_8), base).copy(importedAt = System.currentTimeMillis())
            save(b, null)
            return listOf(b)
        }
        val temp = File(appContext.cacheDir, "import-" + System.nanoTime()).apply { mkdirs() }
        try {
            unzip(bytes, temp)
            val jsons = temp.walkTopDown().filter { it.isFile && it.extension.equals("json", true) }.toList()
            val preferred = jsons.filter { it.name.equals("bank.json", true) }
            val candidates = (preferred.ifEmpty { jsons }).sortedBy { it.path }
            if (candidates.isEmpty()) throw Exception("压缩包中没有找到题库 JSON 文件")
            val result = mutableListOf<QuestionBank>()
            var last: Exception? = null
            for (f in candidates) {
                try {
                    val fallback = if (candidates.size == 1) base else f.nameWithoutExtension
                    val b = BankParser.parse(f.readText(), fallback).copy(importedAt = System.currentTimeMillis())
                    save(b, f.parentFile)
                    result += b
                } catch (e: Exception) {
                    last = e
                }
            }
            if (result.isEmpty() && last != null) throw last
            return result
        } finally {
            temp.deleteRecursively()
        }
    }

    private fun unzip(bytes: ByteArray, dest: File) {
        // 未设置 UTF-8 标记的文件名按 GBK 解码（Windows 中文压缩包）
        ZipInputStream(bytes.inputStream(), Charset.forName("GBK")).use { zis ->
            while (true) {
                val e = zis.nextEntry ?: break
                val n = e.name.replace('\\', '/')
                val parts = n.split('/').filter { it.isNotEmpty() }
                if (e.isDirectory || parts.isEmpty() || parts.contains("..") || parts.first() == "__MACOSX" ||
                    parts.last().startsWith("._") || parts.last() == ".DS_Store"
                ) continue
                val out = File(dest, parts.joinToString(File.separator))
                if (!out.canonicalPath.startsWith(dest.canonicalPath)) continue
                out.parentFile?.mkdirs()
                out.outputStream().use { zis.copyTo(it) }
            }
        }
    }

    private fun save(b: QuestionBank, assets: File?) {
        val dest = File(banksDir, b.id)
        dest.deleteRecursively()
        dest.mkdirs()
        assets?.listFiles()?.forEach { f ->
            if (!f.extension.equals("json", true)) f.copyRecursively(File(dest, f.name), overwrite = true)
        }
        File(dest, "bank.json").writeText(json.encodeToString(QuestionBank.serializer(), b))
    }

    // endregion
}
