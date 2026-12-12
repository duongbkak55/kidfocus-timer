// Port của app/src/test/.../domain/model/InterviewScenarioCodecTest.kt
import Testing
@testable import KidFocusCore

struct InterviewScenarioCodecTests {

    @Test func keyIsScopedPerChildProfile() {
        #expect(InterviewScenarioCodec.keyFor("default") == "interview_scenarios_default")
        #expect(InterviewScenarioCodec.keyFor("abc") == "interview_scenarios_abc")
    }

    @Test func encodeDecodeRoundtripPreservesNameLocaleAndPairs() {
        let scenarios = [
            InterviewScenario.new(
                name: "Đi phỏng vấn mầm non",
                locale: localeVi,
                pairs: [
                    InterviewScenarioPair(question: "Con tên gì?", answer: "Con tên An."),
                    InterviewScenarioPair(question: "Con học lớp mấy?", answer: "Lớp mầm non."),
                ]
            ),
            InterviewScenario.new(
                name: "School interview",
                locale: localeEn,
                pairs: [InterviewScenarioPair(question: "How old are you?", answer: "I am five.")]
            ),
        ]
        let decoded = InterviewScenarioCodec.decode(InterviewScenarioCodec.encode(scenarios))
        #expect(decoded.count == 2)
        #expect(decoded[0].name == "Đi phỏng vấn mầm non")
        #expect(decoded[0].locale == localeVi)
        #expect(decoded[0].pairs.count == 2)
        #expect(decoded[0].pairs[0].question == "Con tên gì?")
        #expect(decoded[1].locale == localeEn)
    }

    @Test func decodeSkipsEntriesWithoutPairsOrWithDuplicateIds() {
        let json = """
        [
          {"id":"a","name":"A","locale":"vi","pairs":[]},
          {"id":"b","name":"B","locale":"en","pairs":[{"question":"Q","answer":"A"}]},
          {"id":"b","name":"B2","locale":"en","pairs":[{"question":"Q2","answer":"A2"}]},
          {"id":"c","name":"","locale":"vi","pairs":[{"question":"Q","answer":"A"}]},
          {"id":"d","name":"D","locale":"vi","pairs":[{"question":"","answer":"A"}]}
        ]
        """
        let decoded = InterviewScenarioCodec.decode(json)
        #expect(decoded.count == 1)
        #expect(decoded[0].name == "B")
    }

    @Test func decodeReturnsEmptyForBlankOrInvalidJson() {
        #expect(InterviewScenarioCodec.decode(nil).isEmpty)
        #expect(InterviewScenarioCodec.decode("").isEmpty)
        #expect(InterviewScenarioCodec.decode("oops").isEmpty)
    }

    @Test func newNormalizesLocaleAndTrimsTheName() {
        let scenario = InterviewScenario.new(
            name: "  Bé An  ", locale: "fr",
            pairs: [InterviewScenarioPair(question: "Q", answer: "A")])
        #expect(scenario.name == "Bé An")
        #expect(scenario.locale == localeVi)
    }
}
