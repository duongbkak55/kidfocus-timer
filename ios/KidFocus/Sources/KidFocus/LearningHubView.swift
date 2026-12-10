import SwiftUI
import WebKit

/// Màn Learning Hub: host WKWebView nạp `shared/learning/www` (đóng gói thành folder `www`
/// trong bundle, xem project.yml). Nội dung chỉ chạy local, điều hướng ra ngoài bị chặn.
struct LearningHubView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var bridge = LearningHubBridge()

    var body: some View {
        ZStack {
            WebViewRepresentable(bridge: bridge)
                .ignoresSafeArea()

            if bridge.isLoading {
                VStack(spacing: 12) {
                    ProgressView()
                    Text("learning.hub.loading")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            if bridge.showBlockedLinkNotice {
                VStack {
                    Text("learning.hub.blockedNavigation")
                        .font(.footnote)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(.ultraThinMaterial, in: Capsule())
                        .padding(.top, 8)
                    Spacer()
                }
            }
        }
        .navigationTitle(String(localized: "learning.hub.title"))
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button {
                    // Back native: hỏi web trước, chỉ rời màn khi web trả 'home'
                    // (giống BackHandler của Android).
                    bridge.requestBack { reply in
                        if case .home = reply {
                            dismiss()
                        }
                    }
                } label: {
                    Label(String(localized: "nav.back"), systemImage: "chevron.left")
                }
            }
        }
        .sheet(isPresented: $bridge.interviewComingSoon) {
            InterviewComingSoonView()
        }
    }
}

/// Placeholder cho màn luyện phỏng vấn: ở iOS I2 mới hiện "Sắp có", port thật ở I6.
private struct InterviewComingSoonView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Image(systemName: "mic.circle")
                    .font(.system(size: 56))
                    .foregroundStyle(.tint)
                Text("interview.comingSoon.title")
                    .font(.title2.bold())
                Text("interview.comingSoon.body")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 24)
                Spacer()
            }
            .padding(.top, 32)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "common.close")) { dismiss() }
                }
            }
        }
    }
}

private struct WebViewRepresentable: UIViewRepresentable {
    let bridge: LearningHubBridge

    func makeUIView(context: Context) -> WKWebView {
        bridge.makeWebView()
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
