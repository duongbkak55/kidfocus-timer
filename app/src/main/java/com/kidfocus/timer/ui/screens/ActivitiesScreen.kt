package com.kidfocus.timer.ui.screens

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import com.kidfocus.timer.R
import com.kidfocus.timer.domain.activity.*
import com.kidfocus.timer.ui.components.TaskVisual

/** One parent-facing list, regardless of the original storage collection. */
@Composable
fun ActivitiesScreen(items: List<Activity>, busy: Boolean, error: Boolean, onBack: () -> Unit,
    onAdd: () -> Unit, onEdit: (Activity) -> Unit, onMerge: (Pair<Activity.Task, Activity.Routine>) -> Unit,
    onAdjust: () -> Unit, onCompare: () -> Unit, deletedName: String? = null, onUndoDelete: () -> Unit = {}) {
    var merging by remember { mutableStateOf<Pair<Activity.Task, Activity.Routine>?>(null) }
    LazyColumn(Modifier.fillMaxSize().padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        item {
            Row {
                IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Filled.ArrowBack, stringResource(R.string.back)) }
                Text(stringResource(R.string.activities_adjust), style = MaterialTheme.typography.headlineSmall)
            }
            Text(stringResource(R.string.activities_plan_help))
            Button(onClick = onAdd, modifier = Modifier.fillMaxWidth().testTag("activities_add")) { Text(stringResource(R.string.activities_add)) }
            OutlinedButton(onClick = onAdjust, modifier = Modifier.fillMaxWidth().testTag("activities_ai")) { Text(stringResource(R.string.activities_ai)) }
            OutlinedButton(onClick = onCompare, modifier = Modifier.fillMaxWidth()) { Text(stringResource(R.string.daylog_actual_and_compare)) }
            deletedName?.let { name ->
                Text(stringResource(R.string.ux_deleted, name))
                TextButton(onClick = onUndoDelete, enabled = !busy, modifier = Modifier.testTag("activity_undo_delete")) { Text(stringResource(R.string.smart_undo)) }
            }
            if (error) Text(stringResource(R.string.activities_error), color = MaterialTheme.colorScheme.error)
        }
        items(duplicateActivities(items), key = { "duplicate:${it.first.key}:${it.second.key}" }) { pair ->
            OutlinedCard(Modifier.fillMaxWidth()) {
                Column(Modifier.padding(12.dp)) {
                    Text(stringResource(R.string.activities_duplicate, pair.first.name))
                    TextButton(onClick = { merging = pair }, enabled = !busy) { Text(stringResource(R.string.activities_merge)) }
                }
            }
        }
        items(items, key = Activity::key) { item ->
            OutlinedCard(onClick = { onEdit(item) }, modifier = Modifier.fillMaxWidth().testTag("activity_edit_${item.key}")) {
                Row(Modifier.padding(16.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    val task = item.asTimelineTask()
                    TaskVisual(task.photoUri, task.emoji, Modifier.size(48.dp))
                    Column(Modifier.weight(1f)) {
                        Text(item.name, style = MaterialTheme.typography.titleMedium)
                        Text("%02d:%02d".format(item.minute / 60, item.minute % 60))
                        Text(if (!item.enabled) stringResource(R.string.activities_disabled) else item.timer?.let {
                            stringResource(R.string.activities_timer_minutes, it)
                        } ?: stringResource(R.string.activities_no_timer))
                    }
                    Text(stringResource(R.string.activities_edit))
                }
            }
        }
        item { Spacer(Modifier.height(24.dp)) }
    }
    merging?.let { pair ->
        AlertDialog(onDismissRequest = { merging = null }, title = { Text(stringResource(R.string.activities_merge)) },
            text = { Text(stringResource(R.string.activities_merge_help, pair.first.name)) },
            confirmButton = { TextButton(enabled = !busy, modifier = Modifier.testTag("activities_confirm_merge"), onClick = { onMerge(pair); merging = null }) { Text(stringResource(R.string.activities_merge)) } },
            dismissButton = { TextButton(onClick = { merging = null }) { Text(stringResource(R.string.cancel)) } })
    }
}

@Composable
fun ActivityTodayCards(items: List<Activity>, entries: List<com.kidfocus.timer.domain.daylog.DayLogEntry>,
    completions: List<com.kidfocus.timer.data.database.RoutineCompletionEntity>, busy: Boolean,
    onFocus: (Activity) -> Unit, onComplete: (Activity) -> Unit, onSkip: (Activity) -> Unit,
    onUndo: (com.kidfocus.timer.domain.daylog.DayLogEntry) -> Unit, runningKey: String? = null, timerState: com.kidfocus.timer.domain.model.TimerState? = null) {
    val today = java.time.LocalDate.now()
    val day = com.kidfocus.timer.domain.schedule.DayCodec.toCalendar(today.dayOfWeek)
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        items.filter { it.enabled && day in it.days }.forEach { item ->
            val actual = entries.filter { item.matches(it, today) }
            val snapshot = timerState ?: com.kidfocus.timer.domain.model.TimerState(
                phase = com.kidfocus.timer.domain.model.TimerPhase.Focus,
                isRunning = item.key == runningKey, activityKey = runningKey)
            val currentStatus = activityStatus(item, today, entries, completions, snapshot)
            val done = currentStatus == ActivityStatus.DONE
            val skip = actual.firstOrNull { it.source == com.kidfocus.timer.domain.daylog.DayLogSource.SKIP }
                .takeIf { currentStatus == ActivityStatus.SKIPPED }
            val running = currentStatus in setOf(ActivityStatus.RUNNING, ActivityStatus.PAUSED)
            val task = item.asTimelineTask()
            OutlinedCard(Modifier.fillMaxWidth().testTag("home_activity_${item.key}")) {
                val showStart = (item.timer != null || running) && skip == null
                Row(
                    modifier = Modifier.padding(horizontal = 12.dp, vertical = 10.dp),
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    TaskVisual(task.photoUri, task.emoji, Modifier.size(44.dp))
                    Column(Modifier.weight(1f)) {
                        Text(item.name, style = MaterialTheme.typography.titleMedium)
                        Text(
                            "%02d:%02d".format(item.minute / 60, item.minute % 60),
                            style = MaterialTheme.typography.labelSmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                        Text(
                            com.kidfocus.timer.ui.components.activityStatusLabel(currentStatus),
                            style = MaterialTheme.typography.bodySmall,
                        )
                        if (currentStatus == ActivityStatus.PENDING) {
                            Text(
                                item.timer?.let { stringResource(R.string.activities_timer_minutes, it) }
                                    ?: stringResource(R.string.activities_no_timer),
                                style = MaterialTheme.typography.labelSmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                        }
                        if (!done && !running) {
                            Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                                if (showStart) TextButton(onClick = { onComplete(item) }, enabled = !busy) { Text(stringResource(R.string.activities_done), style = MaterialTheme.typography.labelSmall) }
                                TextButton(onClick = { if (skip == null) onSkip(item) else onUndo(skip) }, enabled = !busy) {
                                    Text(stringResource(if (skip == null) R.string.daily_skip_today else R.string.smart_undo), style = MaterialTheme.typography.labelSmall)
                                }
                            }
                        }
                    }
                    if (showStart) {
                        Button(onClick = { onFocus(item) }, enabled = !busy, shape = RoundedCornerShape(50)) {
                            Text(stringResource(if (running) R.string.activities_return else if (done) R.string.ux_again else R.string.daily_start))
                        }
                    } else if (!done && !running && skip == null) {
                        Button(onClick = { onComplete(item) }, enabled = !busy, shape = RoundedCornerShape(50)) { Text(stringResource(R.string.activities_done)) }
                    }
                }
            }
        }
    }
}
