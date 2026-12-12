// Port của app/src/test/.../domain/schedule/ScheduleDraftTest.kt
import Testing
@testable import KidFocusCore

struct ScheduleDraftTests {
    private func raw(confidence: Double = 0.8, type: String = "CUSTOM") -> [String: Any] {
        [
            "anchors": [
                "wake": ["TUE": "06:15"],
                "bed": ["MON": "21:30"],
                "school": [["days": ["MON", "FRI"], "start": "07:15", "end": "11:30", "label": "Ở trường"]],
            ] as [String: Any],
            "tasks": [[
                "name": "Học Anh", "taskType": type, "emoji": "⭐",
                "days": ["TUE", "THU"], "start": "18:00", "durationMin": 60,
                "confidence": confidence, "source": "T3 T5 học Anh 6 giờ tối",
            ] as [String: Any]],
            "questions": ["Thứ 7 dậy lúc nào?"],
        ]
    }

    @Test func mapsCallableDraftToScopedTasksAndPreservesAnchorsCommuteAndSchool() throws {
        let draft = try ScheduleDraftMapper.fromMap(raw()) { 100_000_001 }
        let before = ScheduleState(
            tasks: [],
            anchors: ScheduleAnchors(wake: [.monday: ClockTime(hour: 6, minute: 0)], commuteMinutes: 20)
        )
        let after = try draft.merge("child-2", before)
        let task = after.tasks.single()
        #expect(task.id == 100_000_001)
        #expect(task.childProfileId == "child-2")
        #expect(task.daysOfWeek == [3, 5]) // TUE=3, THU=5 theo Calendar
        #expect(task.focusDurationMinutes == 60)
        #expect(task.breakDurationMinutes == 0)
        #expect(task.isCustom)
        #expect(after.anchors.commuteMinutes == 20)
        #expect(after.anchors.wake[.monday] == ClockTime(hour: 6, minute: 0))
        #expect(after.anchors.wake[.tuesday] == ClockTime(hour: 6, minute: 15))
        #expect(after.anchors.bed[.monday] == ClockTime(hour: 21, minute: 30))
        #expect(after.anchors.school.single().days == [.monday, .friday])
        #expect(draft.questions == ["Thứ 7 dậy lúc nào?"])
    }

    @Test func lowConfidenceIsUnselectedAtBoundaryAndTypeMappingUsesEnumOrCustom() throws {
        let lowConfidence = try ScheduleDraftMapper.fromMap(raw(confidence: 0.599))
        #expect(!lowConfidence.items.last!.selected)
        #expect(try! ScheduleDraftMapper.fromMap(raw(confidence: 0.6)).items.last!.selected)
        #expect(try! ScheduleDraftMapper.fromMap(raw(type: "UNKNOWN")).items.last!.taskType == .custom)
        let reading = try ScheduleDraftMapper.fromMap(raw(type: "READING")).items.last!.toTask("default")
        #expect(reading.taskType == .reading)
        #expect(!reading.isCustom)
    }

    @Test func uncheckedEntriesDoNotMutateAnchorsOrCreateTasks() throws {
        let before = ScheduleState(tasks: [], anchors: ScheduleAnchors())
        let draft = try ScheduleDraftMapper.fromMap(raw())
        let allUnchecked = ScheduleDraft(items: draft.items.map { item in
            var copy = item
            copy.selected = false
            return copy
        }, questions: draft.questions)
        #expect(try! allUnchecked.merge("default", before) == before)
        #expect(try! allUnchecked.changes("default", before).isEmpty)
    }

    @Test func invalidDurationDaysAndMissingServerFieldRejected() throws {
        let task = try #require(raw()["tasks"] as? [[String: Any]]).single()
        let bads: [[String: Any]] = [
            task.merging(["durationMin": 4]) { _, new in new },
            task.merging(["durationMin": 10.5]) { _, new in new },
            task.merging(["days": ["T2"]]) { _, new in new },
            task.merging(["start": "24:00"]) { _, new in new },
            task.merging(["confidence": 1.1]) { _, new in new },
            task.filter { $0.key != "confidence" },
        ]
        for bad in bads {
            var rawMap = raw()
            rawMap["tasks"] = [bad]
            expectThrows { _ = try ScheduleDraftMapper.fromMap(rawMap) }
        }
    }

    @Test func previewFlagsNewOverlapForBothTasksAndDropsWarningWhenOneIsUnchecked() throws {
        let original = try ScheduleDraftMapper.fromMap(raw()).items.last!.with(taskId: 100, days: [.tuesday])
        var second = original
        second.key = "task:2"
        second.taskId = 101
        let draft = ScheduleDraft(items: [original, second], questions: [])
        let before = ScheduleState(tasks: [], anchors: ScheduleAnchors())
        let warnings = draft.warnings("default", before, "l1")
        #expect(warnings[original.key] == [.overlap])
        #expect(warnings[second.key] == [.overlap])
        var deselected = second
        deselected.selected = false
        let draft2 = ScheduleDraft(items: [original, deselected], questions: [])
        #expect(draft2.warnings("default", before, "l1").values.allSatisfy { $0.isEmpty })
    }

    @Test func previewFlagsSchoolOverlapAndNextDaySleepShortWithoutBlamingUnchangedFindings() throws {
        var taskItem = try ScheduleDraftMapper.fromMap(raw()).items.last!
        taskItem.taskId = 100
        taskItem.days = [.monday]
        taskItem.start = ClockTime(hour: 8, minute: 0)
        let bed = DraftItem(key: "bed", kind: .bed, days: [.sunday], start: ClockTime(hour: 22, minute: 30))
        let before = ScheduleState(
            tasks: [],
            anchors: ScheduleAnchors(
                wake: [.monday: ClockTime(hour: 6, minute: 15)],
                school: [Block(days: [.monday], start: ClockTime(hour: 7, minute: 0), end: ClockTime(hour: 10, minute: 0), label: "School")]
            )
        )
        let warnings = ScheduleDraft(items: [taskItem, bed], questions: []).warnings("default", before, "l1")
        #expect(warnings[taskItem.key] == [.overlap])
        #expect(warnings[bed.key] == [.sleepShort])
        let withOldShortSleep = ScheduleState(
            tasks: [],
            anchors: ScheduleAnchors(
                wake: before.anchors.wake,
                bed: [.sunday: bed.start],
                school: before.anchors.school
            )
        )
        #expect(ScheduleDraft(items: [bed], questions: []).warnings("default", withOldShortSleep, "l1").values.allSatisfy { $0.isEmpty })
    }

    @Test func sleepWarningAttributedToImportedWakeOfFollowingDay() {
        let wake = DraftItem(key: "wake", kind: .wake, days: [.monday], start: ClockTime(hour: 6, minute: 0))
        let before = ScheduleState(tasks: [], anchors: ScheduleAnchors(bed: [.sunday: ClockTime(hour: 22, minute: 0)]))
        #expect(ScheduleDraft(items: [wake], questions: []).warnings("default", before, "l1")["wake"] == [.sleepShort])
    }

    @Test func editedAnchorRowsWithDifferentTimesOnSameDayCannotSilentlyOverwrite() throws {
        let wake = DraftItem(key: "wake-one", kind: .wake, days: [.monday], start: ClockTime(hour: 6, minute: 0))
        var second = wake
        second.key = "wake-two"
        second.start = ClockTime(hour: 7, minute: 0)
        let draft = ScheduleDraft(items: [wake, second], questions: [])
        let before = ScheduleState(tasks: [], anchors: ScheduleAnchors())
        expectThrows { _ = try draft.changes("default", before) }
        var deselected = second
        deselected.selected = false
        let merged = try ScheduleDraft(items: [wake, deselected], questions: []).merge("default", before)
        #expect(merged.anchors.wake[.monday] == ClockTime(hour: 6, minute: 0))
    }

    @Test func newSchoolCrossingSundayMidnightFlagsItsMondayTaskOverlap() throws {
        var item = try ScheduleDraftMapper.fromMap(raw()).items.last!
        item.taskId = 100
        item.days = [.monday]
        item.start = ClockTime(hour: 0, minute: 10)
        item.durationMin = 15
        let task = try item.toTask("default")
        let school = DraftItem(key: "school", kind: .school, days: [.sunday],
                               start: ClockTime(hour: 23, minute: 30), name: "School",
                               end: ClockTime(hour: 0, minute: 30))
        let before = ScheduleState(tasks: [task], anchors: ScheduleAnchors())
        #expect(ScheduleDraft(items: [school], questions: []).warnings("default", before, "l1")[school.key] == [.overlap])
    }

    @Test func unchangedWakeRowDoesNotGetBlamedForANewLateBed() {
        let wake = DraftItem(key: "wake", kind: .wake, days: [.monday], start: ClockTime(hour: 6, minute: 15))
        let bed = DraftItem(key: "bed", kind: .bed, days: [.sunday], start: ClockTime(hour: 22, minute: 30))
        let before = ScheduleState(tasks: [], anchors: ScheduleAnchors(wake: [.monday: wake.start]))
        let warnings = ScheduleDraft(items: [wake, bed], questions: []).warnings("default", before, "l1")
        #expect(warnings[wake.key]?.isEmpty == true)
        #expect(warnings[bed.key] == [.sleepShort])
    }
}

private extension DraftItem {
    func with(taskId: Int64? = nil, days: Set<DayOfWeek>? = nil) -> DraftItem {
        var copy = self
        if let taskId { copy.taskId = taskId }
        if let days { copy.days = days }
        return copy
    }
}
