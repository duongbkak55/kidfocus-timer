import SwiftUI

/// Điểm vào ứng dụng iOS. Giai đoạn I1 mới chỉ có màn Learning Hub
/// (WKWebView nạp nội dung local từ shared/learning/www) — xem docs/IOS_PORT_PLAN.md.
@main
struct KidFocusApp: App {
    var body: some Scene {
        WindowGroup {
            LearningHubView()
        }
    }
}
