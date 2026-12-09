package com.kidfocus.timer.ui.learning

import android.content.Context
import android.media.MediaPlayer
import android.media.MediaRecorder
import android.os.Build
import java.io.File

/**
 * Temporary, on-device-only audio recorder for interview practice.
 *
 * Recordings are written to a cache file that is always discarded (deleted) when the screen
 * is disposed, when the app goes to the background, or when the child retries — nothing is
 * kept permanently and nothing is uploaded.
 */
@Suppress("DEPRECATION")
class InterviewRecorder(
    private val context: Context,
) {
    private var recorder: MediaRecorder? = null
    private var player: MediaPlayer? = null
    private var outputFile: File? = null

    fun startRecording(): Boolean {
        if (recorder != null) return false
        discardRecording()
        var file: File? = null
        var next: MediaRecorder? = null
        return try {
            file = File.createTempFile("interview_", ".m4a", context.cacheDir)
            val mediaRecorder = if (Build.VERSION.SDK_INT >= 31) MediaRecorder(context) else MediaRecorder()
            next = mediaRecorder
            mediaRecorder.setAudioSource(MediaRecorder.AudioSource.MIC)
            mediaRecorder.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
            mediaRecorder.setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
            mediaRecorder.setOutputFile(file.absolutePath)
            mediaRecorder.prepare()
            mediaRecorder.start()
            recorder = mediaRecorder
            outputFile = file
            true
        } catch (_: Exception) {
            next?.release()
            file?.delete()
            false
        }
    }

    fun stopRecording(): File? {
        val mediaRecorder = recorder ?: return null
        recorder = null
        val success = runCatching { mediaRecorder.stop() }.isSuccess
        mediaRecorder.release()
        if (!success) {
            outputFile?.delete()
            outputFile = null
        }
        return outputFile
    }

    fun play(file: File) {
        stopPlayback()
        val mediaPlayer = MediaPlayer()
        player = mediaPlayer
        try {
            mediaPlayer.setDataSource(file.absolutePath)
            mediaPlayer.setOnPreparedListener { if (player === it) it.start() }
            mediaPlayer.setOnCompletionListener { if (player === it) stopPlayback() }
            mediaPlayer.setOnErrorListener { failed, _, _ ->
                if (player === failed) stopPlayback()
                true
            }
            mediaPlayer.prepareAsync()
        } catch (_: Exception) {
            stopPlayback()
        }
    }

    fun stopPlayback() {
        player?.let {
            runCatching { it.stop() }
            runCatching { it.release() }
        }
        player = null
    }

    /** Deletes any temp recording. Called on retry, on screen exit and on background. */
    fun discardRecording() {
        stopRecording()
        outputFile?.let { runCatching { if (it.exists()) it.delete() } }
        outputFile = null
    }

    fun release() {
        stopPlayback()
        discardRecording()
    }
}
