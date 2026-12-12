// Port của domain/daylog/DayPlan.kt (planForDate + compareWeek — thuần, có thể test)

/// Một mục kế hoạch trong ngày, suy ra từ lịch lặp lại (không lưu theo tuần).
public struct DayPlanItem: Sendable, Equatable, Hashable {
    public var key: String
    public var date: CalendarDate
    public var taskId: Int64?
    public var name: String
    public var category: DayLogCategory
    public var startMinute: Int
    public var durationMinutes: Int?

    public init(
        key: String, date: CalendarDate, taskId: Int64?, name: String,
        category: DayLogCategory, startMinute: Int, durationMinutes: Int?
    ) {
        self.key = key
        self.date = date
        self.taskId = taskId
        self.name = name
        self.category = category
        self.startMinute = startMinute
        self.durationMinutes = durationMinutes
    }
}

private func dayLogCategory(of task: ScheduledTask) -> DayLogCategory {
    DayLogCategory(rawValue: task.taskType.category.rawValue) ?? .other
}

/// Danh sách mục kế hoạch cho một ngày (port đúng của planForDate — sắp xếp theo startMinute).
public func planForDate(
    _ date: CalendarDate,
    _ tasks: [ScheduledTask],
    _ anchors: ScheduleAnchors
) -> [DayPlanItem] {
    let day = date.dayOfWeek
    var result: [DayPlanItem] = tasks
        .filter { $0.enabled && $0.daysOfWeek.contains(DayCodec.toCalendar(day)) }
        .map { task in
            DayPlanItem(
                key: "task:\(task.id)", date: date, taskId: task.id, name: task.name,
                category: dayLogCategory(of: task),
                startMinute: task.hour * 60 + task.minute,
                durationMinutes: task.focusDurationMinutes
            )
        }
    if let wake = anchors.wake[day] {
        result.append(DayPlanItem(
            key: "wake", date: date, taskId: nil, name: "WAKE",
            category: .wake, startMinute: wake.minutes, durationMinutes: 0
        ))
    }
    for base in [date.minusDays(1), date] {
        guard let bed = anchors.bedMinute(base.dayOfWeek) else { continue }
        let actualDate = base.plusDays(bed / 1440)
        if actualDate == date {
            let wake = anchors.wake[base.dayOfWeek.plus(1)].map { $0.minutes + 1440 }
            result.append(DayPlanItem(
                key: "sleep:\(base)", date: date, taskId: nil, name: "SLEEP",
                category: .sleep, startMinute: bed % 1440,
                durationMinutes: wake.map { $0 - bed }.flatMap { $0 >= 0 ? $0 : nil }
            ))
        }
    }
    for (index, block) in anchors.school.filter({ $0.days.contains(day) }).enumerated() {
        result.append(DayPlanItem(
            key: "school:\(index)", date: date, taskId: nil, name: block.label,
            category: .school, startMinute: block.start.minutes,
            durationMinutes: floorMod(block.end.minutes - block.start.minutes, 1440)
        ))
    }
    return result.sorted { $0.startMinute < $1.startMinute }
}

public enum DayComparisonStatus: String, Sendable, CaseIterable {
    case onTime = "ON_TIME"
    case late = "LATE"
    case early = "EARLY"
    case missed = "MISSED"
    case noData = "NO_DATA"
    case skipped = "SKIPPED"
}

public struct PlanComparison: Sendable, Equatable {
    public var plan: DayPlanItem
    public var actual: DayLogEntry?
    public var status: DayComparisonStatus
    public var startDelta: Int?
    public var durationDelta: Int?
    public var actualDuration: Int?

    public init(
        plan: DayPlanItem, actual: DayLogEntry?, status: DayComparisonStatus,
        startDelta: Int? = nil, durationDelta: Int? = nil, actualDuration: Int? = nil
    ) {
        self.plan = plan
        self.actual = actual
        self.status = status
        self.startDelta = startDelta
        self.durationDelta = durationDelta
        self.actualDuration = actualDuration
    }
}

public struct DayComparison: Sendable, Equatable {
    public var date: CalendarDate
    public var hasData: Bool
    public var rows: [PlanComparison]
    public var incidental: [DayLogEntry]
}

public struct WeekSummary: Sendable, Equatable {
    public var recordedDays: Int
    public var completedPercent: Int?
    public var averageStartDelay: Double?
    public var averageActualBed: Double?
    public var averagePlannedBed: Double?
    public var sleepDeficit: Int?
    public var biggestDrifts: [PlanComparison]
}

public struct WeekComparison: Sendable, Equatable {
    public var weekStart: CalendarDate
    public var days: [DayComparison]
    public var summary: WeekSummary
}

/// Dấu thời gian tuyệt đối theo phút: epochDay * 1440 + minute (tương đương date.atStartOfDay().plusMinutes).
private func stamp(_ date: CalendarDate, _ minute: Int) -> Int64 {
    Int64(date.daysSinceEpoch) * 1440 + Int64(minute)
}

/// So sánh một tuần với nhật ký thực tế (port đúng của compareWeek).
public func compareWeek(
    _ weekStart: CalendarDate,
    _ tasks: [ScheduledTask],
    _ anchors: ScheduleAnchors,
    _ entries: [DayLogEntry],
    today: CalendarDate = .today(),
    nowMinute: Int = 1439
) -> WeekComparison {
    let alive = entries.filter { !$0.deleted && $0.source != .skip }
    let skips = entries.filter { !$0.deleted && $0.source == .skip }
    func key(_ plan: DayPlanItem) -> String { "\(plan.date):\(plan.key)" }
    let candidates = (-1...7).flatMap { planForDate(weekStart.plusDays($0), tasks, anchors) }
    func compatible(_ entry: DayLogEntry, _ plan: DayPlanItem) -> Bool {
        if let planTaskId = plan.taskId {
            return entry.taskId == planTaskId && entry.category != .routine
        }
        return entry.taskId == nil && entry.category == plan.category
            && (plan.category != .school || entry.name == plan.name)
    }
    // Gán bản ghi vào occurrence gần nhất; hỗ trợ task 23:55 bắt đầu 00:05 hôm sau.
    var assignments: [String: DayPlanItem] = [:]
    for entry in alive {
        let matches = candidates.filter { plan in
            guard compatible(entry, plan) else { return false }
            if entry.date == plan.date { return true }
            let delta = abs(stamp(entry.date, entry.startMinute) - stamp(plan.date, plan.startMinute))
            guard delta <= 720 else { return false }
            if entry.startMinute < 360, plan.startMinute >= 1080, plan.date == entry.date.minusDays(1) { return true }
            if entry.startMinute >= 1080, plan.startMinute < 360, plan.date == entry.date.plusDays(1) { return true }
            return false
        }
        if let plan = matches.min(by: {
            abs(stamp(entry.date, entry.startMinute) - stamp($0.date, $0.startMinute))
                < abs(stamp(entry.date, entry.startMinute) - stamp($1.date, $1.startMinute))
        }) {
            assignments[entry.id] = plan
        }
    }
    // Nhóm theo plan key, chọn bản ghi gần plan nhất (rồi theo id) làm đại diện.
    var matched: [String: DayLogEntry] = [:]
    var groups: [String: [DayLogEntry]] = [:]
    for (entryId, plan) in assignments {
        if let entry = alive.first(where: { $0.id == entryId }) {
            groups[key(plan), default: []].append(entry)
        }
    }
    for (planKey, group) in groups {
        let best = group.min { a, b in
            let da = abs(stamp(a.date, a.startMinute) - stamp(assignments[a.id]!.date, assignments[a.id]!.startMinute))
            let db = abs(stamp(b.date, b.startMinute) - stamp(assignments[b.id]!.date, assignments[b.id]!.startMinute))
            if da != db { return da < db }
            return a.id < b.id
        }!
        matched[planKey] = best
    }
    let used = Set(matched.values.map { $0.id })

    let days: [DayComparison] = (0...6).map { offset in
        let date = weekStart.plusDays(offset)
        let actual = alive.filter { $0.date == date }
            .sorted { ($0.startMinute, $0.id) < ($1.startMinute, $1.id) }
        let plans = planForDate(date, tasks, anchors)
        let hasActualData = !actual.isEmpty || plans.contains { matched[key($0)] != nil }
        let hasData = hasActualData || skips.contains { $0.date == date }
        let rows: [PlanComparison] = plans.map { plan in
            let match = matched[key(plan)]
            let delta = match.map { Int(stamp($0.date, $0.startMinute) - stamp(plan.date, plan.startMinute)) }
            let duration: Int? = match.flatMap { entry -> Int? in
                if let d = entry.durationMinutes { return d }
                if entry.category == .sleep {
                    let start = stamp(entry.date, entry.startMinute)
                    let wakeStamps = alive.filter { $0.category == .wake }
                        .map { stamp($0.date, $0.startMinute) }
                        .filter { $0 > start && $0 <= start + 1440 }
                    if let nearest = wakeStamps.min() {
                        return Int(nearest - start)
                    }
                }
                return nil
            }
            let status: DayComparisonStatus
            if match == nil,
               skips.contains(where: { $0.date == date && $0.taskId == plan.taskId && $0.category != .routine && plan.taskId != nil }) {
                status = .skipped
            } else if match == nil,
                      !hasActualData || date > today || (date == today && plan.startMinute > nowMinute) {
                status = .noData
            } else if match == nil {
                status = .missed
            } else if let delta, abs(delta) <= 10 {
                status = .onTime
            } else if let delta, delta > 10 {
                status = .late
            } else {
                status = .early
            }
            return PlanComparison(
                plan: plan, actual: match, status: status, startDelta: delta,
                durationDelta: (duration != nil && plan.durationMinutes != nil)
                    ? duration! - plan.durationMinutes! : nil,
                actualDuration: duration
            )
        }
        return DayComparison(
            date: date, hasData: hasData, rows: rows,
            incidental: actual.filter { !used.contains($0.id) }
        )
    }

    let counted = days.filter { $0.hasData }
    let countedRows = counted.flatMap { $0.rows }.filter { $0.status != .noData }
    let completedRows = countedRows.filter { $0.actual != nil }
    let sleepRows = completedRows.filter { $0.plan.category == .sleep }
    let pairedSleep = sleepRows.filter { $0.durationDelta != nil }
    func avg(_ values: [Int]) -> Double? {
        values.isEmpty ? nil : Double(values.reduce(0, +)) / Double(values.count)
    }
    func bedMinute(_ minute: Int) -> Int { minute < 720 ? minute + 1440 : minute }
    let completedPercent: Int? = countedRows.isEmpty ? nil
        : 100 * countedRows.filter { $0.actual != nil && $0.actualDuration != nil }.count / countedRows.count
    let summary = WeekSummary(
        recordedDays: counted.count,
        completedPercent: completedPercent,
        averageStartDelay: avg(completedRows.map { max(0, $0.startDelta ?? 0) }),
        averageActualBed: avg(sleepRows.compactMap { $0.actual.map { bedMinute($0.startMinute) } }),
        averagePlannedBed: avg(sleepRows.map { bedMinute($0.plan.startMinute) }),
        sleepDeficit: pairedSleep.isEmpty ? nil : pairedSleep.reduce(0) { $0 + max(0, -($1.durationDelta ?? 0)) },
        biggestDrifts: completedRows
            .filter { ($0.startDelta ?? 0) != 0 || ($0.durationDelta ?? 0) != 0 }
            .sorted { abs($0.startDelta ?? 0) + abs($0.durationDelta ?? 0) > abs($1.startDelta ?? 0) + abs($1.durationDelta ?? 0) }
            .prefix(3)
            .map { $0 }
    )
    return WeekComparison(weekStart: weekStart, days: days, summary: summary)
}
