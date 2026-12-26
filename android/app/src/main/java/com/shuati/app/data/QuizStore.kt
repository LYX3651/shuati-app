package com.shuati.app.data

import android.content.Context
import android.net.Uri
import android.provider.OpenableColumns
import com.shuati.app.BuildConfig
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.json.Json
import java.io.BufferedInputStream
import java.io.File
import java.io.InputStream
import java.nio.charset.Charset
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale
import java.util.zip.ZipInputStream

/** 题库与学习数据的中心存储（单例） */
object QuizStore {
    private lateinit var appContext: Context
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    /** 单线程：保证多次保存、导入、恢复按顺序落盘 */
    private val io = Dispatchers.IO.limitedParallelism(1)
    val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }

    var banks by mutableStateOf<List<QuestionBank>>(emptyList())
        private set
    var user by mutableStateOf(UserData())
        private set
    /** 考试记录（新 → 旧） */
    var exams by mutableStateOf<List<ExamRecord>>(emptyList())
        private set
    var importNotice by mutableStateOf<ImportNotice?>(null)
    var isImporting by mutableStateOf(false)
        private set
    /** 等待确认的全局备份 */
    var pendingRestore by mutableStateOf<PendingRestore?>(null)
        private set
    /** 每次恢复后加一，界面据此回到首页 */
    var restoreCount by mutableIntStateOf(0)
        private set

    private var bankIndex = mapOf<String, QuestionBank>()
    private var questionIndex = mapOf<String, Map<String, Question>>()

    private val banksDir: File get() = File(appContext.filesDir, "Banks")
    private val userFile: File get() = File(appContext.filesDir, "userdata.json")
    private val examsFile: File get() = File(appContext.filesDir, "exams.json")

    // 统计缓存：user / banks 变化时失效，避免每次重组都重复遍历排序
    private var cacheUser: UserData? = null
    private var cacheBanks: List<QuestionBank>? = null
    private val wrongCache = HashMap<String, List<QRef>>()
    private val favCache = HashMap<String, List<QRef>>()
    private val statsCache = HashMap<String, BankStats>()
    private var accuracyCache: Float? = null

    private fun validateCache() {
        val u = user
        val b = banks
        if (cacheUser !== u || cacheBanks !== b) {
            cacheUser = u; cacheBanks = b
            wrongCache.clear(); favCache.clear(); statsCache.clear(); accuracyCache = null
        }
    }

    /** 顺序练习进度：翻题时频繁变化，不触发重组，保存时合并 */
    private val sequenceOverrides = HashMap<String, Int>()
    private var saveJob: Job? = null

    fun init(context: Context) {
        if (::appContext.isInitialized) return
        appContext = context.applicationContext
        BackupCodec.recoverIfNeeded(banksDir)
        banksDir.mkdirs()
        runCatching { user = withStudyEstimate(json.decodeFromString(UserData.serializer(), userFile.readText())) }
        runCatching { exams = json.decodeFromString(ListSerializer(ExamRecord.serializer()), examsFile.readText()).sortedByDescending { it.date } }
        loadBanks()
        seedSample()
        publishWidget()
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

    /** 合并短时间内的多次修改，后台写入，避免答题时卡顿 */
    private fun saveUser() {
        saveJob?.cancel()
        saveJob = scope.launch {
            delay(600)
            flushSave()
        }
    }

    fun flushSave() {
        saveJob?.cancel()
        saveJob = null
        if (!::appContext.isInitialized) return
        val snapshot = user.copy(sequence = user.sequence + sequenceOverrides)
        scope.launch(io) {
            runCatching {
                val tmp = File(userFile.parentFile, "userdata.tmp")
                tmp.writeText(json.encodeToString(UserData.serializer(), snapshot))
                tmp.renameTo(userFile)
            }
        }
        publishWidget()
    }

    /** 把最新统计交给桌面小组件 */
    private fun publishWidget() {
        val last = HashMap<String, Long>()
        user.records.forEach { (k, r) ->
            val id = QRef.fromKey(k)?.bankId ?: return@forEach
            if (r.date > (last[id] ?: 0L)) last[id] = r.date
        }
        val snap = WidgetSnapshot(user.daily, user.dailyCorrect, wrongCount, banks.map { b ->
            val s = stats(b.id)
            WidgetBank(b.title, s.total, s.answered, last[b.id] ?: 0L)
        })
        scope.launch(io) { WidgetSnapshot.save(appContext, snap) }
    }

    private fun saveExams() {
        val snapshot = exams
        scope.launch(io) {
            runCatching {
                val tmp = File(examsFile.parentFile, "exams.tmp")
                tmp.writeText(json.encodeToString(ListSerializer(ExamRecord.serializer()), snapshot))
                tmp.renameTo(examsFile)
            }
        }
    }

    fun addExam(r: ExamRecord) {
        exams = (listOf(r) + exams).take(200)
        saveExams()
    }

    fun deleteExam(id: String) {
        exams = exams.filter { it.id != id }
        saveExams()
    }

    fun setExamAnalysis(text: String?, id: String) {
        exams = exams.map { if (it.id == id) it.copy(aiAnalysis = text) else it }
        saveExams()
    }

    fun exam(id: String): ExamRecord? = exams.firstOrNull { it.id == id }
    val examAverage: Int get() = if (exams.isEmpty()) 0 else Math.round(exams.sumOf { it.score }.toFloat() / exams.size)
    val examBest: Int get() = exams.maxOfOrNull { it.score } ?: 0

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

    /** 有错题的题库（按题库分组） */
    val wrongGroups: List<BankGroup>
        get() = banks.map { BankGroup(it.id, it.title, wrongRefs(it.id).size) }.filter { it.count > 0 }

    /** 有收藏的题库（按题库分组） */
    val favoriteGroups: List<BankGroup>
        get() = banks.map { BankGroup(it.id, it.title, favoriteRefs(it.id).size) }.filter { it.count > 0 }

    /** 可用于考试的题目：填空、简答无法自动判分，不参与抽题 */
    fun examPool(bankId: String?): List<QRef> =
        (if (bankId == null) banks else banks.filter { it.id == bankId }).flatMap { b ->
            b.questions.filter { !it.type.isSubjective }.map { QRef(b.id, it.id) }
        }

    fun examPoolCount(bankId: String?): Int =
        (if (bankId == null) banks else banks.filter { it.id == bankId }).sumOf { b -> b.questions.count { !it.type.isSubjective } }

    fun isFavorite(r: QRef) = user.favorites.containsKey(r.key)
    fun isWrong(r: QRef) = user.wrong.containsKey(r.key)
    fun wrongEntry(r: QRef) = user.wrong[r.key]
    fun record(r: QRef) = user.records[r.key]
    fun cachedAI(r: QRef) = user.aiCache[r.key]

    fun wrongRefs(bankId: String? = null): List<QRef> {
        validateCache()
        val k = bankId ?: "*"
        wrongCache[k]?.let { return it }
        val all = wrongCache["*"] ?: user.wrong.entries.sortedByDescending { it.value.lastWrong }
            .mapNotNull { QRef.fromKey(it.key) }
            .filter { question(it) != null }
            .also { wrongCache["*"] = it }
        return (if (bankId == null) all else all.filter { it.bankId == bankId }).also { wrongCache[k] = it }
    }

    fun favoriteRefs(bankId: String? = null): List<QRef> {
        validateCache()
        val k = bankId ?: "*"
        favCache[k]?.let { return it }
        val all = favCache["*"] ?: user.favorites.entries.sortedByDescending { it.value }
            .mapNotNull { QRef.fromKey(it.key) }
            .filter { question(it) != null }
            .also { favCache["*"] = it }
        return (if (bankId == null) all else all.filter { it.bankId == bankId }).also { favCache[k] = it }
    }

    fun stats(bankId: String): BankStats {
        validateCache()
        return statsCache.getOrPut(bankId) { computeStats(bankId) }
    }

    private fun computeStats(bankId: String): BankStats {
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
            validateCache()
            accuracyCache?.let { return it }
            val attempts = user.records.values.sumOf { it.attempts }
            val correct = user.records.values.sumOf { it.correctCount }
            return (if (attempts == 0) 0f else correct.toFloat() / attempts).also { accuracyCache = it }
        }

    val todayCount get() = user.daily[dayKey(System.currentTimeMillis())] ?: 0
    val todayStudyMinutes get() = ((user.studyMs[dayKey(System.currentTimeMillis())] ?: 0L) / 60000).toInt()
    val totalStudyMinutes get() = (user.studyMs.values.sum() / 60000).toInt()

    /** 记录在答题、考试、背题界面停留的前台时长 */
    fun addStudyTime(ms: Long) {
        if (ms <= 0) return
        val day = dayKey(System.currentTimeMillis())
        updateUser { it.copy(studyMs = it.studyMs + (day to (it.studyMs[day] ?: 0L) + ms)) }
    }

    /** 0.3.7 的时长字段单位混乱，已弃用；首次升级时按使用日志里的思考时长估算历史 */
    private fun withStudyEstimate(u: UserData): UserData =
        if (u.studyMs.isNotEmpty()) u
        else u.copy(studyMs = u.studyLog.filter { it.durationMs > 0 }.groupBy { dayKey(it.at) }
            .mapValues { (_, v) -> v.sumOf { it.durationMs } })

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

    fun sequenceIndex(bankId: String) = sequenceOverrides[bankId] ?: user.sequence[bankId] ?: 0

    // endregion

    // region 修改

    fun recordStudy(actions: List<StudyAction>) {
        if (actions.isEmpty()) return
        updateUser { original ->
            val ids = actions.map { it.id }.toSet()
            val (previous, retained) = original.studyLog.partition { it.id in ids }
            var u = original


            val entries = actions.map { a ->
                a.correct?.let { u = applyAnswer(u, a.ref, a.selected, it, a.durationMs) }
                val ai = previous.firstOrNull { it.id == a.id && it.key == a.ref.key }?.ai.orEmpty()
                a.entry(bank(a.ref.bankId)?.title ?: a.ref.bankId, u.records[a.ref.key], ai)
            }
            u.copy(studyLog = (retained + entries).takeLast(StudyLogEntry.LIMIT))
        }
    }

    fun recordAI(kind: String, ref: QRef, logID: String) {
        val q = question(ref) ?: return
        val event = StudyAI(System.currentTimeMillis(), kind)
        updateUser { u ->
            val entries = u.studyLog.toMutableList()
            val index = entries.indexOfLast { it.id == logID && it.key == ref.key }
            val row = if (index >= 0) entries.removeAt(index)
            else StudyAction(logID, ref, q, "单题讲解", ungraded = "ai")
                .entry(bank(ref.bankId)?.title ?: ref.bankId, u.records[ref.key], emptyList())
            entries.add(row.copy(ai = row.ai + event))
            u.copy(studyLog = entries.takeLast(StudyLogEntry.LIMIT))
        }
    }

    fun clearStudyLog() = updateUser { it.copy(studyLog = emptyList()) }

    private fun applyAnswer(u: UserData, ref: QRef, selected: List<String>, correct: Boolean, duration: Long): UserData {
        val now = System.currentTimeMillis()
        val old = u.records[ref.key]
        val rec = AnswerRecord(selected, correct, now, (old?.attempts ?: 0) + 1, (old?.correctCount ?: 0) + if (correct) 1 else 0,
            MemorySlot.next(old, correct, duration, now))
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
        return u.copy(
            records = u.records + (ref.key to rec),
            wrong = wrong,
            daily = u.daily + (day to (u.daily[day] ?: 0) + 1),
            dailyCorrect = if (correct) u.dailyCorrect + (day to (u.dailyCorrect[day] ?: 0) + 1) else u.dailyCorrect
        )
    }

    fun setFavorite(ref: QRef, favorite: Boolean) {
        if (isFavorite(ref) == favorite) return
        updateUser { u -> u.copy(favorites = if (favorite) u.favorites + (ref.key to System.currentTimeMillis()) else u.favorites - ref.key) }
    }

    fun toggleFavorite(ref: QRef): Boolean {
        val now = !isFavorite(ref)
        setFavorite(ref, now)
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
        sequenceOverrides.remove(bankId)
        u.copy(studyLog = u.studyLog.filterNot { QRef.fromKey(it.key)?.bankId == bankId },
            records = u.records.filterKeys { QRef.fromKey(it)?.bankId != bankId }, sequence = u.sequence - bankId)
    }

    fun resetAllRecords() = updateUser {
        sequenceOverrides.clear()
        it.copy(studyLog = emptyList(), records = emptyMap(), sequence = emptyMap(), daily = emptyMap(), dailyCorrect = emptyMap()) }

    fun setSequenceIndex(i: Int, bankId: String) {
        if (sequenceIndex(bankId) == i) return
        sequenceOverrides[bankId] = i
        saveUser()
    }

    fun setCachedAI(text: String?, ref: QRef) = updateUser {
        it.copy(aiCache = if (text == null) it.aiCache - ref.key else it.aiCache + (ref.key to text))
    }

    fun deleteBank(id: String) {
        PrepNotebook.remove(appContext, id)
        File(banksDir, id).deleteRecursively()
        sequenceOverrides.remove(id)
        val keep: (String) -> Boolean = { QRef.fromKey(it)?.bankId != id }
        updateUser { u ->
            u.copy(
                studyLog = u.studyLog.filter { keep(it.key) },
                records = u.records.filterKeys(keep), wrong = u.wrong.filterKeys(keep),
                favorites = u.favorites.filterKeys(keep), aiCache = u.aiCache.filterKeys(keep),
                sequence = u.sequence - id
            )
        }
        applyBanks(banks.filter { it.id != id })
        publishWidget()
    }

    fun renameBank(id: String, title: String) {
        val b = bank(id)?.copy(title = title) ?: return
        writeBank(b)
        applyBanks(banks.map { if (it.id == id) b else it })
    }

    // endregion

    // region 会话

    fun makeSession(bankId: String?, mode: QuizMode, recite: Boolean = false, custom: List<QRef>? = null, title: String? = null, shuffleOptions: Boolean = false): QuizSession? {
        var start = 0
        val list: List<QRef> = when (mode) {
            QuizMode.Sequential -> {
                val id = bankId ?: return null
                refs(id).also { start = sequenceIndex(id).coerceIn(0, (it.size - 1).coerceAtLeast(0)) }
            }
            QuizMode.Random -> (if (bankId != null) refs(bankId) else banks.flatMap { refs(it.id) }).shuffled()
            is QuizMode.ByType -> {
                val b = bank(bankId ?: return null) ?: return null
                b.questions.filter { it.type == mode.type }.map { QRef(b.id, it.id) }
            }
            is QuizMode.Chapter -> {
                val b = bank(bankId ?: return null) ?: return null
                b.questions.filter { it.chapter == mode.name }.map { QRef(b.id, it.id) }
            }
            QuizMode.Wrong -> custom ?: wrongRefs(bankId)
            QuizMode.RandomWrong -> wrongRefs(bankId).shuffled()
            QuizMode.Favorites -> custom ?: favoriteRefs(bankId)
            QuizMode.Memory -> if (bankId.isNullOrBlank() || bank(bankId) == null) return null else MemoryPlan(user, banks, bankId).batch
            QuizMode.Custom -> (custom ?: emptyList()).filter { question(it) != null }
        }
        if (list.isEmpty()) return null
        val t = title ?: when {
            mode is QuizMode.Chapter -> mode.name
            bankId != null && (mode == QuizMode.Sequential || mode == QuizMode.Random) -> bank(bankId)?.title ?: mode.title
            bankId != null -> "${bank(bankId)?.title ?: ""} · ${mode.title}"
            else -> mode.title
        }
        return QuizSession(t, mode, bankId, list, start, recite, shuffleOptions)
    }

    // endregion

    // region 全局备份

    fun backupFileName(): String = "刷题备份-" + SimpleDateFormat("yyyyMMdd-HHmm", Locale.US).format(System.currentTimeMillis()) + ".zip"

    /** 把当前全部状态写入用户选择的位置 */
    fun exportBackup(uri: Uri, password: String?) {
        val list = banks.map { BackupBank(it, File(banksDir, it.id)) }
        val content = BackupContent(
            BackupManifest(BackupManifest.FORMAT, BackupManifest.VERSION, BuildConfig.VERSION_NAME, "android",
                System.currentTimeMillis(), list.size, totalQuestions, exams.size),
            Settings.backup(), user.copy(sequence = user.sequence + sequenceOverrides), exams, list
        )
        isImporting = true
        scope.launch {
            val error = withContext(io) {
                runCatching {
                    val out = appContext.contentResolver.openOutputStream(uri, "wt") ?: throw Exception("无法写入所选位置")
                    out.use { BackupCodec.write(content, it, password) }
                }.exceptionOrNull()
            }
            isImporting = false
            if (error == null) {
                importNotice = ImportNotice(true, "备份已导出", if (password != null) "设置和 API Key 已加密，请单独保存密码" else "请妥善保管备份文件")
                Feedback.complete()
            } else {
                importNotice = ImportNotice(false, "导出失败", error.message ?: "未知错误")
                Feedback.wrong()
            }
        }
    }

    fun cancelRestore() {
        val p = pendingRestore ?: return
        pendingRestore = null
        scope.launch(io) { p.tempDir.deleteRecursively() }
    }

    fun unlockRestore(password: String) {
        val p = pendingRestore ?: return
        if (isImporting || p.content.locked == null) return
        isImporting = true
        scope.launch {
            val content = withContext(io) {
                runCatching { BackupCodec.unlock(p.content, password) }.getOrNull()
            }
            isImporting = false
            if (pendingRestore !== p) return@launch
            pendingRestore = if (content == null) {
                PendingRestore(p.content, p.tempDir, "密码错误或备份已损坏，请重试。")
            } else PendingRestore(content, p.tempDir)
        }
    }

    /** 用备份替换本机全部数据与设置 */
    fun confirmRestore() {
        val p = pendingRestore ?: return
        if (p.content.locked != null) return
        val settings = p.content.settings ?: return
        pendingRestore = null
        isImporting = true
        scope.launch {
            val error = withContext(io) {
                runCatching { BackupCodec.installBanks(p.content.banks, banksDir) }.exceptionOrNull()
                    .also { p.tempDir.deleteRecursively() }
            }
            isImporting = false
            if (error != null) {
                importNotice = ImportNotice(false, "恢复失败", "${error.message ?: "未知错误"}\n本机原有数据没有改动。")
                Feedback.wrong()
                return@launch
            }
            val kept = p.content.banks.map { it.bank.id }.toSet()
            banks.filterNot { it.id in kept }.forEach { PrepNotebook.remove(appContext, it.id) }
            Settings.apply(settings)
            sequenceOverrides.clear()
            user = withStudyEstimate(p.content.user)
            applyBanks(p.content.banks.map { it.bank }.sortedByDescending { it.importedAt })
            exams = p.content.exams.sortedByDescending { it.date }
            flushSave()
            saveExams()
            restoreCount++
            importNotice = ImportNotice(true, "恢复完成", "已恢复 ${banks.size} 个题库、学习记录和全部设置")
            Feedback.complete()
        }
    }

    // endregion

    // region 导入

    fun importUris(uris: List<Uri>) {
        if (uris.isEmpty()) return
        isImporting = true
        scope.launch {
            val imported = mutableListOf<QuestionBank>()
            val errors = mutableListOf<String>()
            var restore: PendingRestore? = null
            withContext(io) {
                for (uri in uris) {
                    val name = displayName(uri)
                    try {
                        importOne(uri, name) { p ->
                            restore?.tempDir?.deleteRecursively()
                            restore = p
                        }.let { imported += it }
                    } catch (e: Exception) {
                        errors += "$name：${e.message ?: "未知错误"}"
                    }
                }
            }
            isImporting = false
            if (imported.isNotEmpty()) {
                val ids = imported.map { it.id }.toSet()
                applyBanks(imported + banks.filter { it.id !in ids })
                publishWidget()
            }
            restore?.let {
                cancelRestore()
                pendingRestore = it
                // 只选了备份文件：等用户确认，不弹导入结果
                if (imported.isEmpty() && errors.isEmpty()) return@launch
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

    private fun importOne(uri: Uri, name: String, onBackup: (PendingRestore) -> Unit): List<QuestionBank> {
        val stream = appContext.contentResolver.openInputStream(uri)?.buffered() ?: throw Exception("无法读取文件")
        return stream.use { importStream(it, name.substringBeforeLast('.'), onBackup) }
    }

    private fun importStream(stream: BufferedInputStream, base: String, onBackup: (PendingRestore) -> Unit): List<QuestionBank> {
        // ZIP 文件以 PK 开头
        stream.mark(4)
        val isZip = stream.read() == 0x50 && stream.read() == 0x4B
        stream.reset()
        if (!isZip) {
            val b = BankParser.parse(stream.readBytes().toString(Charsets.UTF_8), base).copy(importedAt = System.currentTimeMillis())
            save(b, null)
            return listOf(b)
        }
        val temp = File(appContext.cacheDir, "import-" + System.nanoTime()).apply { mkdirs() }
        var keepTemp = false
        try {
            unzip(stream, temp)
            // 全局备份：先读取校验，确认后再恢复
            BackupCodec.locate(temp)?.let { root ->
                val content = BackupCodec.read(root)
                keepTemp = true
                onBackup(PendingRestore(content, temp))
                return emptyList()
            }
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
            if (!keepTemp) temp.deleteRecursively()
        }
    }

    private fun unzip(stream: InputStream, dest: File) {
        // 未设置 UTF-8 标记的文件名按 GBK 解码（Windows 中文压缩包）
        ZipInputStream(stream, Charset.forName("GBK")).use { zis ->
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
