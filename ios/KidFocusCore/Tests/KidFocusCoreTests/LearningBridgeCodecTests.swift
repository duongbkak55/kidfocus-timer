import Foundation
import Testing
@testable import KidFocusCore

/// Test cho parser message bridge (LearningBridgeCodec) — payload mẫu khớp đúng
/// chuỗi web gửi qua `window.KidFocusNative.postMessage` trong shared/learning/www.
struct LearningBridgeCodecTests {

    @Test func parseReady() {
        #expect(LearningBridgeCodec.parse(#"{"type":"ready","payload":{"contentVersion":"1.0.0"}}"#) == .ready)
    }

    @Test func parseScreenChanged() {
        #expect(
            LearningBridgeCodec.parse(#"{"type":"screenChanged","payload":{"screenId":"add"}}"#)
                == .screenChanged(screenId: "add")
        )
    }

    @Test func parseScreenChangedDefaultHomeWhenMissing() {
        #expect(LearningBridgeCodec.parse(#"{"type":"screenChanged"}"#) == .screenChanged(screenId: "home"))
    }

    @Test func parseScreenChangedTruncatesTo48() {
        let long = String(repeating: "a", count: 100)
        let parsed = LearningBridgeCodec.parse(#"{"type":"screenChanged","payload":{"screenId":"\#(long)"}}"#)
        #expect(parsed == .screenChanged(screenId: String(repeating: "a", count: 48)))
    }

    @Test func parseOpenInterview() {
        #expect(LearningBridgeCodec.parse(#"{"type":"openInterview","payload":{}}"#) == .openInterview)
    }

    @Test func parseProfileChanged() {
        #expect(
            LearningBridgeCodec.parse(#"{"type":"profileChanged","payload":{"ageBand":"4-5"}}"#)
                == .profileChanged(ageBand: "4-5")
        )
    }

    @Test func parseTuduyStoreChangedKeepsRawPayload() {
        let parsed = LearningBridgeCodec.parse(
            #"{"type":"tuduyStoreChanged","payload":{"stats":{"a":1},"review":[]}}"#
        )
        guard case .tuduyStoreChanged(let raw) = parsed else {
            Issue.record("expected tuduyStoreChanged, got \(String(describing: parsed))")
            return
        }
        #expect(raw.contains("\"stats\""))
        #expect(raw.contains("\"review\":[]"))
    }

    @Test func parseLearningResult() {
        let parsed = LearningBridgeCodec.parse(
            #"{"type":"learningResult","payload":{"gameId":"add","ageBand":"4-5","score":8,"totalQuestions":10,"durationMillis":12345,"completed":true}}"#
        )
        #expect(parsed == .learningResult(LearningResult(
            gameId: "add",
            ageBand: "4-5",
            score: 8,
            totalQuestions: 10,
            durationMillis: 12345,
            completed: true
        )))
    }

    @Test func parseLearningResultNullScoreBecomesNil() {
        let parsed = LearningBridgeCodec.parse(
            #"{"type":"learningResult","payload":{"gameId":"maze","ageBand":"2-3","score":null,"totalQuestions":null,"durationMillis":0,"completed":false}}"#
        )
        guard case .learningResult(let result) = parsed else {
            Issue.record("expected learningResult")
            return
        }
        #expect(result.score == nil)
        #expect(result.totalQuestions == nil)
        #expect(result.completed == false)
        #expect(result.gameId == "maze")
        #expect(result.ageBand == "2-3")
    }

    @Test func parseSpeak() {
        let parsed = LearningBridgeCodec.parse(
            #"{"type":"speak","payload":{"text":"xin chào","lang":"vi-VN","fallbackText":null,"fallbackLang":"en-US","rate":0.9,"pitch":1.1}}"#
        )
        #expect(parsed == .speak(SpeechRequest(
            text: "xin chào",
            languageTag: "vi-VN",
            fallbackText: nil,
            fallbackLanguageTag: "en-US",
            rate: 0.9,
            pitch: 1.1
        )))
    }

    @Test func parseSpeakDefaultsAndBlankFallback() {
        let parsed = LearningBridgeCodec.parse(
            #"{"type":"speak","payload":{"text":"hello","fallbackText":"   "}}"#
        )
        guard case .speak(let request) = parsed else {
            Issue.record("expected speak")
            return
        }
        #expect(request.languageTag == "vi-VN")
        #expect(request.fallbackText == nil)
        #expect(request.fallbackLanguageTag == "en-US")
        #expect(request.rate == 0.85)
        #expect(request.pitch == 1.2)
    }

    @Test func parseStopSpeechAndInstallVoice() {
        #expect(LearningBridgeCodec.parse(#"{"type":"stopSpeech","payload":{}}"#) == .stopSpeech)
        #expect(LearningBridgeCodec.parse(#"{"type":"installVoice"}"#) == .installVoice)
    }

    @Test func parseInvalidInputReturnsNil() {
        #expect(LearningBridgeCodec.parse("not json") == nil)
        #expect(LearningBridgeCodec.parse("") == nil)
        #expect(LearningBridgeCodec.parse(#"{"payload":{}}"#) == nil) // thiếu type
        #expect(LearningBridgeCodec.parse(#"{"type":"unknownType","payload":{}}"#) == nil)
        #expect(LearningBridgeCodec.parse(#"[1,2,3]"#) == nil) // không phải object
    }

    // MARK: - Back reply

    @Test func backReplyHome() {
        #expect(LearningBridgeCodec.backReply(fromEvaluateResult: "home") == .home)
        #expect(LearningBridgeCodec.backReply(fromEvaluateResult: "\"home\"") == .home)
        #expect(LearningBridgeCodec.backReply(fromEvaluateResult: nil) == .home)
        #expect(LearningBridgeCodec.backReply(fromEvaluateResult: NSNull()) == .home)
    }

    @Test func backReplyTuduyQuotedAndPlain() {
        // Android nhận chuỗi JSON có ngoặc kép; WKWebView trả chuỗi trần — cả hai phải ra .tuduy.
        #expect(LearningBridgeCodec.backReply(fromEvaluateResult: "tuduy") == .tuduy)
        #expect(LearningBridgeCodec.backReply(fromEvaluateResult: "\"tuduy\"") == .tuduy)
    }

    @Test func backReplyOther() {
        #expect(LearningBridgeCodec.backReply(fromEvaluateResult: "game") == .other("game"))
        #expect(LearningBridgeCodec.backReply(fromEvaluateResult: 42) == .other(nil))
    }

    @Test func tuduyPayloadLimitMatchesAndroid() {
        #expect(LearningBridgeCodec.maxTuduyPayloadLength == 131_072)
    }
}
