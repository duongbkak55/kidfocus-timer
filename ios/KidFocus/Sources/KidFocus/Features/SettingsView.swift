// SettingsView — cài đặt phụ huynh (port ParentSettingsScreen + ThemeScreen):
// parental gate, theme, timer defaults, keep-screen-on, calm mode, PIN (Keychain),
// quản lý hồ sơ bé, hiển thị phiên bản app.

import KidFocusCore
import SwiftUI

@MainActor
struct SettingsView: View {
    @Bindable var store: AppStore
    let notifications: NotificationManager
    let firebase: FirebaseManager
    let cloudSync: CloudSyncService
    let revenueCat: RevenueCatService
    let aiChat: AiChatService

    @State private var showPinSheet = false
    @State private var pinMode: PinEntryView.Mode = .unlock
    @State private var showProfileEditor = false
    @State private var editingProfile: ChildProfileRecord?
    @State private var showAuthSheet = false
    @State private var showPaywall = false
    @State private var showAiChat = false
    @State private var showDeleteConfirm = false
    @State private var isDeletingAccount = false
    @State private var deleteAccountError: String?

    var body: some View {
        NavigationStack {
            Form {
                profileSection
                timerSection
                appearanceSection
                safetySection
                cloudSection
                premiumSection
                aiSection
                aboutSection
            }
            .navigationTitle(String(localized: "tab.settings"))
            .sheet(isPresented: $showPinSheet) {
                NavigationStack {
                    PinEntryView(store: store, mode: pinMode) {
                        if pinMode == .unlock { store.parentUnlocked = true }
                    }
                }
            }
            .sheet(isPresented: $showProfileEditor) {
                if let profile = editingProfile {
                    NavigationStack {
                        ProfileEditorView(store: store, profileId: profile.id)
                    }
                }
            }
            .sheet(isPresented: $showAuthSheet) {
                AuthSheet(firebase: firebase)
            }
            .sheet(isPresented: $showPaywall) {
                PaywallView(store: store, revenueCat: revenueCat)
            }
            .sheet(isPresented: $showAiChat) {
                AiChatView(store: store, ai: aiChat, firebase: firebase, revenueCat: revenueCat)
            }
        }
    }

    // MARK: Hồ sơ bé

    private var profileSection: some View {
        Section(String(localized: "settings.profiles")) {
            ForEach(store.profiles.filter { !$0.archived }) { profile in
                HStack {
                    Text(profile.avatarEmoji)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(profile.name).font(.subheadline.bold())
                        Text(AgeBand.fromId(profile.ageBand)?.label ?? profile.ageBand)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if profile.id == store.settings.activeChildProfileId {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    store.setActiveProfile(profile.id)
                }
                .swipeActions {
                    Button {
                        editingProfile = profile
                        showProfileEditor = true
                    } label: {
                        Label(String(localized: "common.edit"), systemImage: "pencil")
                    }
                    if profile.id != TimerSettings.defaultChildProfileId {
                        Button(role: .destructive) {
                            store.archiveProfile(profile.id)
                        } label: {
                            Label(String(localized: "common.delete"), systemImage: "trash")
                        }
                    }
                }
            }
            Button {
                editingProfile = nil
                showProfileEditor = true
            } label: {
                Label(String(localized: "settings.addProfile"), systemImage: "plus")
            }
        }
    }

    // MARK: Timer defaults

    private var timerSection: some View {
        Section(String(localized: "settings.timer")) {
            Stepper("\(String(localized: "timer.focusMinutes")) \(store.settings.focusDurationMinutes)p",
                    value: Binding(get: { store.settings.focusDurationMinutes }, set: { newValue in
                        store.updateSettings { $0.focusDurationMinutes = min(max(newValue, TimerSettings.minFocusMinutes), TimerSettings.maxFocusMinutes) }
                    }), in: TimerSettings.minFocusMinutes...TimerSettings.maxFocusMinutes, step: 5)
            Stepper("\(String(localized: "timer.breakMinutes")) \(store.settings.breakDurationMinutes)p",
                    value: Binding(get: { store.settings.breakDurationMinutes }, set: { newValue in
                        store.updateSettings { $0.breakDurationMinutes = min(max(newValue, TimerSettings.minBreakMinutes), TimerSettings.maxBreakMinutes) }
                    }), in: TimerSettings.minBreakMinutes...TimerSettings.maxBreakMinutes, step: 1)
            Stepper("\(String(localized: "settings.dailyGoal")) \(store.settings.dailyGoalMinutes)p",
                    value: Binding(get: { store.settings.dailyGoalMinutes }, set: { newValue in
                        store.updateSettings { $0.dailyGoalMinutes = min(max(newValue, TimerSettings.minDailyGoalMinutes), TimerSettings.maxDailyGoalMinutes) }
                    }), in: TimerSettings.minDailyGoalMinutes...TimerSettings.maxDailyGoalMinutes, step: 10)
        }
    }

    // MARK: Giao diện & hành vi

    private var appearanceSection: some View {
        Section(String(localized: "settings.appearance")) {
            Picker(String(localized: "settings.theme"), selection: Binding(get: {
                store.settings.appTheme
            }, set: { newValue in
                store.updateSettings { $0.appTheme = newValue }
            })) {
                ForEach(AppTheme.allCases, id: \.rawValue) { theme in
                    Text("\(theme.emoji) \(theme.displayName)").tag(theme)
                }
            }
            Toggle(String(localized: "settings.keepScreenOn"), isOn: Binding(get: {
                store.settings.keepScreenOnEnabled
            }, set: { newValue in store.updateSettings { $0.keepScreenOnEnabled = newValue } }))
            Toggle(String(localized: "settings.calmMode"), isOn: Binding(get: {
                store.settings.calmModeEnabled
            }, set: { newValue in store.updateSettings { $0.calmModeEnabled = newValue } }))
            Toggle(String(localized: "settings.sound"), isOn: Binding(get: {
                store.settings.soundEnabled
            }, set: { newValue in store.updateSettings { $0.soundEnabled = newValue } }))
            Toggle(String(localized: "settings.allowExtend"), isOn: Binding(get: {
                store.settings.allowChildExtendFocus
            }, set: { newValue in store.updateSettings { $0.allowChildExtendFocus = newValue } }))
            if store.settings.allowChildExtendFocus {
                Stepper("\(String(localized: "settings.maxExtra")) \(store.settings.maxExtraFocusMinutes)p",
                        value: Binding(get: { store.settings.maxExtraFocusMinutes }, set: { newValue in
                            store.updateSettings { $0.maxExtraFocusMinutes = min(max(newValue, 0), 120) }
                        }), in: 0...120, step: 5)
            }
            Picker(String(localized: "settings.learningAge"), selection: Binding(get: {
                store.settings.learningAgeBand
            }, set: { newValue in store.updateSettings { $0.learningAgeBand = AgeBand.normalize(newValue) } })) {
                ForEach(AgeBand.orderedIds, id: \.self) { id in
                    Text(AgeBand.fromId(id)?.label ?? id).tag(id)
                }
            }
        }
    }

    // MARK: An toàn phụ huynh

    private var safetySection: some View {
        Section(String(localized: "settings.parent")) {
            if store.hasPin {
                if store.parentUnlocked {
                    Label(String(localized: "pin.unlocked"), systemImage: "lock.open")
                    Button(role: .destructive) {
                        store.clearPin()
                        store.parentUnlocked = false
                    } label: {
                        Text("pin.remove")
                    }
                } else {
                    Button {
                        pinMode = .unlock
                        showPinSheet = true
                    } label: {
                        Label(String(localized: "pin.unlock.button"), systemImage: "lock")
                    }
                }
                Button {
                    pinMode = .setNew
                    showPinSheet = true
                } label: {
                    Text("pin.change")
                }
            } else {
                Button {
                    pinMode = .setNew
                    showPinSheet = true
                } label: {
                    Label(String(localized: "pin.set.button"), systemImage: "lock.shield")
                }
            }
        }
    }

    // MARK: Cloud sync (I5)

    private var cloudSection: some View {
        Section(String(localized: "cloud.title")) {
            switch firebase.account {
            case .unconfigured:
                Label(String(localized: "cloud.unconfigured"), systemImage: "icloud.slash")
                    .foregroundStyle(.secondary)
            case .signedOut:
                Label(String(localized: "cloud.signedOut"), systemImage: "icloud")
            case .signedIn(_, let email, let isAnonymous):
                if isAnonymous {
                    Label(String(localized: "cloud.anonymous"), systemImage: "person.crop.circle")
                } else {
                    Label(email ?? "—", systemImage: "person.crop.circle.fill")
                }
            }

            if firebase.isConfigured, case .signedOut = firebase.account {
                Button {
                    showAuthSheet = true
                } label: {
                    Label(String(localized: "cloud.signIn"), systemImage: "rectangle.portrait.and.arrow.right")
                }
                Button {
                    Task {
                        try? await firebase.signInAnonymously()
                        await revenueCat.syncAppUserID(firebase.currentUID, firebase: firebase)
                    }
                } label: {
                    Label(String(localized: "cloud.anonymousSignIn"), systemImage: "person.badge.key")
                }
            }
            if case .signedIn = firebase.account {
                Button {
                    Task {
                        await cloudSync.syncNow(store: store, firebase: firebase)
                        await revenueCat.syncAppUserID(firebase.currentUID, firebase: firebase)
                    }
                } label: {
                    HStack {
                        Label(String(localized: "cloud.syncNow"), systemImage: "arrow.triangle.2.circlepath")
                        Spacer()
                        if case .running = cloudSync.status { ProgressView() }
                    }
                }
                .disabled({ if case .running = cloudSync.status { return true }; return false }())

                switch cloudSync.status {
                case .success(let date):
                    Label("\(String(localized: "cloud.lastSync")): \(date.formatted(date: .abbreviated, time: .shortened))",
                          systemImage: "checkmark.icloud")
                    .font(.footnote).foregroundStyle(.green)
                case .failure(let message):
                    Label(message, systemImage: "exclamationmark.icloud").font(.footnote).foregroundStyle(.red)
                case .idle, .running:
                    if let last = cloudSync.lastSyncAt {
                        Label("\(String(localized: "cloud.lastSync")): \(last.formatted(date: .abbreviated, time: .shortened))",
                              systemImage: "clock")
                        .font(.footnote).foregroundStyle(.secondary)
                    }
                }

                Button(role: .destructive) {
                    firebase.signOut()
                } label: {
                    Label(String(localized: "cloud.signOut"), systemImage: "rectangle.portrait.and.arrow.right.fill")
                }

                Button(role: .destructive) {
                    showDeleteConfirm = true
                } label: {
                    HStack {
                        Label("Xoá tài khoản & dữ liệu", systemImage: "trash.fill")
                        Spacer()
                        if isDeletingAccount { ProgressView() }
                    }
                }
                .disabled(isDeletingAccount)
                .alert("Xoá tài khoản vĩnh viễn?", isPresented: $showDeleteConfirm) {
                    Button("Huỷ", role: .cancel) {}
                    Button("Xoá vĩnh viễn", role: .destructive) {
                        isDeletingAccount = true
                        deleteAccountError = nil
                        Task {
                            do {
                                try await firebase.deleteAccount()
                                await revenueCat.syncAppUserID(nil, firebase: firebase)
                            } catch {
                                deleteAccountError = error.localizedDescription
                            }
                            isDeletingAccount = false
                        }
                    }
                } message: {
                    Text("Toàn bộ dữ liệu đồng bộ đám mây và tài khoản của bạn sẽ bị xoá vĩnh viễn và không thể khôi phục.")
                }
                .alert("Không thể xoá tài khoản", isPresented: Binding(
                    get: { deleteAccountError != nil },
                    set: { if !$0 { deleteAccountError = nil } }
                )) {
                    Button("Đóng") { deleteAccountError = nil }
                } message: {
                    Text(deleteAccountError ?? "")
                }
            }
        }
    }

    // MARK: Premium (I6 — trong Settings đã qua parental gate)

    private var premiumSection: some View {
        Section(String(localized: "premium.title")) {
            if revenueCat.premium {
                Label(String(localized: "premium.active"), systemImage: "star.circle.fill")
                    .foregroundStyle(.green)
            } else if !revenueCat.configured {
                Label(String(localized: "premium.unconfigured"), systemImage: "star.slash")
                    .foregroundStyle(.secondary)
            } else {
                Label(String(localized: "premium.inactive"), systemImage: "star.circle")
            }
            Button {
                showPaywall = true
            } label: {
                Label(String(localized: "premium.open"), systemImage: "star.fill")
            }
        }
    }

    // MARK: AI chat (I6)

    private var aiSection: some View {
        Section(String(localized: "aichat.title")) {
            Button {
                showAiChat = true
            } label: {
                Label(String(localized: "aichat.open"), systemImage: "bubble.left.and.bubble.right.fill")
            }
            if let usage = aiChat.usage {
                Text("\(String(localized: "aichat.quotaToday")): \(usage.remainingQuestions)")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Giới thiệu

    private var aboutSection: some View {
        Section(String(localized: "settings.about")) {
            HStack {
                Text("settings.version")
                Spacer()
                let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
                let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
                Text("\(version) (\(build))")
                    .foregroundStyle(.secondary)
            }
            HStack {
                Text("settings.notifications")
                Spacer()
                Button {
                    Task { _ = await notifications.requestAuthorization() }
                } label: {
                    Text("settings.notifications.ask")
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
        }
    }
}

// MARK: - Profile editor (thêm/sửa hồ sơ bé)

@MainActor
private struct ProfileEditorView: View {
    @Bindable var store: AppStore
    let profileId: String?
    @State private var name = ""
    @State private var avatarEmoji = "🐣"
    @State private var ageBand = AgeBand.defaultId
    @Environment(\.dismiss) private var dismiss

    private let avatarChoices = ["🐣", "🐻", "🦊", "🐼", "🦁", "🐸", "🦄", "🐰"]

    var body: some View {
        Form {
            Section(String(localized: "profile.name")) {
                TextField(String(localized: "profile.name"), text: $name)
            }
            Section(String(localized: "profile.avatar")) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 52))], spacing: 10) {
                    ForEach(avatarChoices, id: \.self) { emoji in
                        Button {
                            avatarEmoji = emoji
                        } label: {
                            Text(emoji)
                                .font(.title)
                                .frame(width: 52, height: 52)
                                .background(avatarEmoji == emoji ? Color.accentColor.opacity(0.25) : .gray.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            Section(String(localized: "profile.age")) {
                Picker(String(localized: "profile.age"), selection: $ageBand) {
                    ForEach(AgeBand.orderedIds, id: \.self) { id in
                        Text(AgeBand.fromId(id)?.label ?? id).tag(id)
                    }
                }
                .pickerStyle(.menu)
            }
        }
        .navigationTitle(profileId == nil ? String(localized: "profile.new") : String(localized: "profile.edit"))
        .onAppear {
            if let profile = store.profiles.first(where: { $0.id == profileId }) {
                name = profile.name
                avatarEmoji = profile.avatarEmoji
                ageBand = profile.ageBand
            }
        }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(String(localized: "common.save")) {
                    if let profileId {
                        store.updateProfile(profileId, name: name, avatarEmoji: avatarEmoji, ageBand: ageBand)
                    } else {
                        store.addProfile(name: name, avatarEmoji: avatarEmoji, ageBand: ageBand)
                    }
                    dismiss()
                }
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            ToolbarItem(placement: .cancellationAction) {
                Button(String(localized: "common.cancel")) { dismiss() }
            }
        }
    }
}

// MARK: - Đăng nhập / đăng ký tài khoản (Email/Password + ẩn danh)

@MainActor
private struct AuthSheet: View {
    @Bindable var firebase: FirebaseManager
    @State private var email = ""
    @State private var password = ""
    @State private var isSignUp = false
    @State private var errorMessage: String?
    @State private var busy = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(String(localized: "cloud.email"), text: $email)
                        .textContentType(.emailAddress)
                        .keyboardType(.emailAddress)
                        .autocapitalization(.none)
                    SecureField(String(localized: "cloud.password"), text: $password)
                        .textContentType(.password)
                }
                if let errorMessage {
                    Section {
                        Text(errorMessage).foregroundStyle(.red).font(.footnote)
                    }
                }
                Section {
                    Button {
                        Task { await submit() }
                    } label: {
                        HStack {
                            Text(isSignUp ? String(localized: "cloud.signUp") : String(localized: "cloud.signIn"))
                            Spacer()
                            if busy { ProgressView() }
                        }
                    }
                    .disabled(busy || email.trimmingCharacters(in: .whitespaces).isEmpty || password.count < 6)
                    Button {
                        isSignUp.toggle()
                        errorMessage = nil
                    } label: {
                        Text(isSignUp ? String(localized: "cloud.haveAccount") : String(localized: "cloud.noAccount"))
                    }
                }
            }
            .navigationTitle(isSignUp ? String(localized: "cloud.signUp") : String(localized: "cloud.signIn"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "common.cancel")) { dismiss() }
                }
            }
        }
    }

    private func submit() async {
        busy = true
        errorMessage = nil
        defer { busy = false }
        do {
            if isSignUp {
                try await firebase.signUp(email: email, password: password)
            } else {
                try await firebase.signIn(email: email, password: password)
            }
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
