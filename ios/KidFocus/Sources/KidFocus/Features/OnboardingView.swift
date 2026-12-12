// OnboardingView — quy trình chào mừng + tạo hồ sơ bé + đặt PIN (port OnboardingScreen +
// ChildProfileScreens của Android). AgeBand giữ nguyên wire id (2-3, 4-5, 5-6, l1, l2, l3).

import KidFocusCore
import SwiftUI

@MainActor
struct OnboardingView: View {
    @Bindable var store: AppStore
    @State private var step = 0
    @State private var name = ""
    @State private var avatarEmoji = "🐣"
    @State private var ageBand = AgeBand.defaultId
    @State private var wantsPin = false
    @State private var showPinSheet = false

    private let avatarChoices = ["🐣", "🐻", "🦊", "🐼", "🦁", "🐸", "🦄", "🐰"]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: 24) {
                        Image(systemName: step == 0 ? "star.circle.fill" : (step == 1 ? "person.crop.circle" : "lock.shield"))
                            .font(.system(size: 72))
                            .foregroundStyle(.tint)
                            .padding(.top, 32)

                        switch step {
                        case 0:
                            Text("onboarding.welcome.title")
                                .font(.largeTitle.bold())
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.horizontal)
                            Text("onboarding.welcome.body")
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.horizontal)
                        case 1:
                            Text("onboarding.profile.title")
                                .font(.title2.bold())
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                            profileForm
                        default:
                            Text("onboarding.pin.title")
                                .font(.title2.bold())
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.horizontal)
                            Text("onboarding.pin.body")
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.horizontal)
                            Toggle(String(localized: "onboarding.pin.toggle"), isOn: $wantsPin)
                                .padding(.horizontal, 32)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 24)
                }

                Button(action: advance) {
                    Text(step == 2 ? String(localized: "onboarding.finish") : String(localized: "onboarding.next"))
                        .font(.headline)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(canAdvance ? Color.accentColor : Color.gray.opacity(0.3), in: RoundedRectangle(cornerRadius: 12))
                        .foregroundStyle(.white)
                }
                .disabled(!canAdvance)
                .padding(.horizontal)
                .padding(.vertical, 12)
            }
            .sheet(isPresented: $showPinSheet) {
                NavigationStack {
                    PinEntryView(store: store, mode: .setNew) {
                        store.completeOnboarding()
                    }
                }
            }
        }
    }

    private var profileForm: some View {
        VStack(spacing: 16) {
            TextField(String(localized: "onboarding.profile.name"), text: $name)
                .textFieldStyle(.roundedBorder)
                .padding(.horizontal, 24)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 52))], spacing: 10) {
                ForEach(avatarChoices, id: \.self) { emoji in
                    Button {
                        avatarEmoji = emoji
                    } label: {
                        Text(emoji)
                            .font(.title)
                            .frame(width: 52, height: 52)
                            .background(avatarEmoji == emoji ? Color.accentColor.opacity(0.25) : Color.gray.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 24)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(AgeBand.orderedIds, id: \.self) { id in
                    let selected = ageBand == id
                    Button {
                        ageBand = id
                    } label: {
                        Text(AgeBand.fromId(id)?.label ?? id)
                            .font(.subheadline.weight(.medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .padding(.horizontal, 6)
                            .background(selected ? Color.accentColor : Color.gray.opacity(0.14), in: RoundedRectangle(cornerRadius: 10))
                            .foregroundStyle(selected ? .white : .primary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 24)
        }
    }

    private var canAdvance: Bool {
        switch step {
        case 1: return !name.trimmingCharacters(in: .whitespaces).isEmpty
        default: return true
        }
    }

    private func advance() {
        if step < 2 {
            step += 1
            return
        }
        // Tạo (hoặc cập nhật) hồ sơ bé mặc định rồi kết thúc onboarding.
        if let existing = store.profiles.first(where: { $0.id == TimerSettings.defaultChildProfileId }) {
            store.updateProfile(
                existing.id,
                name: name.trimmingCharacters(in: .whitespaces),
                avatarEmoji: avatarEmoji,
                ageBand: ageBand
            )
        } else {
            store.addProfile(
                name: name.trimmingCharacters(in: .whitespaces),
                avatarEmoji: avatarEmoji,
                ageBand: ageBand
            )
            store.setActiveProfile(TimerSettings.defaultChildProfileId)
        }
        store.updateSettings { settings in
            settings.learningAgeBand = AgeBand.normalize(ageBand)
            settings.activeChildProfileId = TimerSettings.defaultChildProfileId
        }
        if wantsPin {
            showPinSheet = true
        } else {
            store.completeOnboarding()
        }
    }
}
