// Port của domain/schedule/DayCodec.kt và ScheduleIds.kt

/// Calendar của Android dùng Chủ nhật = 1; routine bit 0 là Thứ hai (ISO).
public enum DayCodec {
    public static func toCalendar(_ day: DayOfWeek) -> Int { day.rawValue % 7 + 1 }

    public static func fromCalendar(_ day: Int) throws -> DayOfWeek {
        guard (1...7).contains(day) else { throw DayCodecError.invalidDay(day) }
        return DayOfWeek(rawValue: day == 1 ? 7 : day - 1)!
    }

    public static func toMask(_ days: Set<DayOfWeek>) -> Int {
        days.reduce(0) { $0 | (1 << ($1.rawValue - 1)) }
    }

    public static func fromMask(_ mask: Int) throws -> Set<DayOfWeek> {
        guard (0...127).contains(mask) else { throw DayCodecError.invalidMask(mask) }
        return Set(DayOfWeek.allCases.filter { mask & (1 << ($0.rawValue - 1)) != 0 })
    }

    public static func fromCalendar(_ days: Set<Int>) throws -> Set<DayOfWeek> {
        Set(try days.map(fromCalendar))
    }

    public static func toCalendar(_ days: Set<DayOfWeek>) -> Set<Int> {
        Set(days.map(toCalendar))
    }
}

public enum DayCodecError: Error, Equatable {
    case invalidDay(Int)
    case invalidMask(Int)
}

/// Sinh ID 52-bit ngẫu nhiên: chính xác cả trong JavaScript và tránh va chạm
/// autoGenerate của Room giữa các thiết bị (port của ScheduleIds.kt).
public enum ScheduleIds {
    /// ID mới luôn dương và nằm trong khoảng 1...(2^52), lớn hơn mọi Int32.
    public static func newId() -> Int64 {
        Int64(bitPattern: UInt64.random(in: .min ... .max) >> 12) + 1
    }
}
