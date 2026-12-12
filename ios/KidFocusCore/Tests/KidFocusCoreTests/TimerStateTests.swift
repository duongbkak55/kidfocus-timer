// Port của app/src/test/.../domain/TimerStateTest.kt
import Testing
@testable import KidFocusCore

struct TimerStateTests {

    // ---- progress ----

    @Test func progressIsZeroWhenNoTimeHasElapsed() {
        let state = TimerState(phase: .focus, totalSeconds: 1500, remainingSeconds: 1500)
        #expect(abs(state.progress - 0.0) < 0.001)
    }

    @Test func progressIsOneWhenAllTimeHasElapsed() {
        let state = TimerState(phase: .focus, totalSeconds: 1500, remainingSeconds: 0)
        #expect(abs(state.progress - 1.0) < 0.001)
    }

    @Test func progressIsHalfWhenHalfwayThrough() {
        let state = TimerState(phase: .focus, totalSeconds: 1000, remainingSeconds: 500)
        #expect(abs(state.progress - 0.5) < 0.001)
    }

    @Test func progressIsZeroWhenTotalSecondsIsZero() {
        let state = TimerState(totalSeconds: 0, remainingSeconds: 0)
        #expect(abs(state.progress - 0.0) < 0.001)
    }

    // ---- isFinished ----

    @Test func isFinishedTrueWhenRemainingIsZeroAndTotalIsPositive() {
        #expect(TimerState(totalSeconds: 60, remainingSeconds: 0).isFinished)
    }

    @Test func isFinishedFalseWhenRemainingIsPositive() {
        #expect(!TimerState(totalSeconds: 60, remainingSeconds: 1).isFinished)
    }

    @Test func isFinishedFalseOnIdleDefaultState() {
        #expect(!TimerState.idle.isFinished)
    }

    // ---- isWarning ----

    @Test func isWarningTrueWhen30SecondsRemain() {
        #expect(TimerState(totalSeconds: 1500, remainingSeconds: 30).isWarning)
    }

    @Test func isWarningTrueWhen1SecondRemains() {
        #expect(TimerState(totalSeconds: 1500, remainingSeconds: 1).isWarning)
    }

    @Test func isWarningFalseWhen31SecondsRemain() {
        #expect(!TimerState(totalSeconds: 1500, remainingSeconds: 31).isWarning)
    }

    @Test func isWarningFalseWhen0SecondsRemain() {
        #expect(!TimerState(totalSeconds: 1500, remainingSeconds: 0).isWarning)
    }

    // ---- timeFormatted ----

    @Test func timeFormattedDisplaysMmSsFor1500Seconds() {
        #expect(TimerState(remainingSeconds: 1500).timeFormatted == "25:00")
    }

    @Test func timeFormattedPadsSingleDigitSeconds() {
        #expect(TimerState(remainingSeconds: 61).timeFormatted == "01:01")
    }

    @Test func timeFormattedShowsZeroWhenNoTimeRemains() {
        #expect(TimerState(remainingSeconds: 0).timeFormatted == "00:00")
    }

    // ---- elapsedSeconds ----

    @Test func elapsedSecondsEqualsTotalMinusRemaining() {
        #expect(TimerState(totalSeconds: 300, remainingSeconds: 100).elapsedSeconds == 200)
    }

    // ---- Phase helpers ----

    @Test func phaseHelpers() {
        #expect(TimerPhase.focus.isFocus)
        #expect(TimerPhase.break.isBreak)
        #expect(TimerPhase.idle.isIdle)
        #expect(!TimerPhase.idle.isFocus)
    }
}
