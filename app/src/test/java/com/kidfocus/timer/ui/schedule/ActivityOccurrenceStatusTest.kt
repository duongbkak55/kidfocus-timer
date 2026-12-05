package com.kidfocus.timer.domain.activity

import com.kidfocus.timer.data.database.*
import com.kidfocus.timer.domain.daylog.*
import com.kidfocus.timer.domain.model.*
import org.junit.Assert.*
import org.junit.Test
import java.time.LocalDate

class ActivityOccurrenceStatusTest {
    private val date = LocalDate.parse("2026-10-23")
    private val task = Activity.Task(ScheduledTask(7, TaskType.READING, "Reading", "x", 16, 0, (1..7).toSet(), 25, 15))
    private val routine = Activity.Routine(task.value.withoutTimerRoutine().copy(id = 7))
    private fun entry(source: DayLogSource, category: DayLogCategory = DayLogCategory.STUDY, end: Int? = null) =
        DayLogEntry(profileId = "default", date = date, taskId = 7, name = "Reading", category = category,
            startMinute = 960, endMinute = end, source = source, createdAt = 1)
    @Test fun earlyAndNaturalDoneManualAndStoppedResultsHaveDistinctStates() {
        assertEquals(ActivityStatus.PENDING, activityStatus(task, date, emptyList(), emptyList()))
        for (source in listOf(DayLogSource.TIMER_DONE, DayLogSource.MANUAL))
            assertEquals(ActivityStatus.DONE, activityStatus(task, date, listOf(entry(source, end = 967)), emptyList()))
        assertEquals(ActivityStatus.RECORDED, activityStatus(task, date, listOf(entry(DayLogSource.TIMER, end = 967)), emptyList()))
    }
    @Test fun runningAndPausedRedoTakePriorityOverOldDoneAndOnlyMatchTheirDate() {
        val logs = listOf(entry(DayLogSource.TIMER_DONE, end = 967))
        val state = TimerState(TimerPhase.Focus, 1500, 1400, true, activityKey = task.key, occurrenceDate = date.toString())
        assertEquals(ActivityStatus.RUNNING, activityStatus(task, date, logs, emptyList(), state))
        assertEquals(ActivityStatus.PAUSED, activityStatus(task, date, logs, emptyList(), state.copy(isRunning = false, isPaused = true)))
        assertEquals(ActivityStatus.PENDING, activityStatus(task, date.plusDays(1), logs, emptyList(), state))
        assertEquals(ActivityStatus.PENDING, activityStatus(routine, date, logs, emptyList(), state))
    }
    @Test fun skipSuppressesOnlyMatchingOccurrenceAndUndoRestoresReminder() {
        val skip = entry(DayLogSource.SKIP)
        assertEquals(ActivityStatus.SKIPPED, activityStatus(task, date, listOf(skip), emptyList()))
        assertFalse(shouldRemind(task, date, listOf(skip)))
        assertTrue(shouldRemind(task, date.plusWeeks(1), listOf(skip)))
        assertTrue(shouldRemind(task, date, listOf(skip.copy(deleted = true))))
        assertTrue(shouldRemind(routine, date, listOf(skip)))
        assertTrue(shouldRemind(task, date, listOf(skip.copy(profileId = "other"))))
    }
    @Test fun routineCompletionsAndDoneLogsSuppressRemindersButDisabledRecordsStayDisabled() {
        val completion = RoutineCompletionEntity(routineId = 7, occurrenceDate = date.toString(), scheduledDeadlineMillis = 1, completedAtMillis = 2, status = "ON_TIME")
        assertEquals(ActivityStatus.DONE, activityStatus(routine, date, emptyList(), listOf(completion)))
        assertFalse(shouldRemind(routine, date, emptyList(), listOf(completion)))
        assertFalse(shouldRemind(task, date, listOf(entry(DayLogSource.TIMER_DONE, end = 967))))
        assertFalse(shouldRemind(Activity.Task(task.value.copy(enabled = false)), date, emptyList()))
    }
}
