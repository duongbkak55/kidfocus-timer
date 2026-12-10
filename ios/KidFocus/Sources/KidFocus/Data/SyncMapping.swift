// SyncMapping — chuyển đổi giữa record SwiftData của app và entity định dạng sync v2
// (SyncValue trong KidFocusCore, khớp shared/sync/sync-v2.js). Dùng chung cho
// CloudSyncService (đẩy/nhận Firestore) và AppStore (ghi tombstone khi xoá local).

import Foundation
import KidFocusCore

enum SyncMapping {
    // MARK: Tasks

    static func taskEntity(_ r: ScheduledTaskRecord) -> [String: SyncValue] {
        [
            "id": .int(r.id),
            "taskType": .string(r.taskType),
            "name": .string(r.name),
            "emoji": .string(r.emoji),
            "hour": .int(Int64(r.hour)),
            "minute": .int(Int64(r.minute)),
            "daysOfWeek": .string(r.daysOfWeek),
            "focusDurationMinutes": .int(Int64(r.focusDurationMinutes)),
            "breakDurationMinutes": .int(Int64(r.breakDurationMinutes)),
            "enabled": .bool(r.enabled),
            "isCustom": .bool(r.isCustom),
            "childProfileId": .string(r.childProfileId),
        ]
    }

    static func taskFromEntity(_ e: [String: SyncValue]) -> ScheduledTask? {
        guard let id = e["id"]?.intValue,
              let name = e["name"]?.stringValue, !name.isEmpty
        else { return nil }
        return ScheduledTask(
            id: id,
            taskType: TaskType(rawValue: e["taskType"]?.stringValue ?? "") ?? .custom,
            name: name,
            emoji: e["emoji"]?.stringValue ?? "📚",
            hour: Int(e["hour"]?.intValue ?? 0),
            minute: Int(e["minute"]?.intValue ?? 0),
            daysOfWeek: Set(SyncV2.normalizeDays(e["daysOfWeek"]).split(separator: ",").compactMap {
                Int($0.trimmingCharacters(in: .whitespaces))
            }),
            focusDurationMinutes: Int(e["focusDurationMinutes"]?.intValue ?? 25),
            breakDurationMinutes: Int(e["breakDurationMinutes"]?.intValue ?? 5),
            enabled: e["enabled"]?.boolValue ?? true,
            isCustom: e["isCustom"]?.boolValue ?? false,
            childProfileId: e["childProfileId"]?.stringValue ?? SyncV2.defaultProfile
        )
    }

    // MARK: Sessions

    static func sessionEntity(_ r: FocusSessionRecord) -> [String: SyncValue] {
        var e: [String: SyncValue] = [
            "id": .int(r.id),
            "durationSeconds": .int(Int64(r.durationSeconds)),
            "isFocus": .bool(r.isFocus),
            "timestampMillis": .int(r.timestampMillis),
            "childProfileId": .string(r.childProfileId),
            "taskId": r.taskId.map(SyncValue.string) ?? .null,
            "taskTitle": r.taskTitle.map(SyncValue.string) ?? .null,
            "completed": .bool(r.completed),
        ]
        if let t = r.scheduledTaskId { e["scheduledTaskId"] = .int(t) }
        return e
    }

    static func sessionFromEntity(_ e: [String: SyncValue]) -> FocusSession? {
        guard let id = e["id"]?.intValue, let ts = e["timestampMillis"]?.intValue, ts > 0 else { return nil }
        return FocusSession(
            id: id,
            durationSeconds: Int(e["durationSeconds"]?.intValue ?? 0),
            isFocus: e["isFocus"]?.boolValue ?? false,
            timestampMillis: ts,
            childProfileId: e["childProfileId"]?.stringValue ?? SyncV2.defaultProfile,
            scheduledTaskId: e["scheduledTaskId"]?.intValue,
            taskId: e["taskId"]?.stringValue,
            taskTitle: e["taskTitle"]?.stringValue,
            completed: e["completed"]?.boolValue ?? true
        )
    }

    // MARK: Routines

    static func routineEntity(_ r: RoutineRecord) -> [String: SyncValue] {
        [
            "id": .int(r.id),
            "title": .string(r.title),
            "emoji": .string(r.emoji),
            "deadlineMinutes": .int(Int64(r.deadlineMinutes)),
            "repeatDaysMask": .int(Int64(r.repeatDaysMask)),
            "reminderMinutesBefore": .int(Int64(r.reminderMinutesBefore)),
            "enabled": .bool(r.enabled),
            "linkedTimerMinutes": r.linkedTimerMinutes.map { .int(Int64($0)) } ?? .null,
            "createdAtMillis": .int(r.createdAtMillis),
            "childProfileId": .string(r.childProfileId),
        ]
    }

    static func routineFromEntity(_ e: [String: SyncValue]) -> RoutineRecord? {
        guard let id = e["id"]?.intValue,
              let title = e["title"]?.stringValue, !title.isEmpty
        else { return nil }
        return RoutineRecord(
            id: id,
            title: title,
            emoji: e["emoji"]?.stringValue ?? "⭐",
            deadlineMinutes: Int(e["deadlineMinutes"]?.intValue ?? 0),
            repeatDaysMask: Int(e["repeatDaysMask"]?.intValue ?? 127),
            reminderMinutesBefore: Int(e["reminderMinutesBefore"]?.intValue ?? 15),
            enabled: e["enabled"]?.boolValue ?? true,
            linkedTimerMinutes: e["linkedTimerMinutes"]?.intValue.map(Int.init),
            createdAtMillis: e["createdAtMillis"]?.intValue,
            childProfileId: e["childProfileId"]?.stringValue ?? SyncV2.defaultProfile
        )
    }

    // MARK: Completions (doc id = "{routineId}_{occurrenceDate}")

    static func completionEntity(_ r: RoutineCompletionRecord) -> [String: SyncValue] {
        [
            "routineId": .int(r.routineId),
            "occurrenceDate": .string(r.occurrenceDate),
            "scheduledDeadlineMillis": .int(r.scheduledDeadlineMillis),
            "completedAtMillis": .int(r.completedAtMillis),
            "status": .string(r.status),
        ]
    }

    // MARK: Profiles

    static func profileEntity(_ p: ChildProfileRecord) -> [String: SyncValue] {
        [
            "id": .string(p.id),
            "name": .string(p.name),
            "avatarEmoji": .string(p.avatarEmoji),
            "ageBand": .string(p.ageBand),
            "createdAtMillis": .int(p.createdAtMillis),
            "archived": .bool(p.archived),
        ]
    }

    static func profileFromEntity(_ e: [String: SyncValue]) -> ChildProfileRecord? {
        guard let id = e["id"]?.stringValue, !id.isEmpty,
              let name = e["name"]?.stringValue, !name.isEmpty
        else { return nil }
        return ChildProfileRecord(
            id: id,
            name: name,
            avatarEmoji: e["avatarEmoji"]?.stringValue ?? "🐣",
            ageBand: AgeBand.normalize(e["ageBand"]?.stringValue ?? AgeBand.defaultId),
            createdAtMillis: e["createdAtMillis"]?.intValue ?? 0,
            archived: e["archived"]?.boolValue ?? false
        )
    }

    // MARK: Settings (một doc LWW; KHÔNG gồm PIN/onboarding — device-only)

    static func settingsEntity(_ record: AppSettingsRecord, anchors: ScheduleAnchors, plan: SchedulePlan?) -> [String: SyncValue] {
        var e: [String: SyncValue] = [
            "focusDurationMinutes": .int(Int64(record.focusDurationMinutes)),
            "breakDurationMinutes": .int(Int64(record.breakDurationMinutes)),
            "dailyGoalMinutes": .int(Int64(record.dailyGoalMinutes)),
            "appTheme": .string(record.appTheme),
            "soundEnabled": .bool(record.soundEnabled),
            "vibrationEnabled": .bool(record.vibrationEnabled),
            "learningAgeBand": .string(record.learningAgeBand),
            "calmModeEnabled": .bool(record.calmModeEnabled),
            "allowChildExtendFocus": .bool(record.allowChildExtendFocus),
            "maxExtraFocusMinutes": .int(Int64(record.maxExtraFocusMinutes)),
        ]
        // Anchors/plan của app lưu theo profile đang active — bọc vào map theo đúng
        // định dạng cloud (scheduleAnchors/schedulePlans là map theo profileId).
        let profileId = record.activeChildProfileId
        if let anchorsJson = try? ScheduleJson.encodeAnchors(anchors),
           let data = anchorsJson.data(using: .utf8),
           let json = try? JSONSerialization.jsonObject(with: data) {
            e["scheduleAnchors"] = .object([profileId: SyncValue.fromJSON(json)])
        }
        if let plan, let planJson = try? SchedulePlanJson.encode(plan),
           let data = planJson.data(using: .utf8),
           let json = try? JSONSerialization.jsonObject(with: data) {
            e["schedulePlans"] = .object([profileId: SyncValue.fromJSON(json)])
        } else {
            e["schedulePlans"] = .object([profileId: .null])
        }
        return e
    }
}
