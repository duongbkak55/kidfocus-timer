package com.kidfocus.timer.data.remote

import com.google.firebase.appcheck.FirebaseAppCheck
import com.google.firebase.functions.FirebaseFunctionsException
import com.kidfocus.timer.data.cloud.FirebaseAccountRepository
import dagger.Lazy
import dagger.hilt.android.qualifiers.ApplicationContext
import android.content.Context
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.coroutines.tasks.await
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONArray
import org.json.JSONObject
import java.util.concurrent.TimeUnit
import javax.inject.Inject
import javax.inject.Singleton

/** Lỗi từ REST backend, cùng Code với FirebaseFunctionsException để AiErrorMapper dùng chung. */
class OciRestException(val code: FirebaseFunctionsException.Code, message: String) : Exception(message)

/**
 * REST client tới kidfocus-api trên OCI (M3): POST {base}/api/<name>, body = data của
 * callable, trả về envelope {"result": ...} / {"error": {"status","message"}}.
 * Gắn Firebase ID token (Authorization: Bearer) và App Check token (X-Firebase-AppCheck)
 * trong header — server OCI verify bằng đúng wrapper của firebase-functions như production.
 * Lỗi được ném ra dưới dạng FirebaseFunctionsException nên AiErrorMapper dùng lại nguyên văn.
 */
@Singleton
class OciRestClient @Inject constructor(
    private val account: Lazy<FirebaseAccountRepository>,
    private val backendConfig: BackendConfig,
    @ApplicationContext context: Context,
) {
    private val http: OkHttpClient = OkHttpClient.Builder()
        .connectTimeout(15, TimeUnit.SECONDS)
        .readTimeout(100, TimeUnit.SECONDS) // aiSchedule timeout 95s phía server
        .writeTimeout(30, TimeUnit.SECONDS)
        .build()

    /** Gọi POST /api/<name>. Trả về nội dung của trường "result". */
    suspend fun call(name: String, data: Map<String, Any?> = emptyMap()): Map<String, Any?> {
        val base = backendConfig.ociBaseUrl
        check(base.isNotBlank()) { "OCI_API_BASE_URL chưa được cấu hình" }
        val app = account.get().firebaseApp() ?: error("FIREBASE_NOT_CONFIGURED")
        val idToken = account.get().currentIdToken()
        val appCheckToken = runCatching {
            FirebaseAppCheck.getInstance(app).getAppCheckToken(false).await().token
        }.getOrNull()

        val body = JSONObject(data.toJsonValue() as Map<*, *>).toString()
        val request = Request.Builder()
            .url("$base/api/$name")
            .post(body.toRequestBody(JSON_MEDIA_TYPE))
            .header("Content-Type", "application/json")
            .apply {
                if (!idToken.isNullOrBlank()) header("Authorization", "Bearer $idToken")
                if (!appCheckToken.isNullOrBlank()) header("X-Firebase-AppCheck", appCheckToken)
            }
            .build()
        val response = withContext(Dispatchers.IO) { http.newCall(request).execute() }
        val responseBody = response.body?.string()
        return parseEnvelope(response.code, responseBody)
    }

    companion object {
        private val JSON_MEDIA_TYPE = "application/json; charset=utf-8".toMediaType()

        /** Đọc envelope callable: có "result" -> trả về; có "error" -> ném OciRestException. */
        @JvmStatic
        fun parseEnvelope(status: Int, body: String?): Map<String, Any?> {
            val json = body?.let { runCatching { JSONObject(it) }.getOrNull() }
            val error = json?.optJSONObject("error")
            if (error != null) {
                throw OciRestException(
                    statusToCode(status, error.optString("status")),
                    error.optString("message").ifBlank { "REQUEST_FAILED" },
                )
            }
            val result = json?.opt("result")
            if (result is JSONObject) return result.toMap()
            if (status in 200..299) return emptyMap()
            throw OciRestException(
                FirebaseFunctionsException.Code.INTERNAL,
                "EMPTY_RESPONSE($status)",
            )
        }

        @JvmStatic
        fun statusToCode(status: Int, errorStatus: String? = null): FirebaseFunctionsException.Code {
            val byMessage = when (errorStatus) {
                "INVALID_ARGUMENT" -> FirebaseFunctionsException.Code.INVALID_ARGUMENT
                "UNAUTHENTICATED" -> FirebaseFunctionsException.Code.UNAUTHENTICATED
                "PERMISSION_DENIED" -> FirebaseFunctionsException.Code.PERMISSION_DENIED
                "NOT_FOUND" -> FirebaseFunctionsException.Code.NOT_FOUND
                "ALREADY_EXISTS" -> FirebaseFunctionsException.Code.ALREADY_EXISTS
                "FAILED_PRECONDITION" -> FirebaseFunctionsException.Code.FAILED_PRECONDITION
                "RESOURCE_EXHAUSTED" -> FirebaseFunctionsException.Code.RESOURCE_EXHAUSTED
                "UNAVAILABLE" -> FirebaseFunctionsException.Code.UNAVAILABLE
                "DEADLINE_EXCEEDED" -> FirebaseFunctionsException.Code.DEADLINE_EXCEEDED
                "INTERNAL" -> FirebaseFunctionsException.Code.INTERNAL
                "UNIMPLEMENTED" -> FirebaseFunctionsException.Code.UNIMPLEMENTED
                else -> null
            }
            if (byMessage != null) return byMessage
            return when (status) {
                400 -> FirebaseFunctionsException.Code.INVALID_ARGUMENT
                401 -> FirebaseFunctionsException.Code.UNAUTHENTICATED
                403 -> FirebaseFunctionsException.Code.PERMISSION_DENIED
                404 -> FirebaseFunctionsException.Code.NOT_FOUND
                409 -> FirebaseFunctionsException.Code.ALREADY_EXISTS
                412 -> FirebaseFunctionsException.Code.FAILED_PRECONDITION
                429 -> FirebaseFunctionsException.Code.RESOURCE_EXHAUSTED
                499 -> FirebaseFunctionsException.Code.CANCELLED
                500 -> FirebaseFunctionsException.Code.INTERNAL
                501 -> FirebaseFunctionsException.Code.UNIMPLEMENTED
                503 -> FirebaseFunctionsException.Code.UNAVAILABLE
                504 -> FirebaseFunctionsException.Code.DEADLINE_EXCEEDED
                else -> FirebaseFunctionsException.Code.UNKNOWN
            }
        }

        private fun Any?.toJsonValue(): Any? = when (this) {
            null -> JSONObject.NULL
            is Map<*, *> -> JSONObject(this.entries.associate { it.key.toString() to it.value.toJsonValue() })
            is List<*> -> JSONArray(this.map { it.toJsonValue() })
            is Number, is Boolean, is String -> this
            else -> toString()
        }

        private fun JSONObject.toMap(): Map<String, Any?> =
            keys().asSequence().associateWith { opt(it).jsonValue() }

        private fun Any?.jsonValue(): Any? = when {
            this === JSONObject.NULL -> null
            this is JSONObject -> toMap()
            this is JSONArray -> (0 until length()).map { opt(it).jsonValue() }
            else -> this
        }
    }
}
