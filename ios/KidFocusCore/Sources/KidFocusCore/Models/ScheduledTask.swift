// Port của domain/model/ScheduledTask.kt
// daysOfWeek dùng quy ước Calendar của Android: Chủ nhật = 1 ... Thứ bảy = 7 (xem DayCodec).

public struct ScheduledTask: Sendable, Equatable, Hashable, Identifiable {
    public var id: Int64
    public var taskType: TaskType
    public var name: String
    public var emoji: String
    public var hour: Int
    public var minute: Int
    public var daysOfWeek: Set<Int>
    public var focusDurationMinutes: Int
    public var breakDurationMinutes: Int
    public var enabled: Bool
    public var isCustom: Bool
    public var childProfileId: String
    public var photoUri: String?

    public init(
        id: Int64 = 0,
        taskType: TaskType,
        name: String,
        emoji: String,
        hour: Int,
        minute: Int,
        daysOfWeek: Set<Int>,
        focusDurationMinutes: Int,
        breakDurationMinutes: Int,
        enabled: Bool = true,
        isCustom: Bool = false,
        childProfileId: String = "default",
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

    public var timeFormatted: String {
        String(format: "%02d:%02d", hour, minute)
    }
}
