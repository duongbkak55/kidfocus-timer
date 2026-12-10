// LearningTabView — tab Learning Hub: nút mở Interview native + nút chat AI "Cú học"
// (I6, qua cổng phụ huynh nếu bé đã đặt PIN) + host WKWebView full màn hình.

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
            VStack(spacing: 20) {
                Image(systemName: "books.vertical.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(.tint)
                Text("learning.hub.title")
                    .font(.title.bold())
                Text("hub.hint")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
                Button {
                    showHub = true
                } label: {
                    Label(String(localized: "home.openHub"), systemImage: "arrow.up.right.square")
                        .font(.headline)
                        .frame(maxWidth: 280)
                        .padding()
                        .background(.tint, in: RoundedRectangle(cornerRadius: 12))
                        .foregroundStyle(.white)
                }
                Button {
                    showInterview = true
                } label: {
                    Label(String(localized: "interview.open"), systemImage: "mic.circle")
                        .font(.headline)
                        .frame(maxWidth: 280)
                        .padding()
                        .background(.purple.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))
                }
                Button {
                    // Chat AI là tính năng của phụ huynh/bé — khoá bằng PIN nếu đã đặt
                    if store.hasPin && !store.parentUnlocked {
                        showPinForAi = true
                    } else {
                        showAiChat = true
                    }
                } label: {
                    Label(String(localized: "aichat.open"), systemImage: "bubble.left.and.bubble.right.fill")
                        .font(.headline)
                        .frame(maxWidth: 280)
                        .padding()
                        .background(.cyan.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))
                }
                Spacer()
            }
            .padding(.top, 48)
            .navigationTitle(String(localized: "tab.hub"))
            .navigationDestination(isPresented: $showHub) {
                LearningHubView(store: store, onOpenInterview: { showInterview = true })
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
}
