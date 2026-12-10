// Port của data/schedule/ScheduleJson.kt (phần thuần: anchors map <-> object, encode/decode JSON).

import Foundation

public enum ScheduleJson {
    /// Map dùng để lên cloud (Firestore) — key là tên ngày tiếng Anh như Android.
    public static func anchorsMap(_ anchors: ScheduleAnchors) -> [String: Any] {
        [
            "wake": Dictionary(uniqueKeysWithValues: anchors.wake.map { ($0.key.name, $0.value.description) }),
            "bed": Dictionary(uniqueKeysWithValues: anchors.bed.map { ($0.key.name, $0.value.description) }),
            "school": anchors.school.map { block in
                [
                    "days": block.days.sorted().map { $0.name },
                    "start": block.start.description,
                    "end": block.end.description,
                    "label": block.label,
                ] as [String: Any]
            },
            "commuteMinutes": anchors.commuteMinutes,
        ]
    }

    public static func anchorsFromMap(_ map: [String: Any]) throws -> ScheduleAnchors {
        func times(_ key: String) throws -> [DayOfWeek: ClockTime] {
            guard let raw = map[key] as? [String: Any] else { return [:] }
            var result: [DayOfWeek: ClockTime] = [:]
            for (dayName, value) in raw {
                guard let day = DayOfWeek(name: dayName), let text = value as? String else {
                    throw ScheduleValidationError.invalidPlan("anchor \(key)/\(dayName)")
                }
                result[day] = try ClockTime.parse(text)
            }
            return result
        }
        let school: [Block] = try (map["school"] as? [[String: Any]] ?? []).map { block in
            guard let dayNames = block["days"] as? [String],
                  let startText = block["start"] as? String,
                  let endText = block["end"] as? String,
                  let label = block["label"] as? String else {
                throw ScheduleValidationError.invalidPlan("school block")
            }
            var days: Set<DayOfWeek> = []
            for name in dayNames {
                guard let day = DayOfWeek(name: name) else {
                    throw ScheduleValidationError.invalidPlan("school day \(name)")
                }
                days.insert(day)
            }
            return Block(
                days: days,
                start: try ClockTime.parse(startText),
                end: try ClockTime.parse(endText),
                label: label
            )
        }
        let commute = (map["commuteMinutes"] as? NSNumber)?.intValue ?? 0
        let anchors = ScheduleAnchors(
            wake: try times("wake"),
            bed: try times("bed"),
            school: school,
            commuteMinutes: commute
        )
        try anchors.validate()
        return anchors
    }

    public static func encodeAnchors(_ anchors: ScheduleAnchors) throws -> String {
        let data = try JSONSerialization.data(withJSONObject: anchorsMap(anchors), options: [.sortedKeys])
        guard let json = String(data: data, encoding: .utf8) else {
            throw ScheduleValidationError.invalidPlan("encode anchors")
        }
        return json
    }

    public static func decodeAnchors(_ json: String) throws -> ScheduleAnchors {
        guard let data = json.data(using: .utf8),
              let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ScheduleValidationError.invalidPlan("decode anchors")
        }
        return try anchorsFromMap(object)
    }
}

extension DayOfWeek {
    /// Tên Anh viết hoa dùng trên wire: MONDAY ... SUNDAY.
    var name: String {
        switch self {
        case .monday: "MONDAY"
        case .tuesday: "TUESDAY"
        case .wednesday: "WEDNESDAY"
        case .thursday: "THURSDAY"
        case .friday: "FRIDAY"
        case .saturday: "SATURDAY"
        case .sunday: "SUNDAY"
        }
    }

    init?(name: String) {
        switch name {
        case "MONDAY": self = .monday
        case "TUESDAY": self = .tuesday
        case "WEDNESDAY": self = .wednesday
        case "THURSDAY": self = .thursday
        case "FRIDAY": self = .friday
        case "SATURDAY": self = .saturday
        case "SUNDAY": self = .sunday
        default: return nil
        }
    }
}
