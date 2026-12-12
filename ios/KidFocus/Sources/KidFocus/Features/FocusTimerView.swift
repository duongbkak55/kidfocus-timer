// FocusTimerView — màn Focus / Break / Celebration + Focus History
// (port FocusScreen/BreakScreen/CelebrationScreen/FocusHistoryScreen + FocusTimePolicy +
// EarlyFocusCompletion của Android). Đồng hồ lấy từ TimerEngine (timestamp-based).

import KidFocusCore
import SwiftUI

@MainActor
struct FocusTimerView: View {
    @Bindable var store: AppStore
    @Bindable var timer: TimerEngine
    @State private var showHistory = false

    var body: some View {
        NavigationStack {
            Group {
                if timer.state.isFinished && timer.state.phase.isFocus {
                    CelebrationView(store: store, timer: timer)
                } else if timer.state.phase.isBreak {
                    BreakView(store: store, timer: timer)
                } else if timer.state.phase.isFocus {
                    FocusView(store: store, timer: timer)
                } else {
                    idleView
                }
            }
            .navigationTitle(String(localized: "tab.timer"))
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { showHistory = true } label: {
                        Label(String(localized: "timer.history"), systemImage: "clock.arrow.circlepath")
                    }
                }
            }
            .navigationDestination(isPresented: $showHistory) {
                FocusHistoryView(store: store)
            }
        }
    }

    private var idleView: some View {
        VStack(spacing: 20) {
            Image(systemName: "timer")
                .font(.system(size: 64))
                .foregroundStyle(.tint)
            Text("timer.idle.title")
                .font(.title2.bold())
            Text("timer.idle.body")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            VStack(spacing: 12) {
                Text("\(String(localized: "timer.focusMinutes")): \(store.settings.focusDurationMinutes)")
                Text("\(String(localized: "timer.breakMinutes")): \(store.settings.breakDurationMinutes)")
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
            Button {
                timer.startFocus(
                    totalSeconds: store.settings.focusDurationSeconds,
                    activityName: String(localized: "timer.freeFocus")
                )
            } label: {
                Label(String(localized: "timer.start"), systemImage: "play.fill")
                    .font(.headline)
                    .frame(maxWidth: 280)
                    .padding()
                    .background(.tint, in: RoundedRectangle(cornerRadius: 12))
                    .foregroundStyle(.white)
            }
            Spacer()
        }
        .padding(.top, 48)
    }
}

@MainActor
private struct FocusView: View {
    @Bindable var store: AppStore
    @Bindable var timer: TimerEngine

    var body: some View {
        VStack(spacing: 24) {
            Text(timer.state.activityName ?? String(localized: "timer.focus"))
                .font(.title3.bold())
                .multilineTextAlignment(.center)
            ZStack {
                Circle()
                    .stroke(Color.primary.opacity(0.10), lineWidth: 16)
                    .frame(width: 240, height: 240)
                Circle()
                    .trim(from: 0, to: CGFloat(max(0, min(1, timer.state.progress))))
                    .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 16, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 240, height: 240)
                    .animation(.easeInOut(duration: 0.4), value: timer.state.progress)
                VStack(spacing: 6) {
                    OwlMascotView(mood: timer.state.isPaused ? .thinking : .happy, size: 78)
                    Text(timer.currentRemaining().timeFormatted)
                        .font(.system(size: 48, weight: .bold, design: .rounded))
                        .monospacedDigit()
                }
            }
            if timer.state.isPaused {
                Text("timer.paused")
                    .font(.footnote.bold())
                    .foregroundStyle(.orange)
            }
            HStack(spacing: 16) {
                if timer.state.isRunning {
                    Button {
                        timer.pause()
                    } label: {
                        Label(String(localized: "timer.pause"), systemImage: "pause.fill")
                    }
                    .buttonStyle(.bordered)
                } else if timer.state.isPaused {
                    Button {
                        timer.resume()
                    } label: {
                        Label(String(localized: "timer.resume"), systemImage: "play.fill")
                    }
                    .buttonStyle(.borderedProminent)
                }
                Button {
                    _ = timer.extendFocus()
                } label: {
                    Label("+\(FocusTimePolicy.stepMinutes) \(String(localized: "schedule.minutes"))", systemImage: "plus")
                }
                .buttonStyle(.bordered)
                .disabled(FocusTimePolicy.blocked(timer.state, store.settings) != nil)
                Button {
                    timer.completeEarly()
                } label: {
                    Label(String(localized: "timer.doneEarly"), systemImage: "checkmark")
                }
                .buttonStyle(.bordered)
                .disabled(EarlyFocusCompletion.elapsedSeconds(timer.state) == nil)
                Button(role: .destructive) {
                    timer.stop()
                } label: {
                    Label(String(localized: "timer.stop"), systemImage: "stop.fill")
                }
                .buttonStyle(.bordered)
            }
            Spacer()
        }
        .padding(.top, 32)
    }
}

@MainActor
private struct BreakView: View {
    @Bindable var store: AppStore
    @Bindable var timer: TimerEngine

    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "cup.and.saucer.fill")
                .font(.system(size: 56))
                .foregroundStyle(.green)
            Text("break.title")
                .font(.title2.bold())
            Text(timer.currentRemaining().timeFormatted)
                .font(.system(size: 72, weight: .bold, design: .rounded))
                .monospacedDigit()
            ProgressView(value: timer.state.progress)
                .padding(.horizontal, 40)
            HStack(spacing: 16) {
                if timer.state.isRunning {
                    Button { timer.pause() } label: {
                        Label(String(localized: "timer.pause"), systemImage: "pause.fill")
                    }
                    .buttonStyle(.bordered)
                } else if timer.state.isPaused {
                    Button { timer.resume() } label: {
                        Label(String(localized: "timer.resume"), systemImage: "play.fill")
                    }
                    .buttonStyle(.borderedProminent)
                }
                Button(role: .destructive) { timer.stop() } label: {
                    Label(String(localized: "break.skip"), systemImage: "forward.end")
                }
                .buttonStyle(.bordered)
            }
            Spacer()
        }
        .padding(.top, 32)
    }
}

@MainActor
private struct CelebrationView: View {
    @Bindable var store: AppStore
    @Bindable var timer: TimerEngine

    var body: some View {
        ZStack {
            ConfettiView(active: true)
            VStack(spacing: 22) {
                Spacer()
                Text("🎉 ⭐ 🎉").font(.system(size: 38))
                OwlMascotView(mood: .cheering, size: 136)
                Text("celebration.title")
                    .font(.largeTitle.bold())
                Text("\(timer.completedSessionSeconds / 60) \(String(localized: "today.minutes"))")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                Text(interviewPraiseMessages[pickPraiseIndex(
                    praiseCount: interviewPraiseMessages.count,
                    randomIndex: timer.completedSessionSeconds
                )])
                    .font(.headline)
                    .multilineTextAlignment(.center)
                if let breakSeconds = timer.state.breakSeconds, breakSeconds > 0 {
                    Button {
                        timer.startBreak(totalSeconds: breakSeconds)
                    } label: {
                        Label("\(String(localized: "celebration.break")) \(breakSeconds / 60)p", systemImage: "cup.and.saucer")
                            .font(.headline)
                            .frame(maxWidth: 280)
                            .padding()
                            .background(.green, in: RoundedRectangle(cornerRadius: 16))
                            .foregroundStyle(.white)
                    }
                }
                Button {
                    timer.stop()
                } label: {
                    Text("celebration.continue")
                        .font(.headline)
                        .frame(maxWidth: 280)
                        .padding()
                        .background(.tint, in: RoundedRectangle(cornerRadius: 16))
                        .foregroundStyle(.white)
                }
                Spacer()
            }
            .padding()
        }
        .onAppear {
            RewardChime.play(settings: store.settings)
        }
    }
}

// MARK: - Focus History

@MainActor
struct FocusHistoryView: View {
    @Bindable var store: AppStore

    var body: some View {
        List {
            ForEach(store.sessions.sorted { $0.timestampMillis > $1.timestampMillis }) { session in
                HStack {
                    Image(systemName: session.isFocus ? "brain.head.profile" : "cup.and.saucer")
                        .foregroundStyle(session.isFocus ? .blue : .green)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(session.taskTitle ?? (session.isFocus ? String(localized: "timer.freeFocus") : String(localized: "break.title")))
                            .font(.subheadline.bold())
                        Text(Date(timeIntervalSince1970: Double(session.timestampMillis) / 1000).formatted(date: .abbreviated, time: .shortened))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("\(session.durationMinutes) \(String(localized: "today.minutes"))")
                        .font(.caption.bold())
                    if !session.completed {
                        Text("timer.stopped")
                            .font(.caption2)
                            .foregroundStyle(.red)
                    }
                }
            }
        }
        .navigationTitle(String(localized: "timer.history"))
    }
}

private extension Int {
    var timeFormatted: String {
        String(format: "%02d:%02d", self / 60, self % 60)
    }
}
