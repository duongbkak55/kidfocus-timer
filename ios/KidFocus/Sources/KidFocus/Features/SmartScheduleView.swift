// SmartScheduleView — màn Smart Schedule native nối với logic thuần KidFocusCore:
// ScheduleAdvisor (đủ 11 rule incl. day log), SchedulePlan (15 phút/3 ngày), ScheduleTimeline,
// ScheduleDraft editor. Port DailyScheduleScreen/SmartScheduleScreen/ScheduleAdvicePanel của Android.

import KidFocusCore
import SwiftUI

@MainActor
struct SmartScheduleView: View {
    @Bindable var store: AppStore

    @State private var selectedDay: DayOfWeek = .today()
    @State private var showDraftEditor = false
    @State private var draft = ScheduleDraft(items: [], questions: [])
    @State private var planTargetBed = ClockTime(hour: 21, minute: 0)

    private var ageBand: String { store.activeProfile?.ageBand ?? AgeBand.defaultId }

    private var findings: [Finding] {
        let routines = store.routinesForActiveProfile.map { r in
            RoutinePattern(
                id: r.id,
                days: (try? DayCodec.fromMask(r.repeatDaysMask)) ?? [],
                deadlineMinutes: r.deadlineMinutes,
                createdDate: RoutineTime.dateAt(millis: r.createdAtMillis)
            )
        }
        let completions = store.routineCompletions.map { c in
            RoutineObservation(
                routineId: c.routineId,
                date: (try? CalendarDate.parse(c.occurrenceDate)) ?? .today(),
                status: c.status
            )
        }
        return ScheduleAdvisor().advise(
            store.tasksForActiveProfile,
            store.anchors,
            ageBand,
            routines: routines,
            completions: completions,
            actualEntries: store.dayLogForActiveProfile
        )
    }

    private var timeline: ScheduleTimeline {
        buildScheduleTimeline(store.tasksForActiveProfile.filter { $0.enabled }, store.anchors, selectedDay)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    dayPicker
                    findingsSection
                    planSection
                    timelineSection
                    draftSection
                }
                .padding()
            }
            .navigationTitle(String(localized: "smart.title"))
            .sheet(isPresented: $showDraftEditor) {
                NavigationStack {
                    DraftEditorView(store: store, draft: draft) { newDraft in
                        draft = newDraft
                    }
                }
            }
        }
    }

    private var dayPicker: some View {
        Picker(String(localized: "smart.day"), selection: $selectedDay) {
            ForEach(DayOfWeek.allCases, id: \.rawValue) { day in
                Text(day.shortName).tag(day)
            }
        }
        .pickerStyle(.segmented)
    }

    private var findingsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("smart.findings")
                .font(.headline)
            if findings.isEmpty {
                Text("smart.noFindings")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            ForEach(Array(findings.enumerated()), id: \.offset) { _, finding in
                FindingCard(finding: finding) {
                    applySuggestion(finding.suggestion)
                }
            }
        }
    }

    private func applySuggestion(_ change: ScheduleChange?) {
        guard let change else { return }
        switch change {
        case .setBed(let times):
            var anchors = store.anchors
            var bed = anchors.bed
            for (day, time) in times { bed[day] = time }
            anchors.bed = bed
            store.saveAnchors(anchors)
        case .setWake(let times):
            var anchors = store.anchors
            var wake = anchors.wake
            for (day, time) in times { wake[day] = time }
            anchors.wake = wake
            store.saveAnchors(anchors)
        case .moveTask(let taskId, let days, let start):
            if let task = store.tasks.first(where: { $0.id == taskId }) {
                var updated = task
                updated.hour = start.hour
                updated.minute = start.minute
                store.upsertTask(updated)
            }
            _ = days
        case .resizeTask(let taskId, _, let durationMinutes):
            if let task = store.tasks.first(where: { $0.id == taskId }) {
                var updated = task
                updated.focusDurationMinutes = durationMinutes
                store.upsertTask(updated)
            }
        case .removeTask(let taskId, _):
            store.deleteTask(taskId)
        case .setAnchors(let anchors):
            store.saveAnchors(anchors)
        case .addTask(let task):
            store.upsertTask(task)
        }
    }

    private var planSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("smart.plan")
                .font(.headline)
            if let plan = store.plan {
                PlanCard(plan: plan, store: store) {
                    // Áp bước hiện tại rồi advance.
                    applySuggestion(plan.change())
                    if let advanced = plan.advanced(.today()) {
                        store.savePlan(advanced)
                    } else {
                        store.savePlan(nil)
                    }
                }
            } else {
                HStack {
                    DatePicker(String(localized: "smart.planTarget"), selection: Binding(get: {
                        var comps = DateComponents()
                        comps.hour = planTargetBed.hour
                        comps.minute = planTargetBed.minute
                        return Calendar.current.date(from: comps) ?? Date()
                    }, set: { newDate in
                        let c = Calendar.current.dateComponents([.hour, .minute], from: newDate)
                        planTargetBed = ClockTime(hour: c.hour ?? 21, minute: c.minute ?? 0)
                    }), displayedComponents: .hourAndMinute)
                    .labelsHidden()
                    Spacer(minLength: 8)
                    Button {
                        if let created = try? SchedulePlan.create(
                            .bed, days: Set(DayOfWeek.allCases), target: planTargetBed,
                            anchors: store.anchors, today: .today()
                        ) {
                            store.savePlan(created)
                        }
                    } label: {
                        Text(String(localized: "smart.planCreate"))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
    }

    private var timelineSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("smart.timeline")
                .font(.headline)
            TimelineBar(timeline: timeline)
            ForEach(timeline.items, id: \.id) { item in
                TimelineRow(item: item)
            }
        }
    }

    private var draftSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("smart.draft")
                .font(.headline)
            Text("smart.draftHint")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Button(String(localized: "smart.draftEdit")) { showDraftEditor = true }
                .buttonStyle(.bordered)
        }
    }
}

private extension DayOfWeek {
    static func today() -> DayOfWeek { CalendarDate.today().dayOfWeek }
    var shortName: String {
        switch self {
        case .monday: return String(localized: "day.mon")
        case .tuesday: return String(localized: "day.tue")
        case .wednesday: return String(localized: "day.wed")
        case .thursday: return String(localized: "day.thu")
        case .friday: return String(localized: "day.fri")
        case .saturday: return String(localized: "day.sat")
        case .sunday: return String(localized: "day.sun")
        }
    }
}

@MainActor
private struct FindingCard: View {
    let finding: Finding
    let onApply: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(finding.ruleId.rawValue)
                    .font(.caption.bold())
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(severityColor.opacity(0.2), in: Capsule())
                    .foregroundStyle(severityColor)
                Spacer(minLength: 8)
                if finding.suggestion != nil {
                    Button(String(localized: "smart.apply")) { onApply() }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
            if let count = finding.params["count"] {
                Text("\(String(localized: "smart.count")): \(count)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding()
        .background(.gray.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
    }

    private var severityColor: Color {
        switch finding.severity {
        case .high: .red
        case .medium: .orange
        case .low: .blue
        }
    }
}

@MainActor
private struct PlanCard: View {
    let plan: SchedulePlan
    @Bindable var store: AppStore
    let onApplyStep: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(plan.kind == .bed ? String(localized: "smart.planBed") : String(localized: "smart.planWake"))
                .font(.subheadline.bold())
            Text("\(String(localized: "smart.planStep")) \(plan.nextStep)/\(plan.totalSteps)")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text("\(String(localized: "smart.planNextOn")): \(plan.nextOn.description)")
                .font(.caption)
                .foregroundStyle(.secondary)
            if plan.due(.today()) {
                Button(String(localized: "smart.planApplyStep")) { onApplyStep() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
            }
        }
        .padding()
        .background(.purple.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct TimelineBar: View {
    let timeline: ScheduleTimeline

    var body: some View {
        GeometryReader { geo in
            let width = max(geo.size.width, 1)
            let span = max(1, timeline.end - timeline.start)
            ZStack(alignment: .leading) {
                Rectangle().fill(.gray.opacity(0.15))
                ForEach(timeline.items, id: \.id) { item in
                    let x = CGFloat(item.start - timeline.start) / CGFloat(span) * width
                    let w = CGFloat(item.end - item.start) / CGFloat(span) * width
                    Rectangle()
                        .fill(color(of: item))
                        .frame(width: max(w, 2), height: 18)
                        .offset(x: x)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 9))
            .frame(height: 18)
        }
        .frame(height: 18)
    }

    private func color(of item: ScheduleTimelineItem) -> Color {
        switch item {
        case .task: .blue
        case .anchor(let kind, _, _, _): kind == .sleep ? .indigo : .green
        case .gap: .orange.opacity(0.6)
        }
    }
}

private extension ScheduleTimelineItem {
    var id: String {
        switch self {
        case .task(let task, let start, _): "task_\(task.id)_\(start)"
        case .anchor(let kind, let start, _, let label): "anchor_\(kind)_\(start)_\(label ?? "")"
        case .gap(let start, let end): "gap_\(start)_\(end)"
        }
    }
}

@MainActor
private struct TimelineRow: View {
    let item: ScheduleTimelineItem

    var body: some View {
        HStack {
            Text("\(format(item.start)) - \(format(item.end))")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            switch item {
            case .task(let task, _, _):
                Text("\(task.emoji) \(task.name)")
            case .anchor(let kind, _, _, let label):
                Text(kind == .sleep ? String(localized: "smart.sleep") : "\(String(localized: "smart.school")): \(label ?? "")")
            case .gap:
                Text("smart.freeTime").foregroundStyle(.orange)
            }
            Spacer()
        }
        .font(.caption)
    }

    private func format(_ minute: Int) -> String {
        String(format: "%02d:%02d", floorMod(minute, 1440) / 60, floorMod(minute, 1440) % 60)
    }
}

// MARK: - DraftEditorView: chỉnh tay các DraftItem rồi merge vào state

@MainActor
struct DraftEditorView: View {
    @Bindable var store: AppStore
    @State private var draft: ScheduleDraft
    let onChange: (ScheduleDraft) -> Void
    @Environment(\.dismiss) private var dismiss

    init(store: AppStore, draft: ScheduleDraft, onChange: @escaping (ScheduleDraft) -> Void) {
        self._store = Bindable(wrappedValue: store)
        self._draft = State(wrappedValue: draft)
        self.onChange = onChange
    }

    var body: some View {
        List {
            ForEach($draft.items, id: \.key) { $item in
                HStack {
                    Toggle("", isOn: $item.selected).labelsHidden()
                    VStack(alignment: .leading) {
                        Text(item.name.isEmpty ? item.kind.rawValue : item.name)
                            .font(.subheadline.bold())
                        Text("\(item.kind.rawValue) • \(item.start.description) • \(item.durationMin)p")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle(String(localized: "smart.draft"))
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(String(localized: "smart.draftApply")) {
                    let before = ScheduleState(tasks: store.tasksForActiveProfile, anchors: store.anchors)
                    if let merged = try? draft.merge(store.activeProfileId, before) {
                        for task in merged.tasks { store.upsertTask(task) }
                        store.saveAnchors(merged.anchors)
                    }
                    onChange(draft)
                    dismiss()
                }
            }
            ToolbarItem(placement: .cancellationAction) {
                Button(String(localized: "common.close")) { dismiss() }
            }
        }
    }
}
