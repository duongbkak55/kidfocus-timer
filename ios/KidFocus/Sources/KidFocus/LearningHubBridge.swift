import AVFoundation
import Foundation
import KidFocusCore
import Observation
import OSLog
import WebKit

/// Host WKWebView cho Learning Hub.
///
/// Chính sách an toàn tương tự Android (ui/screens/LearningScreens.kt):
/// - chỉ nạp nội dung local từ bundle (folder `www` = shared/learning/www), không cần mạng;
/// - chặn mọi điều hướng ra ngoài thư mục nội dung (kể cả link http/https);
/// - bridge dùng đúng tên message như Android: `window.KidFocusNative.postMessage(...)` và
///   `window.KidFocusHost.applyConfig(...)` / `window.KidFocusHost.handleBack()`.
///
/// Parse message thuần nằm ở KidFocusCore (`LearningBridgeCodec`) kèm test.
@MainActor
@Observable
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

    var onReady: () -> Void = {}
    var onScreenChanged: (String) -> Void = { _ in }
    var onResult: (LearningResult) -> Void = { _ in }
    var onAgeBandChanged: (String) -> Void = { _ in }
    var onOpenInterview: () -> Void = {}
    var onTuduyStoreChanged: (String) -> Void = { _ in }

    // MARK: - Trạng thái UI quan sát được (Observable)

    /// Màn hiện tại trong web (web báo qua `screenChanged`), mặc định "home".
    var currentScreenId = "home"
    /// true cho tới khi trang load xong lần đầu (dùng cho màn hình chờ).
    var isLoading = true
    /// Hiện sheet placeholder "Sắp có" khi web yêu cầu mở phỏng vấn (port thật ở I6).
    var interviewComingSoon = false
    /// Hiện thông báo ngắn khi một link bị chặn điều hướng.
    var showBlockedLinkNotice = false

    @ObservationIgnored private let logger = Logger(subsystem: "com.kidfocusstudio.timer", category: "LearningHub")
    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()
    @ObservationIgnored private var webView: WKWebView?
    @ObservationIgnored private var allowedDirectory: URL?
    @ObservationIgnored private var ready = false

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

        // Nạp nội dung local: bundle folder reference "www" (shared/learning/www) với ?embedded=1 như Android.
        if let www = Bundle.main.resourceURL?.appendingPathComponent("www") {
            let indexFile = www.appendingPathComponent("index.html")
            if FileManager.default.fileExists(atPath: indexFile.path) {
                var comps = URLComponents(url: indexFile, resolvingAgainstBaseURL: false)
                comps?.queryItems = [URLQueryItem(name: "embedded", value: "1")]
                let targetURL = comps?.url ?? indexFile
                allowedDirectory = www
                webView.loadFileURL(targetURL, allowingReadAccessTo: www)
            } else {
                logger.error("thiếu www/index.html trong bundle — Learning Hub không nạp được")
            }
        } else {
            logger.error("thiếu www/index.html trong bundle — Learning Hub không nạp được")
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
        // `onStoreChanged` của web nhận object, postMessage tự stringify cả message.
        let cloudScript = config.signedIn
            ? "if(window.TuDuyUI){window.TuDuyUI.setCloudMode(function(store){window.KidFocusNative.postMessage(JSON.stringify({type:'tuduyStoreChanged',payload:store}));});}"
            : "if(window.TuDuyUI){window.TuDuyUI.useLocalStore();}"
        webView.evaluateJavaScript(cloudScript)
    }

    /// Đẩy lại dữ liệu Tuduy đã lưu (JSON object) xuống web UI.
    func applyTuduyStore(_ rawJson: String) {
        guard let webView, !rawJson.isEmpty else { return }
        webView.evaluateJavaScript("if(window.TuDuyUI){window.TuDuyUI.applyStore(\(rawJson));}")
    }

    /// Back dự đoán được theo màn hình hiện tại (giống `handleBack` của Android):
    /// gọi `window.KidFocusHost.handleBack()` rồi báo kết quả về cho bên gọi —
    /// chỉ khi web trả 'home' thì native mới được rời màn.
    func requestBack(completion: @escaping (LearningBackReply) -> Void) {
        guard let webView else { completion(.home); return }
        webView.evaluateJavaScript(
            "window.KidFocusHost ? window.KidFocusHost.handleBack() : 'home'"
        ) { result, error in
            if let error {
                self.logger.error("handleBack lỗi: \(error.localizedDescription, privacy: .public)")
            }
            completion(LearningBridgeCodec.backReply(fromEvaluateResult: result))
        }
    }

    // MARK: - Web → native

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        // Chỉ nhận message từ trang chính (không nhận từ iframe) — như bản Android.
        guard message.frameInfo.isMainFrame, let body = message.body as? String else { return }
        handleMessage(body)
    }

    private func handleMessage(_ body: String) {
        guard let message = LearningBridgeCodec.parse(body) else {
            logger.debug("bỏ qua message không hợp lệ: \(body.prefix(120), privacy: .public)")
            return
        }
        logger.info("web → native: \(message.typeName, privacy: .public)")
        #if DEBUG
        // Chỉ ở DEBUG: ghi ra stderr (unbuffered) để `simctl launch --console` đọc được ngay
        // khi smoke test — không lọt vào bản Release.
        FileHandle.standardError.write(Data("[LearningHubBridge] web → native: \(message.typeName)\n".utf8))
        #endif
        switch message {
        case .ready:
            ready = true
            // Trang đã chạy JS và báo ready: bỏ lớp "đang tải" kể cả khi didFinish đến muộn.
            isLoading = false
            applyConfig()
            onReady()
        case .screenChanged(let screenId):
            currentScreenId = screenId
            onScreenChanged(screenId)
        case .openInterview:
            interviewComingSoon = true
            onOpenInterview()
        case .profileChanged(let rawAgeBand):
            let ageBand = AgeBand.normalize(rawAgeBand)
            config = LearningNativeConfig(
                ageBand: ageBand,
                soundEnabled: config.soundEnabled,
                premium: config.premium,
                signedIn: config.signedIn,
                profileId: config.profileId,
                locale: config.locale
            )
            onAgeBandChanged(ageBand)
        case .tuduyStoreChanged(let rawPayload):
            // Giới hạn như Android (131_072 đơn vị UTF-16 của payload).
            if rawPayload.utf16.count <= LearningBridgeCodec.maxTuduyPayloadLength {
                onTuduyStoreChanged(rawPayload)
            }
        case .learningResult(let result):
            onResult(result)
        case .speak(let request):
            speak(request)
        case .stopSpeech:
            synthesizer.stopSpeaking(at: .immediate)
        case .installVoice:
            // Android mở VoiceInstaller; iOS không có API tương đương — mở Cài đặt để phụ huynh
            // tự thêm giọng đọc tiếng Việt (Spoken Content).
            if let url = URL(string: UIApplication.openSettingsURLString) {
                UIApplication.shared.open(url)
            }
        }
    }

    // MARK: - TTS (AVSpeechSynthesizer thay cho android.speech.tts)

    private func speak(_ request: SpeechRequest) {
        guard !request.text.isEmpty else { return }
        let utterance = AVSpeechUtterance(string: request.text)
        utterance.voice = AVSpeechSynthesisVoice(language: request.languageTag)
            ?? (request.fallbackText != nil ? AVSpeechSynthesisVoice(language: request.fallbackLanguageTag) : nil)
        utterance.rate = request.rate
        utterance.pitchMultiplier = request.pitch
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
            // Mọi link http/https/scheme khác đều bị cancel — không mở trong webview.
            allowed = url.isFileURL
                && url.standardizedFileURL.path.hasPrefix(allowedDirectory.standardizedFileURL.path + "/")
                && navigationAction.targetFrame?.isMainFrame == true
        } else {
            allowed = false
        }
        if !allowed {
            logger.info(
                "chặn điều hướng ra ngoài: \(url?.absoluteString ?? "nil", privacy: .public)"
            )
            if navigationAction.navigationType == .linkActivated {
                showBlockedLinkNotice = true
                Task {
                    try? await Task.sleep(nanoseconds: 2_500_000_000)
                    showBlockedLinkNotice = false
                }
            }
        }
        decisionHandler(allowed ? .allow : .cancel)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        isLoading = false
        // Trang vừa tải xong: nếu đã báo ready thì áp lại cấu hình native.
        if ready {
            applyConfig()
        }
        #if DEBUG
        // Tự kiểm tra bridge chỉ ở DEBUG — không để lọt vào Release.
        webView.evaluateJavaScript(
            "JSON.stringify({host:typeof window.KidFocusHost,native:typeof window.KidFocusNative,tuduy:typeof window.TuDuyUI})"
        ) { result, _ in
            self.logger.debug("bridge self-check: \(String(describing: result), privacy: .public)")
        }
        #endif
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        logger.error("load trang thất bại: \(error.localizedDescription, privacy: .public)")
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        logger.error("load trang bị huỷ: \(error.localizedDescription, privacy: .public)")
    }
}
