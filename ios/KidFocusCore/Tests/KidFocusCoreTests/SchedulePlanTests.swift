// Port của app/src/test/.../domain/schedule/SchedulePlanTest.kt
import Testing
@testable import KidFocusCore

struct SchedulePlanTests {
    private let today = CalendarDate(year: 2026, month: 9, day: 28)
    private let anchors = ScheduleAnchors(
        wake: [.monday: ClockTime(hour: 6, minute: 0)],
        bed: [.monday: ClockTime(hour: 22, minute: 30), .tuesday: ClockTime(hour: 22, minute: 15)]
    )

    @Test func fifteenMinuteStepsEvery3CalendarDaysReachExactTargetAcrossDifferentInitialHours() throws {
        var plan = try SchedulePlan.create(.bed, days: [.monday, .tuesday], target: ClockTime(hour: 21, minute: 30), anchors: anchors, today: today)
        #expect(plan.totalSteps == 4)
        #expect(plan.timesAt(step: 1)[.monday] == ClockTime(hour: 22, minute: 15))
        #expect(plan.timesAt(step: 1)[.tuesday] == ClockTime(hour: 22, minute: 0))
        #expect(plan.due(today))
        #expect(!plan.due(today.minusDays(1)))
        #expect(try! SchedulePlanJson.fromMap(SchedulePlanJson.toMap(plan)) == plan)
        var hours = anchors
        for step in 1...4 {
            #expect(plan.matches(hours))
            // Kotlin: hours.bed + plan.timesAt(step) — vế phải thắng khi trùng key.
            hours.bed = hours.bed.merging(plan.timesAt(step: step)) { _, new in new }
            let next = plan.advanced(today.plusDays((step - 1) * 3))
            if step < 4 {
                plan = next!
                #expect(plan.nextStep == step + 1)
                #expect(!plan.due(today.plusDays((step - 1) * 3)))
            } else {
                #expect(next == nil)
            }
        }
        #expect(hours.bed.values.allSatisfy { $0 == ClockTime(hour: 21, minute: 30) })
    }

    @Test func midnightUsesShortTimeDistanceAndLateApplyWaits3MoreDaysWithoutCatchup() throws {
        let midnight = ScheduleAnchors(
            wake: anchors.wake,
            bed: [.sunday: ClockTime(hour: 0, minute: 15)]
        )
        let plan = try SchedulePlan.create(.bed, days: [.sunday], target: ClockTime(hour: 23, minute: 15), anchors: midnight, today: today)
        #expect(plan.totalSteps == 4)
        #expect(plan.timesAt(step: 1)[.sunday] == .midnight)
        #expect(plan.timesAt(step: 2)[.sunday] == ClockTime(hour: 23, minute: 45))
        #expect(plan.advanced(today.plusDays(10))?.nextOn == today.plusDays(13))
    }

    @Test func wakePlansManualEditMismatchUnrelatedAnchorsAndFinalFractionalStep() throws {
        let plan = try SchedulePlan.create(.wake, days: [.monday], target: ClockTime(hour: 6, minute: 40), anchors: anchors, today: today)
        #expect(plan.totalSteps == 3)
        #expect(plan.timesAt(step: 3)[.monday] == ClockTime(hour: 6, minute: 40))
        #expect(plan.matches(ScheduleAnchors(wake: anchors.wake, bed: [:])))
        #expect(!plan.matches(ScheduleAnchors(
            wake: [.monday: ClockTime(hour: 6, minute: 1)], bed: anchors.bed)))
        expectThrows {
            _ = try SchedulePlan.create(.bed, days: [.sunday], target: ClockTime(hour: 21, minute: 0), anchors: anchors, today: today)
        }
    }
}
