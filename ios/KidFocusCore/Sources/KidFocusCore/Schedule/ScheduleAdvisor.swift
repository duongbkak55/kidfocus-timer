// Port của domain/schedule/ScheduleAdvisor.kt (phần thuần logic).

import Foundation
// Dòng cuối của advise() gọi ActualScheduleAdvisor.evaluate(...) để bổ sung các finding
// từ day log (BED_DRIFT/TASK_OVERRUN/OFTEN_SKIPPED) — đúng như Android; với actualEntries
// rỗng thì evaluate() không sinh finding nào nên kết quả y hệt bản chỉ có 11 rule.

public struct ScheduleInterval: Sendable, Equatable {
    public var start: Int
    public var end: Int
    public var taskId: Int64?
    public var school: Block?
    public var occurrenceDay: DayOfWeek?

    public init(start: Int, end: Int, taskId: Int64? = nil, school: Block? = nil, occurrenceDay: DayOfWeek? = nil) {
        self.start = start
        self.end = end
        self.taskId = taskId
        self.school = school
        self.occurrenceDay = occurrenceDay
    }
}

/// Các khoảng lặp lại bao gồm cả hôm qua và ngày mai để xử lý biên nửa đêm và Chủ nhật/Thứ hai.
public func intervalsForDay(
    _ tasks: [ScheduledTask],
    _ anchors: ScheduleAnchors,
    _ day: DayOfWeek
) -> [ScheduleInterval] {
    var result: [ScheduleInterval] = []
    for offset in -1...1 {
        let occurrenceDay = day.plus(offset)
        for task in tasks where task.enabled && task.daysOfWeek.contains(DayCodec.toCalendar(occurrenceDay)) {
            let start = offset * 1440 + task.hour * 60 + task.minute
            result.append(ScheduleInterval(
                start: start,
                end: start + task.focusDurationMinutes + task.breakDurationMinutes,
                taskId: task.id,
                occurrenceDay: occurrenceDay
            ))
        }
        for block in anchors.school where block.days.contains(occurrenceDay) {
            let start = offset * 1440 + block.start.minutes
            var end = offset * 1440 + block.end.minutes
            if end <= start { end += 1440 }
            result.append(ScheduleInterval(
                start: start - anchors.commuteMinutes,
                end: end + anchors.commuteMinutes,
                school: block,
                occurrenceDay: occurrenceDay
            ))
        }
    }
    return result
}

public struct ScheduleAdvisor: Sendable {
    public init() {}

    /// Các task màn hình: bé học và luyện tập, chơi game, xem TV.
    public static let screenTaskTypes: Set<TaskType> = [.learningGames, .gameTime, .tvTime]

    public func advise(
        _ tasks: [ScheduledTask],
        _ anchors: ScheduleAnchors,
        _ ageBand: String,
        routines: [RoutinePattern] = [],
        completions: [RoutineObservation] = [],
        today: CalendarDate = .today(),
        nowMinute: Int = defaultNowMinute(),
        actualEntries: [DayLogEntry] = [],
        extendedMinutesByLogId: [String: Int] = [:]
    ) -> [Finding] {
        var findings: [Finding] = []
        let thresholds = AgeBand.fromId(ageBand) ?? .age4to5
        let minSleep = thresholds.minimumSleepMinutes
        let maxFocus = thresholds.maximumFocusMinutes
        let enabled = tasks.filter { $0.enabled }

        for day in DayOfWeek.allCases {
            let bed = anchors.bedMinute(day)
            let nextWake = anchors.wake[day.plus(1)].map { $0.minutes + 1440 }
            if let bed, let nextWake, nextWake - bed < minSleep {
                let suggestion: ScheduleChange? =
                    nextWake - minSleep >= (anchors.wake[day]?.minutes ?? 0)
                    ? .setBed([day: ClockTime.atMinute(nextWake - minSleep)])
                    : nil
                findings.append(Finding(
                    ruleId: .sleepShort,
                    severity: .high,
                    days: [day],
                    params: ["actual": max(nextWake - bed, 0), "minimum": minSleep],
                    suggestion: suggestion
                ))
            }
            let intervals = intervalsForDay(enabled, anchors, day)
            let dayTasks = enabled.filter { $0.daysOfWeek.contains(DayCodec.toCalendar(day)) }
            for task in dayTasks where task.taskType != .testPractice && task.focusDurationMinutes > maxFocus {
                findings.append(Finding(
                    ruleId: .focusTooLong,
                    severity: .low,
                    days: [day],
                    taskIds: [task.id],
                    params: ["maximum": maxFocus],
                    suggestion: .resizeTask(taskId: task.id, days: [day], durationMinutes: maxFocus)
                ))
            }
            if let bed {
                let wake = anchors.wake[day]?.minutes ?? 0
                for interval in intervals where interval.taskId != nil && interval.start >= wake && interval.start < (nextWake ?? 1440) {
                    guard let task = enabled.first(where: { $0.id == interval.taskId }) else { continue }
                    let focusEnd = interval.start + task.focusDurationMinutes
                    if task.taskType.category == .study && focusEnd > bed - ScheduleThresholds.beforeBedMinutes {
                        let target = min(
                            bed - ScheduleThresholds.homeworkStartLeadMinutes,
                            bed - ScheduleThresholds.beforeBedMinutes - task.focusDurationMinutes
                        )
                        let suggestion: ScheduleChange? =
                            interval.occurrenceDay == day && (wake...1439).contains(target)
                            ? .moveTask(taskId: task.id, days: [day], start: ClockTime.atMinute(target))
                            : nil
                        findings.append(Finding(
                            ruleId: .lateHomework,
                            severity: .medium,
                            days: [day],
                            taskIds: [task.id],
                            suggestion: suggestion
                        ))
                    }
                }
            }
            if let bed {
                for interval in intervals
                where interval.taskId != nil && interval.start < bed && interval.end > bed - ScheduleThresholds.beforeBedMinutes {
                    guard let task = enabled.first(where: { $0.id == interval.taskId }),
                          ScheduleAdvisor.screenTaskTypes.contains(task.taskType) else { continue }
                    let target = bed - ScheduleThresholds.beforeBedMinutes
                        - task.focusDurationMinutes - task.breakDurationMinutes
                    let wake = anchors.wake[day]?.minutes ?? 0
                    let suggestion: ScheduleChange? =
                        interval.occurrenceDay == day && (wake...1439).contains(target)
                        ? .moveTask(taskId: task.id, days: [day], start: ClockTime.atMinute(target))
                        : nil
                    findings.append(Finding(
                        ruleId: .screenBeforeBed,
                        severity: .medium,
                        days: [day],
                        taskIds: [task.id],
                        suggestion: suggestion
                    ))
                }
            }
            let visible = intervals.filter { $0.start < 1440 && $0.end > 0 }
            for (index, a) in visible.enumerated() {
                for b in visible.dropFirst(index + 1) where
                    (a.taskId != nil || b.taskId != nil) && a.start < b.end && b.start < a.end &&
                    max(a.start, b.start) < 1440 && min(a.end, b.end) > 0 {
                    var ids: Set<Int64> = []
                    if let id = a.taskId { ids.insert(id) }
                    if let id = b.taskId { ids.insert(id) }
                    findings.append(Finding(
                        ruleId: .overlap,
                        severity: .high,
                        days: [day],
                        taskIds: ids
                    ))
                }
            }
            if let wake = anchors.wake[day], let bed {
                var cursor = wake.minutes
                var largestGap = 0
                for interval in intervals.filter({ $0.start < bed && $0.end > wake.minutes }).sorted(by: { $0.start < $1.start }) {
                    largestGap = max(largestGap, interval.start - cursor)
                    cursor = max(cursor, interval.end)
                }
                largestGap = max(largestGap, bed - cursor)
                if largestGap < ScheduleThresholds.freeTimeMinutes {
                    findings.append(Finding(ruleId: .noFreeTime, severity: .low, days: [day]))
                }
            }
        }

        let weekdayBeds = DayOfWeek.allCases.prefix(5).compactMap(anchors.bedMinute)
        let weekendBeds = DayOfWeek.allCases.dropFirst(5).compactMap(anchors.bedMinute)
        if !weekdayBeds.isEmpty && !weekendBeds.isEmpty {
            // Kotlin dùng average() trên Double rồi so sánh > 60; params = ceil(chênh lệch).
            let weekdayAvg = Double(weekdayBeds.reduce(0, +)) / Double(weekdayBeds.count)
            let weekendAvg = Double(weekendBeds.reduce(0, +)) / Double(weekendBeds.count)
            let diff = abs(weekdayAvg - weekendAvg)
            if diff > Double(ScheduleThresholds.socialJetlagMinutes) {
                findings.append(Finding(
                    ruleId: .socialJetlag,
                    severity: .medium,
                    days: Set(DayOfWeek.allCases),
                    params: ["difference": Int(ceil(diff))]
                ))
            }
        }

        var recent: [String: RoutineObservation] = [:]
        for observation in completions where (today.minusDays(ScheduleThresholds.historyDays - 1)...today).contains(observation.date) {
            recent["\(observation.routineId)|\(observation.date)"] = observation
        }
        let trackedRoutineIds = Set(recent.values.map { $0.routineId })
        for routine in routines
        where trackedRoutineIds.contains(routine.id) && routine.deadlineMinutes < ScheduleThresholds.morningEndMinutes {
            let badDates = (0..<ScheduleThresholds.morningPatternDays)
                .map { today.minusDays($0) }
                .filter { date in
                    if date < routine.createdDate || !routine.days.contains(date.dayOfWeek) { return false }
                    let status = recent["\(routine.id)|\(date)"]?.status
                    return status == "LATE" || status == "MISSED" ||
                        (status == nil && (date < today || nowMinute > routine.deadlineMinutes))
                }
            if badDates.count >= ScheduleThresholds.morningBadDays {
                findings.append(Finding(
                    ruleId: .morningLatePattern,
                    severity: .high,
                    days: Set(badDates.map { $0.dayOfWeek }),
                    params: ["count": badDates.count]
                ))
            }
        }

        findings.append(contentsOf: ActualScheduleAdvisor.evaluate(
            tasks, anchors, actualEntries,
            today: today, nowMinute: nowMinute,
            extendedMinutesByLogId: extendedMinutesByLogId
        ).findings)

        // Loại trùng (giữ lần đầu) rồi sắp xếp ổn định theo severity (HIGH trước),
        // đúng thứ tự của Kotlin (distinct + sortedBy ổn định).
        var seen = Set<Finding>()
        let distinct = findings.filter { seen.insert($0).inserted }
        return distinct
            .enumerated()
            .sorted { ($0.element.severity, $0.offset) < ($1.element.severity, $1.offset) }
            .map { $0.element }
    }

    public static func defaultNowMinute() -> Int {
        let cal = Calendar(identifier: .gregorian)
        let c = cal.dateComponents([.hour, .minute], from: Date())
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }
}
