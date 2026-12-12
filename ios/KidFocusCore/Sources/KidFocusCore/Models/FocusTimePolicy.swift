// Port của domain/model/FocusTimePolicy.kt
// Một bước 5 phút là thay đổi duy nhất mà bé được phép với phiên tập trung đang chạy.

public enum FocusTimePolicy {
    public static let stepMinutes = 5
    public static let extraChoices = [0, 15, 30, 60]

    public enum Blocked: Sendable, Equatable {
        case inactive
        case disabled
        case sessionLimit
        case totalLimit
    }

    /// Làm tròn lựa chọn của bé lên bội của 5 phút trong khoảng cho phép.
    public static func selection(_ minutes: Int) -> Int {
        let capped = min(max(minutes, TimerSettings.minFocusMinutes), TimerSettings.maxFocusMinutes)
        let rounded = (capped + 2) / stepMinutes * stepMinutes
        return min(max(rounded, TimerSettings.minFocusMinutes), TimerSettings.maxFocusMinutes)
    }

    /// Dịch một bước (±1) từ lựa chọn hiện tại.
    public static func selectionStep(_ minutes: Int, direction: Int) -> Int {
        let dir = min(max(direction, -1), 1)
        let next = selection(minutes) + dir * stepMinutes
        return min(max(next, TimerSettings.minFocusMinutes), TimerSettings.maxFocusMinutes)
    }

    /// Lý do không thể gia hạn thêm, hoặc nil nếu được phép.
    public static func blocked(_ state: TimerState, _ settings: TimerSettings) -> Blocked? {
        if !state.phase.isFocus || (!state.isRunning && !state.isPaused) {
            return .inactive
        }
        if !settings.allowChildExtendFocus || settings.maxExtraFocusMinutes == 0 {
            return .disabled
        }
        if state.extendedMinutes + stepMinutes > settings.maxExtraFocusMinutes {
            return .sessionLimit
        }
        if state.totalSeconds + stepMinutes * 60 > TimerSettings.maxFocusMinutes * 60 {
            return .totalLimit
        }
        return nil
    }

    /// Trả về trạng thái mới sau khi gia hạn 5 phút, hoặc nil nếu bị chặn.
    public static func extend(_ state: TimerState, _ settings: TimerSettings) -> TimerState? {
        guard blocked(state, settings) == nil else { return nil }
        return TimerState(
            phase: state.phase,
            totalSeconds: state.totalSeconds + stepMinutes * 60,
            remainingSeconds: state.remainingSeconds + stepMinutes * 60,
            isRunning: state.isRunning,
            isPaused: state.isPaused,
            completedFocusSessions: state.completedFocusSessions,
            extendedMinutes: state.extendedMinutes + stepMinutes,
            activityName: state.activityName,
            activityKey: state.activityKey,
            breakSeconds: state.breakSeconds,
            occurrenceDate: state.occurrenceDate
        )
    }
}
