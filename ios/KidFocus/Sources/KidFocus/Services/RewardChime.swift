// RewardChime — tiếng khen bằng nhạc chuông du dương tổng hợp hoàn toàn bằng AVAudioEngine
// (chuỗi hợp âm Đô-Mi-Sol-Đô cao, vỏ cong exponential decay) — không cần file âm thanh ngoài.
// Tôn trọng cài đặt: tắt tiếng (soundEnabled) thì không phát; chế độ êm (calmMode) thì nhỏ tiếng.

import AVFoundation
import Foundation
import KidFocusCore

enum RewardChime {
    /// Phát chuông khen. Gọi trên main thread là đủ (AVAudioEngine tự lo thread nội bộ).
    static func play(settings: TimerSettings) {
        guard settings.soundEnabled else { return }
        let gain: Float = settings.calmModeEnabled ? 0.10 : 0.28
        playArpeggio(gain: gain)
    }

    /// Chuỗi nốt [ (tần số Hz, thời điểm bắt đầu giây, độ dài giây) ] — C5 E5 G5 C6.
    private static let notes: [(freq: Double, start: Double, length: Double)] = [
        (523.25, 0.00, 0.20),
        (659.25, 0.14, 0.20),
        (783.99, 0.28, 0.20),
        (1046.50, 0.42, 0.55),
    ]

    private static func playArpeggio(gain: Float) {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1) else { return }
        let sampleRate = 44_100.0
        let total = 1.1
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(sampleRate * total)) else { return }
        buffer.frameLength = AVAudioFrameCount(sampleRate * total)
        guard let data = buffer.floatChannelData?[0] else { return }
        let count = Int(buffer.frameLength)
        for i in 0..<count {
            let t = Double(i) / sampleRate
            var sample = 0.0
            for note in notes where t >= note.start {
                let lt = t - note.start
                let envelope = exp(-lt * 5.5) * min(1, lt * 40) // attack ngắn + decay êm
                sample += sin(2 * .pi * note.freq * lt) * envelope
            }
            data[i] = Float(sample * 0.5 * Double(gain))
        }

        // Phát qua engine riêng cho mỗi lần khen; category .ambient để không đè phiên ghi âm
        // và vẫn tôn trọng công tắc mute của thiết bị.
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true, options: [.notifyOthersOnDeactivation])

        let engine = AVAudioEngine()
        let player = AVAudioPlayerNode()
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        do {
            try engine.start()
        } catch {
            return
        }
        player.scheduleBuffer(buffer, at: nil, options: .interrupts) {
            player.stop()
            engine.stop()
        }
        player.play()
    }
}
