// Port các kiểu của domain/schedule/ScheduleAdvisor.kt dùng chung cho advisor/draft/plan.

public enum RuleId: String, Sendable, CaseIterable {
    case sleepShort = "SLEEP_SHORT"
    case socialJetlag = "SOCIAL_JETLAG"
    case screenBeforeBed = "SCREEN_BEFORE_BED"
    case overlap = "OVERLAP"
    case lateHomework = "LATE_HOMEWORK"
    case focusTooLong = "FOCUS_TOO_LONG"
    case noFreeTime = "NO_FREE_TIME"
    case morningLatePattern = "MORNING_LATE_PATTERN"
    // Ba rule dưới do ActualScheduleAdvisor (day log) sinh ra — bản iOS port ở giai đoạn sau (xem IOS_PORT_PLAN.md).
    case bedDrift = "BED_DRIFT"
    case taskOverrun = "TASK_OVERRUN"
    case oftenSkipped = "OFTEN_SKIPPED"
}

public enum Severity: Int, Sendable, CaseIterable, Comparable {
    case high = 0
    case medium = 1
    case low = 2

    public static func < (lhs: Severity, rhs: Severity) -> Bool { lhs.rawValue < rhs.rawValue }
}

public enum ScheduleChange: Sendable, Equatable, Hashable {
    case addTask(ScheduledTask)
    case setAnchors(ScheduleAnchors)
    case setBed([DayOfWeek: ClockTime])
    case setWake([DayOfWeek: ClockTime])
    case removeTask(taskId: Int64, days: Set<DayOfWeek>)
    case moveTask(taskId: Int64, days: Set<DayOfWeek>, start: ClockTime)
    case resizeTask(taskId: Int64, days: Set<DayOfWeek>, durationMinutes: Int)

    public var taskChange: (taskId: Int64, days: Set<DayOfWeek>)? {
        switch self {
        case .removeTask(let taskId, let days),
             .moveTask(let taskId, let days, _),
             .resizeTask(let taskId, let days, _):
            return (taskId, days)
        default:
            return nil
        }
    }
}

public struct Finding: Sendable, Equatable, Hashable {
    public var ruleId: RuleId
    public var severity: Severity
    public var days: Set<DayOfWeek>
    public var taskIds: Set<Int64>
    public var params: [String: Int]
    public var suggestion: ScheduleChange?

    public init(
        ruleId: RuleId,
        severity: Severity,
        days: Set<DayOfWeek>,
        taskIds: Set<Int64> = [],
        params: [String: Int] = [:],
        suggestion: ScheduleChange? = nil
    ) {
        self.ruleId = ruleId
        self.severity = severity
        self.days = days
        self.taskIds = taskIds
        self.params = params
        self.suggestion = suggestion
    }
}

public struct RoutinePattern: Sendable, Equatable {
    public var id: Int64
    public var days: Set<DayOfWeek>
    public var deadlineMinutes: Int
    public var createdDate: CalendarDate

    public init(id: Int64, days: Set<DayOfWeek>, deadlineMinutes: Int, createdDate: CalendarDate) {
        self.id = id
        self.days = days
        self.deadlineMinutes = deadlineMinutes
        self.createdDate = createdDate
    }
}

public struct RoutineObservation: Sendable, Equatable {
    public var routineId: Int64
    public var date: CalendarDate
    public var status: String

    public init(routineId: Int64, date: CalendarDate, status: String) {
        self.routineId = routineId
        self.date = date
        self.status = status
    }
}
