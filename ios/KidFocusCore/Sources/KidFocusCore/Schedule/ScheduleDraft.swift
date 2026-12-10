// Port của domain/schedule/ApplyScheduleUseCase.kt (phần ScheduleState) và ScheduleDraft.kt

import Foundation

public struct ScheduleState: Sendable, Equatable {
    public var tasks: [ScheduledTask]
    public var anchors: ScheduleAnchors

    public init(tasks: [ScheduledTask], anchors: ScheduleAnchors) {
        self.tasks = tasks
        self.anchors = anchors
    }
}

public enum DraftKind: String, Sendable {
    case task = "TASK"
    case wake = "WAKE"
    case bed = "BED"
    case school = "SCHOOL"
}

public struct DraftItem: Sendable, Equatable {
    public var key: String
    public var kind: DraftKind
    public var days: Set<DayOfWeek>
    public var start: ClockTime
    public var name: String
    public var taskType: TaskType
    public var emoji: String
    public var durationMin: Int
    public var end: ClockTime?
    public var confidence: Double
    public var source: String
    public var selected: Bool
    public var taskId: Int64

    public init(
        key: String,
        kind: DraftKind,
        days: Set<DayOfWeek>,
        start: ClockTime,
        name: String = "",
        taskType: TaskType = .custom,
        emoji: String = "",
        durationMin: Int = 30,
        end: ClockTime? = nil,
        confidence: Double = 1.0,
        source: String = "",
        selected: Bool? = nil,
        taskId: Int64 = 0
    ) {
        self.key = key
        self.kind = kind
        self.days = days
        self.start = start
        self.name = name
        self.taskType = taskType
        self.emoji = emoji
        self.durationMin = durationMin
        self.end = end
        self.confidence = confidence
        self.source = source
        self.selected = selected ?? (confidence >= 0.6)
        self.taskId = taskId
    }

    public func validate() throws {
        guard !days.isEmpty, confidence.isFinite, (0.0...1.0).contains(confidence) else {
            throw ScheduleValidationError.invalidPlan("draft item \(key)")
        }
        if kind == .task {
            guard taskId > 0, !name.isBlank, name.utf16.count <= 60, (5...120).contains(durationMin) else {
                throw ScheduleValidationError.invalidPlan("draft task \(key)")
            }
        }
        if kind == .school {
            guard !name.isBlank, name.utf16.count <= 60, let end, end != start else {
                throw ScheduleValidationError.invalidPlan("draft school \(key)")
            }
        }
    }

    public func toTask(_ profileId: String) throws -> ScheduledTask {
        guard kind == .task else {
            throw ScheduleValidationError.invalidPlan("not a task item")
        }
        try validate()
        return ScheduledTask(
            id: taskId,
            taskType: taskType,
            name: name,
            emoji: emoji,
            hour: start.hour,
            minute: start.minute,
            daysOfWeek: DayCodec.toCalendar(days),
            focusDurationMinutes: durationMin,
            breakDurationMinutes: 0,
            isCustom: taskType == .custom,
            childProfileId: profileId
        )
    }
}

private extension String {
    var isBlank: Bool { trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

public struct ScheduleDraft: Sendable, Equatable {
    public var items: [DraftItem]
    public var questions: [String]

    public init(items: [DraftItem], questions: [String]) {
        self.items = items
        self.questions = questions
    }

    public func changes(_ profileId: String, _ before: ScheduleState) throws -> [ScheduleChange] {
        // Hai hàng sửa giờ cùng loại không bao giờ được ghi đè lặng lên nhau.
        for kind in [DraftKind.wake, DraftKind.bed] {
            let times = items
                .filter { $0.selected && $0.kind == kind }
                .flatMap { item in item.days.map { ($0, item.start) } }
            let grouped = Dictionary(grouping: times, by: { $0.0 })
            for rows in grouped.values where Set(rows.map { $0.1 }).count != 1 {
                throw ScheduleValidationError.invalidPlan("Conflicting anchor times")
            }
        }
        var anchors = before.anchors
        var additions: [ScheduleChange] = []
        for item in items where item.selected {
            try item.validate()
            switch item.kind {
            case .task:
                additions.append(.addTask(try item.toTask(profileId)))
            case .wake:
                for day in item.days { anchors.wake[day] = item.start }
            case .bed:
                for day in item.days { anchors.bed[day] = item.start }
            case .school:
                guard let end = item.end else {
                    throw ScheduleValidationError.invalidPlan("school without end")
                }
                let block = Block(days: item.days, start: item.start, end: end, label: item.name)
                if !anchors.school.contains(block) {
                    anchors.school.append(block)
                }
            }
        }
        if anchors != before.anchors {
            additions.append(.setAnchors(anchors))
        }
        return additions
    }

    public func merge(_ profileId: String, _ before: ScheduleState) throws -> ScheduleState {
        var merged = before
        for change in try changes(profileId, before) {
            switch change {
            case .addTask(let task):
                merged.tasks.append(task)
            case .setAnchors(let newAnchors):
                merged.anchors = newAnchors
            case .setBed, .setWake, .removeTask, .moveTask, .resizeTask:
                throw ScheduleValidationError.invalidPlan("Unexpected import change")
            }
        }
        merged.tasks.sort { $0.id < $1.id }
        return merged
    }

    /// Cảnh báo theo từng hàng nhập: chỉ gán các finding MỚI do thay đổi gây ra.
    public func warnings(_ profileId: String, _ before: ScheduleState, _ ageBand: String) -> [String: Set<RuleId>] {
        func counts(_ state: ScheduleState) -> [Finding: Int] {
            let advisor = ScheduleAdvisor()
            let findings = advisor.advise(state.tasks, state.anchors, ageBand)
                .filter { $0.ruleId == .overlap || $0.ruleId == .sleepShort }
            var result: [Finding: Int] = [:]
            for finding in findings {
                let key = Finding(
                    ruleId: finding.ruleId, severity: finding.severity, days: finding.days,
                    taskIds: finding.taskIds, params: finding.params, suggestion: nil)
                result[key, default: 0] += 1
            }
            return result
        }
        let baseline = counts(before)
        let merged = (try? merge(profileId, before)) ?? before
        let introduced = counts(merged).filter { baseline[$0.key] ?? 0 < $0.value }.keys
        // Chạy advisor một lần cho toàn bộ state thay vì mỗi hàng (tối đa 74 hàng).
        let intervals = Dictionary(uniqueKeysWithValues: DayOfWeek.allCases.map {
            ($0, intervalsForDay(merged.tasks, merged.anchors, $0))
        })
        var result: [String: Set<RuleId>] = [:]
        for item in items where item.selected {
            let school = item.kind == .school
                ? item.end.map { Block(days: item.days, start: item.start, end: $0, label: item.name) }
                : nil
            let rules: Set<RuleId> = Set(introduced.compactMap { finding -> RuleId? in
                switch item.kind {
                case .task:
                    return finding.taskIds.contains(item.taskId) ? finding.ruleId : nil
                case .bed:
                    return finding.ruleId == .sleepShort
                        && finding.days.contains(where: { before.anchors.bed[$0] != item.start && item.days.contains($0) })
                        ? finding.ruleId : nil
                case .wake:
                    return finding.ruleId == .sleepShort
                        && finding.days.contains(where: { before.anchors.wake[$0.plus(1)] != item.start && item.days.contains($0.plus(1)) })
                        ? finding.ruleId : nil
                case .school:
                    guard let school, !before.anchors.school.contains(school),
                          finding.ruleId == .overlap, finding.taskIds.count == 1,
                          finding.days.contains(where: { day in
                              let rows = intervals[day] ?? []
                              return rows.contains(where: { block in
                                  block.school == school && rows.contains(where: { task in
                                      if let taskId = task.taskId, finding.taskIds.contains(taskId) {
                                          return block.start < task.end && task.start < block.end
                                              && max(block.start, task.start) < 1440 && min(block.end, task.end) > 0
                                      }
                                      return false
                                  })
                              })
                          }) else { return nil }
                    return finding.ruleId
                }
            })
            result[item.key] = rules
        }
        return result
    }
}

/// Port của ScheduleDraftMapper: parse và validate lại dữ liệu trả về từ callable (không cần mạng).
public enum ScheduleDraftMapper {
    public enum ParseError: Error, Equatable {
        case aiParseFailed
    }

    private static let dayNames = ["MON", "TUE", "WED", "THU", "FRI", "SAT", "SUN"]

    /// `raw` là map đọc từ JSON của Functions; `newId` được inject để test tất định.
    public static func fromMap(_ raw: [String: Any], newId: () -> Int64 = ScheduleIds.newId) throws -> ScheduleDraft {
        func map(_ value: Any?) throws -> [String: Any] {
            guard let dict = value as? [String: Any] else { throw ParseError.aiParseFailed }
            return dict
        }
        func list(_ value: Any?) throws -> [Any] {
            guard let array = value as? [Any] else { throw ParseError.aiParseFailed }
            return array
        }
        func text(_ value: Any?, min: Int, max: Int) throws -> String {
            guard let string = value as? String else { throw ParseError.aiParseFailed }
            let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
            // Kotlin dùng String.length (đơn vị UTF-16).
            guard trimmed.utf16.count >= min, string.utf16.count <= max else { throw ParseError.aiParseFailed }
            return trimmed
        }
        func time(_ value: Any?) throws -> ClockTime {
            guard let string = value as? String else { throw ParseError.aiParseFailed }
            return try ClockTime.parse(string)
        }
        func days(_ value: Any?) throws -> Set<DayOfWeek> {
            let names = try list(value)
            guard (1...7).contains(names.count), Set(names.map { "\($0)" }).count == names.count else {
                throw ParseError.aiParseFailed
            }
            var result: Set<DayOfWeek> = []
            for name in names {
                guard let name = name as? String,
                      let index = dayNames.firstIndex(of: name) else { throw ParseError.aiParseFailed }
                result.insert(DayOfWeek(rawValue: index + 1)!)
            }
            return result
        }

        let anchors = try map(raw["anchors"])
        var items: [DraftItem] = []
        for (field, kind) in [("wake", DraftKind.wake), ("bed", DraftKind.bed)] {
            for (day, value) in try map(anchors[field]) {
                let daySet = try days([day])
                items.append(DraftItem(
                    key: "\(field):\(day)", kind: kind, days: daySet, start: try time(value)))
            }
        }
        let schools = try list(anchors["school"])
        guard schools.count <= 30 else { throw ParseError.aiParseFailed }
        for (index, rawBlock) in schools.enumerated() {
            let block = try map(rawBlock)
            items.append(DraftItem(
                key: "school:\(index)", kind: .school, days: try days(block["days"]),
                start: try time(block["start"]),
                name: try text(block["label"], min: 1, max: 60),
                end: try time(block["end"])))
        }
        let tasks = try list(raw["tasks"])
        guard tasks.count <= 30 else { throw ParseError.aiParseFailed }
        for (index, rawTask) in tasks.enumerated() {
            let task = try map(rawTask)
            guard let duration = (task["durationMin"] as? NSNumber)?.doubleValue,
                  duration == Double(Int(duration)) else { throw ParseError.aiParseFailed }
            guard let confidence = (task["confidence"] as? NSNumber)?.doubleValue else {
                throw ParseError.aiParseFailed
            }
            let type = try text(task["taskType"], min: 1, max: 60)
            items.append(DraftItem(
                key: "task:\(index)", kind: .task, days: try days(task["days"]),
                start: try time(task["start"]),
                name: try text(task["name"], min: 1, max: 60),
                taskType: TaskType(rawValue: type) ?? .custom,
                emoji: try text(task["emoji"], min: 0, max: 16),
                durationMin: Int(duration),
                confidence: confidence,
                source: try text(task["source"], min: 0, max: 2000),
                taskId: newId()))
        }
        for item in items { try item.validate() }
        let questions = try list(raw["questions"])
        guard questions.count <= 30 else { throw ParseError.aiParseFailed }
        return ScheduleDraft(items: items, questions: try questions.map { try text($0, min: 1, max: 300) })
    }
}
