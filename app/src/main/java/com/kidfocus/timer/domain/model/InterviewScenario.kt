package com.kidfocus.timer.domain.model

import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID

/** A parent-authored question + suggested answer pair inside a scenario. */
data class InterviewScenarioPair(
    val question: String,
    val answer: String,
)

/**
 * A named, locale-tagged set of practice pairs created by a parent and scoped to one child
 * profile (stored per profile id in DataStore, see [InterviewScenarioCodec.keyFor]).
 */
data class InterviewScenario(
    val id: String,
    val name: String,
    val locale: String,
    val pairs: List<InterviewScenarioPair>,
) {
    fun textOf(pair: InterviewScenarioPair): InterviewText = InterviewText(pair.question, pair.answer)

    companion object {
        fun new(name: String, locale: String, pairs: List<InterviewScenarioPair>) = InterviewScenario(
            id = UUID.randomUUID().toString(),
            name = name.trim().take(60),
            locale = if (locale == LOCALE_EN) LOCALE_EN else LOCALE_VI,
            pairs = pairs,
        )
    }
}

/** JSON codec for the per-profile scenario list persisted in DataStore. Pure and testable. */
object InterviewScenarioCodec {
    const val KEY_PREFIX = "interview_scenarios_"
    const val MAX_SCENARIOS = 100
    const val MAX_PAIRS = 50

    fun keyFor(profileId: String): String = KEY_PREFIX + profileId.take(64)

    fun encode(scenarios: List<InterviewScenario>): String {
        val array = JSONArray()
        scenarios.take(MAX_SCENARIOS).forEach { scenario ->
            val pairs = JSONArray()
            scenario.pairs.take(MAX_PAIRS).forEach { pair ->
                pairs.put(
                    JSONObject()
                        .put("question", pair.question)
                        .put("answer", pair.answer),
                )
            }
            array.put(
                JSONObject()
                    .put("id", scenario.id)
                    .put("name", scenario.name)
                    .put("locale", scenario.locale)
                    .put("pairs", pairs),
            )
        }
        return array.toString()
    }

    fun decode(json: String?): List<InterviewScenario> {
        if (json.isNullOrBlank()) return emptyList()
        val array = runCatching { JSONArray(json) }.getOrNull() ?: return emptyList()
        val seen = mutableSetOf<String>()
        val result = mutableListOf<InterviewScenario>()
        for (i in 0 until array.length()) {
            if (result.size >= MAX_SCENARIOS) break
            val entry = array.optJSONObject(i) ?: continue
            val id = entry.optString("id").trim()
            val name = entry.optString("name").trim()
            if (id.isEmpty() || name.isEmpty() || !seen.add(id)) continue
            val locale = entry.optString("locale", LOCALE_VI)
            val pairsArray = entry.optJSONArray("pairs") ?: continue
            val pairs = mutableListOf<InterviewScenarioPair>()
            for (j in 0 until pairsArray.length()) {
                if (pairs.size >= MAX_PAIRS) break
                val pair = pairsArray.optJSONObject(j) ?: continue
                val question = pair.optString("question").trim()
                val answer = pair.optString("answer").trim()
                if (question.isNotEmpty() && answer.isNotEmpty()) {
                    pairs += InterviewScenarioPair(question.take(2_000), answer.take(4_000))
                }
            }
            if (pairs.isEmpty()) continue
            result += InterviewScenario(
                id = id,
                name = name.take(60),
                locale = if (locale == LOCALE_EN) LOCALE_EN else LOCALE_VI,
                pairs = pairs,
            )
        }
        return result
    }
}
