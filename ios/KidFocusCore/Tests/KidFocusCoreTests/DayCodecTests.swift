// Port của app/src/test/.../domain/schedule/DayCodecTest.kt
import Testing
@testable import KidFocusCore

struct DayCodecTests {
    @Test func allSevenDaysRoundTripCalendarAndRoutineMask() {
        for day in DayOfWeek.allCases {
            #expect(try! DayCodec.fromCalendar(DayCodec.toCalendar(day)) == day)
            #expect(try! DayCodec.fromMask(DayCodec.toMask([day])) == [day])
            #expect(try! DayCodec.fromCalendar(DayCodec.toCalendar([day])) == [day])
        }
        #expect(DayCodec.toCalendar(.sunday) == 1)
        #expect(DayCodec.toCalendar(.monday) == 2)
        #expect(DayCodec.toMask([.sunday]) == 64)
    }

    @Test func everySubsetSurvivesMaskConversion() {
        for mask in 0...127 {
            #expect(DayCodec.toMask(try! DayCodec.fromMask(mask)) == mask)
        }
    }

    @Test func invalidValuesAreRejected() {
        expectThrows { try DayCodec.fromCalendar(0) }
        expectThrows { try DayCodec.fromCalendar(8) }
        expectThrows { try DayCodec.fromMask(128) }
    }

    @Test func largeIdsAreUniqueWithinAMillisecondBurst() {
        let ids = (1...2000).map { _ in ScheduleIds.newId() }
        #expect(Set(ids).count == ids.count)
        #expect(ids.allSatisfy { $0 > Int64(Int32.max) })
    }
}
