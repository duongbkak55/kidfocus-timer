// NotificationManager — local notifications qua UNUserNotificationCenter (port AlarmScheduler +
// RoutineNotificationManager + thông báo hết giờ của TimerService).
//
// iOS giới hạn 64 pending notification nên chỉ đặt thông báo cho các task trong cửa sổ
// 7 ngày tới, sort theo thời điểm và cắt tới 64; reschedule khi app active lại.

import Foundation
import KidFocusCore
import Observation
import UserNotifications

@MainActor
@Observable
final class NotificationManager {
    static let maxPending = 64
    private static let taskPrefix = "task_"
    private static let routinePrefix = "routine_"
    private static let timerEndId = "timer_end"

    private let center = UNUserNotificationCenter.current()

    // MARK: - Quyền

    func requestAuthorization() async -> Bool {
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
            return granted
        } catch {
            return false
        }
    }

    var authorizationStatus: UNAuthorizationStatus {
        get async {
            await center.notificationSettings().authorizationStatus
        }
    }

    // MARK: - Task alarms (port AlarmScheduler.scheduleAll)

    /// Đặt lại toàn bộ báo thức task: xoá pending cũ theo prefix rồi đặt các occurrence
    /// trong 7 ngày tới, tôn trọng giới hạn 64 pending của iOS.
    func scheduleTaskAlarms(_ tasks: [ScheduledTask], soundEnabled: Bool) {
        Task {
            let pending = await center.pendingNotificationRequests()
            let others = pending.filter { !$0.identifier.hasPrefix(Self.taskPrefix) }
            center.removePendingNotificationRequests(withIdentifiers: pending
                .filter { $0.identifier.hasPrefix(Self.taskPrefix) }
                .map { $0.identifier })
            let available = max(0, Self.maxPending - others.count)
            var requests: [(date: Date, request: UNNotificationRequest)] = []
            for task in tasks where task.enabled && !task.daysOfWeek.isEmpty {
                for day in task.daysOfWeek {
                    guard let dow = try? DayCodec.fromCalendar(day),
                          let fireDate = nextOccurrence(calendarDay: dow, hour: task.hour, minute: task.minute) else {
                        continue
                    }
                    let content = UNMutableNotificationContent()
                    content.title = "\(task.emoji) \(task.name)"
                    content.body = String(localized: "notify.task.body")
                    if soundEnabled { content.sound = .default }
                    content.categoryIdentifier = "TASK_REMINDER"
                    let trigger = UNCalendarNotificationTrigger(
                        dateMatching: Calendar.current.dateComponents(
                            [.year, .month, .day, .hour, .minute], from: fireDate),
                        repeats: true
                    )
                    let id = "\(Self.taskPrefix)\(task.id)_\(day)"
                    requests.append((fireDate, UNNotificationRequest(identifier: id, content: content, trigger: trigger)))
                }
            }
            requests.sort { $0.date < $1.date }
            let batch = Array(requests.prefix(available))
            for (_, request) in batch {
                try? await center.add(request)
            }
        }
    }

    /// Occurrence tương lai gần nhất của (ngày trong tuần, giờ:phút) — port nextOccurrenceMs,
    /// chỉ trong 7 ngày tới (phù hợp cửa sổ 64 notification).
    private func nextOccurrence(calendarDay: DayOfWeek, hour: Int, minute: Int) -> Date? {
        let cal = Calendar.current
        let now = Date()
        for offset in 0...7 {
            guard let date = cal.date(byAdding: .day, value: offset, to: now),
                  let candidate = cal.date(bySettingHour: hour, minute: minute, second: 0, of: date),
                  DayOfWeek.iso(of: candidate) == calendarDay else { continue }
            if candidate > now { return candidate }
        }
        return nil
    }

    // MARK: - Timer end (thông báo khi hết phiên)

    func scheduleTimerEnd(endsAt: Date, phase: TimerPhase, title: String) {
        Task {
            center.removePendingNotificationRequests(withIdentifiers: [Self.timerEndId])
            let interval = max(1, endsAt.timeIntervalSinceNow)
            let content = UNMutableNotificationContent()
            content.title = phase.isFocus
                ? String(localized: "notify.focusDone.title")
                : String(localized: "notify.breakDone.title")
            content.body = phase.isFocus && !title.isEmpty ? title : String(localized: "notify.phaseDone.body")
            content.sound = .default
            content.categoryIdentifier = "TIMER"
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
            try? await center.add(UNNotificationRequest(
                identifier: Self.timerEndId, content: content, trigger: trigger))
        }
    }

    func cancelTimerEnd() {
        Task {
            center.removePendingNotificationRequests(withIdentifiers: [Self.timerEndId])
        }
    }

    // MARK: - Routine reminders (port RoutineAlarmScheduler/NotificationManager)

    func scheduleRoutineReminder(_ routine: RoutineRecord, soundEnabled: Bool) {
        Task {
            let id = "\(Self.routinePrefix)\(routine.id)"
            center.removePendingNotificationRequests(withIdentifiers: [id])
            guard routine.enabled,
                  let occurrence = RoutineTime.nextReminder(routine) else { return }
            let fireDate = Date(timeIntervalSince1970: Double(occurrence.reminderMillis) / 1000)
            guard fireDate > Date() else { return }
            let deadline = String(format: "%02d:%02d", routine.deadlineMinutes / 60, routine.deadlineMinutes % 60)
            let content = UNMutableNotificationContent()
            content.title = "\(routine.emoji) \(routine.title)"
            content.body = String(format: String(localized: "notify.routine.body"), deadline)
            if soundEnabled { content.sound = .default }
            content.categoryIdentifier = "ROUTINE_REMINDER"
            let trigger = UNCalendarNotificationTrigger(
                dateMatching: Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate),
                repeats: false
            )
            try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
        }
    }

    func cancelRoutineReminder(_ routineId: Int64) {
        Task {
            center.removePendingNotificationRequests(withIdentifiers: ["\(Self.routinePrefix)\(routineId)"])
        }
    }

    /// Reschedule toàn bộ khi app active lại hoặc dữ liệu đổi (gọi từ RootView + CRUD).
    func rescheduleAll(store: AppStore) {
        scheduleTaskAlarms(store.tasksForActiveProfile, soundEnabled: store.settings.soundEnabled)
        for routine in store.routinesForActiveProfile {
            scheduleRoutineReminder(routine, soundEnabled: store.settings.soundEnabled)
        }
    }
}

private extension DayOfWeek {
    static func iso(of date: Date) -> DayOfWeek? {
        // Calendar.current.component(.weekday): CN=1..T7=7 (giống Android Calendar).
        let raw = Calendar.current.component(.weekday, from: date)
        return try? DayCodec.fromCalendar(raw)
    }
}
