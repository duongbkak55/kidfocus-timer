// Port của app/src/test/.../domain/schedule/ScheduleAdvisorTest.kt
import Testing
@testable import KidFocusCore

struct ScheduleAdvisorTests {
    private let monday = DayOfWeek.monday
    private let sunday = DayOfWeek.sunday
    private let today = CalendarDate(year: 2026, month: 9, day: 28)
    private let advisor = ScheduleAdvisor()

    private func hours(wake: String = "06:15", bed: String = "21:15") throws -> ScheduleAnchors {
        let wakeTime = try ClockTime.parse(wake)
        let bedTime = try ClockTime.parse(bed)
        return ScheduleAnchors(
            wake: Dictionary(uniqueKeysWithValues: DayOfWeek.allCases.map { ($0, wakeTime) }),
            bed: Dictionary(uniqueKeysWithValues: DayOfWeek.allCases.map { ($0, bedTime) })
        )
    }

    private func task(
        id: Int64 = 1, type: TaskType = .custom, start: String = "18:00", duration: Int = 30,
        days: Set<DayOfWeek> = [.monday], enabled: Bool = true, breakMinutes: Int = 0
    ) throws -> ScheduledTask {
        let time = try ClockTime.parse(start)
        return ScheduledTask(
            id: id, taskType: type, name: "Task", emoji: "",
            hour: time.hour, minute: time.minute,
            daysOfWeek: DayCodec.toCalendar(days),
            focusDurationMinutes: duration, breakDurationMinutes: breakMinutes, enabled: enabled)
    }

    private func findings(
        _ rule: RuleId, anchors: ScheduleAnchors? = nil, tasks: [ScheduledTask] = []
    ) throws -> [Finding] {
        advisor.advise(tasks, try (anchors ?? hours()), "l1", today: today).filter { $0.ruleId == rule }
    }

    @Test func canonicalWeekday2230BedtimeYieldsHighSleepShortage() throws {
        let base = try hours()
        let anchors = ScheduleAnchors(
            wake: base.wake,
            bed: Dictionary(uniqueKeysWithValues: DayOfWeek.allCases.prefix(5).map {
                ($0, ClockTime(hour: 22, minute: 30))
            })
        )
        let found = try findings(.sleepShort, anchors: anchors)
        #expect(found.count == 5)
        #expect(found.allSatisfy { $0.severity == .high && $0.params["actual"] == 465 })
        if case .setBed(let times)? = found.first?.suggestion {
            #expect(times[monday] == ClockTime(hour: 21, minute: 15))
        } else {
            Issue.record("expected SetBed suggestion")
        }
    }

    @Test func sleepAtExactThresholdPassesAndSundayUsesMondayWake() throws {
        #expect(try! findings(.sleepShort).isEmpty)
        let anchors = ScheduleAnchors(
            wake: [.monday: ClockTime(hour: 6, minute: 15)],
            bed: [.sunday: ClockTime(hour: 22, minute: 30)]
        )
        #expect(try! findings(.sleepShort, anchors: anchors).single().days == [sunday])
    }

    @Test func afterMidnightBedtimeAndAgeThresholds() throws {
        let anchors = try hours(bed: "00:30")
        #expect(try! findings(.sleepShort, anchors: anchors).first?.params["actual"] == 345)
        for (age, min) in [("2-3", 660), ("4-5", 600), ("l1", 540), ("l2", 540), ("l3", 540)] {
            let found = advisor.advise([], anchors, age, today: today).first { $0.ruleId == .sleepShort }
            #expect(found?.params["minimum"] == min)
        }
    }

    @Test func jetlagOver60MinutesProducesFinding() throws {
        var base = try hours()
        base.bed[.saturday] = ClockTime(hour: 22, minute: 16)
        base.bed[.sunday] = ClockTime(hour: 22, minute: 16)
        #expect(try! findings(.socialJetlag, anchors: base).single().params["difference"] == 61)
    }

    @Test func jetlagBoundaryAndCircularMidnightAreHandled() throws {
        let weekday = try hours(bed: "23:30")
        var anchors = weekday
        anchors.bed[.saturday] = ClockTime(hour: 0, minute: 30)
        anchors.bed[.sunday] = ClockTime(hour: 0, minute: 30)
        #expect(try! findings(.socialJetlag, anchors: anchors).isEmpty)
    }

    @Test func learningScreenCrossingMidnightBeforeBedIsFound() throws {
        let screen = try task(type: .learningGames, start: "23:50", duration: 30, days: [sunday])
        let anchors = try hours(bed: "00:30")
        #expect(try! findings(.screenBeforeBed, anchors: anchors, tasks: [screen])
            .contains { $0.days.contains(sunday) })
    }

    @Test func screenEndingExactlyAnHourBeforeBedAndDisabledScreenPass() throws {
        let screen = try task(type: .tvTime, start: "19:45", duration: 30)
        #expect(try! findings(.screenBeforeBed, tasks: [screen]).isEmpty)
        let disabled = try task(type: .tvTime, start: "20:45", duration: 60, enabled: false)
        #expect(try! findings(.screenBeforeBed, tasks: [disabled]).isEmpty)
    }

    @Test func overlapAcrossSundayMondayAndSchoolIsFound() throws {
        let late = try task(id: 1, start: "23:50", duration: 30, days: [sunday])
        let early = try task(id: 2, start: "00:05", days: [monday])
        let found = try findings(.overlap, tasks: [late, early])
        #expect(found.contains { $0.days.contains(monday) && $0.taskIds == [1, 2] })
        let base = try hours()
        let school = ScheduleAnchors(
            wake: base.wake, bed: base.bed,
            school: [Block(days: [monday], start: ClockTime(hour: 7, minute: 0), end: ClockTime(hour: 16, minute: 0), label: "School")])
        #expect(try! findings(.overlap, anchors: school, tasks: [try task(start: "15:55")]).single().taskIds == [1])
    }

    @Test func touchingTasksDoNotOverlapIncludingBreakBoundary() throws {
        let a = try task(start: "18:00", duration: 30, breakMinutes: 5)
        let b = try task(id: 2, start: "18:35")
        #expect(try! findings(.overlap, tasks: [a, b]).isEmpty)
    }

    @Test func homeworkCrossingMidnightIsLateAndSuggestedStartCoversLongDuration() throws {
        let homework = try task(type: .homework, start: "23:40", duration: 60)
        let anchors = try hours(bed: "00:30")
        let found = try findings(.lateHomework, anchors: anchors, tasks: [homework]).single()
        if case .moveTask(_, _, let start)? = found.suggestion {
            #expect(start == ClockTime(hour: 22, minute: 30))
        } else {
            Issue.record("expected MoveTask suggestion")
        }
    }

    @Test func earlyMondayActivityIsCheckedAgainstSundayNightWithoutMovingWrongOccurrence() throws {
        let homework = try task(start: "00:15", duration: 30, days: [monday])
        let anchors = try hours(bed: "00:30")
        let late = try findings(.lateHomework, anchors: anchors, tasks: [homework])
        #expect(late.contains { $0.days.contains(sunday) })
        #expect(late.first { $0.days.contains(sunday) }?.suggestion == nil)
    }

    @Test func homeworkEndsAtCutoffPassesAndSuggestionRemovesLateFinding() throws {
        #expect(try! findings(.lateHomework, tasks: [try task(start: "19:45")]).isEmpty)
        let homework = try task(start: "20:30", duration: 60)
        guard case .moveTask(_, _, let move)? = try findings(.lateHomework, tasks: [homework]).single().suggestion else {
            Issue.record("expected MoveTask suggestion"); return
        }
        let moved = try task(start: "20:30", duration: 60)
        var fixed = moved
        fixed.hour = move.hour
        fixed.minute = move.minute
        #expect(try! findings(.lateHomework, tasks: [fixed]).isEmpty)
    }

    @Test func focusExceedsThresholdByOneMinuteFailsForEveryAgeBand() throws {
        for (age, limit) in ScheduleThresholds.focusMinutes {
            let found = advisor.advise([try task(duration: limit + 1)], try hours(), age, today: today)
            #expect(found.contains { $0.ruleId == .focusTooLong })
        }
    }

    @Test func focusExactThresholdAndDisabledLongSessionPass() throws {
        #expect(try! findings(.focusTooLong, tasks: [try task(duration: 30), try task(id: 2, duration: 90, enabled: false)]).isEmpty)
    }

    @Test func testPracticeMayRunTo120MinutesWithoutFocusLengthFinding() throws {
        #expect(try! findings(.focusTooLong, tasks: [try task(type: .testPractice, duration: 120)]).isEmpty)
    }

    @Test func noFreeTimeOutsideSchoolFails() throws {
        var anchors = try hours(wake: "07:00", bed: "20:00")
        anchors.school = [Block(days: [monday], start: ClockTime(hour: 7, minute: 30), end: ClockTime(hour: 19, minute: 30), label: "School")]
        #expect(try! findings(.noFreeTime, anchors: anchors).single().days == [monday])
    }

    @Test func sixtyMinuteGapPassesAndMissingAnchorsDoNotInventFreeTimeFindings() throws {
        var anchors = try hours(wake: "07:00", bed: "20:00")
        anchors.school = [Block(days: [monday], start: ClockTime(hour: 8, minute: 0), end: ClockTime(hour: 19, minute: 30), label: "School")]
        #expect(try! findings(.noFreeTime, anchors: anchors).isEmpty)
        #expect(try! findings(.noFreeTime, anchors: ScheduleAnchors()).isEmpty)
    }

    private func routine() -> RoutinePattern {
        RoutinePattern(id: 42, days: Set(DayOfWeek.allCases), deadlineMinutes: 7 * 60, createdDate: today.minusDays(30))
    }

    @Test func threeLateMorningDatesCountButDuplicateObservationsCountOnce() {
        let completions = (0...6).map { RoutineObservation(routineId: 42, date: today.minusDays($0), status: $0 < 3 ? "LATE" : "ON_TIME") }
        let found = advisor.advise([], try! hours(), "l1", routines: [routine()], completions: completions + [completions[0]], today: today, nowMinute: 8 * 60)
        #expect(found.single { $0.ruleId == .morningLatePattern }.params["count"] == 3)
    }

    @Test func twoLateDatesPassAndOlderThanSevenDaysExcluded() {
        let completions = (0...13).map { RoutineObservation(routineId: 42, date: today.minusDays($0), status: ($0 < 2 || $0 > 6) ? "LATE" : "ON_TIME") }
        let found = advisor.advise([], try! hours(), "l1", routines: [routine()], completions: completions, today: today, nowMinute: 8 * 60)
        #expect(!found.contains { $0.ruleId == .morningLatePattern })
    }

    @Test func missingOccurrencesInferredOnlySinceCreationAndAfterDeadline() {
        let fresh = RoutinePattern(id: 42, days: Set(DayOfWeek.allCases), deadlineMinutes: 7 * 60, createdDate: today.minusDays(3))
        let completions = [RoutineObservation(routineId: 42, date: fresh.createdDate, status: "ON_TIME")]
        let early = advisor.advise([], try! hours(), "l1", routines: [fresh], completions: completions, today: today, nowMinute: 6 * 60)
        #expect(!early.contains { $0.ruleId == .morningLatePattern })
        let late = advisor.advise([], try! hours(), "l1", routines: [fresh], completions: completions, today: today, nowMinute: 8 * 60)
        #expect(late.single { $0.ruleId == .morningLatePattern }.params["count"] == 3)
    }

    @Test func morningRoutineWithNoCompletionDoesNotInferSevenMissedDays() {
        let found = advisor.advise([], try! hours(), "l1", routines: [routine()], today: today, nowMinute: 8 * 60)
        #expect(!found.contains { $0.ruleId == .morningLatePattern })
    }

    @Test func onlyThisRoutineCompletionWithinFourteenDayWindowEnablesMorningEvaluation() {
        let firstDay = RoutineObservation(routineId: 42, date: today.minusDays(13), status: "ON_TIME")
        let found = advisor.advise([], try! hours(), "l1", routines: [routine()], completions: [firstDay], today: today, nowMinute: 8 * 60)
        #expect(found.single { $0.ruleId == .morningLatePattern }.params["count"] == 7)
        for bad in [
            RoutineObservation(routineId: 42, date: today.minusDays(14), status: "ON_TIME"),
            RoutineObservation(routineId: 42, date: today.plusDays(1), status: "ON_TIME"),
            RoutineObservation(routineId: 43, date: today.minusDays(13), status: "ON_TIME"),
        ] {
            let result = advisor.advise([], try! hours(), "l1", routines: [routine()], completions: [bad], today: today, nowMinute: 8 * 60)
            #expect(!result.contains { $0.ruleId == .morningLatePattern })
        }
    }

    @Test func unknownAgeBandFallsBackTo4to5SleepAndFocusThresholds() throws {
        let tasks = [try task(duration: 21)]
        let anchors = try hours(bed: "22:30")
        let expected = advisor.advise(tasks, anchors, "4-5", today: today)
        for ageBand in ["legacy", "", "unknown"] {
            let found = advisor.advise(tasks, anchors, ageBand, today: today)
            #expect(found == expected)
            #expect(found.first { $0.ruleId == .sleepShort }?.params["minimum"] == 600)
            #expect(found.single { $0.ruleId == .focusTooLong }.params["maximum"] == 20)
        }
    }
}
