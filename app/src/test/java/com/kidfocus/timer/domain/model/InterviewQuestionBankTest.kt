package com.kidfocus.timer.domain.model

import android.app.Application
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import kotlin.random.Random

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [28], application = Application::class)
class InterviewQuestionBankTest {

    /** Injected fixture mirroring the shared content schema (interview-questions.json). */
    private val fixture = """
        [
          {"id":"q1","level":1,"vi":{"question":"Con tên gì?","answer":"Con tên An."},
           "en":{"question":"What is your name?","answer":"My name is An."}},
          {"id":"q2","level":2,"vi":{"question":"Con thích ăn gì?","answer":"Con thích táo."},
           "en":{"question":"What do you like to eat?","answer":"I like apples."}},
          {"id":"q3","level":3,"vi":{"question":"Hôm nay trời thế nào?","answer":"Trời nắng."},
           "en":{"question":"How is the weather?","answer":"It is sunny."}},
          {"id":"q4","level":5,"vi":{"question":"Con ước mơ gì?","answer":"Làm phi công."},
           "en":{"question":"What is your dream?","answer":"To be a pilot."}},
          {"id":"q1","level":1,"vi":{"question":"trùng id","answer":"bỏ qua"}},
          {"id":"bad-level","level":9,"vi":{"question":"x","answer":"y"},"en":{"question":"x","answer":"y"}},
          {"id":"bad-text","level":2,"vi":{"question":"","answer":"y"},"en":{"question":"x","answer":"y"}},
          {"id":"not-object"}
        ]
    """.trimIndent()

    @Test
    fun `parse keeps valid entries and skips malformed or duplicate ids`() {
        val questions = InterviewQuestionBank.parse(fixture)
        assertEquals(listOf("q1", "q2", "q3", "q4"), questions.map { it.id })
        assertEquals(1, questions.first { it.id == "q1" }.level)
    }

    @Test
    fun `parse returns empty for blank or invalid json`() {
        assertTrue(InterviewQuestionBank.parse(null).isEmpty())
        assertTrue(InterviewQuestionBank.parse("").isEmpty())
        assertTrue(InterviewQuestionBank.parse("not json").isEmpty())
        assertTrue(InterviewQuestionBank.parse("{}").isEmpty())
    }

    @Test
    fun `text selects the requested locale`() {
        val q = InterviewQuestionBank.parse(fixture).first()
        assertEquals("Con tên gì?", q.text(LOCALE_VI).question)
        assertEquals("What is your name?", q.text(LOCALE_EN).question)
    }

    @Test
    fun `filter by level`() {
        val questions = InterviewQuestionBank.parse(fixture)
        assertEquals(4, InterviewQuestionBank.filter(questions, null).size)
        assertEquals(listOf("q3"), InterviewQuestionBank.filter(questions, 3).map { it.id })
    }

    @Test
    fun `draw returns at most 3 distinct questions without repetition`() {
        val questions = InterviewQuestionBank.parse(fixture)
        val drawn = InterviewQuestionBank.draw(questions, 3, Random(42))
        assertEquals(3, drawn.size)
        assertEquals(3, drawn.map { it.id }.toSet().size)
        val all = InterviewQuestionBank.draw(questions, 99, Random(1))
        assertEquals(InterviewQuestionBank.MAX_DRAW, all.size)
        assertEquals(all.size, all.map { it.id }.toSet().size)
    }

    @Test
    fun `shipped content file parses cleanly when present`() {
        // Gradle runs unit tests with the module dir (app/) as working directory.
        val content = java.io.File("../shared/learning/www/interview-questions.json")
        if (!content.exists()) return
        val questions = InterviewQuestionBank.parse(content.readText())
        assertEquals(100, questions.size)
        assertEquals(100, questions.map { it.id }.toSet().size)
        assertEquals((1..5).toList(), InterviewQuestionBank.levels(questions))
        questions.forEach { q ->
            assertTrue(q.vi.question.isNotBlank() && q.vi.answer.isNotBlank())
            assertTrue(q.en.question.isNotBlank() && q.en.answer.isNotBlank())
        }
    }

    @Test
    fun `draw from a small bank returns what exists and never mutates the source`() {
        val questions = InterviewQuestionBank.parse(fixture).take(2)
        val before = questions.toList()
        val drawn = InterviewQuestionBank.draw(questions, 3, Random(7))
        assertEquals(2, drawn.size)
        assertEquals(before, questions)
    }
}
