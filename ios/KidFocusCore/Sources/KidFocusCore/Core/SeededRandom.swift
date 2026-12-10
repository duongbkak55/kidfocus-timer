import Foundation

/// PRNG tất định (SplitMix64) dùng cho các bài test cần kết quả lặp lại được,
/// thay cho kotlin.random.Random(seed) ở phía Android.
public struct SeededRandom: RandomNumberGenerator, Sendable {
    private var state: UInt64

    public init(seed: UInt64) {
        self.state = seed
    }

    public mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

/// Cắt chuỗi theo số đơn vị UTF-16 (đúng ngữ nghĩa String.take(n) của Kotlin).
public func takeUtf16(_ text: String, _ max: Int) -> String {
    String(decoding: text.utf16.prefix(max), as: UTF16.self)
}
