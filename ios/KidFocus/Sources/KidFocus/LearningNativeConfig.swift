import Foundation

/// Cấu hình native truyền xuống trang Learning Hub qua `window.KidFocusHost.applyConfig(...)`.
/// Giữ nguyên các trường như Android (LearningScreens.kt) để dùng chung một nội dung web.
struct LearningNativeConfig: Encodable {
    let ageBand: String
    let soundEnabled: Bool
    let premium: Bool
    let signedIn: Bool
    let profileId: String
    let locale: String

    func jsonString() throws -> String {
        let data = try JSONEncoder().encode(self)
        guard let json = String(data: data, encoding: .utf8) else {
            throw LearningHubError.configEncoding
        }
        return json
    }
}

enum LearningHubError: Error {
    case configEncoding
    case messageEncoding
}
