import KidFocusCore
import SwiftUI
import WebKit

/// Màn Learning Hub: host WKWebView nạp `shared/learning/www` (đóng gói thành folder `www`
/// trong bundle, xem project.yml). Nội dung chỉ chạy local, điều hướng ra ngoài bị chặn.
/// Đồng bộ `LearningNativeConfig` (nhóm tuổi, âm thanh, premium, đăng nhập, hồ sơ bé)
/// và callback `onAgeBandChanged` / `onResult` / `onTuduyStoreChanged` khớp Android.
struct LearningHubView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var bridge = LearningHubBridge()
    let store: AppStore?
    let firebase: FirebaseManager?
    let revenueCat: RevenueCatService?
    var onOpenInterview: (() -> Void)?

    init(
        store: AppStore? = nil,
        firebase: FirebaseManager? = nil,
        revenueCat: RevenueCatService? = nil,
        onOpenInterview: (() -> Void)? = nil
    ) {
        self.store = store
        self.firebase = firebase
        self.revenueCat = revenueCat
        self.onOpenInterview = onOpenInterview
    }

    private var activeProfileId: String {
        store?.activeProfileId ?? TimerSettings.defaultChildProfileId
    }

    private var activeAgeBand: String {
        AgeBand.normalize(store?.activeProfile?.ageBand ?? store?.settings.learningAgeBand ?? AgeBand.defaultId)
    }

    private var soundEnabled: Bool {
        store?.settings.soundEnabled ?? true
    }

    private var isPremium: Bool {
        revenueCat?.premium ?? false
    }

    private var isSignedIn: Bool {
        firebase?.currentUID != nil
    }

    private var currentConfig: LearningNativeConfig {
        LearningNativeConfig(
            ageBand: activeAgeBand,
            soundEnabled: soundEnabled,
            premium: isPremium,
            signedIn: isSignedIn,
            profileId: activeProfileId,
            locale: Locale.current.language.languageCode?.identifier ?? "vi"
        )
    }

    private var configSyncKey: String {
        "\(activeProfileId)|\(activeAgeBand)|\(soundEnabled)|\(isPremium)|\(isSignedIn)"
    }

    private func syncConfigToBridge() {
        bridge.config = currentConfig
        bridge.applyConfig()
    }

    private func tuduyStorageKey(for profileId: String) -> String {
        "kidfocus.tuduy.store.\(profileId)"
    }

    private func learningResultsKey(for profileId: String) -> String {
        "kidfocus.learning.results.\(profileId)"
    }

    private func recordLearningResult(_ result: LearningResult) {
        let key = learningResultsKey(for: activeProfileId)
        var history = (UserDefaults.standard.array(forKey: key) as? [[String: Any]]) ?? []
        var entry: [String: Any] = [
            "gameId": result.gameId,
            "ageBand": result.ageBand,
            "durationMillis": result.durationMillis,
            "completed": result.completed,
            "timestampMillis": AppStore.nowMillis(),
        ]
        if let score = result.score { entry["score"] = score }
        if let total = result.totalQuestions { entry["totalQuestions"] = total }
        history.append(entry)
        if history.count > 200 {
            history.removeFirst(history.count - 200)
        }
        UserDefaults.standard.set(history, forKey: key)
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
            bridge.config = currentConfig
            bridge.onReady = {
                if isSignedIn,
                   let saved = UserDefaults.standard.string(forKey: tuduyStorageKey(for: activeProfileId)),
                   !saved.isEmpty {
                    bridge.applyTuduyStore(saved)
                }
            }
            bridge.onAgeBandChanged = { newBand in
                guard let store else { return }
                let normalized = AgeBand.normalize(newBand)
                if let profile = store.activeProfile {
                    store.updateProfile(
                        profile.id,
                        name: profile.name,
                        avatarEmoji: profile.avatarEmoji,
                        ageBand: normalized
                    )
                }
                store.updateSettings { $0.learningAgeBand = normalized }
            }
            bridge.onTuduyStoreChanged = { rawPayload in
                UserDefaults.standard.set(rawPayload, forKey: tuduyStorageKey(for: activeProfileId))
            }
            bridge.onResult = { result in
                recordLearningResult(result)
            }
            // Web yêu cầu mở phỏng vấn: nếu có callback ngoài (tab Hub) thì mở sheet của RootView;
            // ngược lại dùng sheet trong với InterviewPracticeView.
            bridge.onOpenInterview = {
                if let onOpenInterview {
                    bridge.interviewComingSoon = false
                    onOpenInterview()
                }
            }
            syncConfigToBridge()
        }
        .onChange(of: configSyncKey) { _, _ in
            syncConfigToBridge()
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
