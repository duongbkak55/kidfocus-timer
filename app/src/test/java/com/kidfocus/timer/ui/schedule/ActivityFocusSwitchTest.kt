package com.kidfocus.timer.ui.viewmodel

import android.app.Application
import android.content.Context
import android.content.Intent
import androidx.lifecycle.viewModelScope
import com.kidfocus.timer.domain.model.*
import com.kidfocus.timer.service.TimerService
import io.mockk.*
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.MutableStateFlow
import org.junit.*
import org.junit.Assert.*
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.util.ReflectionHelpers

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [28], application = Application::class)
class ActivityFocusSwitchTest {
    private val context = mockk<Context>(relaxed = true)
    private lateinit var vm: TimerViewModel
    private val a = ScheduledTask(7, TaskType.READING, "Reading", "📚", 16, 0, (1..7).toSet(), 25, 5)
    @Before fun setup() {
        vm = TimerViewModel(context, mockk(relaxed = true), mockk(relaxed = true), mockk(relaxed = true))
        vm.startFocusForTask(a)
        ReflectionHelpers.getField<MutableStateFlow<TimerState>>(vm, "_timerState").value =
            TimerState(TimerPhase.Focus, 1500, 1400, isRunning = true)
        clearMocks(context, answers = false)
    }
    @After fun cleanup() { vm.viewModelScope.cancel() }
    @Test fun sameActivityReturnsWithoutRestartingOrResettingElapsedTime() {
        vm.startFocusForTask(a)
        assertFalse(vm.focusSwitchRequested.value)
        assertEquals(1400, vm.timerState.value.remainingSeconds)
        verify(exactly = 0) { context.startForegroundService(any()) }
    }
    @Test fun differentActivityCannotReplaceCurrentSessionWithoutConfirmation() {
        vm.startFocusForTask(a.copy(id = 8, name = "Drawing"))
        assertTrue(vm.focusSwitchRequested.value)
        assertEquals("tasks:7", vm.activeActivityKey.value)
        verify(exactly = 0) { context.startForegroundService(any()); context.startService(any()) }
        vm.cancelFocusSwitch()
        assertFalse(vm.focusSwitchRequested.value)
        assertEquals(1400, vm.timerState.value.remainingSeconds)
    }
    @Test fun confirmedSwitchQueuesStopBeforeStartingTheNewActivity() {
        vm.startFocusForTask(a.copy(id = 8, name = "Drawing"))
        vm.confirmFocusSwitch()
        assertFalse(vm.focusSwitchRequested.value)
        assertEquals("tasks:8", vm.activeActivityKey.value)
        verifyOrder {
            context.startService(match { it.action == TimerService.ACTION_STOP })
            context.startForegroundService(any())
            context.startForegroundService(match { it.action == TimerService.ACTION_START_FOCUS })
        }
    }
}
