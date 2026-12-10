import SwiftUI

/// Điểm vào ứng dụng iOS. Giai đoạn I2 mới có màn home native tối thiểu và màn Learning Hub
/// (WKWebView nạp nội dung local từ shared/learning/www) — xem docs/IOS_PORT_PLAN.md.
@main
struct KidFocusApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}

/// Root điều hướng: home native (placeholder) → Learning Hub. Các màn khác (timer, lịch…)
/// được thêm ở I3+.
private struct RootView: View {
    // Hook chỉ dùng cho smoke test ở DEBUG (mở thẳng Learning Hub không cần tap);
    // Release luôn bắt đầu từ home.
    @State private var showLearningHub: Bool = {
        #if DEBUG
        return CommandLine.arguments.contains("--smoke-open-hub")
        #else
        return false
        #endif
    }()

    var body: some View {
        NavigationStack {
            HomeView(onOpenLearningHub: { showLearningHub = true })
                .navigationDestination(isPresented: $showLearningHub) {
                    LearningHubView()
                }
        }
    }
}

/// Màn home native tối thiểu ở I2 (timer/lịch/schedule thêm ở I3+).
private struct HomeView: View {
    var onOpenLearningHub: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "star.circle.fill")
                .font(.system(size: 64))
                .foregroundStyle(.tint)
            Text("home.title")
                .font(.largeTitle.bold())
            Text("home.hint")
                .foregroundStyle(.secondary)
            Button(action: onOpenLearningHub) {
                Label(String(localized: "home.openHub"), systemImage: "books.vertical")
                    .font(.headline)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.borderedProminent)
            Spacer()
        }
        .padding(.top, 48)
    }
}
