package com.kidfocus.timer.ui.screens

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.provider.Settings
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.EnterTransition
import androidx.compose.animation.ExitTransition
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.VolumeUp
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.Mic
import androidx.compose.material.icons.filled.Stop
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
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
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.ContextCompat
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import com.kidfocus.timer.R
import com.kidfocus.timer.domain.model.InterviewQuestion
import com.kidfocus.timer.domain.model.InterviewQuestionBank
import com.kidfocus.timer.domain.model.InterviewScenario
import com.kidfocus.timer.domain.model.InterviewScenarioPair
import com.kidfocus.timer.domain.model.InterviewText
import com.kidfocus.timer.domain.model.LOCALE_EN
import com.kidfocus.timer.domain.model.LOCALE_VI
import com.kidfocus.timer.ui.learning.InterviewRecorder
import com.kidfocus.timer.ui.learning.InterviewSpeechPlayback
import com.kidfocus.timer.ui.theme.KidFocusTheme
import com.kidfocus.timer.ui.viewmodel.InterviewViewModel
import java.io.File
import kotlin.random.Random

// Pink palette synchronized with the Learning Hub "Luyện phỏng vấn" tile (c8).
// White text on InterviewPinkStart (#EC407A, 3.87:1) and InterviewPinkEnd (#D81B60, 5.05:1)
// satisfies WCAG AA contrast for large bold text (>= 3:1).
private val InterviewPinkStart = Color(0xFFEC407A)
private val InterviewPinkEnd = Color(0xFFD81B60)
private val InterviewPinkDeep = Color(0xFFC2185B)
private val InterviewPinkSoft = Color(0xFFFCE4EC)
private val InterviewPinkBubble = Color(0xFFFFF5F8)
private val InterviewPinkBorder = Color(0xFFF48FB1)
private val InterviewFriendlyNoticeBg = Color(0xFFFFF8E1)
private val InterviewFriendlyNoticeBorder = Color(0xFFFFCA28)

private val InterviewPrimaryGradient = Brush.linearGradient(
    colors = listOf(InterviewPinkStart, InterviewPinkEnd),
)
private val InterviewDrawGradient = Brush.linearGradient(
    colors = listOf(InterviewPinkEnd, InterviewPinkDeep),
)

internal val INTERVIEW_PRAISE_RES_IDS = listOf(
    R.string.interview_praise_1,
    R.string.interview_praise_2,
    R.string.interview_praise_3,
    R.string.interview_praise_4,
)

/** Maps a 1-based interview difficulty level to kid-friendly star glyphs (e.g. 2 -> "⭐⭐"). */
internal fun interviewLevelStars(level: Int): String = "⭐".repeat(level.coerceAtLeast(1))

/**
 * Picks a valid index in [0, praiseCount) from [randomIndex], avoiding [previousIndex]
 * when more than one praise message is available.
 */
internal fun pickPraiseIndex(
    praiseCount: Int,
    randomIndex: Int,
    previousIndex: Int? = null,
): Int {
    if (praiseCount <= 1) return 0
    val candidate = Math.floorMod(randomIndex, praiseCount)
    return if (previousIndex != null && candidate == previousIndex) {
        (candidate + 1) % praiseCount
    } else {
        candidate
    }
}

@Composable
private fun rememberReducedMotion(): Boolean {
    val context = LocalContext.current
    return remember(context) {
        runCatching {
            Settings.Global.getFloat(
                context.contentResolver,
                Settings.Global.ANIMATOR_DURATION_SCALE,
                1f,
            ) == 0f
        }.getOrDefault(false)
    }
}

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
private fun InterviewSpeechStatus(
    speech: InterviewSpeechPlayback,
    subtle: Boolean = false,
) {
    val colors = KidFocusTheme.colors
    val message = when (speech.status) {
        InterviewSpeechPlayback.Status.Idle -> return
        InterviewSpeechPlayback.Status.Loading -> R.string.interview_speech_loading
        InterviewSpeechPlayback.Status.OfflineVoice -> R.string.interview_speech_offline
        InterviewSpeechPlayback.Status.Unavailable -> R.string.interview_tts_unavailable
    }
    Text(
        text = stringResource(message),
        style = if (subtle) MaterialTheme.typography.labelSmall else MaterialTheme.typography.bodySmall,
        color = if (subtle) colors.onBackground.copy(alpha = 0.55f) else colors.onBackground.copy(alpha = 0.75f),
    )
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
        screen = when (val current = screen) {
            InterviewScreen.Home -> { onBack(); return }
            is InterviewScreen.Question -> InterviewScreen.Picker
            is InterviewScreen.DrawSession -> InterviewScreen.DrawSetup
            is InterviewScreen.Celebration -> current.returnTo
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
                onExit = { screen = InterviewScreen.Celebration(InterviewScreen.Picker) },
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
                                InterviewScreen.Celebration(InterviewScreen.Home)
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
                                InterviewScreen.Celebration(InterviewScreen.Home)
                            }
                        },
                    )
                }
            }
            is InterviewScreen.Celebration -> InterviewCelebration(
                modifier = Modifier.padding(padding),
                onBackHome = { screen = current.returnTo },
            )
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
    data class Celebration(val returnTo: InterviewScreen) : InterviewScreen
}

private enum class PracticeStep {
    LISTEN_QUESTION,
    LISTEN_SAMPLE,
    YOUR_TURN,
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
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        item {
            Row(
                modifier = Modifier.fillMaxWidth().padding(top = 12.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                OwlAvatarBadge(size = 52.dp)
                Text(
                    text = stringResource(R.string.interview_practice_subtitle),
                    style = MaterialTheme.typography.titleMedium,
                    fontWeight = FontWeight.SemiBold,
                    color = colors.onBackground,
                )
            }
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
                    gradient = InterviewPrimaryGradient,
                    onClick = onPickMode,
                )
            }
            item {
                InterviewModeCard(
                    icon = "🎲",
                    title = stringResource(R.string.interview_mode_draw),
                    gradient = InterviewDrawGradient,
                    onClick = onDrawMode,
                )
            }
        }
        if (scenarios.isNotEmpty()) {
            item {
                Text(
                    stringResource(R.string.interview_scenarios_section),
                    style = MaterialTheme.typography.titleMedium,
                    fontWeight = FontWeight.Bold,
                    color = colors.onBackground,
                    modifier = Modifier.padding(top = 8.dp).semantics { heading() },
                )
            }
            items(scenarios, key = { it.id }) { scenario ->
                val flag = if (scenario.locale == LOCALE_EN) "🇬🇧" else "🇻🇳"
                val localeName = stringResource(
                    if (scenario.locale == LOCALE_EN) R.string.interview_locale_en else R.string.interview_locale_vi,
                )
                val pairsCount = stringResource(R.string.interview_scenario_pairs_count, scenario.pairs.size)
                Card(
                    onClick = { onScenario(scenario) },
                    shape = RoundedCornerShape(20.dp),
                    colors = CardDefaults.cardColors(containerColor = colors.surface),
                    border = BorderStroke(1.5.dp, InterviewPinkBorder.copy(alpha = 0.6f)),
                    modifier = Modifier.fillMaxWidth().heightIn(min = 72.dp),
                ) {
                    Row(
                        Modifier.padding(16.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(14.dp),
                    ) {
                        Text("📋", fontSize = 30.sp)
                        Column(Modifier.weight(1f)) {
                            Text(
                                scenario.name,
                                style = MaterialTheme.typography.titleMedium,
                                fontWeight = FontWeight.Bold,
                                color = colors.onSurface,
                            )
                            Text(
                                "$pairsCount · $flag",
                                style = MaterialTheme.typography.bodyMedium,
                                color = colors.onSurface.copy(alpha = 0.72f),
                                modifier = Modifier.semantics {
                                    contentDescription = "$pairsCount, $localeName"
                                },
                            )
                        }
                    }
                }
            }
        }
        item { Spacer(Modifier.height(24.dp)) }
    }
}

@Composable
private fun InterviewModeCard(
    icon: String,
    title: String,
    gradient: Brush,
    onClick: () -> Unit,
) {
    Surface(
        onClick = onClick,
        shape = RoundedCornerShape(24.dp),
        color = Color.Transparent,
        shadowElevation = 4.dp,
        modifier = Modifier.fillMaxWidth().heightIn(min = 96.dp),
    ) {
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .background(gradient)
                .padding(horizontal = 22.dp, vertical = 22.dp),
        ) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(18.dp),
            ) {
                Text(icon, fontSize = 44.sp)
                Text(
                    text = title,
                    style = MaterialTheme.typography.headlineSmall,
                    fontWeight = FontWeight.Bold,
                    color = Color.White,
                )
            }
        }
    }
}

@Composable
private fun OwlAvatarBadge(
    modifier: Modifier = Modifier,
    size: androidx.compose.ui.unit.Dp = 68.dp,
    mood: OwlMood = OwlMood.HAPPY,
    reducedMotion: Boolean = false,
) {
    ExpressiveOwlMascot(
        mood = mood,
        reducedMotion = reducedMotion,
        size = size,
        modifier = modifier,
    )
}

@Composable
private fun InterviewPrimaryButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
) {
    Button(
        onClick = onClick,
        enabled = enabled,
        shape = RoundedCornerShape(20.dp),
        contentPadding = PaddingValues(0.dp),
        colors = ButtonDefaults.buttonColors(
            containerColor = Color.Transparent,
            contentColor = Color.White,
            disabledContainerColor = InterviewPinkSoft,
            disabledContentColor = InterviewPinkEnd.copy(alpha = 0.5f),
        ),
        modifier = modifier.fillMaxWidth().heightIn(min = 56.dp),
    ) {
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = 56.dp)
                .background(
                    brush = if (enabled) InterviewPrimaryGradient else Brush.linearGradient(
                        listOf(InterviewPinkSoft, InterviewPinkSoft),
                    ),
                    shape = RoundedCornerShape(20.dp),
                )
                .padding(horizontal = 20.dp, vertical = 14.dp),
            contentAlignment = Alignment.Center,
        ) {
            Text(
                text = text,
                style = MaterialTheme.typography.titleMedium,
                fontWeight = FontWeight.Bold,
                textAlign = TextAlign.Center,
            )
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
        verticalArrangement = Arrangement.spacedBy(12.dp),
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
        itemsIndexed(questions, key = { _, it -> it.id }) { index, question ->
            val text = question.text(locale)
            val levelDesc = stringResource(R.string.interview_level_label, question.level)
            val pastel = interviewPastelTheme(index)
            val topicIcon = interviewTopicIcon(text.question, question.level)
            Card(
                onClick = { onQuestion(question) },
                shape = RoundedCornerShape(22.dp),
                colors = CardDefaults.cardColors(containerColor = pastel.container),
                border = BorderStroke(1.5.dp, pastel.border),
                elevation = CardDefaults.cardElevation(defaultElevation = 2.dp),
                modifier = Modifier.fillMaxWidth().heightIn(min = 76.dp),
            ) {
                Row(
                    Modifier.padding(16.dp),
                    horizontalArrangement = Arrangement.spacedBy(14.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Box(
                        modifier = Modifier
                            .size(48.dp)
                            .clip(CircleShape)
                            .background(pastel.badgeBg)
                            .border(1.5.dp, pastel.border, CircleShape),
                        contentAlignment = Alignment.Center,
                    ) {
                        Text(topicIcon, fontSize = 24.sp)
                    }
                    Column(
                        modifier = Modifier.weight(1f),
                        verticalArrangement = Arrangement.spacedBy(6.dp),
                    ) {
                        Surface(
                            shape = RoundedCornerShape(10.dp),
                            color = pastel.badgeBg,
                            modifier = Modifier.semantics { contentDescription = levelDesc },
                        ) {
                            Text(
                                text = interviewLevelStars(question.level),
                                style = MaterialTheme.typography.labelMedium,
                                color = pastel.accent,
                                modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp),
                            )
                        }
                        Text(
                            text = text.question,
                            style = MaterialTheme.typography.titleMedium,
                            fontWeight = FontWeight.SemiBold,
                            color = colors.onSurface,
                        )
                    }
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
    val allDesc = stringResource(R.string.interview_filter_all_levels_desc)
    val viDesc = stringResource(R.string.interview_locale_vi)
    val enDesc = stringResource(R.string.interview_locale_en)

    val chipColors = FilterChipDefaults.filterChipColors(
        selectedContainerColor = InterviewPinkEnd,
        selectedLabelColor = Color.White,
        containerColor = KidFocusTheme.colors.surface,
        labelColor = KidFocusTheme.colors.onSurface,
    )

    FlowRow(
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
        modifier = modifier,
    ) {
        FilterChip(
            selected = levelFilter == null,
            onClick = { viewModel.setLevel(null) },
            colors = chipColors,
            modifier = Modifier.heightIn(min = 48.dp).semantics { contentDescription = allDesc },
            label = {
                Text(
                    "✨ " + stringResource(R.string.interview_filter_all_levels),
                    style = MaterialTheme.typography.titleSmall,
                    fontWeight = FontWeight.Bold,
                )
            },
        )
        levels.forEach { level ->
            val levelDesc = stringResource(R.string.interview_level_label, level)
            FilterChip(
                selected = levelFilter == level,
                onClick = { viewModel.setLevel(if (levelFilter == level) null else level) },
                colors = chipColors,
                modifier = Modifier.heightIn(min = 48.dp).semantics { contentDescription = levelDesc },
                label = {
                    Text(
                        interviewLevelStars(level),
                        style = MaterialTheme.typography.titleSmall,
                    )
                },
            )
        }
        FilterChip(
            selected = locale != LOCALE_EN,
            onClick = { viewModel.setLocale(LOCALE_VI) },
            colors = chipColors,
            modifier = Modifier.heightIn(min = 48.dp).semantics { contentDescription = viDesc },
            label = { Text("🇻🇳", fontSize = 22.sp) },
        )
        FilterChip(
            selected = locale == LOCALE_EN,
            onClick = { viewModel.setLocale(LOCALE_EN) },
            colors = chipColors,
            modifier = Modifier.heightIn(min = 48.dp).semantics { contentDescription = enDesc },
            label = { Text("🇬🇧", fontSize = 22.sp) },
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
    var count by remember { mutableIntStateOf(InterviewQuestionBank.MAX_DRAW) }
    Column(
        modifier = modifier.fillMaxSize().padding(24.dp).verticalScroll(rememberScrollState()),
        verticalArrangement = Arrangement.spacedBy(20.dp),
    ) {
        Text(
            text = "🎲 " + stringResource(R.string.interview_mode_draw),
            style = MaterialTheme.typography.headlineSmall,
            fontWeight = FontWeight.Bold,
            color = colors.onBackground,
            modifier = Modifier.semantics { heading() },
        )
        InterviewFilters(viewModel)
        Text(
            stringResource(R.string.interview_draw_count),
            style = MaterialTheme.typography.titleMedium,
            fontWeight = FontWeight.Bold,
            color = colors.onBackground,
        )
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(16.dp, Alignment.CenterHorizontally),
        ) {
            (1..InterviewQuestionBank.MAX_DRAW).forEach { value ->
                val isSelected = count == value
                val countDesc = stringResource(R.string.interview_scenario_pairs_count, value)
                Surface(
                    onClick = { count = value },
                    shape = CircleShape,
                    color = if (isSelected) InterviewPinkEnd else colors.surface,
                    border = if (isSelected) null else BorderStroke(2.dp, InterviewPinkBorder),
                    shadowElevation = if (isSelected) 4.dp else 0.dp,
                    modifier = Modifier
                        .size(68.dp)
                        .semantics {
                            contentDescription = countDesc
                            selected = isSelected
                        },
                ) {
                    Box(contentAlignment = Alignment.Center) {
                        Text(
                            text = value.toString(),
                            style = MaterialTheme.typography.headlineSmall,
                            fontWeight = FontWeight.Bold,
                            color = if (isSelected) Color.White else colors.onSurface,
                        )
                    }
                }
            }
        }
        Spacer(Modifier.height(4.dp))
        InterviewPrimaryButton(
            text = "🎲 " + stringResource(R.string.interview_draw_start),
            onClick = { onStart(count) },
            enabled = questions.isNotEmpty(),
        )
        OutlinedButton(
            onClick = onExit,
            shape = RoundedCornerShape(20.dp),
            border = BorderStroke(1.5.dp, InterviewPinkBorder),
            modifier = Modifier.fillMaxWidth().heightIn(min = 56.dp),
        ) {
            Text(
                stringResource(R.string.back),
                style = MaterialTheme.typography.titleMedium,
                color = colors.onBackground,
            )
        }
    }
}

/**
 * Shared practice card for flow 1 (picked question), flow 2 (drawn question) and flow 3
 * (parent scenario pair): Owl reads the question automatically once, the sample answer can be
 * heard, then "Đến lượt con" hides the sample and the child records / plays back / retries.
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

@Composable
private fun PracticeStepIndicator(
    currentStep: PracticeStep,
    enabled: Boolean,
    onSelectStep: (PracticeStep) -> Unit,
) {
    val steps = listOf(
        Triple(PracticeStep.LISTEN_QUESTION, "👂", stringResource(R.string.interview_listen_question)),
        Triple(PracticeStep.LISTEN_SAMPLE, "🦉", stringResource(R.string.interview_owl_sample)),
        Triple(PracticeStep.YOUR_TURN, "🎤", stringResource(R.string.interview_your_turn)),
    )
    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.Center,
    ) {
        steps.forEachIndexed { idx, (step, emoji, label) ->
            val isActive = step == currentStep
            val isPassed = step.ordinal < currentStep.ordinal
            val stepDesc = stringResource(R.string.interview_step_desc, idx + 1, label)
            Surface(
                shape = CircleShape,
                color = when {
                    isActive -> InterviewPinkEnd
                    isPassed -> InterviewPinkSoft
                    else -> KidFocusTheme.colors.surface
                },
                border = BorderStroke(
                    width = if (isActive) 0.dp else 1.5.dp,
                    color = if (isActive) Color.Transparent else InterviewPinkBorder,
                ),
                shadowElevation = if (isActive) 4.dp else 0.dp,
                modifier = Modifier
                    .size(48.dp)
                    .clip(CircleShape)
                    .clickable(enabled = enabled, role = Role.Tab) { onSelectStep(step) }
                    .semantics {
                        contentDescription = stepDesc
                        selected = isActive
                    },
            ) {
                Box(contentAlignment = Alignment.Center) {
                    Text(emoji, fontSize = if (isActive) 22.sp else 18.sp)
                }
            }
            if (idx < steps.lastIndex) {
                Box(
                    modifier = Modifier
                        .width(32.dp)
                        .height(3.dp)
                        .background(
                            if (step.ordinal < currentStep.ordinal) InterviewPinkEnd else InterviewPinkSoft,
                            RoundedCornerShape(2.dp),
                        ),
                )
            }
        }
    }
}

@Composable
private fun RoundMicButton(
    isRecording: Boolean,
    reducedMotion: Boolean,
    onClick: () -> Unit,
) {
    val label = stringResource(
        if (isRecording) R.string.interview_stop_recording else R.string.interview_tap_to_record,
    )
    val pulseScale = if (isRecording && !reducedMotion) {
        val transition = rememberInfiniteTransition(label = "micPulse")
        val value by transition.animateFloat(
            initialValue = 1.0f,
            targetValue = 1.22f,
            animationSpec = infiniteRepeatable(
                animation = tween(durationMillis = 750, easing = FastOutSlowInEasing),
                repeatMode = RepeatMode.Reverse,
            ),
            label = "micPulseScale",
        )
        value
    } else if (isRecording) {
        1.12f
    } else {
        1.0f
    }

    Column(
        modifier = Modifier.fillMaxWidth(),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Box(
            modifier = Modifier.size(148.dp),
            contentAlignment = Alignment.Center,
        ) {
            if (isRecording) {
                Box(
                    modifier = Modifier
                        .size(120.dp)
                        .scale(pulseScale)
                        .clip(CircleShape)
                        .background(InterviewPinkStart.copy(alpha = 0.25f)),
                )
            }
            Surface(
                onClick = onClick,
                shape = CircleShape,
                color = Color.Transparent,
                shadowElevation = 6.dp,
                modifier = Modifier
                    .size(120.dp)
                    .semantics { contentDescription = label },
            ) {
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .background(
                            brush = if (isRecording) InterviewDrawGradient else InterviewPrimaryGradient,
                            shape = CircleShape,
                        ),
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(
                        imageVector = if (isRecording) Icons.Default.Stop else Icons.Default.Mic,
                        contentDescription = null,
                        tint = Color.White,
                        modifier = Modifier.size(52.dp),
                    )
                }
            }
        }
        Text(
            text = label,
            style = MaterialTheme.typography.titleMedium,
            fontWeight = FontWeight.Bold,
            color = if (isRecording) InterviewPinkEnd else KidFocusTheme.colors.onBackground,
        )
    }
}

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
    val reducedMotion = rememberReducedMotion()
    val speech = rememberInterviewSpeech(viewModel)
    val recorder = remember(context) { InterviewRecorder(context) }
    var step by remember { mutableStateOf(PracticeStep.LISTEN_QUESTION) }
    var hintShown by remember { mutableStateOf(false) }
    var isRecording by remember { mutableStateOf(false) }
    var recordedFile by remember { mutableStateOf<File?>(null) }
    var micError by remember { mutableStateOf(false) }
    var praiseIndex by remember { mutableIntStateOf(0) }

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

    // Automatically read the question once when opening each question (never on recomposition).
    LaunchedEffect(questionId, question.question, locale) {
        listen(false)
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
            val file = recorder.stopRecording()
            recordedFile = file
            isRecording = false
            micError = file == null
            if (file != null) {
                praiseIndex = pickPraiseIndex(
                    praiseCount = INTERVIEW_PRAISE_RES_IDS.size,
                    randomIndex = Random.nextInt(INTERVIEW_PRAISE_RES_IDS.size),
                    previousIndex = praiseIndex,
                )
            }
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

    val owlMood = when {
        isRecording -> OwlMood.LISTENING
        recordedFile != null && !isRecording -> OwlMood.CHEERING
        step == PracticeStep.LISTEN_QUESTION || step == PracticeStep.LISTEN_SAMPLE -> OwlMood.SPEAKING
        else -> OwlMood.THINKING
    }

    PlayRewardChimeEffect(triggerKey = recordedFile?.absolutePath)

    Box(modifier = modifier.fillMaxSize()) {
        Column(
            modifier = Modifier.fillMaxSize().padding(horizontal = 20.dp, vertical = 14.dp).verticalScroll(rememberScrollState()),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
        Text(
            text = title,
            style = MaterialTheme.typography.titleMedium,
            fontWeight = FontWeight.SemiBold,
            color = colors.onBackground.copy(alpha = 0.8f),
        )

        PracticeStepIndicator(
            currentStep = step,
            enabled = !isRecording,
            onSelectStep = { target ->
                step = target
                when (target) {
                    PracticeStep.LISTEN_QUESTION -> listen(false)
                    PracticeStep.LISTEN_SAMPLE -> listen(true)
                    PracticeStep.YOUR_TURN -> {
                        hintShown = false
                        speech.stop()
                    }
                }
            },
        )

        // Owl mascot + speech bubble containing the question
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.Top,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            OwlAvatarBadge(size = 76.dp, mood = owlMood, reducedMotion = reducedMotion)
            Card(
                shape = RoundedCornerShape(
                    topStart = 6.dp,
                    topEnd = 22.dp,
                    bottomEnd = 22.dp,
                    bottomStart = 22.dp,
                ),
                colors = CardDefaults.cardColors(containerColor = InterviewPinkBubble),
                border = BorderStroke(1.5.dp, InterviewPinkBorder),
                modifier = Modifier.weight(1f),
            ) {
                Row(
                    modifier = Modifier.padding(16.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    Text(
                        text = question.question,
                        style = MaterialTheme.typography.headlineSmall,
                        fontWeight = FontWeight.Bold,
                        color = colors.onSurface,
                        modifier = Modifier.weight(1f),
                    )
                    if (step != PracticeStep.LISTEN_QUESTION) {
                        IconButton(
                            onClick = { listen(false) },
                            enabled = !isRecording,
                            modifier = Modifier.size(48.dp),
                        ) {
                            Icon(
                                imageVector = Icons.AutoMirrored.Filled.VolumeUp,
                                contentDescription = stringResource(R.string.interview_listen_question),
                                tint = InterviewPinkEnd,
                            )
                        }
                    }
                }
            }
        }

        // Step-driven actions: one prominent primary button at a time
        when (step) {
            PracticeStep.LISTEN_QUESTION -> {
                InterviewPrimaryButton(
                    text = "👂 " + stringResource(R.string.interview_listen_question),
                    onClick = { listen(false) },
                )
                OutlinedButton(
                    onClick = {
                        step = PracticeStep.LISTEN_SAMPLE
                        listen(true)
                    },
                    shape = RoundedCornerShape(20.dp),
                    border = BorderStroke(1.5.dp, InterviewPinkBorder),
                    modifier = Modifier.fillMaxWidth().heightIn(min = 56.dp),
                ) {
                    Text(
                        text = "🦉 " + stringResource(R.string.interview_owl_sample),
                        style = MaterialTheme.typography.titleMedium,
                        fontWeight = FontWeight.Bold,
                        color = InterviewPinkEnd,
                    )
                }
            }

            PracticeStep.LISTEN_SAMPLE -> {
                InterviewPrimaryButton(
                    text = "🎤 " + stringResource(R.string.interview_your_turn),
                    onClick = {
                        step = PracticeStep.YOUR_TURN
                        hintShown = false
                        speech.stop()
                    },
                )
                OutlinedButton(
                    onClick = { listen(true) },
                    shape = RoundedCornerShape(20.dp),
                    border = BorderStroke(1.5.dp, InterviewPinkBorder),
                    modifier = Modifier.fillMaxWidth().heightIn(min = 56.dp),
                ) {
                    Text(
                        text = "🦉 " + stringResource(R.string.interview_owl_sample),
                        style = MaterialTheme.typography.titleMedium,
                        fontWeight = FontWeight.Bold,
                        color = InterviewPinkEnd,
                    )
                }
            }

            PracticeStep.YOUR_TURN -> {
                Text(
                    text = stringResource(R.string.interview_sample_hidden),
                    style = MaterialTheme.typography.titleMedium,
                    color = colors.onBackground.copy(alpha = 0.85f),
                    textAlign = TextAlign.Center,
                    modifier = Modifier.fillMaxWidth(),
                )

                RoundMicButton(
                    isRecording = isRecording,
                    reducedMotion = reducedMotion,
                    onClick = ::toggleRecording,
                )

                if (micError) {
                    Surface(
                        shape = RoundedCornerShape(16.dp),
                        color = InterviewFriendlyNoticeBg,
                        border = BorderStroke(1.dp, InterviewFriendlyNoticeBorder),
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Text(
                            text = stringResource(
                                if (hasMicPermission(context)) R.string.interview_mic_error else R.string.interview_mic_needed,
                            ),
                            style = MaterialTheme.typography.bodyLarge,
                            color = colors.onSurface,
                            textAlign = TextAlign.Center,
                            modifier = Modifier.padding(14.dp),
                        )
                    }
                }

                AnimatedVisibility(
                    visible = recordedFile != null && !isRecording,
                    enter = if (reducedMotion) {
                        EnterTransition.None
                    } else {
                        fadeIn(tween(260)) + scaleIn(initialScale = 0.9f, animationSpec = tween(260))
                    },
                    exit = if (reducedMotion) ExitTransition.None else fadeOut(tween(150)),
                ) {
                    Surface(
                        shape = RoundedCornerShape(18.dp),
                        color = InterviewPinkSoft,
                        border = BorderStroke(1.5.dp, InterviewPinkBorder),
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Text(
                            text = stringResource(INTERVIEW_PRAISE_RES_IDS[praiseIndex]),
                            style = MaterialTheme.typography.titleLarge,
                            fontWeight = FontWeight.Bold,
                            color = InterviewPinkDeep,
                            textAlign = TextAlign.Center,
                            modifier = Modifier.padding(horizontal = 16.dp, vertical = 12.dp),
                        )
                    }
                }

                if (recordedFile != null && !isRecording) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        Button(
                            onClick = {
                                speech.stop()
                                recordedFile?.let { recorder.play(it) }
                            },
                            shape = RoundedCornerShape(18.dp),
                            colors = ButtonDefaults.buttonColors(
                                containerColor = InterviewPinkEnd,
                                contentColor = Color.White,
                            ),
                            modifier = Modifier.weight(1f).heightIn(min = 56.dp),
                        ) {
                            Text(
                                text = "🔊 " + stringResource(R.string.interview_play_my_answer),
                                style = MaterialTheme.typography.titleMedium,
                                fontWeight = FontWeight.Bold,
                            )
                        }
                        OutlinedButton(
                            onClick = ::retry,
                            shape = RoundedCornerShape(18.dp),
                            border = BorderStroke(1.5.dp, InterviewPinkBorder),
                            modifier = Modifier.weight(1f).heightIn(min = 56.dp),
                        ) {
                            Text(
                                text = "🔁 " + stringResource(R.string.interview_retry),
                                style = MaterialTheme.typography.titleMedium,
                                fontWeight = FontWeight.Bold,
                                color = InterviewPinkEnd,
                            )
                        }
                    }
                }

                if (!hintShown) {
                    OutlinedButton(
                        onClick = { hintShown = true; listen(true) },
                        enabled = !isRecording,
                        shape = RoundedCornerShape(18.dp),
                        border = BorderStroke(1.dp, InterviewPinkBorder.copy(alpha = 0.7f)),
                        modifier = Modifier.fillMaxWidth().heightIn(min = 56.dp),
                    ) {
                        Text(
                            text = "💡 " + stringResource(R.string.interview_hint),
                            style = MaterialTheme.typography.titleMedium,
                            color = colors.onBackground,
                        )
                    }
                } else {
                    Card(
                        shape = RoundedCornerShape(16.dp),
                        colors = CardDefaults.cardColors(containerColor = InterviewPinkSoft.copy(alpha = 0.7f)),
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            Text(
                                stringResource(R.string.interview_hint_shown),
                                style = MaterialTheme.typography.labelLarge,
                                fontWeight = FontWeight.Bold,
                                color = InterviewPinkDeep,
                            )
                            Text(
                                question.answer,
                                style = MaterialTheme.typography.bodyLarge,
                                color = colors.onSurface,
                            )
                        }
                    }
                }
            }
        }

        Spacer(Modifier.height(4.dp))
        if (step == PracticeStep.YOUR_TURN && recordedFile != null && !isRecording) {
            InterviewPrimaryButton(
                text = stringResource(if (showNext) R.string.interview_next else R.string.interview_finish),
                onClick = onExit,
            )
        } else {
            OutlinedButton(
                onClick = onExit,
                enabled = !isRecording,
                shape = RoundedCornerShape(20.dp),
                border = BorderStroke(1.5.dp, InterviewPinkBorder),
                modifier = Modifier.fillMaxWidth().heightIn(min = 56.dp),
            ) {
                Text(
                    text = stringResource(if (showNext) R.string.interview_next else R.string.interview_finish),
                    style = MaterialTheme.typography.titleMedium,
                    fontWeight = FontWeight.Bold,
                    color = colors.onBackground,
                )
            }
        }

        // Discreet parent/technical status footer
        Column(
            modifier = Modifier.fillMaxWidth().padding(top = 4.dp, bottom = 12.dp),
            verticalArrangement = Arrangement.spacedBy(4.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            InterviewSpeechStatus(speech, subtle = true)
            Text(
                text = stringResource(R.string.interview_recording_note),
                style = MaterialTheme.typography.labelSmall,
                color = colors.onBackground.copy(alpha = 0.55f),
                textAlign = TextAlign.Center,
            )
        }
        }
        InterviewConfettiOverlay(
            active = recordedFile != null && !isRecording,
            reducedMotion = reducedMotion,
        )
    }
}

@Composable
private fun InterviewCelebration(
    modifier: Modifier,
    onBackHome: () -> Unit,
) {
    val colors = KidFocusTheme.colors
    val reducedMotion = rememberReducedMotion()
    var visible by remember { mutableStateOf(reducedMotion) }
    LaunchedEffect(Unit) { visible = true }

    PlayRewardChimeEffect(triggerKey = "interview-celebration")

    Box(modifier = modifier.fillMaxSize()) {
        InterviewConfettiOverlay(active = true, reducedMotion = reducedMotion)
        Column(
            modifier = Modifier.fillMaxSize().padding(28.dp),
            verticalArrangement = Arrangement.Center,
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            AnimatedVisibility(
                visible = visible,
                enter = if (reducedMotion) {
                    EnterTransition.None
                } else {
                    fadeIn(tween(320)) + scaleIn(initialScale = 0.85f, animationSpec = tween(320))
                },
            ) {
                Column(
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(16.dp),
                ) {
                    Text("🎉 ⭐ 🎉", fontSize = 36.sp)
                    OwlAvatarBadge(size = 132.dp, mood = OwlMood.CHEERING, reducedMotion = reducedMotion)
                    Text(
                        text = stringResource(R.string.interview_celebration_title),
                        style = MaterialTheme.typography.headlineMedium,
                        fontWeight = FontWeight.Bold,
                        color = InterviewPinkDeep,
                        textAlign = TextAlign.Center,
                    )
                    Text(
                        text = stringResource(R.string.interview_celebration_subtitle),
                        style = MaterialTheme.typography.titleMedium,
                        color = colors.onBackground.copy(alpha = 0.85f),
                        textAlign = TextAlign.Center,
                    )
                    Spacer(Modifier.height(12.dp))
                    InterviewPrimaryButton(
                        text = stringResource(R.string.interview_celebration_back),
                        onClick = onBackHome,
                    )
                }
            }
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
