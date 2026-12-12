// RoutinesView — CRUD thói quen + check-off hôm nay + nhắc (port RoutineScreens) và
// Day Log CRUD (port DayLogScreens/DayLogsScreen). Tab "Routines" gộp cả hai như Android.

import KidFocusCore
import SwiftUI

@MainActor
struct RoutinesView: View {
    @Bindable var store: AppStore
    let notifications: NotificationManager
    @State private var showRoutineEditor = false
    @State private var editingRoutine: RoutineRecord?
    @State private var showDayLogEditor = false
    @State private var editingEntry: DayLogEntry?

    private var today: CalendarDate { .today() }

    var body: some View {
        NavigationStack {
            List {
                Section(String(localized: "routines.today")) {
                    ForEach(store.routinesForActiveProfile, id: \.id) { routine in
                        RoutineRow(
                            routine: routine,
                            status: store.routineStatus(routine, date: today),
                            deadline: String(format: "%02d:%02d", routine.deadlineMinutes / 60, routine.deadlineMinutes % 60)
                        ) {
                            store.completeRoutine(routine.id, date: today)
                            notifications.cancelRoutineReminder(routine.id)
                            notifications.scheduleRoutineReminder(routine, soundEnabled: store.settings.soundEnabled)
                        } onEdit: {
                            editingRoutine = routine
                            showRoutineEditor = true
                        }
                    }
                    .onDelete { indexSet in
                        for index in indexSet {
                            let routine = store.routinesForActiveProfile[index]
                            store.deleteRoutine(routine.id)
                            notifications.cancelRoutineReminder(routine.id)
                        }
                    }
                }
                Section {
                    Button {
                        editingRoutine = nil
                        showRoutineEditor = true
                    } label: {
                        Label(String(localized: "routines.add"), systemImage: "plus")
                    }
                }

                Section(String(localized: "daylog.title")) {
                    ForEach(store.dayLogForActiveProfile.suffix(20).reversed(), id: \.id) { entry in
                        DayLogRow(entry: entry) {
                            editingEntry = entry
                            showDayLogEditor = true
                        } onDelete: {
                            store.deleteDayLog(entry.id)
                        }
                    }
                    Button {
                        editingEntry = nil
                        showDayLogEditor = true
                    } label: {
                        Label(String(localized: "daylog.add"), systemImage: "plus")
                    }
                }
            }
            .navigationTitle(String(localized: "tab.routines"))
            .sheet(isPresented: $showRoutineEditor) {
                NavigationStack {
                    RoutineEditorView(store: store, routine: editingRoutine) { saved in
                        store.upsertRoutine(saved)
                        notifications.scheduleRoutineReminder(saved, soundEnabled: store.settings.soundEnabled)
                    }
                }
            }
            .sheet(isPresented: $showDayLogEditor) {
                NavigationStack {
                    DayLogEditorView(store: store, entry: editingEntry) { saved in
                        store.upsertDayLog(saved)
                    }
                }
            }
        }
    }
}

@MainActor
private struct RoutineRow: View {
    let routine: RoutineRecord
    let status: String
    let deadline: String
    let onComplete: () -> Void
    let onEdit: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(routine.emoji).font(.title2)
            VStack(alignment: .leading, spacing: 2) {
                Text(routine.title)
                    .font(.subheadline.bold())
                    .lineLimit(2)
                Text("\(String(localized: "routines.deadline")) \(deadline)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            Text(statusText)
                .font(.caption.bold())
                .foregroundStyle(statusColor)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            if status == "PENDING" || status == "MISSED" {
                Button(String(localized: "routines.done")) { onComplete() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onEdit)
    }

    private var statusText: String {
        switch status {
        case "ON_TIME": return String(localized: "routines.onTime")
        case "LATE": return String(localized: "routines.late")
        case "MISSED": return String(localized: "routines.missed")
        default: return String(localized: "routines.pending")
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

@MainActor
private struct RoutineEditorView: View {
    @Bindable var store: AppStore
    @State private var routine: RoutineRecord
    let onSave: (RoutineRecord) -> Void
    @Environment(\.dismiss) private var dismiss

    init(store: AppStore, routine: RoutineRecord?, onSave: @escaping (RoutineRecord) -> Void) {
        self._store = Bindable(wrappedValue: store)
        self._routine = State(wrappedValue: routine ?? RoutineRecord(
            title: "", deadlineMinutes: 8 * 60, repeatDaysMask: RoutineTime.everyDayMask,
            childProfileId: store.activeProfileId
        ))
        self.onSave = onSave
    }

    var body: some View {
        Form {
            Section(String(localized: "routines.edit.info")) {
                TextField(String(localized: "routines.edit.title"), text: $routine.title)
                TextField(String(localized: "task.edit.emoji"), text: $routine.emoji)
            }
            Section(String(localized: "routines.edit.deadline")) {
                DatePicker(String(localized: "routines.edit.deadlineTime"), selection: Binding(get: {
                    var comps = DateComponents()
                    comps.hour = routine.deadlineMinutes / 60
                    comps.minute = routine.deadlineMinutes % 60
                    return Calendar.current.date(from: comps) ?? Date()
                }, set: { newDate in
                    let c = Calendar.current.dateComponents([.hour, .minute], from: newDate)
                    routine.deadlineMinutes = (c.hour ?? 0) * 60 + (c.minute ?? 0)
                }), displayedComponents: .hourAndMinute)
                .labelsHidden()
                Stepper("\(routine.reminderMinutesBefore) \(String(localized: "schedule.minutes")) \(String(localized: "routines.remindBefore"))",
                        value: $routine.reminderMinutesBefore, in: 0...120, step: 5)
                DayMaskPicker(mask: $routine.repeatDaysMask)
            }
            Section {
                Toggle(String(localized: "task.edit.enabled"), isOn: $routine.enabled)
            }
        }
        .navigationTitle(String(localized: "routines.edit.title"))
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(String(localized: "common.save")) {
                    routine.title = routine.title.trimmingCharacters(in: .whitespaces)
                    onSave(routine)
                    dismiss()
                }
                .disabled(routine.title.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            ToolbarItem(placement: .cancellationAction) {
                Button(String(localized: "common.cancel")) { dismiss() }
            }
        }
    }
}

@MainActor
private struct DayMaskPicker: View {
    @Binding var mask: Int
    private let labels = ["T2", "T3", "T4", "T5", "T6", "T7", "CN"]

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<7, id: \.self) { index in
                let bit = 1 << index
                Button {
                    mask ^= bit
                } label: {
                    Text(labels[index])
                        .font(.caption.bold())
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .frame(maxWidth: .infinity, minHeight: 34, maxHeight: 34)
                        .background(mask & bit != 0 ? Color.accentColor : .gray.opacity(0.15), in: Circle())
                        .foregroundStyle(mask & bit != 0 ? .white : .primary)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Day Log

@MainActor
private struct DayLogRow: View {
    let entry: DayLogEntry
    let onEdit: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.name).font(.subheadline.bold())
                Text("\(entry.date.description) • \(String(format: "%02d:%02d", entry.startMinute / 60, entry.startMinute % 60))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(entry.category.rawValue)
                .font(.caption2)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(.gray.opacity(0.15), in: Capsule())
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

@MainActor
private struct DayLogEditorView: View {
    @Bindable var store: AppStore
    @State private var entry: DayLogEntry
    let onSave: (DayLogEntry) -> Void
    @Environment(\.dismiss) private var dismiss

    init(store: AppStore, entry: DayLogEntry?, onSave: @escaping (DayLogEntry) -> Void) {
        self._store = Bindable(wrappedValue: store)
        let now = Calendar.current.dateComponents([.hour, .minute], from: Date())
        self._entry = State(wrappedValue: entry ?? DayLogEntry(
            profileId: store.activeProfileId,
            date: .today(),
            taskId: nil,
            name: "",
            category: .other,
            startMinute: (now.hour ?? 18) * 60 + (now.minute ?? 0),
            endMinute: nil,
            source: .manual,
            createdAt: Int64(Date().timeIntervalSince1970 * 1000)
        ))
        self.onSave = onSave
    }

    var body: some View {
        Form {
            Section(String(localized: "daylog.edit.info")) {
                TextField(String(localized: "daylog.edit.name"), text: $entry.name)
                Picker(String(localized: "daylog.edit.category"), selection: $entry.category) {
                    ForEach(DayLogCategory.allCases, id: \.rawValue) { category in
                        Text(category.rawValue).tag(category)
                    }
                }
                Picker(String(localized: "daylog.edit.source"), selection: $entry.source) {
                    ForEach(DayLogSource.allCases, id: \.rawValue) { source in
                        Text(source.rawValue).tag(source)
                    }
                }
            }
            Section(String(localized: "daylog.edit.time")) {
                DatePicker(String(localized: "task.edit.start"), selection: Binding(get: {
                    var comps = DateComponents()
                    comps.hour = entry.startMinute / 60
                    comps.minute = entry.startMinute % 60
                    return Calendar.current.date(from: comps) ?? Date()
                }, set: { newDate in
                    let c = Calendar.current.dateComponents([.hour, .minute], from: newDate)
                    entry.startMinute = (c.hour ?? 0) * 60 + (c.minute ?? 0)
                }), displayedComponents: .hourAndMinute)
                .labelsHidden()
                Toggle(String(localized: "daylog.edit.hasEnd"), isOn: Binding(
                    get: { entry.endMinute != nil },
                    set: { on in
                        entry.endMinute = on ? min(entry.startMinute + 30, 1439) : nil
                    }
                ))
                if entry.endMinute != nil {
                    DatePicker(String(localized: "daylog.edit.end"), selection: Binding(get: {
                        var comps = DateComponents()
                        comps.hour = (entry.endMinute ?? 0) / 60
                        comps.minute = (entry.endMinute ?? 0) % 60
                        return Calendar.current.date(from: comps) ?? Date()
                    }, set: { newDate in
                        let c = Calendar.current.dateComponents([.hour, .minute], from: newDate)
                        entry.endMinute = (c.hour ?? 0) * 60 + (c.minute ?? 0)
                    }), displayedComponents: .hourAndMinute)
                    .labelsHidden()
                }
            }
        }
        .navigationTitle(String(localized: "daylog.edit.title"))
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(String(localized: "common.save")) {
                    var e = entry
                    e.name = e.name.trimmingCharacters(in: .whitespaces)
                    try? e.validate()
                    onSave(e)
                    dismiss()
                }
                .disabled(entry.name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            ToolbarItem(placement: .cancellationAction) {
                Button(String(localized: "common.cancel")) { dismiss() }
            }
        }
    }
}
