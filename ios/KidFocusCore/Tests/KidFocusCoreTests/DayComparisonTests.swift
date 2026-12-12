// Port của app/src/test/.../domain/daylog/DayComparisonTest.kt
import Testing
@testable import KidFocusCore

struct DayComparisonTests {
    private let monday = CalendarDate(year: 2026, month: 9, day: 28) // Thứ hai

    private func task(
        id: Int64 = 42, hour: Int = 18, minute: Int = 0,
        days: Set<Int> = [DayCodec.toCalendar(.monday)]
    ) -> ScheduledTask {
        ScheduledTask(
            id: id, taskType: .homework, name: "Homework", emoji: "x", hour: hour, minute: minute,
            daysOfWeek: days, focusDurationMinutes: 30, breakDurationMinutes: 5
        )
    }

    private func entry(
        _ start: Int, _ end: Int?, date: CalendarDate? = nil,
        taskId: Int64? = 42, category: DayLogCategory = .study
    ) -> DayLogEntry {
        DayLogEntry(
            profileId: "default", date: date ?? monday, taskId: taskId, name: "Homework",
            category: category, startMinute: start, endMinute: end, source: .manual, createdAt: 1000
        )
    }

    private func week(
        _ rows: [DayLogEntry], tasks: [ScheduledTask]? = nil, anchors: ScheduleAnchors = ScheduleAnchors()
    ) -> WeekComparison {
        compareWeek(monday, tasks ?? [task()], anchors, rows, today: monday.plusDays(7))
    }

    @Test func equalVersionEditsConvergeAndDeletesAlwaysWin() {
        let a = entry(600, 630)
        var b = a
        b.name = "Other"
        #expect(newerDayLog(a, b) == newerDayLog(b, a))
        var bDeleted = b
        bDeleted.deleted = true
        #expect(newerDayLog(a, bDeleted).deleted)
        #expect(newerDayLog(bDeleted, a).deleted)
    }

    @Test func dayLogCloudRoundTripPreservesEntry() throws {
        var skip = entry(1080, nil)
        skip.source = .skip
        try skip.validate()
        let restored = DayLogCloud.fromCloud(skip.id, DayLogCloud.toCloud(skip))
        #expect(restored == skip)
    }

    @Test func unrecordedDaysAreNeverMissedOrInTheDenominator() {
        let result = week([])
        #expect(result.summary.recordedDays == 0)
        #expect(result.summary.completedPercent == nil)
        #expect(result.days[0].rows[0].status == .noData)
    }

    @Test func toleranceIncludesBothTenMinuteEdges() {
        for delta in [-10, 0, 10] {
            #expect(week([entry(1080 + delta, 1110 + delta)]).days[0].rows[0].status == .onTime)
        }
        #expect(week([entry(1091, 1121)]).days[0].rows[0].status == .late)
        #expect(week([entry(1069, 1099)]).days[0].rows[0].status == .early)
    }

    @Test func durationIsComparedToFocusAndMissingOnlyOnRecordedDays() {
        #expect(week([entry(1080, 1125)]).days[0].rows[0].durationDelta == 15)
        #expect(week([entry(1080, 1095)]).days[0].rows[0].durationDelta == -15)
        let result = week([entry(600, 610, taskId: nil)])
        #expect(result.days[0].rows[0].status == .missed)
        #expect(result.days[0].incidental.count == 1)
        #expect(result.summary.completedPercent == 0)
    }

    @Test func openTimerIsNotCompletedAndTombstonesDoNotCountAsData() {
        #expect(week([entry(1080, nil)]).summary.completedPercent == 0)
        var deleted = entry(1080, 1110)
        deleted.deleted = true
        #expect(week([deleted]).summary.recordedDays == 0)
    }

    @Test func skipMarksOnlyTodaysOccurrenceAndCanBeUndoneWithoutChangingWeeklyPlan() throws {
        var skip = entry(1080, nil)
        skip.source = .skip
        try skip.validate()
        let result = week([skip])
        #expect(result.days[0].rows.single().status == .skipped)
        #expect(result.days[0].incidental.isEmpty)
        #expect(result.summary.completedPercent == 0)
        let another = task(id: 43, hour: 20)
        let twoTasks = week([skip], tasks: [task(), another]).days[0].rows
        #expect(twoTasks.single { $0.plan.taskId == 43 }.status == .noData)
        #expect(compareWeek(monday.plusDays(7), [task()], ScheduleAnchors(), [skip], today: monday.plusDays(14))
            .days[0].rows.single().status == .noData)
        var skipDeleted = skip
        skipDeleted.deleted = true
        #expect(week([skipDeleted]).days[0].rows.single().status == .noData)
        #expect(week([skip, entry(1080, 1110)]).days[0].rows.single().status == .onTime)
        #expect(planForDate(monday.plusDays(7), [task()], ScheduleAnchors()).count == 1)
    }

    @Test func futureTasksOnRecordedTodayAreNotMissed() {
        let result = compareWeek(
            monday, [task()], ScheduleAnchors(), [entry(600, 610, taskId: nil)], today: monday, nowMinute: 700)
        #expect(result.days[0].rows[0].status == .noData)
    }

    @Test func recurringPlanDoesNotChangeWhenViewingAnotherWeek() {
        let t = task(hour: 23, minute: 50, days: [DayCodec.toCalendar(.tuesday), DayCodec.toCalendar(.thursday)])
        let first = planForDate(monday.plusDays(1), [t], ScheduleAnchors())
        let next = planForDate(monday.plusDays(8), [t], ScheduleAnchors())
        #expect(first.map { var p = $0; p.date = next[0].date; return p } == next)
        #expect(first.single().startMinute == 1430)
        #expect(first.single().durationMinutes == 30)
        #expect(planForDate(monday, [t], ScheduleAnchors()).isEmpty)
    }

    @Test func sundayLateBedBelongsToMondayMorningAcrossWeekBoundary() {
        let a = ScheduleAnchors(
            wake: [.monday: ClockTime(hour: 6, minute: 15)],
            bed: [.sunday: ClockTime(hour: 0, minute: 30)]
        )
        let row = planForDate(monday, [], a).first { $0.category == .sleep }
        #expect(row?.startMinute == 30)
        #expect(row?.durationMinutes == 345)
        #expect(row?.date == monday)
    }

    @Test func sleepCanPairWithNextDaysActualWakeAndSummaryExcludesUnrecordedDays() {
        let a = ScheduleAnchors(
            wake: [.tuesday: ClockTime(hour: 6, minute: 15)],
            bed: [.monday: ClockTime(hour: 23, minute: 30)]
        )
        let sleep = entry(1410, nil, taskId: nil, category: .sleep)
        let wake = entry(360, 360, date: monday.plusDays(1), taskId: nil, category: .wake)
        let result = week([sleep, wake], tasks: [], anchors: a)
        #expect(result.summary.sleepDeficit == 15)
        #expect(result.summary.recordedDays == 2)
        #expect(result.summary.averageActualBed == 1410.0)
    }

    @Test func midnightLateStartMatchesThePreviousDaysTask() {
        let t = task(hour: 23, minute: 55)
        let result = week([entry(5, 35, date: monday.plusDays(1))], tasks: [t])
        #expect(result.days[0].rows[0].startDelta == 10)
        #expect(result.days[0].rows[0].status == .onTime)
    }

    @Test func incidentalEntriesAndLargestDifferencesAreStable() {
        let second = task(id: 43, hour: 20)
        let rows = [entry(1095, 1150), entry(1180, 1210, taskId: 43), entry(600, 610, taskId: nil)]
        let result = week(rows, tasks: [task(), second])
        #expect(result.days[0].incidental.count == 1)
        #expect(result.summary.biggestDrifts.first?.plan.taskId == 42)
        #expect(result.summary.averageStartDelay == 7.5)
    }
}
