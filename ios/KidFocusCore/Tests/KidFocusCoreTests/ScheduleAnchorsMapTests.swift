// Port của app/src/test/.../domain/schedule/ScheduleAnchorsMapTest.kt
import Foundation
import Testing
@testable import KidFocusCore

struct ScheduleAnchorsMapTests {
    @Test func cloudMapRoundTripPreservesWeekdayMidnightAndSchoolBlocks() throws {
        let anchors = ScheduleAnchors(
            wake: [.monday: try ClockTime.parse("06:15")],
            bed: [.sunday: try ClockTime.parse("00:30")],
            school: [Block(days: [.monday], start: try ClockTime.parse("07:15"), end: try ClockTime.parse("16:30"), label: "School")],
            commuteMinutes: 20
        )
        #expect(try! ScheduleJson.anchorsFromMap(ScheduleJson.anchorsMap(anchors)) == anchors)
    }

    @Test func invalidDaysTimeAndCommuteRejected() {
        expectThrows { _ = try ScheduleJson.anchorsFromMap(["wake": ["BAD": "06:15"]]) }
        expectThrows { _ = try ScheduleJson.anchorsFromMap(["bed": ["MONDAY": "24:01"]]) }
        expectThrows { _ = try ScheduleJson.anchorsFromMap(["commuteMinutes": 181]) }
    }
}
