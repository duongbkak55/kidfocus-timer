package com.kidfocus.timer.ui.learning

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch

class InterviewSpeechPlayback(
    context: Context,
    private val scope: CoroutineScope,
    private val synthesize: suspend (String?, String, String, Boolean) -> ByteArray,
) {
    enum class Status { Idle, Loading, OfflineVoice, Unavailable }

    private val player = InterviewSpeechPlayer()
    private val tts = LearningTtsController(context.applicationContext)
    private var request: Job? = null

    var status by mutableStateOf(Status.Idle)
        private set

    fun speak(questionId: String?, text: String, locale: String, isAnswer: Boolean) {
        stop()
        status = Status.Loading
        request = scope.launch {
            fun playOffline() {
                val language = if (locale == "en") "en-US" else "vi-VN"
                val played = tts.speakOffline(text, language, if (isAnswer) 1.2f else 1.0f)
                status = if (played) Status.OfflineVoice else Status.Unavailable
            }
            try {
                val bytes = synthesize(questionId, text, locale, isAnswer)
                status = Status.Idle
                player.play(bytes, ::playOffline)
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (_: Exception) {
                playOffline()
            }
        }
    }

    fun openVoiceInstaller() = tts.openVoiceInstaller()

    fun stop() {
        request?.cancel()
        request = null
        player.stop()
        tts.stop()
        status = Status.Idle
    }

    fun close() {
        stop()
        tts.close()
    }
}
