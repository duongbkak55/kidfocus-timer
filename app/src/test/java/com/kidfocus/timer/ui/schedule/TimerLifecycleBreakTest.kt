package com.kidfocus.timer.ui.viewmodel

import android.app.Application
import android.content.*
import androidx.lifecycle.viewModelScope
import com.kidfocus.timer.domain.model.*
import com.kidfocus.timer.service.TimerService
import io.mockk.*
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.test.*
import org.junit.*
import org.junit.Assert.*
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@OptIn(kotlinx.coroutines.ExperimentalCoroutinesApi::class)
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [28], application = Application::class)
class TimerLifecycleBreakTest {
    private val dispatcher = StandardTestDispatcher()
    private val context = mockk<Context>(relaxed = true)
    private val binder = mockk<TimerService.TimerBinder>(relaxed = true)
    private val states = MutableStateFlow(TimerState.IDLE)
    private val connection = slot<ServiceConnection>()
    private lateinit var vm: TimerViewModel
    private val routines = mockk<com.kidfocus.timer.data.repository.RoutineRepository>(relaxed = true)
    private val focus = TimerState(TimerPhase.Focus, 1500, 1200, true, activityName = "Reading", activityKey = "tasks:7", breakSeconds = 900, occurrenceDate = "2026-10-23")
    @Before fun setup() {
        kotlinx.coroutines.Dispatchers.setMain(dispatcher)
        every { context.bindService(any(), capture(connection), any<Int>()) } returns true
        every { binder.timerState } returns states
        vm = TimerViewModel(context, routines, mockk(relaxed = true), mockk(relaxed = true))
    }
    @After fun cleanup() { vm.viewModelScope.cancel(); kotlinx.coroutines.Dispatchers.resetMain() }
    private fun connect(state: TimerState) { states.value = state; connection.captured.onServiceConnected(null, binder) }
    @Test fun reopeningBindsToExistingTaskOrFreeTimerWithoutResetAndKeepsPausedState() = runTest(dispatcher) {
        connect(focus)
        vm.bindService(); runCurrent()
        assertEquals("tasks:7", vm.activeActivityKey.value)
        assertEquals(1200, vm.timerState.value.remainingSeconds)
        states.value = focus.copy(remainingSeconds = 1100, isRunning = false, isPaused = true, activityKey = null, activityName = "Draw today")
        runCurrent()
        assertTrue(vm.timerState.value.isPaused)
        assertEquals("Draw today", vm.timerState.value.activityName)
        assertNull(vm.activeActivityKey.value)
        verify(exactly = 1) { context.bindService(any(), any(), any<Int>()) }
        verify(exactly = 0) { binder.startFocus(any(), any(), any(), any(), any(), any()); binder.startBreak(any()); context.unbindService(any()) }
    }
    @Test fun taskBreakUsesFifteenMinutesAfterNaturalOrEarlyCompletion() = runTest(dispatcher) {
        connect(focus.copy(isRunning = false, remainingSeconds = 0)); runCurrent()
        vm.enterBreak(300)
        verify { binder.startBreak(900) }
    }
    @Test fun manualTakeBreakUsesSameTaskPolicyEvenAfterStopClearsSnapshot() = runTest(dispatcher) {
        connect(focus); runCurrent()
        vm.stopForBreak()
        states.value = TimerState.IDLE
        vm.enterBreak(300)
        verifyOrder { binder.stop(); binder.startBreak(900) }
    }
    @Test fun freeFocusUsesCapturedDefaultAndExistingBreakNeverRestartsOnReentry() = runTest(dispatcher) {
        connect(focus.copy(activityKey = null, breakSeconds = 420)); runCurrent()
        vm.enterBreak(300); vm.enterBreak(300)
        verify(exactly = 1) { binder.startBreak(420) }
        states.value = TimerState(TimerPhase.Break, 420, 389, true)
        runCurrent(); vm.enterBreak(300); vm.enterBreak(300)
        verify(exactly = 1) { binder.startBreak(any()) }
        assertEquals(389, vm.timerState.value.remainingSeconds)
    }
    @Test fun zeroBreakSkipsBreakAndTaskStartCarriesOwnDurationToService() = runTest(dispatcher) {
        connect(focus.copy(isRunning = false, remainingSeconds = 0, breakSeconds = 0)); runCurrent()
        vm.enterBreak(300)
        assertTrue(vm.breakNotNeeded.value)
        verify(exactly = 0) { binder.startBreak(any()) }
        val task = ScheduledTask(7, TaskType.READING, "Reading", "x", 16, 0, (1..7).toSet(), 25, 15)
        vm.startFocusForTask(task)
        verify { binder.startFocus(1500, 7L, "Reading", any(), "tasks:7", 900) }
    }

    @Test fun recreatedViewModelRestoresRoutineLinkFromServiceAndCompletesItOnce() = runTest(dispatcher) {
        val routine = com.kidfocus.timer.data.database.RoutineEntity(id = 9, title = "Read", deadlineMinutes = 960, repeatDaysMask = 127)
        coEvery { routines.getById(9) } returns routine
        connect(focus.copy(activityKey = "routines:9")); runCurrent()
        states.value = states.value.copy(isRunning = false, remainingSeconds = 0)
        runCurrent()
        coVerify(exactly = 1) { routines.complete(routine, java.time.LocalDate.parse("2026-10-23"), any(), any()) }
    }
}
