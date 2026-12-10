// OwlMascotView — linh vật cú mũ vector vẽ bằng SwiftUI Canvas, có 5 tâm trạng động:
// .happy (chớp mắt + vẫy cánh), .listening (dựng tai + sóng âm), .thinking (nghiêng đầu + lấp lánh),
// .speaking (mỏ mở/đóng), .cheering (vỗ cánh + nảy lên + sao). Không cần asset ngoài.

import SwiftUI

enum OwlMood: Equatable {
    case happy
    case listening
    case thinking
    case speaking
    case cheering
}

struct OwlMascotView: View {
    var mood: OwlMood = .happy
    var size: CGFloat = 120
    var bodyColor: Color = Color(red: 0.98, green: 0.72, blue: 0.42)   // cam ấm
    var bellyColor: Color = Color(red: 1.0, green: 0.93, blue: 0.78)
    var wingColor: Color = Color(red: 0.90, green: 0.55, blue: 0.25)

    var body: some View {
        TimelineView(.animation) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, canvasSize in
                let scale = min(canvasSize.width, canvasSize.height) / 100
                context.translateBy(x: canvasSize.width / 2, y: canvasSize.height / 2 + bounce(t) * scale)
                context.rotate(by: .radians(headTilt(t)))
                context.scaleBy(x: scale, y: scale)
                drawOwl(context: context, t: t)
            }
        }
        .frame(width: size, height: size)
    }

    // MARK: Tham số động theo mood

    private func blinkScale(_ t: Double) -> CGFloat {
        // chớp mắt đều đặn ~3.5s một lần
        let phase = t.truncatingRemainder(dividingBy: 3.5) / 3.5
        return phase > 0.96 ? 0.12 : 1.0
    }

    private func bounce(_ t: Double) -> CGFloat {
        switch mood {
        case .cheering: return -abs(sin(t * 6)) * 7
        case .happy: return sin(t * 2.2) * 2
        case .listening: return sin(t * 3.0) * 1
        default: return 0
        }
    }

    private func headTilt(_ t: Double) -> Double {
        switch mood {
        case .thinking: return 0.16 + sin(t * 2.5) * 0.04
        case .listening: return sin(t * 3.0) * 0.05
        default: return sin(t * 1.4) * 0.03
        }
    }

    private func beakOpen(_ t: Double) -> CGFloat {
        switch mood {
        case .speaking: return sin(t * 10) > 0 ? 1 : 0.35
        case .cheering: return 1
        default: return 0.15
        }
    }

    private func wingLift(_ t: Double) -> CGFloat {
        switch mood {
        case .cheering: return 1.1 + sin(t * 6) * 0.25
        case .happy: return 0.55 + sin(t * 3.2) * 0.35
        case .listening: return 0.25
        default: return 0
        }
    }

    // MARK: Vẽ cú (hệ toạ độ 100x100, gốc giữa mặt)

    private func drawOwl(context: GraphicsContext, t: Double) {
        // Tai (tam giác bo tròn)
        for side in [-1.0, 1.0] {
            var ear = Path()
            ear.move(to: CGPoint(x: side * 34, y: -38))
            ear.addLine(to: CGPoint(x: side * 18, y: -52))
            ear.addLine(to: CGPoint(x: side * 10, y: -34))
            ear.closeSubpath()
            context.fill(Path { p in p.addPath(ear) }, with: .color(bodyColor))
        }

        // Thân
        let bodyPath = Path(ellipseIn: CGRect(x: -32, y: -36, width: 64, height: 74))
        context.fill(bodyPath, with: .color(bodyColor))

        // Bụng
        let belly = Path(ellipseIn: CGRect(x: -20, y: -6, width: 40, height: 40))
        context.fill(belly, with: .color(bellyColor))

        // Cánh — vẫy/nâng theo mood
        for side in [-1.0, 1.0] {
            context.saveState()
            context.translateBy(x: side * 30, y: 6)
            context.rotate(by: .radians(side * -wingLift(t)))
            let wing = Path(ellipseIn: CGRect(x: -8, y: -16, width: 16, height: 34))
            context.fill(wing, with: .color(wingColor))
            context.restoreState()
        }

        // Mắt (chớp)
        let eyeScale = blinkScale(t)
        for side in [-1.0, 1.0] {
            context.saveState()
            context.translateBy(x: side * 13, y: -18)
            context.scaleBy(x: 1, y: eyeScale)
            context.fill(Path(ellipseIn: CGRect(x: -8, y: -8, width: 16, height: 16)), with: .color(.white))
            if eyeScale > 0.5 {
                let lookX = mood == .thinking ? side * 2.5 : sin(t * 1.1) * 1.5
                context.fill(Path(ellipseIn: CGRect(x: lookX - 3.5, y: -2.5, width: 7, height: 7)), with: .color(Color(red: 0.25, green: 0.18, blue: 0.12)))
                context.fill(Path(ellipseIn: CGRect(x: lookX - 1.5, y: -4.5, width: 2.5, height: 2.5)), with: .color(.white))
            }
            context.restoreState()
        }

        // Mỏ — mở/đóng khi nói
        let open = beakOpen(t)
        var beak = Path()
        beak.move(to: CGPoint(x: -6, y: -8))
        beak.addLine(to: CGPoint(x: 6, y: -8))
        beak.addLine(to: CGPoint(x: 0, y: 2 + open * 8))
        beak.closeSubpath()
        context.fill(beak, with: .color(Color(red: 1.0, green: 0.62, blue: 0.2)))

        // Chân
        for side in [-1.0, 1.0] {
            context.fill(Path(ellipseIn: CGRect(x: side * 14 - 6, y: 36, width: 12, height: 6)),
                         with: .color(Color(red: 1.0, green: 0.62, blue: 0.2)))
        }

        // Hiệu ứng theo mood
        switch mood {
        case .listening:
            // sóng âm phát ra từ tai phải
            for i in 0..<3 {
                let progress = (t * 1.6 + Double(i) * 0.33).truncatingRemainder(dividingBy: 1)
                var wave = Path()
                wave.addArc(center: CGPoint(x: 34, y: -20), radius: 8 + progress * 22,
                            startAngle: .radians(-0.9), endAngle: .radians(0.9), clockwise: false)
                context.stroke(wave, with: .color(Color.blue.opacity(1 - progress)), lineWidth: 2.5)
            }
        case .thinking:
            // tia lấp lánh trên đầu
            for i in 0..<3 {
                let x = -24 + Double(i) * 24
                let pulse = 0.6 + 0.4 * sin(t * 4 + Double(i) * 2.1)
                drawStar(context: context, center: CGPoint(x: x, y: -52 - (i == 1 ? 6 : 0)),
                         radius: 5 * pulse, color: Color.yellow)
            }
        case .cheering:
            for i in 0..<6 {
                let angle = Double(i) * .pi / 3 + t * 0.8
                let r = 44 + 4 * sin(t * 5 + Double(i))
                drawStar(context: context,
                         center: CGPoint(x: cos(angle) * r, y: sin(angle) * r * 0.9),
                         radius: 5, color: [Color.yellow, .pink, .cyan, .green][i % 4])
            }
        default:
            break
        }
    }

    private func drawStar(context: GraphicsContext, center: CGPoint, radius: CGFloat, color: Color) {
        var star = Path()
        for i in 0..<10 {
            let angle = -Double.pi / 2 + Double(i) * .pi / 5
            let r = i % 2 == 0 ? radius : radius * 0.45
            let point = CGPoint(x: center.x + cos(angle) * r, y: center.y + sin(angle) * r)
            if i == 0 { star.move(to: point) } else { star.addLine(to: point) }
        }
        star.closeSubpath()
        context.fill(star, with: .color(color))
    }
}

#Preview {
    VStack(spacing: 24) {
        ForEach([OwlMood.happy, .listening, .thinking, .speaking, .cheering], id: \.self) { mood in
            HStack {
                OwlMascotView(mood: mood, size: 90)
                Text("\(mood)").font(.caption)
            }
        }
    }
}
