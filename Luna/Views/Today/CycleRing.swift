import SwiftUI

/// Освещённая часть плоской луны (экран блокировки).
struct MoonShape: Shape {
    var fraction: Double      // доля освещённого диска 0...1
    var waxing: Bool
    var animatableData: Double { get { fraction } set { fraction = newValue } }
    func path(in rect: CGRect) -> Path {
        let r = min(rect.width, rect.height) / 2
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let f = min(max(fraction, 0), 1)
        guard f > 0.01 else { return Path() }
        let rx = r * abs(1 - 2 * f)
        let side: CGFloat = waxing ? 1 : -1
        var p = Path()
        let n = 48
        for i in 0...n {
            let t = Double.pi * Double(i) / Double(n)
            let pt = CGPoint(x: c.x + side * r * sin(t), y: c.y - r * cos(t))
            i == 0 ? p.move(to: pt) : p.addLine(to: pt)
        }
        let tSide: CGFloat = f < 0.5 ? side : -side
        for i in stride(from: n, through: 0, by: -1) {
            let t = Double.pi * Double(i) / Double(n)
            p.addLine(to: CGPoint(x: c.x + tSide * rx * sin(t), y: c.y - r * cos(t)))
        }
        p.closeSubpath()
        return p
    }
}

struct MoonView: View {
    let fraction: Double
    let waxing: Bool
    var body: some View {
        ZStack {
            Circle().fill(LinearGradient(colors: [Color(light: 0x4A3F66, dark: 0x2E2745), Color(light: 0x2D2645, dark: 0x1B1628)], startPoint: .top, endPoint: .bottom))
            MoonShape(fraction: fraction, waxing: waxing)
                .fill(RadialGradient(colors: [Theme.moon, Color(light: 0xFFE2A8, dark: 0xFFDFA0)], center: .center, startRadius: 0, endRadius: 80))
                .shadow(color: Theme.moon.opacity(0.9), radius: 10)
        }
        .clipShape(Circle())
        .overlay(Circle().stroke(.white.opacity(0.15), lineWidth: 1))
        .shadow(color: Theme.moon.opacity(0.35 * fraction), radius: 18)
    }
}

/// Геометрия цикла на круге: где какая фаза и какая луна. Положение `pos` - дни от начала цикла, 0.5 = середина первого дня.
struct DialModel: Equatable {
    let len: Double, period: Double, ovulation: Double, todayPos: Double

    init(cycle: CycleInfo, cycleDay: Int) {
        let l = max(cycle.length, 1)
        len = Double(l)
        period = Double(min(cycle.periodDays, l))
        ovulation = Double(cycle.ovulation.map { min(max(cycle.start.days(to: $0), 0), l - 1) } ?? max(1, l - 14))
        todayPos = min(Double(cycleDay) - 0.5, len - 0.5)
    }

    func clamp(_ p: Double) -> Double { min(max(p, 0.5), len - 0.5) }
    func pos(rot: Double) -> Double { clamp(todayPos - rot * len) }

    /// Кольцо упирается в края цикла: дальше тянется, как резинка.
    func rubber(_ rot: Double) -> Double {
        let hi = (todayPos - 0.5) / len, lo = -(len - 0.5 - todayPos) / len
        if rot > hi { return hi + 0.07 * (1 - exp(-(rot - hi) / 0.12)) }
        if rot < lo { return lo - 0.07 * (1 - exp((rot - lo) / 0.12)) }
        return rot
    }

    func moon(_ p: Double) -> (Double, Bool) {
        let o = ovulation + 0.5
        return p <= o ? (max(0.07, p / max(o, 1)), true) : (max(0.07, 1 - (p - o) / max(len - o, 1)), false)
    }

    /// Плавные переходы цвета на границах фаз.
    func stops(_ color: (Phase) -> Color) -> [Gradient.Stop] {
        let b = [0, period, max(period, ovulation - 1), max(period, min(len, ovulation + 2)), len].map { $0 / len }
        let phases: [Phase] = [.menstrual, .follicular, .ovulatory, .luteal], w = 0.012
        var out: [Gradient.Stop] = []
        for (i, p) in phases.enumerated() where b[i + 1] - b[i] > w * 2 {
            out.append(.init(color: color(p), location: i == 0 ? 0 : b[i] + w)); out.append(.init(color: color(p), location: b[i + 1] - w))
        }
        out.append(.init(color: color(.menstrual), location: 1))
        return out
    }
}

/// Кольцо, которое можно оттянуть пальцем: у точки `at` оно выгибается и истончается.
struct ElasticRing: Shape {
    var pull: Double          // на сколько пунктов оттянуто (наружу плюс)
    var at: Double            // доля круга от верха по часовой
    var width: Double
    static func bump(_ a: Double, at: Double) -> Double {
        var d = abs(a - at).truncatingRemainder(dividingBy: 1); d = min(d, 1 - d)
        return exp(-(d / 0.085) * (d / 0.085))
    }
    func path(in r: CGRect) -> Path {
        let c = CGPoint(x: r.midX, y: r.midY), R = min(r.width, r.height) / 2, n = 200
        var p = Path()
        for side in [1.0, -1.0] {
            for i in 0...n {
                let t = Double(i) / Double(n), g = Self.bump(t, at: at)
                let w = width * (1 - min(0.45, abs(pull) / 60) * g)
                let rad = R + pull * g + side * w / 2, a = t * 2 * .pi - .pi / 2
                let pt = CGPoint(x: c.x + cos(a) * rad, y: c.y + sin(a) * rad)
                i == 0 ? p.move(to: pt) : p.addLine(to: pt)
            }
            p.closeSubpath()
        }
        return p
    }
}

/// Диск цикла: кольцо фаз поворачивается вокруг луны, метка стоит на месте, луна показывает фазу дня под меткой.
/// Animatable: при возврате кольца каждый кадр пересчитывается и луна, и номер дня.
struct CycleDial: View, Animatable {
    var rot: Double           // поворот кольца в долях круга
    var pull: Double
    var finger: Double
    let model: DialModel
    let phase: (Int) -> Phase
    let size: CGFloat
    var paused = false
    var animatableData: AnimatablePair<Double, Double> {
        get { .init(rot, pull) }
        set { rot = newValue.first; pull = newValue.second }
    }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    var body: some View {
        let stroke = size * 0.075
        let pos = model.pos(rot: rot), day = Int(pos), ph = phase(day), color = Theme.color(ph), moon = model.moon(pos)
        ZStack {
            ElasticRing(pull: pull, at: finger, width: stroke)
                .fill(AngularGradient(stops: model.stops(Theme.color), center: .center, angle: .degrees(rot * 360 - 90)), style: FillStyle(eoFill: true))
                .frame(width: size, height: size)
                .shadow(color: color.opacity(0.5), radius: 16)
            ticks(stroke).frame(width: size, height: size)      // холст шире кольца, но раскладку не растягивает
            marker(stroke, color)
            VStack(spacing: size * 0.02) {
                Moon3DView(fraction: moon.0, waxing: moon.1, tint: UIColor(color), paused: paused)
                    .frame(width: size * 0.52, height: size * 0.52)
                    .background(Circle().fill(color.opacity(0.22)).blur(radius: 20).scaleEffect(1.18))
                    .scaleEffect(1 + min(0.05, abs(rot) * 0.2))
                Text("День \(day + 1)").font(.rounded(size * 0.105, .bold)).foregroundStyle(.white).monospacedDigit()
                Label { Text(ph.title).foregroundStyle(.white.opacity(0.9)) } icon: { Image(systemName: Theme.icon(ph)).foregroundStyle(color) }.font(.roundedStyle(.footnote, .medium))
            }
        }
        .frame(width: size, height: size)
        .onAppear { if !reduceMotion { pulse = true } }
    }

    /// Точка на каждый день: по ним видно, что кольцо крутится, и легко считать дни.
    private func ticks(_ stroke: Double) -> some View {
        Canvas { ctx, s in
            let c = CGPoint(x: s.width / 2, y: s.height / 2), R = size / 2
            for i in 0..<Int(model.len) {
                var t = ((Double(i) + 0.5) / model.len + rot).truncatingRemainder(dividingBy: 1); if t < 0 { t += 1 }
                let r = R + pull * ElasticRing.bump(t, at: finger), a = t * 2 * .pi - .pi / 2
                let big = i == Int(model.ovulation), d = big ? stroke * 0.42 : stroke * 0.16
                let rect = CGRect(x: c.x + cos(a) * r - d / 2, y: c.y + sin(a) * r - d / 2, width: d, height: d)
                if big { ctx.stroke(Path(ellipseIn: rect), with: .color(.white.opacity(0.9)), lineWidth: 1.5) }
                else { ctx.fill(Path(ellipseIn: rect), with: .color(.white.opacity(0.55))) }
            }
        }
        .frame(width: size + 80, height: size + 80)
        .allowsHitTesting(false)
    }

    private func marker(_ stroke: Double, _ color: Color) -> some View {
        let t = model.todayPos / model.len, r = size / 2 + pull * ElasticRing.bump(t, at: finger), a = t * 2 * .pi - .pi / 2
        return ZStack {
            Circle().fill(color.opacity(0.35)).frame(width: stroke * 2.1, height: stroke * 2.1)
                .scaleEffect(pulse ? 1.25 : 0.85).opacity(pulse ? 0.25 : 0.75)
                .animation(reduceMotion ? nil : .easeInOut(duration: 1.3).repeatForever(autoreverses: true), value: pulse)
            Circle().fill(.white).frame(width: stroke * 1.35, height: stroke * 1.35).shadow(color: .black.opacity(0.35), radius: 4, y: 1)
            Circle().fill(color).frame(width: stroke * 0.7, height: stroke * 0.7)
        }
        .offset(x: cos(a) * r, y: sin(a) * r)
        .allowsHitTesting(false)
    }
}
