// Port của app/src/test/.../domain/model/EarlyFocusCompletionTest.kt
import Testing
@testable import KidFocusCore

struct EarlyFocusCompletionTests {
    private let running = TimerState(
        phase: .focus, totalSeconds: 300, remainingSeconds: 181, isRunning: true)

    @Test func earlyCompletionUsesActualElapsedSecondsWhileRunningOrPaused() {
        #expect(EarlyFocusCompletion.elapsedSeconds(running) == 119)
        let paused = TimerState(
            phase: running.phase, totalSeconds: running.totalSeconds,
            remainingSeconds: running.remainingSeconds, isRunning: false, isPaused: true)
        #expect(EarlyFocusCompletion.elapsedSeconds(paused) == 119)
    }

    @Test func idleBreakUnstartedAndAlreadyFinishedCannotCompleteEarly() {
        #expect(EarlyFocusCompletion.elapsedSeconds(.idle) == nil)
        #expect(EarlyFocusCompletion.elapsedSeconds(TimerState(
            phase: .break, totalSeconds: 300, remainingSeconds: 181, isRunning: true)) == nil)
        #expect(EarlyFocusCompletion.elapsedSeconds(TimerState(
            phase: .focus, totalSeconds: 300, remainingSeconds: 300, isRunning: true)) == nil)
        #expect(EarlyFocusCompletion.elapsedSeconds(TimerState(
            phase: .focus, totalSeconds: 300, remainingSeconds: 0, isRunning: true)) == nil)
    }
}
