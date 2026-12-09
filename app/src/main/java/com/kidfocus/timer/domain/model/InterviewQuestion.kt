package com.kidfocus.timer.domain.model

import org.json.JSONArray
import org.json.JSONObject
import kotlin.random.Random

const val LOCALE_VI = "vi"
const val LOCALE_EN = "en"

/** One localized question/answer pair of an interview practice question. */
data class InterviewText(
    val question: String,
    val answer: String,
)

/**
 * A single interview practice question from the shared content file
 * `shared/learning/www/interview-questions.json`
 * (`{id, level (1..5), vi:{question,answer}, en:{question,answer}}`).
 */
data class InterviewQuestion(
    val id: String,
    val level: Int,
    val vi: InterviewText,
    val en: InterviewText,
) {
    fun text(locale: String): InterviewText = if (locale == LOCALE_EN) en else vi

    companion object {
        const val MIN_LEVEL = 1
        const val MAX_LEVEL = 5
    }
}

/**
 * Pure parsing/selection logic for the interview question bank. Kept Android-free except
 * org.json so it can be unit tested with an injected fixture.
 */
object InterviewQuestionBank {
    const val MAX_QUESTIONS = 500

    /** Parses the content JSON array, skipping malformed entries and duplicate ids. */
    fun parse(json: String?): List<InterviewQuestion> {
        if (json.isNullOrBlank()) return emptyList()
        val array = runCatching { JSONArray(json) }.getOrNull() ?: return emptyList()
        val seen = mutableSetOf<String>()
        val result = mutableListOf<InterviewQuestion>()
        for (i in 0 until array.length()) {
            if (result.size >= MAX_QUESTIONS) break
            val entry = array.optJSONObject(i) ?: continue
            val id = entry.optString("id").trim()
            if (id.isEmpty() || !seen.add(id)) continue
            val level = entry.optInt("level", 0)
            if (level !in InterviewQuestion.MIN_LEVEL..InterviewQuestion.MAX_LEVEL) continue
            val vi = entry.optJSONObject("vi")?.toText() ?: continue
            val en = entry.optJSONObject("en")?.toText() ?: continue
            result += InterviewQuestion(id = id, level = level, vi = vi, en = en)
        }
        return result
    }

    private fun JSONObject.toText(): InterviewText? {
        val question = optString("question").trim()
        val answer = optString("answer").trim()
        if (question.isEmpty() || answer.isEmpty()) return null
        return InterviewText(question = question.take(2_000), answer = answer.take(4_000))
    }

    fun levels(questions: List<InterviewQuestion>): List<Int> =
        questions.map { it.level }.distinct().sorted()

    fun filter(questions: List<InterviewQuestion>, level: Int?): List<InterviewQuestion> =
        if (level == null) questions else questions.filter { it.level == level }

    /**
     * Draws up to [count] (1..[MAX_DRAW]) distinct questions without repetition.
     * The source list is shuffled, never mutated.
     */
    fun draw(
        questions: List<InterviewQuestion>,
        count: Int,
        random: Random = Random,
    ): List<InterviewQuestion> {
        val capped = count.coerceIn(1, MAX_DRAW)
        return questions.shuffled(random).take(capped)
    }

    const val MAX_DRAW = 3
}
