// Port của domain/model/AppTheme.kt

public enum AppTheme: String, Sendable, CaseIterable {
    case ocean = "OCEAN"
    case forest = "FOREST"
    case sunset = "SUNSET"

    public var displayName: String {
        switch self {
        case .ocean: "Đại dương"
        case .forest: "Rừng xanh"
        case .sunset: "Hoàng hôn"
        }
    }

    public var emoji: String {
        switch self {
        case .ocean: "🌊"
        case .forest: "🌿"
        case .sunset: "🌅"
        }
    }

    /// Đọc key lưu trữ về theme, mặc định OCEAN.
    public static func fromKey(_ key: String) -> AppTheme {
        AppTheme(rawValue: key) ?? .ocean
    }
}
