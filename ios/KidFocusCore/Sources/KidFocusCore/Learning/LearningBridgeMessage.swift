import Foundation

/// Kết quả một lượt học từ Learning Hub (message `learningResult`).
/// Trường khớp `LearningResult` của Android (LearningScreens.kt).
public struct LearningResult: Equatable, Sendable {
    public var gameId: String
    public var ageBand: String
    public var score: Int?
    public var totalQuestions: Int?
    public var durationMillis: Int64
    public var completed: Bool

    public init(
        gameId: String,
        ageBand: String,
        score: Int?,
        totalQuestions: Int?,
        durationMillis: Int64,
        completed: Bool
    ) {
        self.gameId = gameId
        self.ageBand = ageBand
        self.score = score
        self.totalQuestions = totalQuestions
        self.durationMillis = durationMillis
        self.completed = completed
    }
}

/// Yêu cầu đọc văn bản (message `speak`) — khớp payload `speakText(...)` của web.
public struct SpeechRequest: Equatable, Sendable {
    public var text: String
    public var languageTag: String
    public var fallbackText: String?
    public var fallbackLanguageTag: String
    public var rate: Float
    public var pitch: Float

    public init(
        text: String,
        languageTag: String,
        fallbackText: String?,
        fallbackLanguageTag: String,
        rate: Float,
        pitch: Float
    ) {
        self.text = text
        self.languageTag = languageTag
        self.fallbackText = fallbackText
        self.fallbackLanguageTag = fallbackLanguageTag
        self.rate = rate
        self.pitch = pitch
    }
}

/// Message từ web Learning Hub gửi lên native qua `window.KidFocusNative.postMessage(...)`.
/// Tên và payload khớp Android (docs/LEARNING_HUB.md + LearningScreens.kt) để dùng chung
/// một nội dung web duy nhất.
public enum LearningBridgeMessage: Equatable, Sendable {
    case ready
    case screenChanged(screenId: String)
    case openInterview
    case profileChanged(ageBand: String)
    case tuduyStoreChanged(rawPayload: String)
    case learningResult(LearningResult)
    case speak(SpeechRequest)
    case stopSpeech
    case installVoice

    /// Tên message đúng như web gửi (`type` trong JSON) — dùng để log.
    public var typeName: String {
        switch self {
        case .ready: "ready"
        case .screenChanged: "screenChanged"
        case .openInterview: "openInterview"
        case .profileChanged: "profileChanged"
        case .tuduyStoreChanged: "tuduyStoreChanged"
        case .learningResult: "learningResult"
        case .speak: "speak"
        case .stopSpeech: "stopSpeech"
        case .installVoice: "installVoice"
        }
    }
}

/// Kết quả trả về của `window.KidFocusHost.handleBack()` bên web.
public enum LearningBackReply: Equatable, Sendable {
    /// Web đang ở màn home — native được phép rời màn (khớp Android: chỉ back khi về 'home').
    case home
    /// Web đang ở màn tuduy, handleBack mới về chooser — native KHÔNG rời màn.
    case tuduy
    case other(String?)
}

/// Parse message bridge thuần không phụ thuộc UIKit/WebKit — có thể test bằng Swift Testing.
public enum LearningBridgeCodec {
    /// Giới hạn dung lượng payload tuduy (giống Android: 131_072 ký tự).
    public static let maxTuduyPayloadLength = 131_072

    /// Parse chuỗi JSON web gửi lên thành message có kiểu.
    /// Trả về nil nếu JSON không hợp lệ hoặc `type` không phải message hợp lệ.
    public static func parse(_ body: String) -> LearningBridgeMessage? {
        guard let data = body.data(using: .utf8),
              let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let typeRaw = root["type"] as? String
        else { return nil }
        let payload = root["payload"] as? [String: Any] ?? [:]
        switch typeRaw {
        case "ready":
            return .ready
        case "screenChanged":
            return .screenChanged(screenId: string(payload["screenId"], default: "home").prefix(48).description)
        case "openInterview":
            return .openInterview
        case "profileChanged":
            return .profileChanged(ageBand: string(payload["ageBand"]))
        case "tuduyStoreChanged":
            guard let payloadData = try? JSONSerialization.data(withJSONObject: payload),
                  let raw = String(data: payloadData, encoding: .utf8)
            else { return nil }
            return .tuduyStoreChanged(rawPayload: raw)
        case "learningResult":
            return .learningResult(LearningResult(
                gameId: string(payload["gameId"], default: "unknown"),
                ageBand: string(payload["ageBand"], default: AgeBand.defaultId),
                score: optionalInt(payload["score"]),
                totalQuestions: optionalInt(payload["totalQuestions"]),
                durationMillis: optionalInt64(payload["durationMillis"]) ?? 0,
                completed: (payload["completed"] as? NSNumber)?.boolValue ?? true
            ))
        case "speak":
            return .speak(SpeechRequest(
                text: string(payload["text"]),
                languageTag: string(payload["lang"], default: "vi-VN"),
                fallbackText: string(payload["fallbackText"]).trimmingCharacters(in: .whitespaces).isEmpty
                    ? nil : string(payload["fallbackText"]),
                fallbackLanguageTag: string(payload["fallbackLang"], default: "en-US"),
                rate: Float(number(payload["rate"]) ?? 0.85),
                pitch: Float(number(payload["pitch"]) ?? 1.2)
            ))
        case "stopSpeech":
            return .stopSpeech
        case "installVoice":
            return .installVoice
        default:
            return nil
        }
    }

    /// Diễn giải kết quả `evaluateJavaScript` của `window.KidFocusHost.handleBack()`.
    /// - Android nhận chuỗi JSON có ngoặc kép (`"\"tuduy\""`); WKWebView trả về chuỗi trần
    ///   (`"tuduy"`) — hàm này xử lý cả hai.
    /// - nil/NSNull khớp hành vi Android: coi như 'home' (được rời màn).
    public static func backReply(fromEvaluateResult result: Any?) -> LearningBackReply {
        if result == nil || result is NSNull { return .home }
        guard let raw = result as? String else { return .other(nil) }
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.count >= 2, value.hasPrefix("\""), value.hasSuffix("\"") {
            value = String(value.dropFirst().dropLast())
        }
        switch value {
        case "home": return .home
        case "tuduy": return .tuduy
        default: return .other(value)
        }
    }

    // MARK: - JSON helpers

    private static func string(_ value: Any?, default defaultValue: String = "") -> String {
        (value as? String) ?? defaultValue
    }

    private static func number(_ value: Any?) -> Double? {
        (value as? NSNumber)?.doubleValue
    }

    private static func optionalInt(_ value: Any?) -> Int? {
        guard let value, !(value is NSNull) else { return nil }
        return (value as? NSNumber)?.intValue
    }

    private static func optionalInt64(_ value: Any?) -> Int64? {
        guard let value, !(value is NSNull) else { return nil }
        return (value as? NSNumber)?.int64Value
    }
}
