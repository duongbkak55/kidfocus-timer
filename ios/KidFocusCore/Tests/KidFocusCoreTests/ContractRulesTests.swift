// Test cho Contract/ContractRules.swift — chạy đúng golden fixture
// shared/contract/fixtures/core-rules.json của shared/contract/test/contract-golden.test.js.

import Foundation
import Testing
@testable import KidFocusCore

struct ContractRulesTests {

    static var fixture: [String: SyncValue] {
        get throws {
            let url = URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent().deletingLastPathComponent()
                .deletingLastPathComponent().deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("shared/contract/fixtures/core-rules.json")
            let data = try Data(contentsOf: url)
            return try #require(SyncValue.fromJSON(try JSONSerialization.jsonObject(with: data)).objectValue)
        }
    }

    static func cases(_ rule: String) throws -> [[String: SyncValue]] {
        try fixture["cases"]?.arrayValue?.compactMap { $0.objectValue }.filter { $0["rule"]?.stringValue == rule } ?? []
    }

    @Test func fixtureIsWellFormed() throws {
        let fx = try Self.fixture
        #expect(fx["schemaVersion"] == .int(1))
        let cases = try #require(fx["cases"]?.arrayValue)
        #expect(cases.count >= 20)
        for c in cases {
            let o = try #require(c.objectValue)
            #expect(o["id"]?.stringValue != nil && o["rule"]?.stringValue != nil && o["expected"] != nil)
        }
    }

    @Test func dailyGoalSingleDefaultClamp30to240() throws {
        for c in try Self.cases("dailyGoal") {
            let input = c["input"]?.objectValue ?? [:]
            let expected = try #require(c["expected"]?.intValue)
            #expect(ContractRules.dailyGoalMinutes(input) == Int(expected))
            // Parser của sync v2 phải agree — đây là thứ màn Settings đọc
            #expect(SyncV2.parseSettings(input)["dailyGoalMinutes"] == .int(expected))
        }
    }

    @Test func goalProgressClampedTo01() throws {
        for c in try Self.cases("goalProgress") {
            let input = try #require(c["input"]?.objectValue)
            let expected = try #require(c["expected"]?.doubleValue)
            let got = ContractRules.goalProgress(minutes: input["minutes"], goal: input["goal"])
            #expect(got == expected)
        }
    }

    @Test func focusMinutesFloorOfSumBreaksExcluded() throws {
        for c in try Self.cases("focusMinutes") {
            let input = try #require(c["input"]?.objectValue)
            let sessions = try #require(input["sessions"]?.arrayValue)
            let expected = try #require(c["expected"]?.intValue)
            #expect(ContractRules.focusMinutes(sessions) == Int(expected))
        }
    }

    @Test func streakConsecutiveDaysEndingTodayOrYesterday() throws {
        for c in try Self.cases("streak") {
            let input = try #require(c["input"]?.objectValue)
            let completed = input["completed"]?.arrayValue?.compactMap(\.stringValue) ?? []
            let today = try #require(input["today"]?.stringValue)
            let expected = try #require(c["expected"]?.intValue)
            #expect(ContractRules.streakDays(completed, today) == Int(expected))

            // Cùng một streak khi suy ra từ completion docs ( như Android RoutineInsights)
            var rows: [SyncParsed] = completed.map { date in
                SyncParsed(
                    id: "r_\(date)",
                    entity: ["routineId": .int(1), "occurrenceDate": .string(date), "status": .string("ON_TIME")],
                    updatedAtMillis: 0, deviceId: "t", deleted: false
                )
            }
            // Tombstone và bản ghi trùng không được đổi streak
            rows.append(SyncParsed(
                id: "tomb", entity: ["routineId": .int(2), "occurrenceDate": .string(today), "status": .string("ON_TIME")],
                updatedAtMillis: 0, deviceId: "t", deleted: true
            ))
            if let first = completed.first {
                rows.append(SyncParsed(
                    id: "dup", entity: ["routineId": .int(2), "occurrenceDate": .string(first), "status": .string("LATE")],
                    updatedAtMillis: 0, deviceId: "t", deleted: false
                ))
            }
            #expect(ContractRules.streakFromCompletions(rows, today) == Int(expected))
        }
    }

    @Test func difficultyThreeLevelsCycleAndEngineMapping() throws {
        for c in try Self.cases("difficultyName") {
            #expect(ContractRules.difficultyName(c["input"]?.objectValue?["diff"]) == c["expected"]?.stringValue)
        }
        for c in try Self.cases("nextDifficulty") {
            #expect(ContractRules.nextDifficulty(c["input"]?.objectValue?["diff"]) == Int(c["expected"]?.intValue ?? -1))
        }
        for c in try Self.cases("engineLevel") {
            #expect(ContractRules.engineLevel(c["input"]?.objectValue?["diff"]) == Int(c["expected"]?.intValue ?? -1))
        }
    }

    @Test func taskOnDateUsesCalendarEncoding() throws {
        for c in try Self.cases("taskOnDate") {
            let input = try #require(c["input"]?.objectValue)
            let expected = try #require(c["expected"]?.boolValue as Bool?)
            let got = ContractRules.taskOnDate(input["daysOfWeek"], input["date"]?.stringValue ?? "")
            #expect(got == expected)
        }
    }

    @Test func routineOnDateUsesIsoMaskMondayBit0() throws {
        for c in try Self.cases("routineOnDate") {
            let input = try #require(c["input"]?.objectValue)
            let expected = try #require(c["expected"]?.boolValue as Bool?)
            let got = ContractRules.routineOnDate(input["repeatDaysMask"], input["date"]?.stringValue ?? "")
            #expect(got == expected)
        }
    }

    @Test func guestMergeFollowsLww() throws {
        for c in try Self.cases("guestMerge") {
            let input = try #require(c["input"]?.objectValue)
            let expected = try #require(c["expected"]?.stringValue)
            func mk(_ x: SyncValue?) -> SyncParsed? {
                guard let o = x?.objectValue else { return nil }
                return SyncParsed(
                    id: "g",
                    entity: [:],
                    updatedAtMillis: o["updatedAtMillis"]?.intValue ?? 0,
                    deviceId: o["deviceId"]?.stringValue ?? "",
                    deleted: false
                )
            }
            let winner = SyncV2.pickWinner("sessions", mk(input["guest"]), mk(input["remote"]))
            #expect(winner.rawValue == expected)
        }
    }
}
