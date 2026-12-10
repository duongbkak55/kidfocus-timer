package com.kidfocus.timer.ui.screens

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class InterviewUiHelpersTest {

    @Test
    fun `interviewLevelStars maps positive levels to matching star count`() {
        assertEquals("⭐", interviewLevelStars(1))
        assertEquals("⭐⭐", interviewLevelStars(2))
        assertEquals("⭐⭐⭐", interviewLevelStars(3))
        assertEquals("⭐⭐⭐⭐⭐", interviewLevelStars(5))
    }

    @Test
    fun `interviewLevelStars clamps non-positive levels to at least one star`() {
        assertEquals("⭐", interviewLevelStars(0))
        assertEquals("⭐", interviewLevelStars(-3))
    }

    @Test
    fun `pickPraiseIndex returns valid index and avoids repeating previous when possible`() {
        assertEquals(0, pickPraiseIndex(praiseCount = 0, randomIndex = 5))
        assertEquals(0, pickPraiseIndex(praiseCount = 1, randomIndex = 5, previousIndex = 0))

        for (prev in 0 until 4) {
            val next = pickPraiseIndex(praiseCount = 4, randomIndex = prev, previousIndex = prev)
            assertTrue(next in 0 until 4)
            assertNotEquals(prev, next)
        }

        // Negative random seeds are safely normalized via floorMod.
        assertTrue(pickPraiseIndex(praiseCount = 4, randomIndex = -7) in 0 until 4)
    }

    @Test
    fun `praise resource list has multiple distinct entries`() {
        assertTrue(INTERVIEW_PRAISE_RES_IDS.size >= 3)
        assertEquals(INTERVIEW_PRAISE_RES_IDS.size, INTERVIEW_PRAISE_RES_IDS.toSet().size)
    }

    @Test
    fun `interviewPastelTheme cycles safely across positive and negative indices`() {
        assertEquals(InterviewPastelThemes.first(), interviewPastelTheme(0))
        assertEquals(InterviewPastelThemes.first(), interviewPastelTheme(InterviewPastelThemes.size))
        assertEquals(InterviewPastelThemes.last(), interviewPastelTheme(-1))
    }

    @Test
    fun `interviewTopicIcon maps keywords and falls back by level`() {
        assertEquals("🤝", interviewTopicIcon("Con giúp bạn thân thế nào?", 2))
        assertEquals("🏠", interviewTopicIcon("Who helps you most in your family?", 1))
        assertEquals("📚", interviewTopicIcon("Nhiều bạn cho rằng học giỏi là đứng nhất lớp", 5))
        assertEquals("💖", interviewTopicIcon("Thế nào là một lời nói dối vô hại?", 5))
        assertEquals("🌱", interviewTopicIcon("Tell me something fun", 1))
        assertEquals("🏆", interviewTopicIcon("Tell me something fun", 5))
    }
}
