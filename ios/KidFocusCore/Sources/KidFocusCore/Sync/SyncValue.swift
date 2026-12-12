// SyncValue — giá trị JSON/Firestore thuần có kiểu rõ ràng, tương đương các giá trị động
// của JavaScript trong shared/sync/sync-v2.js (Kotlin port dùng Map<String, Any?>).
// Dùng cho cả hợp đồng sync v2 và dữ liệu đọc/ghi Firestore của app iOS.

import Foundation

public enum SyncValue: Equatable, Sendable {
    case null
    case bool(Bool)
    case int(Int64)
    case double(Double)
    case string(String)
    case array([SyncValue])
    case object([String: SyncValue])

    /// Số nguyên an toàn tối đa của JavaScript (Number.MAX_SAFE_INTEGER) — đúng cả trong Kotlin Long.
    public static let maxSafeInteger: Int64 = 9_007_199_254_740_991

    /// Đọc một giá trị từ JSONSerialization/Firestore (`Any`) thành SyncValue.
    /// NSNumber phải kiểm CFBoolean trước vì JSONSerialization gộp bool vào NSNumber.
    public static func fromJSON(_ json: Any) -> SyncValue {
        if let n = json as? NSNumber {
            if CFGetTypeID(n) == CFBooleanGetTypeID() { return .bool(n.boolValue) }
            let d = n.doubleValue
            if d.isFinite, d == d.rounded(.towardZero), abs(d) <= Double(maxSafeInteger) {
                return .int(Int64(d))
            }
            return .double(d)
        }
        switch json {
        case is NSNull: return .null
        case let b as Bool: return .bool(b)
        case let s as String: return .string(s)
        case let a as [Any]: return .array(a.map(fromJSON))
        case let o as [String: Any]: return .object(o.mapValues(fromJSON))
        default: return .null
        }
    }

    /// Chuyển ngược lại giá trị mà Firestore/JSONSerialization hiểu được.
    public var anyValue: Any {
        switch self {
        case .null: return NSNull()
        case .bool(let b): return b
        case .int(let i): return i
        case .double(let d): return d
        case .string(let s): return s
        case .array(let a): return a.map(\.anyValue)
        case .object(let o): return o.mapValues(\.anyValue)
        }
    }

    public var boolValue: Bool? {
        if case .bool(let b) = self { return b }
        return nil
    }

    /// Số nguyên nếu giá trị là số hữu hạn (double nguyên cũng được, như Math.trunc của JS).
    public var intValue: Int64? {
        switch self {
        case .int(let i): return i
        case .double(let d):
            guard d.isFinite, d == d.rounded(.towardZero), abs(d) <= Double(SyncValue.maxSafeInteger) else { return nil }
            return Int64(d)
        default: return nil
        }
    }

    public var doubleValue: Double? {
        switch self {
        case .int(let i): return Double(i)
        case .double(let d): return d
        default: return nil
        }
    }

    public var stringValue: String? {
        if case .string(let s) = self { return s }
        return nil
    }

    public var arrayValue: [SyncValue]? {
        if case .array(let a) = self { return a }
        return nil
    }

    public var objectValue: [String: SyncValue]? {
        if case .object(let o) = self { return o }
        return nil
    }
}
