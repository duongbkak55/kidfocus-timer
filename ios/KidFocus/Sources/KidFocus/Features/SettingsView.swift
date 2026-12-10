// SettingsView — cài đặt phụ huynh (port ParentSettingsScreen + ThemeScreen):
// parental gate, theme, timer defaults, keep-screen-on, calm mode, PIN (Keychain),
// quản lý hồ sơ bé, hiển thị phiên bản app.

import KidFocusCore
import SwiftUI

@MainActor
struct SettingsView: View {
    @Bindable var store: AppStore
    let notifications: NotificationManager

    @State private var showPinSheet = false
    @State private var pinMode: PinEntryView.Mode = .unlock
    @State private var showProfileEditor = false
    @State private var editingProfile: ChildProfileRecord?

    var body: some View {
        NavigationStack {
            Form {
                profileSection
                timerSection
                appearanceSection
                safetySection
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
                    }
                }
            }
            Section(String(localized: "profile.age")) {
                Picker(String(localized: "profile.age"), selection: $ageBand) {
                    ForEach(AgeBand.orderedIds, id: \.self) { id in
                        Text(AgeBand.fromId(id)?.label ?? id).tag(id)
                    }
                }
                .pickerStyle(.segmented)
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
