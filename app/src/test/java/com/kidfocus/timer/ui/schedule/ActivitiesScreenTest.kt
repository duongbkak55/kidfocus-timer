package com.kidfocus.timer.ui.navigation

import androidx.activity.ComponentActivity
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import com.kidfocus.timer.R
import com.kidfocus.timer.domain.activity.*
import com.kidfocus.timer.domain.model.*
import com.kidfocus.timer.ui.screens.ActivitiesScreen
import com.kidfocus.timer.ui.screens.ActivityTodayCards
import com.kidfocus.timer.ui.theme.KidFocusTheme
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [28], application = ParentNavigationTestApplication::class, qualifiers = "en-w411dp-h891dp")
class ActivitiesScreenTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    private val task = ScheduledTask(7, TaskType.MUSIC_PRACTICE, "Music practice", "🎵", 21, 20, (1..7).toSet(), 25, 5)
    @Test fun parentSeesOneAddActionAndMergeRequiresConfirmation() {
        val items = listOf(Activity.Task(task), Activity.Routine(task.withoutTimerRoutine().copy(id = 7)))
        var merged = false; var ai = false
        compose.setContent { KidFocusTheme { ActivitiesScreen(items, false, false, {}, {}, {}, { merged = true }, { ai = true }, {}) } }
        compose.onAllNodesWithText(compose.activity.getString(R.string.activities_add)).assertCountEquals(1)
        compose.onNodeWithTag("activities_ai").performClick()
        compose.runOnIdle { assertTrue(ai); assertFalse(merged) }
        compose.onNodeWithText(compose.activity.getString(R.string.activities_merge)).performClick()
        compose.onNodeWithText(compose.activity.getString(R.string.cancel)).performClick()
        compose.runOnIdle { assertFalse(merged) }
        compose.onNodeWithText(compose.activity.getString(R.string.activities_merge)).performClick()
        compose.onNodeWithTag("activities_confirm_merge").performClick()
        compose.runOnIdle { assertTrue(merged) }
    }
    @Test fun noTimerActivityHasCompleteAndSkipWithoutFocusButton() {
        val routine = Activity.Routine(task.withoutTimerRoutine().copy(id = 7))
        var complete: Activity? = null; var skipped: Activity? = null
        compose.setContent { KidFocusTheme { ActivityTodayCards(listOf(routine), emptyList(), emptyList(), false,
            { fail("No timer must not start focus") }, { complete = it }, { skipped = it }, {}) } }
        compose.onNodeWithText(compose.activity.getString(R.string.daily_start)).assertDoesNotExist()
        compose.onNodeWithText(compose.activity.getString(R.string.activities_done)).performClick()
        compose.onNodeWithText(compose.activity.getString(R.string.daily_skip_today)).performClick()
        compose.runOnIdle { assertEquals(routine, complete); assertEquals(routine, skipped) }
    }
    @Test fun routineFocusOffersReturnAndCannotBeMarkedDoneOrSkippedWhileRunning() {
        val routine = Activity.Routine(task.withoutTimerRoutine().copy(id = 7))
        compose.setContent { KidFocusTheme { ActivityTodayCards(listOf(routine), emptyList(), emptyList(), false,
            {}, { fail("Cannot mark a running activity done outside the timer") }, { fail("Cannot skip a running activity") }, {}, runningKey = routine.key) } }
        compose.onNodeWithText(compose.activity.getString(R.string.activities_return)).assertExists()
        compose.onNodeWithText(compose.activity.getString(R.string.activities_done)).assertDoesNotExist()
        compose.onNodeWithText(compose.activity.getString(R.string.daily_skip_today)).assertDoesNotExist()
    }

}
