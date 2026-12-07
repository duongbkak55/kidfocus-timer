package com.kidfocus.timer.data.remote

import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.google.firebase.FirebaseApp
import com.google.firebase.FirebaseOptions
import com.google.firebase.appcheck.FirebaseAppCheck
import com.google.firebase.auth.FirebaseAuth
import com.kidfocus.timer.BuildConfig
import java.net.HttpURLConnection
import java.net.URL
import kotlinx.coroutines.tasks.await
import kotlinx.coroutines.runBlocking
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test
import org.junit.runner.RunWith

/**
 * M3 instrumented check trên thiết bị thật: client Android lấy App Check token thật
 * (debug provider ở bản debug) và ID token thật, gọi REST trên OCI, và server phải chấp
 * nhận (không còn 401 như khi thiếu header). Chạy bằng:
 *   OCI_API_BASE_URL=https://api.kidfocus.134-185-83-168.sslip.io ./gradlew :app:connectedDebugAndroidTest
 *   --tests "com.kidfocus.timer.data.remote.OciBackendM3InstrumentedTest"
 */
@RunWith(AndroidJUnit4::class)
class OciBackendM3InstrumentedTest {

    @Test
    fun ociRestWithRealIdToken_getConfig200_and_missingAppCheck401() = runBlocking {
        val base = BuildConfig.OCI_API_BASE_URL
        assumeTrue("OCI_API_BASE_URL chưa cấu hình cho bản test này", base.isNotBlank())
        val context = InstrumentationRegistry.getInstrumentation().targetContext

        val app = FirebaseApp.getApps(context).firstOrNull { it.name == "KidFocusCloud" }
            ?: FirebaseApp.initializeApp(
                context,
                FirebaseOptions.Builder()
                    .setApiKey(BuildConfig.FIREBASE_API_KEY)
                    .setApplicationId(BuildConfig.FIREBASE_APP_ID)
                    .setProjectId(BuildConfig.FIREBASE_PROJECT_ID)
                    .build(),
                "KidFocusCloud",
            )
        FirebaseAppCheck.getInstance(app).installAppCheckProviderFactory(
            com.kidfocus.timer.data.cloud.BuildAppCheckProvider.factory(),
        )

        // Tài khoản test riêng cho M3 (không đụng tài khoản thật).
        val auth = FirebaseAuth.getInstance(app)
        val email = "m3-instr@kidfocus.local"
        val password = "M3test123456"
        val user = try {
            auth.signInWithEmailAndPassword(email, password).await().user!!
        } catch (e: Exception) {
            auth.createUserWithEmailAndPassword(email, password).await().user!!
        }
        val idToken = user.getIdToken(true).await().token

        // 1) getAiConfig với ID token thật của client -> 200 (App Check không bắt buộc ở endpoint này)
        val cfg = post(base, "getAiConfig", idToken, null, mapOf("guestId" to "m3-instr-guest-0001"))
        assertEquals("getAiConfig với ID token thật phải 200", 200, cfg.first)
        assertEquals(true, JSONObject(cfg.second).getJSONObject("result").getBoolean("enabled"))

        // 2) Endpoint enforce App Check: thiếu header -> 401 (phủ định)
        val noAppCheck = post(base, "aiChat", idToken, null, mapOf("messages" to listOf(mapOf("role" to "user", "content" to "ping")), "requestId" to "instr-noappcheck", "modelId" to "openrouter/free"))
        assertEquals("thiếu App Check phải bị 401", 401, noAppCheck.first)

    }

    @Test
    fun ociAcceptsRealClientAppCheckToken() = runBlocking {
        val base = BuildConfig.OCI_API_BASE_URL
        assumeTrue("OCI_API_BASE_URL chưa cấu hình cho bản test này", base.isNotBlank())
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val app = FirebaseApp.getApps(context).first { it.name == "KidFocusCloud" }
        val auth = FirebaseAuth.getInstance(app)
        val user = auth.signInWithEmailAndPassword("m3-instr@kidfocus.local", "M3test123456").await().user!!
        val idToken = user.getIdToken(true).await().token
        // Token App Check thật của client (debug provider). Cần debug cert SHA-256 đã đăng ký
        // trong Firebase Console (App Check -> tab Debug) thì server mới chấp nhận.
        val appCheckToken = FirebaseAppCheck.getInstance(app).getAppCheckToken(true).await().token
        val withAppCheck = post(base, "aiChat", idToken, appCheckToken, mapOf("messages" to listOf(mapOf("role" to "user", "content" to "1+1=?")), "requestId" to "instr-appcheck-${System.currentTimeMillis()}", "modelId" to "openrouter/free"))
        assertNotEquals("App Check token thật của client phải được chấp nhận (không 401)", 401, withAppCheck.first)
        assertEquals(200, withAppCheck.first)
    }


    @Test
    fun ociScheduleAndClaimEarlyAccessLive() = runBlocking {
        val base = BuildConfig.OCI_API_BASE_URL
        assumeTrue("OCI_API_BASE_URL chưa cấu hình", base.isNotBlank())
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val app = FirebaseApp.getApps(context).first { it.name == "KidFocusCloud" }
        FirebaseAppCheck.getInstance(app).installAppCheckProviderFactory(
            com.kidfocus.timer.data.cloud.BuildAppCheckProvider.factory(),
        )
        val auth = FirebaseAuth.getInstance(app)
        val user = auth.signInWithEmailAndPassword("m3-instr@kidfocus.local", "M3test123456").await().user!!
        val idToken = user.getIdToken(true).await().token
        val appCheck = FirebaseAppCheck.getInstance(app).getAppCheckToken(true).await().token

        // claimEarlyAccess (App Check gate)
        val claim = post(base, "claimEarlyAccess", idToken, appCheck, emptyMap())
        assertTrue("claimEarlyAccess phải 200 (hoặc 412 nếu đã claim/đóng — không được 401/403)", claim.first == 200 || claim.first == 412)

        // aiSchedule parse text (App Check gate, gọi OpenRouter thật)
        val sched = post(base, "aiSchedule", idToken, appCheck, mapOf(
            "requestId" to "m5-sched-${System.currentTimeMillis()}",
            "text" to "Thứ 2 học toán lúc 19:00 trong 60 phút",
            "ageBand" to "4-5",
            "today" to "2026-12-07",
            "locale" to "vi",
            "current" to emptyList<Map<String, Any>>(),
        ))
        assertEquals("aiSchedule phải 200 với tài khoản test", 200, sched.first)
        assertTrue(JSONObject(sched.second).getJSONObject("result").has("draft"))
    }

    @Test
    fun ociDeleteAccountThrowawayOnly() = runBlocking {
        val base = BuildConfig.OCI_API_BASE_URL
        assumeTrue("OCI_API_BASE_URL chưa cấu hình", base.isNotBlank())
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val app = FirebaseApp.getApps(context).first { it.name == "KidFocusCloud" }
        val auth = FirebaseAuth.getInstance(app)
        // tài khoản dùng-một-lần: chỉ xóa đúng tài khoản này
        val email = "m5-throwaway-${System.currentTimeMillis()}@kidfocus.local"
        val user = auth.createUserWithEmailAndPassword(email, "M5throw123456").await().user!!
        val idToken = user.getIdToken(true).await().token
        val del = post(base, "deleteAccount", idToken, null, emptyMap())
        assertEquals("deleteAccount phải 200 trên tài khoản throwaway", 200, del.first)
        assertEquals(true, JSONObject(del.second).getJSONObject("result").getBoolean("deleted"))
    }

    private suspend fun post(base: String, name: String, idToken: String?, appCheck: String?, data: Map<String, Any?>): Pair<Int, String> {
        val conn = URL("$base/api/$name").openConnection() as HttpURLConnection
        conn.requestMethod = "POST"
        conn.setRequestProperty("Content-Type", "application/json")
        if (idToken != null) conn.setRequestProperty("Authorization", "Bearer $idToken")
        if (appCheck != null) conn.setRequestProperty("X-Firebase-AppCheck", appCheck)
        conn.connectTimeout = 20_000
        conn.readTimeout = 100_000
        conn.doOutput = true
        conn.outputStream.use { it.write(JSONObject(data).toString().toByteArray()) }
        val code = conn.responseCode
        val body = (if (code in 200..299) conn.inputStream else conn.errorStream)?.bufferedReader()?.readText() ?: ""
        conn.disconnect()
        return code to body
    }
}
