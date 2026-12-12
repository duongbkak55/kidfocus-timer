// Kiểm thử tích hợp: ScheduleAdvisor.advise cộng thêm finding từ day log (đủ 14 rule).
import Testing
@testable import KidFocusCore

struct ScheduleAdvisorDayLogTests {
    private let today = CalendarDate(year: 2026, month: 9, day: 28)
    private let advisor = ScheduleAdvisor()

    @Test func ruleIdDayDayDu11RuleKhopAndroid() {
        // Android RuleId có đúng 11 case: 8 rule tĩnh của advisor + 3 rule day log.
        #expect(RuleId.allCases.count == 11)
        #expect(RuleId.allCases.map(\.rawValue).contains("BED_DRIFT"))
        #expect(RuleId.allCases.map(\.rawValue).contains("TASK_OVERRUN"))
        #expect(RuleId.allCases.map(\.rawValue).contains("OFTEN_SKIPPED"))
    }

    @Test func adviseAppendsDayLogFindingsAndKeepsSeverityOrder() {
        let task = ScheduledTask(
            id: 42, taskType: .homework, name: "Homework", emoji: "x", hour: 19, minute: 0,
            daysOfWeek: Set(1...7), focusDurationMinutes: 30, breakDurationMinutes: 5
        )
        let anchors = ScheduleAnchors(
            wake: Dictionary(uniqueKeysWithValues: DayOfWeek.allCases.map { ($0, ClockTime(hour: 6, minute: 0)) }),
            bed: Dictionary(uniqueKeysWithValues: DayOfWeek.allCases.map { ($0, ClockTime(hour: 22, minute: 0)) })
        )
        let bedLogs = (1...3).map {
            DayLogEntry(
                profileId: "child", date: today.minusDays($0), taskId: nil, name: "SLEEP",
                category: .sleep, startMinute: 1350, endMinute: nil, source: .ai, createdAt: 1000
            )
        }
        // Không có day log: không BED_DRIFT.
        let plain = advisor.advise([task], anchors, "l1", today: today)
        #expect(!plain.contains { $0.ruleId == .bedDrift })
        // Có day log: BED_DRIFT (HIGH) xuất hiện và đứng đầu theo severity.
        let merged = advisor.advise([task], anchors, "l1", today: today, actualEntries: bedLogs)
        let bedDrift = merged.filter { $0.ruleId == .bedDrift }
        #expect(bedDrift.count == 1)
        #expect(bedDrift.first?.severity == .high)
        #expect(merged.first?.severity == .high)
    }
}
