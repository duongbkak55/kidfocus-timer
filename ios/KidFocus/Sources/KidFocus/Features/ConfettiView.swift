// ConfettiView — lớp phủ confetti/pháo hoa bằng SwiftUI Canvas, không cần asset.
// Hạt rơi theo thời gian thật (TimelineView), màu pastel; bật/tắt qua `active`.

import SwiftUI

struct ConfettiView: View {
    var active: Bool
    var particleCount: Int = 120

    static let palette: [Color] = [
        Color(red: 1.0, green: 0.62, blue: 0.62),   // hồng đào
        Color(red: 1.0, green: 0.80, blue: 0.45),   // vàng bơ
        Color(red: 0.55, green: 0.85, blue: 1.0),   // xanh da trời
        Color(red: 0.65, green: 0.92, blue: 0.70),  // xanh mint
        Color(red: 0.80, green: 0.72, blue: 1.0),   // tím lavender
        Color(red: 1.0, green: 0.75, blue: 0.85),   // hồng phấn
    ]

    var body: some View {
        TimelineView(.animation) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                guard active else { return }
                let duration = 2.8
                let cycle = t.truncatingRemainder(dividingBy: duration)
                for i in 0..<particleCount {
                    let params = particle(i, width: size.width, height: size.height)
                    let y = -20 + (params.speed * cycle * size.height)
                    guard y < size.height + 20 else { continue }
                    let x = params.x + sin(cycle * params.swayFreq + params.phase) * params.sway
                    let alpha = cycle > duration * 0.8 ? (duration - cycle) / (duration * 0.2) : 1
                    context.saveState()
                    context.translateBy(x: x, y: y)
                    context.rotate(by: .radians(cycle * params.spin))
                    let rect = CGRect(x: -params.size / 2, y: -params.size / 4, width: params.size, height: params.size / 2)
                    if params.round {
                        context.fill(Path(ellipseIn: CGRect(x: -params.size / 2, y: -params.size / 2, width: params.size, height: params.size)),
                                     with: .color(Self.palette[i % Self.palette.count].opacity(alpha)))
                    } else {
                        context.fill(Path(rect), with: .color(Self.palette[i % Self.palette.count].opacity(alpha)))
                    }
                    context.restoreState()
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    /// Tham số hạt xác định theo chỉ số i (hash lượng giác — không cần RNG, không flaky).
    private func particle(_ i: Int, width: CGFloat, height: CGFloat) -> (
        x: CGFloat, speed: CGFloat, sway: CGFloat, swayFreq: Double, phase: Double,
        spin: Double, size: CGFloat, round: Bool
    ) {
        func frac(_ x: Double) -> Double { x - x.rounded(.down) }
        let h1 = frac(sin(Double(i) * 12.9898) * 43758.5453)
        let h2 = frac(sin(Double(i) * 78.233) * 12543.123)
        let h3 = frac(sin(Double(i) * 37.719) * 9183.771)
        let h4 = frac(sin(Double(i) * 53.317) * 5432.119)
        let h5 = frac(sin(Double(i) * 91.773) * 7643.551)
        return (
            x: h1 * width,
            speed: 0.35 + h2 * 0.5,          // tốc độ rơi (tỉ lệ màn hình / chu kỳ)
            sway: 10 + h3 * 26,
            swayFreq: 2 + h4 * 3,
            phase: h5 * .pi * 2,
            spin: (h2 - 0.5) * 8,
            size: 6 + h3 * 8,
            round: h4 > 0.5
        )
    }
}
