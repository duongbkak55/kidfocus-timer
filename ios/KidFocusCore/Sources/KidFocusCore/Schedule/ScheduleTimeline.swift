// Port của domain/schedule/ScheduleTimeline.kt

public enum ScheduleTimelineItem: Sendable, Equatable {
    case task(ScheduledTask, start: Int, end: Int)
    case anchor(kind: Kind, start: Int, end: Int, label: String?)
    case gap(start: Int, end: Int)

    public enum Kind: Sendable, Equatable {
        case sleep
        case school
    }

    public var start: Int {
        switch self {
        case .task(_, let start, _), .anchor(_, let start, _, _), .gap(let start, _):
            return start
        }
    }

    public var end: Int {
        switch self {
        case .task(_, _, let end), .anchor(_, _, let end, _), .gap(_, let end):
            return end
        }
    }
}

public struct ScheduleTimeline: Sendable, Equatable {
    public var start: Int
    public var end: Int
    public var items: [ScheduleTimelineItem]

    public init(start: Int, end: Int, items: [ScheduleTimelineItem]) {
        self.start = start
        self.end = end
        self.items = items
    }
}

public func buildScheduleTimeline(
    _ tasks: [ScheduledTask],
    _ anchors: ScheduleAnchors,
    _ day: DayOfWeek
) -> ScheduleTimeline {
    let wake = anchors.wake[day]?.minutes
    let bed = anchors.bedMinute(day)
    let start = min(wake ?? 360, 360)
    let end = max(bed ?? 1320, 1320)
    var busy: [ScheduleTimelineItem] = []
    let previousBed = anchors.bedMinute(day.minus(1)).map { $0 - 1440 }
    if let wake, let previousBed, previousBed < wake {
        busy.append(.anchor(kind: .sleep, start: previousBed, end: wake, label: nil))
    }
    let nextWake = anchors.wake[day.plus(1)].map { $0.minutes + 1440 }
    if let bed, let nextWake, bed < nextWake {
        busy.append(.anchor(kind: .sleep, start: bed, end: nextWake, label: nil))
    }
    let commuteFreeAnchors = ScheduleAnchors(
        wake: anchors.wake, bed: anchors.bed, school: anchors.school, commuteMinutes: 0)
    for interval in intervalsForDay(tasks, commuteFreeAnchors, day)
    where interval.end > 0 && interval.start < max(end, 1440) {
        if let school = interval.school {
            busy.append(.anchor(kind: .school, start: interval.start, end: interval.end, label: school.label))
        } else if let taskId = interval.taskId, let task = tasks.first(where: { $0.id == taskId }) {
            busy.append(.task(task, start: interval.start, end: interval.end))
        }
    }
    let sorted = busy.sorted { $0.start < $1.start }
    var gaps: [ScheduleTimelineItem] = []
    var cursor = start
    for item in sorted {
        if item.start - cursor >= ScheduleThresholds.freeTimeMinutes && cursor < end {
            gaps.append(.gap(start: cursor, end: min(item.start, end)))
        }
        cursor = max(cursor, item.end)
    }
    if end - cursor >= ScheduleThresholds.freeTimeMinutes {
        gaps.append(.gap(start: cursor, end: end))
    }
    return ScheduleTimeline(start: start, end: end, items: (sorted + gaps).sorted { $0.start < $1.start })
}
