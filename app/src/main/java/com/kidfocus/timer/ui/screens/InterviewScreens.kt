package com.kidfocus.timer.ui.screens

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.Lightbulb
import androidx.compose.material.icons.filled.Mic
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.automirrored.filled.VolumeUp
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.LifecycleEventObserver
import com.kidfocus.timer.R
import com.kidfocus.timer.domain.model.InterviewQuestion
import com.kidfocus.timer.domain.model.LOCALE_EN
import com.kidfocus.timer.domain.model.LOCALE_VI
import com.kidfocus.timer.domain.model.InterviewQuestionBank
import com.kidfocus.timer.domain.model.InterviewScenario
import com.kidfocus.timer.domain.model.InterviewScenarioPair
import com.kidfocus.timer.domain.model.InterviewText
import com.kidfocus.timer.ui.learning.InterviewRecorder
import com.kidfocus.timer.ui.learning.InterviewSpeechPlayback
import com.kidfocus.timer.ui.theme.KidFocusTheme
import com.kidfocus.timer.ui.viewmodel.InterviewViewModel
import java.io.File

@Composable
private fun rememberInterviewSpeech(viewModel: InterviewViewModel): InterviewSpeechPlayback {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    val speech = remember(context, scope, viewModel) {
        InterviewSpeechPlayback(context, scope, viewModel::synthesize)
    }
    DisposableEffect(lifecycle, speech) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_STOP) speech.stop()
        }
        lifecycle.addObserver(observer)
        onDispose {
            lifecycle.removeObserver(observer)
            speech.close()
        }
    }
    return speech
}

@Composable
private fun InterviewSpeechStatus(speech: InterviewSpeechPlayback) {
    val message = when (speech.status) {
        InterviewSpeechPlayback.Status.Idle -> return
        InterviewSpeechPlayback.Status.Loading -> R.string.interview_speech_loading
        InterviewSpeechPlayback.Status.OfflineVoice -> R.string.interview_speech_offline
        InterviewSpeechPlayback.Status.Unavailable -> R.string.interview_tts_unavailable
    }
    Text(stringResource(message), style = MaterialTheme.typography.bodySmall)
    if (speech.status == InterviewSpeechPlayback.Status.Unavailable) {
        TextButton(onClick = speech::openVoiceInstaller) {
            Text(stringResource(R.string.interview_install_voice))
        }
    }
}

private fun hasMicPermission(context: Context): Boolean =
    ContextCompat.checkSelfPermission(context, Manifest.permission.RECORD_AUDIO) ==
        PackageManager.PERMISSION_GRANTED

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun InterviewPracticeScreen(
    onBack: () -> Unit,
    viewModel: InterviewViewModel = hiltViewModel(),
) {
    val questions by viewModel.questions.collectAsState()
    val scenarios by viewModel.scenarios.collectAsState()

    var screen by remember { mutableStateOf<InterviewScreen>(InterviewScreen.Home) }

    fun back() {
        screen = when (screen) {
            InterviewScreen.Home -> { onBack(); return }
            is InterviewScreen.Question -> InterviewScreen.Picker
            is InterviewScreen.DrawSession -> InterviewScreen.DrawSetup
            else -> InterviewScreen.Home
        }
    }
    BackHandler(onBack = ::back)

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(stringResource(R.string.interview_practice_title)) },
                navigationIcon = {
                    IconButton(onClick = ::back) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, stringResource(R.string.back))
                    }
                },
            )
        },
    ) { padding ->
        when (val current = screen) {
            InterviewScreen.Home -> InterviewHome(
                modifier = Modifier.padding(padding),
                questions = questions,
                scenarios = scenarios,
                onPickMode = { screen = InterviewScreen.Picker },
                onDrawMode = { screen = InterviewScreen.DrawSetup },
                onScenario = { screen = InterviewScreen.ScenarioSession(it, 0) },
            )
            InterviewScreen.Picker -> InterviewPicker(
                modifier = Modifier.padding(padding),
                viewModel = viewModel,
                onQuestion = { screen = InterviewScreen.Question(it) },
            )
            is InterviewScreen.Question -> InterviewQuestionPractice(
                modifier = Modifier.padding(padding),
                viewModel = viewModel,
                question = current.question,
                title = stringResource(R.string.interview_mode_pick),
                onExit = { screen = InterviewScreen.Picker },
            )
            InterviewScreen.DrawSetup -> InterviewDrawSetup(
                modifier = Modifier.padding(padding),
                viewModel = viewModel,
                onStart = { count ->
                    val session = viewModel.drawQuestions(count)
                    if (session.isNotEmpty()) screen = InterviewScreen.DrawSession(session, 0)
                },
                onExit = { screen = InterviewScreen.Home },
            )
            is InterviewScreen.DrawSession -> {
                val item = current.session.getOrNull(current.index)
                if (item == null) {
                    LaunchedEffect(Unit) { screen = InterviewScreen.Home }
                } else {
                    InterviewQuestionPractice(
                        modifier = Modifier.padding(padding),
                        viewModel = viewModel,
                        question = item,
                        title = stringResource(
                            R.string.interview_question_progress,
                            current.index + 1,
                            current.session.size,
                        ),
                        showNext = current.index < current.session.size - 1,
                        onExit = {
                            screen = if (current.index < current.session.size - 1) {
                                InterviewScreen.DrawSession(current.session, current.index + 1)
                            } else {
                                InterviewScreen.Home
                            }
                        },
                    )
                }
            }
            is InterviewScreen.ScenarioSession -> {
                val scenario = current.scenario
                val pair = scenario.pairs.getOrNull(current.index)
                if (pair == null) {
                    LaunchedEffect(Unit) { screen = InterviewScreen.Home }
                } else {
                    InterviewScenarioPractice(
                        modifier = Modifier.padding(padding),
                        viewModel = viewModel,
                        scenario = scenario,
                        index = current.index,
                        pair = pair,
                        showNext = current.index < scenario.pairs.size - 1,
                        onExit = {
                            screen = if (current.index < scenario.pairs.size - 1) {
                                InterviewScreen.ScenarioSession(scenario, current.index + 1)
                            } else {
                                InterviewScreen.Home
                            }
                        },
                    )
                }
            }
        }
    }
}

private sealed interface InterviewScreen {
    data object Home : InterviewScreen
    data object Picker : InterviewScreen
    data class Question(val question: InterviewQuestion) : InterviewScreen
    data object DrawSetup : InterviewScreen
    data class DrawSession(val session: List<InterviewQuestion>, val index: Int) : InterviewScreen
    data class ScenarioSession(val scenario: InterviewScenario, val index: Int) : InterviewScreen
}

@Composable
private fun InterviewHome(
    modifier: Modifier,
    questions: List<InterviewQuestion>,
    scenarios: List<InterviewScenario>,
    onPickMode: () -> Unit,
    onDrawMode: () -> Unit,
    onScenario: (InterviewScenario) -> Unit,
) {
    val colors = KidFocusTheme.colors
    LazyColumn(
        modifier = modifier.fillMaxSize().padding(horizontal = 16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        item {
            Text(
                stringResource(R.string.interview_practice_subtitle),
                style = MaterialTheme.typography.bodyLarge,
                color = colors.onBackground.copy(alpha = 0.75f),
                modifier = Modifier.padding(top = 12.dp),
            )
        }
        if (questions.isEmpty()) {
            item {
                Text(
                    stringResource(R.string.interview_empty_questions),
                    style = MaterialTheme.typography.bodyMedium,
                    color = colors.onBackground.copy(alpha = 0.75f),
                )
            }
        } else {
            item {
                InterviewModeCard(
                    icon = "💬",
                    title = stringResource(R.string.interview_mode_pick),
                    subtitle = stringResource(R.string.interview_mode_pick_sub),
                    onClick = onPickMode,
                )
            }
            item {
                InterviewModeCard(
                    icon = "🎲",
                    title = stringResource(R.string.interview_mode_draw),
                    subtitle = stringResource(R.string.interview_mode_draw_sub),
                    onClick = onDrawMode,
                )
            }
        }
        item {
            Text(
                stringResource(R.string.interview_scenarios_section),
                style = MaterialTheme.typography.titleMedium,
                fontWeight = FontWeight.Bold,
                color = colors.onBackground,
                modifier = Modifier.padding(top = 8.dp).semantics { heading() },
            )
        }
        if (scenarios.isEmpty()) {
            item {
                Text(
                    stringResource(R.string.interview_scenarios_empty_child),
                    style = MaterialTheme.typography.bodyMedium,
                    color = colors.onBackground.copy(alpha = 0.75f),
                )
            }
        } else {
            items(scenarios, key = { it.id }) { scenario ->
                InterviewModeCard(
                    icon = "📋",
                    title = scenario.name,
                    subtitle = stringResource(
                        R.string.interview_scenario_pairs_count,
                        scenario.pairs.size,
                    ) + " · " + stringResource(
                        if (scenario.locale == LOCALE_EN) R.string.interview_locale_en else R.string.interview_locale_vi,
                    ),
                    onClick = { onScenario(scenario) },
                )
            }
        }
        item { Spacer(Modifier.height(24.dp)) }
    }
}

@Composable
private fun InterviewModeCard(
    icon: String,
    title: String,
    subtitle: String,
    onClick: () -> Unit,
) {
    val colors = KidFocusTheme.colors
    Card(
        onClick = onClick,
        shape = RoundedCornerShape(18.dp),
        colors = CardDefaults.cardColors(containerColor = colors.surface),
        modifier = Modifier.fillMaxWidth(),
    ) {
        Row(
            Modifier.padding(16.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            Text(icon, style = MaterialTheme.typography.headlineMedium)
            Column {
                Text(title, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold, color = colors.onSurface)
                Text(subtitle, style = MaterialTheme.typography.bodySmall, color = colors.onSurface.copy(alpha = 0.7f))
            }
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun InterviewPicker(
    modifier: Modifier,
    viewModel: InterviewViewModel,
    onQuestion: (InterviewQuestion) -> Unit,
) {
    val colors = KidFocusTheme.colors
    val locale by viewModel.locale.collectAsState()
    val questions by viewModel.visibleQuestions.collectAsState()

    LazyColumn(
        modifier = modifier.fillMaxSize().padding(horizontal = 16.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        item {
            InterviewFilters(viewModel, Modifier.padding(top = 12.dp))
        }
        if (questions.isEmpty()) {
            item {
                Text(
                    stringResource(R.string.interview_empty_questions),
                    style = MaterialTheme.typography.bodyMedium,
                    color = colors.onBackground.copy(alpha = 0.75f),
                )
            }
        }
        items(questions, key = { it.id }) { question ->
            val text = question.text(locale)
            Card(
                onClick = { onQuestion(question) },
                shape = RoundedCornerShape(16.dp),
                colors = CardDefaults.cardColors(containerColor = colors.surface),
                modifier = Modifier.fillMaxWidth(),
            ) {
                Row(
                    Modifier.padding(14.dp),
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Surface(
                        shape = RoundedCornerShape(10.dp),
                        color = colors.primary.copy(alpha = 0.15f),
                    ) {
                        Text(
                            stringResource(R.string.interview_level_label, question.level),
                            style = MaterialTheme.typography.labelMedium,
                            modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp),
                        )
                    }
                    Text(
                        text.question,
                        style = MaterialTheme.typography.bodyLarge,
                        color = colors.onSurface,
                    )
                }
            }
        }
        item { Spacer(Modifier.height(24.dp)) }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun InterviewFilters(viewModel: InterviewViewModel, modifier: Modifier = Modifier) {
    val levels by viewModel.levels.collectAsState()
    val levelFilter by viewModel.levelFilter.collectAsState()
    val locale by viewModel.locale.collectAsState()
    FlowRow(
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
        modifier = modifier,
    ) {
        FilterChip(
            selected = levelFilter == null,
            onClick = { viewModel.setLevel(null) },
            label = { Text(stringResource(R.string.interview_filter_all_levels)) },
        )
        levels.forEach { level ->
            FilterChip(
                selected = levelFilter == level,
                onClick = { viewModel.setLevel(if (levelFilter == level) null else level) },
                label = { Text(stringResource(R.string.interview_level_label, level)) },
            )
        }
        FilterChip(
            selected = locale != LOCALE_EN,
            onClick = { viewModel.setLocale(LOCALE_VI) },
            label = { Text(stringResource(R.string.interview_locale_vi)) },
        )
        FilterChip(
            selected = locale == LOCALE_EN,
            onClick = { viewModel.setLocale(LOCALE_EN) },
            label = { Text(stringResource(R.string.interview_locale_en)) },
        )
    }
}

@Composable
private fun InterviewDrawSetup(
    modifier: Modifier,
    viewModel: InterviewViewModel,
    onStart: (Int) -> Unit,
    onExit: () -> Unit,
) {
    val colors = KidFocusTheme.colors
    val questions by viewModel.visibleQuestions.collectAsState()
    var count by remember { mutableStateOf(InterviewQuestionBank.MAX_DRAW) }
    Column(
        modifier = modifier.fillMaxSize().padding(24.dp).verticalScroll(rememberScrollState()),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        Text(
            stringResource(R.string.interview_mode_draw),
            style = MaterialTheme.typography.titleLarge,
            fontWeight = FontWeight.Bold,
            color = colors.onBackground,
            modifier = Modifier.semantics { heading() },
        )
        Text(
            stringResource(R.string.interview_mode_draw_sub),
            style = MaterialTheme.typography.bodyMedium,
            color = colors.onBackground.copy(alpha = 0.75f),
        )
        InterviewFilters(viewModel)
        Text(
            stringResource(R.string.interview_draw_count),
            style = MaterialTheme.typography.titleMedium,
            color = colors.onBackground,
        )
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            (1..InterviewQuestionBank.MAX_DRAW).forEach { value ->
                FilterChip(
                    selected = count == value,
                    onClick = { count = value },
                    label = { Text(value.toString()) },
                )
            }
        }
        Button(onClick = { onStart(count) }, enabled = questions.isNotEmpty(), modifier = Modifier.fillMaxWidth().height(52.dp)) {
            Text(stringResource(R.string.interview_draw_start))
        }
        OutlinedButton(onClick = onExit, modifier = Modifier.fillMaxWidth()) {
            Text(stringResource(R.string.back))
        }
    }
}

/**
 * Shared practice card for flow 1 (picked question), flow 2 (drawn question) and flow 3
 * (parent scenario pair): machine reads the question, the sample answer can be heard, then
 * "Đến lượt con" hides the sample and the child records / plays back / retries.
 */
@Composable
private fun InterviewQuestionPractice(
    modifier: Modifier,
    viewModel: InterviewViewModel,
    question: InterviewQuestion,
    title: String,
    showNext: Boolean = false,
    onExit: () -> Unit,
) {
    val locale by viewModel.locale.collectAsState()
    key(question.id, locale) {
        PracticeCard(
            modifier = modifier,
            title = title,
            question = question.text(locale),
            locale = locale,
            questionId = question.id,
            viewModel = viewModel,
            showNext = showNext,
            onExit = onExit,
        )
    }
}

@Composable
private fun InterviewScenarioPractice(
    modifier: Modifier,
    viewModel: InterviewViewModel,
    scenario: InterviewScenario,
    index: Int,
    pair: InterviewScenarioPair,
    showNext: Boolean,
    onExit: () -> Unit,
) {
    key(scenario.id, index) {
        PracticeCard(
            modifier = modifier,
            title = stringResource(R.string.interview_question_progress, index + 1, scenario.pairs.size) +
                " · " + scenario.name,
            question = InterviewText(pair.question, pair.answer),
            locale = scenario.locale,
            questionId = null,
            viewModel = viewModel,
            showNext = showNext,
            onExit = onExit,
        )
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun PracticeCard(
    modifier: Modifier,
    title: String,
    question: InterviewText,
    locale: String,
    questionId: String?,
    viewModel: InterviewViewModel,
    showNext: Boolean,
    onExit: () -> Unit,
) {
    val context = LocalContext.current
    val colors = KidFocusTheme.colors
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    val speech = rememberInterviewSpeech(viewModel)
    val recorder = remember(context) { InterviewRecorder(context) }
    var yourTurn by remember { mutableStateOf(false) }
    var hintShown by remember { mutableStateOf(false) }
    var isRecording by remember { mutableStateOf(false) }
    var recordedFile by remember { mutableStateOf<File?>(null) }
    var micError by remember { mutableStateOf(false) }

    fun startRecording() {
        speech.stop()
        recorder.stopPlayback()
        recordedFile = null
        isRecording = recorder.startRecording()
        micError = !isRecording
    }

    fun listen(isAnswer: Boolean) {
        recorder.stopPlayback()
        speech.speak(questionId, if (isAnswer) question.answer else question.question, locale, isAnswer)
    }

    val permissionLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestPermission(),
    ) { granted ->
        if (granted) {
            startRecording()
        } else {
            micError = true
        }
    }

    fun toggleRecording() {
        if (isRecording) {
            recordedFile = recorder.stopRecording()
            isRecording = false
            micError = recordedFile == null
        } else {
            if (hasMicPermission(context)) {
                startRecording()
            } else {
                permissionLauncher.launch(Manifest.permission.RECORD_AUDIO)
            }
        }
    }

    fun retry() {
        recorder.stopPlayback()
        recorder.discardRecording()
        recordedFile = null
        isRecording = false
    }

    // Temporary recordings never survive screen exit or app backgrounding.
    DisposableEffect(lifecycle, recorder) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_STOP) {
                recorder.release()
                isRecording = false
                recordedFile = null
            }
        }
        lifecycle.addObserver(observer)
        onDispose {
            lifecycle.removeObserver(observer)
            recorder.release()
        }
    }

    Column(
        modifier = modifier.fillMaxSize().padding(20.dp).verticalScroll(rememberScrollState()),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Text(
            title,
            style = MaterialTheme.typography.titleMedium,
            color = colors.onBackground.copy(alpha = 0.8f),
        )
        Card(
            shape = RoundedCornerShape(18.dp),
            colors = CardDefaults.cardColors(containerColor = colors.surface),
            modifier = Modifier.fillMaxWidth(),
        ) {
            Column(Modifier.padding(18.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text(
                    question.question,
                    style = MaterialTheme.typography.headlineSmall,
                    fontWeight = FontWeight.Bold,
                    color = colors.onSurface,
                )
                FlowRow(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Button(onClick = { listen(false) }, enabled = !isRecording) {
                        Icon(Icons.AutoMirrored.Filled.VolumeUp, contentDescription = null)
                        Spacer(Modifier.size(6.dp))
                        Text(stringResource(R.string.interview_listen_question))
                    }
                    if (!yourTurn) {
                        OutlinedButton(onClick = { listen(true) }) {
                            Icon(Icons.Default.PlayArrow, contentDescription = null)
                            Spacer(Modifier.size(6.dp))
                            Text(stringResource(R.string.interview_listen_sample))
                        }
                    }
                }
                InterviewSpeechStatus(speech)
                if (!yourTurn) {
                    Button(
                        onClick = { yourTurn = true; hintShown = false; speech.stop() },
                        modifier = Modifier.fillMaxWidth().height(52.dp),
                    ) {
                        Icon(Icons.Default.Mic, contentDescription = null)
                        Spacer(Modifier.size(8.dp))
                        Text(stringResource(R.string.interview_your_turn))
                    }
                }
            }
        }

        if (yourTurn) {
            Text(
                stringResource(R.string.interview_sample_hidden),
                style = MaterialTheme.typography.bodyMedium,
                color = colors.onBackground.copy(alpha = 0.75f),
            )
            Button(
                onClick = ::toggleRecording,
                modifier = Modifier.fillMaxWidth().height(56.dp),
                colors = androidx.compose.material3.ButtonDefaults.buttonColors(
                    containerColor = if (isRecording) MaterialTheme.colorScheme.error else colors.primary,
                ),
            ) {
                Icon(if (isRecording) Icons.Default.Refresh else Icons.Default.Mic, contentDescription = null)
                Spacer(Modifier.size(8.dp))
                Text(
                    stringResource(
                        if (isRecording) R.string.interview_stop_recording else R.string.interview_tap_to_record,
                    ),
                )
            }
            if (micError) {
                Text(
                    stringResource(if (hasMicPermission(context)) R.string.interview_mic_error else R.string.interview_mic_needed),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.error,
                )
            }
            Text(
                stringResource(R.string.interview_recording_note),
                style = MaterialTheme.typography.labelSmall,
                color = colors.onBackground.copy(alpha = 0.6f),
            )
            if (recordedFile != null) {
                FlowRow(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    OutlinedButton(onClick = {
                        speech.stop()
                        recordedFile?.let { recorder.play(it) }
                    }) {
                        Icon(Icons.Default.PlayArrow, contentDescription = null)
                        Spacer(Modifier.size(6.dp))
                        Text(stringResource(R.string.interview_play_my_answer))
                    }
                    OutlinedButton(onClick = ::retry) {
                        Icon(Icons.Default.Refresh, contentDescription = null)
                        Spacer(Modifier.size(6.dp))
                        Text(stringResource(R.string.interview_retry))
                    }
                }
            }
            if (!hintShown) {
                OutlinedButton(
                    onClick = { hintShown = true; listen(true) },
                    enabled = !isRecording,
                ) {
                    Icon(Icons.Default.Lightbulb, contentDescription = null)
                    Spacer(Modifier.size(6.dp))
                    Text(stringResource(R.string.interview_hint))
                }
            } else {
                Card(
                    shape = RoundedCornerShape(14.dp),
                    colors = CardDefaults.cardColors(
                        containerColor = colors.primary.copy(alpha = 0.12f),
                    ),
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        Text(
                            stringResource(R.string.interview_hint_shown),
                            style = MaterialTheme.typography.labelLarge,
                            color = colors.onSurface,
                        )
                        Text(question.answer, style = MaterialTheme.typography.bodyMedium, color = colors.onSurface)
                    }
                }
            }
        }

        Spacer(Modifier.height(8.dp))
        Button(onClick = onExit, modifier = Modifier.fillMaxWidth()) {
            Text(stringResource(if (showNext) R.string.interview_next else R.string.interview_finish))
        }
    }
}

// ---------------------------------------------------------------------------
// Parent scenario management (PIN-protected area)
// ---------------------------------------------------------------------------

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun InterviewScenariosScreen(
    onBack: () -> Unit,
    viewModel: InterviewViewModel = hiltViewModel(),
) {
    val colors = KidFocusTheme.colors
    val scenarios by viewModel.scenarios.collectAsState()
    var editing by remember { mutableStateOf<InterviewScenario?>(null) }
    var showEditor by remember { mutableStateOf(false) }
    var deleteCandidate by remember { mutableStateOf<InterviewScenario?>(null) }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(stringResource(R.string.interview_scenarios_title)) },
                navigationIcon = {
                    IconButton(onClick = onBack) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, stringResource(R.string.back))
                    }
                },
            )
        },
    ) { padding ->
        Column(
            modifier = Modifier.fillMaxSize().padding(padding).padding(horizontal = 16.dp)
                .verticalScroll(rememberScrollState()),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Text(
                stringResource(R.string.interview_scenarios_subtitle),
                style = MaterialTheme.typography.bodyMedium,
                color = colors.onBackground.copy(alpha = 0.75f),
                modifier = Modifier.padding(top = 12.dp),
            )
            Button(
                onClick = { editing = null; showEditor = true },
                modifier = Modifier.fillMaxWidth().height(52.dp),
                shape = RoundedCornerShape(16.dp),
            ) {
                Icon(Icons.Default.Add, contentDescription = null)
                Spacer(Modifier.size(8.dp))
                Text(stringResource(R.string.interview_scenario_add))
            }
            if (scenarios.isEmpty()) {
                Text(
                    stringResource(R.string.interview_scenario_empty),
                    style = MaterialTheme.typography.bodyMedium,
                    color = colors.onBackground.copy(alpha = 0.75f),
                )
            }
            scenarios.forEach { scenario ->
                Card(
                    shape = RoundedCornerShape(16.dp),
                    colors = CardDefaults.cardColors(containerColor = colors.surface),
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    Row(
                        Modifier.padding(14.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Column(Modifier.weight(1f)) {
                            Text(scenario.name, style = MaterialTheme.typography.titleMedium, color = colors.onSurface)
                            Text(
                                stringResource(R.string.interview_scenario_pairs_count, scenario.pairs.size) +
                                    " · " + stringResource(
                                    if (scenario.locale == LOCALE_EN) R.string.interview_locale_en else R.string.interview_locale_vi,
                                ),
                                style = MaterialTheme.typography.bodySmall,
                                color = colors.onSurface.copy(alpha = 0.7f),
                            )
                        }
                        IconButton(onClick = { editing = scenario; showEditor = true }) {
                            Icon(
                                Icons.Default.Edit,
                                contentDescription = stringResource(R.string.interview_scenario_edit_desc, scenario.name),
                            )
                        }
                        IconButton(onClick = { deleteCandidate = scenario }) {
                            Icon(
                                Icons.Default.Delete,
                                contentDescription = stringResource(R.string.interview_scenario_delete_desc, scenario.name),
                            )
                        }
                    }
                }
            }
            Spacer(Modifier.height(24.dp))
        }
    }

    if (showEditor) {
        ScenarioEditorDialog(
            existing = editing,
            viewModel = viewModel,
            onDismiss = { showEditor = false },
            onSave = { name, locale, pairs ->
                viewModel.saveScenario(name, locale, pairs, editing?.id)
                showEditor = false
            },
        )
    }

    deleteCandidate?.let { candidate ->
        AlertDialog(
            onDismissRequest = { deleteCandidate = null },
            title = { Text(stringResource(R.string.interview_scenario_delete_title)) },
            text = { Text(stringResource(R.string.interview_scenario_delete_message, candidate.name)) },
            confirmButton = {
                TextButton(onClick = {
                    viewModel.deleteScenario(candidate.id)
                    deleteCandidate = null
                }) { Text(stringResource(R.string.delete)) }
            },
            dismissButton = {
                TextButton(onClick = { deleteCandidate = null }) { Text(stringResource(R.string.cancel)) }
            },
        )
    }
}

@Composable
private fun ScenarioEditorDialog(
    existing: InterviewScenario?,
    viewModel: InterviewViewModel,
    onDismiss: () -> Unit,
    onSave: (String, String, List<InterviewScenarioPair>) -> Unit,
) {
    val speech = rememberInterviewSpeech(viewModel)
    var name by remember(existing?.id) { mutableStateOf(existing?.name.orEmpty()) }
    var locale by remember(existing?.id) {
        mutableStateOf(existing?.locale ?: LOCALE_VI)
    }
    var pairs by remember(existing?.id) {
        mutableStateOf(
            existing?.pairs?.map { it.question to it.answer }
                ?: listOf("" to ""),
        )
    }
    var error by remember { mutableStateOf(false) }

    fun updatePair(index: Int, question: String, answer: String) {
        pairs = pairs.toMutableList().also { it[index] = question to answer }
    }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = {
            Text(
                stringResource(
                    if (existing == null) R.string.interview_scenario_new_title else R.string.interview_scenario_edit_title,
                ),
            )
        },
        text = {
            Column(
                verticalArrangement = Arrangement.spacedBy(10.dp),
                modifier = Modifier.verticalScroll(rememberScrollState()),
            ) {
                OutlinedTextField(
                    value = name,
                    onValueChange = { name = it.take(60); error = false },
                    label = { Text(stringResource(R.string.interview_scenario_name)) },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                )
                Text(
                    stringResource(R.string.interview_scenario_locale),
                    style = MaterialTheme.typography.labelLarge,
                )
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    FilterChip(
                        selected = locale == LOCALE_VI,
                        onClick = { locale = LOCALE_VI },
                        label = { Text(stringResource(R.string.interview_locale_vi)) },
                    )
                    FilterChip(
                        selected = locale == LOCALE_EN,
                        onClick = { locale = LOCALE_EN },
                        label = { Text(stringResource(R.string.interview_locale_en)) },
                    )
                }
                Text(
                    stringResource(R.string.interview_scenario_pairs),
                    style = MaterialTheme.typography.labelLarge,
                )
                Text(
                    stringResource(R.string.interview_speech_custom_notice),
                    style = MaterialTheme.typography.bodySmall,
                )
                pairs.forEachIndexed { index, (question, answer) ->
                    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            OutlinedTextField(
                                value = question,
                                onValueChange = { updatePair(index, it.take(1_000), answer) },
                                label = { Text(stringResource(R.string.interview_scenario_question)) },
                                modifier = Modifier.weight(1f),
                            )
                            IconButton(onClick = {
                                pairs = pairs.toMutableList().also { it.removeAt(index) }
                            }) {
                                Icon(
                                    Icons.Default.Delete,
                                    contentDescription = stringResource(R.string.interview_scenario_remove_pair),
                                )
                            }
                        }
                        OutlinedTextField(
                            value = answer,
                            onValueChange = { updatePair(index, question, it.take(1_000)) },
                            label = { Text(stringResource(R.string.interview_scenario_answer)) },
                            modifier = Modifier.fillMaxWidth(),
                        )
                        TextButton(
                            onClick = { speech.speak(null, answer.trim(), locale, isAnswer = true) },
                            enabled = answer.isNotBlank(),
                        ) {
                            Text(stringResource(R.string.interview_listen_sample))
                        }
                    }
                }
                InterviewSpeechStatus(speech)
                OutlinedButton(
                    onClick = { pairs = pairs + ("" to "") },
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    Icon(Icons.Default.Add, contentDescription = null)
                    Spacer(Modifier.size(6.dp))
                    Text(stringResource(R.string.interview_scenario_add_pair))
                }
                if (error) {
                    Text(
                        stringResource(R.string.interview_scenario_error),
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.error,
                    )
                }
            }
        },
        confirmButton = {
            TextButton(onClick = {
                val valid = pairs
                    .map { InterviewScenarioPair(it.first.trim(), it.second.trim()) }
                    .filter { it.question.isNotEmpty() && it.answer.isNotEmpty() }
                if (name.isBlank() || valid.isEmpty()) {
                    error = true
                } else {
                    onSave(name, locale, valid)
                }
            }) { Text(stringResource(R.string.save)) }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text(stringResource(R.string.cancel)) }
        },
    )
}
