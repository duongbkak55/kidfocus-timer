import SwiftUI
import WebKit

/// Màn Learning Hub: host WKWebView nạp `shared/learning/www` (đóng gói thành folder `www`
/// trong bundle, xem project.yml). Nội dung chỉ chạy local, điều hướng ra ngoài bị chặn.
/// `openInterview` từ web mở màn luyện phỏng vấn native thật (InterviewPracticeView, I6 offline).
struct LearningHubView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var bridge = LearningHubBridge()
    let store: AppStore?
    var onOpenInterview: (() -> Void)?

    init(store: AppStore? = nil, onOpenInterview: (() -> Void)? = nil) {
        self.store = store
        self.onOpenInterview = onOpenInterview
    }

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
        .onAppear {
            // Web yêu cầu mở phỏng vấn: nếu có callback ngoài (tab Hub) thì mở sheet của RootView;
            // ngược lại dùng sheet trong với InterviewPracticeView.
            bridge.onOpenInterview = {
                if let onOpenInterview {
                    bridge.interviewComingSoon = false
                    onOpenInterview()
                }
            }
        }
        .sheet(isPresented: $bridge.interviewComingSoon) {
            if let store {
                InterviewPracticeView(store: store)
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
