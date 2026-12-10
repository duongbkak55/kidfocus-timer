// ContractRules — port thuần Swift của shared/contract/rules.js (hợp đồng dùng chung R2:
// web, Android và iOS phải cho cùng kết quả với fixture shared/contract/fixtures/core-rules.json).

import Foundation

public enum ContractRules {
    public static let goalDefault = 60
    public static let goalMin = 30
    public static let goalMax = 240

    /// Tên độ khó 3 mức Dễ/Vừa/Khó (R3).
    public static let difficultyNames = [1: "Dễ", 2: "Vừa", 3: "Khó"]

    private static func int(_ v: SyncValue?, _ fallback: Int) -> Int {
        v?.intValue.map(Int.init) ?? fallback
    }

    /// Mục tiêu ngày bằng phút: một nguồn sự thật = settings, mặc định 60, clamp 30..240 (R1/N3).
    public static func dailyGoalMinutes(_ settings: [String: SyncValue]) -> Int {
        min(max(int(settings["dailyGoalMinutes"], goalDefault), goalMin), goalMax)
    }

    /// Tiến độ mục tiêu ngày dưới dạng tỉ lệ 0..1 (thanh Home).
    public static func goalProgress(minutes: SyncValue?, goal: SyncValue?) -> Double {
        let g = int(goal, goalDefault)
        if g <= 0 { return 0 }
        return min(1, max(0, Double(int(minutes, 0)) / Double(g)))
    }

    /// Số phút focus hôm nay = floor(tổng giây các phiên FOCUS / 60); break không tính.
    public static func focusMinutes(_ sessions: [SyncValue]) -> Int {
        let total = sessions.reduce(Int64(0)) { acc, s in
            guard let o = s.objectValue, o["isFocus"]?.boolValue == true else { return acc }
            return acc + max(0, o["durationSeconds"]?.intValue ?? 0)
        }
        return Int(total / 60)
    }

    /// Chuỗi ngày liên tiếp: bắt đầu từ hôm nay nếu đã xong, ngược lại từ hôm qua;
    /// đếm lùi các ngày đã hoàn thành. (localDate/prevDay của JS tính theo ngày lịch địa phương,
    /// CalendarDate ở đây là ngày lịch thuần nên cùng ngữ nghĩa.)
    public static func streakDays(_ completedISO: [String], _ todayISO: String) -> Int {
        guard let today = try? CalendarDate.parse(todayISO) else { return 0 }
        let done = Set(completedISO)
        var cursor = done.contains(todayISO) ? today : today.minusDays(1)
        var streak = 0
        while done.contains(cursor.description) {
            streak += 1
            cursor = cursor.minusDays(1)
        }
        return streak
    }

    /// Streak từ các completion doc (dạng cloud): hàng { deleted, entity: { occurrenceDate } }.
    public static func streakFromCompletions(_ rows: [SyncParsed], _ todayISO: String) -> Int {
        let dates = rows.compactMap { row -> String? in
            guard !row.deleted else { return nil }
            return row.entity["occurrenceDate"]?.stringValue
        }
        return streakDays(dates, todayISO)
    }

    /// Tên hiển thị của độ khó 1..3 (Dễ/Vừa/Khó); mặc định Vừa.
    public static func difficultyName(_ diff: SyncValue?) -> String {
        difficultyNames[int(diff, 2)] ?? difficultyNames[2]!
    }

    /// Đạp độ khó Dễ(1) -> Vừa(2) -> Khó(3) -> Dễ(1).
    public static func nextDifficulty(_ diff: SyncValue?) -> Int {
        (int(diff, 2) % 3) + 1
    }

    /// Level của engine theo độ khó đã chọn: Khó -> 3, còn lại 2
    /// (level 1 dành riêng cho band 4-5 "Làm quen", caller tự ép).
    public static func engineLevel(_ diff: SyncValue?) -> Int {
        int(diff, 2) == 3 ? 3 : 2
    }

    /// Task có vào ngày: daysOfWeek giữ mã hóa java.util.Calendar "1=CN..7=T7".
    public static func taskOnDate(_ daysOfWeek: SyncValue?, _ dateISO: String) -> Bool {
        let days = str(daysOfWeek).split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        guard let date = try? CalendarDate.parse(dateISO) else { return false }
        return days.contains(DayCodec.toCalendar(date.dayOfWeek))
    }

    /// Routine có vào ngày: bit (ISO day - 1) của repeatDaysMask, Thứ Hai = bit 0, CN = bit 6.
    public static func routineOnDate(_ repeatDaysMask: SyncValue?, _ dateISO: String) -> Bool {
        let mask = int(repeatDaysMask, 0)
        guard let date = try? CalendarDate.parse(dateISO) else { return false }
        return mask & (1 << (date.dayOfWeek.rawValue - 1)) != 0
    }

    private static func str(_ v: SyncValue?, _ fallback: String = "") -> String {
        v?.stringValue ?? fallback
    }
}
