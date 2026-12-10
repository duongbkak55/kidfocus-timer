// Port của app/src/test/.../domain/daylog/ActualScheduleAdvisorTest.kt
import Foundation
import Testing
@testable import KidFocusCore

struct ActualScheduleAdvisorTests {
    private let today = CalendarDate(year: 2026, month: 9, day: 28) // Thứ hai
    private let task = ScheduledTask(
        id: 42, taskType: .homework, name: "Homework", emoji: "x", hour: 19, minute: 0,
        daysOfWeek: Set(1...7), focusDurationMinutes: 30, breakDurationMinutes: 5
    )
    private let anchors = ScheduleAnchors(
            wake: Dictionary(uniqueKeysWithValues: DayOfWeek.allCases.map { ($0, ClockTime(hour: 6, minute: 0)) }),
            bed: Dictionary(uniqueKeysWithValues: DayOfWeek.allCases.map { ($0, ClockTime(hour: 22, minute: 0)) })
        )

    private func log(
        _ date: CalendarDate, _ start: Int = 1140, _ end: Int? = 1170,
        _ category: DayLogCategory = .study, _ taskId: Int64? = 42
    ) -> DayLogEntry {
        DayLogEntry(
            profileId: "child", date: date, taskId: taskId, name: "Actual private activity",
            category: category, startMinute: start, endMinute: end, source: .ai, createdAt: 1000
        )
    }

    @Test func bedtimeNeedsThreeRecordedDaysAtLeastThirtyMinutesLateAcrossWeekBoundary() {
        let bed = (1...3).map { log(today.minusDays($0), 1350, nil, .sleep, nil) }
        #expect(!ActualScheduleAdvisor.evaluate([task], anchors, Array(bed.prefix(2)), today: today)
            .findings.contains { $0.ruleId == .bedDrift })
        let result = ActualScheduleAdvisor.evaluate([task], anchors, bed, today: today)
        #expect(result.findings.single { $0.ruleId == .bedDrift }.severity == .high)
        #expect(result.stats.bedLateDays == 3)
        #expect(result.stats.recordedDays == 3)
        #expect(!ActualScheduleAdvisor.evaluate([task], anchors, bed.map {
            var e = $0; e.startMinute = 1349; return e
        }, today: today).findings.contains { $0.ruleId == .bedDrift })
    }

    @Test func overnightBedtimeAndDeletedOrOldLogsRespectTheSevenDayWindow() {
        let overnight = (1...3).map { log(today.minusDays($0 - 1), 30, nil, .sleep, nil) }
        let result = ActualScheduleAdvisor.evaluate([], anchors, overnight, today: today)
        #expect(result.stats.bedLateDays == 3)
        #expect(result.findings.contains { $0.ruleId == .bedDrift })
        #expect(ActualScheduleAdvisor.evaluate([], anchors, overnight.map {
            var e = $0; e.deleted = true; return e
        }, today: today).findings.isEmpty)
        #expect(ActualScheduleAdvisor.evaluate([], anchors, overnight.map {
            var e = $0; e.date = e.date.minusDays(20); return e
        }, today: today).findings.isEmpty)
    }

    @Test func overrunsAreStrictlyAbove150PercentAndCountOccurrencesRatherThanDuplicateEntries() {
        let rows = (1...3).map { log(today.minusDays($0), 1140, 1186) }
        let result = ActualScheduleAdvisor.evaluate([task], ScheduleAnchors(), rows, today: today)
        #expect(result.findings.single { $0.ruleId == .taskOverrun }.severity == .medium)
        #expect(result.stats.tasks.single().overrun == 3)
        #expect(ActualScheduleAdvisor.evaluate([task], ScheduleAnchors(), rows.map {
            var e = $0; e.endMinute = 1185; return e
        }, today: today).findings.isEmpty)
        #expect(ActualScheduleAdvisor.evaluate([task], ScheduleAnchors(), rows.map {
            var e = $0; e.endMinute = nil; return e
        }, today: today).findings.isEmpty)
        let repeated = rows.map { var e = $0; e.date = today.minusDays(1); return e }
        #expect(!ActualScheduleAdvisor.evaluate([task], ScheduleAnchors(), repeated, today: today)
            .findings.contains { $0.ruleId == .taskOverrun })
    }

    @Test func voluntaryExtraTimeDoesNotCountAsTaskOverrun() {
        let rows = (1...3).map {
            var e = log(today.minusDays($0), 1140, 1186)
            e.source = .timer
            return e
        }
        let extensions = Dictionary(uniqueKeysWithValues: rows.map { ($0.id, 20) })
        let result = ActualScheduleAdvisor.evaluate(
            [task], ScheduleAnchors(), rows, today: today, extendedMinutesByLogId: extensions)
        #expect(result.stats.tasks.single().overrun == 0)
        #expect(!result.findings.contains { $0.ruleId == .taskOverrun })
        let smaller = Dictionary(uniqueKeysWithValues: rows.map { ($0.id, 15) })
        #expect(ActualScheduleAdvisor.evaluate(
            [task], ScheduleAnchors(), rows, today: today,
            extendedMinutesByLogId: smaller).stats.tasks.single().overrun == 3)
        let manual = rows.map { var e = $0; e.source = .manual; return e }
        #expect(ActualScheduleAdvisor.evaluate(
            [task], ScheduleAnchors(), manual, today: today,
            extendedMinutesByLogId: extensions).stats.tasks.single().overrun == 3)
    }

    @Test func onlyDueTasksOnRecordedDaysCanBeSkippedAndPayloadContainsOnlyAggregateAliasStats() {
        #expect(ActualScheduleAdvisor.evaluate([task], ScheduleAnchors(), [], today: today).findings.isEmpty)
        let incidental = (1...3).map { log(today.minusDays($0), 600, 630, .other, nil) }
        let result = ActualScheduleAdvisor.evaluate([task], ScheduleAnchors(), incidental, today: today)
        #expect(result.findings.single { $0.ruleId == .oftenSkipped }.params["count"] == 3)
        let pending = ActualScheduleAdvisor.evaluate(
            [task], ScheduleAnchors(), [log(today, 600, 630, .other, nil)], today: today, nowMinute: 600)
        #expect(pending.stats.tasks.single().missed == 0)
        let refs: AdviceRefs = ["t0": Dictionary(uniqueKeysWithValues: DayOfWeek.allCases.map { ($0, Int64(42)) })]
        let payload = result.stats.payload(refs)
        #expect(Set(payload.keys) == ["recordedDays", "bedLateDays", "tasks"])
        let text = String(describing: payload)
        #expect(!text.contains("private"))
        #expect(!text.contains("child"))
        #expect(!text.contains("2026"))
        let tasksPayload = payload["tasks"] as! [[String: Any]]
        #expect(tasksPayload.single()["taskRef"] as? String == "t0")
    }

    @Test func schoolOnlyRecordsDoNotCountAsChildTimingOrMissedTasks() {
        let school = (1...3).map { log(today.minusDays($0), 480, 720, .school, nil) }
        let result = ActualScheduleAdvisor.evaluate([task], anchors, school, today: today)
        #expect(result.stats.recordedDays == 0)
        #expect(result.stats.tasks.isEmpty)
        #expect(!result.findings.contains { $0.ruleId == .oftenSkipped })
        let withHomework = ActualScheduleAdvisor.evaluate(
            [task], anchors, school + [log(today.minusDays(1))], today: today)
        #expect(withHomework.stats.recordedDays == 1)
        #expect(withHomework.stats.tasks.single().completed == 1)
    }

    @Test func studyLoggedDuringSchoolHoursIsExcludedEvenWithoutSchoolCategory() {
        let friday = today.minusDays(3)
        let schoolHours = ScheduleAnchors(
            wake: anchors.wake,
            bed: anchors.bed,
            school: [Block(days: [.friday], start: ClockTime(hour: 8, minute: 0), end: ClockTime(hour: 12, minute: 0), label: "School")]
        )
        let schoolTask = ScheduledTask(
            id: 77, taskType: .homework, name: "Homework", emoji: "x", hour: 9, minute: 0,
            daysOfWeek: [DayCodec.toCalendar(.friday)], focusDurationMinutes: 30, breakDurationMinutes: 5
        )
        let atSchool = log(friday, 540, 600, .study, 77)
        let schoolOnly = ActualScheduleAdvisor.evaluate([schoolTask], schoolHours, [atSchool], today: today)
        #expect(schoolOnly.stats.recordedDays == 0)
        #expect(!ActualScheduleAdvisor.hasTimingEvidence(schoolHours, [atSchool], today))
        let withHomework = ActualScheduleAdvisor.evaluate(
            [task, schoolTask], schoolHours, [atSchool, log(friday)], today: today)
        #expect(withHomework.stats.recordedDays == 1)
        #expect(withHomework.stats.tasks.map { $0.taskId } == [42])
        #expect(ActualScheduleAdvisor.hasTimingEvidence(schoolHours, [atSchool, log(friday)], today))
    }
}
