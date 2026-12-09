package com.kidfocus.timer.data.repository

import android.content.Context
import com.kidfocus.timer.domain.model.InterviewQuestion
import com.kidfocus.timer.domain.model.InterviewQuestionBank
import dagger.hilt.android.qualifiers.ApplicationContext
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.flow

/**
 * Loads the shared interview content (`interview-questions.json` inside
 * `shared/learning/www`, packaged as an app asset) exactly once and caches it in memory.
 * The content file is owned by the content pipeline; this loader never writes it.
 */
@Singleton
class InterviewQuestionLoader @Inject constructor(
    @ApplicationContext private val context: Context,
) {
    private val cache = MutableStateFlow<List<InterviewQuestion>?>(null)

    val questionsFlow: Flow<List<InterviewQuestion>> = flow {
        val cached = cache.value
        if (cached != null) {
            emit(cached)
            return@flow
        }
        val parsed = loadFromAssets()
        cache.value = parsed
        emit(parsed)
    }

    suspend fun questions(): List<InterviewQuestion> {
        cache.value?.let { return it }
        val parsed = loadFromAssets()
        cache.value = parsed
        return parsed
    }

    private fun loadFromAssets(): List<InterviewQuestion> = runCatching {
        context.assets.open(QUESTIONS_ASSET).bufferedReader().use { it.readText() }
    }.getOrNull().let { json -> InterviewQuestionBank.parse(json) }

    companion object {
        const val QUESTIONS_ASSET = "interview-questions.json"
    }
}
