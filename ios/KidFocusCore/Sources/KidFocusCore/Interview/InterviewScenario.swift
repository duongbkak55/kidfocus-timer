// Port của domain/model/InterviewScenario.kt (pair, scenario, codec)

import Foundation

/// Một cặp câu hỏi + câu trả lời gợi ý do phụ huynh soạn trong một kịch bản.
public struct InterviewScenarioPair: Sendable, Equatable, Hashable {
    public var question: String
    public var answer: String

    public init(question: String, answer: String) {
        self.question = question
        self.answer = answer
    }
}

/// Một bộ câu hỏi có tên, gắn ngôn ngữ, do phụ huynh tạo và gắn với một hồ sơ bé
/// (lưu theo profile id, xem InterviewScenarioCodec.keyFor).
public struct InterviewScenario: Sendable, Equatable, Hashable, Identifiable {
    public var id: String
    public var name: String
    public var locale: String
    public var pairs: [InterviewScenarioPair]

    public init(id: String, name: String, locale: String, pairs: [InterviewScenarioPair]) {
        self.id = id
        self.name = name
        self.locale = locale
        self.pairs = pairs
    }

    public func textOf(_ pair: InterviewScenarioPair) -> InterviewText {
        InterviewText(question: pair.question, answer: pair.answer)
    }

    public static func new(
        name: String,
        locale: String,
        pairs: [InterviewScenarioPair]
    ) -> InterviewScenario {
        InterviewScenario(
            id: UUID().uuidString,
            name: takeUtf16(name.trimmingCharacters(in: .whitespacesAndNewlines), 60),
            locale: locale == localeEn ? localeEn : localeVi,
            pairs: pairs
        )
    }
}

/// Codec JSON cho danh sách kịch bản của mỗi hồ sơ. Thuần và có thể test được.
public enum InterviewScenarioCodec {
    public static let keyPrefix = "interview_scenarios_"
    public static let maxScenarios = 100
    public static let maxPairs = 50

    public static func keyFor(_ profileId: String) -> String {
        keyPrefix + takeUtf16(profileId, 64)
    }

    public static func encode(_ scenarios: [InterviewScenario]) -> String {
        let array: [[String: Any]] = Array(scenarios.prefix(maxScenarios)).map { scenario in
            let pairs: [[String: Any]] = Array(scenario.pairs.prefix(maxPairs)).map { pair in
                ["question": pair.question, "answer": pair.answer]
            }
            return [
                "id": scenario.id,
                "name": scenario.name,
                "locale": scenario.locale,
                "pairs": pairs,
            ]
        }
        guard let data = try? JSONSerialization.data(withJSONObject: array, options: [.sortedKeys]),
              let json = String(data: data, encoding: .utf8) else { return "[]" }
        return json
    }

    public static func decode(_ json: String?) -> [InterviewScenario] {
        guard let json, !json.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
        guard let data = json.data(using: .utf8),
              let array = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else {
            return []
        }
        var seen = Set<String>()
        var result: [InterviewScenario] = []
        for entry in array {
            if result.count >= maxScenarios { break }
            let id = (entry["id"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let name = (entry["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !id.isEmpty, !name.isEmpty, seen.insert(id).inserted else { continue }
            let locale = (entry["locale"] as? String) ?? localeVi
            guard let pairsArray = entry["pairs"] as? [[String: Any]] else { continue }
            var pairs: [InterviewScenarioPair] = []
            for rawPair in pairsArray {
                if pairs.count >= maxPairs { break }
                let question = (rawPair["question"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let answer = (rawPair["answer"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if !question.isEmpty && !answer.isEmpty {
                    pairs.append(InterviewScenarioPair(
                        question: takeUtf16(question, 2_000),
                        answer: takeUtf16(answer, 4_000)
                    ))
                }
            }
            guard !pairs.isEmpty else { continue }
            result.append(InterviewScenario(
                id: id,
                name: takeUtf16(name, 60),
                locale: locale == localeEn ? localeEn : localeVi,
                pairs: pairs
            ))
        }
        return result
    }
}
