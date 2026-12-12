// SyncV2 — port thuần Swift của shared/sync/sync-v2.js (chuẩn sync v2 chạy cả web lẫn Android;
// bản Kotlin đối chiếu ở app/.../data/cloud/SyncV2Model.kt). Không phụ thuộc Firebase/UIKit,
// app iOS dùng để merge LWW/tombstone với Firestore. Giữ nguyên coercion và chính sách xung đột.
//
// Layout Firestore: users/{uid}/sync/meta (schemaVersion 2, migratedAtMillis)
//                   users/{uid}/{collection}/{docId} cho mọi collection trong `collections`
// Mỗi doc = các trường entity + updatedAtMillis + deviceId + deleted (tombstone) + schemaVersion.

import Foundation

public enum SyncV2Error: Error, Equatable, Sendable {
    case notV1Snapshot
    case unknownCollection(String)
}

/// Một document Firestore chuẩn sync v2.
public struct SyncDoc: Equatable, Sendable {
    public let collection: String
    public let id: String
    public let data: [String: SyncValue]

    public init(collection: String, id: String, data: [String: SyncValue]) {
        self.collection = collection
        self.id = id
        self.data = data
    }
}

/// Kết quả parse một document từ cloud.
public struct SyncParsed: Equatable, Sendable {
    public let id: String
    public let entity: [String: SyncValue]
    public let updatedAtMillis: Int64
    public let deviceId: String
    public let deleted: Bool

    public init(id: String, entity: [String: SyncValue], updatedAtMillis: Int64, deviceId: String, deleted: Bool) {
        self.id = id
        self.entity = entity
        self.updatedAtMillis = updatedAtMillis
        self.deviceId = deviceId
        self.deleted = deleted
    }
}

public enum SyncWinner: String, Sendable {
    case local
    case remote
}

public enum CompletionBetter: String, Sendable {
    case local
    case remote
    case tie
}

public struct SyncMigration: Equatable, Sendable {
    public let docs: [SyncDoc]
    public let settings: [String: SyncValue]?

    public init(docs: [SyncDoc], settings: [String: SyncValue]?) {
        self.docs = docs
        self.settings = settings
    }
}

public enum SyncV2 {
    public static let schemaVersion: Int64 = 2
    /// Object.keys(SPECS) của sync-v2.js.
    public static let collections = ["tasks", "routines", "completions", "sessions", "profiles"]
    /// Thứ tự migrate v1: routines trước completions để lọc completion mồ côi.
    public static let migrationOrder = ["profiles", "tasks", "routines", "sessions", "completions"]
    public static let ageBands = ["2-3", "4-5", "5-6", "l1", "l2", "l3"]
    public static let statuses = ["PENDING", "ON_TIME", "LATE", "MISSED"]
    public static let defaultProfile = "default"
    public static let defaultAgeBand = "4-5"

    private static let maxSafe = SyncValue.maxSafeInteger

    /// ID số mới: số nguyên dương ngẫu nhiên trong 1...2^52 (khớp newId của sync-v2.js,
    /// tránh va chạm autoGenerate giữa các thiết bị — xem ScheduleIds).
    public static func newId(_ rand: () -> Double = { Double.random(in: 0..<1) }) -> Int64 {
        Int64(floor(rand() * 4_503_599_627_370_496)) + 1 // 2^52
    }

    // MARK: Coercion (đúng ngữ nghĩa JS: int()/str()/bool()/clamp()/posId())

    static func int(_ v: SyncValue?, _ fallback: Int64 = 0) -> Int64 {
        switch v {
        case .some(.int(let i)): return i
        case .some(.double(let d)):
            guard d.isFinite else { return fallback }
            if d >= Double(Int64.max) { return Int64.max }
            if d <= Double(Int64.min) { return Int64.min }
            return Int64(d) // Int64(Double) cắt về 0 như Math.trunc
        default: return fallback
        }
    }

    static func str(_ v: SyncValue?, _ fallback: String = "") -> String {
        v?.stringValue ?? fallback
    }

    static func bool(_ v: SyncValue?, _ fallback: Bool = false) -> Bool {
        v?.boolValue ?? fallback
    }

    static func clamp(_ v: Int64, _ lo: Int64, _ hi: Int64) -> Int64 {
        min(hi, max(lo, v))
    }

    /// posId của JS: Number.isSafeInteger(v) && v > 0.
    static func posId(_ v: SyncValue?) -> Int64? {
        guard let i = v?.intValue else { return nil }
        return (1...maxSafe).contains(i) ? i : nil
    }

    /// Cắt chuỗi theo số code point (tương đương [...s].slice(0, limit) của JS).
    static func codePointPrefix(_ s: String, _ limit: Int) -> String {
        s.unicodeScalars.prefix(limit).map(String.init).joined()
    }

    /// Cắt chuỗi theo đơn vị UTF-16 (tương đương s.slice(0, limit) của JS / take() của Kotlin).
    static func utf16Prefix(_ s: String, _ limit: Int) -> String {
        String(decoding: s.utf16.prefix(limit), as: UTF16.self)
    }

    // MARK: Per-collection field rules (đối chiếu coercion bản v1 Kotlin fromCloud)

    /// daysOfWeek giữ nguyên mã hóa java.util.Calendar: chuỗi "2,3,4,5,6" (1=CN … 7=T7).
    public static func normalizeDays(_ v: SyncValue?) -> String {
        let parts = str(v).split(separator: ",")
        var days: Set<Int> = []
        for part in parts {
            let t = part.trimmingCharacters(in: .whitespaces)
            // parseInt(x.trim(), 10): dấu optional + các chữ số đầu
            guard let range = t.range(of: #"^[+-]?\d+"#, options: .regularExpression),
                  let d = Int(t[range]) else { continue }
            if (1...7).contains(d) { days.insert(d) }
        }
        return days.sorted().map(String.init).joined(separator: ",")
    }

    /// Parse và chuẩn hóa một entity của collection; trả nil nếu không hợp lệ.
    /// Trả nil cả khi collection không tồn tại (fromDoc bỏ qua; toDoc ném lỗi riêng).
    static func specParse(_ collection: String, _ m: [String: SyncValue]) -> [String: SyncValue]? {
        switch collection {
        case "tasks":
            let e: [String: SyncValue] = [
                "id": posId(m["id"]).map(SyncValue.int) ?? .null,
                "taskType": .string(str(m["taskType"])),
                "name": .string(str(m["name"]).trimmingCharacters(in: .whitespacesAndNewlines)),
                "emoji": .string(str(m["emoji"], "📚")),
                "hour": .int(clamp(int(m["hour"]), 0, 23)),
                "minute": .int(clamp(int(m["minute"]), 0, 59)),
                "daysOfWeek": .string(normalizeDays(m["daysOfWeek"])),
                "focusDurationMinutes": .int(clamp(int(m["focusDurationMinutes"], 25), 5, 120)),
                "breakDurationMinutes": .int(clamp(int(m["breakDurationMinutes"], 5), 1, 30)),
                "enabled": .bool(bool(m["enabled"], true)),
                "isCustom": .bool(bool(m["isCustom"])),
                "childProfileId": .string(str(m["childProfileId"], defaultProfile)),
            ]
            guard e["id"]?.intValue != nil, !e["name"]!.stringValue!.isEmpty else { return nil }
            return e
        case "routines":
            let linked: SyncValue = m["linkedTimerMinutes"].flatMap { v -> SyncValue? in
                v == .null ? nil : .int(clamp(int(v, 25), 5, 120))
            } ?? .null
            let e: [String: SyncValue] = [
                "id": posId(m["id"]).map(SyncValue.int) ?? .null,
                "title": .string(str(m["title"]).trimmingCharacters(in: .whitespacesAndNewlines)),
                "emoji": .string(str(m["emoji"], "⭐")),
                "deadlineMinutes": .int(clamp(int(m["deadlineMinutes"]), 0, 1439)),
                "repeatDaysMask": .int(clamp(int(m["repeatDaysMask"], 127), 1, 127)), // bit (ISO 1..7) - 1, Thứ Hai = bit 0
                "reminderMinutesBefore": .int(clamp(int(m["reminderMinutesBefore"], 15), 0, 180)),
                "enabled": .bool(bool(m["enabled"], true)),
                "linkedTimerMinutes": linked,
                "createdAtMillis": .int(max(0, int(m["createdAtMillis"]))),
                "childProfileId": .string(str(m["childProfileId"], defaultProfile)),
            ]
            guard e["id"]?.intValue != nil, !e["title"]!.stringValue!.isEmpty else { return nil }
            return e
        case "completions":
            // Một completion cho một lần xuất hiện routine; doc id là khóa tự nhiên để các thiết bị hội tụ.
            let status = str(m["status"])
            let e: [String: SyncValue] = [
                "routineId": posId(m["routineId"]).map(SyncValue.int) ?? .null,
                "occurrenceDate": .string(str(m["occurrenceDate"])),
                "scheduledDeadlineMillis": .int(max(0, int(m["scheduledDeadlineMillis"]))),
                "completedAtMillis": .int(max(0, int(m["completedAtMillis"]))),
                "status": statuses.contains(status) ? .string(status) : .null,
            ]
            guard e["routineId"]?.intValue != nil,
                  let date = e["occurrenceDate"]?.stringValue,
                  date.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil,
                  e["status"] != .null else { return nil }
            return e
        case "sessions":
            let taskId: SyncValue = {
                if case .string(let t)? = m["taskId"], !t.trimmingCharacters(in: .whitespaces).isEmpty { return .string(t) }
                return .null
            }()
            let taskTitle: SyncValue = {
                if case .string(let t)? = m["taskTitle"], !t.trimmingCharacters(in: .whitespaces).isEmpty { return .string(t) }
                return .null
            }()
            let e: [String: SyncValue] = [
                "id": posId(m["id"]).map(SyncValue.int) ?? .null,
                "durationSeconds": .int(max(0, int(m["durationSeconds"]))),
                "isFocus": .bool(bool(m["isFocus"])),
                "timestampMillis": .int(max(0, int(m["timestampMillis"]))),
                "childProfileId": .string(str(m["childProfileId"], defaultProfile)),
                "taskId": taskId,
                "taskTitle": taskTitle,
                "completed": .bool(bool(m["completed"], true)),
            ]
            guard e["id"]?.intValue != nil, let ts = e["timestampMillis"]?.intValue, ts > 0 else { return nil }
            return e
        case "profiles":
            let id = utf16Prefix(str(m["id"]), 64)
            let name = utf16Prefix(str(m["name"]).trimmingCharacters(in: .whitespacesAndNewlines), 40)
            let band = str(m["ageBand"])
            let e: [String: SyncValue] = [
                "id": .string(id),
                "name": .string(name),
                "avatarEmoji": .string(codePointPrefix(str(m["avatarEmoji"], "🐣"), 8)),
                "ageBand": .string(ageBands.contains(band) ? band : defaultAgeBand),
                "createdAtMillis": .int(max(0, int(m["createdAtMillis"]))),
                "archived": .bool(bool(m["archived"])),
            ]
            guard !id.isEmpty, !name.isEmpty, !id.contains("/") else { return nil }
            return e
        default:
            return nil
        }
    }

    /// Doc id của entity đã parse (khớp docId của sync-v2.js).
    public static func docId(_ collection: String, _ entity: [String: SyncValue]) -> String {
        switch collection {
        case "profiles":
            return entity["id"]?.stringValue ?? ""
        case "completions":
            return "\(entity["routineId"]?.intValue ?? 0)_\(entity["occurrenceDate"]?.stringValue ?? "")"
        default:
            return "\(entity["id"]?.intValue ?? 0)"
        }
    }

    /// Dựng document Firestore cho một entity; trả nil nếu entity không hợp lệ.
    public static func toDoc(
        _ collection: String,
        _ entity: [String: SyncValue],
        nowMillis: Int64,
        deviceId: String,
        deleted: Bool = false
    ) throws -> SyncDoc? {
        guard collections.contains(collection) else { throw SyncV2Error.unknownCollection(collection) }
        guard let e = specParse(collection, entity) else { return nil }
        var data = e
        data["updatedAtMillis"] = .int(nowMillis)
        data["deviceId"] = .string(String(deviceId))
        data["deleted"] = .bool(deleted)
        data["schemaVersion"] = .int(schemaVersion)
        return SyncDoc(collection: collection, id: docId(collection, e), data: data)
    }

    /// Parse một document từ cloud; trả nil nếu schema sai, doc id không khớp hoặc entity lỗi.
    public static func fromDoc(_ collection: String, _ id: String, _ data: [String: SyncValue]) -> SyncParsed? {
        guard collections.contains(collection), int(data["schemaVersion"]) == schemaVersion else { return nil }
        guard let entity = specParse(collection, data) else { return nil }
        guard docId(collection, entity) == id else { return nil } // doc id phải khớp khóa của nó
        return SyncParsed(
            id: id,
            entity: entity,
            updatedAtMillis: max(0, int(data["updatedAtMillis"])),
            deviceId: str(data["deviceId"]),
            deleted: bool(data["deleted"])
        )
    }

    // MARK: Last-writer-wins

    /// LWW theo item. Hòa updatedAtMillis thì so deviceId (chuỗi) để mọi client chọn cùng một winner.
    /// Completions dùng chính sách miền thay thế (ON_TIME thắng, rồi thời điểm hoàn thành sớm nhất).
    public static func pickWinner(_ collection: String, _ local: SyncParsed?, _ remote: SyncParsed?) -> SyncWinner {
        guard let local else { return .remote }
        guard let remote else { return .local }
        if collection == "completions", !local.deleted, !remote.deleted {
            switch betterCompletion(local.entity, remote.entity) {
            case .tie: return lww(local, remote)
            case .local: return .local
            case .remote: return .remote
            }
        }
        return lww(local, remote)
    }

    static func lww(_ local: SyncParsed, _ remote: SyncParsed) -> SyncWinner {
        if remote.updatedAtMillis != local.updatedAtMillis {
            return remote.updatedAtMillis > local.updatedAtMillis ? .remote : .local
        }
        return remote.deviceId > local.deviceId ? .remote : .local
    }

    /// Đối chiếu RoutineCompletionPolicy.better: ON_TIME thắng, rồi completedAtMillis sớm hơn.
    public static func betterCompletion(_ a: [String: SyncValue], _ b: [String: SyncValue]) -> CompletionBetter {
        let aOn = a["status"]?.stringValue == "ON_TIME"
        let bOn = b["status"]?.stringValue == "ON_TIME"
        if aOn != bOn { return aOn ? .local : .remote }
        let aAt = int(a["completedAtMillis"])
        let bAt = int(b["completedAtMillis"])
        if aAt != bAt { return aAt < bAt ? .local : .remote }
        return .tie
    }

    // MARK: Migration v1 → v2

    /// One-time migration của snapshot v1 (users/{uid}/backups/current) thành các doc v2.
    /// Trả { docs, settings } — caller ghi theo batch ≤ 450 rồi set users/{uid}/sync/meta.
    /// Completion tham chiếu routine không còn sẽ bị bỏ (giống v1 applyRemote).
    public static func migrateV1(
        _ snapshot: [String: SyncValue],
        nowMillis: Int64,
        deviceId: String
    ) throws -> SyncMigration {
        guard int(snapshot["schemaVersion"]) == 1 else { throw SyncV2Error.notV1Snapshot }
        let at = max(0, int(snapshot["updatedAtMillis"], nowMillis))
        let keys = [
            "profiles": "childProfiles",
            "tasks": "scheduledTasks",
            "routines": "routines",
            "sessions": "sessions",
            "completions": "routineCompletions",
        ]
        var docs: [SyncDoc] = []
        var routineIds: Set<Int64> = []
        for collection in migrationOrder {
            var seen: [String: SyncDoc] = [:]
            var order: [String] = []
            let list = snapshot[keys[collection] ?? ""]?.arrayValue ?? []
            for raw in list {
                guard case .object(let row) = raw else { continue }
                if collection == "completions", let rid = posId(row["routineId"]), !routineIds.contains(rid) { continue }
                guard let d = try toDoc(collection, row, nowMillis: at, deviceId: "migration-v1") else { continue }
                if collection == "routines", let rid = d.data["id"]?.intValue { routineIds.insert(rid) }
                if let prev = seen[d.id], collection == "completions",
                   betterCompletion(prev.data, d.data) != .remote { continue }
                if seen[d.id] == nil { order.append(d.id) }
                seen[d.id] = d
            }
            docs.append(contentsOf: order.map { seen[$0]! })
        }
        var settings: [String: SyncValue]?
        if case .object(let s)? = snapshot["settings"] {
            var parsed = parseSettings(s)
            parsed["updatedAtMillis"] = .int(at)
            parsed["deviceId"] = .string(String(deviceId))
            parsed["schemaVersion"] = .int(schemaVersion)
            settings = parsed
        }
        return SyncMigration(docs: docs, settings: settings)
    }

    // MARK: Settings (users/{uid}/sync/settings — một doc LWW)

    /// Các key đã đồng bộ (đ_DEVICE-only như PIN và onboarding KHÔNG nằm trong này).
    public static func parseSettings(_ m: [String: SyncValue]) -> [String: SyncValue] {
        var out: [String: SyncValue] = [
            "focusDurationMinutes": .int(clamp(int(m["focusDurationMinutes"], 25), 5, 120)),
            "breakDurationMinutes": .int(clamp(int(m["breakDurationMinutes"], 5), 1, 30)),
            "dailyGoalMinutes": .int(clamp(int(m["dailyGoalMinutes"], 60), 30, 240)),
            "appTheme": .string(str(m["appTheme"], "DEFAULT")),
            "soundEnabled": .bool(bool(m["soundEnabled"], true)),
            "vibrationEnabled": .bool(bool(m["vibrationEnabled"], true)),
            "learningAgeBand": .string(ageBands.contains(str(m["learningAgeBand"])) ? str(m["learningAgeBand"]) : defaultAgeBand),
            "calmModeEnabled": .bool(bool(m["calmModeEnabled"])),
            "allowChildExtendFocus": .bool(bool(m["allowChildExtendFocus"])),
            "maxExtraFocusMinutes": .int(int(m["maxExtraFocusMinutes"])),
            // Nhắc việc qua push (phụ huynh điều khiển)
            "remindersEnabled": .bool(bool(m["remindersEnabled"], true)),
            "reminderQuietStartMinute": .int(clamp(int(m["reminderQuietStartMinute"], 1200), 0, 1439)), // 20:00
            "reminderQuietEndMinute": .int(clamp(int(m["reminderQuietEndMinute"], 420), 0, 1439)),    // 07:00
        ]
        // Opaque với contract: giữ nguyên để ScheduleJson/SchedulePlanJson của app là nguồn thật.
        if case .object(let a)? = m["scheduleAnchors"] { out["scheduleAnchors"] = .object(a) }
        if case .object(let p)? = m["schedulePlans"] { out["schedulePlans"] = .object(p) }
        return out
    }
}
