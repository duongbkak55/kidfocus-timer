// Port của app/src/test/.../domain/schedule/ScheduleTimelineTest.kt
import Testing
@testable import KidFocusCore

struct ScheduleTimelineTests {
    private let days = Set(DayOfWeek.allCases)

    private func anchorCount(_ timeline: ScheduleTimeline, kind: ScheduleTimelineItem.Kind) -> Int {
        timeline.items.filter { item in
            if case .anchor(let k, _, _, _) = item { return k == kind }
            return false
        }.count
    }

    @Test func dynamicBoundsAndReadOnlySchoolSleepExistWithoutTasks() throws {
        let anchors = ScheduleAnchors(
            wake: Dictionary(uniqueKeysWithValues: days.map { ($0, ClockTime(hour: 5, minute: 30)) }),
            bed: Dictionary(uniqueKeysWithValues: days.map { ($0, ClockTime(hour: 22, minute: 30)) }),
            school: [Block(days: days, start: ClockTime(hour: 7, minute: 0), end: ClockTime(hour: 16, minute: 0), label: "School")]
        )
        let timeline = buildScheduleTimeline([], anchors, .monday)
        #expect(timeline.start == 330)
        #expect(timeline.end == 1350)
        #expect(anchorCount(timeline, kind: .sleep) == 2)
        #expect(timeline.items.contains { item in
            if case .anchor(let kind, _, _, _) = item { return kind == .school }
            return false
        })
    }

    @Test func bedAfterMidnightExtendsThroughNextDayAndSundayWrapsMonday() throws {
        let anchors = ScheduleAnchors(
            wake: Dictionary(uniqueKeysWithValues: days.map { ($0, ClockTime(hour: 6, minute: 15)) }),
            bed: Dictionary(uniqueKeysWithValues: days.map { ($0, ClockTime(hour: 0, minute: 30)) })
        )
        let timeline = buildScheduleTimeline([], anchors, .sunday)
        #expect(timeline.end == 1470)
        #expect(timeline.items.contains { item in
            if case .anchor(_, let start, let end, _) = item { return start == 1470 && end == 1815 }
            return false
        })
    }

    @Test func overlappingTasksDoNotProduceFalseFreeSlots() {
        let a = ScheduledTask(id: 1, taskType: .custom, name: "A", emoji: "", hour: 8, minute: 0,
                              daysOfWeek: [2], focusDurationMinutes: 120, breakDurationMinutes: 0)
        let b = ScheduledTask(id: 2, taskType: .custom, name: "B", emoji: "", hour: 8, minute: 30,
                              daysOfWeek: [2], focusDurationMinutes: 30, breakDurationMinutes: 0)
        let timeline = buildScheduleTimeline([a, b], ScheduleAnchors(), .monday)
        #expect(timeline.items.allSatisfy { item in
            if case .gap(let start, _) = item { return !(480...599).contains(start) }
            return true
        })
    }
}
