package com.kidfocus.timer.ui.viewmodel

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.kidfocus.timer.data.repository.InterviewRepository
import com.kidfocus.timer.domain.model.InterviewQuestion
import com.kidfocus.timer.domain.model.LOCALE_EN
import com.kidfocus.timer.domain.model.LOCALE_VI
import com.kidfocus.timer.domain.model.InterviewQuestionBank
import com.kidfocus.timer.domain.model.InterviewScenario
import com.kidfocus.timer.domain.model.InterviewScenarioPair
import dagger.hilt.android.lifecycle.HiltViewModel
import java.util.Locale
import javax.inject.Inject
import kotlin.random.Random
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch

@HiltViewModel
class InterviewViewModel @Inject constructor(
    private val repository: InterviewRepository,
) : ViewModel() {

    val questions: StateFlow<List<InterviewQuestion>> = repository.questions.stateIn(
        viewModelScope,
        SharingStarted.WhileSubscribed(5_000),
        emptyList(),
    )

    val scenarios: StateFlow<List<InterviewScenario>> = repository.scenarios.stateIn(
        viewModelScope,
        SharingStarted.WhileSubscribed(5_000),
        emptyList(),
    )

    /** null = all levels. */
    val levelFilter = MutableStateFlow<Int?>(null)

    /** "vi" or "en". */
    val locale = MutableStateFlow(
        if (Locale.getDefault().language == "en") LOCALE_EN else LOCALE_VI,
    )

    val levels: StateFlow<List<Int>> = questions
        .map { all -> InterviewQuestionBank.levels(all) }
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), emptyList())

    val visibleQuestions: StateFlow<List<InterviewQuestion>> = combine(
        questions, levelFilter,
    ) { all, level -> InterviewQuestionBank.filter(all, level) }
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), emptyList())

    /** Draws up to [InterviewQuestionBank.MAX_DRAW] questions without repetition. */
    fun drawQuestions(count: Int, random: Random = Random): List<InterviewQuestion> =
        InterviewQuestionBank.draw(InterviewQuestionBank.filter(questions.value, levelFilter.value), count, random)

    fun setLevel(level: Int?) {
        levelFilter.value = level
    }

    fun setLocale(value: String) {
        locale.value = if (value == LOCALE_EN) LOCALE_EN else LOCALE_VI
    }

    suspend fun synthesize(questionId: String?, text: String, locale: String, isAnswer: Boolean): ByteArray =
        repository.synthesize(questionId, text, locale, isAnswer)

    fun saveScenario(name: String, localeValue: String, pairs: List<InterviewScenarioPair>, existingId: String? = null) {
        viewModelScope.launch { repository.saveScenario(name, localeValue, pairs, existingId) }
    }

    fun deleteScenario(id: String) {
        viewModelScope.launch { repository.deleteScenario(id) }
    }
}
