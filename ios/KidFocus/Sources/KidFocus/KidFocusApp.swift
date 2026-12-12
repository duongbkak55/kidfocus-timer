import Foundation
import KidFocusCore
import SwiftData
import SwiftUI

/// Điểm vào ứng dụng iOS. Giai đoạn I3/I4: SwiftData + timer + lịch + routines + phỏng vấn
/// (xem docs/IOS_PORT_PLAN.md). Cloud sync (Firebase) và RevenueCat ở các giai đoạn I5/I6.
@main
struct KidFocusApp: App {
    private let container: ModelContainer

    init() {
        let schema = Schema([
            ScheduledTaskRecord.self,
            FocusSessionRecord.self,
            ChildProfileRecord.self,
            RoutineRecord.self,
            RoutineCompletionRecord.self,
            DayLogEntryRecord.self,
            AppSettingsRecord.self,
            ScheduleAnchorsRecord.self,
            SchedulePlanRecord.self,
        ])
        do {
            self.container = try ModelContainer(
                for: schema,
                configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)]
            )
        } catch {
            // Fallback in-memory nếu không tạo được store thật (hiếm khi xảy ra trên simulator).
            self.container = try! ModelContainer(
                for: schema,
                configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)]
            )
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView(container: container)
        }
    }
}

/// Root: tạo store/engine + các service cloud (I5/I6), gate onboarding, rồi TabView 5 tab.
@MainActor
struct RootView: View {
    @State private var store: AppStore
    @State private var notifications: NotificationManager
    @State private var timer: TimerEngine
    @State private var firebase = FirebaseManager()
    @State private var cloudSync = CloudSyncService()
    @State private var revenueCat = RevenueCatService()
    @State private var aiChat = AiChatService()
    @State private var showInterview = false
    @State private var selectedTab = 0

    private var themeAccent: Color {
        switch store.settings.appTheme {
        case .ocean: return Color(red: 0.08, green: 0.52, blue: 0.90)
        case .forest: return Color(red: 0.16, green: 0.65, blue: 0.40)
        case .sunset: return Color(red: 0.93, green: 0.42, blue: 0.22)
        }
    }

    init(container: ModelContainer) {
        let store = AppStore(modelContext: container.mainContext)
        let notifications = NotificationManager()
        _store = State(wrappedValue: store)
        _notifications = State(wrappedValue: notifications)
        _timer = State(wrappedValue: TimerEngine(store: store, notifications: notifications))
    }

    var body: some View {
        Group {
            if !store.settings.onboardingCompleted {
                OnboardingView(store: store)
            } else {
                TabView(selection: $selectedTab) {
                    TodayView(
                        store: store,
                        timer: timer,
                        notifications: notifications,
                        onSwitchToTimer: { selectedTab = 1 }
                    )
                    .tabItem { Label(String(localized: "tab.today"), systemImage: "sun.max") }
                    .tag(0)
                    FocusTimerView(store: store, timer: timer)
                        .tabItem { Label(String(localized: "tab.timer"), systemImage: "timer") }
                        .tag(1)
                    RoutinesView(store: store, notifications: notifications)
                        .tabItem { Label(String(localized: "tab.routines"), systemImage: "checkmark.circle") }
                        .tag(2)
                    LearningTabView(
                        store: store,
                        showInterview: $showInterview,
                        aiChat: aiChat,
                        firebase: firebase,
                        revenueCat: revenueCat
                    )
                    .tabItem { Label(String(localized: "tab.hub"), systemImage: "books.vertical") }
                    .tag(3)
                    GatedSettingsView(
                        store: store,
                        notifications: notifications,
                        firebase: firebase,
                        cloudSync: cloudSync,
                        revenueCat: revenueCat,
                        aiChat: aiChat
                    )
                    .tabItem { Label(String(localized: "tab.settings"), systemImage: "gear") }
                    .tag(4)
                }
                .tint(themeAccent)
                .sheet(isPresented: $showInterview) {
                    InterviewPracticeView(store: store)
                }
            }
        }
        .environment(store)
        .environment(timer)
        .environment(notifications)
        .task {
            _ = await notifications.requestAuthorization()
            notifications.rescheduleAll(store: store)
            // I5/I6: chỉ configure Firebase khi GoogleService-Info.plist có trong bundle
            firebase.configureIfNeeded()
            revenueCat.configure(firebase: firebase)
            await revenueCat.syncAppUserID(firebase.currentUID, firebase: firebase)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            timer.reconcile()
            notifications.rescheduleAll(store: store)
            store.refresh()
            firebase.refreshAccount()
            Task { await revenueCat.syncAppUserID(firebase.currentUID, firebase: firebase) }
        }
    }
}

/// Tab Cài đặt bị khoá bởi cổng phụ huynh nếu đã đặt PIN mà chưa mở khoá trong phiên này.
@MainActor
private struct GatedSettingsView: View {
    @Bindable var store: AppStore
    let notifications: NotificationManager
    let firebase: FirebaseManager
    let cloudSync: CloudSyncService
    let revenueCat: RevenueCatService
    let aiChat: AiChatService
    @State private var showPin = false

    init(
        store: AppStore, notifications: NotificationManager, firebase: FirebaseManager,
        cloudSync: CloudSyncService, revenueCat: RevenueCatService, aiChat: AiChatService
    ) {
        self._store = Bindable(wrappedValue: store)
        self.notifications = notifications
        self.firebase = firebase
        self.cloudSync = cloudSync
        self.revenueCat = revenueCat
        self.aiChat = aiChat
    }

    var body: some View {
        SettingsView(
            store: store, notifications: notifications, firebase: firebase,
            cloudSync: cloudSync, revenueCat: revenueCat, aiChat: aiChat
        )
        .fullScreenCover(isPresented: $showPin) {
            PinEntryView(store: store, mode: .unlock) {
                store.parentUnlocked = true
                showPin = false
            }
        }
        .onAppear {
            if store.hasPin && !store.parentUnlocked { showPin = true }
        }
    }
}
