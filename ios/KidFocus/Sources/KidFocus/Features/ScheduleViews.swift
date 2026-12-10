// ScheduleViews — DailySchedule (CRUD task + anchors), QuickSchedule, TaskEdit
// (port DailyScheduleScreen + QuickScheduleScreen + TaskEditScreen của Android, bản native gọn).

import KidFocusCore
import SwiftUI

// MARK: - DailyScheduleView: danh sách task + anchors (wake/bed/commute)

@MainActor
struct DailyScheduleView: View {
    @Bindable var store: AppStore
    let notifications: NotificationManager
    @State private var editingTask: ScheduledTask?
    @State private var showAddTask = false

    var body: some View {
        List {
            anchorsSection
            tasksSection
        }
        .navigationTitle(String(localized: "schedule.title"))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    editingTask = ScheduledTask(
                        id: ScheduleIds.newId(), taskType: .custom, name: "", emoji: "⭐",
                        hour: 18, minute: 0, daysOfWeek: TaskType.allDays,
                        focusDurationMinutes: 25, breakDurationMinutes: 5,
                        childProfileId: store.activeProfileId
                    )
                    showAddTask = true
                } label: {
                    Label(String(localized: "schedule.addTask"), systemImage: "plus")
                }
            }
        }
        .sheet(isPresented: $showAddTask) {
            if let task = editingTask {
                NavigationStack {
                    TaskEditView(store: store, task: task) { saved in
                        store.upsertTask(saved)
                        notifications.rescheduleAll(store: store)
                    }
                }
            }
        }
    }

    private var anchorsSection: some View {
        Section(String(localized: "schedule.anchors")) {
            AnchorRow(
                title: String(localized: "schedule.wake"),
                time: store.anchors.wake[todayDow()]
            ) { newTime in
                var anchors = store.anchors
                var wake = anchors.wake
                wake[todayDow()] = newTime
                anchors.wake = wake
                store.saveAnchors(anchors)
            }
            AnchorRow(
                title: String(localized: "schedule.bed"),
                time: store.anchors.bed[todayDow()]
            ) { newTime in
                var anchors = store.anchors
                var bed = anchors.bed
                bed[todayDow()] = newTime
                anchors.bed = bed
                store.saveAnchors(anchors)
            }
            HStack {
                Text("schedule.commute")
                Spacer()
                Stepper("\(store.anchors.commuteMinutes) \(String(localized: "schedule.minutes"))",
                        value: Binding(
                            get: { store.anchors.commuteMinutes },
                            set: { newValue in
                                var anchors = store.anchors
                                anchors.commuteMinutes = min(max(newValue, 0), 180)
                                store.saveAnchors(anchors)
                            }
                        ), in: 0...180, step: 5)
            }
        }
    }

    private func todayDow() -> DayOfWeek {
        let raw = Calendar.current.component(.weekday, from: Date())
        return (try? DayCodec.fromCalendar(raw)) ?? .monday
    }

    private var tasksSection: some View {
        Section(String(localized: "schedule.tasks")) {
            ForEach(store.tasksForActiveProfile) { task in
                TaskRow(task: task) {
                    editingTask = task
                    showAddTask = true
                } onToggle: {
                    var updated = task
                    updated.enabled.toggle()
                    store.upsertTask(updated)
                    notifications.rescheduleAll(store: store)
                } onDelete: {
                    store.deleteTask(task.id)
                    notifications.rescheduleAll(store: store)
                }
            }
        }
    }
}

@MainActor
private struct AnchorRow: View {
    let title: String
    let time: ClockTime?
    let onPick: (ClockTime) -> Void
    @State private var date = Date()

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            DatePicker("", selection: Binding(get: {
                date
            }, set: { newDate in
                date = newDate
                let c = Calendar.current.dateComponents([.hour, .minute], from: newDate)
                onPick(ClockTime(hour: c.hour ?? 0, minute: c.minute ?? 0))
            }), displayedComponents: .hourAndMinute)
            .labelsHidden()
        }
        .onAppear {
            if let time {
                var comps = DateComponents()
                comps.hour = time.hour
                comps.minute = time.minute
                date = Calendar.current.date(from: comps) ?? Date()
            }
        }
    }
}

@MainActor
private struct TaskRow: View {
    let task: ScheduledTask
    let onEdit: () -> Void
    let onToggle: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(task.emoji).font(.title2)
            VStack(alignment: .leading, spacing: 2) {
                Text(task.name).font(.subheadline.bold())
                Text("\(task.timeFormatted) • \(task.focusDurationMinutes)p • \(task.taskType.displayName)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Toggle("", isOn: Binding(get: { task.enabled }, set: { _ in onToggle() }))
                .labelsHidden()
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onEdit)
        .swipeActions {
            Button(role: .destructive, action: onDelete) {
                Label(String(localized: "common.delete"), systemImage: "trash")
            }
        }
    }
}

// MARK: - TaskEditView: form CRUD một task

@MainActor
struct TaskEditView: View {
    @Bindable var store: AppStore
    @State private var task: ScheduledTask
    let onSave: (ScheduledTask) -> Void
    @Environment(\.dismiss) private var dismiss

    init(store: AppStore, task: ScheduledTask, onSave: @escaping (ScheduledTask) -> Void) {
        self._store = Bindable(wrappedValue: store)
        self._task = State(wrappedValue: task)
        self.onSave = onSave
    }

    var body: some View {
        Form {
            Section(String(localized: "task.edit.info")) {
                TextField(String(localized: "task.edit.name"), text: $task.name)
                Picker(String(localized: "task.edit.type"), selection: $task.taskType) {
                    ForEach(TaskType.allCases, id: \.rawValue) { type in
                        Text("\(type.emoji) \(type.displayName)").tag(type)
                    }
                }
                TextField(String(localized: "task.edit.emoji"), text: $task.emoji)
                    .frame(width: 80)
            }
            Section(String(localized: "task.edit.time")) {
                DatePicker(String(localized: "task.edit.start"), selection: Binding(get: {
                    task.dateValue
                }, set: { newDate in
                    let c = Calendar.current.dateComponents([.hour, .minute], from: newDate)
                    task.hour = c.hour ?? task.hour
                    task.minute = c.minute ?? task.minute
                }), displayedComponents: .hourAndMinute)
                .labelsHidden()
                Stepper("\(task.focusDurationMinutes) \(String(localized: "schedule.minutes"))",
                        value: $task.focusDurationMinutes, in: 5...120, step: 5)
                Stepper("\(task.breakDurationMinutes) \(String(localized: "schedule.minutes"))",
                        value: $task.breakDurationMinutes, in: 0...30, step: 5)
            }
            Section(String(localized: "task.edit.days")) {
                DayPicker(selection: $task.daysOfWeek)
            }
            Section {
                Toggle(String(localized: "task.edit.enabled"), isOn: $task.enabled)
            }
        }
        .navigationTitle(task.isCustom ? String(localized: "task.edit.titleNew") : String(localized: "task.edit.title"))
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(String(localized: "common.save")) {
                    var t = task
                    t.name = t.name.trimmingCharacters(in: .whitespaces)
                    t.isCustom = t.taskType == .custom
                    onSave(t)
                    dismiss()
                }
                .disabled(task.name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            ToolbarItem(placement: .cancellationAction) {
                Button(String(localized: "common.cancel")) { dismiss() }
            }
        }
    }
}

private extension ScheduledTask {
    var dateValue: Date {
        var comps = DateComponents()
        comps.hour = hour
        comps.minute = minute
        return Calendar.current.date(from: comps) ?? Date()
    }
}

@MainActor
private struct DayPicker: View {
    @Binding var selection: Set<Int>
    private let labels = ["CN", "T2", "T3", "T4", "T5", "T6", "T7"]

    var body: some View {
        HStack(spacing: 8) {
            ForEach(1...7, id: \.self) { day in
                Button {
                    if selection.contains(day) { selection.remove(day) } else { selection.insert(day) }
                } label: {
                    Text(labels[day - 1])
                        .font(.caption.bold())
                        .frame(width: 36, height: 36)
                        .background(selection.contains(day) ? Color.accentColor : .gray.opacity(0.15), in: Circle())
                        .foregroundStyle(selection.contains(day) ? .white : .primary)
                }
            }
        }
    }
}

// MARK: - QuickScheduleView: tạo nhanh một task lặp trong ngày

@MainActor
struct QuickScheduleView: View {
    @Bindable var store: AppStore
    let notifications: NotificationManager
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var taskType: TaskType = .homework
    @State private var hour = 18
    @State private var minute = 0
    @State private var focusMinutes = 25
    @State private var days: Set<Int> = TaskType.weekdays

    var body: some View {
        NavigationStack {
            Form {
                Section(String(localized: "quick.title")) {
                    TextField(String(localized: "task.edit.name"), text: $name)
                    Picker(String(localized: "task.edit.type"), selection: $taskType) {
                        ForEach(TaskType.allCases, id: \.rawValue) { type in
                            Text("\(type.emoji) \(type.displayName)").tag(type)
                        }
                    }
                    DatePicker(String(localized: "task.edit.start"), selection: Binding(get: {
                        var comps = DateComponents()
                        comps.hour = hour
                        comps.minute = minute
                        return Calendar.current.date(from: comps) ?? Date()
                    }, set: { newDate in
                        let c = Calendar.current.dateComponents([.hour, .minute], from: newDate)
                        hour = c.hour ?? hour
                        minute = c.minute ?? minute
                    }), displayedComponents: .hourAndMinute)
                    Stepper("\(focusMinutes) \(String(localized: "schedule.minutes"))", value: $focusMinutes, in: 5...120, step: 5)
                    DayPicker(selection: $days)
                }
            }
            .navigationTitle(String(localized: "quick.title"))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "common.save")) {
                        let task = ScheduledTask(
                            id: ScheduleIds.newId(),
                            taskType: taskType,
                            name: name.trimmingCharacters(in: .whitespaces).isEmpty ? taskType.displayName : name.trimmingCharacters(in: .whitespaces),
                            emoji: taskType.emoji,
                            hour: hour, minute: minute, daysOfWeek: days,
                            focusDurationMinutes: focusMinutes,
                            breakDurationMinutes: store.settings.breakDurationMinutes,
                            isCustom: taskType == .custom,
                            childProfileId: store.activeProfileId
                        )
                        store.upsertTask(task)
                        notifications.rescheduleAll(store: store)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || days.isEmpty)
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "common.cancel")) { dismiss() }
                }
            }
        }
    }
}
