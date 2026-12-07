package com.kidfocus.timer.data.remote

import android.app.Application
import com.google.firebase.functions.FirebaseFunctionsException
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** M3: envelope REST của OCI phải parse giống callable cũ ({result}/{error}). */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [28], application = Application::class)
class OciRestClientTest {

    @Test
    fun `result envelope trả về map`() {
        val result = OciRestClient.parseEnvelope(200, """{"result":{"enabled":true,"usage":{"remainingQuestions":10}}}""")
        assertEquals(true, result["enabled"])
        assertEquals(10, (result["usage"] as Map<*, *>)["remainingQuestions"])
    }

    @Test
    fun `error envelope ném FirebaseFunctionsException đúng code để AiErrorMapper dùng lại`() {
        try {
            OciRestClient.parseEnvelope(401, """{"error":{"status":"UNAUTHENTICATED","message":"Unauthenticated"}}""")
            fail("phải ném exception")
        } catch (e: OciRestException) {
            assertEquals(FirebaseFunctionsException.Code.UNAUTHENTICATED, e.code)
            assertEquals("Unauthenticated", e.message)
        }
    }

    @Test
    fun `error mapping theo HTTP status khi thiếu trường status`() {
        assertEquals(
            FirebaseFunctionsException.Code.RESOURCE_EXHAUSTED,
            OciRestClient.statusToCode(429),
        )
        assertEquals(
            FirebaseFunctionsException.Code.FAILED_PRECONDITION,
            OciRestClient.statusToCode(412),
        )
        assertEquals(
            FirebaseFunctionsException.Code.UNAUTHENTICATED,
            OciRestClient.statusToCode(401),
        )
        assertEquals(
            FirebaseFunctionsException.Code.UNKNOWN,
            OciRestClient.statusToCode(418),
        )
    }

    @Test
    fun `error mapping ưu tiên status trong body`() {
        assertEquals(
            FirebaseFunctionsException.Code.RESOURCE_EXHAUSTED,
            OciRestClient.statusToCode(400, "RESOURCE_EXHAUSTED"),
        )
    }

    @Test
    fun `body không phải JSON và status lỗi thì INTERNAL`() {
        try {
            OciRestClient.parseEnvelope(502, "bad gateway")
            fail("phải ném exception")
        } catch (e: OciRestException) {
            assertEquals(FirebaseFunctionsException.Code.INTERNAL, e.code)
            assertTrue(e.message!!.startsWith("EMPTY_RESPONSE(502)"))
        }
    }

    @Test
    fun `result null ở status lỗi không có error thì INTERNAL`() {
        try {
            OciRestClient.parseEnvelope(500, """{"result":null}""")
            fail("phải ném exception")
        } catch (e: OciRestException) {
            assertEquals(FirebaseFunctionsException.Code.INTERNAL, e.code)
        }
        assertNull(OciRestClient.parseEnvelope(200, """{"result":null}""")["x"])
    }
}
