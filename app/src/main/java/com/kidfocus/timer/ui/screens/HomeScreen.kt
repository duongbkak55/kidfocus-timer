package com.kidfocus.timer.ui.screens

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.Palette
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.TextButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.platform.testTag
import com.kidfocus.timer.R
import com.kidfocus.timer.BuildConfig
import androidx.hilt.navigation.compose.hiltViewModel
import com.kidfocus.timer.data.cloud.CloudAccount
import com.kidfocus.timer.data.cloud.CloudSyncStatus
import com.kidfocus.timer.domain.model.TimerPhase
import com.kidfocus.timer.domain.model.FocusTimePolicy
import com.kidfocus.timer.domain.model.TimerSettings
import com.kidfocus.timer.domain.model.ScheduledTask
import com.kidfocus.timer.ui.components.FocusDurationDial
import com.kidfocus.timer.ui.components.AccountAvatar
import com.kidfocus.timer.ui.components.MascotWidget
import com.kidfocus.timer.ui.components.TodayRoutinesSection
import com.kidfocus.timer.ui.components.TaskVisual
import com.kidfocus.timer.ui.components.childProfileName
import com.kidfocus.timer.ui.theme.KidFocusTheme
import com.kidfocus.timer.ui.viewmodel.HomeViewModel
import com.kidfocus.timer.ui.viewmodel.RoutineViewModel
import com.kidfocus.timer.ui.viewmodel.ScheduleViewModel
import com.kidfocus.timer.ui.viewmodel.SettingsViewModel
import com.kidfocus.timer.ui.viewmodel.TimerViewModel
import java.util.Calendar
import com.kidfocus.timer.data.database.ChildProfileEntity

/**
 * Home screen displaying today's stats, the mascot, and the start focus button.
 */
@Composable
fun HomeScreen(
    timerViewModel: TimerViewModel,
    settingsViewModel: SettingsViewModel,
    scheduleViewModel: ScheduleViewModel,
    onStartFocus: () -> Unit,
    onOpenTheme: () -> Unit,
    onOpenParentSettings: () -> Unit,
    onOpenDailySchedule: () -> Unit = {},
    onOpenAiChat: () -> Unit = {},
    onOpenLearning: () -> Unit = {},
    onOpenCloudSync: () -> Unit = {},
    onStartRoutine: () -> Unit = {},
    onOpenRoutineProgress: () -> Unit = {},
    cloudAccount: CloudAccount = CloudAccount(configured = false),
    cloudSyncStatus: CloudSyncStatus = CloudSyncStatus.LocalOnly,
    homeViewModel: HomeViewModel = hiltViewModel(),
    routineViewModel: RoutineViewModel = hiltViewModel(),
    childProfile: ChildProfileEntity = ChildProfileEntity.default(),
    onOpenProfilePicker: () -> Unit = {},
    onOpenFocusHistory: () -> Unit = {},
    activityViewModel: com.kidfocus.timer.ui.viewmodel.ActivityViewModel? = null,
    onReturnTimer: () -> Unit = onStartFocus,
) {
    val colors = KidFocusTheme.colors
    val activeChildName = childProfileName(childProfile)
    val settings by settingsViewModel.settings.collectAsState()
    var chooseFocusTime by remember { mutableStateOf(false) }
    var chooseFocusActivity by remember { mutableStateOf(false) }
    var selectedFocusTaskId by remember { mutableStateOf<Long?>(null) }
    var selectedFocusRoutineId by remember { mutableStateOf<Long?>(null) }
    var customFocusActivity by remember { mutableStateOf(false) }
    var customFocusName by remember { mutableStateOf("") }
    var chosenMinutes by remember(settings?.focusDurationMinutes) {
        mutableIntStateOf(FocusTimePolicy.selection(settings?.focusDurationMinutes ?: TimerSettings.DEFAULT_FOCUS_MINUTES))
    }
    val focusMinutes by homeViewModel.todayFocusMinutes.collectAsState()
    val focusCount by homeViewModel.todayFocusCount.collectAsState()
    val goalProgress by homeViewModel.dailyGoalProgress.collectAsState()
    val allTasks by scheduleViewModel.tasks.collectAsState()
    val todayDow = Calendar.getInstance().get(Calendar.DAY_OF_WEEK)
    val todayTasks = allTasks
        .filter { it.enabled && todayDow in it.daysOfWeek }
        .sortedWith(compareBy({ it.hour }, { it.minute }))
    val todayRoutines by routineViewModel.todayRoutines.collectAsState()

    val activityEntries = activityViewModel?.entries?.collectAsState()?.value.orEmpty()
    val activityCompletions = activityViewModel?.completions?.collectAsState()?.value.orEmpty()
    val currentTimer = if (activityViewModel != null) timerViewModel.timerState.collectAsState().value else com.kidfocus.timer.domain.model.TimerState.IDLE
    fun status(item: com.kidfocus.timer.domain.activity.Activity) = com.kidfocus.timer.domain.activity.activityStatus(item, java.time.LocalDate.now(), activityEntries, activityCompletions, currentTimer)

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(colors.background),
    ) {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .padding(24.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            // Top bar
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    text = "KidFocus",
                    style = MaterialTheme.typography.headlineMedium,
                    color = colors.primary,
                    fontWeight = FontWeight.Bold,
                )
                Row(verticalAlignment = Alignment.CenterVertically) {
                    if (cloudAccount.isSignedIn) {
                        AccountAvatar(
                            account = cloudAccount,
                            size = 38.dp,
                            showOnlineDot = cloudSyncStatus is CloudSyncStatus.Synced,
                            modifier = Modifier.clickable(onClick = onOpenCloudSync),
                        )
                    }
                    IconButton(onClick = onOpenTheme) {
                        Icon(
                            imageVector = Icons.Default.Palette,
                            contentDescription = stringResource(R.string.home_theme),
                            tint = colors.primary,
                        )
                    }
                    IconButton(onClick = onOpenParentSettings) {
                        Icon(
                            imageVector = Icons.Default.Settings,
                            contentDescription = stringResource(R.string.home_parent_settings),
                            tint = colors.primary,
                        )
                    }
                }
            }

            Spacer(modifier = Modifier.height(24.dp))

            Surface(
                shape = RoundedCornerShape(16.dp),
                color = colors.surface,
                modifier = Modifier
                    .fillMaxWidth()
                    .height(52.dp)
                    .clickable(onClick = onOpenProfilePicker),
            ) {
                Row(
                    modifier = Modifier.padding(horizontal = 16.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(childProfile.avatarEmoji, fontSize = 26.sp)
                    Spacer(Modifier.width(10.dp))
                    Text(
                        activeChildName,
                        modifier = Modifier.weight(1f),
                        color = colors.onSurface,
                        fontWeight = FontWeight.Bold,
                    )
                    Text(
                        stringResource(R.string.profile_switch),
                        color = colors.primary,
                        style = MaterialTheme.typography.labelLarge,
                    )
                }
            }

            Spacer(modifier = Modifier.height(16.dp))

            // Keep the welcome compact so the child's main choices stay above the fold.
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                MascotWidget(
                    phase = TimerPhase.Idle,
                    isRunning = false,
                    size = 88.dp,
                )
                Spacer(modifier = Modifier.width(16.dp))
                Column(modifier = Modifier.weight(1f)) {
                    Text(
                        text = cloudAccount.displayName
                            ?.substringBefore(' ')
                            ?.takeIf { cloudAccount.isSignedIn }
                            ?.let { stringResource(R.string.home_greeting_signed_in, it) }
                            ?: stringResource(R.string.home_greeting),
                        style = MaterialTheme.typography.titleMedium,
                        color = colors.onBackground.copy(alpha = 0.78f),
                        fontWeight = FontWeight.SemiBold,
                    )

                    if (cloudAccount.isSignedIn) {
                        Spacer(modifier = Modifier.height(6.dp))
                        Text(
                            text = when (cloudSyncStatus) {
                                CloudSyncStatus.Syncing -> stringResource(R.string.home_syncing)
                                is CloudSyncStatus.Synced -> stringResource(R.string.home_sync_synced)
                                is CloudSyncStatus.Error -> stringResource(R.string.home_sync_error)
                                else -> stringResource(R.string.home_signed_in)
                            },
                            style = MaterialTheme.typography.bodySmall,
                            color = colors.primary,
                            fontWeight = FontWeight.Medium,
                            modifier = Modifier.clickable(onClick = onOpenCloudSync),
                        )
                    }
                }
            }

            Spacer(modifier = Modifier.height(20.dp))

            // Learning is the primary child-facing destination, not a secondary footer card.
            Surface(
                shape = RoundedCornerShape(24.dp),
                color = colors.primary.copy(alpha = 0.14f),
                tonalElevation = 1.dp,
                modifier = Modifier
                    .fillMaxWidth()
                    .clickable(onClick = onOpenLearning),
            ) {
                Row(
                    modifier = Modifier.padding(horizontal = 20.dp, vertical = 18.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text(
                            text = stringResource(R.string.learning_title),
                            style = MaterialTheme.typography.titleLarge,
                            fontWeight = FontWeight.Bold,
                            color = colors.primary,
                        )
                        Spacer(modifier = Modifier.height(4.dp))
                        Text(
                            text = stringResource(R.string.learning_home_subtitle),
                            style = MaterialTheme.typography.bodyMedium,
                            color = colors.onBackground.copy(alpha = 0.7f),
                        )
                        Spacer(modifier = Modifier.height(12.dp))
                        Surface(
                            shape = RoundedCornerShape(50),
                            color = colors.primary,
                        ) {
                            Row(
                                modifier = Modifier.padding(horizontal = 14.dp, vertical = 8.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Text(
                                    text = stringResource(R.string.learning_home_action),
                                    style = MaterialTheme.typography.labelLarge,
                                    fontWeight = FontWeight.Bold,
                                    color = colors.onPrimary,
                                )
                                Spacer(modifier = Modifier.width(2.dp))
                                Icon(
                                    Icons.AutoMirrored.Filled.KeyboardArrowRight,
                                    contentDescription = null,
                                    tint = colors.onPrimary,
                                    modifier = Modifier.size(18.dp),
                                )
                            }
                        }
                    }
                    Spacer(modifier = Modifier.width(12.dp))
                    Text("🎓", fontSize = 48.sp)
                }
            }

            Spacer(modifier = Modifier.height(20.dp))

            HistoryEntryPoints(focusMinutes, focusCount, goalProgress, onOpenFocusHistory)

            com.kidfocus.timer.ui.components.ActiveTimerCard(currentTimer, onReturnTimer)
            if (activityViewModel != null) {
                val runningKey by timerViewModel.activeActivityKey.collectAsState()
                val activities by activityViewModel.items.collectAsState()
                val entries by activityViewModel.entries.collectAsState()
                val completions by activityViewModel.completions.collectAsState()
                val busy by activityViewModel.busy.collectAsState()
                val activityError by activityViewModel.error.collectAsState()
                Text(stringResource(R.string.home_schedule_today), style = MaterialTheme.typography.titleMedium)
                if (activityError) Text(stringResource(R.string.activities_error), color = androidx.compose.material3.MaterialTheme.colorScheme.error)
                ActivityTodayCards(activities, entries, completions, busy, onFocus = { item ->
                    if (item.key == runningKey) onStartFocus() else {
                    when (item) {
                        is com.kidfocus.timer.domain.activity.Activity.Task -> { selectedFocusTaskId = item.id; selectedFocusRoutineId = null }
                        is com.kidfocus.timer.domain.activity.Activity.Routine -> { selectedFocusTaskId = null; selectedFocusRoutineId = item.id }
                    }
                    customFocusActivity = false
                    chosenMinutes = FocusTimePolicy.selection(item.timer ?: 25)
                    chooseFocusTime = true
                    }
                }, onComplete = activityViewModel::complete, onSkip = activityViewModel::skip, onUndo = activityViewModel::undo, runningKey = runningKey, timerState = currentTimer)
                androidx.compose.material3.OutlinedButton(onClick = onOpenDailySchedule, modifier = Modifier.fillMaxWidth()) {
                    Text(stringResource(R.string.daily_schedule_title))
                }
            } else {
            // Today's schedule preview
            if (todayTasks.isNotEmpty()) {
                Surface(
                    shape = RoundedCornerShape(16.dp),
                    color = colors.surface,
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable { onOpenDailySchedule() },
                ) {
                    Column(modifier = Modifier.padding(16.dp)) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Text(
                                text = stringResource(R.string.home_schedule_today),
                                style = MaterialTheme.typography.titleSmall,
                                color = colors.primary,
                                fontWeight = FontWeight.Bold,
                            )
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Text(
                                    text = stringResource(R.string.home_activity_count, todayTasks.size),
                                    style = MaterialTheme.typography.bodySmall,
                                    color = colors.onBackground.copy(alpha = 0.5f),
                                )
                                Icon(
                                    Icons.AutoMirrored.Filled.KeyboardArrowRight,
                                    contentDescription = null,
                                    tint = colors.onBackground.copy(alpha = 0.4f),
                                    modifier = Modifier.size(16.dp),
                                )
                            }
                        }
                        Spacer(modifier = Modifier.height(8.dp))
                        val nowMin = Calendar.getInstance().let { it.get(Calendar.HOUR_OF_DAY) * 60 + it.get(Calendar.MINUTE) }
                        val upcoming = todayTasks.filter { it.hour * 60 + it.minute >= nowMin }.take(3)
                        val preview = upcoming.ifEmpty { todayTasks.take(3) }
                        preview.forEach { task ->
                            HomeTaskPreviewRow(task) { selectedTask ->
                                selectedFocusTaskId = selectedTask.id
                                selectedFocusRoutineId = null
                                customFocusActivity = false
                                chosenMinutes = FocusTimePolicy.selection(selectedTask.focusDurationMinutes)
                                chooseFocusTime = true
                            }
                        }
                        if (todayTasks.size > 3) {
                            Text(
                                text = stringResource(R.string.home_more_activities, todayTasks.size - 3),
                                style = MaterialTheme.typography.labelSmall,
                                color = colors.primary.copy(alpha = 0.7f),
                                modifier = Modifier.padding(top = 4.dp),
                            )
                        }
                    }
                }
            }

            Spacer(modifier = Modifier.height(16.dp))

            TodayRoutinesSection(
                routines = todayRoutines,
                onStartRoutine = onStartRoutine,
                onOpenProgress = onOpenRoutineProgress,
                onComplete = routineViewModel::complete,
                onStartFocus = { todayRoutine ->
                    selectedFocusTaskId = null
                    selectedFocusRoutineId = todayRoutine.routine.id
                    customFocusActivity = false
                    chosenMinutes = FocusTimePolicy.selection(
                        todayRoutine.routine.linkedTimerMinutes
                            ?: settings?.focusDurationMinutes ?: TimerSettings.DEFAULT_FOCUS_MINUTES)
                    chooseFocusTime = true
                },
            )

            Spacer(modifier = Modifier.height(24.dp))

            }
            // Timer settings summary
            val focus = settings?.focusDurationMinutes ?: 25
            val breakMin = settings?.breakDurationMinutes ?: 5

            Text(
                text = stringResource(R.string.home_timer_summary, focus, breakMin),
                style = MaterialTheme.typography.bodyMedium,
                color = colors.onBackground.copy(alpha = 0.6f),
            )

            Spacer(modifier = Modifier.height(16.dp))

            // Start button
            Button(
                onClick = {
                    selectedFocusTaskId = null
                    selectedFocusRoutineId = null
                    customFocusActivity = todayTasks.isEmpty() && todayRoutines.none { !it.isCompleted }
                    customFocusName = ""
                    chosenMinutes = FocusTimePolicy.selection(settings?.focusDurationMinutes ?: TimerSettings.DEFAULT_FOCUS_MINUTES)
                    chooseFocusActivity = true
                },
                modifier = Modifier
                    .fillMaxWidth()
                    .height(64.dp),
                shape = RoundedCornerShape(20.dp),
                colors = ButtonDefaults.buttonColors(containerColor = colors.primary),
            ) {
                Text(
                    text = stringResource(R.string.home_start_focus),
                    style = MaterialTheme.typography.titleMedium,
                    color = colors.onPrimary,
                    fontWeight = FontWeight.Bold,
                )
            }

            if (BuildConfig.ENABLE_AI_CHAT) {
                Spacer(modifier = Modifier.height(12.dp))

                // Development-only until the Play Families AI safeguards are complete.
                Surface(
                    shape = RoundedCornerShape(16.dp),
                    color = colors.surface,
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable { onOpenAiChat() },
                ) {
                    Row(
                        modifier = Modifier.padding(horizontal = 20.dp, vertical = 14.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text("🦉", fontSize = 24.sp)
                        Spacer(modifier = Modifier.width(12.dp))
                        Column(modifier = Modifier.weight(1f)) {
                            Text(
                                text = stringResource(R.string.home_ai_title),
                                style = MaterialTheme.typography.titleSmall,
                                fontWeight = FontWeight.SemiBold,
                                color = colors.primary,
                            )
                            Text(
                                text = stringResource(R.string.home_ai_subtitle),
                                style = MaterialTheme.typography.bodySmall,
                                color = colors.onBackground.copy(alpha = 0.5f),
                            )
                        }
                        Icon(
                            Icons.AutoMirrored.Filled.KeyboardArrowRight,
                            contentDescription = null,
                            tint = colors.primary,
                        )
                    }
                }
            }
        }
    }
    if (chooseFocusActivity) {
        AlertDialog(
            onDismissRequest = { chooseFocusActivity = false },
            title = { Text(stringResource(R.string.focus_choose_activity)) },
            text = {
                Column(Modifier.heightIn(max = 360.dp).verticalScroll(rememberScrollState())) {
                    if (todayTasks.isNotEmpty()) Text(stringResource(R.string.focus_planned_activities),
                        style = MaterialTheme.typography.labelMedium, color = colors.primary)
                    todayTasks.forEach { task ->
                        Row(
                            modifier = Modifier.fillMaxWidth().clickable {
                                selectedFocusTaskId = task.id
                                selectedFocusRoutineId = null
                                customFocusActivity = false
                                chosenMinutes = FocusTimePolicy.selection(task.focusDurationMinutes)
                            }.padding(vertical = 6.dp).testTag("focus_task_${task.id}"),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            RadioButton(selected = !customFocusActivity && selectedFocusTaskId == task.id,
                                onClick = {
                                    selectedFocusTaskId = task.id
                                    selectedFocusRoutineId = null
                                    customFocusActivity = false
                                    chosenMinutes = FocusTimePolicy.selection(task.focusDurationMinutes)
                                })
                            Column(Modifier.weight(1f)) {
                                Text("${task.emoji} ${task.name}")
                                if (activityViewModel != null) Text(com.kidfocus.timer.ui.components.activityStatusLabel(status(com.kidfocus.timer.domain.activity.Activity.Task(task))))
                            }
                        }
                    }
                    if (todayRoutines.isNotEmpty()) Text(stringResource(R.string.focus_today_routines),
                        style = MaterialTheme.typography.labelMedium, color = colors.primary)
                    todayRoutines.forEach { todayRoutine ->
                        Row(
                            modifier = Modifier.fillMaxWidth().clickable {
                                selectedFocusTaskId = null
                                selectedFocusRoutineId = todayRoutine.routine.id
                                customFocusActivity = false
                                chosenMinutes = FocusTimePolicy.selection(
                                    todayRoutine.routine.linkedTimerMinutes
                                        ?: settings?.focusDurationMinutes ?: TimerSettings.DEFAULT_FOCUS_MINUTES)
                            }.padding(vertical = 6.dp).testTag("focus_routine_${todayRoutine.routine.id}"),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            RadioButton(selected = !customFocusActivity && selectedFocusRoutineId == todayRoutine.routine.id,
                                onClick = {
                                    selectedFocusTaskId = null
                                    selectedFocusRoutineId = todayRoutine.routine.id
                                    customFocusActivity = false
                                    chosenMinutes = FocusTimePolicy.selection(
                                        todayRoutine.routine.linkedTimerMinutes
                                            ?: settings?.focusDurationMinutes ?: TimerSettings.DEFAULT_FOCUS_MINUTES)
                                })
                            Column(Modifier.weight(1f)) {
                                Text("${todayRoutine.routine.emoji} ${todayRoutine.routine.title}")
                                if (activityViewModel != null) Text(com.kidfocus.timer.ui.components.activityStatusLabel(status(com.kidfocus.timer.domain.activity.Activity.Routine(todayRoutine.routine))))
                            }
                        }
                    }
                    Row(
                        modifier = Modifier.fillMaxWidth().clickable {
                            customFocusActivity = true
                            selectedFocusTaskId = null
                            selectedFocusRoutineId = null
                        }.padding(vertical = 6.dp).testTag("focus_custom_activity"),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        RadioButton(selected = customFocusActivity, onClick = {
                            customFocusActivity = true
                            selectedFocusTaskId = null
                            selectedFocusRoutineId = null
                        })
                        Text(stringResource(R.string.focus_custom_activity))
                    }
                    if (customFocusActivity) OutlinedTextField(
                        value = customFocusName,
                        onValueChange = { customFocusName = it.take(80) },
                        label = { Text(stringResource(R.string.focus_activity_name)) },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth().testTag("focus_custom_name"),
                    )
                }
            },
            confirmButton = {
                Button(
                    onClick = { chooseFocusActivity = false; chooseFocusTime = true },
                    enabled = selectedFocusTaskId != null || selectedFocusRoutineId != null ||
                        (customFocusActivity && customFocusName.isNotBlank()),
                    modifier = Modifier.testTag("focus_activity_next"),
                ) { Text(stringResource(R.string.next)) }
            },
            dismissButton = { TextButton(onClick = { chooseFocusActivity = false }) { Text(stringResource(R.string.cancel)) } },
        )
    }
    if (chooseFocusTime) {
        val selectedTask = todayTasks.firstOrNull { it.id == selectedFocusTaskId }
        val selectedRoutine = todayRoutines.firstOrNull {
            it.routine.id == selectedFocusRoutineId
        }
        AlertDialog(
            onDismissRequest = { chooseFocusTime = false },
            title = { Text(stringResource(R.string.focus_choose_duration)) },
            text = { Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Text(selectedTask?.name ?: selectedRoutine?.routine?.title ?: customFocusName.trim(),
                    style = MaterialTheme.typography.titleMedium)
                FocusDurationDial(chosenMinutes, { chosenMinutes = it }, colors.primary)
            } },
            confirmButton = {
                Button(onClick = {
                    chooseFocusTime = false
                    if (selectedTask != null) timerViewModel.startFocusForTask(selectedTask, chosenMinutes * 60)
                    else if (selectedRoutine != null) timerViewModel.startFocusForRoutine(
                        routineId = selectedRoutine.routine.id,
                        occurrenceDate = selectedRoutine.occurrenceDate,
                        totalSeconds = chosenMinutes * 60,
                        activityName = selectedRoutine.routine.title,
                    )
                    else timerViewModel.startFocusForActivity(customFocusName, chosenMinutes * 60)
                    onStartFocus()
                }, enabled = selectedTask != null || selectedRoutine != null ||
                    (customFocusActivity && customFocusName.isNotBlank()),
                    modifier = Modifier.testTag("focus_start_selected")) {
                    Text(stringResource(R.string.home_start_focus))
                }
            },
            dismissButton = { TextButton(onClick = { chooseFocusTime = false }) { Text(stringResource(R.string.cancel)) } },
        )
    }
}

@Composable
internal fun HomeTaskPreviewRow(task: ScheduledTask, onStartTask: (ScheduledTask) -> Unit) {
    val colors = KidFocusTheme.colors
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClickLabel = stringResource(R.string.home_focus_task_action, task.name)) { onStartTask(task) }
            .testTag("home_focus_task_${task.id}")
            .padding(vertical = 6.dp),
    ) {
        TaskVisual(
            photoUri = task.photoUri,
            emoji = task.emoji,
            modifier = Modifier.size(48.dp),
            emojiSize = 28.sp,
        )
        Spacer(Modifier.size(6.dp))
        Text(
            text = task.timeFormatted,
            style = MaterialTheme.typography.labelSmall,
            color = colors.onBackground.copy(alpha = 0.45f),
        )
        Spacer(Modifier.size(6.dp))
        Text(
            text = task.name,
            style = MaterialTheme.typography.bodySmall,
            color = colors.onBackground.copy(alpha = 0.8f),
        )
    }
}

@Composable
private fun StatCard(
    label: String,
    value: String,
    modifier: Modifier = Modifier,
    onClick: () -> Unit = {},
    tag: String = "",
) {
    val colors = KidFocusTheme.colors
    Surface(
        shape = RoundedCornerShape(16.dp),
        color = colors.surface,
        tonalElevation = 1.dp,
        modifier = modifier.clickable(onClick = onClick).testTag(tag),
    ) {
        Column(
            modifier = Modifier.padding(16.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Text(
                text = value,
                style = MaterialTheme.typography.headlineMedium,
                color = colors.primary,
                fontWeight = FontWeight.Bold,
            )
            Spacer(modifier = Modifier.height(4.dp))
            Text(
                text = label,
                style = MaterialTheme.typography.bodySmall,
                color = colors.onSurface.copy(alpha = 0.6f),
            )
        }
    }
}

@Composable
internal fun HistoryEntryPoints(
    focusMinutes: Int,
    focusCount: Int,
    goalProgress: Float,
    onOpenFocusHistory: () -> Unit,
) {
    val colors = KidFocusTheme.colors
    Column {
        // Stats cards
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            StatCard(
                label = stringResource(R.string.home_today_focus_minutes),
                value = "$focusMinutes",
                modifier = Modifier.weight(1f),
                onClick = onOpenFocusHistory,
                tag = "history_focus_minutes",
            )
            StatCard(
                label = stringResource(R.string.home_today_sessions),
                value = "$focusCount",
                modifier = Modifier.weight(1f),
                onClick = onOpenFocusHistory,
                tag = "history_sessions_today",
            )
        }

        Spacer(modifier = Modifier.height(16.dp))

        // Daily goal progress bar
        Surface(
            shape = RoundedCornerShape(16.dp),
            color = colors.surface,
            tonalElevation = 1.dp,
            modifier = Modifier.fillMaxWidth().clickable(onClick = onOpenFocusHistory)
                .testTag("history_daily_goal"),
        ) {
            Column(modifier = Modifier.padding(16.dp)) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                ) {
                    Text(
                        text = stringResource(R.string.home_daily_goal),
                        style = MaterialTheme.typography.bodyMedium,
                        color = colors.onSurface,
                    )
                    Text(
                        text = "${(goalProgress * 100).toInt()}%",
                        style = MaterialTheme.typography.bodyMedium,
                        color = colors.primary,
                        fontWeight = FontWeight.Bold,
                    )
                }
                Spacer(modifier = Modifier.height(8.dp))
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(8.dp)
                        .clip(RoundedCornerShape(4.dp))
                        .background(colors.primary.copy(alpha = 0.15f)),
                ) {
                    Box(
                        modifier = Modifier
                            .fillMaxWidth(goalProgress)
                            .height(8.dp)
                            .clip(RoundedCornerShape(4.dp))
                            .background(colors.primary),
                    )
                }
                TextButton(onClick = onOpenFocusHistory,
                    modifier = Modifier.align(Alignment.End).testTag("history_view_again")) {
                    Text(stringResource(R.string.history_view_again), color = colors.primary)
                }
            }
        }

        Spacer(modifier = Modifier.height(16.dp))

    }
}
