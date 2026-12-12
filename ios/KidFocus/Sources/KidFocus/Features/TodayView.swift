// TodayView — thẻ "Hôm nay" ngang (port TodayActivityScreen) + lối vào Lịch / Smart Schedule.

import KidFocusCore
import SwiftUI

@MainActor
struct TodayView: View {
    @Bindable var store: AppStore
    @Bindable var timer: TimerEngine
    let notifications: NotificationManager
    var onSwitchToTimer: () -> Void = {}

    @State private var showSchedule = false
    @State private var showQuickSchedule = false
    @State private var showSmartSchedule = false
    @State private var showHistory = false

    private var today: CalendarDate { .today() }
    private var todayCalendarDay: Int { DayCodec.toCalendar(today.dayOfWeek) }

    private var todaysTasks: [ScheduledTask] {
        store.tasksForActiveProfile
            .filter { $0.enabled && $0.daysOfWeek.contains(todayCalendarDay) }
            .sorted { ($0.hour, $0.minute) < ($1.hour, $1.minute) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    todayCards
                    actions
                }
                .padding()
            }
            .navigationTitle(String(localized: "today.title"))
            .navigationDestination(isPresented: $showSchedule) {
                DailyScheduleView(store: store, notifications: notifications)
            }
            .navigationDestination(isPresented: $showQuickSchedule) {
                QuickScheduleView(store: store, notifications: notifications)
            }
            .navigationDestination(isPresented: $showSmartSchedule) {
                SmartScheduleView(store: store)
            }
            .navigationDestination(isPresented: $showHistory) {
                FocusHistoryView(store: store)
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let profile = store.activeProfile {
                Text("\(profile.avatarEmoji) \(profile.name)")
                    .font(.title.bold())
                Text(AgeBand.fromId(profile.ageBand)?.label ?? profile.ageBand)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 16) {
                Label("\(store.todayFocusMinutes)/\(store.settings.dailyGoalMinutes) \(String(localized: "today.minutes"))", systemImage: "flame")
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Label("\(store.completedFocusSessions) \(String(localized: "today.sessions"))", systemImage: "checkmark.seal")
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
    }

    private var todayCards: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("today.today")
                .font(.headline)
            if todaysTasks.isEmpty {
                Text("today.empty")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.gray.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
            } else {
                VStack(spacing: 10) {
                    ForEach(todaysTasks) { task in
                        TodayTaskCard(task: task) {
                            timer.startFocus(
                                totalSeconds: task.focusDurationMinutes * 60,
                                taskId: task.id,
                                activityName: task.name,
                                activityKey: "tasks:\(task.id)",
                                breakSeconds: task.breakDurationMinutes * 60
                            )
                            onSwitchToTimer()
                        }
                    }
                }
            }
        }
    }

    private var actions: some View {
        VStack(spacing: 10) {
            Button { showSchedule = true } label: {
                Label(String(localized: "today.openSchedule"), systemImage: "calendar")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            Button { showSmartSchedule = true } label: {
                Label(String(localized: "today.openSmart"), systemImage: "wand.and.stars")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            Button { showQuickSchedule = true } label: {
                Label(String(localized: "today.openQuick"), systemImage: "bolt")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            Button { showHistory = true } label: {
                Label(String(localized: "today.openHistory"), systemImage: "clock.arrow.circlepath")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
    }
}

@MainActor
private struct TodayTaskCard: View {
    let task: ScheduledTask
    let onStart: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(task.emoji)
                .font(.system(size: 30))
                .frame(width: 46, height: 46)
                .background(.tint.opacity(0.12), in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(task.name)
                    .font(.subheadline.bold())
                    .lineLimit(1)
                Text("\(task.timeFormatted) • \(task.focusDurationMinutes) \(String(localized: "today.minutes"))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            Spacer(minLength: 6)
            Button(action: onStart) {
                Label(String(localized: "today.start"), systemImage: "play.fill")
                    .font(.caption.bold())
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
            }
            .buttonStyle(.borderedProminent)
            .clipShape(Capsule())
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.tint.opacity(0.08), in: RoundedRectangle(cornerRadius: 18))
    }
}
