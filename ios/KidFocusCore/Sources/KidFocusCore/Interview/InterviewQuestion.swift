// Port của domain/model/InterviewQuestion.kt (InterviewText, InterviewQuestion, InterviewQuestionBank)

import Foundation

public let localeVi = "vi"
public let localeEn = "en"

/// Một cặp câu hỏi/câu trả lời đã được bản địa hóa của một câu hỏi luyện phỏng vấn.
public struct InterviewText: Sendable, Equatable, Hashable {
    public var question: String
    public var answer: String

    public init(question: String, answer: String) {
        self.question = question
        self.answer = answer
    }
}

/// Một câu hỏi trong ngân hàng câu hỏi dùng chung `shared/learning/www/interview-questions.json`
/// (`{id, level (1..5), vi:{question,answer}, en:{question,answer}}`).
public struct InterviewQuestion: Sendable, Equatable, Hashable, Identifiable {
    public var id: String
    public var level: Int
    public var vi: InterviewText
    public var en: InterviewText

    public init(id: String, level: Int, vi: InterviewText, en: InterviewText) {
        self.id = id
        self.level = level
        self.vi = vi
        self.en = en
    }

    public static let minLevel = 1
    public static let maxLevel = 5

    public func text(_ locale: String) -> InterviewText {
        locale == localeEn ? en : vi
    }
}

/// Logic thuần để parse và chọn câu hỏi. Giống Android: không phụ thuộc Android,
/// chỉ dùng JSON (ở đây là Foundation.JSONSerialization) để có thể unit test bằng fixture.
public enum InterviewQuestionBank {
    public static let maxQuestions = 500
    public static let maxDraw = 3

    /// Parse mảng JSON, bỏ qua entry lỗi và id trùng lặp.
    public static func parse(_ json: String?) -> [InterviewQuestion] {
        guard let json, !json.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
        guard let data = json.data(using: .utf8),
              let array = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else {
            return []
        }
        var seen = Set<String>()
        var result: [InterviewQuestion] = []
        for entry in array {
            if result.count >= maxQuestions { break }
            let id = (entry["id"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !id.isEmpty, seen.insert(id).inserted else { continue }
            guard let level = (entry["level"] as? NSNumber)?.intValue,
                  (InterviewQuestion.minLevel...InterviewQuestion.maxLevel).contains(level) else { continue }
            guard let vi = textOf(entry["vi"]), let en = textOf(entry["en"]) else { continue }
            result.append(InterviewQuestion(id: id, level: level, vi: vi, en: en))
        }
        return result
    }

    private static func textOf(_ value: Any?) -> InterviewText? {
        guard let dict = value as? [String: Any] else { return nil }
        let question = (dict["question"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let answer = (dict["answer"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !question.isEmpty, !answer.isEmpty else { return nil }
        // Giới hạn độ dài đúng như Android (đơn vị UTF-16 của Kotlin).
        return InterviewText(question: takeUtf16(question, 2_000), answer: takeUtf16(answer, 4_000))
    }

    public static func levels(_ questions: [InterviewQuestion]) -> [Int] {
        Array(Set(questions.map { $0.level })).sorted()
    }

    public static func filter(_ questions: [InterviewQuestion], _ level: Int?) -> [InterviewQuestion] {
        guard let level else { return questions }
        return questions.filter { $0.level == level }
    }

    /// Rút tối đa `count` (1..maxDraw) câu hỏi không lặp lại. Danh sách nguồn được xáo
    /// bản sao, không thay đổi thứ tự gốc.
    public static func draw(
        _ questions: [InterviewQuestion],
        _ count: Int,
        using rng: some RandomNumberGenerator = SystemRandomNumberGenerator()
    ) -> [InterviewQuestion] {
        let capped = min(max(count, 1), maxDraw)
        var generator = rng
        return Array(questions.shuffled(using: &generator).prefix(capped))
    }
}
