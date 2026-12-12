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
        ScrollView {
            VStack(spacing: 20) {
                Image(systemName: "timer")
                    .font(.system(size: 64))
                    .foregroundStyle(.tint)
                Text("timer.idle.title")
                    .font(.title2.bold())
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text("timer.idle.body")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal)
                VStack(spacing: 8) {
                    Text("\(String(localized: "timer.focusMinutes")) \(store.settings.focusDurationMinutes) \(String(localized: "today.minutes"))")
                    Text("\(String(localized: "timer.breakMinutes")) \(store.settings.breakDurationMinutes) \(String(localized: "today.minutes"))")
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
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: 280)
                        .padding()
                        .background(.tint, in: RoundedRectangle(cornerRadius: 12))
                        .foregroundStyle(.white)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 20)
            .padding(.top, 40)
            .padding(.bottom, 24)
        }
    }
}

@MainActor
private struct FocusView: View {
    @Bindable var store: AppStore
    @Bindable var timer: TimerEngine

    private let buttonColumns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12),
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                Text(timer.state.activityName ?? String(localized: "timer.focus"))
                    .font(.title3.bold())
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal)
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
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .padding(.horizontal, 16)
                    }
                    .frame(width: 204)
                }
                if timer.state.isPaused {
                    Text("timer.paused")
                        .font(.footnote.bold())
                        .foregroundStyle(.orange)
                }
                LazyVGrid(columns: buttonColumns, spacing: 12) {
                    if timer.state.isRunning {
                        Button {
                            timer.pause()
                        } label: {
                            Label(String(localized: "timer.pause"), systemImage: "pause.fill")
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                    } else if timer.state.isPaused {
                        Button {
                            timer.resume()
                        } label: {
                            Label(String(localized: "timer.resume"), systemImage: "play.fill")
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                    }
                    Button {
                        _ = timer.extendFocus()
                    } label: {
                        Label("+\(FocusTimePolicy.stepMinutes) \(String(localized: "schedule.minutes"))", systemImage: "plus")
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .disabled(FocusTimePolicy.blocked(timer.state, store.settings) != nil)
                    Button {
                        timer.completeEarly()
                    } label: {
                        Label(String(localized: "timer.doneEarly"), systemImage: "checkmark")
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .disabled(EarlyFocusCompletion.elapsedSeconds(timer.state) == nil)
                    Button(role: .destructive) {
                        timer.stop()
                    } label: {
                        Label(String(localized: "timer.stop"), systemImage: "stop.fill")
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                }
                .padding(.horizontal, 20)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 24)
            .padding(.bottom, 24)
        }
    }
}

@MainActor
private struct BreakView: View {
    @Bindable var store: AppStore
    @Bindable var timer: TimerEngine

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                Image(systemName: "cup.and.saucer.fill")
                    .font(.system(size: 56))
                    .foregroundStyle(.green)
                Text("break.title")
                    .font(.title2.bold())
                    .multilineTextAlignment(.center)
                Text(timer.currentRemaining().timeFormatted)
                    .font(.system(size: 72, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.horizontal)
                ProgressView(value: timer.state.progress)
                    .padding(.horizontal, 40)
                HStack(spacing: 12) {
                    if timer.state.isRunning {
                        Button { timer.pause() } label: {
                            Label(String(localized: "timer.pause"), systemImage: "pause.fill")
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                    } else if timer.state.isPaused {
                        Button { timer.resume() } label: {
                            Label(String(localized: "timer.resume"), systemImage: "play.fill")
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                    }
                    Button(role: .destructive) { timer.stop() } label: {
                        Label(String(localized: "break.skip"), systemImage: "forward.end")
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                }
                .padding(.horizontal, 20)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 32)
            .padding(.bottom, 24)
        }
    }
}

@MainActor
private struct CelebrationView: View {
    @Bindable var store: AppStore
    @Bindable var timer: TimerEngine

    var body: some View {
        ZStack {
            ConfettiView(active: true)
            ScrollView {
                VStack(spacing: 22) {
                    Text("🎉 ⭐ 🎉").font(.system(size: 38))
                    OwlMascotView(mood: .cheering, size: 136)
                    Text("celebration.title")
                        .font(.largeTitle.bold())
                        .multilineTextAlignment(.center)
                    Text("\(timer.completedSessionSeconds / 60) \(String(localized: "today.minutes"))")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                    Text(interviewPraiseMessages[pickPraiseIndex(
                        praiseCount: interviewPraiseMessages.count,
                        randomIndex: timer.completedSessionSeconds
                    )])
                        .font(.headline)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    if let breakSeconds = timer.state.breakSeconds, breakSeconds > 0 {
                        Button {
                            timer.startBreak(totalSeconds: breakSeconds)
                        } label: {
                            Label("\(String(localized: "celebration.break")) \(breakSeconds / 60)p", systemImage: "cup.and.saucer")
                                .font(.headline)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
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
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(maxWidth: 280)
                            .padding()
                            .background(.tint, in: RoundedRectangle(cornerRadius: 16))
                            .foregroundStyle(.white)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 20)
                .padding(.vertical, 32)
            }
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
                            .lineLimit(2)
                        Text(Date(timeIntervalSince1970: Double(session.timestampMillis) / 1000).formatted(date: .abbreviated, time: .shortened))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("\(session.durationMinutes) \(String(localized: "today.minutes"))")
                            .font(.caption.bold())
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                        if !session.completed {
                            Text("timer.stopped")
                                .font(.caption2)
                                .foregroundStyle(.red)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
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
