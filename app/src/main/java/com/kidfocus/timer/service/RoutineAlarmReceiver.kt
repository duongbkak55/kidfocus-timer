package com.kidfocus.timer.service

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.kidfocus.timer.data.repository.RoutineRepository
import dagger.hilt.android.AndroidEntryPoint
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.flow.first
import com.kidfocus.timer.domain.activity.Activity
import com.kidfocus.timer.domain.daylog.DayLogSource
import javax.inject.Inject

@AndroidEntryPoint
class RoutineAlarmReceiver : BroadcastReceiver() {
    @Inject lateinit var repository: RoutineRepository
    @Inject lateinit var scheduler: RoutineAlarmScheduler
    @Inject lateinit var notifications: RoutineNotificationManager
    @Inject lateinit var dayLogs: com.kidfocus.timer.data.repository.DayLogRepository

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != RoutineAlarmScheduler.ACTION_REMIND_ROUTINE) return
        val routineId = intent.getLongExtra(RoutineAlarmScheduler.EXTRA_ROUTINE_ID, -1L)
        if (routineId <= 0L) return

        val pendingResult = goAsync()
        CoroutineScope(SupervisorJob() + Dispatchers.IO).launch {
            try {
                repository.getById(routineId)?.let {
                    if (!it.enabled) return@let
                    val date = java.time.LocalDate.now()
                    val activity = Activity.Routine(it)
                    val skipped = dayLogs.observe(it.childProfileId).first().any { entry -> activity.matches(entry, date) && entry.source == DayLogSource.SKIP }
                    val completed = repository.observeCompletions(date).first().any { row -> row.routineId == it.id }
                    if (!skipped && !completed) notifications.show(it.id, it.title, it.emoji, it.deadlineMinutes, date.toString(), it.linkedTimerMinutes)
                    scheduler.schedule(it, System.currentTimeMillis() + 60_000L)
                }
            } finally {
                pendingResult.finish()
            }
        }
    }
}
