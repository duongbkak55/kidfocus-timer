// Port của domain/model/TimerPhase.kt

/// Giai đoạn hiện tại của chu kỳ hẹn giờ kiểu Pomodoro.
public enum TimerPhase: Sendable, Equatable {
    /// Phiên tập trung.
    case focus
    /// Phiên nghỉ giữa các phiên tập trung.
    case `break`
    /// Trạng thái ban đầu trước khi bắt đầu.
    case idle

    /// Nhãn hiển thị cho bé.
    public var label: String {
        switch self {
        case .focus: "Tập trung"
        case .break: "Nghỉ ngơi"
        case .idle: "Sẵn sàng"
        }
    }

    public var isFocus: Bool { self == .focus }
    public var isBreak: Bool { self == .break }
    public var isIdle: Bool { self == .idle }
}
