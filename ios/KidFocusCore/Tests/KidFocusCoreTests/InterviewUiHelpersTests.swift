// Port của app/src/test/.../ui/screens/InterviewUiHelpersTest.kt
import Testing
@testable import KidFocusCore

struct InterviewUiHelpersTests {

    @Test func interviewLevelStarsMapsPositiveLevelsToMatchingStarCount() {
        #expect(interviewLevelStars(1) == "⭐")
        #expect(interviewLevelStars(2) == "⭐⭐")
        #expect(interviewLevelStars(3) == "⭐⭐⭐")
        #expect(interviewLevelStars(5) == "⭐⭐⭐⭐⭐")
    }

    @Test func interviewLevelStarsClampsNonPositiveLevelsToAtLeastOneStar() {
        #expect(interviewLevelStars(0) == "⭐")
        #expect(interviewLevelStars(-3) == "⭐")
    }

    @Test func pickPraiseIndexReturnsValidIndexAndAvoidsRepeatingPreviousWhenPossible() {
        #expect(pickPraiseIndex(praiseCount: 0, randomIndex: 5) == 0)
        #expect(pickPraiseIndex(praiseCount: 1, randomIndex: 5, previousIndex: 0) == 0)

        for prev in 0..<4 {
            let next = pickPraiseIndex(praiseCount: 4, randomIndex: prev, previousIndex: prev)
            #expect(next >= 0 && next < 4)
            #expect(next != prev)
        }

        // Seed âm được chuẩn hóa an toàn qua floorMod.
        let idx = pickPraiseIndex(praiseCount: 4, randomIndex: -7)
        #expect(idx >= 0 && idx < 4)
    }

    @Test func praiseMessageListHasMultipleDistinctEntries() {
        #expect(interviewPraiseMessages.count >= 3)
        #expect(Set(interviewPraiseMessages).count == interviewPraiseMessages.count)
    }
}
