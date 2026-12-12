// Port của app/src/test/.../domain/model/FocusTimePolicyTest.kt
import Testing
@testable import KidFocusCore

struct FocusTimePolicyTests {
    private func focus(_ minutes: Int, remaining: Int? = nil, paused: Bool = false) -> TimerState {
        TimerState(
            phase: .focus,
            totalSeconds: minutes * 60,
            remainingSeconds: remaining ?? minutes * 60,
            isRunning: !paused,
            isPaused: paused
        )
    }

    @Test func selectionUsesFiveMinuteStepsAndCaps() {
        #expect(FocusTimePolicy.selection(1) == 5)
        #expect(FocusTimePolicy.selectionStep(45, direction: 1) == 50)
        #expect(FocusTimePolicy.selectionStep(5, direction: -1) == 5)
        #expect(FocusTimePolicy.selectionStep(120, direction: 1) == 120)
    }

    @Test func runningAndPausedExtensionsMoveFinishTimeWithoutReducingElapsedTime() {
        let running = focus(50, remaining: 49 * 60)
        let first = FocusTimePolicy.extend(running, TimerSettings())!
        let second = FocusTimePolicy.extend(first, TimerSettings())!
        #expect(second.totalSeconds == 60 * 60)
        #expect(second.remainingSeconds == 59 * 60)
        #expect(second.elapsedSeconds == 60)
        #expect(second.extendedMinutes == 10)
        let paused = TimerState(
            phase: second.phase, totalSeconds: second.totalSeconds,
            remainingSeconds: second.remainingSeconds, isRunning: false, isPaused: true,
            completedFocusSessions: second.completedFocusSessions,
            extendedMinutes: second.extendedMinutes)
        #expect(FocusTimePolicy.extend(paused, TimerSettings())!.totalSeconds == 65 * 60)
    }

    @Test func disabledPerSessionAndTotalCapsRejectExtraTime() {
        let state = focus(90, remaining: 90 * 60, paused: false)
        var extended = state
        extended.extendedMinutes = 30
        #expect(FocusTimePolicy.blocked(extended, TimerSettings()) == .sessionLimit)
        #expect(FocusTimePolicy.extend(focus(30), TimerSettings(allowChildExtendFocus: false)) == nil)
        #expect(FocusTimePolicy.extend(focus(30), TimerSettings(maxExtraFocusMinutes: 0)) == nil)
        #expect(FocusTimePolicy.blocked(focus(120), TimerSettings(maxExtraFocusMinutes: 60)) == .totalLimit)
        #expect(FocusTimePolicy.extend(
            TimerState(phase: .break, totalSeconds: 300, remainingSeconds: 300, isRunning: true),
            TimerSettings()) == nil)
    }
}
