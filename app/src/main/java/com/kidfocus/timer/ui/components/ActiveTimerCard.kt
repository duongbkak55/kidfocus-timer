package com.kidfocus.timer.ui.components

import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import com.kidfocus.timer.R
import com.kidfocus.timer.domain.activity.ActivityStatus
import com.kidfocus.timer.domain.model.TimerState

@Composable
fun activityStatusLabel(status: ActivityStatus): String = stringResource(when (status) {
    ActivityStatus.PENDING -> R.string.ux_pending
    ActivityStatus.RUNNING -> R.string.daily_in_progress
    ActivityStatus.PAUSED -> R.string.ux_paused
    ActivityStatus.DONE -> R.string.ux_done_again
    ActivityStatus.SKIPPED -> R.string.daily_skipped_today
    ActivityStatus.RECORDED -> R.string.daily_recorded
})

@Composable
fun ActiveTimerCard(state: TimerState, onReturn: () -> Unit, modifier: Modifier = Modifier) {
    if (!state.isRunning && !state.isPaused) return
    OutlinedCard(modifier.fillMaxWidth().testTag("active_timer_card")) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(state.activityName ?: stringResource(if (state.phase.isBreak) R.string.break_title else R.string.daylog_free_timer), style = MaterialTheme.typography.titleMedium)
            Text(stringResource(if (state.isPaused) R.string.ux_timer_paused else R.string.ux_timer_remaining, state.timeFormatted))
            Button(onClick = onReturn, modifier = Modifier.testTag("active_timer_return")) { Text(stringResource(R.string.activities_return)) }
        }
    }
}
