package com.shuati.app

import com.shuati.app.data.*
import org.junit.Assert.*
import org.junit.Test
import java.util.Calendar
import java.util.TimeZone

class MemoryPlanTest {
    private val clock = Calendar.getInstance(TimeZone.getTimeZone("America/New_York")).apply {
        clear()
        set(2026, Calendar.MARCH, 8, 0, 0, 0)
    }
    private val now = clock.timeInMillis
    private val tomorrow = (clock.clone() as Calendar).apply { add(Calendar.DAY_OF_MONTH, 1) }.timeInMillis
    private fun record(slot: MemorySlot?, correct: Boolean = true) =
        AnswerRecord(listOf("A"), correct, now, 1, if (correct) 1 else 0, slot)

    @Test fun nextLocalDayIsNotAlways24Hours() {
        assertEquals(23 * 3600_000L, tomorrow - now)
        val first = MemorySlot.next(null, true, 2500, now + 1000, clock)
        assertEquals(MemorySlot(1, tomorrow), first)
        assertEquals(first, MemorySlot.current(record(null), clock))
        assertEquals(first, MemorySlot.next(record(first), true, 1500, tomorrow - 1, clock))
        assertEquals(MemorySlot(2, tomorrow + 2 * 86400_000L),
            MemorySlot.next(record(first), true, 1500, tomorrow, clock))
        assertEquals(1, MemorySlot.next(record(first), true, 90_000, tomorrow, clock).step)
    }

    @Test fun mistakesResetAndCapIsSixtyDays() {
        var current = MemorySlot(1, tomorrow)
        for (days in listOf(2, 4, 7, 15, 30, 60, 60)) {
            val start = current.due
            current = MemorySlot.next(record(current), true, 5000, start, clock)
            assertEquals(days * 86400_000L, current.due - start)
        }
        val failed = MemorySlot.next(record(current), false, 5000, now, clock)
        assertEquals(MemorySlot(0, now + 600_000), failed)
        assertEquals(failed, MemorySlot.current(record(null, false), clock))
        assertEquals(1, MemorySlot.next(record(failed, false), true, 500, failed.due, clock).step)
    }

    @Test fun dueOnlyByBankAndQuestionWithNoDuplicates() {
        val questions = (1..30).map { Question("$it", QuestionType.essay, "复习题", answer = listOf("答案")) }
        val banks = listOf("a","b").map { QuestionBank(it, "同名", questions = questions) }
        val history = (1..25).associate { "a::$it" to record(MemorySlot(1, now)) } + mapOf(
            "a::26" to record(MemorySlot(0, now + 600_000), false),
            "a::27" to record(MemorySlot(1, tomorrow)),
            "a::28" to record(MemorySlot(1, now - 1)),
            "a::29" to record(MemorySlot(6, now + 30 * 86400_000L)),
            "b::1" to record(MemorySlot(1, now)),
            "a::deleted" to record(MemorySlot(1, now))
        )
        val user = UserData(records = history)
        val plan = MemoryPlan(user, banks, "a", now, clock)
        assertEquals(29, plan.total)
        assertEquals(26, plan.ready.size)
        assertEquals(20, plan.batch.distinct().size)
        assertEquals("28", plan.batch.first().questionId)
        assertEquals(1, plan.overdue)
        assertEquals(1, plan.later)
        assertEquals(1, plan.week[1].size)
        assertTrue(plan.batch.all { it.bankId == "a" })
        assertEquals(27, MemoryPlan(user, banks, "a", now + 600_000, clock).ready.size)
        assertEquals(27, MemoryPlan(user, banks, "", now, clock).ready.size)
        assertTrue(MemoryPlan(UserData(), banks, "", now, clock).batch.isEmpty())
    }
}
