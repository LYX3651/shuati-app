package com.shuati.app.data

import android.Manifest
import android.app.*
import android.content.*
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import com.shuati.app.MainActivity

class ExamAlerts : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        if (intent.action in listOf(Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED,
                AlarmManager.ACTION_SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED)) {
            prefs.all.keys.forEach { id ->
                val time = PrepNotebook.load(context, id).exam
                schedule(context, id, prefs.getString(id, "").orEmpty(), time)
            }
            return
        }
        val id = intent.getStringExtra("bank") ?: return
        val title = prefs.getString(id, null) ?: return
        val exam = intent.getLongExtra("exam", 0)
        val minutes = intent.getIntExtra("minutes", 0)
        val left = exam - System.currentTimeMillis()
        if (left <= 0 || (minutes == 60 && left <= 1_800_000) || !allowed(context) ||
            PrepNotebook.load(context, id).exam != exam) return
        val open = PendingIntent.getActivity(context, 0, Intent(context, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val notification = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle("$title · 距考试 ${(left + 59999) / 60000} 分钟")
            .setContentText(if (minutes == 60) "打开备考中心，回顾薄弱知识点和易错题。" else "查看最后 30 分钟速记，检查考试用品。")
            .setPriority(NotificationCompat.PRIORITY_HIGH).setAutoCancel(true).setContentIntent(open)
            .setTimeoutAfter(left).build()
        runCatching { context.getSystemService(NotificationManager::class.java).notify("prep:$id", minutes, notification) }
    }

    companion object {
        private const val PREFS = "exam_notifications"
        private const val CHANNEL = "exam_reminders"

        fun allowed(context: Context): Boolean {
            if (Build.VERSION.SDK_INT >= 33 && context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return false
            if (Build.VERSION.SDK_INT >= 26 && context.getSystemService(NotificationManager::class.java)
                    .getNotificationChannel(CHANNEL)?.importance == NotificationManager.IMPORTANCE_NONE) return false
            return NotificationManagerCompat.from(context).areNotificationsEnabled()
        }

        fun upcoming(time: Long, now: Long = System.currentTimeMillis()) = listOf(60, 30).filter { time - it * 60000L > now }

        fun schedule(context: Context, id: String, title: String, exam: Long?): String {
            val alarms = context.getSystemService(AlarmManager::class.java)
            val manager = context.getSystemService(NotificationManager::class.java)
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val offsets = upcoming(exam ?: 0)
            if (offsets.isNotEmpty()) {
                prefs.edit().putString(id, title).apply()
                if (Build.VERSION.SDK_INT >= 26) manager.createNotificationChannel(
                    NotificationChannel(CHANNEL, "考前提醒", NotificationManager.IMPORTANCE_HIGH))
            } else prefs.edit().remove(id).apply()
            var exact = Build.VERSION.SDK_INT < 31 || alarms.canScheduleExactAlarms()
            for (minutes in listOf(60, 30)) {
                val intent = Intent(context, ExamAlerts::class.java)
                    .setData(Uri.Builder().scheme("shuati").authority("exam").appendPath(id).appendPath(minutes.toString()).build())
                    .putExtra("bank", id).putExtra("minutes", minutes).putExtra("exam", exam ?: 0L)
                val pending = PendingIntent.getBroadcast(context, 0, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
                alarms.cancel(pending)
                manager.cancel("prep:$id", minutes)
                if (exam == null || minutes !in offsets) continue
                val at = exam - minutes * 60000L
                if (exact) try {
                    alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending)
                    continue
                } catch (_: SecurityException) { exact = false }
                alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending)
            }
            if (exam == null) return "已取消考试提醒"
            if (offsets.isEmpty()) return "不足 30 分钟，不补发已过时的提醒"
            if (!allowed(context)) return "倒计时已保存，请在系统设置中允许通知"
            return "已安排考前 " + offsets.joinToString("、") + " 分钟提醒" + if (exact) "" else " · 未授权精确闹钟，系统可能延迟"
        }
    }
}
