// AiChatView — màn chat với "Cú học" (I6): gọi callable aiChat (asia-southeast1), hiển thị
// quota hôm nay, xử lý các trạng thái offline / chưa cấu hình / hết quota / cần premium.
// Nút mở Premium đi qua cổng phụ huynh (Kids Category).

import SwiftUI

@MainActor
struct AiChatView: View {
    @Bindable var store: AppStore
    @Bindable var ai: AiChatService
    @Bindable var firebase: FirebaseManager
    @Bindable var revenueCat: RevenueCatService
    @State private var draft = ""
    @State private var showPaywall = false
    @State private var gateBeforePaywall = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                quotaBar
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 10) {
                            ForEach(ai.messages) { turn in
                                bubble(turn)
                                    .id(turn.id)
                            }
                            if ai.isLoading {
                                HStack {
                                    ProgressView()
                                    Text("aichat.thinking").font(.footnote).foregroundStyle(.secondary)
                                }
                                .padding(.leading, 8)
                            }
                        }
                        .padding()
                    }
                    .onChange(of: ai.messages.count) { _, _ in
                        if let last = ai.messages.last?.id { proxy.scrollTo(last, anchor: .bottom) }
                    }
                }
                if let error = ai.errorMessage {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .padding(.horizontal)
                }
                inputBar
            }
            .navigationTitle(String(localized: "aichat.title"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "common.close")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        gateBeforePaywall = true
                    } label: {
                        Label(String(localized: "premium.open"), systemImage: "star.fill")
                    }
                }
            }
            .task {
                await ai.refreshConfig(firebase: firebase, revenueCat: revenueCat)
            }
            .sheet(isPresented: $showPaywall) {
                PaywallView(store: store, revenueCat: revenueCat)
            }
            .fullScreenCover(isPresented: $gateBeforePaywall) {
                // Paywall từ AI chat phải qua parental gate khi bé đã đặt PIN
                GatedPaywallOpener(store: store, revenueCat: revenueCat) {
                    gateBeforePaywall = false
                    showPaywall = true
                }
            }
        }
    }

    private func bubble(_ turn: AiChatService.ChatTurn) -> some View {
        HStack {
            if turn.isUser { Spacer() }
            Text(turn.text)
                .padding(10)
                .background(turn.isUser ? Color.accentColor : Color.gray.opacity(0.15),
                            in: RoundedRectangle(cornerRadius: 14))
                .foregroundStyle(turn.isUser ? .white : .primary)
            if !turn.isUser { Spacer() }
        }
    }

    private var quotaBar: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let notice = ai.noticeMessage {
                Text(notice).font(.footnote).foregroundStyle(.secondary)
            }
            if let usage = ai.usage {
                HStack(spacing: 12) {
                    Label("\(usage.remainingQuestions)", systemImage: "questionmark.circle")
                    Label("\(usage.remainingCredits) ★", systemImage: "star.circle")
                    if usage.premium {
                        Text("premium.active").font(.caption.bold()).foregroundStyle(.green)
                    } else {
                        Text("aichat.freeTier").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            if !ai.models.isEmpty {
                Picker(String(localized: "aichat.model"), selection: Binding(
                    get: { ai.selectedModelId },
                    set: { ai.selectModel($0) }
                )) {
                    ForEach(ai.models) { model in
                        let lock = model.premiumOnly && !ai.premium ? " 🔒" : ""
                        Text("\(model.label)\(lock)").tag(model.id)
                    }
                }
                .pickerStyle(.menu)
                .font(.caption)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 6)
        .background(.ultraThinMaterial)
    }

    private var inputBar: some View {
        HStack(spacing: 8) {
            TextField(String(localized: "aichat.placeholder"), text: $draft, axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .lineLimit(1...4)
            Button {
                let text = draft
                draft = ""
                Task { await ai.send(text, firebase: firebase) }
            } label: {
                Image(systemName: "paperplane.fill")
            }
            .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || ai.isLoading || !ai.aiEnabled)
        }
        .padding()
    }
}

/// Mở gate PIN (nếu có) rồi gọi onUnlocked — dùng cho paywall từ AI chat.
@MainActor
private struct GatedPaywallOpener: View {
    @Bindable var store: AppStore
    @Bindable var revenueCat: RevenueCatService
    var onUnlocked: () -> Void
    @State private var showPin = false

    var body: some View {
        Color.clear
            .onAppear {
                if store.hasPin && !store.parentUnlocked {
                    showPin = true
                } else {
                    onUnlocked()
                }
            }
            .fullScreenCover(isPresented: $showPin) {
                PinEntryView(store: store, mode: .unlock) {
                    store.parentUnlocked = true
                    onUnlocked()
                }
            }
    }
}
