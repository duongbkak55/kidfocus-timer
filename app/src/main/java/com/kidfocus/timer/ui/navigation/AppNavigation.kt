package com.kidfocus.timer.ui.navigation

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.navigation.NavType
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.rememberNavController
import androidx.navigation.navArgument
import com.kidfocus.timer.domain.model.TaskType
import com.kidfocus.timer.BuildConfig
import com.kidfocus.timer.ui.screens.AiChatScreen
import com.kidfocus.timer.ui.screens.BreakScreen
import com.kidfocus.timer.ui.screens.CelebrationScreen
import com.kidfocus.timer.ui.screens.FocusScreen
import com.kidfocus.timer.ui.screens.FocusHistoryScreen
import com.kidfocus.timer.ui.screens.HomeScreen
import com.kidfocus.timer.ui.screens.LearningHubScreen
import com.kidfocus.timer.ui.screens.LearningProgressScreen
import com.kidfocus.timer.ui.screens.OnboardingScreen
import com.kidfocus.timer.ui.screens.ParentSettingsScreen
import com.kidfocus.timer.ui.screens.PinEntryScreen
import com.kidfocus.timer.ui.screens.DayLogsScreen
import com.kidfocus.timer.ui.screens.ChildQuickLogScreen
import com.kidfocus.timer.ui.viewmodel.ChildQuickLogViewModel
import com.kidfocus.timer.ui.screens.SmartScheduleScreen
import com.kidfocus.timer.ui.screens.ScheduleScreen
import com.kidfocus.timer.ui.screens.SubscriptionScreen
import com.kidfocus.timer.ui.screens.ThemeScreen
import com.kidfocus.timer.ui.screens.RoutineEditorScreen
import com.kidfocus.timer.ui.screens.RoutineSettingsScreen
import com.kidfocus.timer.ui.screens.RoutineProgressScreen
import com.kidfocus.timer.ui.screens.RoutineRunnerScreen
import com.kidfocus.timer.ui.viewmodel.RoutineViewModel
import com.kidfocus.timer.ui.viewmodel.CloudSyncViewModel
import com.kidfocus.timer.ui.viewmodel.ScheduleViewModel
import com.kidfocus.timer.ui.viewmodel.SettingsViewModel
import com.kidfocus.timer.ui.viewmodel.TimerViewModel
import com.kidfocus.timer.ui.viewmodel.ChildProfileViewModel
import com.kidfocus.timer.ui.viewmodel.FocusHistoryViewModel
import com.kidfocus.timer.ui.screens.ChildProfilePickerScreen
import com.kidfocus.timer.ui.screens.ChildProfileSettingsScreen

/**
 * Returns the route that must be opened before entering a parent-only destination.
 * A configured PIN is always verified; a device without a PIN must create one first.
 */
internal fun parentGateRoute(hasPinSet: Boolean, destination: String): String =
    if (hasPinSet) NavRoutes.PinEntry.buildRoute(destination) else NavRoutes.PinSetup.route

/**
 * Root navigation graph for KidFocus Timer.
 *
 * [settingsViewModel] is hoisted from [MainActivity] so the app theme is already applied
 * before any screen is rendered. All other ViewModels are created per-destination.
 *
 * Start destination is determined by whether onboarding has been completed.
 */
@Composable
fun AppNavigation(
    settingsViewModel: SettingsViewModel,
    modifier: Modifier = Modifier,
    openTimerRequest: Long = 0L,
) {
    ParentSessionLifecycle(settingsViewModel)
    val navController = rememberNavController()
    ParentSessionNavigation(navController, settingsViewModel)
    val settings by settingsViewModel.settings.collectAsState()
    val parentUnlocked by settingsViewModel.parentUnlocked.collectAsState()

    val startDestination = if (settings?.onboardingCompleted == true) {
        NavRoutes.Home.route
    } else {
        NavRoutes.Onboarding.route
    }

    // Shared TimerViewModel scoped to the nav graph so Focus and Break screens share state
    val timerViewModel: TimerViewModel = hiltViewModel()
    val activeTimer by timerViewModel.timerState.collectAsState()
    var handledTimerRequest by androidx.compose.runtime.saveable.rememberSaveable { androidx.compose.runtime.mutableStateOf(0L) }
    androidx.compose.runtime.LaunchedEffect(openTimerRequest, activeTimer.phase, activeTimer.totalSeconds) {
        if (openTimerRequest > handledTimerRequest && activeTimer.totalSeconds > 0) {
            handledTimerRequest = openTimerRequest
            val route = if (activeTimer.phase.isBreak) NavRoutes.BreakTimer.route else NavRoutes.Focus.route
            if (navController.currentDestination?.route != route) navController.navigate(route) { launchSingleTop = true }
        }
    }
    val scheduleViewModel: ScheduleViewModel = hiltViewModel()
    val alarmPermission: com.kidfocus.timer.ui.viewmodel.ScheduleAlarmPermissionViewModel = hiltViewModel()
    com.kidfocus.timer.ui.components.ScheduleAlarmPermissionLifecycle(alarmPermission)
    val dayLogs: com.kidfocus.timer.ui.viewmodel.DayLogViewModel = hiltViewModel()
    val routineViewModel: RoutineViewModel = hiltViewModel()
    val activities: com.kidfocus.timer.ui.viewmodel.ActivityViewModel = hiltViewModel()
    val cloudSyncViewModel: CloudSyncViewModel = hiltViewModel()
    val scheduleAccess: com.kidfocus.timer.ui.viewmodel.ScheduleAccessViewModel = hiltViewModel()
    val scheduleConfig by scheduleAccess.config.collectAsState()
    val cloudAccount by cloudSyncViewModel.account.collectAsState()
    val cloudSyncStatus by cloudSyncViewModel.syncStatus.collectAsState()
    val guestChoicePending by cloudSyncViewModel.guestChoicePending.collectAsState()
    val childProfileViewModel: ChildProfileViewModel = hiltViewModel()
    val activeChildProfile by childProfileViewModel.activeProfile.collectAsState()

    Box(modifier = modifier.fillMaxSize()) {
    NavHost(
        navController = navController,
        startDestination = startDestination,
    ) {

        // ---- Onboarding -----------------------------------------------------------------------
        composable(NavRoutes.Onboarding.route) {
            OnboardingScreen(
                onFinished = {
                    settingsViewModel.completeOnboarding()
                    navController.navigate(NavRoutes.Home.route) {
                        popUpTo(NavRoutes.Onboarding.route) { inclusive = true }
                    }
                },
            )
        }

        // ---- PIN Setup ------------------------------------------------------------------------
        composable(NavRoutes.PinSetup.route) {
            PinEntryScreen(
                isSetupMode = true,
                settingsViewModel = settingsViewModel,
                onSuccess = { navController.popBackStack() },
                onCancel = { navController.popBackStack() },
            )
        }

        // ---- Home -----------------------------------------------------------------------------
        composable(NavRoutes.Home.route) {
            HomeScreen(
                activityViewModel = activities,
                onReturnTimer = { navController.navigate(if (timerViewModel.timerState.value.phase.isBreak) NavRoutes.BreakTimer.route else NavRoutes.Focus.route) },
                timerViewModel = timerViewModel,
                settingsViewModel = settingsViewModel,
                scheduleViewModel = scheduleViewModel,
                routineViewModel = routineViewModel,
                onStartFocus = { navController.navigate(NavRoutes.Focus.route) },
                onOpenTheme = { navController.navigate(NavRoutes.Theme.route) },
                onOpenDailySchedule = { navController.navigate(NavRoutes.DailySchedule.route) },
                onOpenParentSettings = {
                    val current = settingsViewModel.settings.value
                    if (current?.hasPinSet == true) {
                        navController.navigate(
                            NavRoutes.PinEntry.buildRoute(NavRoutes.ParentSettings.route)
                        )
                    } else {
                        navController.navigate(NavRoutes.ParentSettings.route)
                    }
                },
                onOpenAiChat = {
                    val current = settingsViewModel.settings.value
                    if (current?.hasPinSet == true) {
                        navController.navigate(NavRoutes.PinEntry.buildRoute(NavRoutes.AiChat.route))
                    } else {
                        navController.navigate(NavRoutes.PinSetup.route)
                    }
                },
                onOpenLearning = { navController.navigate(NavRoutes.LearningHub.route) },
                onOpenCloudSync = { navController.navigate(NavRoutes.CloudSync.route) },
                onStartRoutine = { navController.navigate(NavRoutes.RoutineRunner.route) },
                onOpenRoutineProgress = { navController.navigate(NavRoutes.RoutineProgress.route) },
                cloudAccount = cloudAccount,
                cloudSyncStatus = cloudSyncStatus,
                childProfile = activeChildProfile,
                onOpenProfilePicker = { navController.navigate(NavRoutes.ChildProfilePicker.route) },
                onOpenFocusHistory = { navController.navigate(NavRoutes.FocusHistory.route) },
            )
        }

        composable(NavRoutes.FocusHistory.route) {
            val historyViewModel: FocusHistoryViewModel = hiltViewModel()
            val history by historyViewModel.history.collectAsState()
            FocusHistoryScreen(history = history, onBack = { navController.popBackStack() })
        }

        // ---- Focus ----------------------------------------------------------------------------
        composable(NavRoutes.Focus.route) {
            FocusScreen(
                timerViewModel = timerViewModel,
                settingsViewModel = settingsViewModel,
                onSessionComplete = { seconds ->
                    navController.navigate(NavRoutes.Celebration.buildRoute(seconds)) {
                        popUpTo(NavRoutes.Focus.route) { inclusive = true }
                    }
                },
                onStop = {
                    timerViewModel.stop()
                    navController.popBackStack()
                },
                onTakeBreak = {
                    timerViewModel.stopForBreak()
                    navController.navigate(NavRoutes.BreakTimer.route) {
                        popUpTo(NavRoutes.Focus.route) { inclusive = true }
                    }
                },
            )
        }

        // ---- Break ----------------------------------------------------------------------------
        composable(NavRoutes.BreakTimer.route) {
            BreakScreen(
                timerViewModel = timerViewModel,
                settingsViewModel = settingsViewModel,
                onBreakComplete = {
                    navController.navigate(NavRoutes.Home.route) {
                        popUpTo(NavRoutes.BreakTimer.route) { inclusive = true }
                    }
                },
                onSkip = {
                    timerViewModel.stop()
                    navController.navigate(NavRoutes.Home.route) {
                        popUpTo(NavRoutes.BreakTimer.route) { inclusive = true }
                    }
                },
            )
        }

        // ---- Celebration ----------------------------------------------------------------------
        composable(
            route = NavRoutes.Celebration.route,
            arguments = listOf(
                navArgument(NavRoutes.ARG_SECONDS) { type = NavType.IntType }
            ),
        ) { backStack ->
            val seconds = backStack.arguments?.getInt(NavRoutes.ARG_SECONDS) ?: 0
            CelebrationScreen(
                focusSeconds = seconds,
                settingsViewModel = settingsViewModel,
                onStartBreak = {
                    navController.navigate(NavRoutes.BreakTimer.route) {
                        popUpTo(NavRoutes.Celebration.route) { inclusive = true }
                    }
                },
                onGoHome = {
                    navController.navigate(NavRoutes.Home.route) {
                        popUpTo(NavRoutes.Celebration.route) { inclusive = true }
                    }
                },
                onOpenFocusHistory = { navController.navigate(NavRoutes.FocusHistory.route) },
            )
        }

        // ---- Theme ----------------------------------------------------------------------------
        composable(NavRoutes.Theme.route) {
            ThemeScreen(
                settingsViewModel = settingsViewModel,
                onBack = { navController.popBackStack() },
            )
        }

        // ---- PIN Entry (gate) ----------------------------------------------------------------
        parentPinEntry(navController, settingsViewModel)

        // ---- Parent Settings -----------------------------------------------------------------
        composable(NavRoutes.ParentSettings.route) {
            BackHandler {
                settingsViewModel.lockParentSession()
                navController.popBackStack()
            }
            ParentSettingsScreen(
                settingsViewModel = settingsViewModel,
                onBack = {
                    settingsViewModel.lockParentSession()
                    navController.popBackStack()
                },
                onSetPin = { navController.navigate(NavRoutes.PinSetup.route) },
                onOpenCloudSync = { navController.navigate(NavRoutes.CloudSync.route) },
                onOpenSubscription = { navController.navigate(NavRoutes.Subscription.route) },
                onOpenChildProfiles = { navController.navigate(NavRoutes.ChildProfileSettings.route) },
                onOpenInterviewScenarios = { navController.navigate(NavRoutes.InterviewScenarios.route) },
                onOpenFocusHistory = { navController.navigate(NavRoutes.ParentFocusHistory.route) },
                cloudAccount = cloudAccount,
                cloudSyncStatus = cloudSyncStatus,
            )
        }

        parentScheduleDestination(NavRoutes.ParentFocusHistory.route, navController, settingsViewModel) {
            val historyViewModel: FocusHistoryViewModel = hiltViewModel()
            val history by historyViewModel.history.collectAsState()
            FocusHistoryScreen(history = history, onBack = { navController.popBackStack() },
                onDeleteOne = historyViewModel::deleteOne, onDeleteAll = historyViewModel::deleteAll)
        }

        parentAccountDestination(navController, settingsViewModel, cloudSyncViewModel)

        composable(NavRoutes.Subscription.route) {
            SubscriptionScreen(
                onBack = { navController.popBackStack() },
                onOpenLogin = { navController.navigate(NavRoutes.CloudSync.route) },
            )
        }

        parentScheduleDestinations(
            navController = navController,
            settingsViewModel = settingsViewModel,
            smartScreen = {
                SmartScheduleScreen(onBack = { navController.popBackStack() },
                    onQuickEntry = { navController.navigate(NavRoutes.QuickSchedule.route) }, access = scheduleAccess,
                    alarmPermission = alarmPermission)
            },
            quickScreen = {
                com.kidfocus.timer.ui.screens.QuickScheduleScreen(onBack = { navController.popBackStack() }, access = scheduleAccess)
            },
        )

        // ---- Schedule ------------------------------------------------------------------------
        parentScheduleDestination(NavRoutes.Schedule.route, navController, settingsViewModel) {
            val items by activities.items.collectAsState()
            val busy by activities.busy.collectAsState()
            val error by activities.error.collectAsState()
            val deleted by activities.deleted.collectAsState()
            com.kidfocus.timer.ui.screens.ActivitiesScreen(items, busy, error,
                onBack = { navController.popBackStack() },
                onAdd = { navController.navigate(NavRoutes.TaskEdit.buildRoute(0L, TaskType.CUSTOM.name)) },
                onEdit = { activity -> when (activity) {
                    is com.kidfocus.timer.domain.activity.Activity.Task -> navController.navigate(NavRoutes.TaskEdit.buildRoute(activity.id, activity.value.taskType.name))
                    is com.kidfocus.timer.domain.activity.Activity.Routine -> navController.navigate(NavRoutes.RoutineEditor.buildRoute(activity.id))
                } }, onMerge = activities::merge,
                onAdjust = { navController.navigate(NavRoutes.SmartSchedule.route) },
                onCompare = { navController.navigate(NavRoutes.DayLogs.route) }, deletedName = deleted?.takeIf { it.activity.profileId == activeChildProfile.id }?.activity?.name,
                onUndoDelete = activities::undoDelete)
        }

        // ---- Daily Schedule ------------------------------------------------------------------
        childDailyScheduleDestinations(navController, scheduleViewModel, dayLogs, timerViewModel,
            settingsViewModel, alarmPermission, scheduleConfig.scheduleEnabled, activities)

        // Child-only quick log deliberately bypasses the parent PIN gate.
        composable(NavRoutes.ChildQuickLog.route) {
            val childLog: ChildQuickLogViewModel = hiltViewModel()
            ChildQuickLogScreen(childLog, scheduleAccess, lockScreen = false,
                onBack = { navController.popBackStack() })
        }

        parentScheduleDestination(NavRoutes.DayLogs.route, navController, settingsViewModel) {
            DayLogsScreen(dayLogs = dayLogs,
                alarmPermission = alarmPermission, onBack = { navController.popBackStack() },
                onCompare = { navController.navigate(NavRoutes.WeeklyComparison.route) },
                onTimingReview = { navController.navigate(NavRoutes.SmartSchedule.route) },
                onEditPlan = { navController.navigate(NavRoutes.Schedule.route) },
                onStartTask = { task ->
                    if (task.taskType == TaskType.LEARNING_GAMES) navController.navigate(NavRoutes.LearningHub.route)
                    else { timerViewModel.startFocusForTask(task); navController.navigate(NavRoutes.Focus.route) }
                })
        }
        parentScheduleDestination(NavRoutes.WeeklyComparison.route, navController, settingsViewModel) {
            com.kidfocus.timer.ui.screens.WeeklyComparisonScreen(dayLogs, onBack = { navController.popBackStack() })
        }

        // ---- AI Chat -------------------------------------------------------------------------
        if (BuildConfig.ENABLE_AI_CHAT) {
            composable(NavRoutes.AiChat.route) {
                AiChatScreen(
                    onBack = { navController.popBackStack() },
                    onOpenPremium = { navController.navigate(NavRoutes.Subscription.route) },
                )
            }
        }

        // ---- Learning ------------------------------------------------------------------------
        composable(NavRoutes.LearningHub.route) {
            LearningHubScreen(
                onBack = { navController.popBackStack() },
                onOpenProgress = { navController.navigate(NavRoutes.LearningProgress.route) },
                onOpenInterview = { navController.navigate(NavRoutes.InterviewPractice.route) },
            )
        }

        composable(NavRoutes.LearningProgress.route) {
            LearningProgressScreen(onBack = { navController.popBackStack() })
        }

        // ---- Interview practice (child) -----------------------------------------------------
        composable(NavRoutes.InterviewPractice.route) {
            com.kidfocus.timer.ui.screens.InterviewPracticeScreen(
                onBack = { navController.popBackStack() },
            )
        }

        // ---- Interview scenarios (parent, PIN-protected) ------------------------------------
        parentScheduleDestination(NavRoutes.InterviewScenarios.route, navController, settingsViewModel) {
            com.kidfocus.timer.ui.screens.InterviewScenariosScreen(
                onBack = { navController.popBackStack() },
            )
        }

        // ---- Task Edit -----------------------------------------------------------------------
        parentTaskEditorDestination(navController, settingsViewModel, scheduleViewModel, activities)

        // ---- Routines -------------------------------------------------------------------------
        parentScheduleDestination(NavRoutes.RoutineSettings.route, navController, settingsViewModel) {
            androidx.compose.runtime.LaunchedEffect(Unit) {
                navController.navigate(NavRoutes.Schedule.route) { popUpTo(NavRoutes.RoutineSettings.route) { inclusive = true } }
            }
        }

        composable(
            route = NavRoutes.RoutineEditor.route,
            arguments = listOf(
                navArgument(NavRoutes.ARG_ROUTINE_ID) { type = NavType.LongType }
            ),
        ) { backStack ->
            val id = backStack.arguments?.getLong(NavRoutes.ARG_ROUTINE_ID)?.takeIf { it > 0L }
            ParentProtectedContent(NavRoutes.RoutineEditor.buildRoute(id), navController, settingsViewModel,
                routePattern = NavRoutes.RoutineEditor.route) {
                RoutineEditorScreen(routineId = id, viewModel = routineViewModel, activityViewModel = activities, onBack = { navController.popBackStack() })
            }
        }

        composable(NavRoutes.RoutineRunner.route) {
            RoutineRunnerScreen(
                viewModel = routineViewModel,
                settingsViewModel = settingsViewModel,
                onBack = { navController.popBackStack() },
                onStartTimer = { todayRoutine, minutes ->
                    timerViewModel.startFocusForRoutine(
                        routineId = todayRoutine.routine.id,
                        occurrenceDate = todayRoutine.occurrenceDate,
                        totalSeconds = minutes * 60,
                        activityName = todayRoutine.routine.title,
                    )
                    navController.navigate(NavRoutes.Focus.route)
                },
                onOpenProgress = { navController.navigate(NavRoutes.RoutineProgress.route) },
            )
        }

        composable(NavRoutes.RoutineProgress.route) {
            RoutineProgressScreen(
                viewModel = routineViewModel,
                onBack = { navController.popBackStack() },
            )
        }


        composable(NavRoutes.ChildProfilePicker.route) {
            ChildProfilePickerScreen(
                viewModel = childProfileViewModel,
                onBack = { navController.popBackStack() },
            )
        }

        composable(NavRoutes.ChildProfileSettings.route) {
            ChildProfileSettingsScreen(
                viewModel = childProfileViewModel,
                onBack = { navController.popBackStack() },
            )
        }
    }
    val focusSwitch by timerViewModel.focusSwitchRequested.collectAsState()
    if (focusSwitch) AlertDialog(onDismissRequest = timerViewModel::cancelFocusSwitch,
        title = { Text(androidx.compose.ui.res.stringResource(com.kidfocus.timer.R.string.activities_switch_title)) },
        text = { Text(androidx.compose.ui.res.stringResource(com.kidfocus.timer.R.string.activities_switch_help)) },
        confirmButton = { TextButton(onClick = timerViewModel::confirmFocusSwitch) { Text(androidx.compose.ui.res.stringResource(com.kidfocus.timer.R.string.activities_switch_confirm)) } },
        dismissButton = { TextButton(onClick = timerViewModel::cancelFocusSwitch) { Text(androidx.compose.ui.res.stringResource(com.kidfocus.timer.R.string.cancel)) } })
    if (guestChoicePending && parentUnlocked && settings?.hasPinSet == true) {
        AlertDialog(onDismissRequest = {}, title = { Text("Dữ liệu trên máy") },
            text = { Text("Bạn muốn đưa lịch và nhật ký trên máy vào tài khoản này, hay chỉ dùng dữ liệu của tài khoản?") },
            confirmButton = { TextButton(onClick = { cloudSyncViewModel.chooseGuestData(true) }) {
                Text("Đưa dữ liệu trên máy vào tài khoản này") } },
            dismissButton = { TextButton(onClick = { cloudSyncViewModel.chooseGuestData(false) }) {
                Text("Chỉ dùng dữ liệu của tài khoản") } })
    }
    } // end Box
}
