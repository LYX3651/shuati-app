package com.shuati.app.data

import android.content.ContentValues
import android.content.Context
import android.content.SharedPreferences
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.RadialGradient
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import android.media.MediaScannerConnection
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import java.io.File
import java.io.FileOutputStream
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/** 分享图可选的数据项；顺序即排版顺序，第一项放大为主卡片 */
enum class ShareMetric(val title: String) {
    QUESTIONS("今日刷题数"),
    DURATION("今日学习时长"),
    ACCURACY("今日正确率"),
    STREAK("连续学习天数"),
    BANK("题库正确率进步（对比昨天）"),
    EXAMS("今日考试次数"),
    EXAM_ACCURACY("今日考试平均正确率")
}

enum class ShareResolution(val px: Int, val title: String) {
    LOW(720, "低 720"), MEDIUM(1080, "中 1080"), HIGH(2160, "高 2160")
}

data class ShareTile(
    val label: String,
    val value: String,
    val unit: String,
    val sub: String? = null,
    val wide: Boolean = false
)

/** 在 1000×1000 的逻辑画布上排版，再按所选分辨率缩放输出，任何组合都按同一套网格对齐 */
object ShareCard {
    private const val CANVAS = 1000f
    private val heavy: Typeface = Typeface.create("sans-serif-black", Typeface.NORMAL)
    private val bold: Typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
    private val medium: Typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)

    private fun pct(v: Double) = "${(v * 100).roundToInt()}%"

    fun loadMetrics(prefs: SharedPreferences): Set<ShareMetric> {
        val s = prefs.getString("metrics", null) ?: return ShareMetric.entries.toSet()
        return s.split(",").mapNotNull { n -> ShareMetric.entries.firstOrNull { it.name == n } }.toSet()
    }

    fun loadResolution(prefs: SharedPreferences): ShareResolution =
        runCatching { ShareResolution.valueOf(prefs.getString("resolution", null) ?: "MEDIUM") }.getOrDefault(ShareResolution.MEDIUM)

    // region 数据

    fun tiles(metrics: List<ShareMetric>, now: Long = System.currentTimeMillis()): List<ShareTile> {
        val today = QuizStore.dayKey(now)
        val exams = QuizStore.exams.filter { QuizStore.dayKey(it.date) == today }
        return metrics.map { m ->
            when (m) {
                ShareMetric.QUESTIONS -> ShareTile("📝 今日刷题", "${QuizStore.todayCount}", "题")
                ShareMetric.DURATION -> {
                    val mins = QuizStore.todayStudyMinutes
                    if (mins < 60) ShareTile("⏱️ 学习时长", "$mins", "分钟")
                    else ShareTile("⏱️ 学习时长", String.format(Locale.US, "%.1f", mins / 60.0), "小时", "${mins / 60} 小时 ${mins % 60} 分")
                }
                ShareMetric.ACCURACY -> {
                    val n = QuizStore.todayCount
                    val c = QuizStore.user.dailyCorrect[today] ?: 0
                    if (n == 0) ShareTile("🎯 今日正确率", "—", "", "今天还没做题")
                    else ShareTile("🎯 今日正确率", "${(c * 100.0 / n).roundToInt()}", "%", "答对 $c / $n")
                }
                ShareMetric.STREAK -> ShareTile("🔥 连续学习", "${QuizStore.streakDays}", "天")
                ShareMetric.BANK -> bankTile(QuizStore.user.studyLog, now)
                ShareMetric.EXAMS -> ShareTile("📋 今日考试", "${exams.size}", "次")
                ShareMetric.EXAM_ACCURACY ->
                    if (exams.isEmpty()) ShareTile("🏆 考试平均正确率", "—", "", "今天还没考试")
                    else ShareTile(
                        "🏆 考试平均正确率", "${(exams.sumOf { it.accuracy } / exams.size * 100).roundToInt()}", "%",
                        "共 ${exams.size} 次 · 最高 ${pct(exams.maxOf { it.accuracy })}"
                    )
            }
        }
    }

    /** 今天与昨天都练过的题库中，正确率提升最多的一本 */
    private fun bankTile(log: List<StudyLogEntry>, now: Long): ShareTile {
        val today = QuizStore.dayKey(now)
        val yesterday = QuizStore.dayKey(Calendar.getInstance().apply { timeInMillis = now; add(Calendar.DAY_OF_YEAR, -1) }.timeInMillis)
        val stats = HashMap<String, IntArray>() // 今日对、今日总、昨日对、昨日总
        for (e in log) {
            if (e.result != "right" && e.result != "wrong") continue
            val slot = when (QuizStore.dayKey(e.at)) {
                today -> 0
                yesterday -> 2
                else -> continue
            }
            val s = stats.getOrPut(e.bank) { IntArray(4) }
            s[slot + 1]++
            if (e.result == "right") s[slot]++
        }
        val best = stats.filterValues { it[1] > 0 && it[3] > 0 }
            .map { (bank, s) -> Triple(bank, s[0].toDouble() / s[1], s[2].toDouble() / s[3]) }
            .maxByOrNull { it.second - it.third }
            ?: return ShareTile("📈 题库进步", "—", "", "昨天和今天都练过同一题库后可对比", wide = true)
        val delta = ((best.second - best.third) * 100).roundToInt()
        return ShareTile(
            "📈 进步最大：${best.first}", if (delta > 0) "+$delta" else "$delta", "%",
            "正确率 昨天 ${pct(best.third)} → 今天 ${pct(best.second)}", wide = true
        )
    }

    // endregion

    // region 排版

    /** 第一项单独一行放大；其余普通项两两并排，落单的通栏；题库进步通栏放在最后。整体在内容区垂直居中。 */
    fun layout(tiles: List<ShareTile>): List<RectF> {
        if (tiles.isEmpty()) return emptyList()
        val rows = mutableListOf(listOf(0))
        val rest = (1 until tiles.size).toList()
        rest.filter { !tiles[it].wide }.chunked(2).forEach { rows.add(it) }
        rest.filter { tiles[it].wide }.forEach { rows.add(listOf(it)) }

        val top = 180f; val bottom = 905f; val left = 60f; val right = 940f; val gap = 22f
        val weights = rows.indices.map { if (it == 0) 1.45f else 1f }
        val gaps = gap * (rows.size - 1)
        val unit = min((bottom - top - gaps) / weights.sum(), 240f)
        val heights = weights.map { it * unit }
        var y = top + (bottom - top - heights.sum() - gaps) / 2
        val rects = MutableList(tiles.size) { RectF() }
        rows.forEachIndexed { r, row ->
            val w = (right - left - gap * (row.size - 1)) / row.size
            row.forEachIndexed { c, i ->
                val x = left + c * (w + gap)
                rects[i] = RectF(x, y, x + w, y + heights[r])
            }
            y += heights[r] + gap
        }
        return rects
    }

    // endregion

    // region 绘制

    fun render(tiles: List<ShareTile>, size: Int, now: Long = System.currentTimeMillis()): Bitmap {
        val bmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp)
        c.scale(size / CANVAS, size / CANVAS)
        c.drawRect(0f, 0f, CANVAS, CANVAS, Paint().apply {
            shader = LinearGradient(
                0f, 0f, CANVAS, CANVAS,
                intArrayOf(0xFF666BFF.toInt(), 0xFF9E61FF.toInt(), 0xFFFF6BA8.toInt()),
                floatArrayOf(0f, 0.55f, 1f), Shader.TileMode.CLAMP
            )
        })
        glow(c, 860f, 110f, 340f)
        glow(c, 110f, 900f, 300f)
        text(c, "刷题 · 今日学习", paint(44f, heavy, 1f), 60f, 58f)
        text(c, SimpleDateFormat("yyyy年M月d日 EEEE", Locale.CHINA).format(Date(now)), paint(26f, medium, 0.85f), 62f, 116f)
        if (tiles.isEmpty()) {
            val p = paint(34f, bold, 0.9f)
            val s = "请至少选择一项数据"
            text(c, s, p, (CANVAS - p.measureText(s)) / 2, 500f - lineHeight(p) / 2)
        }
        val rects = layout(tiles)
        tiles.forEachIndexed { i, t -> tile(c, t, rects[i], i == 0) }
        val fp = paint(22f, medium, 0.7f)
        val foot = "每天进步一点点"
        text(c, foot, fp, (CANVAS - fp.measureText(foot)) / 2, 940f)
        return bmp
    }

    private fun paint(size: Float, face: Typeface, a: Float) = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        textSize = size
        typeface = face
        color = Color.WHITE
        alpha = (a * 255).roundToInt()
    }

    private fun lineHeight(p: Paint) = p.fontMetrics.let { it.descent - it.ascent }

    /** 以文字顶部为基准绘制 */
    private fun text(c: Canvas, s: String, p: Paint, x: Float, top: Float) = c.drawText(s, x, top - p.fontMetrics.ascent, p)

    private fun fit(s: String, p: Paint, w: Float): String {
        if (p.measureText(s) <= w) return s
        var t = s
        while (t.isNotEmpty() && p.measureText("$t…") > w) t = t.dropLast(1)
        return "$t…"
    }

    private fun glow(c: Canvas, x: Float, y: Float, r: Float) {
        c.drawCircle(x, y, r, Paint(Paint.ANTI_ALIAS_FLAG).apply {
            shader = RadialGradient(x, y, r, Color.argb(72, 255, 255, 255), Color.TRANSPARENT, Shader.TileMode.CLAMP)
        })
    }

    private fun tile(c: Canvas, t: ShareTile, r: RectF, hero: Boolean) {
        val radius = min(40f, r.height() * 0.24f)
        c.drawRoundRect(r, radius, radius, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.argb(if (hero) 66 else 43, 255, 255, 255) })
        c.drawRoundRect(r, radius, radius, Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = 2f
            color = Color.argb(89, 255, 255, 255)
        })

        val pad = min(36f, r.height() * 0.16f)
        val inner = r.width() - pad * 2
        val lp = paint(max(18f, min(if (hero) 32f else 28f, r.height() * 0.14f)), bold, 0.92f)
        text(c, fit(t.label, lp, inner), lp, r.left + pad, r.top + pad)

        var bottom = r.bottom - pad
        val sub = t.sub
        if (sub != null && r.height() >= 150f) {
            val sp = paint(lp.textSize * 0.82f, medium, 0.78f)
            bottom -= lineHeight(sp)
            text(c, fit(sub, sp, inner), sp, r.left + pad, bottom)
            bottom -= 6f
        }
        val top = r.top + pad + lineHeight(lp)

        // 数值字号随卡片高度变化，再按宽度收缩，保证不溢出
        var size = min((bottom - top) / 1.15f, if (hero) 180f else 130f)
        var vp = paint(size, heavy, 1f)
        var up = paint(size * 0.36f, bold, 0.9f)
        fun total() = vp.measureText(t.value) + if (t.unit.isEmpty()) 0f else size * 0.06f + up.measureText(t.unit)
        while (total() > inner && size > 20f) {
            size *= 0.92f
            vp = paint(size, heavy, 1f)
            up = paint(size * 0.36f, bold, 0.9f)
        }
        val vy = top + (bottom - top - lineHeight(vp)) / 2
        text(c, t.value, vp, r.left + pad, vy)
        if (t.unit.isNotEmpty()) {
            c.drawText(t.unit, r.left + pad + vp.measureText(t.value) + size * 0.06f, vy - vp.fontMetrics.ascent, up)
        }
    }

    // endregion

    /** 保存到系统相册（Pictures/刷题）。Android 9 及以下需先获得存储权限。 */
    fun save(context: Context, bmp: Bitmap): Boolean = runCatching {
        val name = "刷题_" + SimpleDateFormat("yyyyMMdd_HHmmss", Locale.US).format(Date()) + ".png"
        if (Build.VERSION.SDK_INT >= 29) {
            val resolver = context.contentResolver
            val values = ContentValues().apply {
                put(MediaStore.Images.Media.DISPLAY_NAME, name)
                put(MediaStore.Images.Media.MIME_TYPE, "image/png")
                put(MediaStore.Images.Media.RELATIVE_PATH, Environment.DIRECTORY_PICTURES + "/刷题")
                put(MediaStore.Images.Media.IS_PENDING, 1)
            }
            val uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values) ?: error("insert failed")
            resolver.openOutputStream(uri)?.use { bmp.compress(Bitmap.CompressFormat.PNG, 100, it) } ?: error("open failed")
            values.clear()
            values.put(MediaStore.Images.Media.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
        } else {
            @Suppress("DEPRECATION")
            val dir = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_PICTURES), "刷题").apply { mkdirs() }
            val f = File(dir, name)
            FileOutputStream(f).use { bmp.compress(Bitmap.CompressFormat.PNG, 100, it) }
            MediaScannerConnection.scanFile(context, arrayOf(f.absolutePath), arrayOf("image/png"), null)
        }
        true
    }.getOrDefault(false)
}
