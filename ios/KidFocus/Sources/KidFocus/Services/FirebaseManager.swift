// FirebaseManager — điểm vào Firebase duy nhất của app iOS (I5/I6):
// - Chỉ configure khi GoogleService-Info.plist có trong bundle (file thật không commit);
//   khi vắng mặt app chạy chế độ local-only, không crash.
// - App Check: debug provider ở bản DEBUG, DeviceCheck ở bản release.
// - Auth: Email/Password + anonymous fallback. Remote Config: default đúng
//   remoteconfig.template.json rồi fetchAndActivate.

import FirebaseAppCheck
import FirebaseAuth
import FirebaseCore
import FirebaseFirestore
import FirebaseFunctions
import FirebaseRemoteConfig
import Foundation
import KidFocusCore
import Observation

@MainActor
@Observable
final class FirebaseManager {
    enum AccountState: Equatable {
        case unconfigured // không có GoogleService-Info.plist -> local-only
        case signedOut
        case signedIn(uid: String, email: String?, isAnonymous: Bool)
    }

    private(set) var account: AccountState = .unconfigured
    private var didConfigure = false

    var isConfigured: Bool {
        if case .unconfigured = account { return false }
        return true
    }

    var currentUID: String? {
        if case .signedIn(let uid, _, _) = account { return uid }
        return nil
    }

    /// Gọi một lần ở launch. Không có plist thì giữ nguyên .unconfigured (local-only).
    func configureIfNeeded() {
        guard !didConfigure else { return }
        didConfigure = true
        guard Bundle.main.url(forResource: "GoogleService-Info", withExtension: "plist") != nil else {
            return
        }
        #if DEBUG
        AppCheck.setAppCheckProviderFactory(AppCheckDebugProviderFactory())
        #else
        AppCheck.setAppCheckProviderFactory(DeviceCheckProviderFactory())
        #endif
        if FirebaseApp.app() == nil { FirebaseApp.configure() }
        let rc = RemoteConfig.remoteConfig()
        rc.setDefaults(Self.remoteConfigDefaults)
        Task {
            _ = try? await rc.fetchAndActivate()
        }
        refreshAccount()
    }

    /// Đọc lại user hiện tại (sau mỗi lần đăng nhập/đăng xuất và khi app active lại).
    func refreshAccount() {
        guard didConfigure, FirebaseApp.app() != nil else { return }
        if let user = Auth.auth().currentUser {
            account = .signedIn(uid: user.uid, email: user.email, isAnonymous: user.isAnonymous)
        } else {
            account = .signedOut
        }
    }

    // MARK: Auth

    func signIn(email: String, password: String) async throws {
        try await requireConfigured()
        do {
            _ = try await Auth.auth().signIn(withEmail: email.trimmed, password: password)
        } catch { throw Self.authError(error) }
        refreshAccount()
    }

    func signUp(email: String, password: String) async throws {
        try await requireConfigured()
        do {
            _ = try await Auth.auth().createUser(withEmail: email.trimmed, password: password)
        } catch { throw Self.authError(error) }
        refreshAccount()
    }

    func signInAnonymously() async throws {
        try await requireConfigured()
        do {
            _ = try await Auth.auth().signInAnonymously()
        } catch { throw Self.authError(error) }
        refreshAccount()
    }

    func signOut() {
        guard didConfigure, FirebaseApp.app() != nil else { return }
        try? Auth.auth().signOut()
        refreshAccount()
    }

    /// Xoá tài khoản & dữ liệu đám mây (bắt buộc theo Apple Guideline 5.1.1(v)).
    func deleteAccount() async throws {
        try await requireConfigured()
        if let fns = functions() {
            _ = try? await fns.httpsCallable("deleteAccount").call()
        }
        if let user = Auth.auth().currentUser {
            do {
                try await user.delete()
            } catch {
                // Nếu Firebase Auth yêu cầu đăng nhập lại gần đây, vẫn thử signOut sau khi server đã dọn dữ liệu.
                let ns = error as NSError
                if AuthErrorCode(rawValue: ns.code) != .userNotFound {
                    throw Self.authError(error)
                }
            }
        }
        try? Auth.auth().signOut()
        refreshAccount()
    }

    // MARK: SDK accessors (chỉ khi đã configure)

    func firestore() -> Firestore? {
        isConfigured ? Firestore.firestore() : nil
    }

    /// Cloud Functions luôn ở region asia-southeast1 (khớp functions/index.js).
    func functions() -> Functions? {
        isConfigured ? Functions.functions(region: "asia-southeast1") : nil
    }

    func remoteConfig() -> RemoteConfig? {
        isConfigured ? RemoteConfig.remoteConfig() : nil
    }

    /// Buộc token mới trước khi retry callable bị App Check từ chối.
    func refreshCredentials() async throws {
        guard isConfigured else { throw CloudSyncError.notConfigured }
        if let user = Auth.auth().currentUser { _ = try await user.getIDToken(forcingRefresh: true) }
        _ = try await AppCheck.appCheck().token(forcingRefresh: true)
    }

    private func requireConfigured() async throws {
        guard isConfigured else { throw CloudSyncError.notConfigured }
    }

    // MARK: Lỗi dễ hiểu

    static func authError(_ error: Error) -> Error {
        let ns = error as NSError
        guard ns.domain == AuthErrorDomain else { return CloudSyncError.auth(ns.localizedDescription) }
        let code = AuthErrorCode(rawValue: ns.code)
        let message: String
        switch code {
        case .invalidEmail: message = "Email chưa đúng định dạng."
        case .wrongPassword, .userNotFound: message = "Email hoặc mật khẩu chưa đúng."
        case .emailAlreadyInUse: message = "Email này đã có tài khoản. Hãy đăng nhập nhé!"
        case .weakPassword: message = "Mật khẩu cần ít nhất 6 ký tự."
        case .networkError: message = "Không có mạng. Kiểm tra kết nối rồi thử lại."
        case .tooManyRequests: message = "Thử lại quá nhiều. Đợi một lát rồi thử nhé!"
        default: message = ns.localizedDescription
        }
        return CloudSyncError.auth(message)
    }

    // MARK: Remote Config defaults — khớp remoteconfig.template.json

    static let remoteConfigDefaults: [String: NSObject] = [
        "ai_enabled": true as NSNumber,
        "ai_guest_daily_limit": 10 as NSNumber,
        "ai_free_daily_limit": 10 as NSNumber,
        "ai_premium_daily_credits": 60 as NSNumber,
        "ai_global_daily_credits": 500 as NSNumber,
        "ai_max_history_messages": 12 as NSNumber,
        "ai_max_input_chars": 1500 as NSNumber,
        "ai_max_output_tokens": 600 as NSNumber,
        "ai_models_json": FirebaseManager.defaultModelsJson as NSString,
        "early_access_open": true as NSNumber,
        "ai_early_access_days": 60 as NSNumber,
        "ai_early_daily_credits": 15 as NSNumber,
        "ai_schedule_enabled": true as NSNumber,
        "ai_schedule_guest_enabled": false as NSNumber,
        "ai_schedule_model": "google/gemini-2.5-flash" as NSString,
        "ai_schedule_parse_cost": 1 as NSNumber,
        "ai_schedule_advise_cost": 2 as NSNumber,
        "ai_schedule_log_cost": 1 as NSNumber,
        "ai_schedule_image_cost": 3 as NSNumber,
        "ai_schedule_vision_model": "google/gemini-2.5-flash-lite" as NSString,
        "ai_schedule_image_tiers": "none" as NSString,
        "ai_schedule_free_daily_parses": 3 as NSNumber,
    ]

    /// Bản copy của ai_models_json trong remoteconfig.template.json (mặc định khi Remote Config chưa publish).
    static let defaultModelsJson = """
    [{"id":"openrouter/free","label":"Miễn phí","description":"Tự chọn model miễn phí đang sẵn sàng","creditCost":1,"dailyLimit":10,"premiumOnly":false},\
    {"id":"google/gemini-2.5-flash-lite","label":"Nhanh","description":"Nhanh, phù hợp câu hỏi ngắn","creditCost":1,"dailyLimit":60,"premiumOnly":true},\
    {"id":"openai/gpt-5-mini","label":"Thông minh","description":"Giải thích bài tập cần suy luận","creditCost":3,"dailyLimit":20,"premiumOnly":true},\
    {"id":"google/gemini-3.6-flash","label":"Chuyên sâu","description":"Dành cho câu hỏi khó","creditCost":10,"dailyLimit":6,"premiumOnly":true}]
    """
}

private extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
