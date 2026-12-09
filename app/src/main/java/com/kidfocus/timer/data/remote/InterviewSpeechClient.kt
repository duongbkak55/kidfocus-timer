package com.kidfocus.timer.data.remote

import com.google.firebase.appcheck.FirebaseAppCheck
import com.kidfocus.timer.data.cloud.FirebaseAccountRepository
import dagger.Lazy
import java.io.IOException
import java.util.concurrent.TimeUnit
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.tasks.await
import kotlinx.coroutines.withTimeoutOrNull
import okhttp3.Call
import okhttp3.Callback
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import okhttp3.Response
import org.json.JSONObject

@Singleton
class InterviewSpeechClient @Inject constructor(
    private val config: BackendConfig,
    private val account: Lazy<FirebaseAccountRepository>,
) {
    private val http = OkHttpClient.Builder().callTimeout(24, TimeUnit.SECONDS).build()

    suspend fun synthesize(
        questionId: String?,
        text: String,
        locale: String,
        isAnswer: Boolean,
    ): ByteArray {
        val base = config.ociBaseUrl
        if (base.isBlank()) throw IOException("Interview speech server unavailable")
        val body = JSONObject()
            .put("locale", locale)
            .put("kind", if (isAnswer) "answer" else "question")
        val request = Request.Builder().url("$base/api/interviewTts")
        if (questionId != null) {
            body.put("questionId", questionId)
        } else {
            val app = account.get().firebaseApp() ?: throw IOException("App Check unavailable")
            val token = withTimeoutOrNull(3_000) {
                FirebaseAppCheck.getInstance(app).getAppCheckToken(false).await().token
            }
                ?: throw IOException("App Check unavailable")
            request.header("X-Firebase-AppCheck", token)
            body.put("text", text.take(1_000))
        }
        val call = http.newCall(request.post(body.toString().toRequestBody(JsonType)).build())
        return suspendCancellableCoroutine { result ->
            result.invokeOnCancellation { call.cancel() }
            call.enqueue(object : Callback {
                override fun onFailure(call: Call, e: IOException) {
                    result.resumeWith(Result.failure(e))
                }

                override fun onResponse(call: Call, response: Response) {
                    result.resumeWith(runCatching { response.use(::readAudio) })
                }
            })
        }
    }

    private fun readAudio(response: Response): ByteArray {
        val audio = response.body
        if (!response.isSuccessful || audio == null || audio.contentType()?.type != "audio") {
            throw IOException("Interview speech unavailable")
        }
        val source = audio.source()
        if (source.request(MaxAudioBytes + 1)) throw IOException("Audio too large")
        return source.readByteArray().also {
            if (it.isEmpty()) throw IOException("Empty interview audio")
        }
    }

    private companion object {
        val JsonType = "application/json; charset=utf-8".toMediaType()
        const val MaxAudioBytes = 512L * 1024
    }
}
