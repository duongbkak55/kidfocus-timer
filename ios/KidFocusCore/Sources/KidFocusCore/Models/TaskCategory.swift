// Port của domain/model/TaskCategory.kt
public enum TaskCategory: String, Sendable, CaseIterable {
    case study = "STUDY"
    case hygiene = "HYGIENE"
    case chores = "CHORES"
    case entertainment = "ENTERTAINMENT"

    public var displayName: String {
        switch self {
        case .study: "Học tập"
        case .hygiene: "Vệ sinh & Sức khỏe"
        case .chores: "Sinh hoạt hàng ngày"
        case .entertainment: "Giải trí"
        }
    }

    public var emoji: String {
        switch self {
        case .study: "📚"
        case .hygiene: "🧼"
        case .chores: "🏠"
        case .entertainment: "🎉"
        }
    }
}
