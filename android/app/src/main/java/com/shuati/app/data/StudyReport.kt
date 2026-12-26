package com.shuati.app.data

import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.GregorianCalendar
import java.util.Locale
import java.util.TimeZone
import kotlin.math.abs
import kotlin.math.roundToInt

enum class ReportPeriod(val unit: String, val field: Int) {
    Week("周", Calendar.WEEK_OF_YEAR), Month("月", Calendar.MONTH), Year("年", Calendar.YEAR)
}

data class ReportSlice(val date: Long, val label: String, val count: Int = 0, val right: Int = 0, val ms: Long = 0) {
    val accuracy get() = if (count == 0) "—" else "${(right * 100.0 / count).roundToInt()}%"
    val duration: String get() {
        val m = ms / 60000
        return when {
            ms == 0L -> "0 分"
            m == 0L -> "${maxOf(1L, ms / 1000)} 秒"
            m < 60L -> "$m 分"
            else -> "${m / 60} 时 ${m % 60} 分"
        }
    }

    operator fun plus(day: ReportSlice) = copy(count = count + day.count, right = right + day.right, ms = ms + day.ms)
}

/** Full totals come from daily counters, not the capped activity log. */
class StudyReport(
    user: UserData, exams: List<ExamRecord>, val period: ReportPeriod, anchor: Long,
    now: Long, zone: TimeZone = TimeZone.getDefault()
) {
    val previous: Long
    val next: Long
    val isCurrent: Boolean
    val title: String
    val leading: Int
    val total: ReportSlice
    val slices: List<ReportSlice>
    val lastIndex: Int
    val comparison: String
    val activeDays: Int
    val longest: Int
    val best: ReportSlice?
    val requests: Int
    val examCount: Int
    val banks: List<ReportSlice>

    init {
        fun day(at: Long) = GregorianCalendar(zone, Locale.US).apply {
            timeInMillis = at
            firstDayOfWeek = Calendar.MONDAY
            set(Calendar.HOUR_OF_DAY, 0)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
        fun Calendar.move(field: Int, amount: Int) = (clone() as Calendar).apply { add(field, amount) }
        fun short(d: Calendar) = "${d[Calendar.MONTH]+1}月${d[Calendar.DAY_OF_MONTH]}日"
        val fmt = SimpleDateFormat("yyyy-MM-dd", Locale.US).apply { timeZone = zone }
        val today = day(now)
        val start = day(minOf(anchor, now))
        when (period) {
            ReportPeriod.Week -> start.add(Calendar.DAY_OF_MONTH, -((start[Calendar.DAY_OF_WEEK] + 5) % 7))
            ReportPeriod.Month -> start.set(Calendar.DAY_OF_MONTH, 1)
            ReportPeriod.Year -> start.set(Calendar.DAY_OF_YEAR, 1)
        }
        val end = start.move(period.field, 1)
        val prior = start.move(period.field, -1)
        previous = prior.timeInMillis
        next = end.timeInMillis
        isCurrent = end > today
        leading = (start[Calendar.DAY_OF_WEEK] + 5) % 7
        val year = start[Calendar.YEAR]
        title = when (period) {
            ReportPeriod.Week -> {
                val last = end.move(Calendar.DAY_OF_MONTH, -1)
                val other = if (year == last[Calendar.YEAR]) "" else "${last[Calendar.YEAR]}年"
                "${year}年${short(start)} – $other${short(last)}"
            }
            ReportPeriod.Month -> "${year}年${start[Calendar.MONTH]+1}月"
            ReportPeriod.Year -> "${year}年"
        }
        val rows = mutableListOf<ReportSlice>()
        var all = ReportSlice(start.timeInMillis, "")
        var top: ReportSlice? = null
        var active = 0
        var run = 0
        var streak = 0
        var last = 0
        val date = day(start.timeInMillis)
        while (date < end) {
            val key = fmt.format(date.time)
            val n = if (date <= today) maxOf(0, user.daily[key] ?: 0) else 0
            val right = (user.dailyCorrect[key] ?: 0).coerceIn(0, n)
            val time = if (date <= today) maxOf(0L, user.studyMs[key] ?: 0L) else 0L
            val slice = ReportSlice(date.timeInMillis, short(date), n, right, time)
            if (period == ReportPeriod.Year) {
                if (date[Calendar.DAY_OF_MONTH] == 1) rows.add(ReportSlice(slice.date, "${date[Calendar.MONTH]+1}月"))
                rows[rows.lastIndex] = rows.last() + slice
            } else {
                val label = if (period == ReportPeriod.Week) "一二三四五六日"[rows.size].toString() else date[Calendar.DAY_OF_MONTH].toString()
                rows.add(slice.copy(label = label))
            }
            if (date <= today) last = rows.lastIndex
            if (n > 0) {
                active++
                streak = maxOf(streak, ++run)
                if (n > (top?.count ?: 0)) top = slice
            } else run = 0
            all += slice
            date.add(Calendar.DAY_OF_MONTH, 1)
        }
        total = all
        slices = rows
        lastIndex = last
        activeDays = active
        longest = streak
        best = top
        val prevLast = if (isCurrent) today.move(period.field, -1) else start.move(Calendar.DAY_OF_MONTH, -1)
        var before = 0
        while (prior <= prevLast && prior < start) {
            before += maxOf(0, user.daily[fmt.format(prior.time)] ?: 0)
            prior.add(Calendar.DAY_OF_MONTH, 1)
        }
        val label = "上" + period.unit + if (isCurrent) "同期" else ""
        val diff = all.count - before
        comparison = when {
            before == 0 -> label + "暂无作答"
            diff == 0 -> "与" + label + "持平"
            else -> "比" + label + (if (diff > 0) "多 " else "少 ") + "${abs(diff)} 题"
        }
        val lower = start.timeInMillis
        val upper = minOf(next, today.move(Calendar.DAY_OF_MONTH, 1).timeInMillis)
        examCount = exams.count { it.date in lower until upper }
        requests = user.studyLog.sumOf { log -> log.ai.count { it.kind != "cache" && it.at in lower until upper } }
        val counts = mutableMapOf<String, ReportSlice>()
        for (log in user.studyLog) {
            if (log.at !in lower until upper || (log.result != "right" && log.result != "wrong")) continue
            val id = QRef.fromKey(log.key)?.bankId ?: continue
            val old = counts[id] ?: ReportSlice(lower, log.bank)
            counts[id] = old.copy(count = old.count + 1, right = old.right + if (log.result == "right") 1 else 0)
        }
        banks = counts.entries.sortedWith(compareByDescending<Map.Entry<String, ReportSlice>> { it.value.count }
            .thenByDescending { it.key }).map { it.value }
    }
}
