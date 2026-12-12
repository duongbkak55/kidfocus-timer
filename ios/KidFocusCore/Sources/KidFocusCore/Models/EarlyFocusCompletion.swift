// Port của domain/model/EarlyFocusCompletion.kt

/// Số giây tập trung thực tế khi bé đánh dấu xong một công việc đang chạy trước khi hết giờ.
public enum EarlyFocusCompletion {
    public static func elapsedSeconds(_ state: TimerState) -> Int? {
        guard state.phase.isFocus, !state.isFinished, state.isRunning || state.isPaused else {
            return nil
        }
        return state.elapsedSeconds > 0 ? state.elapsedSeconds : nil
    }
}
