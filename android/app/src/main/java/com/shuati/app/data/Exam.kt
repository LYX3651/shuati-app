package com.shuati.app.data

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.serialization.Serializable
import java.util.UUID
import kotlin.math.roundToInt

data class ExamConfig(
    val bankId: String? = null,
    val minutes: Int = 8,
    val count: Int = 16,
    val shuffleOptions: Boolean = true
) {
    companion object {
        val minuteRange = 5..10
        fun suggestedCount(minutes: Int) = minutes * 2
    }
}

/** 考试中的一道题：选项已打乱并重新编号 */
class ExamQuestion(val ref: QRef, val question: Question, val keyMap: Map<String, String>) {
    fun originalKeys(keys: Collection<String>) = keys.map { keyMap[it] ?: it }.sorted()
}

@Serializable
data class ExamItem(
    val key: String,
    val chapter: String,
    val type: QuestionType,
    val selected: List<String>,
    val correct: Boolean,
    val seconds: Double,
    val order: List<String> = emptyList(),
    val logID: String? = null
) {
    val ref: QRef? get() = QRef.fromKey(key)
    val answered: Boolean get() = selected.isNotEmpty()
}

@Serializable
data class ExamRecord(
    val id: String = UUID.randomUUID().toString(),
    val date: Long,
    val title: String,
    val bankId: String? = null,
    val limitSeconds: Int,
    val usedSeconds: Double,
    val timedOut: Boolean,
    val items: List<ExamItem>,
    val aiAnalysis: String? = null
) {
    val total get() = items.size
    val correctCount get() = items.count { it.correct }
    val answeredCount get() = items.count { it.answered }
    val wrongCount get() = items.count { it.answered && !it.correct }
    val unansweredCount get() = total - answeredCount
    val score get() = if (total == 0) 0 else (correctCount * 100.0 / total).roundToInt()
    val accuracy get() = if (total == 0) 0.0 else correctCount.toDouble() / total
    val avgSeconds get() = items.filter { it.answered }.let { a -> if (a.isEmpty()) 0.0 else a.sumOf { it.seconds } / a.size }
    val grade get() = when {
        score >= 90 -> "优秀"
        score >= 75 -> "良好"
        score >= 60 -> "及格"
        else -> "待加强"
    }
}

data class ExamGroupStat(val name: String, val total: Int, val correct: Int, val seconds: Double) {
    val accuracy get() = if (total == 0) 0.0 else correct.toDouble() / total
    val isWeak get() = accuracy < 0.6 || (total >= 2 && correct == 0)
}

class ExamReport(val record: ExamRecord, allExams: List<ExamRecord>) {
    val chapters: List<ExamGroupStat>
    val types: List<ExamGroupStat>
    val weak: List<ExamGroupStat>
    val previousScore: Int?
    val history: List<ExamRecord>

    init {
        fun group(key: (ExamItem) -> String) = record.items.groupBy(key).map { (k, v) ->
            ExamGroupStat(k, v.size, v.count { it.correct }, v.sumOf { it.seconds })
        }
        chapters = group { it.chapter }.sortedWith(compareBy<ExamGroupStat> { it.accuracy }.thenByDescending { it.total })
        types = group { it.type.title }
        weak = chapters.filter { it.isWeak }
        val older = allExams.filter { it.date < record.date }.sortedBy { it.date }
        previousScore = older.lastOrNull()?.score
        history = (older + record).takeLast(10)
    }

    val suggestions: List<String>
        get() {
            val s = mutableListOf<String>()
            val r = record
            if (weak.isNotEmpty()) s += "重点复习：" + weak.take(3).joinToString("、") { "「${it.name}」（正确率 ${(it.accuracy * 100).toInt()}%）" }
            if (r.wrongCount > 0) s += "本次答错 ${r.wrongCount} 题已加入错题本，建议 24 小时内重做一遍，巩固记忆。"
            if (r.unansweredCount > 0) s += if (r.timedOut) "有 ${r.unansweredCount} 题因时间不足未作答，注意控制单题用时，遇到难题先跳过。"
            else "有 ${r.unansweredCount} 题未作答，考试中尽量不留空。"
            val t = types.minByOrNull { it.accuracy }
            if (t != null && types.size > 1 && t.accuracy < r.accuracy) s += "「${t.name}」正确率最低（${(t.accuracy * 100).toInt()}%），可针对该题型多做练习。"
            if (r.avgSeconds > 45) s += "平均每题用时 ${r.avgSeconds.toInt()} 秒，偏慢，熟练掌握后可提高作答速度。"
            previousScore?.let { p ->
                if (r.score > p) s += "比上次提高了 ${r.score - p} 分，继续保持！"
                else if (r.score < p) s += "比上次下降了 ${p - r.score} 分，建议回顾薄弱知识点后再测。"
            }
            if (s.isEmpty()) s += "各知识点掌握良好，可以增加题量或换一个题库继续挑战。"
            return s
        }

    fun aiPrompt(): String {
        val r = record
        val sb = StringBuilder("下面是我刚完成的一次模拟考试的数据，请帮我分析。\n\n")
        sb.append("【概况】${r.title}，共 ${r.total} 题，答对 ${r.correctCount} 题，答错 ${r.wrongCount} 题，未作答 ${r.unansweredCount} 题，得分 ${r.score}/100；")
        sb.append("限时 ${r.limitSeconds / 60} 分钟，实际用时 ${duration(r.usedSeconds)}${if (r.timedOut) "（超时自动交卷）" else ""}，平均每题 ${r.avgSeconds.toInt()} 秒。\n")
        if (history.size > 1) sb.append("【历次得分】" + history.joinToString(" → ") { "${it.score}" } + "\n")
        sb.append("\n【各知识点（章节）正确率】\n")
        chapters.forEach { sb.append("- ${it.name}：${it.correct}/${it.total}（${(it.accuracy * 100).toInt()}%），用时 ${it.seconds.toInt()} 秒\n") }
        sb.append("\n【各题型正确率】\n")
        types.forEach { sb.append("- ${it.name}：${it.correct}/${it.total}\n") }
        val wrong = r.items.filter { !it.correct }
        if (wrong.isNotEmpty()) {
            sb.append("\n【错题与未答题】\n")
            wrong.take(20).forEachIndexed { i, it ->
                val q = it.ref?.let { ref -> QuizStore.question(ref) } ?: return@forEachIndexed
                sb.append("${i + 1}. [${it.chapter}·${q.type.short}] ${q.stem.take(120)}\n")
                q.options.forEach { o -> sb.append("   ${o.key}. ${o.text.take(60)}\n") }
                sb.append("   正确答案：${q.answerDisplay}；我的答案：${q.display(it.selected)}\n")
            }
        }
        sb.append(
            """

请用 Markdown 输出以下内容（800 字以内）：
### 总体评价
### 薄弱知识点
逐条分析我在哪些知识点上薄弱、错误原因可能是什么（概念混淆、记忆不牢、审题等）。
### 建议重点训练
按优先级列出需要训练的知识点，并给出具体的练习方法。
### 复习计划
给出接下来 3～7 天的复习安排（可以用表格）。
### 易错提醒
结合错题总结需要特别注意的易混点。"""
        )
        return sb.toString()
    }

    companion object {
        fun duration(seconds: Double): String {
            val s = seconds.roundToInt()
            return if (s >= 60) "${s / 60} 分 ${s % 60} 秒" else "$s 秒"
        }
    }
}

/** 考试会话 */
class ExamSession private constructor(val title: String, val config: ExamConfig, val questions: List<ExamQuestion>) {
    val startTime = System.currentTimeMillis()
    val deadline = startTime + config.minutes * 60_000L

    private var _index by mutableIntStateOf(0)
    val answers = mutableStateMapOf<Int, Set<String>>()
    var record by mutableStateOf<ExamRecord?>(null)
        private set

    val clock = StudyClock()
    private val choices = mutableMapOf<Int, Pair<Long, Long>>()

    var index: Int
        get() = _index
        set(v) {
            if (v == _index || v !in questions.indices) return
            _index = v
        }

    val count get() = questions.size
    val current get() = questions[index]
    val answeredCount get() = answers.values.count { it.isNotEmpty() }
    val isFirst get() = index == 0
    val isLast get() = index >= count - 1
    val progress get() = if (count == 0) 0f else (index + 1f) / count
    val finished get() = record != null

    fun isAnswered(i: Int) = !answers[i].isNullOrEmpty()
    fun selected(i: Int): Set<String> = answers[i] ?: emptySet()
    fun remainingMs(now: Long = System.currentTimeMillis()) = (deadline - now).coerceAtLeast(0)

    /** 返回 true 表示单选/判断已作答，可自动跳题 */
    fun tap(key: String): Boolean {
        if (finished) return false
        choices[index] = System.currentTimeMillis() to clock.elapsed(index)
        if (current.question.type == QuestionType.multiple) {
            val s = selected(index).toMutableSet()
            if (!s.add(key)) s.remove(key)
            answers[index] = s
            return false
        }
        answers[index] = setOf(key)
        return true
    }

    fun submit(timedOut: Boolean = false): ExamRecord {
        record?.let { return it }
        val now = System.currentTimeMillis()
        val results = mutableListOf<StudyAction>()
        val items = questions.mapIndexed { i, eq ->
            val sel = selected(i).sorted()
            val orig = eq.originalKeys(sel)
            val ok = sel.isNotEmpty() && sel.toSet() == eq.question.answer.toSet()
            val choice = choices[i]?.takeIf { sel.isNotEmpty() }
            val duration = choice?.second ?: clock.elapsed(i)
            val logID = clock.logID(i)
            results += StudyAction(logID, eq.ref, eq.question, "模拟考试", selected = orig, displayed = sel,
                correct = if (sel.isEmpty()) null else ok, at = choice?.first ?: now,
                durationMs = duration, ungraded = "skip")
            ExamItem(
                key = eq.ref.key,
                chapter = eq.question.chapter?.trim().takeUnless { it.isNullOrEmpty() } ?: "未分类",
                type = eq.question.type,
                selected = orig,
                correct = ok,
                seconds = duration / 1000.0, logID = logID,
                order = eq.question.options.map { eq.keyMap[it.key] ?: it.key }
            )
        }
        QuizStore.recordStudy(results)
        val r = ExamRecord(
            date = startTime, title = title, bankId = config.bankId, limitSeconds = config.minutes * 60,
            usedSeconds = minOf((now - startTime) / 1000.0, config.minutes * 60.0), timedOut = timedOut, items = items
        )
        QuizStore.addExam(r)
        record = r
        return r
    }

    companion object {
        /** 按章节分层随机抽题 */
        fun create(config: ExamConfig): ExamSession? {
            val pool = QuizStore.examPool(config.bankId)
            if (pool.isEmpty()) return null
            val buckets = pool.groupBy { QuizStore.question(it)?.chapter?.trim().orEmpty() }
                .values.map { it.shuffled().toMutableList() }.shuffled().toMutableList()
            val n = config.count.coerceIn(1, pool.size)
            val picked = mutableListOf<QRef>()
            while (picked.size < n && buckets.isNotEmpty()) {
                for (b in buckets) {
                    if (picked.size >= n) break
                    if (b.isNotEmpty()) picked += b.removeAt(b.size - 1)
                }
                buckets.removeAll { it.isEmpty() }
            }
            val qs = picked.shuffled().mapNotNull { ref -> QuizStore.question(ref)?.let { prepare(it, ref, config.shuffleOptions) } }
            if (qs.isEmpty()) return null
            val bankTitle = config.bankId?.let { QuizStore.bank(it)?.title } ?: "全部题库"
            return ExamSession("$bankTitle · 模拟考试", config, qs)
        }

        fun prepare(q: Question, ref: QRef, shuffle: Boolean, requireChange: Boolean = false): ExamQuestion {
            if (!shuffle || q.type == QuestionType.judge || q.options.size < 2) {
                return ExamQuestion(ref, q, q.options.associate { it.key to it.key })
            }
            val shuffled = q.options.shuffled().toMutableList()
            if (requireChange && shuffled == q.options) java.util.Collections.swap(shuffled, 0, 1)
            val map = HashMap<String, String>()
            val reverse = HashMap<String, String>()
            val opts = shuffled.mapIndexed { i, o ->
                val k = ('A' + i.coerceAtMost(25)).toString()
                map[k] = o.key
                reverse[o.key] = k
                QOption(k, o.text)
            }
            return ExamQuestion(ref, q.copy(options = opts, answer = q.answer.mapNotNull { reverse[it] }.sorted()), map)
        }
    }
}
