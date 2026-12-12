// Port của domain/schedule/ScheduleAnchors.kt (ScheduleAnchors, Block, ScheduleThresholds)

public struct Block: Sendable, Equatable, Hashable {
    public var days: Set<DayOfWeek>
    public var start: ClockTime
    public var end: ClockTime
    public var label: String

    public init(days: Set<DayOfWeek>, start: ClockTime, end: ClockTime, label: String) {
        self.days = days
        self.start = start
        self.end = end
        self.label = label
    }
}

/// Mỏ neo thời gian của một ngày: giờ thức dậy, giờ đi ngủ và các khối ở trường.
public struct ScheduleAnchors: Sendable, Equatable, Hashable {
    public var wake: [DayOfWeek: ClockTime]
    public var bed: [DayOfWeek: ClockTime]
    public var school: [Block]
    public var commuteMinutes: Int

    public init(
        wake: [DayOfWeek: ClockTime] = [:],
        bed: [DayOfWeek: ClockTime] = [:],
        school: [Block] = [],
        commuteMinutes: Int = 0
    ) {
        self.wake = wake
        self.bed = bed
        self.school = school
        self.commuteMinutes = commuteMinutes
    }

    public func validate() throws {
        guard (0...180).contains(commuteMinutes) else {
            throw ScheduleValidationError.invalidCommute(commuteMinutes)
        }
        for block in school {
            guard !block.days.isEmpty, block.start != block.end, !block.label.isBlank else {
                throw ScheduleValidationError.invalidSchoolBlock
            }
        }
    }

    /// Giờ ngủ thuộc về ngày thức dậy: Thứ hai 00:30 nghĩa là đêm thứ hai, sau nửa đêm.
    public func bedMinute(_ day: DayOfWeek) -> Int? {
        guard let bed = bed[day] else { return nil }
        let minute = bed.minutes
        let wakeMinute = wake[day]?.minutes ?? 12 * 60
        return minute < wakeMinute ? minute + 1440 : minute
    }
}

public enum ScheduleValidationError: Error, Equatable {
    case invalidCommute(Int)
    case invalidSchoolBlock
    case invalidPlan(String)
}

private extension String {
    var isBlank: Bool { trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

/// Ngưỡng khuyến nghị theo độ tuổi/lớp (giá trị y hệt Android).
public enum ScheduleThresholds {
    public static let sleepMinutes: [String: Int] = Dictionary(
        uniqueKeysWithValues: AgeBand.allCases.map { ($0.rawValue, $0.minimumSleepMinutes) })
    public static let focusMinutes: [String: Int] = Dictionary(
        uniqueKeysWithValues: AgeBand.allCases.map { ($0.rawValue, $0.maximumFocusMinutes) })

    public static let socialJetlagMinutes = 60
    public static let beforeBedMinutes = 60
    public static let homeworkStartLeadMinutes = 90
    public static let morningPatternDays = 7
    public static let morningBadDays = 3
    public static let freeTimeMinutes = 60
    public static let morningEndMinutes = 12 * 60
    public static let historyDays = 14
}
