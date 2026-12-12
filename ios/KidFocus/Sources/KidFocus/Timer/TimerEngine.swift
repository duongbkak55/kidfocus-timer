// TimerEngine — đồng hồ Pomodoro theo timestamp (port TimerService/TimerViewModel của Android).
//
// iOS không có foreground service, nên engine lưu `phaseEndsAt` (mốc thời gian kết thúc phiên)
// và mỗi lần tick/foreground lại thì tính lại `remainingSeconds` từ đồng hồ thật — bù giờ
// chính xác khi app bị suspend ở nền. Ảnh chụp được lưu vào UserDefaults để sống sót
// khi process bị kill.

import AudioToolbox
import AVFoundation
import Foundation
import KidFocusCore
import Observation
import UIKit

@MainActor
@Observable
final class TimerEngine {
    private let store: AppStore
    private let notifications: NotificationManager

    /// Ảnh chụp của KidFocusCore cộng thêm mốc kết thúc để tính lại khi mở lại app.
    var state: TimerState = .idle

    /// true nếu phiên đang chạy (đếm ngược) — khi đó remainingSeconds suy ra từ phaseEndsAt.
    private var phaseEndsAt: Date?
    @ObservationIgnored private var ticker: Timer?

    /// Thông tin ngữ cảnh để ghi session/day log khi kết thúc phiên.
    private var contextTaskId: Int64?
    private var contextTaskTitle: String?

    /// Số giây của phiên focus vừa kết thúc (để điều hướng sang màn Celebration), 0 = không có.
    var completedSessionSeconds = 0

    init(store: AppStore, notifications: NotificationManager) {
        self.store = store
        self.notifications = notifications
        restore()
        reconcile()
    }

    // MARK: - Persistence snapshot

    private static let snapshotKey = "kidfocus_timer_snapshot"

    private func persist() {
        var dict: [String: Any] = [
            "phase": state.phase == .focus ? "focus" : (state.phase == .break ? "break" : "idle"),
            "totalSeconds": state.totalSeconds,
            "remainingSeconds": currentRemaining(),
            "isRunning": state.isRunning,
            "isPaused": state.isPaused,
            "completedFocusSessions": state.completedFocusSessions,
            "extendedMinutes": state.extendedMinutes,
        ]
        if let v = state.activityName { dict["activityName"] = v }
        if let v = state.activityKey { dict["activityKey"] = v }
        if let v = state.breakSeconds { dict["breakSeconds"] = v }
        if let v = state.occurrenceDate { dict["occurrenceDate"] = v }
        if let v = phaseEndsAt?.timeIntervalSince1970 { dict["phaseEndsAt"] = v }
        if let v = contextTaskId { dict["taskId"] = v }
        if let v = contextTaskTitle { dict["taskTitle"] = v }
        UserDefaults.standard.set(dict, forKey: Self.snapshotKey)
    }

    private func restore() {
        guard let dict = UserDefaults.standard.dictionary(forKey: Self.snapshotKey),
              let phaseRaw = dict["phase"] as? String else { return }
        let phase: TimerPhase = phaseRaw == "focus" ? .focus : (phaseRaw == "break" ? .break : .idle)
        state = TimerState(
            phase: phase,
            totalSeconds: dict["totalSeconds"] as? Int ?? 0,
            remainingSeconds: dict["remainingSeconds"] as? Int ?? 0,
            isRunning: dict["isRunning"] as? Bool ?? false,
            isPaused: dict["isPaused"] as? Bool ?? false,
            completedFocusSessions: dict["completedFocusSessions"] as? Int ?? 0,
            extendedMinutes: dict["extendedMinutes"] as? Int ?? 0,
            activityName: dict["activityName"] as? String,
            activityKey: dict["activityKey"] as? String,
            breakSeconds: dict["breakSeconds"] as? Int,
            occurrenceDate: dict["occurrenceDate"] as? String
        )
        if let ends = dict["phaseEndsAt"] as? TimeInterval {
            phaseEndsAt = Date(timeIntervalSince1970: ends)
        }
        contextTaskId = dict["taskId"] as? Int64
        contextTaskTitle = dict["taskTitle"] as? String
    }

    // MARK: - Reconcile theo đồng hồ thật

    /// Số giây còn lại tính từ mốc kết thúc (dùng được cả khi app vừa được đánh thức).
    func currentRemaining() -> Int {
        guard state.isRunning, let ends = phaseEndsAt else { return state.remainingSeconds }
        return max(0, Int(ends.timeIntervalSince(Date())))
    }

    /// Tính lại trạng thái từ timestamp — gọi khi app active lại và mỗi tick.
    func reconcile() {
        guard state.isRunning || state.isPaused else { return }
        if state.isRunning {
            let remaining = currentRemaining()
            if remaining != state.remainingSeconds {
                state = TimerState(
                    phase: state.phase, totalSeconds: state.totalSeconds,
                    remainingSeconds: remaining, isRunning: true, isPaused: false,
                    completedFocusSessions: state.completedFocusSessions,
                    extendedMinutes: state.extendedMinutes, activityName: state.activityName,
                    activityKey: state.activityKey, breakSeconds: state.breakSeconds,
                    occurrenceDate: state.occurrenceDate
                )
            }
            if remaining <= 0 {
                completePhase()
                return
            }
        }
        applyIdleTimer()
        persist()
    }

    // MARK: - Điều khiển

    func startFocus(totalSeconds: Int, taskId: Int64? = nil, activityName: String? = nil,
                    activityKey: String? = nil, breakSeconds: Int? = nil) {
        let effectiveBreak = breakSeconds ?? (store.settings.breakDurationMinutes * 60)
        contextTaskId = taskId
        contextTaskTitle = activityName
        let name = activityName.map { String($0.trimmingCharacters(in: .whitespaces).prefix(80)) }
        state = TimerState(
            phase: .focus, totalSeconds: totalSeconds, remainingSeconds: totalSeconds,
            isRunning: true, isPaused: false,
            completedFocusSessions: store.completedFocusSessions,
            extendedMinutes: 0, activityName: name, activityKey: activityKey,
            breakSeconds: effectiveBreak,
            occurrenceDate: CalendarDate.today().description
        )
        phaseEndsAt = Date().addingTimeInterval(TimeInterval(totalSeconds))
        completedSessionSeconds = 0
        begin()
        notifications.scheduleTimerEnd(endsAt: phaseEndsAt!, phase: .focus, title: name ?? "")
    }

    func startBreak(totalSeconds: Int) {
        contextTaskId = nil
        contextTaskTitle = nil
        state = TimerState(
            phase: .break, totalSeconds: totalSeconds, remainingSeconds: totalSeconds,
            isRunning: true, isPaused: false,
            completedFocusSessions: store.completedFocusSessions,
            occurrenceDate: CalendarDate.today().description
        )
        phaseEndsAt = Date().addingTimeInterval(TimeInterval(totalSeconds))
        completedSessionSeconds = 0
        begin()
        notifications.scheduleTimerEnd(endsAt: phaseEndsAt!, phase: .break, title: "")
    }

    func pause() {
        guard state.isRunning else { return }
        // Đóng băng phần còn lại tại thời điểm pause.
        state = TimerState(
            phase: state.phase, totalSeconds: state.totalSeconds,
            remainingSeconds: currentRemaining(), isRunning: false, isPaused: true,
            completedFocusSessions: state.completedFocusSessions,
            extendedMinutes: state.extendedMinutes, activityName: state.activityName,
            activityKey: state.activityKey, breakSeconds: state.breakSeconds,
            occurrenceDate: state.occurrenceDate
        )
        phaseEndsAt = nil
        notifications.cancelTimerEnd()
        stopTicker()
        applyIdleTimer()
        persist()
    }

    func resume() {
        guard state.isPaused else { return }
        phaseEndsAt = Date().addingTimeInterval(TimeInterval(state.remainingSeconds))
        state = TimerState(
            phase: state.phase, totalSeconds: state.totalSeconds,
            remainingSeconds: state.remainingSeconds, isRunning: true, isPaused: false,
            completedFocusSessions: state.completedFocusSessions,
            extendedMinutes: state.extendedMinutes, activityName: state.activityName,
            activityKey: state.activityKey, breakSeconds: state.breakSeconds,
            occurrenceDate: state.occurrenceDate
        )
        begin()
        if let ends = phaseEndsAt {
            notifications.scheduleTimerEnd(endsAt: ends, phase: state.phase, title: state.activityName ?? "")
        }
    }

    /// Gia hạn 5 phút (bị chặn bởi FocusTimePolicy đúng như Android).
    func extendFocus() -> Bool {
        guard let next = FocusTimePolicy.extend(state, store.settings) else { return false }
        if state.isRunning, let ends = phaseEndsAt {
            phaseEndsAt = ends.addingTimeInterval(TimeInterval(FocusTimePolicy.stepMinutes * 60))
        }
        state = next
        if let ends = phaseEndsAt {
            notifications.scheduleTimerEnd(endsAt: ends, phase: state.phase, title: state.activityName ?? "")
        }
        persist()
        return true
    }

    /// Bé đánh dấu xong sớm — chỉ giữ lại số giây đã tập trung thực tế.
    func completeEarly() {
        guard let elapsed = EarlyFocusCompletion.elapsedSeconds(state) else { return }
        finishPhase(actualDurationSeconds: elapsed, completed: true)
    }

    func stop() {
        let elapsed = max(0, state.totalSeconds - currentRemaining())
        if state.phase != .idle, elapsed > 0 {
            recordSession(durationSeconds: elapsed, isFocus: state.phase.isFocus, completed: false)
        }
        reset()
    }

    // MARK: - Nội bộ

    private func begin() {
        applyIdleTimer()
        persist()
        startTicker()
    }

    private func reset() {
        stopTicker()
        notifications.cancelTimerEnd()
        state = TimerState(
            phase: .idle, totalSeconds: 0, remainingSeconds: 0, isRunning: false, isPaused: false,
            completedFocusSessions: store.completedFocusSessions
        )
        phaseEndsAt = nil
        contextTaskId = nil
        contextTaskTitle = nil
        completedSessionSeconds = 0
        applyIdleTimer()
        persist()
    }

    private func tick() {
        guard state.isRunning else { return }
        let remaining = currentRemaining()
        if remaining != state.remainingSeconds {
            state = TimerState(
                phase: state.phase, totalSeconds: state.totalSeconds,
                remainingSeconds: remaining, isRunning: true, isPaused: false,
                completedFocusSessions: state.completedFocusSessions,
                extendedMinutes: state.extendedMinutes, activityName: state.activityName,
                activityKey: state.activityKey, breakSeconds: state.breakSeconds,
                occurrenceDate: state.occurrenceDate
            )
        }
        if remaining <= 0 {
            completePhase()
        } else {
            persist()
        }
    }

    private func completePhase() {
        finishPhase(actualDurationSeconds: nil, completed: true)
    }

    private func finishPhase(actualDurationSeconds: Int?, completed: Bool) {
        stopTicker()
        notifications.cancelTimerEnd()
        let duration = actualDurationSeconds ?? state.totalSeconds
        recordSession(durationSeconds: duration, isFocus: state.phase.isFocus, completed: completed)
        let wasFocus = state.phase.isFocus
        let newCompleted = wasFocus && completed ? state.completedFocusSessions + 1 : state.completedFocusSessions
        state = TimerState(
            phase: state.phase, totalSeconds: duration, remainingSeconds: 0,
            isRunning: false, isPaused: false,
            completedFocusSessions: newCompleted,
            extendedMinutes: state.extendedMinutes, activityName: state.activityName,
            activityKey: state.activityKey, breakSeconds: state.breakSeconds,
            occurrenceDate: state.occurrenceDate
        )
        phaseEndsAt = nil
        if wasFocus {
            completedSessionSeconds = duration
        }
        playCompletionFeedback()
        applyIdleTimer()
        persist()
    }

    private func recordSession(durationSeconds: Int, isFocus: Bool, completed: Bool) {
        store.recordSession(FocusSession(
            durationSeconds: durationSeconds,
            isFocus: isFocus,
            timestampMillis: Int64(Date().timeIntervalSince1970 * 1000),
            childProfileId: store.activeProfileId,
            scheduledTaskId: contextTaskId,
            taskTitle: contextTaskTitle,
            completed: completed
        ))
    }

    // MARK: - Ticker & màn hình sáng

    private func startTicker() {
        stopTicker()
        ticker = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    private func stopTicker() {
        ticker?.invalidate()
        ticker = nil
    }

    /// keep-screen-on: tắt tự khoá màn hình khi đang chạy và phụ huynh cho phép.
    private func applyIdleTimer() {
        let running = state.isRunning
        UIApplication.shared.isIdleTimerDisabled = running && store.settings.keepScreenOnEnabled
    }

    private func playCompletionFeedback() {
        guard store.settings.soundEnabled else { return }
        AudioServicesPlaySystemSound(1054) // system sound "tri-tone" khi hết phiên
    }
}
