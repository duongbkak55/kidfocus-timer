package com.kidfocus.timer.domain.contract

import com.kidfocus.timer.data.cloud.SyncV2Model
import com.kidfocus.timer.data.database.RoutineCompletionEntity
import com.kidfocus.timer.data.database.SessionEntity
import com.kidfocus.timer.data.repository.ChildProfileRepository
import com.kidfocus.timer.data.repository.SessionRepository
import com.kidfocus.timer.data.repository.SettingsRepository
import com.kidfocus.timer.domain.model.RoutineInsights
import com.kidfocus.timer.domain.model.RoutineTime
import com.kidfocus.timer.domain.model.TimerSettings
import com.kidfocus.timer.domain.usecase.GetTimerSettingsUseCase
import com.kidfocus.timer.domain.usecase.GetTodaySessionsUseCase
import com.kidfocus.timer.ui.viewmodel.HomeViewModel
import androidx.lifecycle.viewModelScope
import io.mockk.every
import io.mockk.mockk
import java.io.File
import java.time.DayOfWeek
import java.time.LocalDate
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
import android.app.Application
import org.json.JSONObject
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/**
 * R2 golden tests (Android side): run shared/contract/fixtures against the real Kotlin
 * rule engine. The web side runs the same fixtures in shared/contract/test.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [28], application = Application::class)
@OptIn(ExperimentalCoroutinesApi::class)
class ContractGoldenTest {
    private val dispatcher = StandardTestDispatcher()
    private val fixture: JSONObject by lazy {
        listOf(
            File("../shared/contract/fixtures/core-rules.json"),
            File("shared/contract/fixtures/core-rules.json"),
        ).first { it.exists() }.let { JSONObject(it.readText()) }
    }
    private val sample: JSONObject by lazy {
        listOf(
            File("../shared/contract/fixtures/sample-data.json"),
            File("shared/contract/fixtures/sample-data.json"),
        ).first { it.exists() }.let { JSONObject(it.readText()) }
    }

    private fun cases(rule: String) = sequence {
        val all = fixture.getJSONArray("cases")
        for (i in 0 until all.length()) {
            val c = all.getJSONObject(i)
            if (c.getString("rule") == rule) yield(c)
        }
    }.toList()

    private fun jsonMap(obj: JSONObject): Map<String, Any?> =
        obj.keys().asSequence().associateWith { obj.get(it) }

    @Before fun setup() { Dispatchers.setMain(dispatcher) }
    @After fun teardown() { Dispatchers.resetMain() }

    @Test fun `dailyGoal contract - default 60 clamp 30-240 matches sync parser`() {
        assertEquals(60, TimerSettings.DEFAULT_DAILY_GOAL_MINUTES)
        for (c in cases("dailyGoal")) {
            val input = c.getJSONObject("input")
            val expected = c.getInt("expected")
            assertEquals(c.getString("id"), expected,
                (SyncV2Model.parseSettings(jsonMap(input))["dailyGoalMinutes"] as Number).toInt())
        }
    }

    @Test fun `focusMinutes contract - floor of focus-second sum over 60`() = runTest(dispatcher) {
        for (c in cases("focusMinutes")) {
            val sessions = c.getJSONObject("input").getJSONArray("sessions").let { arr ->
                (0 until arr.length()).map {
                    SessionEntity(
                        durationSeconds = arr.getJSONObject(it).getInt("durationSeconds"),
                        isFocus = arr.getJSONObject(it).getBoolean("isFocus"),
                        timestampMillis = 1L,
                        childProfileId = "default",
                    )
                }
            }
            val expected = c.getInt("expected")
            val sessionRepository = mockk<SessionRepository>()
            every { sessionRepository.getSessionsSince(any()) } returns MutableStateFlow(sessions)
            val settingsRepository = mockk<SettingsRepository>()
            every { settingsRepository.settingsFlow } returns MutableStateFlow(TimerSettings())
            val profiles = mockk<ChildProfileRepository>()
            every { profiles.activeProfileId } returns MutableStateFlow("default")
            val vm = HomeViewModel(
                GetTodaySessionsUseCase(sessionRepository),
                GetTimerSettingsUseCase(settingsRepository),
                profiles,
            )
            backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) { vm.todayFocusMinutes.collect() }
            runCurrent()
            assertEquals(c.getString("id"), expected, vm.todayFocusMinutes.value)
            vm.viewModelScope.cancel()
        }
    }

    @Test fun `goalProgress contract - fraction clamped 0-1`() = runTest(dispatcher) {
        for (c in cases("goalProgress")) {
            val input = c.getJSONObject("input")
            val minutes = input.getInt("minutes")
            val goal = input.getInt("goal")
            val expected = c.getDouble("expected").toFloat()
            val sessionRepository = mockk<SessionRepository>()
            every { sessionRepository.getSessionsSince(any()) } returns MutableStateFlow(
                listOf(SessionEntity(durationSeconds = minutes * 60, isFocus = true, timestampMillis = 1L, childProfileId = "default")),
            )
            val settingsRepository = mockk<SettingsRepository>()
            every { settingsRepository.settingsFlow } returns MutableStateFlow(TimerSettings(dailyGoalMinutes = goal))
            val profiles = mockk<ChildProfileRepository>()
            every { profiles.activeProfileId } returns MutableStateFlow("default")
            val vm = HomeViewModel(
                GetTodaySessionsUseCase(sessionRepository),
                GetTimerSettingsUseCase(settingsRepository),
                profiles,
            )
            backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) { vm.dailyGoalProgress.collect() }
            runCurrent()
            assertEquals(c.getString("id"), expected, vm.dailyGoalProgress.value, 0.001f)
            vm.viewModelScope.cancel()
        }
    }

    @Test fun `streak contract - consecutive completed days ending today or yesterday`() {
        for (c in cases("streak")) {
            val input = c.getJSONObject("input")
            val today = LocalDate.parse(input.getString("today"))
            val completions = input.getJSONArray("completed").let { arr ->
                (0 until arr.length()).map {
                    RoutineCompletionEntity(
                        routineId = 1L,
                        occurrenceDate = arr.getString(it),
                        scheduledDeadlineMillis = 0L,
                        completedAtMillis = 0L,
                        status = "ON_TIME",
                    )
                }
            }
            assertEquals(c.getString("id"), c.getInt("expected"),
                RoutineInsights.weeklySummary(completions, today).currentStreakDays)
        }
    }

    @Test fun `taskOnDate contract - Calendar encoding 1=Sunday to 7=Saturday`() {
        for (c in cases("taskOnDate")) {
            val input = c.getJSONObject("input")
            val date = LocalDate.parse(input.getString("date"))
            val calDay = if (date.dayOfWeek == DayOfWeek.SUNDAY) 1 else date.dayOfWeek.value + 1
            val days = input.getString("daysOfWeek").split(",").map { it.trim().toInt() }.toSet()
            assertEquals(c.getString("id"), c.getBoolean("expected"), calDay in days)
        }
    }

    @Test fun `routineOnDate contract - ISO mask, Monday = bit 0`() {
        for (c in cases("routineOnDate")) {
            val input = c.getJSONObject("input")
            val date = LocalDate.parse(input.getString("date"))
            val mask = input.getInt("repeatDaysMask")
            assertEquals(c.getString("id"), c.getBoolean("expected"),
                (mask and RoutineTime.dayBit(date.dayOfWeek)) != 0)
        }
    }

    @Test fun `guestMerge contract - LWW winner per doc`() {
        for (c in cases("guestMerge")) {
            val input = c.getJSONObject("input")
            val guest = input.getJSONObject("guest")
            val local = SyncV2Model.Parsed("42", mapOf("id" to 42L), guest.getLong("updatedAtMillis"), guest.getString("deviceId"), false)
            val remoteJson = input.optJSONObject("remote")
            val remote = remoteJson?.let {
                SyncV2Model.Parsed("42", mapOf("id" to 42L), it.getLong("updatedAtMillis"), it.getString("deviceId"), false)
            }
            assertEquals(c.getString("id"), c.getString("expected"), SyncV2Model.pickWinner("tasks", local, remote))
        }
    }

    @Test fun `sample docs carry schemaVersion 2 and round-trip through SyncV2Model`() {
        assertEquals(2, sample.getInt("schemaVersion"))
        val docs = sample.getJSONObject("docs")
        for (collection in listOf("tasks", "routines", "completions", "sessions", "profiles")) {
            val arr = docs.getJSONArray(collection)
            for (i in 0 until arr.length()) {
                val doc = arr.getJSONObject(i)
                val entity = jsonMap(doc)
                val id = when (collection) {
                    "completions" -> "${doc.getLong("routineId")}_${doc.getString("occurrenceDate")}"
                    else -> doc.get("id").toString()
                }
                val written = SyncV2Model.toDoc(collection, entity, 2000L, "golden")!!
                assertEquals(2, (written.data["schemaVersion"] as Number).toInt())
                val parsed = SyncV2Model.fromDoc(collection, id, written.data)
                assertEquals("sample $collection/$id", entity["name"] ?: entity["title"], parsed?.entity?.get("name") ?: parsed?.entity?.get("title"))
            }
        }
    }
}
