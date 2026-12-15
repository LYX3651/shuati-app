package com.shuati.app.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import com.shuati.app.MainActivity
import com.shuati.app.R
import com.shuati.app.data.WidgetSnapshot

object Widgets {
    fun updateAll(c: Context) {
        val m = AppWidgetManager.getInstance(c) ?: return
        m.getAppWidgetIds(ComponentName(c, TodayWidget::class.java)).forEach { TodayWidget.render(c, m, it) }
        m.getAppWidgetIds(ComponentName(c, BanksWidget::class.java)).forEach { BanksWidget.render(c, m, it) }
    }

    fun openApp(c: Context): PendingIntent = PendingIntent.getActivity(
        c, 0, Intent(c, MainActivity::class.java).setAction(Intent.ACTION_MAIN).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    )

    fun size(m: AppWidgetManager, id: Int): Pair<Int, Int> {
        val o = m.getAppWidgetOptions(id)
        return o.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0) to o.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 0)
    }
}

/** 今日刷题：题数、正确率、连续天数；够宽时显示近 7 天 */
class TodayWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) = ids.forEach { render(context, manager, it) }

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle?) = render(context, manager, id)

    companion object {
        fun render(c: Context, m: AppWidgetManager, id: Int) {
            val s = WidgetSnapshot.load(c) ?: WidgetSnapshot()
            val v = RemoteViews(c.packageName, R.layout.widget_today)
            v.setTextViewText(R.id.today_count, "${s.today}")
            v.setTextViewText(R.id.today_accuracy, if (s.today == 0) "今天还没开始" else "正确率 ${s.accuracy}%")
            v.setTextViewText(R.id.today_streak, "连续 ${s.streak} 天")
            val wide = Widgets.size(m, id).first >= 220
            v.setViewVisibility(R.id.today_chart, if (wide) View.VISIBLE else View.GONE)
            if (wide) v.setImageViewBitmap(R.id.today_chart, chart(c, s.week))
            v.setOnClickPendingIntent(R.id.widget_root, Widgets.openApp(c))
            m.updateAppWidget(id, v)
        }

        private fun chart(c: Context, week: List<Pair<String, Int>>): Bitmap {
            val w = 480
            val h = 300
            val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
            val cv = Canvas(bmp)
            val top = week.maxOf { it.second }.coerceAtLeast(1)
            val col = w / 7f
            val label = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = c.getColor(R.color.widget_sub); textSize = 28f; textAlign = Paint.Align.CENTER
            }
            val bar = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = c.getColor(R.color.widget_accent) }
            week.forEachIndexed { i, (name, n) ->
                val x = col * i + col / 2
                val full = h - 90f
                val bh = maxOf(12f, full * n / top)
                bar.alpha = if (i == 6) 255 else 110
                cv.drawRoundRect(RectF(x - 14f, 46f + full - bh, x + 14f, 46f + full), 14f, 14f, bar)
                cv.drawText(name, x, h - 8f, label)
                if (n > 0) cv.drawText("$n", x, 46f + full - bh - 10f, label)
            }
            return bmp
        }
    }
}

/** 题库进度：最近学习的排在前面，按高度决定显示几个 */
class BanksWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) = ids.forEach { render(context, manager, it) }

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle?) = render(context, manager, id)

    companion object {
        fun render(c: Context, m: AppWidgetManager, id: Int) {
            val banks = WidgetSnapshot.load(c)?.banksByRecent ?: emptyList()
            val v = RemoteViews(c.packageName, R.layout.widget_banks)
            val height = Widgets.size(m, id).second.let { if (it <= 0) 110 else it }
            val rows = ((height - 52) / 40).coerceIn(1, 8)
            v.setTextViewText(R.id.banks_total, if (banks.size > rows) "共 ${banks.size} 个" else "")
            v.setViewVisibility(R.id.banks_empty, if (banks.isEmpty()) View.VISIBLE else View.GONE)
            v.removeAllViews(R.id.banks_list)
            banks.take(rows).forEach { b ->
                val r = RemoteViews(c.packageName, R.layout.widget_bank_row)
                r.setTextViewText(R.id.row_title, b.title)
                r.setTextViewText(R.id.row_count, "${b.answered}/${b.total} · ${b.percent}%")
                r.setProgressBar(R.id.row_progress, 100, b.percent, false)
                v.addView(R.id.banks_list, r)
            }
            v.setOnClickPendingIntent(R.id.widget_root, Widgets.openApp(c))
            m.updateAppWidget(id, v)
        }
    }
}
