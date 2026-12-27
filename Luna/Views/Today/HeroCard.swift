import SwiftUI

/// Главная карточка: небо, диск цикла и заголовок. Состояние жеста живёт здесь, чтобы вращение не перерисовывало весь экран.
struct HeroCard: View {
    let engine: CycleEngine
    let status: TodayStatus
    let cycle: CycleInfo
    let size: CGFloat
    let showFertility: Bool
    let burst: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("dial.used") private var used = false
    @State private var rot = 0.0
    @State private var pull = 0.0
    @State private var finger = 0.0
    @State private var raw = 0.0            // угол пальца без резинки
    @State private var lastAngle = 0.0
    @State private var preview: Int?        // какой день цикла показывает кольцо, пока его держат
    @State private var visible = true
    @State private var entered = false

    private var model: DialModel { DialModel(cycle: cycle, cycleDay: status.cycleDay) }
    private func date(_ i: Int) -> Date { cycle.start.adding(i) }
    private func phase(_ i: Int) -> Phase { engine.phase(on: date(i)) ?? status.phase }

    var body: some View {
        let m = model, shown = phase(preview ?? Int(m.todayPos))
        VStack(spacing: 14) {
            CycleDial(rot: rot, pull: pull, finger: finger, model: m, phase: phase, size: size, paused: !visible)
                .overlay {
                    // палец ловим только на самом кольце: по остальной карточке экран прокручивается как обычно
                    PanCatcher(hit: { p, s in
                        let r = hypot(p.x - s.width / 2, p.y - s.height / 2)
                        return abs(r - size / 2) < 30
                    }, on: gesture).frame(width: size + 60, height: size + 60)
                }
                .padding(size * 0.04)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(preview.map { spoken($0) } ?? "День \(status.cycleDay) цикла. Фаза: \(status.phase.title).")
                .accessibilityAdjustableAction { d in
                    let i = min(max((preview ?? Int(m.todayPos)) + (d == .increment ? 1 : -1), 0), Int(m.len) - 1)
                    preview = i == Int(m.todayPos) ? nil : i
                    withAnimation(.snappy) { rot = (m.todayPos - Double(i) - 0.5) / m.len }
                }
            headline
            if let p = engine.periodNow, preview == nil { PeriodDrops(now: p).transition(.scale(scale: 0.8).combined(with: .opacity)) }
            if !used && preview == nil {
                Label("Покрути кольцо и увидишь любой день", systemImage: "hand.draw").font(.caption).foregroundStyle(.white.opacity(0.55))
            }
        }
        .padding(.vertical, 24).padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
        .background(NightSky(tint: Theme.color(shown), paused: !visible))
        .overlay { Burst(trigger: burst) }
        .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 34, style: .continuous).stroke(.white.opacity(0.08)))
        .background(   // тень у статичной фигуры: иначе пересчёт на каждом кадре звёзд и луны
            RoundedRectangle(cornerRadius: 34, style: .continuous).fill(Color(hex: 0x1D1636))
                .shadow(color: Theme.color(shown).opacity(0.35), radius: 24, y: 10))
        .environment(\.colorScheme, .dark)        // карточка всегда ночная: в светлой теме яркие цвета фаз терялись на фоне
        .animation(.easeInOut(duration: 0.5), value: shown)
        .animation(.snappy, value: preview)
        .onVisible { visible = $0 }
        .task { await enter() }
    }

    // MARK: Жест

    private func gesture(_ e: PanCatcher.Event, _ s: CGSize) {
        func angle(_ p: CGPoint) -> Double { atan2(p.y - s.height / 2, p.x - s.width / 2) / (2 * .pi) + 0.25 }
        let m = model
        switch e {
        case .began(let p):
            raw = rot; lastAngle = angle(p); finger = lastAngle; preview = Int(m.pos(rot: rot)); Haptic.tap()
        case .moved(let p, _):
            var d = angle(p) - lastAngle
            if d > 0.5 { d -= 1 } else if d < -0.5 { d += 1 }
            lastAngle += d; raw += d; finger = lastAngle
            let out = hypot(p.x - s.width / 2, p.y - s.height / 2) - size / 2
            rot = m.rubber(raw)
            pull = 34 * tanh(out / 70)            // чем дальше, тем туже
            let day = Int(m.pos(rot: rot))
            if day != preview { Haptic.select(); preview = day }
        case .ended:
            used = true; preview = nil
            if abs(rot) > 0.01 { Haptic.tap() }
            withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.75, dampingFraction: 0.52)) { rot = 0; pull = 0 }
        }
    }

    /// Первое появление: кольцо докручивается до сегодня, луна проходит фазы. Новичку раз качнётся само: видно, что его можно тянуть.
    private func enter() async {
        guard !entered else { return }
        entered = true
        #if DEBUG
        if let r = Snap.env("LUNA_ROT").flatMap(Double.init) {
            rot = model.rubber(r); pull = Snap.num("LUNA_PULL", 0); finger = Snap.num("LUNA_FINGER", 0.6); preview = Int(model.pos(rot: rot)); return
        }
        #endif
        #if DEBUG
        if let mode = Snap.env("LUNA_DRAG") {      // тот же обработчик жеста, что у пальца: четверть оборота с оттяжкой
            let s = CGSize(width: size + 60, height: size + 60)
            func pt(_ t: Double, _ r: Double) -> CGPoint { CGPoint(x: s.width / 2 + cos(t) * r, y: s.height / 2 + sin(t) * r) }
            gesture(.began(pt(0, size / 2)), s)
            for i in 1...20 { gesture(.moved(pt(-Double(i) / 20 * .pi / 2, size / 2 + Double(i) * 2), .zero), s); try? await Task.sleep(for: .milliseconds(16)) }
            print("DRAG", rot, pull, preview ?? -1)
            if mode == "release" { gesture(.ended(.zero), s); try? await Task.sleep(for: .seconds(1)); print("RELEASED", rot, pull, preview ?? -1) }
            return
        }
        #endif
        guard !reduceMotion else { return }
        rot = 0.3
        withAnimation(.spring(response: 1.2, dampingFraction: 0.72)) { rot = 0 }
        guard !used else { return }
        try? await Task.sleep(for: .seconds(2.2))
        guard !Task.isCancelled, preview == nil else { return }
        finger = 0.6
        withAnimation(.easeInOut(duration: 0.45)) { rot = -0.05; pull = 14 }
        try? await Task.sleep(for: .seconds(0.45))
        if preview == nil { withAnimation(.spring(response: 0.7, dampingFraction: 0.45)) { rot = 0; pull = 0 } }
    }

    // MARK: Заголовок

    private func spoken(_ i: Int) -> String { "\(date(i).fmt("d MMMM")), день \(i + 1), \(phase(i).title)" }

    private var headline: some View {
        let t = preview.map(previewText) ?? todayText
        return VStack(spacing: 4) {
            Text(t.0).font(.system(.title2, design: .rounded, weight: .bold)).foregroundStyle(.white).multilineTextAlignment(.center)
                .contentTransition(.numericText())
            Text(t.1 ?? " ").font(.subheadline).foregroundStyle(.white.opacity(0.72)).multilineTextAlignment(.center)
            if status.imprecise, preview == nil { Text("Прогноз неточный: циклы нерегулярны").font(.footnote).foregroundStyle(Theme.peach) }
        }
        .animation(.spring, value: t.0)
        .accessibilityElement(children: .combine)
    }

    private func previewText(_ i: Int) -> (String, String?) {
        let d = date(i), off = engine.today.days(to: d)
        let when = off == 0 ? "сегодня" : off == 1 ? "завтра" : off == -1 ? "вчера" : off > 0 ? "через \(daysText(off))" : "\(daysText(-off)) назад"
        var what = "\(phase(i).title) фаза"
        if engine.isActualPeriod(d) { what = "Месячные" }
        else if engine.isPredictedPeriod(d) { what = "Прогноз месячных" }
        else if showFertility, engine.isOvulation(d) { what = "Овуляция" }
        else if showFertility, engine.isFertile(d) { what = "Шанс забеременеть \(engine.chance(on: d).title)" }
        return ("\(d.fmt("d MMMM")), \(when)", what)
    }

    private var todayText: (String, String?) {
        let s = status
        if let p = engine.periodNow {
            let end = p.left == 0 ? "По прогнозу последний день" : "Ещё примерно \(daysText(p.left)), до \(p.end.fmt("d MMMM"))"
            return ("Месячные, день \(p.day)", end)
        }
        if s.periodToday { return ("Месячные, день \(s.cycleDay)", "Обычно к этому дню заканчиваются") }
        if s.delay > 0 { return ("Задержка \(daysText(s.delay))", s.delay >= 5 ? "Можно сделать тест на беременность" : "Небольшая задержка бывает и в норме") }
        if s.daysToPeriod == 0 { return ("Месячные ожидаются сегодня", "Отметь, если начались") }
        let next = s.daysToPeriod.map { "Месячные через \(daysText($0))" }
        if showFertility, let o = s.daysToOvulation { return (o == 0 ? "Овуляция сегодня" : "Овуляция через \(daysText(o))", next) }
        return (next ?? "\(s.phase.title) фаза", engine.rawNextStart.map { "Ожидаются \($0.fmt("d MMMM"))" })
    }
}

/// Капли по дням месячных: прошедшие залиты, оставшиеся по прогнозу контуром.
struct PeriodDrops: View {
    let now: PeriodNow
    @State private var shown = false
    var body: some View {
        HStack(spacing: 10) {
            ForEach(1...max(now.total, 1), id: \.self) { i in
                Image(systemName: i <= now.day ? "drop.fill" : "drop")
                    .font(.system(size: i == now.day ? 24 : 17, weight: .semibold))
                    .foregroundStyle(i <= now.day ? Theme.coral : .white.opacity(0.45))
                    .shadow(color: i == now.day ? Theme.coral.opacity(0.8) : .clear, radius: 8)
                    .scaleEffect(shown ? 1 : 0.2).opacity(shown ? 1 : 0)
                    .animation(.spring(duration: 0.5, bounce: 0.5).delay(Double(i) * 0.06), value: shown)
            }
        }
        .padding(.top, 2)
        .onAppear { shown = true }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("День \(now.day) из примерно \(now.total)")
    }
}
