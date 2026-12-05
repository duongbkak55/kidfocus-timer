package com.kidfocus.timer.domain.activity

import com.kidfocus.timer.data.database.RoutineEntity
import com.kidfocus.timer.domain.model.ScheduledTask
import com.kidfocus.timer.domain.model.TaskType
import com.kidfocus.timer.domain.daylog.*
import java.time.LocalDate
import java.util.Locale

/** Presentation adapter. A routine and task with the same legacy ID remain distinct. */
sealed interface Activity {
    val id: Long
    val key: String
    val name: String
    val profileId: String
    val minute: Int
    val days: Set<Int> // Calendar convention: Sunday=1.
    val enabled: Boolean
    val timer: Int?
    data class Task(val value: ScheduledTask) : Activity {
        override val id get() = value.id
        override val key get() = "tasks:$id"
        override val name get() = value.name
        override val profileId get() = value.childProfileId
        override val minute get() = value.hour * 60 + value.minute
        override val days get() = value.daysOfWeek
        override val enabled get() = value.enabled
        override val timer get() = value.focusDurationMinutes
    }
    data class Routine(val value: RoutineEntity) : Activity {
        override val id get() = value.id
        override val key get() = "routines:$id"
        override val name get() = value.title
        override val profileId get() = value.childProfileId
        override val minute get() = value.deadlineMinutes
        override val days get() = (1..7).filter { day -> value.repeatDaysMask and (1 shl ((if (day == 1) 7 else day - 1) - 1)) != 0 }.toSet()
        override val enabled get() = value.enabled
        override val timer get() = value.linkedTimerMinutes
    }
    fun matches(entry: DayLogEntry, date: LocalDate) = !entry.deleted && entry.profileId == profileId &&
        entry.date == date && entry.taskId == id && (entry.category == DayLogCategory.ROUTINE) == (this is Routine)
}

fun activityList(tasks: List<ScheduledTask>, routines: List<RoutineEntity>, profileId: String): List<Activity> =
    (tasks.map(Activity::Task) + routines.map(Activity::Routine)).filter { it.profileId == profileId }
        .sortedWith(compareBy({ it.minute }, { it.key }))

fun duplicateActivities(items: List<Activity>): List<Pair<Activity.Task, Activity.Routine>> {
    fun normalized(name: String) = name.trim().replace(Regex("\\s+"), " ").lowercase(Locale.ROOT)
    return items.filterIsInstance<Activity.Task>().filter { it.enabled }.flatMap { a ->
        items.filterIsInstance<Activity.Routine>().filter { b -> b.enabled && a.profileId == b.profileId &&
            normalized(a.name) == normalized(b.name) && a.minute == b.minute && a.days == b.days &&
            (b.timer == null || a.timer == b.timer) }.map { a to it }
    }
}

/** Negative IDs are UI-only and are never sent to storage, alarms or timer task IDs. */
fun Activity.asTimelineTask(): ScheduledTask = when (this) {
    is Activity.Task -> value
    is Activity.Routine -> ScheduledTask(-id, TaskType.CUSTOM, name, value.emoji, minute / 60, minute % 60,
        days, timer ?: 0, 0, enabled, true, profileId, value.photoUri)
}

fun ScheduledTask.withoutTimerRoutine() = RoutineEntity(title = name, emoji = emoji,
    deadlineMinutes = hour * 60 + minute,
    repeatDaysMask = daysOfWeek.fold(0) { mask, day -> mask or (1 shl ((if (day == 1) 7 else day - 1) - 1)) },
    enabled = enabled, linkedTimerMinutes = null, childProfileId = childProfileId, photoUri = photoUri)

enum class ActivityStatus { PENDING, RUNNING, PAUSED, DONE, SKIPPED, RECORDED }

fun activityStatus(item: Activity, date: LocalDate, entries: List<DayLogEntry>,
    completions: List<com.kidfocus.timer.data.database.RoutineCompletionEntity>,
    timer: com.kidfocus.timer.domain.model.TimerState = com.kidfocus.timer.domain.model.TimerState.IDLE): ActivityStatus {
    if (timer.phase.isFocus && timer.activityKey == item.key && (timer.occurrenceDate == null || timer.occurrenceDate == date.toString())) {
        if (timer.isPaused) return ActivityStatus.PAUSED
        if (timer.isRunning) return ActivityStatus.RUNNING
    }
    val actual = entries.filter { item.matches(it, date) }
    if (actual.any { it.source == DayLogSource.TIMER_DONE || it.source == DayLogSource.MANUAL && it.endMinute != null } ||
        item is Activity.Routine && completions.any { it.routineId == item.id && it.occurrenceDate == date.toString() && it.status in setOf("ON_TIME", "LATE") }) return ActivityStatus.DONE
    if (actual.any { it.source == DayLogSource.SKIP }) return ActivityStatus.SKIPPED
    if (actual.any { it.endMinute != null }) return ActivityStatus.RECORDED
    return ActivityStatus.PENDING
}

fun shouldRemind(item: Activity, date: LocalDate, entries: List<DayLogEntry>,
    completions: List<com.kidfocus.timer.data.database.RoutineCompletionEntity> = emptyList()) =
    item.enabled && com.kidfocus.timer.domain.schedule.DayCodec.toCalendar(date.dayOfWeek) in item.days &&
        activityStatus(item, date, entries, completions) !in setOf(ActivityStatus.DONE, ActivityStatus.SKIPPED)
