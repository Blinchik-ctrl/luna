import SwiftUI

/// Тёмное небо-карточка: градиент с оттенком фазы, мерцающие звёзды и редкая падающая звезда.
struct NightSky: View {
    let tint: Color
    var paused = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Star { let x, y, r, phase, speed: Double }
    private static let stars: [Star] = {
        var s: UInt64 = 0xC0FFEE
        func rnd() -> Double { s = s &* 6364136223846793005 &+ 1442695040888963407; return Double(s >> 11) / Double(1 << 53) }
        return (0..<90).map { _ in Star(x: rnd(), y: rnd(), r: 0.4 + pow(rnd(), 3) * 1.6, phase: rnd() * .pi * 2, speed: 0.6 + rnd() * 1.6) }
    }()

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x120E22), Color(hex: 0x1D1636), Color(hex: 0x2A1D3F)], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [tint.opacity(0.45), .clear], center: .center, startRadius: 10, endRadius: 260)
                .blendMode(.screen)
            if reduceMotion {
                Canvas { ctx, size in draw(ctx, size, t: 0) }
            } else {
                TimelineView(.animation(minimumInterval: 1 / 30, paused: paused)) { tl in
                    Canvas { ctx, size in draw(ctx, size, t: tl.date.timeIntervalSinceReferenceDate) }
                }
            }
        }
    }

    private func draw(_ ctx: GraphicsContext, _ size: CGSize, t: Double) {
        for s in Self.stars {
            let a = reduceMotion ? 0.7 : 0.45 + 0.55 * (0.5 + 0.5 * sin(t * s.speed + s.phase))
            let rect = CGRect(x: s.x * size.width - s.r, y: s.y * size.height - s.r, width: s.r * 2, height: s.r * 2)
            ctx.fill(Path(ellipseIn: rect), with: .color(.white.opacity(a)))
        }
        guard !reduceMotion else { return }
        // Падающая звезда: раз в 9 с, летит 0.9 с по диагонали.
        let period = 9.0, k = t.truncatingRemainder(dividingBy: period) / 0.9
        guard k < 1 else { return }
        let seed = floor(t / period)
        let sx = (0.15 + (sin(seed * 12.9898) * 0.5 + 0.5) * 0.6) * size.width
        let sy = (0.05 + (cos(seed * 78.233) * 0.5 + 0.5) * 0.25) * size.height
        let head = CGPoint(x: sx + k * size.width * 0.35, y: sy + k * size.height * 0.22)
        let tail = CGPoint(x: head.x - size.width * 0.12, y: head.y - size.height * 0.075)
        var p = Path(); p.move(to: tail); p.addLine(to: head)
        ctx.stroke(p, with: .linearGradient(Gradient(colors: [.clear, .white.opacity(0.9 * (1 - k))]), startPoint: tail, endPoint: head),
                   style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
    }
}

extension Color {
    init(hex: UInt32) { self.init(red: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255) }
}
