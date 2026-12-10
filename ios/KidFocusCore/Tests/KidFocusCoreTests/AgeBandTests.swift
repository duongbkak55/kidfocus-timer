// Port của app/src/test/.../domain/model/AgeBandTest.kt
import Testing
@testable import KidFocusCore

struct AgeBandTests {
    @Test func idsAreOrderedForBothProfileAndLearningPickers() {
        #expect(AgeBand.orderedIds == ["2-3", "4-5", "5-6", "l1", "l2", "l3"])
        #expect(AgeBand.isValid("5-6"))
        #expect(!AgeBand.isValid("unknown"))
        #expect(AgeBand.normalize("5-6") == "5-6")
        #expect(AgeBand.normalize("unknown") == AgeBand.defaultId)
    }

    @Test func fiveToSixUsesPreschoolSleepAndFocusThresholds() {
        #expect(ScheduleThresholds.sleepMinutes["4-5"] == ScheduleThresholds.sleepMinutes["5-6"])
        #expect(ScheduleThresholds.focusMinutes["4-5"] == ScheduleThresholds.focusMinutes["5-6"])
    }
}
