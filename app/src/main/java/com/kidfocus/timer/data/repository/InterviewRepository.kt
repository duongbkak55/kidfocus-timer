package com.kidfocus.timer.data.repository

import com.kidfocus.timer.data.datastore.SettingsDataStore
import com.kidfocus.timer.data.remote.InterviewSpeechClient
import com.kidfocus.timer.domain.model.InterviewQuestion
import com.kidfocus.timer.domain.model.InterviewScenario
import com.kidfocus.timer.domain.model.InterviewScenarioCodec
import com.kidfocus.timer.domain.model.InterviewScenarioPair
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged

/**
 * Interview practice data: the shared question bank (read-only asset content) and
 * parent-authored scenarios scoped to the active child profile (DataStore JSON).
 */
@Singleton
class InterviewRepository @Inject constructor(
    private val questionLoader: InterviewQuestionLoader,
    private val settingsDataStore: SettingsDataStore,
    private val childProfileRepository: ChildProfileRepository,
    private val speech: InterviewSpeechClient,
) {
    val questions: Flow<List<InterviewQuestion>> = questionLoader.questionsFlow

    /** Scenarios of the currently active child profile, newest edits reflected live. */
    val scenarios: Flow<List<InterviewScenario>> = combine(
        settingsDataStore.interviewScenariosJson,
        childProfileRepository.activeProfileId,
    ) { byKey, profileId ->
        InterviewScenarioCodec.decode(byKey[InterviewScenarioCodec.keyFor(profileId)])
    }.distinctUntilChanged()

    suspend fun saveScenario(name: String, locale: String, pairs: List<InterviewScenarioPair>, existingId: String? = null) {
        val profileId = childProfileRepository.currentProfileId()
        settingsDataStore.updateInterviewScenariosJson(profileId) { json ->
            val current = InterviewScenarioCodec.decode(json)
            val scenario = if (existingId == null) {
                InterviewScenario.new(name, locale, pairs)
            } else {
                current.firstOrNull { it.id == existingId }?.copy(
                    name = name.trim().take(60),
                    locale = locale,
                    pairs = pairs,
                ) ?: return@updateInterviewScenariosJson json
            }
            if (scenario.name.isBlank() || scenario.pairs.isEmpty()) {
                return@updateInterviewScenariosJson json
            }
            val updated = if (existingId == null) listOf(scenario) + current
                else current.map { if (it.id == existingId) scenario else it }
            InterviewScenarioCodec.encode(updated)
        }
    }

    suspend fun deleteScenario(id: String) {
        val profileId = childProfileRepository.currentProfileId()
        settingsDataStore.updateInterviewScenariosJson(profileId) { json ->
            val updated = InterviewScenarioCodec.decode(json).filterNot { it.id == id }
            if (updated.isEmpty()) null else InterviewScenarioCodec.encode(updated)
        }
    }

    suspend fun synthesize(questionId: String?, text: String, locale: String, isAnswer: Boolean): ByteArray =
        speech.synthesize(questionId, text, locale, isAnswer)
}
