package com.kidfocus.timer.ui.learning

import android.media.AudioAttributes
import android.media.MediaDataSource
import android.media.MediaPlayer

/** Plays transient synthesized speech. The recording path never passes through this player. */
class InterviewSpeechPlayer {
    private var player: MediaPlayer? = null

    fun play(bytes: ByteArray, onFailure: () -> Unit) {
        stop()
        val next = MediaPlayer()
        player = next
        try {
            next.setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                    .build(),
            )
            next.setDataSource(AudioSource(bytes))
            next.setOnPreparedListener { if (player === it) it.start() }
            next.setOnCompletionListener { if (player === it) stop() }
            next.setOnErrorListener { failed, _, _ ->
                if (player === failed) {
                    stop()
                    onFailure()
                }
                true
            }
            next.prepareAsync()
        } catch (_: Exception) {
            stop()
            onFailure()
        }
    }

    fun stop() {
        val previous = player
        player = null
        previous?.release()
    }

    private class AudioSource(private val bytes: ByteArray) : MediaDataSource() {
        override fun getSize(): Long = bytes.size.toLong()

        override fun readAt(position: Long, buffer: ByteArray, offset: Int, size: Int): Int {
            if (size == 0) return 0
            if (position >= bytes.size) return -1
            val start = position.toInt()
            val count = minOf(size, bytes.size - start)
            bytes.copyInto(buffer, offset, start, start + count)
            return count
        }

        override fun close() = Unit
    }
}
