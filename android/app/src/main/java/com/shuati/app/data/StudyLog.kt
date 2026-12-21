package com.shuati.app.data

import kotlinx.serialization.Serializable
import java.util.UUID

@Serializable
data class StudyAI(val at: Long, val kind: String)

@Serializable
data class StudyLogEntry(
    val id: String, val key: String, val bank: String, val stem: String, val mode: String,
    val at: Long, val durationMs: Long, val choice: String, val expected: String,
    val result: String, val attempts: Int, val correctCount: Int, val ai: List<StudyAI> = emptyList()
) {
    val asked get() = ai.any { it.kind != "cache" }
    val lastActivity get() = maxOf(at, ai.lastOrNull()?.at ?: 0L)
    companion object { const val LIMIT = 5000 }
}

data class StudyAction(
    val id: String, val ref: QRef, val question: Question, val mode: String,
    val selected: List<String> = emptyList(), val displayed: List<String>? = null,
    val correct: Boolean? = null, val at: Long = System.currentTimeMillis(),
    val durationMs: Long = 0, val ungraded: String = "view"
) {
    fun entry(bank: String, record: AnswerRecord?, ai: List<StudyAI>): StudyLogEntry {
        fun options(keys: List<String>) = keys.joinToString(" · ") { letter ->
            question.options.firstOrNull { it.key == letter }?.let { "$letter. ${it.text}" } ?: letter
        }
        val choice = if (correct != null && question.type.isSubjective) {
            if (correct) "自评：已掌握" else "自评：未掌握"
        } else options(displayed ?: selected)
        val expected = if (question.type.isSubjective) question.answerDisplay else options(question.answer)
        return StudyLogEntry(id, ref.key, bank, question.stem.take(500), mode, at, durationMs,
            choice.take(500), expected.take(500), when (correct) { true -> "right"; false -> "wrong"; null -> ungraded },
            record?.attempts ?: 0, record?.correctCount ?: 0, ai)
    }
}

// Monotonic, main-thread only. The exam deadline still uses wall time.
object StudyTime {
    private var paused: Long? = null
    private var background = 0L
    private fun raw() = System.nanoTime() / 1_000_000L
    fun now() = (paused ?: raw()) - background
    fun pause() {
        if (paused == null) {
            StudyTimer.flush()
            paused = raw()
        }
    }
    fun resume() {
        paused?.let { background += raw() - it }
        paused = null
    }
}

class StudyClock(private val now: () -> Long = StudyTime::now) {
    private var index = 0
    private var started: Long? = null
    private val accumulated = mutableMapOf<Int, Long>()
    private val frozen = mutableSetOf<Int>()
    private var runID = UUID.randomUUID().toString()

    fun logID(i: Int) = "$runID:$i"

    fun show(i: Int, active: Boolean) {
        if (index == i && (started != null) == active) return
        val time = now()
        started?.let { if (index !in frozen) accumulated[index] = (accumulated[index] ?: 0L) + (time - it).coerceAtLeast(0) }
        index = i
        started = if (active) time else null
    }

    fun elapsed(i: Int): Long {
        val start = started
        val extra = if (start != null && i == index && i !in frozen) (now() - start).coerceAtLeast(0) else 0L
        return (accumulated[i] ?: 0L) + extra
    }

    fun finish(i: Int) = elapsed(i).also { accumulated[i] = it; frozen.add(i) }

    fun reset() {
        accumulated.clear()
        frozen.clear()
        runID = UUID.randomUUID().toString()
        index = 0
        if (started != null) started = now()
    }
}

/** 只在答题、考试、背题界面可见时计时（时间源已扣除后台），离开界面或切到后台时记入首页统计 */
object StudyTimer {
    private val owners = mutableSetOf<Any>()
    private var started: Long? = null

    fun set(owner: Any, active: Boolean) {
        val was = owners.isNotEmpty()
        if (active) owners.add(owner) else owners.remove(owner)
        if (!was && owners.isNotEmpty()) started = StudyTime.now()
        else if (was && owners.isEmpty()) flush()
    }

    fun flush() {
        val s = started ?: return
        val t = StudyTime.now()
        started = if (owners.isEmpty()) null else t
        QuizStore.addStudyTime((t - s).coerceIn(0L, 6 * 3600_000L))
    }
}
