package com.kidfocus.timer.ui.viewmodel

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import androidx.room.withTransaction
import com.kidfocus.timer.alarm.AlarmScheduler
import com.kidfocus.timer.data.database.SessionDatabase
import com.kidfocus.timer.data.repository.*
import com.kidfocus.timer.domain.activity.*
import com.kidfocus.timer.domain.daylog.*
import com.kidfocus.timer.domain.model.ScheduledTask
import com.kidfocus.timer.service.RoutineAlarmScheduler
import com.kidfocus.timer.service.RoutineNotificationManager
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.flow.*
import kotlinx.coroutines.launch
import java.time.LocalDate
import java.time.LocalTime
import java.util.UUID
import javax.inject.Inject

@HiltViewModel
@OptIn(kotlinx.coroutines.ExperimentalCoroutinesApi::class)
class ActivityViewModel @Inject constructor(
    private val tasks: ScheduledTaskRepository,
    private val routines: RoutineRepository,
    private val logs: DayLogRepository,
    private val profiles: ChildProfileRepository,
    private val db: SessionDatabase,
    private val taskAlarms: AlarmScheduler,
    private val routineAlarms: RoutineAlarmScheduler,
    private val notifications: RoutineNotificationManager,
) : ViewModel() {
    val items = combine(tasks.allTasks, routines.observeAll(), profiles.activeProfileId, ::activityList)
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), emptyList())
    val completions = routines.observeAllCompletions().stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), emptyList())
    val entries = profiles.activeProfileId.flatMapLatest(logs::observe)
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), emptyList())
    private val _busy = MutableStateFlow(false)
    val busy = _busy.asStateFlow()
    private val _error = MutableStateFlow(false)
    val error = _error.asStateFlow()

    data class Deleted(val activity: Activity, val completions: List<com.kidfocus.timer.data.database.RoutineCompletionEntity>)
    private val _deleted = MutableStateFlow<Deleted?>(null)
    val deleted = _deleted.asStateFlow()
    fun delete(activity: Activity, onDeleted: () -> Unit = {}) = perform {
        checkProfile(activity)
        val snapshot = db.withTransaction {
            when (activity) {
                is Activity.Task -> {
                    check(db.scheduledTaskDao().getAllForSync().firstOrNull { it.id == activity.id }?.toDomain() == activity.value)
                    tasks.delete(activity.value)
                    Deleted(activity, emptyList())
                }
                is Activity.Routine -> {
                    check(routines.getById(activity.id) == activity.value)
                    val completions = db.routineDao().getAllCompletionsForSync().filter { it.routineId == activity.id }
                    routines.delete(activity.value)
                    Deleted(activity, completions)
                }
            }
        }
        when (activity) {
            is Activity.Task -> { taskAlarms.cancelTask(activity.value); taskAlarms.cancelNotification(activity.value) }
            is Activity.Routine -> { routineAlarms.cancel(activity.id); notifications.cancel(activity.id) }
        }
        _deleted.value = snapshot
        onDeleted()
    }
    fun undoDelete() = perform {
        val snapshot = _deleted.value ?: return@perform
        val activity = snapshot.activity
        checkProfile(activity)
        db.withTransaction {
            when (activity) {
                is Activity.Task -> {
                    check(db.scheduledTaskDao().getAllForSync().none { it.id == activity.id })
                    tasks.save(activity.value)
                }
                is Activity.Routine -> {
                    check(routines.getById(activity.id) == null)
                    db.routineDao().insert(activity.value)
                    db.routineDao().insertAllCompletions(snapshot.completions)
                }
            }
        }
        when (activity) {
            is Activity.Task -> taskAlarms.scheduleTask(activity.value)
            is Activity.Routine -> routineAlarms.schedule(activity.value)
        }
        _deleted.value = null
    }
    private fun perform(block: suspend () -> Unit) {
        if (_busy.value) return
        _busy.value = true; _error.value = false
        viewModelScope.launch {
            try { block() } catch (e: Exception) {
                if (e is kotlinx.coroutines.CancellationException) throw e
                _error.value = true
            } finally { _busy.value = false }
        }
    }
    private suspend fun checkProfile(activity: Activity) {
        check(logs.activeProfileId() == activity.profileId)
    }
    fun completeFree(name: String, onSaved: () -> Unit) = perform {
        val profile = logs.activeProfileId() ?: error("No active profile")
        val minute = LocalTime.now().let { it.hour * 60 + it.minute }
        logs.add(DayLogEntry(profileId = profile, date = LocalDate.now(), name = name.trim(),
            category = DayLogCategory.OTHER, startMinute = minute, endMinute = minute,
            source = DayLogSource.MANUAL, createdAt = System.currentTimeMillis()))
        onSaved()
    }
    fun complete(activity: Activity) = perform {
        checkProfile(activity)
        if (activity is Activity.Routine) {
            routines.complete(activity.value, LocalDate.now())
            notifications.cancel(activity.id)
        } else {
            val now = LocalTime.now(); val minute = now.hour * 60 + now.minute
            val id = UUID.nameUUIDFromBytes("activity:task:${activity.id}:${LocalDate.now()}:done".toByteArray()).toString()
            if (logs.get(id)?.deleted != false) logs.add(DayLogEntry(id = id, profileId = activity.profileId,
                date = LocalDate.now(), taskId = activity.id, name = activity.name,
                category = DayLogCategory.valueOf((activity as Activity.Task).value.taskType.category.name),
                startMinute = minute, endMinute = minute, source = DayLogSource.MANUAL, createdAt = System.currentTimeMillis()))
        }
    }
    fun skip(activity: Activity) = perform {
        checkProfile(activity)
        if (!activity.enabled || java.util.Calendar.getInstance().get(java.util.Calendar.DAY_OF_WEEK) !in activity.days) return@perform
        if (entries.value.any { activity.matches(it, LocalDate.now()) && it.source == DayLogSource.SKIP }) return@perform
        logs.add(DayLogEntry(profileId = activity.profileId, date = LocalDate.now(), taskId = activity.id,
            name = activity.name, category = if (activity is Activity.Routine) DayLogCategory.ROUTINE else
                DayLogCategory.valueOf((activity as Activity.Task).value.taskType.category.name),
            startMinute = activity.minute, source = DayLogSource.SKIP, createdAt = System.currentTimeMillis()))
        if (activity is Activity.Routine) notifications.cancel(activity.id)
        else taskAlarms.cancelNotification((activity as Activity.Task).value)
    }
    fun undo(entry: DayLogEntry) = perform {
        check(logs.activeProfileId() == entry.profileId && entry.date == LocalDate.now() && entry.source == DayLogSource.SKIP)
        val related = logs.observe(entry.profileId).first().filter { !it.deleted && it.date == entry.date &&
            it.taskId == entry.taskId && it.source == DayLogSource.SKIP && (it.category == DayLogCategory.ROUTINE) == (entry.category == DayLogCategory.ROUTINE) }
        related.forEach { logs.delete(it.id, entry.profileId) }
        if (entry.category == DayLogCategory.ROUTINE) {
            routines.getById(entry.taskId!!)?.takeIf { it.enabled && it.childProfileId == entry.profileId }?.let { routine ->
                val now = System.currentTimeMillis()
                val deadline = com.kidfocus.timer.domain.model.RoutineTime.deadlineMillis(entry.date, routine.deadlineMinutes)
                if (now < deadline) routineAlarms.schedule(if (deadline - routine.reminderMinutesBefore * 60_000L <= now) routine.copy(reminderMinutesBefore = 0) else routine)
            }
        } else tasks.getEnabledTasks().firstOrNull { it.id == entry.taskId && it.childProfileId == entry.profileId }?.let(taskAlarms::scheduleTask)
    }
    fun merge(pair: Pair<Activity.Task, Activity.Routine>) = perform {
        checkProfile(pair.first)
        val current = items.value
        check(duplicateActivities(current).any { it.first == pair.first && it.second == pair.second })
        routines.save(pair.second.value.copy(enabled = false))
        routineAlarms.cancel(pair.second.id); notifications.cancel(pair.second.id)
    }
    fun saveRoutine(routine: com.kidfocus.timer.data.database.RoutineEntity, onSaved: () -> Unit) = perform {
        check(logs.activeProfileId() == routine.childProfileId)
        val saved = routines.save(routine)
        routineAlarms.schedule(saved)
        onSaved()
    }
    fun saveTimed(task: ScheduledTask, onSaved: () -> Unit) = perform {
        val scoped = task.copy(childProfileId = if (task.id == 0L) profiles.activeProfileId.first() else task.childProfileId)
        check(logs.activeProfileId() == scoped.childProfileId)
        val id = if (scoped.id == 0L) tasks.save(scoped) else { tasks.update(scoped); scoped.id }
        val saved = scoped.copy(id = id)
        if (saved.enabled) taskAlarms.scheduleTask(saved) else taskAlarms.cancelTask(saved)
        onSaved()
    }
    fun saveWithoutTimer(task: ScheduledTask, onSaved: () -> Unit) = perform {
        val scoped = task.copy(childProfileId = if (task.id == 0L) profiles.activeProfileId.first() else task.childProfileId)
        check(logs.activeProfileId() == scoped.childProfileId)
        val saved = db.withTransaction {
            val replacement = routines.save(scoped.withoutTimerRoutine())
            if (scoped.id != 0L) tasks.update(scoped.copy(enabled = false))
            replacement
        }
        if (scoped.id != 0L) taskAlarms.cancelTask(scoped)
        routineAlarms.schedule(saved)
        onSaved()
    }
}
