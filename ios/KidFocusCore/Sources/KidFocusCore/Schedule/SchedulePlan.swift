// Port của domain/schedule/SchedulePlan.kt

public enum PlanKind: String, Sendable {
    case bed = "BED"
    case wake = "WAKE"
}

/// Kế hoạch một bên phụ huynh phê duyệt cho một hồ sơ bé. Dùng ngày lịch để tránh
/// trôi múi giờ/qua nửa đêm của đồng hồ hẹn giờ.
public struct SchedulePlan: Sendable, Equatable {
    public var kind: PlanKind
    public var startedOn: CalendarDate
    public var initial: [DayOfWeek: ClockTime]
    public var target: ClockTime
    public var nextStep: Int
    public var nextOn: CalendarDate

    public init(
        kind: PlanKind,
        startedOn: CalendarDate,
        initial: [DayOfWeek: ClockTime],
        target: ClockTime,
        nextStep: Int = 1,
        nextOn: CalendarDate? = nil
    ) {
        self.kind = kind
        self.startedOn = startedOn
        self.initial = initial
        self.target = target
        self.nextStep = nextStep
        self.nextOn = nextOn ?? startedOn
    }

    public static let stepMinutes = 15
    public static let stepDays = 3
    public static let directLimitMinutes = 30

    public var totalSteps: Int {
        initial.values.map { (abs(timeDifference(from: $0, to: target)) + SchedulePlan.stepMinutes - 1) / SchedulePlan.stepMinutes }
            .max() ?? 0
    }

    public func timesAt(step: Int) -> [DayOfWeek: ClockTime] {
        initial.mapValues { start in
            let delta = timeDifference(from: start, to: target)
            let sign = delta < 0 ? -1 : (delta > 0 ? 1 : 0)
            return ClockTime.atMinute(start.minutes + sign * min(abs(delta), step * SchedulePlan.stepMinutes))
        }
    }

    public func matches(_ anchors: ScheduleAnchors) -> Bool {
        let times = kind == .bed ? anchors.bed : anchors.wake
        return timesAt(step: nextStep - 1).allSatisfy { times[$0.key] == $0.value }
    }

    public func due(_ today: CalendarDate) -> Bool { today >= nextOn }

    public func change() -> ScheduleChange {
        kind == .bed
            ? .setBed(timesAt(step: nextStep))
            : .setWake(timesAt(step: nextStep))
    }

    public func advanced(_ today: CalendarDate) -> SchedulePlan? {
        guard nextStep < totalSteps else { return nil }
        return SchedulePlan(
            kind: kind,
            startedOn: startedOn,
            initial: initial,
            target: target,
            nextStep: nextStep + 1,
            nextOn: today.plusDays(SchedulePlan.stepDays)
        )
    }

    public func validate() throws {
        guard !initial.isEmpty,
              (1...48).contains(totalSteps),
              (1...totalSteps).contains(nextStep),
              nextOn >= startedOn else {
            throw ScheduleValidationError.invalidPlan("initial/totalSteps/nextStep/nextOn")
        }
    }

    public static func create(
        _ kind: PlanKind,
        days: Set<DayOfWeek>,
        target: ClockTime,
        anchors: ScheduleAnchors,
        today: CalendarDate
    ) throws -> SchedulePlan {
        let times = kind == .bed ? anchors.bed : anchors.wake
        var initial: [DayOfWeek: ClockTime] = [:]
        for day in days {
            guard let time = times[day] else {
                throw ScheduleValidationError.invalidPlan("missing anchor for \(day)")
            }
            initial[day] = time
        }
        let plan = SchedulePlan(kind: kind, startedOn: today, initial: initial, target: target)
        try plan.validate()
        return plan
    }
}

/// Khoảng cách có dấu ngắn nhất theo vòng 24h, kể cả 00:15 → 23:45 (-30 phút).
public func timeDifference(from: ClockTime, to: ClockTime) -> Int {
    floorMod(to.minutes - from.minutes + 720, 1440) - 720
}
