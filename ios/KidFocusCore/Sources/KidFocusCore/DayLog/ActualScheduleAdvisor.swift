// Port của domain/daylog/ActualScheduleAdvisor.kt — 3 rule còn lại của advisor:
// BED_DRIFT, TASK_OVERRUN, OFTEN_SKIPPED (dựa trên nhật ký thực tế 7 ngày).

public struct ActualTaskStat: Sendable, Equatable {
    public var taskId: Int64
    public var completed: Int
    public var overrun: Int
    public var missed: Int
    public var averageDelayMin: Int?

    public init(taskId: Int64, completed: Int, overrun: Int, missed: Int, averageDelayMin: Int?) {
        self.taskId = taskId
        self.completed = completed
        self.overrun = overrun
        self.missed = missed
        self.averageDelayMin = averageDelayMin
    }
}

/// AdviceRefs: tên tham chiếu (vd "t0") → ngày → taskId (port của typealias ở ScheduleAdvice.kt).
public typealias AdviceRefs = [String: [DayOfWeek: Int64]]

public struct ActualScheduleStats: Sendable, Equatable {
    public var recordedDays: Int
    public var bedLateDays: Int
    public var tasks: [ActualTaskStat]

    public init(recordedDays: Int = 0, bedLateDays: Int = 0, tasks: [ActualTaskStat] = []) {
        self.recordedDays = recordedDays
        self.bedLateDays = bedLateDays
        self.tasks = tasks
    }

    /// Payload tổng hợp (không chứa tên bé/ngày — chỉ alias) như Android.
    public func payload(_ refs: AdviceRefs) -> [String: Any] {
        var byId: [Int64: String] = [:]
        for (ref, days) in refs {
            for taskId in days.values { byId[taskId] = ref }
        }
        return [
            "recordedDays": recordedDays,
            "bedLateDays": bedLateDays,
            "tasks": tasks.compactMap { t -> [String: Any]? in
                guard let ref = byId[t.taskId] else { return nil }
                return [
                    "taskRef": ref,
                    "completed": t.completed,
                    "overrun": t.overrun,
                    "missed": t.missed,
                    "averageDelayMin": t.averageDelayMin as Any,
                ]
            },
        ]
    }
}

public struct ActualScheduleResult: Sendable, Equatable {
    public var findings: [Finding]
    public var stats: ActualScheduleStats
}

/// Bảy ngày lịch; chỉ ngày có ghi nhận và occurrence đến hạn mới tính là bỏ lỡ.
public enum ActualScheduleAdvisor {

    /// Khoảng [startMinute, startMinute + duration) có chạm khối giờ trường không
    /// (xét cả ngày trước/sau để qua nửa đêm).
    public static func overlapsSchool(
        _ date: CalendarDate,
        _ startMinute: Int,
        _ durationMinutes: Int?,
        _ anchors: ScheduleAnchors
    ) -> Bool {
        let start = Int64(date.daysSinceEpoch) * 1440 + Int64(startMinute)
        let end = start + Int64(max(durationMinutes ?? 1, 1))
        for schoolDate in [date.minusDays(1), date, date.plusDays(1)] {
            for block in anchors.school where block.days.contains(schoolDate.dayOfWeek) {
                let schoolStart = Int64(schoolDate.daysSinceEpoch) * 1440 + Int64(block.start.minutes)
                let endMinute = block.end.minutes + (block.end <= block.start ? 1440 : 0)
                let schoolEnd = Int64(schoolDate.daysSinceEpoch) * 1440 + Int64(endMinute)
                if start < schoolEnd && end > schoolStart { return true }
            }
        }
        return false
    }

    public static func hasTimingEvidence(
        _ anchors: ScheduleAnchors,
        _ entries: [DayLogEntry],
        _ today: CalendarDate = .today()
    ) -> Bool {
        entries.contains { entry in
            !entry.deleted && entry.source != .skip
                && (today.minusDays(6)...today).contains(entry.date)
                && entry.category != .school
                && (entry.category == .sleep || entry.category == .wake
                    || !overlapsSchool(entry.date, entry.startMinute, entry.durationMinutes, anchors))
        }
    }

    public static func evaluate(
        _ tasks: [ScheduledTask],
        _ anchors: ScheduleAnchors,
        _ entries: [DayLogEntry],
        today: CalendarDate = .today(),
        nowMinute: Int = 1439,
        extendedMinutesByLogId: [String: Int] = [:]
    ) -> ActualScheduleResult {
        // Giờ trường là bối cảnh cố định, không phải thước đo giờ giấc của bé.
        let outsideSchool = entries.filter { entry in
            entry.category != .school
                && (entry.category == .sleep || entry.category == .wake
                    || !overlapsSchool(entry.date, entry.startMinute, entry.durationMinutes, anchors))
        }
        let week = compareWeek(today.minusDays(6), tasks, anchors, outsideSchool, today: today, nowMinute: nowMinute)
        let days = week.days.filter { $0.hasData }
        let rows = days.flatMap { $0.rows }.filter { row in
            row.plan.category != .school
                && (row.plan.category == .sleep || row.plan.category == .wake
                    || !overlapsSchool(row.plan.date, row.plan.startMinute, row.plan.durationMinutes, anchors))
        }
        let lateBeds = rows.filter { $0.plan.category == .sleep && ($0.startDelta ?? 0) >= 30 }
        var badBedDates: [CalendarDate] = []
        for row in lateBeds where !badBedDates.contains(row.plan.date) {
            badBedDates.append(row.plan.date)
        }
        var findings: [Finding] = []
        if badBedDates.count >= 3 {
            findings.append(Finding(
                ruleId: .bedDrift,
                severity: .high,
                days: Set(badBedDates.map { $0.dayOfWeek }),
                params: ["count": badBedDates.count]
            ))
        }
        // Nhóm theo taskId nhưng giữ thứ tự gặp đầu tiên (Kotlin groupBy dùng LinkedHashMap).
        var order: [Int64] = []
        var byTask: [Int64: [PlanComparison]] = [:]
        for row in rows where row.plan.taskId != nil {
            let id = row.plan.taskId!
            if byTask[id] == nil { order.append(id) }
            byTask[id, default: []].append(row)
        }
        var stats: [ActualTaskStat] = []
        for id in order {
            let occurrences = byTask[id] ?? []
            let completed = occurrences.filter { $0.actualDuration != nil }
            let overrun = completed.filter { row in
                guard let planned = row.plan.durationMinutes, planned > 0,
                      let actual = row.actualDuration else { return false }
                let extended = (row.actual?.source == .timer || row.actual?.source == .timerDone)
                    ? (row.actual.flatMap { extendedMinutesByLogId[$0.id] } ?? 0) : 0
                return actual * 2 > planned * 3 && actual - planned > extended
            }
            let missed = occurrences.filter { $0.status == .missed || $0.status == .skipped }
            if overrun.count >= 3 {
                findings.append(Finding(
                    ruleId: .taskOverrun,
                    severity: .medium,
                    days: Set(overrun.map { $0.plan.date.dayOfWeek }),
                    taskIds: [id],
                    params: ["count": overrun.count]
                ))
            }
            if missed.count >= 3 {
                findings.append(Finding(
                    ruleId: .oftenSkipped,
                    severity: .medium,
                    days: Set(missed.map { $0.plan.date.dayOfWeek }),
                    taskIds: [id],
                    params: ["count": missed.count]
                ))
            }
            let delays = occurrences.compactMap { $0.startDelta.map { max(0, $0) } }
            let averageDelay = delays.isEmpty ? nil
                : Int((Double(delays.reduce(0, +)) / Double(delays.count) + 0.5).rounded(.down))
            stats.append(ActualTaskStat(
                taskId: id,
                completed: completed.count,
                overrun: overrun.count,
                missed: missed.count,
                averageDelayMin: averageDelay
            ))
        }
        return ActualScheduleResult(
            findings: findings,
            stats: ActualScheduleStats(
                recordedDays: days.count,
                bedLateDays: badBedDates.count,
                tasks: stats
            )
        )
    }
}
