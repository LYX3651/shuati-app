package com.shuati.app

import com.shuati.app.data.*
import org.junit.Assert.*
import org.junit.Test
import java.util.Calendar

class DailyReviewTest {
    private val provider = AIProvider("only-here", "本次", "https://example.org/v1", "demo", "do-not-upload")
    private val start = Calendar.getInstance().apply {
        clear()
        set(2026, Calendar.MARCH, 8, 0, 0, 0)
    }
    private val today = start.timeInMillis
    private val tomorrow = (start.clone() as Calendar).apply { add(Calendar.DAY_OF_MONTH, 1) }.timeInMillis
    private fun row(n: Int, at: Long = today, bank: String = "one", duration: Long = 9000L) =
        StudyLogEntry("attempt$n", "$bank::$n", "同名题库", "题目$n", "练习", at, duration,
            "A", "B", "wrong", 9, 4)

    @Test
    fun dateBankAndRepeatedAttemptsAreIsolated() {
        val rows = listOf(row(1), row(1, tomorrow - 1).copy(id = "again", choice = "C", ai = listOf(StudyAI(tomorrow, "ask"))),
            row(2, today - 1).copy(ai = listOf(StudyAI(today, "follow"))), row(3, tomorrow),
            row(4, bank = "two"), row(5).copy(result = "view"), row(6).copy(result = "skip"))
        val banks = ReviewBank.today(rows, today)
        assertEquals(2, banks.size)
        val plan = ReviewPlan(banks.first { it.id == "one" }, provider)
        assertEquals(4, plan.bank.rows.size)
        assertEquals(3, plan.bank.count)
        val payload = plan.batches.single().lines
        assertEquals(4, payload.lineSequence().count { it.isNotEmpty() })
        assertTrue("题目1" in payload && "题目5" in payload && "题目6" in payload && "\"choice\":\"C\"" in payload)
        for (other in listOf("题目2", "题目3", "题目4", "again", "do-not-upload", "\"asked\":true")) {
            assertFalse(other in payload)
        }
        assertTrue(ReviewBank.today(listOf(row(9, today - 1)), today).isEmpty())
    }

    @Test
    fun allBatchesAreCoveredAndUnknownRecommendationsAreRejected() {
        val rows = (1..400).map { row(it).copy(stem = "问题$it" + "资料".repeat(200)) }
        val plan = ReviewPlan(ReviewBank.today(rows, today).single(), provider)
        assertTrue(plan.batches.size > 5)
        assertEquals(rows.size, plan.batches.sumOf { it.lines.lineSequence().count { line -> line.isNotBlank() } })
        val reply = """{"gain":"掌握","focus":"复习","picks":[{"id":2,"why":"重点"},{"id":2,"why":"重复"},{"id":999,"why":"伪造"}]}"""
        val parsed = plan.decode(reply, plan.batches.first())
        assertEquals(listOf(2), parsed.picks.map { it.id })
        assertThrows(AiException::class.java) { plan.decode("bad reply", plan.batches.first()) }
        var calls = 0
        var level = plan.batches
        while (true) {
            calls += level.size
            if (level.size == 1) break
            level = plan.combine(level.map { plan.decode(reply, it) })
        }
        assertEquals(plan.requests, calls)
        val report = plan.report(parsed)
        assertEquals(2, report.items.first().id)
        assertEquals(12, report.items.size)
        assertEquals(12, report.items.distinctBy { it.id }.size)
        assertTrue(report.minutes <= 30)
    }

    @Test
    fun adjustsReviewCountForVolumeAndTime() {
        fun report(n: Int, ms: Long): ReviewReport {
            val rows = (1..n).map { row(it, duration = ms) }
            return ReviewPlan(ReviewBank.today(rows, today).single(), provider).report(ReviewNotes("a", "b", emptyList()))
        }
        assertEquals(1, report(1, 9000).items.size)
        assertEquals(5, report(25, 9000).items.size)
        assertEquals(10, report(100, 9000).items.size)
        val slow = report(100, 300000)
        assertEquals(4, slow.items.size)
        assertEquals(29, slow.minutes)
    }
}
