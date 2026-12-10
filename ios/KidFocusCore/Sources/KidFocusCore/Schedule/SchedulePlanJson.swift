// Port của data/schedule/SchedulePlanJson.kt

import Foundation

public enum SchedulePlanJson {
    public static func toMap(_ plan: SchedulePlan) -> [String: Any] {
        [
            "kind": plan.kind.rawValue,
            "startedOn": plan.startedOn.description,
            "target": plan.target.description,
            "initial": Dictionary(uniqueKeysWithValues: plan.initial.map { ($0.key.name, $0.value.description) }),
            "nextStep": plan.nextStep,
            "nextOn": plan.nextOn.description,
        ]
    }

    public static func fromMap(_ raw: [String: Any]) throws -> SchedulePlan {
        guard let kindRaw = raw["kind"] as? String,
              let kind = PlanKind(rawValue: kindRaw),
              let startedOn = try? CalendarDate.parse(raw["startedOn"] as? String ?? ""),
              let initialRaw = raw["initial"] as? [String: String],
              let target = try? ClockTime.parse(raw["target"] as? String ?? ""),
              let nextStep = (raw["nextStep"] as? NSNumber)?.intValue,
              let nextOn = try? CalendarDate.parse(raw["nextOn"] as? String ?? "") else {
            throw ScheduleValidationError.invalidPlan("plan map")
        }
        var initial: [DayOfWeek: ClockTime] = [:]
        for (dayName, timeText) in initialRaw {
            guard let day = DayOfWeek(name: dayName) else {
                throw ScheduleValidationError.invalidPlan("plan initial day \(dayName)")
            }
            initial[day] = try ClockTime.parse(timeText)
        }
        let plan = SchedulePlan(
            kind: kind, startedOn: startedOn, initial: initial, target: target,
            nextStep: nextStep, nextOn: nextOn)
        try plan.validate()
        return plan
    }

    public static func encode(_ plan: SchedulePlan) throws -> String {
        let data = try JSONSerialization.data(withJSONObject: toMap(plan), options: [.sortedKeys])
        guard let json = String(data: data, encoding: .utf8) else {
            throw ScheduleValidationError.invalidPlan("encode plan")
        }
        return json
    }

    public static func decode(_ raw: String) throws -> SchedulePlan {
        guard let data = raw.data(using: .utf8),
              let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ScheduleValidationError.invalidPlan("decode plan")
        }
        return try fromMap(object)
    }
}
