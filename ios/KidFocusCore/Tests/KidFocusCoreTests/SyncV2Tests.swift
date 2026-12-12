// Test cho Sync/SyncV2.swift — port các test của shared/sync/test/sync-v2.test.js,
// chạy đúng fixture shared/sync/fixtures/*.json mà web và Android cũng dùng.

import Foundation
import Testing
@testable import KidFocusCore

struct SyncV2Tests {

    /// Thư mục repo từ #filePath: <root>/ios/KidFocusCore/Tests/KidFocusCoreTests/SyncV2Tests.swift
    static func fixtureURL(_ name: String, in dir: String) -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // Tests/KidFocusCoreTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // KidFocusCore
            .deletingLastPathComponent() // ios
            .deletingLastPathComponent() // root
            .appendingPathComponent("\(dir)/\(name)")
    }

    static func loadSyncFixture(_ name: String) throws -> SyncValue {
        let data = try Data(contentsOf: fixtureURL(name, in: "shared/sync/fixtures"))
        return SyncValue.fromJSON(try JSONSerialization.jsonObject(with: data))
    }

    @Test func migrateV1AppliesSameCoercionsAndDropsSameRows() throws {
        let snapshot = try #require(Self.loadSyncFixture("v1-snapshot.json").objectValue)
        let expected = try #require(Self.loadSyncFixture("v1-expected.json").objectValue)
        let migration = try SyncV2.migrateV1(snapshot, nowMillis: 5, deviceId: "web-x")

        func by(_ c: String) -> [String: [String: SyncValue]] {
            Dictionary(uniqueKeysWithValues: migration.docs.filter { $0.collection == c }.map { ($0.id, $0.data) })
        }

        // profiles: bỏ p2 (tên rỗng), p3 giữ nhưng ageBand sai -> mặc định 4-5
        #expect(by("profiles").keys.sorted() == (expected["profiles"]?.arrayValue ?? []).compactMap(\.stringValue).sorted())
        for (id, band) in (expected["profileAgeBands"]?.objectValue ?? [:]) {
            #expect(by("profiles")[id]?["ageBand"] == band)
        }
        for c in ["tasks", "routines", "completions", "sessions"] {
            let got = by(c)
            let exp = expected[c]?.objectValue ?? [:]
            #expect(got.keys.sorted() == exp.keys.sorted())
            for (id, fields) in exp {
                for (k, v) in fields.objectValue ?? [:] {
                    #expect(got[id]?[k] == v)
                }
            }
        }
        #expect(migration.docs.count == Int(expected["docCount"]?.intValue ?? -1))
        #expect(migration.settings?["dailyGoalMinutes"] == expected["settings"]?.objectValue?["dailyGoalMinutes"])
        #expect(migration.settings?["learningAgeBand"] == expected["settings"]?.objectValue?["learningAgeBand"])
        #expect(migration.settings?["scheduleAnchors"]?.objectValue != nil)
        #expect(migration.settings?["schedulePlans"]?.objectValue?["default"] != nil)

        // Mọi doc đều có envelope đúng và fromDoc round-trip đúng bằng entity thuần.
        for d in migration.docs {
            #expect(d.data["schemaVersion"] == .int(2))
            #expect(d.data["deleted"] == .bool(false))
            #expect(d.data["updatedAtMillis"] == .int(1_792_000_000_000))
            let parsed = try #require(SyncV2.fromDoc(d.collection, d.id, d.data))
            var entity = d.data
            for k in ["updatedAtMillis", "deviceId", "deleted", "schemaVersion"] { entity.removeValue(forKey: k) }
            #expect(parsed.entity == entity)
        }
    }

    @Test func migrateV1RejectsNonV1Snapshot() {
        #expect(throws: SyncV2Error.notV1Snapshot) {
            _ = try SyncV2.migrateV1(["schemaVersion": .int(2)], nowMillis: 0, deviceId: "x")
        }
    }

    @Test func conflictFixturesEveryClientPicksSameWinner() throws {
        let cases = try #require(Self.loadSyncFixture("conflicts.json").arrayValue)
        func mk(_ x: SyncValue?) -> SyncParsed? {
            guard let o = x?.objectValue else { return nil }
            let entity: [String: SyncValue] = [
                "status": .string(o["status"]?.stringValue ?? "ON_TIME"),
                "completedAtMillis": .int(o["completedAtMillis"]?.intValue ?? 0),
            ]
            return SyncParsed(
                id: "k",
                entity: entity,
                updatedAtMillis: o["updatedAtMillis"]?.intValue ?? 0,
                deviceId: o["deviceId"]?.stringValue ?? "",
                deleted: o["deleted"]?.boolValue ?? false
            )
        }
        for c in cases {
            let o = try #require(c.objectValue)
            let name = o["name"]?.stringValue ?? ""
            let collection = try #require(o["collection"]?.stringValue)
            let winner = try #require(o["winner"]?.stringValue.flatMap(SyncWinner.init(rawValue:)))
            let l = mk(o["local"])
            let r = mk(o["remote"])
            #expect(SyncV2.pickWinner(collection, l, r) == winner)
            if l != nil, r != nil {
                let swapped = winner == .local ? SyncWinner.remote : .local
                #expect(SyncV2.pickWinner(collection, r, l) == swapped)
            }
        }
    }

    @Test func fromDocRejectsWrongSchemaMismatchedIdAndInvalidEntities() throws {
        let d = try #require(try SyncV2.toDoc(
            "tasks",
            ["id": .int(7), "name": .string("Vẽ"), "hour": .int(8), "minute": .int(0), "daysOfWeek": .string("2")],
            nowMillis: 1, deviceId: "w"
        ))
        #expect(SyncV2.fromDoc("tasks", "7", d.data) != nil)
        #expect(SyncV2.fromDoc("tasks", "8", d.data) == nil)
        var wrongSchema = d.data
        wrongSchema["schemaVersion"] = .int(1)
        #expect(SyncV2.fromDoc("tasks", "7", wrongSchema) == nil)
        #expect(try SyncV2.toDoc("tasks", ["id": .int(7), "name": .string("  ")], nowMillis: 1, deviceId: "w") == nil)
        #expect(try SyncV2.toDoc("profiles", ["id": .string("a/b"), "name": .string("x")], nowMillis: 1, deviceId: "w") == nil)
        #expect(throws: SyncV2Error.unknownCollection("nope")) {
            _ = try SyncV2.toDoc("nope", [:], nowMillis: 1, deviceId: "w")
        }
    }

    @Test func newIdIsPositiveSafeIntegerAndDoesNotRepeatIn100kDraws() {
        // LCG xác định để test không flaky (giống vai trò rand() của JS).
        var state = UInt64(0x9E37_79B9_7F4A_7C15)
        let rand = {
            state = state &* 1_664_525 &+ 1_013_904_223
            return Double(state >> 11) / Double(1 << 53)
        }
        var seen = Set<Int64>()
        for _ in 0..<100_000 {
            let id = SyncV2.newId(rand)
            #expect(id > 0 && id <= 4_503_599_627_370_496)
            seen.insert(id)
        }
        #expect(seen.count == 100_000)
        // mặc định dùng Double.random cũng phải an toàn
        for _ in 0..<1_000 {
            let id = SyncV2.newId()
            #expect(id > 0 && id <= 4_503_599_627_370_496)
        }
    }

    @Test func normalizeDaysParsesCalendarEncoding() {
        #expect(SyncV2.normalizeDays(.string("7, 1, 1, 9")) == "1,7")
        #expect(SyncV2.normalizeDays(.string("2,3,4,5,6")) == "2,3,4,5,6")
        #expect(SyncV2.normalizeDays(.string("abc,,0,8")) == "")
        #expect(SyncV2.normalizeDays(.int(5)) == "")
        #expect(SyncV2.normalizeDays(nil) == "")
    }

    @Test func parseSettingsClampsAndKeepsOpaqueScheduleMaps() {
        let parsed = SyncV2.parseSettings([
            "dailyGoalMinutes": .int(10),
            "focusDurationMinutes": .int(500),
            "learningAgeBand": .string("9-10"),
            "scheduleAnchors": .object(["default": .object(["wake": .object(["MONDAY": .string("06:15")])])]),
            "schedulePlans": .object(["default": .null]),
        ])
        let goal = parsed["dailyGoalMinutes"]
        let focus = parsed["focusDurationMinutes"]
        let band = parsed["learningAgeBand"]
        let sound = parsed["soundEnabled"]
        let anchors = parsed["scheduleAnchors"]?.objectValue?["default"]
        let plans = parsed["schedulePlans"]?.objectValue?["default"]
        let pin = parsed["pinHash"]
        let onboarding = parsed["onboardingCompleted"]
        #expect(goal == .int(30))
        #expect(focus == .int(120))
        #expect(band == .string("4-5"))
        #expect(sound == .bool(true))
        #expect(anchors != nil)
        #expect(plans == .null)
        // PIN/onboarding không bao giờ có trong settings đồng bộ
        #expect(pin == nil)
        #expect(onboarding == nil)
    }
}
