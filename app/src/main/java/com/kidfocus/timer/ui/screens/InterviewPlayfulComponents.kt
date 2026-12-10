package com.kidfocus.timer.ui.screens

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.kidfocus.timer.R
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.sin

internal enum class OwlMood {
    HAPPY,
    SPEAKING,
    LISTENING,
    THINKING,
    CHEERING,
}

@Immutable
internal data class PastelCardTheme(
    val container: Color,
    val border: Color,
    val badgeBg: Color,
    val accent: Color,
)

internal val InterviewPastelThemes: List<PastelCardTheme> = listOf(
    // Soft Peach Blossom
    PastelCardTheme(
        container = Color(0xFFFFF3E8),
        border = Color(0xFFFFB78A),
        badgeBg = Color(0xFFFFDFC4),
        accent = Color(0xFFE65100),
    ),
    // Sky Cloud
    PastelCardTheme(
        container = Color(0xFFEBF7FF),
        border = Color(0xFF81D4FA),
        badgeBg = Color(0xFFCBEFFF),
        accent = Color(0xFF0277BD),
    ),
    // Mint Leaf
    PastelCardTheme(
        container = Color(0xFFECFAF2),
        border = Color(0xFF80CBC4),
        badgeBg = Color(0xFFC8F3DE),
        accent = Color(0xFF00695C),
    ),
    // Buttercup Sun
    PastelCardTheme(
        container = Color(0xFFFFFBE6),
        border = Color(0xFFFFD54F),
        badgeBg = Color(0xFFFFF0B3),
        accent = Color(0xFFF57F17),
    ),
    // Lavender Dream
    PastelCardTheme(
        container = Color(0xFFF5EEFF),
        border = Color(0xFFCE93D8),
        badgeBg = Color(0xFFE5D1FF),
        accent = Color(0xFF6A1B9A),
    ),
)

internal fun interviewPastelTheme(index: Int): PastelCardTheme {
    val safeIndex = Math.floorMod(index, InterviewPastelThemes.size)
    return InterviewPastelThemes[safeIndex]
}

/**
 * Picks a playful topic icon from question keywords (Vietnamese & English),
 * falling back to a cheerful level-based icon so every card feels lively.
 */
internal fun interviewTopicIcon(questionText: String, level: Int): String {
    val q = questionText.lowercase()
    return when {
        listOf("nói dối", "thật", "lỗi", "honest", "lie", "truth", "mistake", "sorry").any { it in q } -> "💖"
        listOf("gia đình", "bố", "mẹ", "family", "mom", "dad", "parent", "nhà", "home").any { it in q } -> "🏠"
        listOf("học", "lớp", "trường", "sách", "school", "class", "study", "book", "teacher", "cô", "thầy").any { it in q } -> "📚"
        listOf("bạn", "friend", "chia sẻ", "share", "giúp", "help").any { it in q } -> "🤝"
        listOf("thích", "mơ", "ước", "tương lai", "dream", "wish", "favorite", "hobby", "vẽ", "nhạc").any { it in q } -> "🌈"
        listOf("con vật", "chó", "mèo", "cây", "animal", "pet", "dog", "cat", "nature").any { it in q } -> "🐾"
        listOf("chọn", "khó", "dễ", "thử thách", "choose", "hard", "brave", "try").any { it in q } -> "🚀"
        else -> when (level) {
            1 -> "🌱"
            2 -> "🌼"
            3 -> "🎈"
            4 -> "🌟"
            else -> "🏆"
        }
    }
}

/**
 * Custom vector-drawn Owl mascot with animated expressions so kids feel like
 * they are chatting with a friendly storybook companion.
 */
@Composable
internal fun ExpressiveOwlMascot(
    mood: OwlMood,
    reducedMotion: Boolean = false,
    size: Dp = 76.dp,
    modifier: Modifier = Modifier,
) {
    val avatarDesc = stringResource(R.string.interview_owl_avatar_desc)
    val transition = rememberInfiniteTransition(label = "owlMascot")

    val bobFraction = if (reducedMotion) {
        0f
    } else {
        transition.animateFloat(
            initialValue = 0f,
            targetValue = 1f,
            animationSpec = infiniteRepeatable(
                animation = tween(
                    durationMillis = if (mood == OwlMood.CHEERING) 550 else 1500,
                    easing = FastOutSlowInEasing,
                ),
                repeatMode = RepeatMode.Reverse,
            ),
            label = "owlBob",
        ).value
    }

    val talkFraction = if (reducedMotion || mood != OwlMood.SPEAKING) {
        0f
    } else {
        transition.animateFloat(
            initialValue = 0f,
            targetValue = 1f,
            animationSpec = infiniteRepeatable(
                animation = tween(durationMillis = 260, easing = FastOutSlowInEasing),
                repeatMode = RepeatMode.Reverse,
            ),
            label = "owlTalk",
        ).value
    }

    val waveFraction = if (reducedMotion) {
        0.5f
    } else {
        transition.animateFloat(
            initialValue = 0f,
            targetValue = 1f,
            animationSpec = infiniteRepeatable(
                animation = tween(durationMillis = 900, easing = LinearEasing),
                repeatMode = RepeatMode.Restart,
            ),
            label = "owlWave",
        ).value
    }

    Canvas(
        modifier = modifier
            .size(size)
            .semantics { contentDescription = avatarDesc },
    ) {
        val w = this.size.width
        val h = this.size.height
        val cx = w * 0.5f
        val bobOffset = when (mood) {
            OwlMood.CHEERING -> -h * 0.06f * bobFraction
            else -> -h * 0.025f * bobFraction
        }
        val cy = h * 0.54f + bobOffset

        // Soft warm aura circle behind Owl
        val auraColor = when (mood) {
            OwlMood.CHEERING -> Color(0xFFFFF3C4)
            OwlMood.LISTENING -> Color(0xFFE1F5FE)
            OwlMood.THINKING -> Color(0xFFF3E5F5)
            else -> Color(0xFFFCE4EC)
        }
        drawCircle(
            color = auraColor,
            radius = w * 0.46f,
            center = Offset(cx, h * 0.52f),
        )

        // Listening sound waves around Owl
        if (mood == OwlMood.LISTENING) {
            val waveAlpha = (1f - waveFraction).coerceIn(0.15f, 0.7f)
            val waveRadius = w * (0.40f + 0.09f * waveFraction)
            drawCircle(
                color = Color(0xFF29B6F6).copy(alpha = waveAlpha),
                radius = waveRadius,
                center = Offset(cx, h * 0.52f),
                style = Stroke(width = w * 0.025f),
            )
        }

        // Little orange feet
        val footY = cy + h * 0.30f
        drawOval(
            color = Color(0xFFFFA726),
            topLeft = Offset(cx - w * 0.16f, footY),
            size = Size(w * 0.11f, h * 0.07f),
        )
        drawOval(
            color = Color(0xFFFFA726),
            topLeft = Offset(cx + w * 0.05f, footY),
            size = Size(w * 0.11f, h * 0.07f),
        )

        // Animated wings (raised when cheering, waving gently when happy)
        val wingColor = Color(0xFF7E57C2)
        val leftWingAngle = when (mood) {
            OwlMood.CHEERING -> 38f + 16f * bobFraction
            OwlMood.HAPPY -> 10f + 14f * bobFraction
            OwlMood.LISTENING -> 24f
            else -> 12f
        }
        val rightWingAngle = when (mood) {
            OwlMood.CHEERING -> -38f - 16f * bobFraction
            OwlMood.SPEAKING -> -18f - 10f * talkFraction
            else -> -12f
        }
        rotate(degrees = leftWingAngle, pivot = Offset(cx - w * 0.28f, cy + h * 0.04f)) {
            drawOval(
                color = wingColor,
                topLeft = Offset(cx - w * 0.40f, cy - h * 0.04f),
                size = Size(w * 0.18f, h * 0.28f),
            )
        }
        rotate(degrees = rightWingAngle, pivot = Offset(cx + w * 0.28f, cy + h * 0.04f)) {
            drawOval(
                color = wingColor,
                topLeft = Offset(cx + w * 0.22f, cy - h * 0.04f),
                size = Size(w * 0.18f, h * 0.28f),
            )
        }

        // Fluffy ear tufts
        val bodyColor = Color(0xFF9575CD)
        val leftEar = Path().apply {
            moveTo(cx - w * 0.26f, cy - h * 0.22f)
            lineTo(cx - w * 0.31f, cy - h * (if (mood == OwlMood.LISTENING) 0.41f else 0.36f))
            lineTo(cx - w * 0.11f, cy - h * 0.28f)
            close()
        }
        val rightEar = Path().apply {
            moveTo(cx + w * 0.26f, cy - h * 0.22f)
            lineTo(cx + w * 0.31f, cy - h * (if (mood == OwlMood.LISTENING) 0.41f else 0.36f))
            lineTo(cx + w * 0.11f, cy - h * 0.28f)
            close()
        }
        drawPath(leftEar, color = wingColor)
        drawPath(rightEar, color = wingColor)

        // Plump Owl body
        drawOval(
            color = bodyColor,
            topLeft = Offset(cx - w * 0.32f, cy - h * 0.31f),
            size = Size(w * 0.64f, h * 0.64f),
        )

        // Warm cream belly
        drawOval(
            color = Color(0xFFFFF8E1),
            topLeft = Offset(cx - w * 0.21f, cy - h * 0.01f),
            size = Size(w * 0.42f, h * 0.31f),
        )

        // Belly feather scallops
        val scallopColor = Color(0xFFE1BEE7)
        for (i in -1..1) {
            drawArc(
                color = scallopColor,
                startAngle = 15f,
                sweepAngle = 150f,
                useCenter = false,
                topLeft = Offset(cx + i * w * 0.10f - w * 0.045f, cy + h * 0.10f),
                size = Size(w * 0.09f, h * 0.06f),
                style = Stroke(width = w * 0.02f, cap = StrokeCap.Round),
            )
        }

        // Large bright eye discs
        val eyeY = cy - h * 0.09f
        val leftEyeX = cx - w * 0.13f
        val rightEyeX = cx + w * 0.13f
        val eyeRadius = w * 0.13f
        drawCircle(color = Color.White, radius = eyeRadius, center = Offset(leftEyeX, eyeY))
        drawCircle(color = Color.White, radius = eyeRadius, center = Offset(rightEyeX, eyeY))

        // Eyes by mood
        if (mood == OwlMood.CHEERING) {
            // Happy ^ ^ curved eyes
            val stroke = Stroke(width = w * 0.036f, cap = StrokeCap.Round)
            drawArc(
                color = Color(0xFF311B92),
                startAngle = 200f,
                sweepAngle = 140f,
                useCenter = false,
                topLeft = Offset(leftEyeX - eyeRadius * 0.55f, eyeY - eyeRadius * 0.35f),
                size = Size(eyeRadius * 1.1f, eyeRadius * 0.9f),
                style = stroke,
            )
            drawArc(
                color = Color(0xFF311B92),
                startAngle = 200f,
                sweepAngle = 140f,
                useCenter = false,
                topLeft = Offset(rightEyeX - eyeRadius * 0.55f, eyeY - eyeRadius * 0.35f),
                size = Size(eyeRadius * 1.1f, eyeRadius * 0.9f),
                style = stroke,
            )
        } else {
            val pupilShiftY = if (mood == OwlMood.THINKING) -eyeRadius * 0.22f else 0f
            val pupilShiftX = if (mood == OwlMood.THINKING) eyeRadius * 0.18f else 0f
            val pupilR = eyeRadius * 0.52f
            drawCircle(
                color = Color(0xFF261C45),
                radius = pupilR,
                center = Offset(leftEyeX + pupilShiftX, eyeY + pupilShiftY),
            )
            drawCircle(
                color = Color(0xFF261C45),
                radius = pupilR,
                center = Offset(rightEyeX + pupilShiftX, eyeY + pupilShiftY),
            )
            // Sparkling white eye catchlights
            drawCircle(
                color = Color.White,
                radius = pupilR * 0.34f,
                center = Offset(leftEyeX + pupilShiftX - pupilR * 0.3f, eyeY + pupilShiftY - pupilR * 0.3f),
            )
            drawCircle(
                color = Color.White,
                radius = pupilR * 0.34f,
                center = Offset(rightEyeX + pupilShiftX - pupilR * 0.3f, eyeY + pupilShiftY - pupilR * 0.3f),
            )
        }

        // Rosy cheeks
        val cheekColor = Color(0xFFFF80AB).copy(alpha = 0.55f)
        drawOval(
            color = cheekColor,
            topLeft = Offset(cx - w * 0.27f, cy - h * 0.01f),
            size = Size(w * 0.10f, h * 0.055f),
        )
        drawOval(
            color = cheekColor,
            topLeft = Offset(cx + w * 0.17f, cy - h * 0.01f),
            size = Size(w * 0.10f, h * 0.055f),
        )

        // Golden beak (opens gently when speaking)
        val beakTopY = cy - h * 0.04f
        val beakOpen = if (mood == OwlMood.SPEAKING) h * 0.035f * talkFraction else 0f
        val beakPath = Path().apply {
            moveTo(cx - w * 0.065f, beakTopY)
            lineTo(cx + w * 0.065f, beakTopY)
            lineTo(cx, beakTopY + h * 0.10f + beakOpen)
            close()
        }
        drawPath(beakPath, color = Color(0xFFFFB300))

        // Cheer sparkles / golden stars around Owl when cheering or thinking
        if (mood == OwlMood.CHEERING || mood == OwlMood.THINKING) {
            val starColor = if (mood == OwlMood.CHEERING) Color(0xFFFFCA28) else Color(0xFFBA68C8)
            drawMiniStar(Offset(cx - w * 0.36f, cy - h * 0.33f), w * 0.065f, starColor)
            drawMiniStar(Offset(cx + w * 0.36f, cy - h * 0.30f), w * 0.055f, Color(0xFFFF4081))
        }
    }
}

private fun DrawScope.drawMiniStar(center: Offset, radius: Float, color: Color) {
    val path = Path()
    val inner = radius * 0.45f
    for (i in 0 until 10) {
        val angle = (-90.0 + i * 36.0) * PI / 180.0
        val r = if (i % 2 == 0) radius else inner
        val x = center.x + (r * cos(angle)).toFloat()
        val y = center.y + (r * sin(angle)).toFloat()
        if (i == 0) path.moveTo(x, y) else path.lineTo(x, y)
    }
    path.close()
    drawPath(path, color = color)
}

private data class ConfettiPiece(
    val xFraction: Float,
    val speed: Float,
    val phase: Float,
    val sizeDp: Float,
    val swayAmplitude: Float,
    val color: Color,
    val isStar: Boolean,
)

private val ConfettiPalette = listOf(
    Color(0xFFFF4081),
    Color(0xFFFFCA28),
    Color(0xFF29B6F6),
    Color(0xFF66BB6A),
    Color(0xFFAB47BC),
    Color(0xFFFF7043),
)

/**
 * Festive confetti & star shower overlay for praise moments and the celebration screen.
 */
@Composable
internal fun InterviewConfettiOverlay(
    active: Boolean,
    reducedMotion: Boolean,
    modifier: Modifier = Modifier,
) {
    if (!active || reducedMotion) return

    val pieces = remember {
        List(28) { i ->
            ConfettiPiece(
                xFraction = ((i * 37 + 13) % 94 + 3) / 100f,
                speed = 0.65f + (i % 5) * 0.18f,
                phase = (i * 0.17f) % 1f,
                sizeDp = 7f + (i % 4) * 2.5f,
                swayAmplitude = 10f + (i % 3) * 8f,
                color = ConfettiPalette[i % ConfettiPalette.size],
                isStar = i % 3 == 0,
            )
        }
    }

    val transition = rememberInfiniteTransition(label = "confetti")
    val tick = transition.animateFloat(
        initialValue = 0f,
        targetValue = 1f,
        animationSpec = infiniteRepeatable(
            animation = tween(durationMillis = 3200, easing = LinearEasing),
            repeatMode = RepeatMode.Restart,
        ),
        label = "confettiTick",
    ).value

    Box(modifier = modifier.fillMaxSize()) {
        Canvas(modifier = Modifier.fillMaxSize()) {
            val w = size.width
            val h = size.height
            pieces.forEach { piece ->
                val progress = (tick * piece.speed + piece.phase) % 1f
                val y = -30f + progress * (h + 60f)
                val sway = sin((progress * 4.0 * PI + piece.phase * 6.0)).toFloat() * piece.swayAmplitude.dp.toPx()
                val x = piece.xFraction * w + sway
                val px = piece.sizeDp.dp.toPx()
                val alpha = if (progress > 0.85f) (1f - progress) / 0.15f else 0.9f
                val tinted = piece.color.copy(alpha = alpha.coerceIn(0f, 1f))
                if (piece.isStar) {
                    drawMiniStar(Offset(x, y), px * 0.7f, tinted)
                } else {
                    rotate(degrees = progress * 360f, pivot = Offset(x, y)) {
                        drawRoundRect(
                            color = tinted,
                            topLeft = Offset(x - px * 0.5f, y - px * 0.28f),
                            size = Size(px, px * 0.56f),
                            cornerRadius = CornerRadius(px * 0.2f, px * 0.2f),
                        )
                    }
                }
            }
        }
    }
}

/**
 * Plays a gentle, cheerful synthesized glockenspiel fanfare (C5-E5-G5-C6) when the child
 * finishes an answer or completes a session. No external audio assets required.
 */
@Composable
internal fun PlayRewardChimeEffect(triggerKey: Any?) {
    LaunchedEffect(triggerKey) {
        if (triggerKey == null) return@LaunchedEffect
        withContext(Dispatchers.Default) {
            playCheerfulChimePcm()
        }
    }
}

private fun playCheerfulChimePcm() {
    val sampleRate = 22050
    val notesHz = doubleArrayOf(523.25, 659.25, 783.99, 1046.50) // C5, E5, G5, C6
    val noteStepSamples = (sampleRate * 0.095).toInt()
    val totalSamples = noteStepSamples * notesHz.size + (sampleRate * 0.35).toInt()
    val pcm = ShortArray(totalSamples)

    notesHz.forEachIndexed { idx, freq ->
        val start = idx * noteStepSamples
        val noteLen = (sampleRate * 0.38).toInt()
        for (i in 0 until noteLen) {
            val pos = start + i
            if (pos >= totalSamples) break
            val t = i.toDouble() / sampleRate
            // Soft attack + gentle bell decay
            val attack = (i.toDouble() / (sampleRate * 0.008)).coerceAtMost(1.0)
            val env = attack * exp(-t * 7.5)
            val wave = sin(2.0 * PI * freq * t) * 0.75 + sin(2.0 * PI * freq * 2.0 * t) * 0.25
            val mixed = pcm[pos] + (wave * env * 6500.0).toInt()
            pcm[pos] = mixed.coerceIn(Short.MIN_VALUE.toInt(), Short.MAX_VALUE.toInt()).toShort()
        }
    }

    var track: AudioTrack? = null
    try {
        val minBuf = AudioTrack.getMinBufferSize(
            sampleRate,
            AudioFormat.CHANNEL_OUT_MONO,
            AudioFormat.ENCODING_PCM_16BIT,
        ).coerceAtLeast(pcm.size * 2)
        track = AudioTrack.Builder()
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build(),
            )
            .setAudioFormat(
                AudioFormat.Builder()
                    .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                    .setSampleRate(sampleRate)
                    .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                    .build(),
            )
            .setBufferSizeInBytes(minBuf)
            .setTransferMode(AudioTrack.MODE_STATIC)
            .build()
        track.write(pcm, 0, pcm.size)
        track.play()
        Thread.sleep(((totalSamples.toDouble() / sampleRate) * 1000).toLong() + 50L)
    } catch (_: Throwable) {
        // Ignore audio errors on muted/headless environments.
    } finally {
        runCatching {
            track?.stop()
            track?.release()
        }
    }
}
