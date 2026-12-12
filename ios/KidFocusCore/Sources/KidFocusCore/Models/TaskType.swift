// Port của domain/model/TaskType.kt
// Quy ước ngày trong semaine dùng Calendar của Android (java.util.Calendar):
// Chủ nhật = 1, Thứ hai = 2, ..., Thứ bảy = 7.

public enum TaskType: String, Sendable, CaseIterable {
    // ---- Học tập ----
    case morningStudy = "MORNING_STUDY"
    case afternoonStudy = "AFTERNOON_STUDY"
    case homework = "HOMEWORK"
    case reading = "READING"
    case weekendStudy = "WEEKEND_STUDY"
    case musicPractice = "MUSIC_PRACTICE"
    case learningGames = "LEARNING_GAMES"
    case testPractice = "TEST_PRACTICE"
    // ---- Vệ sinh & Sức khỏe ----
    case bath = "BATH"
    case brushTeeth = "BRUSH_TEETH"
    case exercise = "EXERCISE"
    case sleep = "SLEEP"
    // ---- Sinh hoạt hàng ngày ----
    case makeBed = "MAKE_BED"
    case cleanRoom = "CLEAN_ROOM"
    case washDishes = "WASH_DISHES"
    case breakfast = "BREAKFAST"
    case lunch = "LUNCH"
    case dinner = "DINNER"
    // ---- Giải trí ----
    case gameTime = "GAME_TIME"
    case tvTime = "TV_TIME"
    case outdoorPlay = "OUTDOOR_PLAY"
    case art = "ART"
    // ---- Tùy chỉnh ----
    case custom = "CUSTOM"

    /// java.util.Calendar: MONDAY..FRIDAY = 2...6
    public static let weekdays: Set<Int> = [2, 3, 4, 5, 6]
    /// SATURDAY = 7, SUNDAY = 1
    public static let weekend: Set<Int> = [1, 7]
    public static let allDays: Set<Int> = [1, 2, 3, 4, 5, 6, 7]

    public var displayName: String {
        switch self {
        case .morningStudy: "Học buổi sáng"
        case .afternoonStudy: "Học buổi chiều"
        case .homework: "Làm bài tập"
        case .reading: "Đọc sách"
        case .weekendStudy: "Học cuối tuần"
        case .musicPractice: "Học nhạc / Tập đàn"
        case .learningGames: "Bé học và luyện tập"
        case .testPractice: "Làm bài kiểm tra / luyện đề"
        case .bath: "Tắm rửa"
        case .brushTeeth: "Đánh răng buổi tối"
        case .exercise: "Tập thể dục"
        case .sleep: "Chuẩn bị đi ngủ"
        case .makeBed: "Dọn giường"
        case .cleanRoom: "Dọn phòng"
        case .washDishes: "Rửa bát"
        case .breakfast: "Ăn sáng"
        case .lunch: "Ăn trưa"
        case .dinner: "Ăn tối"
        case .gameTime: "Chơi game"
        case .tvTime: "Xem TV / YouTube"
        case .outdoorPlay: "Vui chơi ngoài trời"
        case .art: "Vẽ & Sáng tạo"
        case .custom: "Tự tạo"
        }
    }

    public var emoji: String {
        switch self {
        case .morningStudy: "📖"
        case .afternoonStudy: "✏️"
        case .homework: "📝"
        case .reading: "📚"
        case .weekendStudy: "🌟"
        case .musicPractice: "🎵"
        case .learningGames: "🎓"
        case .testPractice: "📋"
        case .bath: "🛁"
        case .brushTeeth: "🪥"
        case .exercise: "🏃"
        case .sleep: "😴"
        case .makeBed: "🛏️"
        case .cleanRoom: "🧹"
        case .washDishes: "🍽️"
        case .breakfast: "🥣"
        case .lunch: "🍱"
        case .dinner: "🍲"
        case .gameTime: "🎮"
        case .tvTime: "📺"
        case .outdoorPlay: "🌳"
        case .art: "🎨"
        case .custom: "⭐"
        }
    }

    public var category: TaskCategory {
        switch self {
        case .morningStudy, .afternoonStudy, .homework, .reading, .weekendStudy,
             .musicPractice, .learningGames, .testPractice, .custom:
            .study
        case .bath, .brushTeeth, .exercise, .sleep:
            .hygiene
        case .makeBed, .cleanRoom, .washDishes, .breakfast, .lunch, .dinner:
            .chores
        case .gameTime, .tvTime, .outdoorPlay, .art:
            .entertainment
        }
    }

    public var defaultHour: Int {
        switch self {
        case .morningStudy: 8
        case .afternoonStudy: 14
        case .homework: 17
        case .reading: 20
        case .weekendStudy: 9
        case .musicPractice: 16
        case .learningGames: 19
        case .testPractice: 18
        case .bath: 19
        case .brushTeeth: 21
        case .exercise: 6
        case .sleep: 20
        case .makeBed: 7
        case .cleanRoom: 9
        case .washDishes: 18
        case .breakfast: 7
        case .lunch: 12
        case .dinner: 19
        case .gameTime: 16
        case .tvTime: 17
        case .outdoorPlay: 16
        case .art: 15
        case .custom: 9
        }
    }

    public var defaultMinute: Int {
        switch self {
        case .homework: 30
        case .exercise: 45
        case .sleep: 45
        case .washDishes: 30
        case .dinner: 30
        case .outdoorPlay: 30
        default: 0
        }
    }

    public var defaultFocusMinutes: Int {
        switch self {
        case .homework, .weekendStudy, .testPractice: 60
        case .morningStudy, .afternoonStudy: 45
        case .outdoorPlay, .art: 45
        case .reading, .musicPractice, .exercise, .cleanRoom, .lunch, .dinner, .gameTime, .tvTime: 30
        case .breakfast: 20
        case .bath, .sleep, .washDishes: 15
        case .learningGames: 15
        case .makeBed: 10
        case .brushTeeth: 5
        case .custom: 25
        }
    }

    public var defaultBreakMinutes: Int {
        switch self {
        case .homework, .weekendStudy: 15
        case .morningStudy, .afternoonStudy, .testPractice, .art: 10
        default: 5
        }
    }

    public var defaultDays: Set<Int> {
        switch self {
        case .weekendStudy, .cleanRoom, .art:
            TaskType.weekend
        case .musicPractice:
            [3, 5] // Calendar.TUESDAY = 3, Calendar.THURSDAY = 5
        case .reading, .bath, .brushTeeth, .exercise, .sleep, .makeBed,
             .breakfast, .lunch, .dinner, .tvTime, .outdoorPlay:
            TaskType.allDays
        default:
            TaskType.weekdays
        }
    }

    /// Nhóm theo category (bỏ CUSTOM), đúng thứ tự TaskCategory.entries của Android.
    public static func byCategory() -> [TaskCategory: [TaskType]] {
        Dictionary(uniqueKeysWithValues: TaskCategory.allCases.map { cat in
            (cat, TaskType.allCases.filter { $0 != .custom && $0.category == cat })
        })
    }
}
