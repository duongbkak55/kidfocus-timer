import SwiftUI
import WebKit

/// Màn Learning Hub: host WKWebView nạp `shared/learning/www` (đóng gói thành folder `www`
/// trong bundle, xem project.yml). Nội dung chỉ chạy local, điều hướng ra ngoài bị chặn.
struct LearningHubView: View {
    @State private var bridge = LearningHubBridge()

    var body: some View {
        WebViewRepresentable(bridge: bridge)
            .ignoresSafeArea()
            .navigationTitle(String(localized: "learning.hub.title"))
    }
}

private struct WebViewRepresentable: UIViewRepresentable {
    let bridge: LearningHubBridge

    func makeUIView(context: Context) -> WKWebView {
        bridge.makeWebView()
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
