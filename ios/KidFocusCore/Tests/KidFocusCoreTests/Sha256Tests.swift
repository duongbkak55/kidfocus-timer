// Test cho Core/Sha256.swift: vector chuẩn + đối chiếu với CryptoKit (chỉ có trên Apple SDK).
import CryptoKit
import Foundation
import Testing
@testable import KidFocusCore

struct Sha256Tests {

    @Test func knownVectors() {
        #expect(Sha256.hex("") == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
        #expect(Sha256.hex("abc") == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        #expect(Sha256.hex("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq")
            == "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1")
        #expect(Sha256.hex("The quick brown fox jumps over the lazy dog")
            == "d7a8fbb307d7809469ca9abcb0082e4f8d5651e46d3cdb762d02d0bf37c9e592")
    }

    @Test func utf8VietnameseTextMatchesCryptoKit() {
        for text in ["Bé yêu ơi", "PIN 1234", "Đánh răng buổi tối 🪥", "a💥b", String(repeating: "x", count: 1000)] {
            let expected = SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
            #expect(Sha256.hex(text) == expected)
        }
    }

    @Test func longInputCrossesBlockBoundary() {
        // 55 byte + padding không vừa 1 block; 56 byte phải thêm block mới — đối chiếu CryptoKit.
        for length in [0, 1, 55, 56, 63, 64, 65, 119, 120, 128, 1000, 100_000] {
            let text = String(repeating: "kidfocus", count: length / 8) + String(repeating: "é", count: length % 8)
            let expected = SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
            #expect(Sha256.hex(text) == expected)
        }
    }

    @Test func pinHashIsLowercaseHex64() {
        let hash = Sha256.hex("0000")
        #expect(hash.count == 64)
        #expect(hash == hash.lowercased())
        #expect(hash.allSatisfy { $0.isHexDigit })
    }
}
