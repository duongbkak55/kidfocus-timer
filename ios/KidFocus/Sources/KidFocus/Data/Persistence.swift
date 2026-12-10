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

    init(modelContext: ModelContext, pin: KeychainPin = KeychainPin()) {
        self.modelContext = modelContext
        self.pin = pin
        refresh()
    }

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
        modelContext.insert(ChildProfileRecord(
            id: UUID().uuidString,
            name: name.trimmingCharacters(in: .whitespaces),
            avatarEmoji: avatarEmoji,
            ageBand: AgeBand.normalize(ageBand)
        ))
        try? modelContext.save()
        refresh()
    }

    func updateProfile(_ id: String, name: String, avatarEmoji: String, ageBand: String) {
        guard let record = profiles.first(where: { $0.id == id }) else { return }
        record.name = name.trimmingCharacters(in: .whitespaces)
        record.avatarEmoji = avatarEmoji
        record.ageBand = AgeBand.normalize(ageBand)
        try? modelContext.save()
        refresh()
    }

    func archiveProfile(_ id: String) {
        guard let record = profiles.first(where: { $0.id == id }),
              id != TimerSettings.defaultChildProfileId else { return }
        record.archived = true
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

    func upsertTask(_ task: ScheduledTask) {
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
        } else {
            modelContext.insert(ScheduledTaskRecord.fromDomain(task))
        }
        try? modelContext.save()
        refresh()
    }

    func deleteTask(_ id: Int64) {
        if let record = fetchRecord(ScheduledTaskRecord.self, by: { $0.id == id }) {
            modelContext.delete(record)
            try? modelContext.save()
        }
        refresh()
    }

    // MARK: Focus sessions

    func recordSession(_ session: FocusSession) {
        modelContext.insert(FocusSessionRecord(
            id: session.id, durationSeconds: session.durationSeconds, isFocus: session.isFocus,
            timestampMillis: session.timestampMillis, childProfileId: session.childProfileId,
            scheduledTaskId: session.scheduledTaskId, taskId: session.taskId,
            taskTitle: session.taskTitle, completed: session.completed
        ))
        if session.isFocus, session.completed {
            let record = fetchSettingsRecord()
            record.completedFocusSessions += 1
        }
        try? modelContext.save()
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

    func upsertRoutine(_ routine: RoutineRecord) {
        if fetchRecord(RoutineRecord.self, by: { $0.id == routine.id }) == nil {
            modelContext.insert(routine)
        }
        try? modelContext.save()
        refresh()
    }

    func deleteRoutine(_ id: Int64) {
        if let record = fetchRecord(RoutineRecord.self, by: { $0.id == id }) {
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
        modelContext.insert(RoutineCompletionRecord(
            routineId: routineId, occurrenceDate: date.description,
            scheduledDeadlineMillis: deadline, completedAtMillis: nowMillis, status: status
        ))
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

    func upsertDayLog(_ entry: DayLogEntry) {
        var updated = entry
        updated.updatedAt = Int64(Date().timeIntervalSince1970 * 1000)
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
        entry.updatedAt = Int64(Date().timeIntervalSince1970 * 1000)
        modelContext.delete(record)
        modelContext.insert(DayLogEntryRecord(from: entry))
        try? modelContext.save()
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
