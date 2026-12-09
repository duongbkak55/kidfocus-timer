package com.kidfocus.timer.ui.viewmodel

import androidx.lifecycle.viewModelScope
import com.kidfocus.timer.data.repository.InterviewRepository
import com.kidfocus.timer.domain.model.InterviewQuestion
import com.kidfocus.timer.domain.model.InterviewScenarioPair
import com.kidfocus.timer.domain.model.InterviewText
import io.mockk.coEvery
import io.mockk.coVerify
import io.mockk.every
import io.mockk.mockk
import kotlin.random.Random
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.Job
import kotlinx.coroutines.cancelAndJoin
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

@OptIn(ExperimentalCoroutinesApi::class)
class InterviewViewModelTest {

    private fun question(id: String, level: Int) = InterviewQuestion(
        id = id,
        level = level,
        vi = InterviewText("Câu $id?", "Trả lời $id."),
        en = InterviewText("Question $id?", "Answer $id."),
    )

    private fun vmWith(questions: List<InterviewQuestion>, repository: InterviewRepository): InterviewViewModel {
        every { repository.questions } returns MutableStateFlow(questions)
        every { repository.scenarios } returns MutableStateFlow(emptyList())
        return InterviewViewModel(repository)
    }

    @Test
    fun `visibleQuestions applies the level filter and draw never repeats`() = runTest {
        val dispatcher = StandardTestDispatcher(testScheduler)
        Dispatchers.setMain(dispatcher)
        val repository = mockk<InterviewRepository>(relaxed = true)
        val all = (1..6).map { question("q$it", level = 1 + it % 2) }
        val vm = vmWith(all, repository)
        val job = launch { vm.visibleQuestions.collect {} }
        try {
            runCurrent()
            assertEquals(6, vm.visibleQuestions.value.size)
            vm.setLevel(2)
            runCurrent()
            assertEquals(all.filter { it.level == 2 }.map { it.id }, vm.visibleQuestions.value.map { it.id })
            val drawn = vm.drawQuestions(3, Random(5))
            assertEquals(3, drawn.size)
            assertEquals(3, drawn.map { it.id }.toSet().size)
            assertTrue(drawn.all { it.level == 2 })
            val capped = vm.drawQuestions(10, Random(5))
            assertEquals(3, capped.size)
        } finally {
            job.cancel()
            testScheduler.advanceUntilIdle()
            vm.viewModelScope.cancel()
            Dispatchers.resetMain()
        }
    }

    @Test
    fun `draw works when the picker has never been opened`() = runTest {
        Dispatchers.setMain(StandardTestDispatcher(testScheduler))
        val repository = mockk<InterviewRepository>()
        val vm = vmWith(listOf(question("first", level = 1), question("second", level = 2)), repository)
        val subscription = launch { vm.questions.collect {} }
        try {
            runCurrent()
            vm.setLevel(2)
            assertEquals(listOf("second"), vm.drawQuestions(3).map { it.id })
        } finally {
            subscription.cancelAndJoin()
            vm.viewModelScope.coroutineContext[Job]?.cancelAndJoin()
            Dispatchers.resetMain()
        }
    }

    @Test
    fun `saveScenario delegates to the repository with the existing id for edits`() = runTest {
        val dispatcher = StandardTestDispatcher(testScheduler)
        Dispatchers.setMain(dispatcher)
        val repository = mockk<InterviewRepository>(relaxed = true)
        val vm = vmWith(emptyList(), repository)
        try {
            val pairs = listOf(InterviewScenarioPair("Con tên gì?", "Con tên An."))
            vm.saveScenario("Kịch bản A", "vi", pairs)
            vm.saveScenario("Kịch bản A", "en", pairs, existingId = "scenario-1")
            runCurrent()
            coVerify(exactly = 1) { repository.saveScenario("Kịch bản A", "vi", pairs, null) }
            coVerify(exactly = 1) { repository.saveScenario("Kịch bản A", "en", pairs, "scenario-1") }
            vm.deleteScenario("scenario-1")
            runCurrent()
            coVerify(exactly = 1) { repository.deleteScenario("scenario-1") }
        } finally {
            vm.viewModelScope.cancel()
            Dispatchers.resetMain()
        }
    }
}
