// RewardChime — tiếng khen bằng nhạc chuông du dương tổng hợp thành WAV PCM16 trong bộ nhớ
// và phát qua AVAudioPlayer (tránh hoàn toàn crash AVAudioEngine/CoreAudio render thread trên máy thật).
// Tôn trọng cài đặt: tắt tiếng (soundEnabled) thì không phát; chế độ êm (calmMode) thì nhỏ tiếng.

import AVFoundation
import Foundation
import KidFocusCore

@MainActor
enum RewardChime {
    /// Giữ tham chiếu player để không bị ARC giải phóng giữa chừng khi đang phát.
    private static var activePlayer: AVAudioPlayer?

    /// Phát chuông khen an toàn trên main thread.
    static func play(settings: TimerSettings) {
        guard settings.soundEnabled else { return }
        let gain: Double = settings.calmModeEnabled ? 0.12 : 0.30
        guard let wav = synthesizeArpeggioWav(gain: gain) else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try? session.setActive(true)
            let player = try AVAudioPlayer(data: wav)
            activePlayer = player
            player.prepareToPlay()
            player.play()
        } catch {
            activePlayer = nil
        }
    }

    /// Chuỗi nốt [ (tần số Hz, thời điểm bắt đầu giây, độ dài giây) ] — C5 E5 G5 C6.
    private static let notes: [(freq: Double, start: Double, length: Double)] = [
        (523.25, 0.00, 0.22),
        (659.25, 0.13, 0.22),
        (783.99, 0.26, 0.22),
        (1046.50, 0.39, 0.55),
    ]

    private static func synthesizeArpeggioWav(gain: Double) -> Data? {
        let sampleRate = 22_050
        let totalSeconds = 1.05
        let numSamples = Int(Double(sampleRate) * totalSeconds)
        var pcm = Data(capacity: numSamples * 2)

        for i in 0..<numSamples {
            let t = Double(i) / Double(sampleRate)
            var sample = 0.0
            for note in notes where t >= note.start {
                let lt = t - note.start
                if lt > note.length + 0.35 { continue }
                let envelope = exp(-lt * 6.0) * min(1.0, lt * 50.0)
                let wave = sin(2.0 * .pi * note.freq * lt) * 0.78 + sin(4.0 * .pi * note.freq * lt) * 0.22
                sample += wave * envelope
            }
            let clamped = max(-1.0, min(1.0, sample * 0.55 * gain))
            var int16Sample = Int16(clamped * Double(Int16.max)).littleEndian
            withUnsafeBytes(of: &int16Sample) { pcm.append(contentsOf: $0) }
        }

        // 44-byte RIFF/WAVE PCM16 mono header
        let dataSize = UInt32(pcm.count)
        let chunkSize = UInt32(36 + pcm.count)
        let byteRate = UInt32(sampleRate * 2)
        var header = Data(capacity: 44)
        header.append(contentsOf: "RIFF".utf8)
        appendUInt32(&header, chunkSize)
        header.append(contentsOf: "WAVE".utf8)
        header.append(contentsOf: "fmt ".utf8)
        appendUInt32(&header, 16)              // PCM fmt chunk size
        appendUInt16(&header, 1)               // PCM format
        appendUInt16(&header, 1)               // mono
        appendUInt32(&header, UInt32(sampleRate))
        appendUInt32(&header, byteRate)
        appendUInt16(&header, 2)               // block align
        appendUInt16(&header, 16)              // bits per sample
        header.append(contentsOf: "data".utf8)
        appendUInt32(&header, dataSize)
        header.append(pcm)
        return header
    }

    private static func appendUInt32(_ data: inout Data, _ value: UInt32) {
        var le = value.littleEndian
        withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
    }

    private static func appendUInt16(_ data: inout Data, _ value: UInt16) {
        var le = value.littleEndian
        withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
    }
}
