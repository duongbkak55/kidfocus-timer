package com.kidfocus.timer.ui.viewmodel

import com.kidfocus.timer.data.cloud.SyncV2Model
import com.kidfocus.timer.data.database.SessionEntity
import com.kidfocus.timer.data.repository.ChildProfileRepository
import com.kidfocus.timer.data.repository.SessionRepository
import com.kidfocus.timer.data.repository.SettingsRepository
import com.kidfocus.timer.domain.model.TimerSettings
import com.kidfocus.timer.domain.usecase.GetTimerSettingsUseCase
import com.kidfocus.timer.domain.usecase.GetTodaySessionsUseCase
import androidx.lifecycle.viewModelScope
import io.mockk.every
import io.mockk.mockk
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.collect
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Test

/**
 * Regression tests for R1/N3: the daily goal has a single source of truth (Settings)
 * and one shared default across Android, web and cloud (60 minutes, clamp 30-240).
 */
@OptIn(ExperimentalCoroutinesApi::class)
class HomeDailyGoalTest {
    private val dispatcher = StandardTestDispatcher()

    @Before fun setup() { Dispatchers.setMain(dispatcher) }
    @After fun teardown() { Dispatchers.resetMain() }

    @Test fun `default daily goal is 60 minutes on every platform`() {
        assertEquals(60, TimerSettings.DEFAULT_DAILY_GOAL_MINUTES)
        assertEquals(60, TimerSettings().dailyGoalMinutes)
        // The cloud-side parser (shared with web via shared/sync/sync-v2.js) must agree.
        assertEquals(60, (SyncV2Model.parseSettings(emptyMap())["dailyGoalMinutes"] as Number).toInt())
    }

    @Test fun `home daily goal progress reads the goal from settings, not a constant`() = runTest(dispatcher) {
        val settings = MutableStateFlow(TimerSettings(dailyGoalMinutes = 90))
        val sessions = MutableStateFlow(
            listOf(SessionEntity(durationSeconds = 45 * 60, isFocus = true, timestampMillis = 1L, childProfileId = "default")),
        )
        val sessionRepository = mockk<SessionRepository>()
        every { sessionRepository.getSessionsSince(any()) } returns sessions
        val settingsRepository = mockk<SettingsRepository>()
        every { settingsRepository.settingsFlow } returns settings
        val profiles = mockk<ChildProfileRepository>()
        every { profiles.activeProfileId } returns MutableStateFlow("default")

        val vm = HomeViewModel(
            GetTodaySessionsUseCase(sessionRepository),
            GetTimerSettingsUseCase(settingsRepository),
            profiles,
        )
        backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) { vm.dailyGoalProgress.collect() }
        runCurrent()
        assertEquals(0.5f, vm.dailyGoalProgress.value, 0.001f)

        settings.value = TimerSettings(dailyGoalMinutes = 45)
        runCurrent()
        assertEquals(1f, vm.dailyGoalProgress.value, 0.001f)
        vm.viewModelScope.cancel()
    }
}
