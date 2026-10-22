package com.kidfocus.timer.data.daylog

import com.kidfocus.timer.data.repository.DayLogRepository
import com.kidfocus.timer.data.repository.ScheduledTaskRepository
import com.kidfocus.timer.domain.daylog.*
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import java.time.Instant
import java.time.ZoneId
import javax.inject.Inject
import javax.inject.Singleton

data class TimerLogContext(val profileId: String?, val taskId: Long?, val logId: String? = null, val taskTitle: String? = null, val sessionTaskId: String? = taskId?.toString())

/** Owned by the existing timer service, so notification Stop and background completion also close logs. */
@Singleton
class TimerDayLogRecorder @Inject constructor(private val logs: DayLogRepository, private val tasks: ScheduledTaskRepository,
    private val routines: com.kidfocus.timer.data.repository.RoutineRepository? = null) {
    private val mutex = Mutex()
    private var activeId: String? = null
    suspend fun start(taskId: Long?, freeName: String, atMillis: Long = System.currentTimeMillis(),
        zone: ZoneId = ZoneId.systemDefault(), record: Boolean = true,
        freeCategory: DayLogCategory = DayLogCategory.OTHER, routineId: Long? = null): TimerLogContext = mutex.withLock {
        finishLocked(atMillis, zone)
        val profileId = logs.activeProfileId() ?: return@withLock TimerLogContext(null, null)
        if (!record) return@withLock TimerLogContext(profileId, null)
        val task = taskId?.let { id -> tasks.allTasks.first().firstOrNull { it.id == id && it.childProfileId == profileId } }
        val routine = routineId?.let { routines?.getById(it) }?.takeIf { it.childProfileId == profileId }
        val now = Instant.ofEpochMilli(atMillis).atZone(zone)
        val entry = DayLogEntry(profileId = profileId, date = now.toLocalDate(), taskId = task?.id ?: routine?.id,
            name = task?.name ?: routine?.title ?: freeName, category = if (routine != null) DayLogCategory.ROUTINE else task?.taskType?.category?.name?.let(DayLogCategory::valueOf) ?: freeCategory,
            startMinute = now.hour * 60 + now.minute, source = DayLogSource.TIMER, createdAt = atMillis)
        logs.add(entry)
        activeId = entry.id
        if (entry.taskId != null) {
            logs.observe(profileId).first().filter { !it.deleted && it.date == entry.date && it.taskId == entry.taskId &&
                it.source == DayLogSource.SKIP && (it.category == DayLogCategory.ROUTINE) == (entry.category == DayLogCategory.ROUTINE) }
                .forEach { logs.delete(it.id, profileId) }
        }
        TimerLogContext(profileId, task?.id, entry.id, entry.name, task?.id?.toString() ?: routine?.id?.let { "routine:$it" })
    }
    suspend fun finish(atMillis: Long = System.currentTimeMillis(), zone: ZoneId = ZoneId.systemDefault(),
        completed: Boolean = false) = mutex.withLock {
        finishLocked(atMillis, zone, completed)
    }
    private suspend fun finishLocked(atMillis: Long, zone: ZoneId, completed: Boolean = false) {
        val id = activeId ?: return
        val now = Instant.ofEpochMilli(atMillis).atZone(zone)
        logs.finishTimer(id, now.hour * 60 + now.minute, atMillis, completed)
        activeId = null
    }
}
