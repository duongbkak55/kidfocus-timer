// Port của app/src/test/.../domain/model/InterviewQuestionBankTest.kt
import Foundation
import Testing
@testable import KidFocusCore

struct InterviewQuestionBankTests {

    /// Fixture mô phỏng schema của shared content (interview-questions.json).
    private let fixture = """
    [
      {"id":"q1","level":1,"vi":{"question":"Con tên gì?","answer":"Con tên An."},
       "en":{"question":"What is your name?","answer":"My name is An."}},
      {"id":"q2","level":2,"vi":{"question":"Con thích ăn gì?","answer":"Con thích táo."},
       "en":{"question":"What do you like to eat?","answer":"I like apples."}},
      {"id":"q3","level":3,"vi":{"question":"Hôm nay trời thế nào?","answer":"Trời nắng."},
       "en":{"question":"How is the weather?","answer":"It is sunny."}},
      {"id":"q4","level":5,"vi":{"question":"Con ước mơ gì?","answer":"Làm phi công."},
       "en":{"question":"What is your dream?","answer":"To be a pilot."}},
      {"id":"q1","level":1,"vi":{"question":"trùng id","answer":"bỏ qua"}},
      {"id":"bad-level","level":9,"vi":{"question":"x","answer":"y"},"en":{"question":"x","answer":"y"}},
      {"id":"bad-text","level":2,"vi":{"question":"","answer":"y"},"en":{"question":"x","answer":"y"}},
      {"id":"not-object"}
    ]
    """

    @Test func parseKeepsValidEntriesAndSkipsMalformedOrDuplicateIds() {
        let questions = InterviewQuestionBank.parse(fixture)
        #expect(questions.map { $0.id } == ["q1", "q2", "q3", "q4"])
        #expect(questions.first { $0.id == "q1" }?.level == 1)
    }

    @Test func parseReturnsEmptyForBlankOrInvalidJson() {
        #expect(InterviewQuestionBank.parse(nil).isEmpty)
        #expect(InterviewQuestionBank.parse("").isEmpty)
        #expect(InterviewQuestionBank.parse("not json").isEmpty)
        #expect(InterviewQuestionBank.parse("{}").isEmpty)
    }

    @Test func textSelectsTheRequestedLocale() {
        let q = InterviewQuestionBank.parse(fixture).first!
        #expect(q.text(localeVi).question == "Con tên gì?")
        #expect(q.text(localeEn).question == "What is your name?")
    }

    @Test func filterByLevel() {
        let questions = InterviewQuestionBank.parse(fixture)
        #expect(InterviewQuestionBank.filter(questions, nil).count == 4)
        #expect(InterviewQuestionBank.filter(questions, 3).map { $0.id } == ["q3"])
    }

    @Test func drawReturnsAtMost3DistinctQuestionsWithoutRepetition() {
        let questions = InterviewQuestionBank.parse(fixture)
        var rng = SeededRandom(seed: 42)
        let drawn = InterviewQuestionBank.draw(questions, 3, using: rng)
        #expect(drawn.count == 3)
        #expect(Set(drawn.map { $0.id }).count == 3)
        var rng2 = SeededRandom(seed: 1)
        let all = InterviewQuestionBank.draw(questions, 99, using: rng2)
        #expect(all.count == InterviewQuestionBank.maxDraw)
        #expect(Set(all.map { $0.id }).count == all.count)
    }

    @Test func shippedContentFileParsesCleanlyWhenPresent() throws {
        // #filePath của file test này: ios/KidFocusCore/Tests/KidFocusCoreTests/...
        // => file nội dung dùng chung ở ../../../../shared/learning/www/interview-questions.json
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("../../../../shared/learning/www/interview-questions.json")
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        let content = try String(contentsOf: url, encoding: .utf8)
        let questions = InterviewQuestionBank.parse(content)
        #expect(questions.count == 100)
        #expect(Set(questions.map { $0.id }).count == 100)
        #expect(InterviewQuestionBank.levels(questions) == [1, 2, 3, 4, 5])
        for q in questions {
            #expect(!q.vi.question.trimmingCharacters(in: .whitespaces).isEmpty
                    && !q.vi.answer.trimmingCharacters(in: .whitespaces).isEmpty)
            #expect(!q.en.question.trimmingCharacters(in: .whitespaces).isEmpty
                    && !q.en.answer.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }

    @Test func drawFromASmallBankReturnsWhatExistsAndNeverMutatesTheSource() {
        let questions = Array(InterviewQuestionBank.parse(fixture).prefix(2))
        let before = questions
        var rng = SeededRandom(seed: 7)
        let drawn = InterviewQuestionBank.draw(questions, 3, using: rng)
        #expect(drawn.count == 2)
        #expect(questions == before)
    }
}
