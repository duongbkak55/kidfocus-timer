package com.kidfocus.timer.ui.navigation

import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.navigation.NavGraphBuilder
import androidx.navigation.NavHostController
import androidx.navigation.compose.composable
import com.kidfocus.timer.domain.model.TaskType
import com.kidfocus.timer.domain.activity.*
import com.kidfocus.timer.ui.screens.DailyScheduleScreen
import com.kidfocus.timer.ui.viewmodel.*

/** Real child entry routes: adding a session never opens a weekly editor directly. */
internal fun NavGraphBuilder.childDailyScheduleDestinations(
    navController: NavHostController,
    scheduleViewModel: ScheduleViewModel,
    dayLogs: DayLogViewModel,
    timerViewModel: TimerViewModel,
    settingsViewModel: SettingsViewModel,
    alarmPermission: ScheduleAlarmPermissionViewModel,
    quickEntryEnabled: Boolean,
    activityViewModel: ActivityViewModel? = null,
) {
    composable(NavRoutes.DailySchedule.route) {
        val dayLogData by dayLogs.data.collectAsState()
        val settings by settingsViewModel.settings.collectAsState()
        val items = activityViewModel?.items?.collectAsState()?.value
        val completions = activityViewModel?.completions?.collectAsState()?.value ?: emptyList()
        fun resolve(task: com.kidfocus.timer.domain.model.ScheduledTask) = items?.firstOrNull { it.asTimelineTask().id == task.id }
        DailyScheduleScreen(
            unifiedActivities = items, routineCompletions = completions,
            timerState = if (activityViewModel != null) timerViewModel.timerState.collectAsState().value else com.kidfocus.timer.domain.model.TimerState.IDLE,
            onReturnTimer = { navController.navigate(if (timerViewModel.timerState.value.phase.isBreak) NavRoutes.BreakTimer.route else NavRoutes.Focus.route) },
            activityBusy = activityViewModel?.busy?.collectAsState()?.value ?: false,
            activityError = activityViewModel?.error?.collectAsState()?.value ?: false,
            onAdjustSchedule = { navController.navigate(NavRoutes.Schedule.route) },
            onCompleteActivity = { task -> resolve(task)?.let { activityViewModel?.complete(it) } },
            viewModel = scheduleViewModel,
            actualEntries = dayLogData.entries,
            onChildQuickLog = { navController.navigate(NavRoutes.ChildQuickLog.route) },
            onActualAndComparison = { date ->
                dayLogs.selectDate(date)
                navController.navigate(parentGateRoute(settings?.hasPinSet == true, NavRoutes.DayLogs.route))
            },
            alarmPermission = alarmPermission,
            quickEntryEnabled = quickEntryEnabled,
            onQuickEntry = { navController.navigate(parentGateRoute(settings?.hasPinSet == true, NavRoutes.QuickSchedule.route)) },
            onBack = { navController.popBackStack() },
            onStartTask = { task ->
                val routine = resolve(task) as? Activity.Routine
                if (resolve(task)?.key != null && resolve(task)?.key == timerViewModel.activeActivityKey.value) {
                    navController.navigate(NavRoutes.Focus.route)
                } else if (routine != null) {
                    routine.timer?.let { timerViewModel.startFocusForRoutine(routine.id, java.time.LocalDate.now(), it * 60, routine.name)
                        navController.navigate(NavRoutes.Focus.route) }
                } else if (task.taskType == TaskType.LEARNING_GAMES) {
                    navController.navigate(NavRoutes.LearningHub.route)
                } else {
                    timerViewModel.startFocusForTask(task)
                    navController.navigate(NavRoutes.Focus.route)
                }
            },
            onSkipTask = { task ->
                val item = resolve(task)
                if (item != null) activityViewModel?.skip(item) else dayLogs.skipTaskToday(task)
            },
            onUndoSkip = { entry -> if (activityViewModel != null) activityViewModel.undo(entry) else dayLogs.undoSkip(entry) },
            onAddTaskAtTime = { _, _ ->
                navController.navigate(NavRoutes.TodayActivity.route)
            },
        )
    }

    composable(NavRoutes.TodayActivity.route) {
        val busy = activityViewModel?.busy?.collectAsState()?.value ?: false
        val error = activityViewModel?.error?.collectAsState()?.value ?: false
        com.kidfocus.timer.ui.screens.TodayActivityScreen(
            busy = busy, error = error,
            onComplete = activityViewModel?.let { vm -> { name -> vm.completeFree(name) { navController.popBackStack() } } },
            onBack = { navController.popBackStack() },
            onStart = { name, minutes ->
                timerViewModel.startFocusForActivity(name, minutes * 60)
                navController.navigate(NavRoutes.Focus.route) {
                    popUpTo(NavRoutes.TodayActivity.route) { inclusive = true }
                }
            },
            onWeekly = {
                navController.navigate(NavRoutes.TaskEdit.buildRoute(0L, TaskType.CUSTOM.name))
            },
        )
    }


}
