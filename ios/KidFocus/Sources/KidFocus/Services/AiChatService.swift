// AiChatService — chat AI "Cú học" (I6): gọi callable `aiChat` ở region asia-southeast1
// (functions/index.js). App KHÔNG BAO GIỜ giữ API key OpenRouter/Gemini — toàn bộ quota
// (Firestore transaction) và gọi model đều ở server. Remote Config điều khiển ai_enabled,
// quota và danh sách model (ai_models_json khớp remoteconfig.template.json).

import FirebaseFunctions
import Foundation
import KidFocusCore
import Observation

@MainActor
@Observable
final class AiChatService {
    struct ChatTurn: Identifiable, Equatable {
        let id = UUID()
        var role: String // "user" | "assistant"
        var text: String

        var isUser: Bool { role == "user" }
    }

    struct ModelOption: Identifiable, Equatable {
        let id: String
        let label: String
        let description: String
        let creditCost: Int
        let dailyLimit: Int
        let premiumOnly: Bool
    }

    struct Usage: Equatable {
        var remainingQuestions: Int
        var remainingCredits: Int
        var premium: Bool
        var tier: String
    }

    var messages: [ChatTurn]
    var isLoading = false
    var errorMessage: String?
    var noticeMessage: String?
    var aiEnabled = true
    var models: [ModelOption] = []
    var selectedModelId = "openrouter/free"
    var usage: Usage?
    var premium = false

    /// guestId ổn định cho thiết bị chưa đăng nhập (server dùng để đếm quota guest).
    let guestId: String

    init() {
        let key = "ai.guestId"
        if let existing = UserDefaults.standard.string(forKey: key) {
            guestId = existing
        } else {
            guestId = UUID().uuidString
            UserDefaults.standard.set(guestId, forKey: key)
        }
        messages = [ChatTurn(role: "assistant", text: String(localized: "aichat.welcome"))]
    }

    // MARK: Config (getAiConfig callable + Remote Config)

    func refreshConfig(firebase: FirebaseManager, revenueCat: RevenueCatService) async {
        if let rc = firebase.remoteConfig() {
            aiEnabled = rc["ai_enabled"].boolValue
        }
        premium = revenueCat.premium
        guard firebase.isConfigured, let functions = firebase.functions() else {
            if firebase.isConfigured {
                noticeMessage = String(localized: "aichat.error.signin")
            } else {
                noticeMessage = String(localized: "aichat.unconfigured")
            }
            return
        }
        do {
            let result = try await functions.httpsCallable("getAiConfig").call(["guestId": guestId])
            if let data = result.data as? [String: Any] { parseConfig(data) }
            noticeMessage = nil
        } catch {
            noticeMessage = friendlyError(error)
        }
    }

    private func parseConfig(_ data: [String: Any]) {
        if let enabled = data["enabled"] as? Bool { aiEnabled = enabled }
        if let modelsArray = data["models"] as? [[String: Any]] {
            models = modelsArray.compactMap { m in
                guard let id = m["id"] as? String else { return nil }
                return ModelOption(
                    id: id,
                    label: (m["label"] as? String) ?? id,
                    description: (m["description"] as? String) ?? "",
                    creditCost: (m["creditCost"] as? NSNumber)?.intValue ?? 1,
                    dailyLimit: (m["dailyLimit"] as? NSNumber)?.intValue ?? 10,
                    premiumOnly: (m["premiumOnly"] as? Bool) ?? false
                )
            }
        }
        if let usageDict = data["usage"] as? [String: Any] { parseUsage(usageDict) }
        // Model đã chọn không còn hợp lệ (hoặc cần premium mà chưa có) -> về model miễn phí đầu tiên
        if models.first(where: { $0.id == selectedModelId && !($0.premiumOnly && !premium) }) == nil {
            selectedModelId = models.first(where: { !$0.premiumOnly })?.id ?? models.first?.id ?? selectedModelId
        }
    }

    private func parseUsage(_ dict: [String: Any]) {
        usage = Usage(
            remainingQuestions: (dict["remainingQuestions"] as? NSNumber)?.intValue ?? 0,
            remainingCredits: (dict["remainingCredits"] as? NSNumber)?.intValue ?? 0,
            premium: (dict["premium"] as? Bool) ?? false,
            tier: (dict["tier"] as? String) ?? ((dict["premium"] as? Bool) == true ? "premium" : "free")
        )
    }

    func selectModel(_ id: String) {
        guard let model = models.first(where: { $0.id == id }) else { return }
        if model.premiumOnly && !premium { return }
        selectedModelId = id
    }

    var selectedModel: ModelOption? { models.first { $0.id == selectedModelId } }

    // MARK: Chat

    func send(_ text: String, firebase: FirebaseManager) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isLoading else { return }
        guard aiEnabled else {
            errorMessage = String(localized: "aichat.error.disabled")
            return
        }
        guard firebase.isConfigured, let functions = firebase.functions() else {
            errorMessage = String(localized: "aichat.unconfigured")
            return
        }
        messages.append(ChatTurn(role: "user", text: trimmed))
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        let history: [[String: String]] = messages.suffix(12).map { turn in
            ["role": turn.role, "content": String(turn.text.prefix(1500))]
        }
        let requestId = UUID().uuidString
        let modelId = selectedModelId
        do {
            let reply = try await Self.callAiChat(
                functions: functions,
                guestId: guestId,
                requestId: requestId,
                modelId: modelId,
                history: history
            )
            appendReply(reply)
        } catch {
            // App Check/token cũ có thể làm callable bị UNAUTHENTICATED: refresh rồi thử lại 1 lần
            // với ĐÚNG payload (kể cả requestId) như Android retryAiCall.
            if isUnauthenticated(error) {
                try? await firebase.refreshCredentials()
                do {
                    let reply = try await Self.callAiChat(
                        functions: functions,
                        guestId: guestId,
                        requestId: requestId,
                        modelId: modelId,
                        history: history
                    )
                    appendReply(reply)
                    return
                } catch {
                    errorMessage = friendlyError(error)
                    return
                }
            }
            errorMessage = friendlyError(error)
        }
    }

    private struct AiChatReply: Sendable {
        let text: String
        let usage: Usage?
    }

    private nonisolated static func callAiChat(
        functions: Functions,
        guestId: String,
        requestId: String,
        modelId: String,
        history: [[String: String]]
    ) async throws -> AiChatReply {
        let payload: [String: Any] = [
            "guestId": guestId,
            "requestId": requestId,
            "modelId": modelId,
            "messages": history,
        ]
        let result = try await functions.httpsCallable("aiChat").call(payload)
        let data = (result.data as? [String: Any]) ?? [:]
        let text = (data["text"] as? String) ?? ""
        let parsedUsage: Usage? = (data["usage"] as? [String: Any]).map { dict in
            Usage(
                remainingQuestions: (dict["remainingQuestions"] as? NSNumber)?.intValue ?? 0,
                remainingCredits: (dict["remainingCredits"] as? NSNumber)?.intValue ?? 0,
                premium: (dict["premium"] as? Bool) ?? false,
                tier: (dict["tier"] as? String) ?? ((dict["premium"] as? Bool) == true ? "premium" : "free")
            )
        }
        return AiChatReply(text: text, usage: parsedUsage)
    }

    private func appendReply(_ reply: AiChatReply) {
        if let parsedUsage = reply.usage {
            usage = parsedUsage
        }
        if !reply.text.isEmpty {
            messages.append(ChatTurn(role: "assistant", text: reply.text))
        }
    }

    // MARK: Lỗi thân thiện

    private func isUnauthenticated(_ error: Error) -> Bool {
        (error as NSError).code == 16 // FunctionsErrorCode.unauthenticated
    }

    func friendlyError(_ error: Error) -> String {
        let ns = error as NSError
        let haystack = "\(ns.localizedDescription) \(ns.userInfo)"
        if haystack.contains("DAILY_LIMIT_REACHED") { return String(localized: "aichat.error.limit") }
        if haystack.contains("PREMIUM_REQUIRED") { return String(localized: "aichat.error.premium") }
        if haystack.contains("AI_DISABLED") { return String(localized: "aichat.error.disabled") }
        if haystack.contains("PROVIDER_BUSY") { return String(localized: "aichat.error.busy") }
        if haystack.contains("SIGN_IN_REQUIRED") || ns.code == 16 { return String(localized: "aichat.error.signin") }
        if haystack.contains("NETWORK") || ns.code == 14 || ns.code == -1009 { return String(localized: "aichat.error.offline") }
        if haystack.contains("QUOTA") || haystack.contains("GLOBAL") { return String(localized: "aichat.error.limit") }
        return ns.localizedDescription
    }
}
