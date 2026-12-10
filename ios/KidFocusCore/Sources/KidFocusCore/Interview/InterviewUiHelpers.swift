// Port các helper thuần của ui/screens/InterviewScreens.kt (interviewLevelStars, pickPraiseIndex)
// và danh sách lời khen (INTERVIEW_PRAISE_RES_IDS -> chuỗi tiếng Việt trong strings.xml).

/// Ánh xạ cấp độ 1-based sang chuỗi sao (ví dụ 2 -> "⭐⭐").
public func interviewLevelStars(_ level: Int) -> String {
    String(repeating: "⭐", count: max(level, 1))
}

/// Chọn chỉ số hợp lệ trong [0, praiseCount) từ randomIndex, tránh lặp previousIndex
/// khi có nhiều hơn một lời khen.
public func pickPraiseIndex(
    praiseCount: Int,
    randomIndex: Int,
    previousIndex: Int? = nil
) -> Int {
    if praiseCount <= 1 { return 0 }
    let candidate = floorMod(randomIndex, praiseCount)
    if let previousIndex, candidate == previousIndex {
        return (candidate + 1) % praiseCount
    }
    return candidate
}

/// Lời khen khi bé trả lời phỏng vấn (interview_praise_1..4 trong values/strings.xml).
public let interviewPraiseMessages: [String] = [
    "Giỏi quá! ⭐",
    "Con nói hay lắm! 🌟",
    "Tuyệt vời luôn! 🎉",
    "Cú vỗ tay khen con! 👏",
]
