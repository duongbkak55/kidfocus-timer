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
}
