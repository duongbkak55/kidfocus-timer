import Foundation

// MARK: - Phép tính ngày thuần (không phụ thuộc múi giờ), tương đương java.time

/// floorMod cho số nguyên có thể âm (giống Math.floorMod của Java/Kotlin).
public func floorMod(_ a: Int, _ m: Int) -> Int {
    let r = a % m
    return r >= 0 ? r : r + m
}

/// Số ngày từ 1970-01-01 tới ngày dương lịch (thuật toán Howard Hinnant).
func daysFromCivil(year y: Int, month m: Int, day d: Int) -> Int {
    var y = y
    y -= m <= 2 ? 1 : 0
    let era = (y >= 0 ? y : y - 399) / 400
    let yoe = y - era * 400                                  // [0, 399]
    let doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1  // [0, 365]
    let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy           // [0, 146096]
    return era * 146097 + doe - 719468
}

/// Ngày dương lịch từ số ngày kể từ 1970-01-01.
func civilFromDays(_ z: Int) -> (year: Int, month: Int, day: Int) {
    var z = z
    z += 719468
    let era = (z >= 0 ? z : z - 146096) / 146097
    let doe = z - era * 146097                                // [0, 146096]
    let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365 // [0, 399]
    let y = yoe + era * 400
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)         // [0, 365]
    let mp = (5 * doy + 2) / 153                              // [0, 11]
    let d = doy - (153 * mp + 2) / 5 + 1                      // [1, 31]
    let m = mp + (mp < 10 ? 3 : -9)                           // [1, 12]
    return (y + (m <= 2 ? 1 : 0), m, d)
}

// MARK: - DayOfWeek (ISO-8601: Thứ Hai = 1 ... Chủ nhật = 7, khớp java.time.DayOfWeek)

public enum DayOfWeek: Int, Sendable, CaseIterable, Comparable {
    case monday = 1, tuesday, wednesday, thursday, friday, saturday, sunday

    public static func < (lhs: DayOfWeek, rhs: DayOfWeek) -> Bool { lhs.rawValue < rhs.rawValue }

    /// Cộng số ngày, vượt tuần theo đúng ngữ nghĩa java.time (ví dụ chủ nhật + 1 = thứ hai).
    public func plus(_ days: Int) -> DayOfWeek {
        DayOfWeek(rawValue: floorMod(rawValue - 1 + days, 7) + 1)!
    }

    public func minus(_ days: Int) -> DayOfWeek { plus(-days) }
}

// MARK: - CalendarDate (tương đương java.time.LocalDate: chỉ ngày lịch, không giờ/zone)

public struct CalendarDate: Sendable, Equatable, Hashable, Comparable {
    public let year: Int
    public let month: Int
    public let day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    public static func < (lhs: CalendarDate, rhs: CalendarDate) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }

    /// Số ngày từ epoch; dùng để cộng/trừ ngày và tính thứ trong tuần.
    public var daysSinceEpoch: Int { daysFromCivil(year: year, month: month, day: day) }

    public var dayOfWeek: DayOfWeek {
        // 1970-01-01 (z = 0) là thứ Năm = ISO 4.
        DayOfWeek(rawValue: floorMod(daysSinceEpoch + 3, 7) + 1)!
    }

    public func plusDays(_ days: Int) -> CalendarDate {
        let c = civilFromDays(daysSinceEpoch + days)
        return CalendarDate(year: c.year, month: c.month, day: c.day)
    }

    public func minusDays(_ days: Int) -> CalendarDate { plusDays(-days) }

    /// today theo giờ địa phương của thiết bị (mặc định của java.time.LocalDate.now()).
    public static func today(timeZone: TimeZone = .current) -> CalendarDate {
        let now = Date()
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let c = cal.dateComponents([.year, .month, .day], from: now)
        return CalendarDate(year: c.year ?? 1970, month: c.month ?? 1, day: c.day ?? 1)
    }

    /// Parse chuỗi ISO "yyyy-MM-dd" (đúng như LocalDate.parse mặc định của Java).
    public static func parse(_ text: String) throws -> CalendarDate {
        let parts = text.split(separator: "-").map(String.init)
        guard parts.count == 3,
              let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]),
              (1...12).contains(m), (1...31).contains(d) else {
            throw CalendarDateError.invalid(text)
        }
        return CalendarDate(year: y, month: m, day: d)
    }

    public var description: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }
}

public enum CalendarDateError: Error, Equatable {
    case invalid(String)
}

// MARK: - ClockTime (tương đương java.time.LocalTime: chỉ giờ:phút trong ngày)

public struct ClockTime: Sendable, Equatable, Hashable, Comparable {
    public let hour: Int
    public let minute: Int

    public init(hour: Int, minute: Int) {
        self.hour = hour
        self.minute = minute
    }

    public static func < (lhs: ClockTime, rhs: ClockTime) -> Bool {
        lhs.minutes < rhs.minutes
    }

    /// Số phút từ 00:00 (LocalTime.minutes() trong Android).
    public var minutes: Int { hour * 60 + minute }

    public static let midnight = ClockTime(hour: 0, minute: 0)

    /// LocalTime.ofSecondOfDay(floorMod(minute, 1440) * 60)
    public static func atMinute(_ minute: Int) -> ClockTime {
        let m = floorMod(minute, 1440)
        return ClockTime(hour: m / 60, minute: m % 60)
    }

    /// Parse "HH:mm" (có thể có ":ss" ở cuối, bỏ qua) — tương đương LocalTime.parse mặc định
    /// của Java: bắt buộc đúng 2 chữ số cho giờ và phút.
    public static func parse(_ text: String) throws -> ClockTime {
        let comps = text.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard comps.count == 2 || comps.count == 3,
              comps[0].count == 2, comps[1].count == 2,
              comps.count == 2 || comps[2].count == 2,
              let hour = Int(comps[0]), let minute = Int(comps[1]),
              (0...23).contains(hour), (0...59).contains(minute),
              comps.count == 2 || (Int(comps[2]).map { (0...59).contains($0) } ?? false) else {
            throw ClockTimeError.invalid(text)
        }
        return ClockTime(hour: hour, minute: minute)
    }

    public var description: String {
        String(format: "%02d:%02d", hour, minute)
    }
}

public enum ClockTimeError: Error, Equatable {
    case invalid(String)
}
