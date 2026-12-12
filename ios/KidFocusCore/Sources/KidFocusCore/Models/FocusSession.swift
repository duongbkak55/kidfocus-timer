// Port của data/database/SessionEntity.kt (phần model thuần, chưa gồm Room).

/// Một phiên hẹn giờ đã kết thúc hoặc bị dừng tay.
public struct FocusSession: Sendable, Equatable, Hashable, Identifiable {
    /// Khóa chính: ID ngẫu nhiên an toàn cho sync (xem ScheduleIds).
    public var id: Int64
    public var durationSeconds: Int
    public var isFocus: Bool
    /// Thời điểm kết thúc phiên, epoch milliseconds.
    public var timestampMillis: Int64
    public var childProfileId: String
    public var scheduledTaskId: Int64?
    public var taskId: String?
    public var taskTitle: String?
    public var completed: Bool

    public init(
        id: Int64 = 0,
        durationSeconds: Int,
        isFocus: Bool,
        timestampMillis: Int64,
        childProfileId: String = "default",
        scheduledTaskId: Int64? = nil,
        taskId: String? = nil,
        taskTitle: String? = nil,
        completed: Bool = true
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

    /// Thời lượng tính bằng phút nguyên, làm tròn xuống.
    public var durationMinutes: Int { durationSeconds / 60 }
}
