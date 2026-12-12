// Port của domain/model/TimerState.kt

/// Ảnh chụp bất biến của đồng hồ tại một thời điểm.
public struct TimerState: Sendable, Equatable {
    public var phase: TimerPhase
    public var totalSeconds: Int
    public var remainingSeconds: Int
    public var isRunning: Bool
    public var isPaused: Bool
    public var completedFocusSessions: Int
    public var extendedMinutes: Int
    public var activityName: String?
    public var activityKey: String?
    public var breakSeconds: Int?
    public var occurrenceDate: String?

    public init(
        phase: TimerPhase = .idle,
        totalSeconds: Int = 0,
        remainingSeconds: Int = 0,
        isRunning: Bool = false,
        isPaused: Bool = false,
        completedFocusSessions: Int = 0,
        extendedMinutes: Int = 0,
        activityName: String? = nil,
        activityKey: String? = nil,
        breakSeconds: Int? = nil,
        occurrenceDate: String? = nil
    ) {
        self.phase = phase
        self.totalSeconds = totalSeconds
        self.remainingSeconds = remainingSeconds
        self.isRunning = isRunning
        self.isPaused = isPaused
        self.completedFocusSessions = completedFocusSessions
        self.extendedMinutes = extendedMinutes
        self.activityName = activityName
        self.activityKey = activityKey
        self.breakSeconds = breakSeconds
        self.occurrenceDate = occurrenceDate
    }

    /// Tiến độ từ 0.0 (bắt đầu) tới 1.0 (hoàn thành).
    public var progress: Double {
        totalSeconds == 0 ? 0 : 1.0 - Double(remainingSeconds) / Double(totalSeconds)
    }

    /// Số giây đã trôi qua từ khi bắt đầu phiên.
    public var elapsedSeconds: Int { totalSeconds - remainingSeconds }

    /// true khi đếm ngược đã về 0.
    public var isFinished: Bool { remainingSeconds <= 0 && totalSeconds > 0 }

    /// true khi còn dưới 30 giây (vùng cảnh báo).
    public var isWarning: Bool { (1...30).contains(remainingSeconds) }

    /// Chuỗi MM:SS để hiển thị.
    public var timeFormatted: String {
        String(format: "%02d:%02d", remainingSeconds / 60, remainingSeconds % 60)
    }

    /// Trạng thái nghỉ mặc định.
    public static let idle = TimerState()
}
