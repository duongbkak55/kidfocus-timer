package com.kidfocus.timer.ui.viewmodel

import android.app.Application
import androidx.lifecycle.viewModelScope
import androidx.room.Room
import com.kidfocus.timer.alarm.AlarmScheduler
import com.kidfocus.timer.data.database.*
import com.kidfocus.timer.data.repository.*
import com.kidfocus.timer.domain.model.*
import com.kidfocus.timer.service.*
import io.mockk.*
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.test.*
import org.junit.*
import org.junit.Assert.*
import org.junit.runner.RunWith
import org.robolectric.*
import org.robolectric.annotation.Config

@OptIn(ExperimentalCoroutinesApi::class)
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [28], application = Application::class)
class ActivityPersistenceTest {
    private lateinit var db: SessionDatabase
    private lateinit var tasks: ScheduledTaskRepository
    private lateinit var routines: RoutineRepository
    private val profiles = mockk<ChildProfileRepository>()
    private val logs = mockk<DayLogRepository>()
    private val alarms = mockk<AlarmScheduler>(relaxed = true)
    private val routineAlarms = mockk<RoutineAlarmScheduler>(relaxed = true)
    private val notifications = mockk<RoutineNotificationManager>(relaxed = true)
    private val dispatcher = StandardTestDispatcher()
    private var vm: ActivityViewModel? = null
    private val task = ScheduledTask(7, TaskType.MUSIC_PRACTICE, "Music practice", "🎵", 21, 20, (1..7).toSet(), 25, 5)
    @Before fun setup() {
        Dispatchers.setMain(dispatcher)
        db = Room.inMemoryDatabaseBuilder(RuntimeEnvironment.getApplication(), SessionDatabase::class.java).allowMainThreadQueries().build()
        tasks = ScheduledTaskRepository(db.scheduledTaskDao()); routines = RoutineRepository(db.routineDao())
        every { profiles.activeProfileId } returns MutableStateFlow("default")
        every { logs.observe(any()) } returns MutableStateFlow(emptyList())
        coEvery { logs.activeProfileId() } returns "default"
    }
    @After fun close() { vm?.viewModelScope?.cancel(); db.close(); Dispatchers.resetMain() }
    private fun create(repo: ScheduledTaskRepository = tasks) = ActivityViewModel(repo, routines, logs, profiles, db, alarms, routineAlarms, notifications).also { vm = it }
    @Test fun convertingTimerOffDisablesOriginalAndKeepsHistory() = runTest(dispatcher) {
        tasks.save(task)
        db.sessionDao().insertSession(SessionEntity(durationSeconds = 90, isFocus = true, timestampMillis = 1,
            taskId = "7", taskTitle = "Music practice", completed = false))
        var saved = false
        val model = create()
        model.saveWithoutTimer(task) { saved = true }
        model.busy.first { !it }
        assertTrue(saved)
        assertFalse(db.scheduledTaskDao().getAllForSync().single().enabled)
        assertEquals(1, db.routineDao().getAllForSync().size)
        assertNull(db.routineDao().getAllForSync().single().linkedTimerMinutes)
        assertEquals(1, db.sessionDao().getAllForSync().size)
        verify { alarms.cancelTask(task) }
    }
    @Test fun conversionRollsBackReplacementIfDisablingOriginalFails() = runTest(dispatcher) {
        tasks.save(task)
        val failing = mockk<ScheduledTaskRepository>()
        every { failing.allTasks } returns MutableStateFlow(listOf(task))
        coEvery { failing.update(any()) } throws IllegalStateException("storage")
        val model = create(failing)
        model.saveWithoutTimer(task) { fail("Must not navigate after failure") }
        model.busy.first { !it }
        assertTrue(model.error.value)
        assertTrue(db.scheduledTaskDao().getAllForSync().single().enabled)
        assertTrue(db.routineDao().getAllForSync().isEmpty())
        verify(exactly = 0) { routineAlarms.schedule(any()) }
    }
    @Test fun changedProfileRejectsWriteWithoutNavigating() = runTest(dispatcher) {
        coEvery { logs.activeProfileId() } returns "other"
        val model = create()
        model.saveTimed(task) { fail("Profile changed") }
        model.busy.first { !it }
        assertTrue(model.error.value); assertTrue(db.scheduledTaskDao().getAllForSync().isEmpty())
    }

    @Test fun deleteAndUndoRestoreSameTaskIdAndDisabledStateWithoutTouchingSessions() = runTest(dispatcher) {
        val disabled = task.copy(enabled = false)
        tasks.save(disabled)
        db.sessionDao().insertSession(SessionEntity(durationSeconds = 60, isFocus = true, timestampMillis = 1, taskId = "7"))
        val model = create()
        var navigated = false
        model.delete(com.kidfocus.timer.domain.activity.Activity.Task(disabled)) { navigated = true }
        model.busy.first { !it }
        assertTrue(navigated); assertTrue(db.scheduledTaskDao().getAllForSync().isEmpty())
        model.undoDelete(); model.busy.first { !it }
        assertEquals(disabled, db.scheduledTaskDao().getAllForSync().single().toDomain())
        assertEquals(1, db.sessionDao().getAllForSync().size); assertNull(model.deleted.value)
    }
    @Test fun routineDeleteAndUndoRestoreCompletionForeignKeysAndPreserveIds() = runTest(dispatcher) {
        val routine = routines.save(RoutineEntity(title = "Reading", deadlineMinutes = 960, repeatDaysMask = 127))
        val completion = RoutineCompletionEntity(id = 19, routineId = routine.id, occurrenceDate = "2026-10-23", scheduledDeadlineMillis = 1, completedAtMillis = 2, status = "ON_TIME")
        db.routineDao().insertAllCompletions(listOf(completion))
        val model = create()
        model.delete(com.kidfocus.timer.domain.activity.Activity.Routine(routine)); model.busy.first { !it }
        assertTrue(db.routineDao().getAllCompletionsForSync().isEmpty())
        model.undoDelete(); model.busy.first { !it }
        assertEquals(routine, routines.getById(routine.id))
        assertEquals(completion, db.routineDao().getAllCompletionsForSync().single())
    }
    @Test fun failedDeleteKeepsRecordAndDoesNotNavigateOrOfferFalseUndo() = runTest(dispatcher) {
        tasks.save(task)
        val failing = mockk<ScheduledTaskRepository>()
        every { failing.allTasks } returns MutableStateFlow(listOf(task))
        coEvery { failing.delete(any()) } throws IllegalStateException("storage")
        val model = create(failing)
        model.delete(com.kidfocus.timer.domain.activity.Activity.Task(task)) { fail("Must retain editor") }
        model.busy.first { !it }
        assertTrue(model.error.value); assertNull(model.deleted.value)
        assertEquals(task, db.scheduledTaskDao().getAllForSync().single().toDomain())
    }
    @Test fun editingDisabledTaskDoesNotEnableOrScheduleItAndDuplicateTapSavesOnce() = runTest(dispatcher) {
        val disabled = task.copy(enabled = false)
        tasks.save(disabled)
        val model = create()
        var callbacks = 0
        model.saveTimed(disabled.copy(name = "New name")) { callbacks++ }
        model.saveTimed(disabled.copy(name = "Duplicate")) { callbacks++ }
        model.busy.first { !it }
        assertEquals(1, callbacks)
        assertEquals("New name", db.scheduledTaskDao().getAllForSync().single().name)
        assertFalse(db.scheduledTaskDao().getAllForSync().single().enabled)
        verify(exactly = 0) { alarms.scheduleTask(any()) }
    }

    @Test fun skipCancelsVisibleReminderAndUndoClearsOnlySameOccurrenceThenSchedulesOnce() = runTest(dispatcher) {
        tasks.save(task)
        val date = java.time.LocalDate.now()
        val skip = com.kidfocus.timer.domain.daylog.DayLogEntry(profileId = "default", date = date, taskId = task.id, name = task.name,
            category = com.kidfocus.timer.domain.daylog.DayLogCategory.STUDY, startMinute = 1200,
            source = com.kidfocus.timer.domain.daylog.DayLogSource.SKIP, createdAt = 1)
        val duplicate = skip.copy(id = "other-skip")
        val otherDay = skip.copy(id = "other-day", date = date.minusDays(1))
        val otherKind = skip.copy(id = "routine-skip", category = com.kidfocus.timer.domain.daylog.DayLogCategory.ROUTINE)
        every { logs.observe("default") } returns MutableStateFlow(listOf(skip, duplicate, otherDay, otherKind))
        coEvery { logs.add(any()) } just Runs
        coEvery { logs.delete(any(), any()) } just Runs
        val model = create()
        model.skip(com.kidfocus.timer.domain.activity.Activity.Task(task)); model.busy.first { !it }
        verify(exactly = 1) { alarms.cancelNotification(task) }
        model.undo(skip); model.busy.first { !it }
        coVerify(exactly = 1) { logs.delete(skip.id, "default"); logs.delete(duplicate.id, "default") }
        coVerify(exactly = 0) { logs.delete(otherDay.id, any()); logs.delete(otherKind.id, any()) }
        verify(exactly = 1) { alarms.scheduleTask(task) }
    }
}
