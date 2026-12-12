// SwiftData models + AppStore — lớp dữ liệu của app iOS (port Room/DataStore của Android).
// Tất cả model và AppStore đều @MainActor vì ModelContext chỉ an toàn trên main actor.

import Foundation
import KidFocusCore
import Observation
import SwiftData

// MARK: - Records (SwiftData)

@Model
final class ScheduledTaskRecord {
    @Attribute(.unique) var id: Int64
    var taskType: String
    var name: String
    var emoji: String
    var hour: Int
    var minute: Int
    var daysOfWeek: String // csv số theo Calendar Android: CN=1..T7=7
    var focusDurationMinutes: Int
    var breakDurationMinutes: Int
    var enabled: Bool
    var isCustom: Bool
    var childProfileId: String
    var photoUri: String?
    /// LWW cloud sync (I5): thời điểm local sửa lần cuối.
    var updatedAt: Int64 = 0

    init(
        id: Int64, taskType: String, name: String, emoji: String, hour: Int, minute: Int,
        daysOfWeek: String, focusDurationMinutes: Int, breakDurationMinutes: Int,
        enabled: Bool = true, isCustom: Bool = false, childProfileId: String = "default",
        photoUri: String? = nil
    ) {
        self.id = id
        self.taskType = taskType
        self.name = name
        self.emoji = emoji
        self.hour = hour
        self.minute = minute
        self.daysOfWeek = daysOfWeek
        self.focusDurationMinutes = focusDurationMinutes
        self.breakDurationMinutes = breakDurationMinutes
        self.enabled = enabled
        self.isCustom = isCustom
        self.childProfileId = childProfileId
        self.photoUri = photoUri
    }

    func toDomain() -> ScheduledTask {
        ScheduledTask(
            id: id,
            taskType: TaskType(rawValue: taskType) ?? .custom,
            name: name,
            emoji: emoji,
            hour: hour,
            minute: minute,
            daysOfWeek: Set(daysOfWeek.split(separator: ",").compactMap {
                Int($0.trimmingCharacters(in: .whitespaces))
            }),
            focusDurationMinutes: focusDurationMinutes,
            breakDurationMinutes: breakDurationMinutes,
            enabled: enabled,
            isCustom: isCustom,
            childProfileId: childProfileId,
            photoUri: photoUri
        )
    }

    static func fromDomain(_ task: ScheduledTask) -> ScheduledTaskRecord {
        ScheduledTaskRecord(
            id: task.id,
            taskType: task.taskType.rawValue,
            name: task.name,
            emoji: task.emoji,
            hour: task.hour,
            minute: task.minute,
            daysOfWeek: task.daysOfWeek.sorted().map(String.init).joined(separator: ","),
            focusDurationMinutes: task.focusDurationMinutes,
            breakDurationMinutes: task.breakDurationMinutes,
            enabled: task.enabled,
            isCustom: task.isCustom,
            childProfileId: task.childProfileId,
            photoUri: task.photoUri
        )
    }
}

@Model
final class FocusSessionRecord {
    @Attribute(.unique) var id: Int64
    var durationSeconds: Int
    var isFocus: Bool
    var timestampMillis: Int64
    var childProfileId: String
    var scheduledTaskId: Int64?
    var taskId: String?
    var taskTitle: String?
    var completed: Bool
    /// LWW cloud sync (I5).
    var updatedAt: Int64 = 0

    init(
        id: Int64 = ScheduleIds.newId(), durationSeconds: Int, isFocus: Bool, timestampMillis: Int64,
        childProfileId: String = "default", scheduledTaskId: Int64? = nil, taskId: String? = nil,
        taskTitle: String? = nil, completed: Bool = true
    ) {
        self.id = id
        self.durationSeconds = durationSeconds
        self.isFocus = isFocus
        self.timestampMillis = timestampMillis
        self.childProfileId = childProfileId
        self.scheduledTaskId = scheduledTaskId
        self.taskId = taskId
        self.taskTitle = taskTitle
        self.completed = completed
    }

    func toDomain() -> FocusSession {
        FocusSession(
            id: id, durationSeconds: durationSeconds, isFocus: isFocus,
            timestampMillis: timestampMillis, childProfileId: childProfileId,
            scheduledTaskId: scheduledTaskId, taskId: taskId, taskTitle: taskTitle, completed: completed
        )
    }
}

@Model
final class ChildProfileRecord {
    @Attribute(.unique) var id: String
    var name: String
    var avatarEmoji: String
    var ageBand: String
    var createdAtMillis: Int64
    var archived: Bool
    /// LWW cloud sync (I5).
    var updatedAt: Int64 = 0

    init(
        id: String, name: String, avatarEmoji: String, ageBand: String,
        createdAtMillis: Int64 = Int64(Date().timeIntervalSince1970 * 1000), archived: Bool = false
    ) {
        self.id = id
        self.name = name
        self.avatarEmoji = avatarEmoji
        self.ageBand = ageBand
        self.createdAtMillis = createdAtMillis
        self.archived = archived
    }

    static func defaultProfile() -> ChildProfileRecord {
        ChildProfileRecord(
            id: TimerSettings.defaultChildProfileId, name: "Bé", avatarEmoji: "🐣",
            ageBand: AgeBand.defaultId, createdAtMillis: 0
        )
    }
}

@Model
final class RoutineRecord {
    @Attribute(.unique) var id: Int64
    var title: String
    var emoji: String
    var deadlineMinutes: Int
    var repeatDaysMask: Int
    var reminderMinutesBefore: Int
    var enabled: Bool
    var linkedTimerMinutes: Int?
    var createdAtMillis: Int64
    var childProfileId: String
    var photoUri: String?
    /// LWW cloud sync (I5).
    var updatedAt: Int64 = 0

    init(
        id: Int64 = ScheduleIds.newId(), title: String, emoji: String = "⭐", deadlineMinutes: Int,
        repeatDaysMask: Int, reminderMinutesBefore: Int = 15, enabled: Bool = true,
        linkedTimerMinutes: Int? = nil, createdAtMillis: Int64? = nil,
        childProfileId: String = "default", photoUri: String? = nil
    ) {
        self.id = id
        self.title = title
        self.emoji = emoji
        self.deadlineMinutes = deadlineMinutes
        self.repeatDaysMask = repeatDaysMask
        self.reminderMinutesBefore = reminderMinutesBefore
        self.enabled = enabled
        self.linkedTimerMinutes = linkedTimerMinutes
        self.createdAtMillis = createdAtMillis ?? Int64(Date().timeIntervalSince1970 * 1000)
        self.childProfileId = childProfileId
        self.photoUri = photoUri
    }
}

@Model
final class RoutineCompletionRecord {
    @Attribute(.unique) var id: Int64
    var routineId: Int64
    var occurrenceDate: String // yyyy-MM-dd
    var scheduledDeadlineMillis: Int64
    var completedAtMillis: Int64
    var status: String // ON_TIME / LATE
    /// LWW cloud sync (I5).
    var updatedAt: Int64 = 0

    init(
        id: Int64 = ScheduleIds.newId(), routineId: Int64, occurrenceDate: String,
        scheduledDeadlineMillis: Int64, completedAtMillis: Int64, status: String
    ) {
        self.id = id
        self.routineId = routineId
        self.occurrenceDate = occurrenceDate
        self.scheduledDeadlineMillis = scheduledDeadlineMillis
        self.completedAtMillis = completedAtMillis
        self.status = status
    }
}

@Model
final class DayLogEntryRecord {
    @Attribute(.unique) var id: String
    var profileId: String
    var date: String // yyyy-MM-dd
    var taskId: Int64?
    var name: String
    var category: String
    var startMinute: Int
    var endMinute: Int?
    var source: String
    var createdAt: Int64
    var updatedAt: Int64
    var deleted: Bool

    init(from entry: DayLogEntry) {
        self.id = entry.id
        self.profileId = entry.profileId
        self.date = entry.date.description
        self.taskId = entry.taskId
        self.name = entry.name
        self.category = entry.category.rawValue
        self.startMinute = entry.startMinute
        self.endMinute = entry.endMinute
        self.source = entry.source.rawValue
        self.createdAt = entry.createdAt
        self.updatedAt = entry.updatedAt
        self.deleted = entry.deleted
    }

    func toDomain() throws -> DayLogEntry {
        try DayLogEntry(
            id: id, profileId: profileId, date: CalendarDate.parse(date),
            taskId: taskId, name: name,
            category: DayLogCategory(rawValue: category) ?? .other,
            startMinute: startMinute, endMinute: endMinute,
            source: dayLogSourceOrManual(source),
            createdAt: createdAt, updatedAt: updatedAt, deleted: deleted
        )
    }
}

/// Hàng cài đặt duy nhất (id = "settings"). PIN KHÔNG lưu ở đây mà ở Keychain (xem KeychainPin).
@Model
final class AppSettingsRecord {
    @Attribute(.unique) var id: String
    var focusDurationMinutes: Int
    var breakDurationMinutes: Int
    var appTheme: String
    var onboardingCompleted: Bool
    var soundEnabled: Bool
    var vibrationEnabled: Bool
    var dailyGoalMinutes: Int
    var learningAgeBand: String
    var calmModeEnabled: Bool
    var keepScreenOnEnabled: Bool
    var allowLockScreenChildLog: Bool
    var allowChildExtendFocus: Bool
    var maxExtraFocusMinutes: Int
    var activeChildProfileId: String
    var completedFocusSessions: Int
    /// LWW cloud sync (I5) cho doc settings.
    var updatedAt: Int64 = 0

    init(id: String = "settings", from settings: TimerSettings) {
        self.id = id
        self.focusDurationMinutes = settings.focusDurationMinutes
        self.breakDurationMinutes = settings.breakDurationMinutes
        self.appTheme = settings.appTheme.rawValue
        self.onboardingCompleted = settings.onboardingCompleted
        self.soundEnabled = settings.soundEnabled
        self.vibrationEnabled = settings.vibrationEnabled
        self.dailyGoalMinutes = settings.dailyGoalMinutes
        self.learningAgeBand = settings.learningAgeBand
        self.calmModeEnabled = settings.calmModeEnabled
        self.keepScreenOnEnabled = settings.keepScreenOnEnabled
        self.allowLockScreenChildLog = settings.allowLockScreenChildLog
        self.allowChildExtendFocus = settings.allowChildExtendFocus
        self.maxExtraFocusMinutes = settings.maxExtraFocusMinutes
        self.activeChildProfileId = settings.activeChildProfileId
        self.completedFocusSessions = 0
    }

    func apply(_ settings: TimerSettings) {
        focusDurationMinutes = settings.focusDurationMinutes
        breakDurationMinutes = settings.breakDurationMinutes
        appTheme = settings.appTheme.rawValue
        onboardingCompleted = settings.onboardingCompleted
        soundEnabled = settings.soundEnabled
        vibrationEnabled = settings.vibrationEnabled
        dailyGoalMinutes = settings.dailyGoalMinutes
        learningAgeBand = settings.learningAgeBand
        calmModeEnabled = settings.calmModeEnabled
        keepScreenOnEnabled = settings.keepScreenOnEnabled
        allowLockScreenChildLog = settings.allowLockScreenChildLog
        allowChildExtendFocus = settings.allowChildExtendFocus
        maxExtraFocusMinutes = settings.maxExtraFocusMinutes
        activeChildProfileId = settings.activeChildProfileId
    }

    func toDomain(pinHash: String?) -> TimerSettings {
        TimerSettings(
            focusDurationMinutes: focusDurationMinutes,
            breakDurationMinutes: breakDurationMinutes,
            appTheme: AppTheme.fromKey(appTheme),
            pinHash: pinHash,
            onboardingCompleted: onboardingCompleted,
            soundEnabled: soundEnabled,
            vibrationEnabled: vibrationEnabled,
            dailyGoalMinutes: dailyGoalMinutes,
            learningAgeBand: learningAgeBand,
            calmModeEnabled: calmModeEnabled,
            keepScreenOnEnabled: keepScreenOnEnabled,
            allowLockScreenChildLog: allowLockScreenChildLog,
            allowChildExtendFocus: allowChildExtendFocus,
            maxExtraFocusMinutes: maxExtraFocusMinutes,
            activeChildProfileId: activeChildProfileId
        )
    }
}

/// Anchors/plan của lịch lưu theo profile dưới dạng JSON (đúng định dạng cloud của Android,
/// để giai đoạn sync I5 có thể bê nguyên lên Firestore).
@Model
final class ScheduleAnchorsRecord {
    @Attribute(.unique) var profileId: String
    var json: String
    init(profileId: String, json: String) {
        self.profileId = profileId
        self.json = json
    }
}

@Model
final class SchedulePlanRecord {
    @Attribute(.unique) var profileId: String
    var json: String?
    init(profileId: String, json: String? = nil) {
        self.profileId = profileId
        self.json = json
    }
}

// MARK: - AppStore

/// Store trung tâm: sở hữu ModelContext, giữ các mảng đã load và toàn bộ mutation.
/// Mọi hàm đều @MainActor; view đọc trực tiếp các property (Observable) nên tự render lại.
@MainActor
@Observable
final class AppStore {
    @ObservationIgnored private let modelContext: ModelContext
    private let pin: KeychainPin

    var settings: TimerSettings = TimerSettings()
    var tasks: [ScheduledTask] = []
    var sessions: [FocusSession] = []
    var profiles: [ChildProfileRecord] = []
    var routines: [RoutineRecord] = []
    var routineCompletions: [RoutineCompletionRecord] = []
    var dayLogEntries: [DayLogEntry] = []
    var anchors: ScheduleAnchors = ScheduleAnchors()
    var plan: SchedulePlan?

    /// Phiên của phụ huynh đã mở khoá trong phiên này (không lưu đĩa).
    var parentUnlocked = false

    private static let installSentinelKey = "kidfocus.has_launched_v1"

    init(modelContext: ModelContext, pin: KeychainPin = KeychainPin()) {
        self.modelContext = modelContext
        self.pin = pin
        // iOS Keychain tồn tại qua lần gỡ/cài lại app; nếu là cài mới tinh
        // (chưa có cờ UserDefaults và chưa hoàn thành onboarding) thì xoá PIN cũ còn sót.
        if !UserDefaults.standard.bool(forKey: Self.installSentinelKey) {
            if !fetchSettingsRecord().onboardingCompleted {
                pin.delete()
            }
            UserDefaults.standard.set(true, forKey: Self.installSentinelKey)
        }
        refresh()
    }

    static func nowMillis() -> Int64 { Int64(Date().timeIntervalSince1970 * 1000) }

    /// Record cài đặt (đọc/ghi trực tiếp cho cloud sync I5).
    func settingsRecord() -> AppSettingsRecord { fetchSettingsRecord() }

    // MARK: Làm tươi toàn bộ state

    func refresh() {
        let record = fetchSettingsRecord()
        settings = record.toDomain(pinHash: pin.readHash())
        tasks = (try? modelContext.fetch(FetchDescriptor<ScheduledTaskRecord>()))?
            .map { $0.toDomain() } ?? []
        sessions = (try? modelContext.fetch(FetchDescriptor<FocusSessionRecord>()))?
            .map { $0.toDomain() } ?? []
        profiles = (try? modelContext.fetch(FetchDescriptor<ChildProfileRecord>())) ?? []
        if profiles.isEmpty {
            modelContext.insert(ChildProfileRecord.defaultProfile())
            try? modelContext.save()
            profiles = (try? modelContext.fetch(FetchDescriptor<ChildProfileRecord>())) ?? []
        }
        routines = (try? modelContext.fetch(FetchDescriptor<RoutineRecord>())) ?? []
        routineCompletions = (try? modelContext.fetch(FetchDescriptor<RoutineCompletionRecord>())) ?? []
        dayLogEntries = ((try? modelContext.fetch(FetchDescriptor<DayLogEntryRecord>())) ?? [])
            .compactMap { try? $0.toDomain() }
        reloadAnchors()
        reloadPlan()
    }

    private func fetchRecord<T: PersistentModel>(_ type: T.Type, by predicate: (T) -> Bool) -> T? {
        (try? modelContext.fetch(FetchDescriptor<T>()))?.first(where: predicate)
    }

    // MARK: Settings

    var activeProfile: ChildProfileRecord? {
        profiles.first { $0.id == settings.activeChildProfileId } ?? profiles.first
    }

    var activeProfileId: String { activeProfile?.id ?? TimerSettings.defaultChildProfileId }

    var completedFocusSessions: Int { fetchSettingsRecord().completedFocusSessions }

    func updateSettings(_ transform: (inout TimerSettings) -> Void) {
        transform(&settings)
        let record = fetchSettingsRecord()
        record.apply(settings)
        record.updatedAt = Self.nowMillis()
        try? modelContext.save()
        refresh()
    }

    private func fetchSettingsRecord() -> AppSettingsRecord {
        if let existing = fetchRecord(AppSettingsRecord.self, by: { $0.id == "settings" }) {
            return existing
        }
        let record = AppSettingsRecord(from: TimerSettings())
        modelContext.insert(record)
        try? modelContext.save()
        return record
    }

    func completeOnboarding() {
        settings.onboardingCompleted = true
        let record = fetchSettingsRecord()
        record.apply(settings)
        try? modelContext.save()
        refresh()
    }

    // MARK: PIN (Keychain)

    var hasPin: Bool { pin.readHash() != nil }

    func setPin(_ pinText: String) {
        pin.saveHash(Sha256.hex(pinText))
        settings = fetchSettingsRecord().toDomain(pinHash: pin.readHash())
    }

    func clearPin() {
        pin.delete()
        settings = fetchSettingsRecord().toDomain(pinHash: nil)
    }

    func verifyPin(_ pinText: String) -> Bool {
        guard let hash = pin.readHash() else { return false }
        return Sha256.hex(pinText) == hash
    }

    // MARK: Child profiles

    func addProfile(name: String, avatarEmoji: String, ageBand: String) {
        let record = ChildProfileRecord(
            id: UUID().uuidString,
            name: name.trimmingCharacters(in: .whitespaces),
            avatarEmoji: avatarEmoji,
            ageBand: AgeBand.normalize(ageBand)
        )
        record.updatedAt = Self.nowMillis()
        modelContext.insert(record)
        try? modelContext.save()
        refresh()
    }

    func updateProfile(_ id: String, name: String, avatarEmoji: String, ageBand: String) {
        guard let record = profiles.first(where: { $0.id == id }) else { return }
        record.name = name.trimmingCharacters(in: .whitespaces)
        record.avatarEmoji = avatarEmoji
        record.ageBand = AgeBand.normalize(ageBand)
        record.updatedAt = Self.nowMillis()
        try? modelContext.save()
        refresh()
    }

    func archiveProfile(_ id: String) {
        guard let record = profiles.first(where: { $0.id == id }),
              id != TimerSettings.defaultChildProfileId else { return }
        record.archived = true
        record.updatedAt = Self.nowMillis()
        if settings.activeChildProfileId == id {
            settings.activeChildProfileId = TimerSettings.defaultChildProfileId
        }
        let settingsRecord = fetchSettingsRecord()
        settingsRecord.apply(settings)
        try? modelContext.save()
        refresh()
    }

    func setActiveProfile(_ id: String) {
        settings.activeChildProfileId = id
        let record = fetchSettingsRecord()
        record.apply(settings)
        try? modelContext.save()
        refresh()
    }

    // MARK: Scheduled tasks

    var tasksForActiveProfile: [ScheduledTask] {
        tasks.filter { $0.childProfileId == activeProfileId }
            .sorted { ($0.hour, $0.minute, $0.id) < ($1.hour, $1.minute, $1.id) }
    }

    func upsertTask(_ task: ScheduledTask, syncUpdatedAt: Int64? = nil) {
        if let existing = fetchRecord(ScheduledTaskRecord.self, by: { $0.id == task.id }) {
            let fresh = ScheduledTaskRecord.fromDomain(task)
            existing.taskType = fresh.taskType
            existing.name = fresh.name
            existing.emoji = fresh.emoji
            existing.hour = fresh.hour
            existing.minute = fresh.minute
            existing.daysOfWeek = fresh.daysOfWeek
            existing.focusDurationMinutes = fresh.focusDurationMinutes
            existing.breakDurationMinutes = fresh.breakDurationMinutes
            existing.enabled = fresh.enabled
            existing.isCustom = fresh.isCustom
            existing.childProfileId = fresh.childProfileId
            existing.photoUri = fresh.photoUri
            existing.updatedAt = syncUpdatedAt ?? Self.nowMillis()
        } else {
            let record = ScheduledTaskRecord.fromDomain(task)
            record.updatedAt = syncUpdatedAt ?? Self.nowMillis()
            modelContext.insert(record)
        }
        try? modelContext.save()
        refresh()
    }

    func deleteTask(_ id: Int64) {
        if let record = fetchRecord(ScheduledTaskRecord.self, by: { $0.id == id }) {
            recordTombstone("tasks", docId: String(id), entity: SyncMapping.taskEntity(record))
            modelContext.delete(record)
            try? modelContext.save()
        }
        refresh()
    }

    // MARK: Focus sessions

    func recordSession(_ session: FocusSession) {
        upsertSession(session)
    }

    func upsertSession(_ session: FocusSession, syncUpdatedAt: Int64? = nil) {
        if let existing = fetchRecord(FocusSessionRecord.self, by: { $0.id == session.id }) {
            existing.durationSeconds = session.durationSeconds
            existing.isFocus = session.isFocus
            existing.timestampMillis = session.timestampMillis
            existing.childProfileId = session.childProfileId
            existing.scheduledTaskId = session.scheduledTaskId
            existing.taskId = session.taskId
            existing.taskTitle = session.taskTitle
            existing.completed = session.completed
            existing.updatedAt = syncUpdatedAt ?? Self.nowMillis()
        } else {
            let record = FocusSessionRecord(
                id: session.id, durationSeconds: session.durationSeconds, isFocus: session.isFocus,
                timestampMillis: session.timestampMillis, childProfileId: session.childProfileId,
                scheduledTaskId: session.scheduledTaskId, taskId: session.taskId,
                taskTitle: session.taskTitle, completed: session.completed
            )
            record.updatedAt = syncUpdatedAt ?? Self.nowMillis()
            modelContext.insert(record)
        }
        if session.isFocus, session.completed {
            let record = fetchSettingsRecord()
            record.completedFocusSessions += 1
        }
        try? modelContext.save()
        refresh()
    }

    func deleteSession(_ id: Int64) {
        if let record = fetchRecord(FocusSessionRecord.self, by: { $0.id == id }) {
            recordTombstone("sessions", docId: String(id), entity: SyncMapping.sessionEntity(record))
            modelContext.delete(record)
            try? modelContext.save()
        }
        refresh()
    }

    var todayFocusMinutes: Int {
        let today = CalendarDate.today()
        let dayStart = Int64(today.daysSinceEpoch) * 86_400_000
        let dayEnd = dayStart + 86_400_000
        return sessions
            .filter { $0.isFocus && $0.completed && $0.timestampMillis >= dayStart && $0.timestampMillis < dayEnd }
            .reduce(0) { $0 + $1.durationSeconds } / 60
    }

    // MARK: Anchors & plan (theo profile)

    func reloadAnchors() {
        let json = fetchRecord(ScheduleAnchorsRecord.self, by: { $0.profileId == activeProfileId })?.json
        anchors = (json.flatMap { try? ScheduleJson.decodeAnchors($0) }) ?? defaultAnchors()
    }

    func saveAnchors(_ newAnchors: ScheduleAnchors) {
        let json = (try? ScheduleJson.encodeAnchors(newAnchors)) ?? "{}"
        if let record = fetchRecord(ScheduleAnchorsRecord.self, by: { $0.profileId == activeProfileId }) {
            record.json = json
        } else {
            modelContext.insert(ScheduleAnchorsRecord(profileId: activeProfileId, json: json))
        }
        try? modelContext.save()
        reloadAnchors()
        invalidatePlanIfStale()
    }

    func reloadPlan() {
        let json = fetchRecord(SchedulePlanRecord.self, by: { $0.profileId == activeProfileId })?.json
        plan = json.flatMap { try? SchedulePlanJson.decode($0) }
    }

    func savePlan(_ newPlan: SchedulePlan?) {
        let json: String? = try? newPlan.map { try SchedulePlanJson.encode($0) }
        if let record = fetchRecord(SchedulePlanRecord.self, by: { $0.profileId == activeProfileId }) {
            record.json = json
        } else {
            modelContext.insert(SchedulePlanRecord(profileId: activeProfileId, json: json))
        }
        try? modelContext.save()
        reloadPlan()
    }

    private func invalidatePlanIfStale() {
        if let plan, !plan.matches(anchors) { savePlan(nil) }
    }

    /// Anchors mặc định hợp lý cho bé (giống wizard của Android): dậy 06:30, ngủ 21:00.
    func defaultAnchors() -> ScheduleAnchors {
        let wake = ClockTime(hour: 6, minute: 30)
        let bed = ClockTime(hour: 21, minute: 0)
        return ScheduleAnchors(
            wake: Dictionary(uniqueKeysWithValues: DayOfWeek.allCases.map { ($0, wake) }),
            bed: Dictionary(uniqueKeysWithValues: DayOfWeek.allCases.map { ($0, bed) }),
            school: [],
            commuteMinutes: 0
        )
    }

    // MARK: Routines

    var routinesForActiveProfile: [RoutineRecord] {
        routines.filter { $0.childProfileId == activeProfileId && $0.enabled }
    }

    func upsertRoutine(_ routine: RoutineRecord, syncUpdatedAt: Int64? = nil) {
        if let existing = fetchRecord(RoutineRecord.self, by: { $0.id == routine.id }) {
            existing.title = routine.title
            existing.emoji = routine.emoji
            existing.deadlineMinutes = routine.deadlineMinutes
            existing.repeatDaysMask = routine.repeatDaysMask
            existing.reminderMinutesBefore = routine.reminderMinutesBefore
            existing.enabled = routine.enabled
            existing.linkedTimerMinutes = routine.linkedTimerMinutes
            existing.createdAtMillis = routine.createdAtMillis
            existing.childProfileId = routine.childProfileId
            existing.photoUri = routine.photoUri
            existing.updatedAt = syncUpdatedAt ?? Self.nowMillis()
        } else {
            routine.updatedAt = syncUpdatedAt ?? Self.nowMillis()
            modelContext.insert(routine)
        }
        try? modelContext.save()
        refresh()
    }

    func deleteRoutine(_ id: Int64) {
        if let record = fetchRecord(RoutineRecord.self, by: { $0.id == id }) {
            recordTombstone("routines", docId: String(id), entity: SyncMapping.routineEntity(record))
            modelContext.delete(record)
        }
        routineCompletions.filter { $0.routineId == id }.forEach { modelContext.delete($0) }
        try? modelContext.save()
        refresh()
    }

    func completeRoutine(_ routineId: Int64, date: CalendarDate, nowMillis: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) {
        let routine = routines.first { $0.id == routineId }
        let deadline = RoutineTime.deadlineMillis(date: date, deadlineMinutes: routine?.deadlineMinutes ?? 0)
        let status = nowMillis <= deadline ? "ON_TIME" : "LATE"
        // Policy: ON_TIME thắng; cùng ON_TIME/LATE thì bản ghi sớm hơn thắng (port RoutineCompletionPolicy).
        if let existing = routineCompletions.first(where: { $0.routineId == routineId && $0.occurrenceDate == date.description }) {
            let existingOnTime = existing.status == "ON_TIME"
            let candidateOnTime = status == "ON_TIME"
            if existingOnTime && !candidateOnTime { return }
            if candidateOnTime && !existingOnTime || nowMillis < existing.completedAtMillis {
                modelContext.delete(existing)
            } else {
                return
            }
        }
        let record = RoutineCompletionRecord(
            routineId: routineId, occurrenceDate: date.description,
            scheduledDeadlineMillis: deadline, completedAtMillis: nowMillis, status: status
        )
        record.updatedAt = nowMillis
        modelContext.insert(record)
        try? modelContext.save()
        refresh()
    }

    func routineStatus(_ routine: RoutineRecord, date: CalendarDate, nowMillis: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) -> String {
        if let completion = routineCompletions.first(where: { $0.routineId == routine.id && $0.occurrenceDate == date.description }) {
            return completion.status == "ON_TIME" ? "ON_TIME" : "LATE"
        }
        let deadline = RoutineTime.deadlineMillis(date: date, deadlineMinutes: routine.deadlineMinutes)
        return nowMillis > deadline ? "MISSED" : "PENDING"
    }

    // MARK: Day log

    var dayLogForActiveProfile: [DayLogEntry] {
        dayLogEntries.filter { $0.profileId == activeProfileId && !$0.deleted }
            .sorted { ($0.date, $0.startMinute) < ($1.date, $1.startMinute) }
    }

    func upsertDayLog(_ entry: DayLogEntry, touchUpdatedAt: Bool = true) {
        var updated = entry
        if touchUpdatedAt { updated.updatedAt = Self.nowMillis() }
        if let existing = fetchRecord(DayLogEntryRecord.self, by: { $0.id == entry.id }) {
            let current = try? existing.toDomain()
            let winner = newerDayLog(current, updated)
            modelContext.delete(existing)
            modelContext.insert(DayLogEntryRecord(from: winner))
        } else {
            modelContext.insert(DayLogEntryRecord(from: updated))
        }
        try? modelContext.save()
        refresh()
    }

    func deleteDayLog(_ id: String) {
        guard let record = fetchRecord(DayLogEntryRecord.self, by: { $0.id == id }) else { return }
        var entry = (try? record.toDomain()) ?? DayLogEntry(
            id: id, profileId: record.profileId,
            date: (try? CalendarDate.parse(record.date)) ?? .today(),
            name: record.name, category: .other, startMinute: record.startMinute,
            source: .manual, createdAt: record.createdAt
        )
        entry.deleted = true
        entry.updatedAt = Self.nowMillis()
        modelContext.delete(record)
        modelContext.insert(DayLogEntryRecord(from: entry))
        try? modelContext.save()
        refresh()
    }

    // MARK: Cloud sync (I5) — record accessors, tombstone journal, áp doc từ cloud

    var taskRecords: [ScheduledTaskRecord] {
        (try? modelContext.fetch(FetchDescriptor<ScheduledTaskRecord>())) ?? []
    }

    var sessionRecords: [FocusSessionRecord] {
        (try? modelContext.fetch(FetchDescriptor<FocusSessionRecord>())) ?? []
    }

    private static let tombstonesDefaultsKey = "cloud.tombstones"

    /// Journal tombstone (UserDefaults lưu JSON Data để tránh crash NSNull không thuộc property list).
    private func loadAllTombstonesRaw() -> [String: [String: Any]] {
        if let data = UserDefaults.standard.data(forKey: Self.tombstonesDefaultsKey),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: [String: Any]] {
            return obj
        }
        return (UserDefaults.standard.dictionary(forKey: Self.tombstonesDefaultsKey) as? [String: [String: Any]]) ?? [:]
    }

    private func saveAllTombstonesRaw(_ all: [String: [String: Any]]) {
        if let data = try? JSONSerialization.data(withJSONObject: all) {
            UserDefaults.standard.set(data, forKey: Self.tombstonesDefaultsKey)
        }
    }

    func recordTombstone(_ collection: String, docId: String, entity: [String: SyncValue], millis: Int64? = nil) {
        var all = loadAllTombstonesRaw()
        all["\(collection)/\(docId)"] = [
            "updatedAtMillis": NSNumber(value: millis ?? Self.nowMillis()),
            "entity": entity.mapValues(\.anyValue),
        ]
        saveAllTombstonesRaw(all)
    }

    func clearTombstone(_ collection: String, docId: String) {
        var all = loadAllTombstonesRaw()
        all.removeValue(forKey: "\(collection)/\(docId)")
        saveAllTombstonesRaw(all)
    }

    func tombstones(_ collection: String) -> [String: (updatedAtMillis: Int64, entity: [String: SyncValue])] {
        let all = loadAllTombstonesRaw()
        var out: [String: (Int64, [String: SyncValue])] = [:]
        for (key, value) in all where key.hasPrefix(collection + "/") {
            let docId = String(key.dropFirst(collection.count + 1))
            guard let millis = (value["updatedAtMillis"] as? NSNumber)?.int64Value,
                  let entityAny = value["entity"] as? [String: Any] else { continue }
            out[docId] = (millis, entityAny.mapValues(SyncValue.fromJSON))
        }
        return out
    }

    /// Cloud winner là tombstone: xoá bản ghi local (nếu còn) và ghi tombstone theo version của cloud.
    func applyRemoteTombstone(_ collection: String, docId: String, entity: [String: SyncValue], millis: Int64) {
        switch collection {
        case "tasks":
            if let id = Int64(docId), let record = fetchRecord(ScheduledTaskRecord.self, by: { $0.id == id }) {
                modelContext.delete(record)
                try? modelContext.save()
            }
        case "sessions":
            if let id = Int64(docId), let record = fetchRecord(FocusSessionRecord.self, by: { $0.id == id }) {
                modelContext.delete(record)
                try? modelContext.save()
            }
        case "routines":
            if let id = Int64(docId), let record = fetchRecord(RoutineRecord.self, by: { $0.id == id }) {
                modelContext.delete(record)
                try? modelContext.save()
            }
        case "profiles":
            if let record = fetchRecord(ChildProfileRecord.self, by: { $0.id == docId }) {
                modelContext.delete(record)
                try? modelContext.save()
            }
        default:
            break
        }
        recordTombstone(collection, docId: docId, entity: entity, millis: millis)
        refresh()
    }

    /// Áp một completion từ cloud (upsert theo khóa tự nhiên routineId_occurrenceDate).
    func applyCloudCompletion(
        _ parsed: SyncParsed
    ) {
        guard let routineId = parsed.entity["routineId"]?.intValue,
              let date = parsed.entity["occurrenceDate"]?.stringValue,
              let status = parsed.entity["status"]?.stringValue
        else { return }
        if parsed.deleted {
            if let existing = routineCompletions.first(where: { $0.routineId == routineId && $0.occurrenceDate == date }) {
                modelContext.delete(existing)
                try? modelContext.save()
            }
        } else {
            let record = RoutineCompletionRecord(
                routineId: routineId,
                occurrenceDate: date,
                scheduledDeadlineMillis: parsed.entity["scheduledDeadlineMillis"]?.intValue ?? 0,
                completedAtMillis: parsed.entity["completedAtMillis"]?.intValue ?? 0,
                status: status
            )
            record.updatedAt = parsed.updatedAtMillis
            if let existing = routineCompletions.first(where: { $0.routineId == routineId && $0.occurrenceDate == date }) {
                modelContext.delete(existing)
            }
            modelContext.insert(record)
            try? modelContext.save()
        }
        refresh()
    }

    /// Áp một profile từ cloud.
    func applyCloudProfile(_ parsed: SyncParsed) {
        guard let profile = SyncMapping.profileFromEntity(parsed.entity) else { return }
        profile.updatedAt = parsed.updatedAtMillis
        if parsed.deleted {
            if let existing = profiles.first(where: { $0.id == profile.id }) {
                modelContext.delete(existing)
                try? modelContext.save()
            }
        } else if let existing = profiles.first(where: { $0.id == profile.id }) {
            existing.name = profile.name
            existing.avatarEmoji = profile.avatarEmoji
            existing.ageBand = profile.ageBand
            existing.createdAtMillis = profile.createdAtMillis
            existing.archived = profile.archived
            existing.updatedAt = parsed.updatedAtMillis
            try? modelContext.save()
        } else {
            modelContext.insert(profile)
            try? modelContext.save()
        }
        clearTombstone("profiles", docId: profile.id)
        refresh()
    }

    /// Áp doc settings từ cloud — CHỈ các key được đồng bộ; PIN/onboarding là device-only.
    func applyCloudSettings(_ values: [String: SyncValue], syncUpdatedAt: Int64) {
        var s = settings
        if let v = values["focusDurationMinutes"]?.intValue { s.focusDurationMinutes = Int(v) }
        if let v = values["breakDurationMinutes"]?.intValue { s.breakDurationMinutes = Int(v) }
        if let v = values["dailyGoalMinutes"]?.intValue { s.dailyGoalMinutes = Int(v) }
        if let v = values["appTheme"]?.stringValue { s.appTheme = AppTheme.fromKey(v) }
        if let v = values["soundEnabled"]?.boolValue { s.soundEnabled = v }
        if let v = values["vibrationEnabled"]?.boolValue { s.vibrationEnabled = v }
        if let v = values["learningAgeBand"]?.stringValue { s.learningAgeBand = AgeBand.normalize(v) }
        if let v = values["calmModeEnabled"]?.boolValue { s.calmModeEnabled = v }
        if let v = values["allowChildExtendFocus"]?.boolValue { s.allowChildExtendFocus = v }
        if let v = values["maxExtraFocusMinutes"]?.intValue { s.maxExtraFocusMinutes = Int(v) }
        settings = s
        let record = fetchSettingsRecord()
        record.apply(s)
        record.updatedAt = syncUpdatedAt
        try? modelContext.save()
        if let anchorsMap = values["scheduleAnchors"]?.objectValue,
           let active = anchorsMap[activeProfileId],
           let data = try? JSONSerialization.data(withJSONObject: active.anyValue),
           let text = String(data: data, encoding: .utf8),
           let decoded = try? ScheduleJson.decodeAnchors(text) {
            saveAnchors(decoded)
        }
        if let plansMap = values["schedulePlans"]?.objectValue, let planValue = plansMap[activeProfileId] {
            if planValue == .null {
                savePlan(nil)
            } else if let data = try? JSONSerialization.data(withJSONObject: planValue.anyValue),
                      let text = String(data: data, encoding: .utf8),
                      let decoded = try? SchedulePlanJson.decode(text) {
                savePlan(decoded)
            }
        }
        refresh()
    }
}

// MARK: - RoutineTime (port phần tính thời gian của RoutineModels.kt)

enum RoutineTime {
    static let weekdaysMask = 0b0011111
    static let weekendMask = 0b1100000
    static let everyDayMask = weekdaysMask | weekendMask

    static func dayBit(_ day: DayOfWeek) -> Int { 1 << (day.rawValue - 1) }

    /// Millis của deadline trong ngày (giờ địa phương của thiết bị, như ZoneId.systemDefault()).
    static func deadlineMillis(date: CalendarDate, deadlineMinutes: Int) -> Int64 {
        let dayStart = Calendar.current.startOfDay(for: date.dateValue)
        return Int64(dayStart.timeIntervalSince1970 * 1000) + Int64(deadlineMinutes) * 60_000
    }

    static func dateAt(millis: Int64) -> CalendarDate {
        let date = Date(timeIntervalSince1970: Double(millis) / 1000)
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return CalendarDate(year: c.year ?? 1970, month: c.month ?? 1, day: c.day ?? 1)
    }

    struct Occurrence: Sendable, Equatable {
        var date: CalendarDate
        var deadlineMillis: Int64
        var reminderMillis: Int64
    }

    /// Lời nhắc tiếp theo sau mốc notBeforeMillis (port của RoutineTime.nextReminder).
    static func nextReminder(
        _ routine: RoutineRecord, notBeforeMillis: Int64 = Int64(Date().timeIntervalSince1970 * 1000)
    ) -> Occurrence? {
        let fromDate = dateAt(millis: notBeforeMillis)
        for offset in 0...7 {
            let date = fromDate.plusDays(offset)
            if routine.repeatDaysMask & dayBit(date.dayOfWeek) == 0 { continue }
            let deadline = deadlineMillis(date: date, deadlineMinutes: routine.deadlineMinutes)
            let reminder = deadline - Int64(routine.reminderMinutesBefore) * 60_000
            if reminder > notBeforeMillis {
                return Occurrence(date: date, deadlineMillis: deadline, reminderMillis: reminder)
            }
        }
        return nil
    }
}

private extension CalendarDate {
    var dateValue: Date {
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = day
        return Calendar.current.date(from: comps) ?? Date(timeIntervalSince1970: Double(daysSinceEpoch) * 86_400)
    }
}
