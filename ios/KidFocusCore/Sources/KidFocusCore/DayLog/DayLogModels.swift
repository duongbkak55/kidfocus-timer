// Port của domain/daylog/DayLog.kt + data/daylog/DayLogCloud.kt (phần thuần, có thể test)

import Foundation

public enum DayLogSource: String, Sendable, CaseIterable {
    case timer = "TIMER"
    case timerDone = "TIMER_DONE"
    case routine = "ROUTINE"
    case manual = "MANUAL"
    case ai = "AI"
    case child = "CHILD"
    case skip = "SKIP"
}

public func dayLogSourceOrManual(_ value: String) -> DayLogSource {
    DayLogSource(rawValue: value) ?? .manual
}

public enum DayLogCategory: String, Sendable, CaseIterable {
    case study = "STUDY"
    case hygiene = "HYGIENE"
    case chores = "CHORES"
    case entertainment = "ENTERTAINMENT"
    case school = "SCHOOL"
    case sleep = "SLEEP"
    case wake = "WAKE"
    case routine = "ROUTINE"
    case other = "OTHER"
}

public enum DayLogError: Error, Equatable {
    case invalid(String)
}

/// Một bản ghi nhật ký thực tế trong ngày (port của DayLogEntry.kt).
public struct DayLogEntry: Sendable, Equatable, Hashable, Identifiable {
    public var id: String
    public var profileId: String
    public var date: CalendarDate
    public var taskId: Int64?
    public var name: String
    public var category: DayLogCategory
    public var startMinute: Int
    public var endMinute: Int?
    public var source: DayLogSource
    public var createdAt: Int64
    public var updatedAt: Int64
    public var deleted: Bool

    public init(
        id: String = UUID().uuidString,
        profileId: String,
        date: CalendarDate,
        taskId: Int64? = nil,
        name: String,
        category: DayLogCategory,
        startMinute: Int,
        endMinute: Int? = nil,
        source: DayLogSource,
        createdAt: Int64,
        updatedAt: Int64? = nil,
        deleted: Bool = false
    ) {
        self.id = id
        self.profileId = profileId
        self.date = date
        self.taskId = taskId
        self.name = name
        self.category = category
        self.startMinute = startMinute
        self.endMinute = endMinute
        self.source = source
        self.createdAt = createdAt
        self.updatedAt = updatedAt ?? createdAt
        self.deleted = deleted
    }

    public func validate() throws {
        guard UUID(uuidString: id)?.uuidString == id else {
            throw DayLogError.invalid("id")
        }
        guard !profileId.isEmpty, profileId.utf16.count <= 64 else {
            throw DayLogError.invalid("profileId")
        }
        guard !name.isEmpty, name.utf16.count <= 80 else {
            throw DayLogError.invalid("name")
        }
        guard (0...1439).contains(startMinute), (endMinute.map { (0...1439).contains($0) } ?? true) else {
            throw DayLogError.invalid("minutes")
        }
        guard (taskId.map { $0 > 0 } ?? true) else {
            throw DayLogError.invalid("taskId")
        }
        if source == .skip {
            guard taskId != nil, endMinute == nil else {
                throw DayLogError.invalid("skip requires taskId and no endMinute")
            }
        }
        guard createdAt > 0, updatedAt >= createdAt else {
            throw DayLogError.invalid("timestamps")
        }
    }

    /// Số phút thực tế; end < start nghĩa là qua nửa đêm (+1440).
    public var durationMinutes: Int? {
        guard let end = endMinute else { return nil }
        return end < startMinute ? end + 1440 - startMinute : end - startMinute
    }
}

/// Equal-version deletes win; other ties use a stable field ordering so devices converge
/// (port của newerDayLog — so sánh chuỗi đầy đủ như Kotlin toString, ở đây so sánh từng trường).
public func newerDayLog(_ local: DayLogEntry?, _ incoming: DayLogEntry) -> DayLogEntry {
    guard let local else { return incoming }
    if incoming.updatedAt > local.updatedAt { return incoming }
    if incoming.updatedAt == local.updatedAt {
        if incoming.deleted, !local.deleted { return incoming }
        if incoming.deleted == local.deleted {
            // "toString()" của Kotlin với data class là thứ tự field cố định — mô phỏng bằng tuple.
            let localKey = dayLogSortKey(local)
            let incomingKey = dayLogSortKey(incoming)
            if incomingKey > localKey { return incoming }
        }
    }
    return local
}

private func dayLogSortKey(_ e: DayLogEntry) -> String {
    // Thứ tự field của data class DayLogEntry trong Kotlin.
    [
        e.id, e.profileId, e.date.description, e.taskId.map(String.init) ?? "null", e.name,
        e.category.rawValue, String(e.startMinute), e.endMinute.map(String.init) ?? "null",
        e.source.rawValue, String(e.createdAt), String(e.updatedAt), String(e.deleted),
    ].joined(separator: "|")
}

/// Codec cloud (sync v2) cho day log — port của DayLogCloud.kt.
public enum DayLogCloud {
    public static let schemaVersion = 2

    public static func toCloud(_ entry: DayLogEntry) -> [String: Any?] {
        // Chỉ ghi key có giá trị — tránh Optional.none bọc trong Any? làm sai việc đọc lại.
        var map: [String: Any?] = [
            "profile_id": entry.profileId,
            "date": entry.date.description,
            "name": entry.name,
            "category": entry.category.rawValue,
            "start_minute": entry.startMinute,
            "source": entry.source.rawValue,
            "created_at": entry.createdAt,
            "updated_at": entry.updatedAt,
            "deleted": entry.deleted,
            "schemaVersion": schemaVersion,
        ]
        if let taskId = entry.taskId { map["task_id"] = taskId }
        if let endMinute = entry.endMinute { map["end_minute"] = endMinute }
        return map
    }

    public static func fromCloud(_ id: String, _ data: [String: Any?]?) -> DayLogEntry? {
        guard let data else { return nil }
        func number(_ key: String) -> Int64? {
            guard let value = data[key] as? NSNumber else { return nil }
            let asDouble = value.doubleValue
            guard asDouble.isFinite, asDouble == Double(value.int64Value) else { return nil }
            return value.int64Value
        }
        guard let profileId = data["profile_id"] as? String,
              let dateText = data["date"] as? String,
              let date = try? CalendarDate.parse(dateText),
              let name = data["name"] as? String,
              let categoryText = data["category"] as? String,
              let category = DayLogCategory(rawValue: categoryText),
              let sourceText = data["source"] as? String,
              let start = number("start_minute"),
              let createdAt = number("created_at"),
              let updatedAt = number("updated_at"),
              let deleted = data["deleted"] as? Bool,
              (0...1439).contains(Int(start)),
              (data["end_minute"] == nil || ((data["end_minute"] as? NSNumber).map { (0...1439).contains($0.intValue) } ?? false))
        else { return nil }
        let entry = DayLogEntry(
            id: id,
            profileId: profileId,
            date: date,
            taskId: (data["task_id"] as? NSNumber)?.int64Value,
            name: name,
            category: category,
            startMinute: Int(start),
            endMinute: (data["end_minute"] as? NSNumber).map { Int($0.intValue) },
            source: dayLogSourceOrManual(sourceText),
            createdAt: createdAt,
            updatedAt: updatedAt,
            deleted: deleted
        )
        return (try? entry.validate()) != nil ? entry : nil
    }
}
