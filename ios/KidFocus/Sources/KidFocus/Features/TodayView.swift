// TodayView — Trang chủ đồng bộ Android: Cú mèo + chuyển hồ sơ bé nhanh + ActiveTimerCard
// + thẻ thống kê & thanh tiến độ mục tiêu ngày + bắt đầu tập trung nhanh (15/20/25/30p)
// + việc hôm nay & thói quen hôm nay (1 chạm Xong) + lối vào Lịch / Smart Schedule.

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

    private let quickPresets = [15, 20, 25, 30]

    private var today: CalendarDate { .today() }
    private var todayCalendarDay: Int { DayCodec.toCalendar(today.dayOfWeek) }

    private var activeProfiles: [ChildProfileRecord] {
        store.profiles.filter { !$0.archived }
    }

    private var todaysTasks: [ScheduledTask] {
        store.tasksForActiveProfile
            .filter { $0.enabled && $0.daysOfWeek.contains(todayCalendarDay) }
            .sorted { ($0.hour, $0.minute) < ($1.hour, $1.minute) }
    }

    private var todaysRoutines: [RoutineRecord] {
        store.routinesForActiveProfile
            .filter { routine in
                let days = (try? DayCodec.fromMask(routine.repeatDaysMask)) ?? Set(DayOfWeek.allCases)
                return days.contains(today.dayOfWeek)
            }
            .sorted { ($0.deadlineMinutes, $0.id) < ($1.deadlineMinutes, $1.id) }
    }

    private var dailyGoalProgress: Double {
        let goal = max(store.settings.dailyGoalMinutes, 1)
        return min(1.0, Double(store.todayFocusMinutes) / Double(goal))
    }

    private var dailyGoalPercent: Int {
        Int((dailyGoalProgress * 100).rounded())
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    if timer.state.isRunning || timer.state.isPaused {
                        activeTimerBanner
                    }
                    progressSection
                    quickFocusSection
                    todayTasksSection
                    if !todaysRoutines.isEmpty {
                        todayRoutinesSection
                    }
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

    // MARK: - Header (Cú mèo + Lời chào + Đổi hồ sơ bé nhanh)

    private var header: some View {
        HStack(spacing: 14) {
            OwlMascotView(
                mood: timer.state.isRunning ? .cheering : (dailyGoalPercent >= 100 ? .cheering : .happy),
                size: 64
            )
            VStack(alignment: .leading, spacing: 4) {
                if let profile = store.activeProfile {
                    Text("Chào \(profile.name)!")
                        .font(.title2.bold())
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text(AgeBand.fromId(profile.ageBand)?.label ?? profile.ageBand)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else {
                    Text("Xin chào!")
                        .font(.title2.bold())
                        .foregroundStyle(.primary)
                }
            }
            Spacer(minLength: 8)
            if !activeProfiles.isEmpty {
                profileSwitcher
            }
        }
    }

    private var profileSwitcher: some View {
        Menu {
            ForEach(activeProfiles) { profile in
                Button {
                    store.setActiveProfile(profile.id)
                } label: {
                    HStack {
                        Text("\(profile.avatarEmoji) \(profile.name)")
                        if profile.id == store.activeProfileId {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 6) {
                Text(store.activeProfile?.avatarEmoji ?? "🐣")
                    .font(.body)
                Text(store.activeProfile?.name ?? "Bé")
                    .font(.caption.bold())
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption2.bold())
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.tint.opacity(0.14), in: Capsule())
        }
    }

    // MARK: - Active Timer Banner

    private var formattedRemaining: String {
        let sec = max(0, timer.currentRemaining())
        return String(format: "%02d:%02d", sec / 60, sec % 60)
    }

    private var activeTimerBanner: some View {
        Button(action: onSwitchToTimer) {
            HStack(spacing: 12) {
                Image(systemName: timer.state.isPaused ? "pause.circle.fill" : "timer")
                    .font(.title2)
                    .foregroundStyle(.white)
                VStack(alignment: .leading, spacing: 2) {
                    Text(timer.state.activityName ?? String(localized: "timer.focus"))
                        .font(.subheadline.bold())
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(
                        timer.state.isPaused
                            ? "Đang tạm dừng • \(formattedRemaining)"
                            : "Đang tập trung • \(formattedRemaining)"
                    )
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.white.opacity(0.92))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 8)
                Text("Mở đồng hồ")
                    .font(.caption.bold())
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(.white.opacity(0.22), in: Capsule())
                    .foregroundStyle(.white)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                LinearGradient(
                    colors: [Color.accentColor, Color.accentColor.opacity(0.82)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: RoundedRectangle(cornerRadius: 18)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Stat cards + Daily Goal Progress Bar

    private var progressSection: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                statCard(
                    value: "\(store.todayFocusMinutes)",
                    label: "Phút tập trung",
                    icon: "flame.fill",
                    iconColor: .orange
                )
                statCard(
                    value: "\(store.completedFocusSessions)",
                    label: "Phiên hoàn thành",
                    icon: "checkmark.seal.fill",
                    iconColor: .green
                )
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Mục tiêu hôm nay")
                        .font(.subheadline.bold())
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Spacer()
                    Text("\(store.todayFocusMinutes)/\(store.settings.dailyGoalMinutes) phút • \(dailyGoalPercent)%")
                        .font(.caption.bold().monospacedDigit())
                        .foregroundStyle(.tint)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(.tint.opacity(0.16))
                            .frame(height: 10)
                        Capsule()
                            .fill(.tint)
                            .frame(width: max(0, geo.size.width * dailyGoalProgress), height: 10)
                            .animation(.easeInOut(duration: 0.35), value: dailyGoalProgress)
                    }
                }
                .frame(height: 10)
            }
            .padding(14)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
        }
    }

    private func statCard(value: String, label: String, icon: String, iconColor: Color) -> some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .foregroundStyle(iconColor)
                Text(value)
                    .font(.title2.bold().monospacedDigit())
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .padding(.horizontal, 10)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    // MARK: - Quick Focus Presets (15p / 20p / 25p / 30p)

    private var quickFocusSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Bắt đầu tập trung nhanh")
                .font(.headline)
                .foregroundStyle(.primary)
            HStack(spacing: 10) {
                ForEach(quickPresets, id: \.self) { minutes in
                    Button {
                        timer.startFocus(
                            totalSeconds: minutes * 60,
                            activityName: String(localized: "timer.freeFocus")
                        )
                        onSwitchToTimer()
                    } label: {
                        Text("\(minutes)p")
                            .font(.subheadline.bold())
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(.tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 14))
                            .foregroundStyle(.tint)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Today's Scheduled Tasks

    private var todayTasksSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("today.today")
                .font(.headline)
                .foregroundStyle(.primary)
            if todaysTasks.isEmpty {
                Text("today.empty")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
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

    // MARK: - Today's Routines (1-tap Xong)

    private var todayRoutinesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Thói quen hôm nay")
                .font(.headline)
                .foregroundStyle(.primary)
            VStack(spacing: 10) {
                ForEach(todaysRoutines, id: \.id) { routine in
                    let status = store.routineStatus(routine, date: today)
                    let deadline = String(format: "%02d:%02d", routine.deadlineMinutes / 60, routine.deadlineMinutes % 60)
                    TodayRoutineCard(
                        routine: routine,
                        deadline: deadline,
                        status: status
                    ) {
                        store.completeRoutine(routine.id, date: today)
                        notifications.cancelRoutineReminder(routine.id)
                        notifications.scheduleRoutineReminder(routine, soundEnabled: store.settings.soundEnabled)
                    }
                }
            }
        }
    }

    // MARK: - Actions

    private var actions: some View {
        LazyVGrid(
            columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)],
            spacing: 10
        ) {
            actionButton(title: String(localized: "today.openSchedule"), icon: "calendar") {
                showSchedule = true
            }
            actionButton(title: String(localized: "today.openSmart"), icon: "wand.and.stars") {
                showSmartSchedule = true
            }
            actionButton(title: String(localized: "today.openQuick"), icon: "bolt.fill") {
                showQuickSchedule = true
            }
            actionButton(title: String(localized: "today.openHistory"), icon: "clock.arrow.circlepath") {
                showHistory = true
            }
        }
    }

    private func actionButton(title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .padding(.horizontal, 10)
        }
        .buttonStyle(.bordered)
    }
}

@MainActor
private struct TodayTaskCard: View {
    let task: ScheduledTask
    let onStart: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(task.emoji)
                .font(.system(size: 28))
                .frame(width: 46, height: 46)
                .background(.tint.opacity(0.14), in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(task.name)
                    .font(.subheadline.bold())
                    .foregroundStyle(.primary)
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
                    .minimumScaleFactor(0.75)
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
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18))
    }
}

@MainActor
private struct TodayRoutineCard: View {
    let routine: RoutineRecord
    let deadline: String
    let status: String
    let onComplete: () -> Void

    private var isDone: Bool { status == "ON_TIME" || status == "LATE" }

    var body: some View {
        HStack(spacing: 12) {
            Text(routine.emoji)
                .font(.system(size: 26))
                .frame(width: 44, height: 44)
                .background((isDone ? Color.green : Color.accentColor).opacity(0.14), in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(routine.title)
                    .font(.subheadline.bold())
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text("Hạn \(deadline) • \(statusLabel)")
                    .font(.caption)
                    .foregroundStyle(statusColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 6)
            if isDone {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.green)
            } else {
                Button(action: onComplete) {
                    Text("Xong")
                        .font(.caption.bold())
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
                .clipShape(Capsule())
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18))
    }

    private var statusLabel: String {
        switch status {
        case "ON_TIME": String(localized: "routines.onTime")
        case "LATE": String(localized: "routines.late")
        case "MISSED": String(localized: "routines.missed")
        default: String(localized: "routines.pending")
        }
    }

    private var statusColor: Color {
        switch status {
        case "ON_TIME": .green
        case "LATE": .orange
        case "MISSED": .red
        default: .secondary
        }
    }
}
