package com.shuati.app

import com.shuati.app.data.*
import org.junit.Assert.*
import org.junit.Test
import java.util.Calendar
import java.util.GregorianCalendar
import java.util.TimeZone

class StudyReportTest {
    private val zone = TimeZone.getTimeZone("America/New_York")
    private fun date(y: Int, m: Int, d: Int) = GregorianCalendar(zone).apply {
        clear()
        set(y, m - 1, d, 12, 0)
    }.timeInMillis
    private val now = date(2024, 2, 29)
    private val data = UserData(
        daily = mapOf("2024-01-29" to 2, "2024-02-25" to 5, "2024-02-26" to 2,
            "2024-02-27" to 4, "2024-02-29" to 3, "2024-03-01" to 99),
        dailyCorrect = mapOf("2024-02-29" to 3), studyMs = mapOf("2024-02-29" to 61000L)
    )

    private fun report(p: ReportPeriod, anchor: Long = now, clock: Long = now, user: UserData = data) =
        StudyReport(user, emptyList(), p, anchor, clock, zone)

    @Test fun countsAreWeightedAndDoNotRequireHistory() {
        val w = report(ReportPeriod.Week)
        assertEquals(9, w.total.count)
        assertEquals("33%", w.total.accuracy)
        assertEquals("1 分", w.total.duration)
        assertEquals(3, w.activeDays)
        assertEquals(2, w.longest)
        assertEquals(3, w.lastIndex)
        assertEquals(4, w.best?.count)
        assertEquals(0, w.slices[4].count)
        assertTrue(w.banks.isEmpty())
        val empty = report(ReportPeriod.Week, user = UserData())
        assertNull(empty.best)
        assertEquals("—", empty.total.accuracy)
        assertEquals(0, empty.longest)
    }

    @Test fun leapYearAndPeriodBoundaries() {
        val month = report(ReportPeriod.Month)
        assertEquals(3, month.leading)
        assertEquals(29, month.slices.size)
        assertEquals(14, month.total.count)
        assertEquals("比上月同期多 12 题", month.comparison)
        val year = report(ReportPeriod.Year)
        assertEquals(12, year.slices.size)
        assertEquals(16, year.total.count)
        assertEquals(14, year.slices[1].count)
        assertEquals(0, year.slices[2].count)
        val past = report(ReportPeriod.Month, month.previous)
        assertFalse(past.isCurrent)
        assertEquals(2, past.total.count)
        assertEquals(month.total.date, past.next)
        val spring = report(ReportPeriod.Week, date(2024,3,10), date(2024,3,11))
        assertEquals(7, spring.slices.size)
        assertEquals(167 * 3600000L, spring.next - spring.total.date)
        val turn = report(ReportPeriod.Week, date(2025,1,1), date(2025,1,1))
        assertEquals("2024年12月30日 – 2025年1月5日", turn.title)
    }

    @Test fun useEventTimeForAiAndGradedTimeForBanks() {
        fun row(id: String, key: String, at: Long, result: String) = StudyLogEntry(id, key, "同名", "题干", "练习",
            at, 1000, "A", "B", result, 1, 0)
        val entries = listOf(
            row("a","one::1", now, "right"),
            row("b","two::1", now, "wrong"),
            row("c","one::1", now, "view"),
            row("d","one::3", date(2024,1,1), "right").copy(ai = listOf(
                StudyAI(now,"follow"), StudyAI(now,"cache"), StudyAI(date(2024,1,1),"ask")))
        )
        val r = report(ReportPeriod.Month, user = data.copy(studyLog = entries))
        assertEquals(1, r.requests)
        assertEquals(2, r.banks.size)
        assertEquals(2, r.banks.sumOf { it.count })
        assertEquals(1, r.banks.sumOf { it.right })
        assertEquals(14, r.total.count)
    }
}
