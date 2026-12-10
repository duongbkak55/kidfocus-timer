import AVFoundation
import Foundation
import KidFocusCore
import WebKit

/// Các loại message từ trang web gửi lên native — cùng tên với Android
/// (`window.KidFocusNative.postMessage`), xem docs/LEARNING_HUB.md.
enum LearningMessageType: String {
    case ready
    case screenChanged
    case openInterview
    case profileChanged
    case tuduyStoreChanged
    case learningResult
    case speak
    case stopSpeech
    case installVoice
}

/// Kết quả một lượt học từ Learning Hub (message `learningResult`).
struct LearningResult {
    var gameId: String
    var ageBand: String
    var score: Int?
    var totalQuestions: Int?
    var durationMillis: Int64
    var completed: Bool
}

/// Host WKWebView cho Learning Hub.
///
/// Chính sách an toàn tương tự Android (ui/screens/LearningScreens.kt):
/// - chỉ nạp nội dung local từ bundle (folder `www` = shared/learning/www), không cần mạng;
/// - chặn mọi điều hướng ra ngoài thư mục nội dung;
/// - bridge dùng đúng tên message như Android: `window.KidFocusNative.postMessage(...)` và
///   `window.KidFocusHost.applyConfig(...)` / `window.KidFocusHost.handleBack()`.
@MainActor
final class LearningHubBridge: NSObject {

    // MARK: - Cấu hình có thể thay đổi ở runtime

    var config = LearningNativeConfig(
        ageBand: AgeBand.defaultId,
        soundEnabled: true,
        premium: false,
        signedIn: false,
        profileId: "default",
        locale: Locale.current.language.languageCode?.identifier ?? "vi"
    )

    // MARK: - Callback cho phần native bên ngoài (timer, đồng bộ cloud… ở các giai đoạn sau)

    var onScreenChanged: (String) -> Void = { _ in }
    var onResult: (LearningResult) -> Void = { _ in }
    var onAgeBandChanged: (String) -> Void = { _ in }
    var onOpenInterview: () -> Void = {}
    var onTuduyStoreChanged: (String) -> Void = { _ in }

    private let synthesizer = AVSpeechSynthesizer()
    private var webView: WKWebView?
    private var allowedDirectory: URL?
    private var ready = false

    // MARK: - Khởi tạo WKWebView

    func makeWebView() -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        // WKWebView không có "content access" như Android; mặc định file URL đọc được
        // cả thư mục được cho phép qua loadFileURL(allowingReadAccessTo:).

        // Shim để trang web dùng đúng tên window.KidFocusNative như trên Android
        // (WebMessageListener của Android tự bơm object này; WKScriptMessageHandler thì bơm
        // window.webkit.messageHandlers.<name>).
        let shim = WKUserScript(
            source: "window.KidFocusNative = window.webkit.messageHandlers.KidFocusNative;",
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        )
        configuration.userContentController.addUserScript(shim)
        configuration.userContentController.add(self, name: "KidFocusNative")

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = self
        webView.allowsBackForwardNavigationGestures = false
        self.webView = webView

        // Nạp nội dung local: bundle folder reference "www" (shared/learning/www).
        if let www = Bundle.main.resourceURL?.appendingPathComponent("www"),
           let index = URL(string: "index.html", relativeTo: www),
           FileManager.default.fileExists(atPath: index.path) {
            allowedDirectory = www
            webView.loadFileURL(index, allowingReadAccessTo: www)
        }
        return webView
    }

    // MARK: - Native → web

    /// Gửi cấu hình xuống trang (giống `applyLearningConfig` của Android).
    func applyConfig() {
        guard let webView, let json = try? config.jsonString() else { return }
        webView.evaluateJavaScript(
            "if(window.KidFocusHost){window.KidFocusHost.applyConfig(\(json));}"
        )
        // Chế độ lưu trữ cloud cho tuduy chỉ bật khi đã đăng nhập (giống Android).
        let cloudScript = config.signedIn
            ? "if(window.TuDuyUI){window.TuDuyUI.setCloudMode(function(store){window.KidFocusNative.postMessage(JSON.stringify({type:'tuduyStoreChanged',payload:JSON.parse(store)}));});}"
            : "if(window.TuDuyUI){window.TuDuyUI.useLocalStore();}"
        webView.evaluateJavaScript(cloudScript)
    }

    /// Back dự đoán được theo màn hình hiện tại (giống handleBack của Android).
    func handleBack() {
        webView?.evaluateJavaScript(
            "window.KidFocusHost ? window.KidFocusHost.handleBack() : 'home'"
        )
    }

    // MARK: - Web → native

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        // Chỉ nhận message từ trang chính (không nhận từ iframe).
        guard message.frameInfo.isMainFrame, let body = message.body as? String else { return }
        handleMessage(body)
    }

    private func handleMessage(_ body: String) {
        guard let data = body.data(using: .utf8),
              let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let typeRaw = root["type"] as? String,
              let type = LearningMessageType(rawValue: typeRaw) else {
            return
        }
        let payload = root["payload"] as? [String: Any] ?? [:]
        switch type {
        case .ready:
            ready = true
            applyConfig()
        case .screenChanged:
            onScreenChanged((payload["screenId"] as? String ?? "home").prefix(48).description)
        case .openInterview:
            onOpenInterview()
        case .profileChanged:
            let ageBand = AgeBand.normalize(payload["ageBand"] as? String)
            config = LearningNativeConfig(
                ageBand: ageBand,
                soundEnabled: config.soundEnabled,
                premium: config.premium,
                signedIn: config.signedIn,
                profileId: config.profileId,
                locale: config.locale
            )
            onAgeBandChanged(ageBand)
        case .tuduyStoreChanged:
            if body.count <= 131_072 {
                onTuduyStoreChanged(body)
            }
        case .learningResult:
            onResult(LearningResult(
                gameId: payload["gameId"] as? String ?? "unknown",
                ageBand: payload["ageBand"] as? String ?? AgeBand.defaultId,
                score: (payload["score"] as? NSNumber)?.intValue,
                totalQuestions: (payload["totalQuestions"] as? NSNumber)?.intValue,
                durationMillis: (payload["durationMillis"] as? NSNumber)?.int64Value ?? 0,
                completed: payload["completed"] as? Bool ?? true
            ))
        case .speak:
            speak(
                text: payload["text"] as? String ?? "",
                languageTag: payload["lang"] as? String ?? "vi-VN",
                fallbackText: (payload["fallbackText"] as? String).flatMap {
                    $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0
                },
                fallbackLanguageTag: payload["fallbackLang"] as? String ?? "en-US",
                rate: Float((payload["rate"] as? NSNumber)?.doubleValue ?? 0.85),
                pitch: Float((payload["pitch"] as? NSNumber)?.doubleValue ?? 1.2)
            )
        case .stopSpeech:
            synthesizer.stopSpeaking(at: .immediate)
        case .installVoice:
            // Android mở VoiceInstaller; iOS không có API tương đương — mở Cài đặt > Spoken Content.
            if let url = URL(string: UIApplication.openSettingsURLString) {
                UIApplication.shared.open(url)
            }
        }
    }

    // MARK: - TTS (AVSpeechSynthesizer thay cho android.speech.tts)

    private func speak(
        text: String,
        languageTag: String,
        fallbackText: String?,
        fallbackLanguageTag: String,
        rate: Float,
        pitch: Float
    ) {
        guard !text.isEmpty else { return }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: languageTag)
            ?? (fallbackText != nil ? AVSpeechSynthesisVoice(language: fallbackLanguageTag) : nil)
        utterance.rate = rate
        utterance.pitchMultiplier = pitch
        synthesizer.speak(utterance)
    }
}

// MARK: - WKScriptMessageHandler & WKNavigationDelegate: chỉ cho phép nội dung local

@MainActor
extension LearningHubBridge: WKScriptMessageHandler, WKNavigationDelegate {
    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
    ) {
        let url = navigationAction.request.url
        let allowed: Bool
        if let url, let allowedDirectory {
            // Chỉ cho phép file URL nằm trong thư mục www của bundle (chuẩn hoá để chặn "..").
            allowed = url.isFileURL
                && url.standardizedFileURL.path.hasPrefix(allowedDirectory.standardizedFileURL.path + "/")
                && navigationAction.targetFrame?.isMainFrame == true
        } else {
            allowed = false
        }
        decisionHandler(allowed ? .allow : .cancel)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        // Trang vừa tải xong: nếu đã báo ready thì áp lại cấu hình native.
        if ready {
            applyConfig()
        }
    }
}
