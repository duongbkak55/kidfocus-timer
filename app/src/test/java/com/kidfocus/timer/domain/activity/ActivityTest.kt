package com.kidfocus.timer.domain.activity

import com.kidfocus.timer.data.database.RoutineEntity
import com.kidfocus.timer.domain.daylog.*
import com.kidfocus.timer.domain.model.*
import org.junit.Assert.*
import org.junit.Test
import java.time.LocalDate

class ActivityTest {
    private val task = ScheduledTask(7, TaskType.MUSIC_PRACTICE, "Music practice", "🎵", 21, 20, setOf(1, 2, 7), 25, 5)
    private val routine = task.withoutTimerRoutine().copy(id = 7)
    @Test fun calendarDaysRoundTripIncludingSundayAndSaturday() {
        assertEquals(task.daysOfWeek, Activity.Routine(routine).days)
        assertEquals(0b1100001, routine.repeatDaysMask)
    }
    @Test fun activityKeysAndUiOnlyIdsCannotCollideForLegacyIds() {
        val a = Activity.Task(task); val b = Activity.Routine(routine)
        assertNotEquals(a.key, b.key)
        assertEquals(7L, a.asTimelineTask().id); assertEquals(-7L, b.asTimelineTask().id)
        assertEquals(0, b.asTimelineTask().focusDurationMinutes)
        assertNull(b.timer)
    }
    @Test fun duplicateRequiresSameProfileTimeDaysAndCompatibleTimer() {
        assertEquals(1, duplicateActivities(activityList(listOf(task), listOf(routine), "default")).size)
        for (different in listOf(routine.copy(title = "Read"), routine.copy(deadlineMinutes = 1200),
            routine.copy(repeatDaysMask = 127), routine.copy(enabled = false),
            routine.copy(childProfileId = "other"), routine.copy(linkedTimerMinutes = 30))) {
            assertTrue(duplicateActivities(listOf(Activity.Task(task), Activity.Routine(different))).isEmpty())
        }
    }
    @Test fun duplicateNormalizesCaseAndWhitespaceButNeverSilentlyDeletesRows() {
        val list = activityList(listOf(task), listOf(routine.copy(title = "  MUSIC   practice ")), "default")
        assertEquals(2, list.size); assertEquals(1, duplicateActivities(list).size)
    }
    @Test fun taskAndRoutineOccurrenceWithSameLegacyIdAreIsolated() {
        val date = LocalDate.of(2026, 10, 22)
        val skip = DayLogEntry(profileId = "default", date = date, taskId = 7, name = "Music practice",
            category = DayLogCategory.ROUTINE, startMinute = 1280, source = DayLogSource.SKIP, createdAt = 1)
        assertTrue(Activity.Routine(routine).matches(skip, date))
        assertFalse(Activity.Task(task).matches(skip, date))
        assertFalse(Activity.Routine(routine).matches(skip.copy(profileId = "other"), date))
        assertFalse(Activity.Routine(routine).matches(skip, date.plusDays(1)))
        assertFalse(Activity.Routine(routine).matches(skip.copy(deleted = true), date))
    }
    @Test fun routineSkipDoesNotMarkUnrelatedTaskSkippedInComparison() {
        val date = LocalDate.of(2026, 10, 19) // Monday Calendar=2
        val skip = DayLogEntry(profileId = "default", date = date, taskId = 7, name = "Music practice",
            category = DayLogCategory.ROUTINE, startMinute = 1280, source = DayLogSource.SKIP, createdAt = 1)
        val comparison = compareWeek(date, listOf(task), com.kidfocus.timer.domain.schedule.ScheduleAnchors(), listOf(skip), date, 1439)
        assertFalse(comparison.days.flatMap { it.rows }.any { it.status == DayComparisonStatus.SKIPPED })
    }
    @Test fun changingTimerOffPreservesProfilePhotoAndEnabledState() {
        val original = task.copy(photoUri = "content://local/1", enabled = false, childProfileId = "child-b")
        val converted = original.withoutTimerRoutine()
        assertEquals(0L, converted.id); assertEquals(original.childProfileId, converted.childProfileId)
        assertEquals(original.photoUri, converted.photoUri); assertFalse(converted.enabled)
        assertNull(converted.linkedTimerMinutes)
    }
    @Test fun directCompletionAppearsInHistoryWithoutInventingFocusMinutes() {
        val date = LocalDate.of(2026, 10, 23)
        val done = DayLogEntry(profileId = "default", date = date, taskId = 7, name = "Music practice",
            category = DayLogCategory.STUDY, startMinute = 1200, endMinute = 1200, source = DayLogSource.MANUAL, createdAt = 1)
        val history = buildFocusHistory(emptyList(), emptyList(), emptyList(), "default", today = date,
            actuals = listOf(done, done.copy(profileId = "other"), done.copy(deleted = true)))
        assertEquals(0, history.weekMinutes); assertEquals(0, history.weekSessions)
        assertEquals(1, history.days.single().rows.size)
        assertEquals("Music practice", history.days.single().rows.single().title)
        assertTrue(history.days.single().rows.single().manual)
    }

}
