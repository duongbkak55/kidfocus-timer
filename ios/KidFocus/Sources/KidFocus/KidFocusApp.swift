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

/// Root: tạo store/engine, gate onboarding, rồi TabView 5 tab.
@MainActor
struct RootView: View {
    @State private var store: AppStore
    @State private var notifications: NotificationManager
    @State private var timer: TimerEngine
    @State private var showInterview = false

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
                TabView {
                    TodayView(store: store, timer: timer, notifications: notifications)
                        .tabItem { Label(String(localized: "tab.today"), systemImage: "sun.max") }
                    FocusTimerView(store: store, timer: timer)
                        .tabItem { Label(String(localized: "tab.timer"), systemImage: "timer") }
                    RoutinesView(store: store, notifications: notifications)
                        .tabItem { Label(String(localized: "tab.routines"), systemImage: "checkmark.circle") }
                    LearningTabView(store: store, showInterview: $showInterview)
                        .tabItem { Label(String(localized: "tab.hub"), systemImage: "books.vertical") }
                    GatedSettingsView(store: store, notifications: notifications)
                        .tabItem { Label(String(localized: "tab.settings"), systemImage: "gear") }
                }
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
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            timer.reconcile()
            notifications.rescheduleAll(store: store)
            store.refresh()
        }
    }
}

/// Tab Cài đặt bị khoá bởi cổng phụ huynh nếu đã đặt PIN mà chưa mở khoá trong phiên này.
@MainActor
private struct GatedSettingsView: View {
    @Bindable var store: AppStore
    let notifications: NotificationManager
    @State private var showPin = false

    init(store: AppStore, notifications: NotificationManager) {
        self._store = Bindable(wrappedValue: store)
        self.notifications = notifications
    }

    var body: some View {
        SettingsView(store: store, notifications: notifications)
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
