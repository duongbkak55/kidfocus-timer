// LearningTabView — tab Góc học tập sinh động cho bé: thẻ lớn nhiều màu đồng bộ Android
// (Góc học tập tư duy WKWebView + Luyện phỏng vấn Cú mèo + Trợ lý AI "Cú học").

import SwiftUI

@MainActor
struct LearningTabView: View {
    @Bindable var store: AppStore
    @Binding var showInterview: Bool
    let aiChat: AiChatService
    let firebase: FirebaseManager
    let revenueCat: RevenueCatService
    @State private var showHub = false
    @State private var showAiChat = false
    @State private var showPinForAi = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 14) {
                        OwlMascotView(mood: .happy, size: 78)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("learning.hub.title")
                                .font(.title2.bold())
                                .fixedSize(horizontal: false, vertical: true)
                            Text("hub.hint")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.top, 4)

                    featureCard(
                        icon: "🧩",
                        title: String(localized: "home.openHub"),
                        subtitle: "Trò chơi tư duy, toán vui, logic & ngôn ngữ theo độ tuổi",
                        colors: [Color(red: 0.25, green: 0.56, blue: 0.96), Color(red: 0.16, green: 0.39, blue: 0.86)]
                    ) {
                        showHub = true
                    }

                    featureCard(
                        icon: "🎤",
                        title: String(localized: "interview.open"),
                        subtitle: "100 câu hỏi Việt – Anh cùng bạn Cú mèo, giọng đọc mẫu & thu âm",
                        colors: [Color(red: 0.93, green: 0.25, blue: 0.48), Color(red: 0.80, green: 0.11, blue: 0.38)]
                    ) {
                        showInterview = true
                    }

                    featureCard(
                        icon: "🤖",
                        title: String(localized: "aichat.open"),
                        subtitle: "Hỏi đáp bài tập & tư vấn nuôi dạy con (khoá PIN phụ huynh)",
                        colors: [Color(red: 0.10, green: 0.68, blue: 0.62), Color(red: 0.06, green: 0.50, blue: 0.54)]
                    ) {
                        if store.hasPin && !store.parentUnlocked {
                            showPinForAi = true
                        } else {
                            showAiChat = true
                        }
                    }
                }
                .padding()
            }
            .navigationTitle(String(localized: "tab.hub"))
            .navigationDestination(isPresented: $showHub) {
                LearningHubView(
                    store: store,
                    firebase: firebase,
                    revenueCat: revenueCat,
                    onOpenInterview: { showInterview = true }
                )
            }
            .sheet(isPresented: $showAiChat) {
                AiChatView(store: store, ai: aiChat, firebase: firebase, revenueCat: revenueCat)
            }
            .fullScreenCover(isPresented: $showPinForAi) {
                PinEntryView(store: store, mode: .unlock) {
                    store.parentUnlocked = true
                    showPinForAi = false
                    showAiChat = true
                }
            }
        }
    }

    private func featureCard(
        icon: String,
        title: String,
        subtitle: String,
        colors: [Color],
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Text(icon).font(.system(size: 40))
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.title3.bold())
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.92))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.headline)
                    .foregroundStyle(.white.opacity(0.85))
            }
            .padding(20)
            .frame(maxWidth: .infinity, minHeight: 96, alignment: .leading)
            .background(
                LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing),
                in: RoundedRectangle(cornerRadius: 24)
            )
            .shadow(color: colors.last?.opacity(0.25) ?? .clear, radius: 6, y: 3)
        }
        .buttonStyle(.plain)
    }
}
