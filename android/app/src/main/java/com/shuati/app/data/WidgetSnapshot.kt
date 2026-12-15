package com.shuati.app.data

import android.content.Context
import com.shuati.app.widget.Widgets
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import java.io.File
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale

@Serializable
data class WidgetBank(val title: String, val total: Int, val answered: Int, val lastStudied: Long) {
    val percent: Int get() = if (total == 0) 0 else answered * 100 / total
}

/** 桌面小组件用的统计快照；保留每日数据，跨天后「今日」自动归零 */
@Serializable
data class WidgetSnapshot(
    val daily: Map<String, Int> = emptyMap(),
    val dailyCorrect: Map<String, Int> = emptyMap(),
    val wrongCount: Int = 0,
    val banks: List<WidgetBank> = emptyList()
) {
    private fun key(offset: Int): String {
        val c = Calendar.getInstance().apply { add(Calendar.DAY_OF_YEAR, -offset) }
        return SimpleDateFormat("yyyy-MM-dd", Locale.US).format(c.time)
    }

    val today: Int get() = daily[key(0)] ?: 0
    val accuracy: Int get() = if (today == 0) 0 else (dailyCorrect[key(0)] ?: 0) * 100 / today

    /** 连续学习天数；今天还没做题时从昨天算起 */
    val streak: Int
        get() {
            var d = if (today == 0) 1 else 0
            var n = 0
            while ((daily[key(d)] ?: 0) > 0) { n++; d++ }
            return n
        }

    /** 最近 7 天（旧 → 新） */
    val week: List<Pair<String, Int>>
        get() {
            val names = arrayOf("日", "一", "二", "三", "四", "五", "六")
            return (6 downTo 0).map { off ->
                val c = Calendar.getInstance().apply { add(Calendar.DAY_OF_YEAR, -off) }
                names[c.get(Calendar.DAY_OF_WEEK) - 1] to (daily[key(off)] ?: 0)
            }
        }

    val banksByRecent: List<WidgetBank> get() = banks.sortedByDescending { it.lastStudied }

    companion object {
        private val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }
        private fun file(c: Context) = File(c.filesDir, "widget.json")

        fun load(c: Context): WidgetSnapshot? =
            runCatching { json.decodeFromString(serializer(), file(c).readText()) }.getOrNull()

        fun save(c: Context, s: WidgetSnapshot) {
            runCatching {
                val text = json.encodeToString(serializer(), s)
                val f = file(c)
                if (f.exists() && f.readText() == text) return
                val tmp = File(c.filesDir, "widget.tmp")
                tmp.writeText(text)
                tmp.renameTo(f)
                Widgets.updateAll(c)
            }
        }
    }
}
