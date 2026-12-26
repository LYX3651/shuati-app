package com.shuati.app.data

import kotlinx.serialization.Serializable
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

/** Calendar days for consolidation; ten real minutes for the immediate retry. */
@Serializable
data class MemorySlot(val step: Int, val due: Long) {
    companion object {
        private val days = listOf(0, 1, 2, 4, 7, 15, 30, 60)

        fun midnight(now: Long, zone: Calendar = Calendar.getInstance()) = (zone.clone() as Calendar).apply {
            timeInMillis = now
            set(Calendar.HOUR_OF_DAY, 0)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }

        private fun schedule(step: Int, now: Long, calendar: Calendar): MemorySlot {
            if (step == 0) return MemorySlot(0, now + 600_000)
            val next = midnight(now, calendar).apply { add(Calendar.DAY_OF_MONTH, days[step]) }
            return MemorySlot(step, next.timeInMillis)
        }

        fun current(record: AnswerRecord, calendar: Calendar = Calendar.getInstance()): MemorySlot =
            record.memory?.takeIf { it.step in days.indices && it.due > 0 }
                ?: schedule(if (record.correct) 1 else 0, record.date, calendar)

        fun next(old: AnswerRecord?, correct: Boolean, duration: Long, now: Long,
                 calendar: Calendar = Calendar.getInstance()): MemorySlot {
            if (!correct) return schedule(0, now, calendar)
            if (old == null) return schedule(1, now, calendar)
            val previous = current(old, calendar)
            if (previous.step > 0 && now < previous.due) return previous
            val advance = if (duration >= 90_000) 0 else 1
            return schedule((previous.step + advance).coerceIn(1, days.lastIndex), now, calendar)
        }
    }

    val interval get() = if (step == 0) "10 分钟" else "${days[step]} 天"
    fun timeText(now: Long): String {
        if (due <= now) return "已到期"
        val tomorrow = midnight(now).apply { add(Calendar.DAY_OF_MONTH, 1) }.timeInMillis
        return SimpleDateFormat(if (due < tomorrow) "今天 HH:mm" else "M月d日", Locale.CHINA).format(Date(due))
    }
}

data class MemoryItem(val ref: QRef, val bank: String, val stem: String, val slot: MemorySlot, val priority: Int)

class MemoryPlan(
    user: UserData, banks: List<QuestionBank>, bankID: String, val now: Long = System.currentTimeMillis(),
    calendar: Calendar = Calendar.getInstance()
) {
    companion object { const val BATCH_SIZE = 20 }
    val days: List<Long>
    val week = List(7) { mutableListOf<MemoryItem>() }
    val ready: List<MemoryItem>
    val batch get() = ready.take(BATCH_SIZE).map { it.ref }
    val later get() = week[0].size - ready.size
    var total = 0
        private set
    var overdue = 0
        private set
    var nextDue: MemorySlot? = null
        private set

    init {
        val day = MemorySlot.midnight(now, calendar)
        val limits = List(8) { day.timeInMillis.also { day.add(Calendar.DAY_OF_MONTH, 1) } }
        days = limits.take(7)
        val asked = user.studyLog.filter { it.asked }.mapTo(mutableSetOf()) { it.key }
        for (bank in banks) {
            if (bankID.isNotEmpty() && bank.id != bankID) continue
            for (q in bank.questions) {
                val ref = QRef(bank.id, q.id)
                val record = user.records[ref.key] ?: continue
                if (record.attempts <= 0) continue
                val slot = MemorySlot.current(record, calendar)
                total++
                if (slot.due < limits.first()) overdue++
                if (slot.due > now && slot.due < (nextDue?.due ?: Long.MAX_VALUE)) nextDue = slot
                if (slot.due >= limits.last()) continue
                val priority = (if (record.correct) 0 else 4) + (if (ref.key in asked) 2 else 0) +
                    (if (record.attempts > record.correctCount) 1 else 0)
                val index = (1..7).first { slot.due < limits[it] } - 1
                week[index] += MemoryItem(ref, bank.title, q.stem, slot, priority)
            }
        }
        week.forEach { it.sortWith(compareBy<MemoryItem> { item -> item.slot.due }
            .thenByDescending { item -> item.priority }.thenBy { item -> item.ref.key }) }
        ready = week[0].filter { it.slot.due <= now }
    }
}
