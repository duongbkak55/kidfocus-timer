package com.kidfocus.timer.alarm

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import com.kidfocus.timer.domain.model.ScheduledTask
import dagger.hilt.android.qualifiers.ApplicationContext
import java.util.Calendar
import javax.inject.Inject
import javax.inject.Singleton

@Singleton
class AlarmScheduler @Inject constructor(
    @ApplicationContext private val context: Context,
) {
    private val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager

    fun scheduleAll(tasks: List<ScheduledTask>) {
        tasks.forEach { task ->
            cancelTask(task)
            if (task.enabled) scheduleTask(task)
        }
    }

    fun scheduleTask(task: ScheduledTask) {
        cancelTask(task)
        if (!task.enabled || task.daysOfWeek.isEmpty()) return

        task.daysOfWeek.forEach { dayOfWeek ->
            val triggerMs = nextOccurrenceMs(dayOfWeek, task.hour, task.minute)
            val pendingIntent = buildPendingIntent(task, dayOfWeek) ?: return@forEach

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && !alarmManager.canScheduleExactAlarms()) {
                alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerMs, pendingIntent)
            } else {
                try {
                    alarmManager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerMs, pendingIntent)
                } catch (_: SecurityException) {
                    alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerMs, pendingIntent)
                }
            }
        }
    }

    fun cancelNotification(task: ScheduledTask) {
        context.getSystemService(android.app.NotificationManager::class.java).cancel(1000 + task.name.hashCode())
    }

    fun cancelTask(task: ScheduledTask) {
        (1..7).forEach { day ->
            listOf(false, true).forEach { legacy ->
                buildPendingIntent(task, day, legacy, cancel = true)?.let {
                    alarmManager.cancel(it)
                    it.cancel()
                }
            }
        }
    }

    private fun buildPendingIntent(task: ScheduledTask, dayOfWeek: Int, legacy: Boolean = false, cancel: Boolean = false): PendingIntent? {
        val intent = Intent(context, TaskAlarmReceiver::class.java).apply {
            if (!legacy) data = Uri.parse("kidfocus://task/${task.id}/$dayOfWeek")
            putExtra(TaskAlarmReceiver.EXTRA_TASK_ID, task.id)
            putExtra(TaskAlarmReceiver.EXTRA_TASK_NAME, task.name)
            putExtra(TaskAlarmReceiver.EXTRA_TASK_EMOJI, task.emoji)
            putExtra(TaskAlarmReceiver.EXTRA_FOCUS_MINUTES, task.focusDurationMinutes)
            putExtra(TaskAlarmReceiver.EXTRA_DAY_OF_WEEK, dayOfWeek)
        }
        // Unique request code per task + day
        val requestCode = if (legacy) (task.id * 10 + dayOfWeek).toInt()
            else ((task.id xor (task.id ushr 32)).toInt() and Int.MAX_VALUE)
        return PendingIntent.getBroadcast(
            context,
            requestCode,
            intent,
            (if (cancel) PendingIntent.FLAG_NO_CREATE else PendingIntent.FLAG_UPDATE_CURRENT) or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun nextOccurrenceMs(dayOfWeek: Int, hour: Int, minute: Int): Long {
        val now = Calendar.getInstance()
        val target = Calendar.getInstance().apply {
            set(Calendar.DAY_OF_WEEK, dayOfWeek)
            set(Calendar.HOUR_OF_DAY, hour)
            set(Calendar.MINUTE, minute)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
        // Keep a future occurrence even when Undo restores it less than one minute away.
        if (target.timeInMillis <= now.timeInMillis) {
            target.add(Calendar.WEEK_OF_YEAR, 1)
        }
        return target.timeInMillis
    }
}
