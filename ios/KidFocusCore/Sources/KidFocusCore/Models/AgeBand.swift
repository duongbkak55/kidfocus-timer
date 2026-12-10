// Port của domain/model/AgeBand.kt — ID wire giữ nguyên để đồng bộ với cloud/web.

public enum AgeBand: String, Sendable, CaseIterable {
    case age2to3 = "2-3"
    case age4to5 = "4-5"
    case age5to6 = "5-6"
    case grade1 = "l1"
    case grade2 = "l2"
    case grade3 = "l3"

    public static let defaultId = "4-5"

    /// Thứ tự hiển thị cho bộ chọn độ tuổi/lớp (giống entries của Android).
    public static let orderedIds: [String] = allCases.map(\.rawValue)

    public var label: String {
        switch self {
        case .age2to3: "2–3 tuổi"
        case .age4to5: "4–5 tuổi"
        case .age5to6: "5–6 tuổi"
        case .grade1: "Lớp 1"
        case .grade2: "Lớp 2"
        case .grade3: "Lớp 3"
        }
    }

    /// Số phút ngủ tối thiểu khuyến nghị mỗi ngày.
    public var minimumSleepMinutes: Int {
        switch self {
        case .age2to3: 660
        case .age4to5, .age5to6: 600
        case .grade1, .grade2, .grade3: 540
        }
    }

    /// Số phút tập trung tối đa mỗi phiên.
    public var maximumFocusMinutes: Int {
        switch self {
        case .age2to3: 15
        case .age4to5, .age5to6: 20
        case .grade1: 30
        case .grade2, .grade3: 40
        }
    }

    public static func fromId(_ id: String?) -> AgeBand? {
        id.flatMap(AgeBand.init(rawValue:))
    }

    public static func isValid(_ id: String?) -> Bool {
        fromId(id) != nil
    }

    /// Chuẩn hóa id không hợp lệ về mặc định.
    public static func normalize(_ id: String?) -> String {
        fromId(id)?.rawValue ?? defaultId
    }
}
