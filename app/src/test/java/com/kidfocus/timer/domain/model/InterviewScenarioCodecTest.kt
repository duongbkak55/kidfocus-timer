package com.kidfocus.timer.domain.model

import android.app.Application
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [28], application = Application::class)
class InterviewScenarioCodecTest {

    @Test
    fun `key is scoped per child profile`() {
        assertEquals("interview_scenarios_default", InterviewScenarioCodec.keyFor("default"))
        assertEquals("interview_scenarios_abc", InterviewScenarioCodec.keyFor("abc"))
    }

    @Test
    fun `encode decode roundtrip preserves name locale and pairs`() {
        val scenarios = listOf(
            InterviewScenario.new(
                name = "Đi phỏng vấn mầm non",
                locale = LOCALE_VI,
                pairs = listOf(
                    InterviewScenarioPair("Con tên gì?", "Con tên An."),
                    InterviewScenarioPair("Con học lớp mấy?", "Lớp mầm non."),
                ),
            ),
            InterviewScenario.new(
                name = "School interview",
                locale = LOCALE_EN,
                pairs = listOf(InterviewScenarioPair("How old are you?", "I am five.")),
            ),
        )
        val decoded = InterviewScenarioCodec.decode(InterviewScenarioCodec.encode(scenarios))
        assertEquals(2, decoded.size)
        assertEquals("Đi phỏng vấn mầm non", decoded[0].name)
        assertEquals(LOCALE_VI, decoded[0].locale)
        assertEquals(2, decoded[0].pairs.size)
        assertEquals("Con tên gì?", decoded[0].pairs[0].question)
        assertEquals(LOCALE_EN, decoded[1].locale)
    }

    @Test
    fun `decode skips entries without pairs or with duplicate ids`() {
        val json = """
            [
              {"id":"a","name":"A","locale":"vi","pairs":[]},
              {"id":"b","name":"B","locale":"en","pairs":[{"question":"Q","answer":"A"}]},
              {"id":"b","name":"B2","locale":"en","pairs":[{"question":"Q2","answer":"A2"}]},
              {"id":"c","name":"","locale":"vi","pairs":[{"question":"Q","answer":"A"}]},
              {"id":"d","name":"D","locale":"vi","pairs":[{"question":"","answer":"A"}]}
            ]
        """.trimIndent()
        val decoded = InterviewScenarioCodec.decode(json)
        assertEquals(1, decoded.size)
        assertEquals("B", decoded[0].name)
    }

    @Test
    fun `decode returns empty for blank or invalid json`() {
        assertTrue(InterviewScenarioCodec.decode(null).isEmpty())
        assertTrue(InterviewScenarioCodec.decode("").isEmpty())
        assertTrue(InterviewScenarioCodec.decode("oops").isEmpty())
    }

    @Test
    fun `new normalizes locale and trims the name`() {
        val scenario = InterviewScenario.new("  Bé An  ", "fr", listOf(InterviewScenarioPair("Q", "A")))
        assertEquals("Bé An", scenario.name)
        assertEquals(LOCALE_VI, scenario.locale)
    }
}
