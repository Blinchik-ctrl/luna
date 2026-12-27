import SwiftUI
import Charts

/// Расчёт статистики близости за выбранный период. Мастурбация считается отдельно от секса с партнёром.
struct IntimacyStats {
    struct Event { let date: Date; let e: SexEntry }
    let from: Date, to: Date
    let events: [Event]          // с партнёром
    let solo: Int
    let engine: CycleEngine
    let logs: [String: DayLog]

    init(logs: [String: DayLog], engine: CycleEngine, days: Int) {
        to = engine.today; from = engine.today.adding(-(days - 1))
        var ev: [Event] = [], s = 0
        for (k, l) in logs {
            guard let d = k.asDay, d >= from, d <= to else { continue }
            for e in l.sex { if e.type == .masturbation { s += 1 } else { ev.append(Event(date: d, e: e)) } }
        }
        events = ev.sorted { $0.e.time < $1.e.time }
        solo = s; self.engine = engine; self.logs = logs
    }

    var days: Int { from.days(to: to) + 1 }
    var total: Int { events.count }
    var perWeek: Double { Double(total) / Double(days) * 7 }
    var activeDays: Set<Date> { Set(events.map(\.date)) }

    var lastAll: Date? {
        logs.compactMap { k, l in l.sex.contains { $0.type != .masturbation } ? k.asDay : nil }.filter { $0 <= to }.max()
    }

    var longestGap: Int {
        let d = activeDays.sorted()
        return zip(d, d.dropFirst()).map { $0.days(to: $1) - 1 }.max() ?? 0
    }

    /// Количество по дням для тепловой карты (только последние 18 недель периода).
    func count(on d: Date) -> Int { logs[d.key]?.sex.filter { $0.type != .masturbation }.count ?? 0 }

    var byWeekday: [(String, Int)] {
        let names = ["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"]
        var c = [Int](repeating: 0, count: 7)
        for e in events { c[(Cal.cal.component(.weekday, from: e.date) + 5) % 7] += 1 }
        return zip(names, c).map { ($0, $1) }
    }

    /// Частота на 10 дней фазы: фазы разной длины, иначе сравнение нечестное.
    var byPhase: [(Phase, Double, Int)] {
        var cnt: [Phase: Int] = [:], len: [Phase: Int] = [:]
        var d = from
        while d <= to { if let p = engine.phase(on: d) { len[p, default: 0] += 1 }; d = d.adding(1) }
        for e in events { if let p = engine.phase(on: e.date) { cnt[p, default: 0] += 1 } }
        return Phase.allCases.map { p in (p, len[p, default: 0] > 0 ? Double(cnt[p, default: 0]) / Double(len[p]!) * 10 : 0, cnt[p, default: 0]) }
    }

    var byProtection: [(Protection, Int)] {
        Protection.allCases.map { p in (p, events.filter { $0.e.protection == p }.count) }.filter { $0.1 > 0 }
    }

    var unprotectedFertile: Int { events.filter { $0.e.isRisky && engine.isFertile($0.date) }.count }
    var inFertile: Int { events.filter { engine.isFertile($0.date) }.count }
    var orgasmRate: Double? { total == 0 ? nil : Double(events.filter(\.e.orgasm).count) / Double(total) }

    var byTimeOfDay: [(String, Int)] {
        let b = [("Утро", 5..<12), ("День", 12..<17), ("Вечер", 17..<23)]
        var c = [0, 0, 0, 0]
        for e in events {
            let h = Cal.cal.component(.hour, from: e.e.time)
            c[b.firstIndex { $0.1.contains(h) } ?? 3] += 1
        }
        return [("Утро", c[0]), ("День", c[1]), ("Вечер", c[2]), ("Ночь", c[3])]
    }
}

struct IntimacyView: View {
    @Environment(Store.self) private var store
    @State private var range = 90

    private let ranges = [(30, "Месяц"), (90, "3 мес"), (182, "Полгода"), (365, "Год")]

    var body: some View {
        let s = IntimacyStats(logs: store.logs, engine: store.engine, days: range)
        ScrollView {
            VStack(spacing: 16) {
                Picker("Период", selection: $range) { ForEach(ranges, id: \.0) { Text($0.1).tag($0.0) } }
                    .pickerStyle(.segmented)
                if s.total == 0 && s.solo == 0 {
                    EmptyState(icon: "heart", title: "За этот период записей нет", hint: "Отмечай близость в листе дня: здесь появятся частота, ритм по дням недели и фазам цикла.").card()
                } else {
                    headline(s)
                    heatmap(s)
                    if store.isPartner {
                        if store.snapshot?.showFertility == true && s.unprotectedFertile > 0 { fertileCard(s) }
                        if store.snapshot?.showFertility == true { phases(s) }
                    } else {
                        if store.profile.goal != .track || s.unprotectedFertile > 0 { fertileCard(s) }
                        phases(s)
                    }
                    weekdays(s).reveal()
                    protection(s).reveal()
                    details(s).reveal()
                }
                Text(store.isPartner ? "Доступ к этим данным открыт владельцем в настройках." : "Эти данные видишь только ты. Партнёру они доступны, только если это включено в настройках партнёра.")
                    .font(.footnote).foregroundStyle(Theme.subtle).multilineTextAlignment(.center).padding(.top, 4)
            }
            .frame(maxWidth: 520).frame(maxWidth: .infinity)
            .padding(.horizontal, 20).padding(.bottom, 24)
        }
        .background(Theme.bg)
        .navigationTitle("Близость")
        .animation(.snappy, value: range)
    }

    // MARK: Блоки

    private func headline(_ s: IntimacyStats) -> some View {
        let last = s.lastAll.map { s.to.days(to: $0) == 0 ? "сегодня" : "\(daysText(abs(s.to.days(to: $0)))) назад" } ?? "нет"
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(s.total)").font(.system(.largeTitle, design: .rounded, weight: .bold)).foregroundStyle(Theme.ink)
                    .contentTransition(.numericText())
                Text(timesText(s.total)).font(.roundedStyle(.title3, .medium)).foregroundStyle(Theme.subtle)
                Spacer()
            }
            HStack(spacing: 0) {
                metric(dec(s.perWeek), "в неделю")
                metric("\(s.activeDays.count)", "дней из \(s.days)")
                metric(last, "последний раз")
                metric(daysText(s.longestGap), "самая долгая пауза")
            }
        }
        .card()
    }

    private func metric(_ v: String, _ t: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(v).font(.roundedStyle(.subheadline, .bold)).foregroundStyle(Theme.ink).lineLimit(1).minimumScaleFactor(0.7)
            Text(t).font(.caption2).foregroundStyle(Theme.subtle).lineLimit(2)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Тепловая карта последних 18 недель: столбец = неделя, строка = день недели.
    private func heatmap(_ s: IntimacyStats) -> some View {
        let weeks = 18
        let mondayNow = s.to.adding(-((Cal.cal.component(.weekday, from: s.to) + 5) % 7))
        let start = mondayNow.adding(-(weeks - 1) * 7)
        return VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "Ритм", icon: "square.grid.3x3.fill", color: Theme.coral)
            HStack(alignment: .top, spacing: 3) {
                VStack(spacing: 3) {
                    ForEach(Array(["Пн", "", "Ср", "", "Пт", "", "Вс"].enumerated()), id: \.offset) { Text($0.element).font(.caption2).foregroundStyle(Theme.subtle).frame(height: 14) }
                }.frame(width: 16)
                ForEach(0..<weeks, id: \.self) { w in
                    VStack(spacing: 3) {
                        ForEach(0..<7, id: \.self) { d in
                            let day = start.adding(w * 7 + d)
                            let c = day > s.to ? -1 : s.count(on: day)
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(c < 0 ? Color.clear : c == 0 ? Theme.cardAlt : Theme.coral.opacity(c == 1 ? 0.55 : 1))
                                .frame(height: 14)
                                .overlay { if day == s.to { RoundedRectangle(cornerRadius: 3).stroke(Theme.ink, lineWidth: 1) } }
                        }
                    }
                }
            }
            HStack(spacing: 6) {
                Text("\(start.fmt("d MMM")) – сегодня").font(.caption2).foregroundStyle(Theme.subtle)
                Spacer()
                legend(Theme.cardAlt, "нет"); legend(Theme.coral.opacity(0.55), "1"); legend(Theme.coral, "2+")
            }
        }
        .card()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Ритм за 18 недель: \(s.total) \(timesText(s.total)) за выбранный период")
    }

    private func legend(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 3) { RoundedRectangle(cornerRadius: 2).fill(c).frame(width: 10, height: 10); Text(t).font(.caption2).foregroundStyle(Theme.subtle) }
    }

    private func fertileCard(_ s: IntimacyStats) -> some View {
        let conceive = store.profile.goal == .conceive
        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: conceive ? "heart.circle.fill" : "exclamationmark.shield.fill")
                .font(.title2).foregroundStyle(conceive ? Theme.teal : Theme.peach)
            VStack(alignment: .leading, spacing: 4) {
                Text(conceive ? "В фертильные дни: \(s.inFertile) \(timesText(s.inFertile))" : "Без защиты в фертильные дни: \(s.unprotectedFertile) \(timesText(s.unprotectedFertile))")
                    .font(.roundedStyle(.headline)).foregroundStyle(Theme.ink)
                Text(conceive ? "Шанс зачатия выше всего за 1–2 дня до овуляции и в её день." : "В эти дни вероятность беременности самая высокая. Прогноз окна приблизительный.")
                    .font(.footnote).foregroundStyle(Theme.subtle)
            }
            Spacer(minLength: 0)
        }.card()
    }

    private func phases(_ s: IntimacyStats) -> some View {
        let data = s.byPhase
        let top = data.max { $0.1 < $1.1 }
        return VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "По фазам цикла", icon: "circle.dashed", color: Theme.violet)
            if let top, top.1 > 0 {
                Text("Чаще всего в \(top.0.title.lowercased().replacingOccurrences(of: "ая", with: "ую")) фазу").font(.subheadline).foregroundStyle(Theme.ink)
            }
            Chart(data, id: \.0) { x in
                BarMark(x: .value("На 10 дней", x.1), y: .value("Фаза", x.0.title))
                    .foregroundStyle(Theme.color(x.0).gradient).cornerRadius(6)
                    .annotation(position: .trailing) { Text("\(x.2)").font(.caption2.weight(.semibold)).foregroundStyle(Theme.subtle) }
            }
            .chartXAxis(.hidden)
            .frame(height: 150)
            Text("Длина полосы: частота на 10 дней фазы, число: сколько раз всего.").font(.caption2).foregroundStyle(Theme.subtle)
        }.card()
    }

    private func weekdays(_ s: IntimacyStats) -> some View {
        let data = s.byWeekday
        let maxV = data.map(\.1).max() ?? 0
        return VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "По дням недели", icon: "calendar", color: Theme.peach)
            Chart(data, id: \.0) { x in
                BarMark(x: .value("День", x.0), y: .value("Раз", x.1), width: .ratio(0.6))
                    .foregroundStyle(x.1 == maxV && maxV > 0 ? Theme.coral.gradient : Theme.coral.opacity(0.35).gradient).cornerRadius(6)
            }
            .chartYAxis(.hidden)
            .frame(height: 130)
            HStack {
                ForEach(s.byTimeOfDay, id: \.0) { t in
                    VStack(spacing: 2) {
                        Text("\(t.1)").font(.roundedStyle(.subheadline, .bold)).foregroundStyle(Theme.ink)
                        Text(t.0).font(.caption2).foregroundStyle(Theme.subtle)
                    }.frame(maxWidth: .infinity)
                }
            }
        }.card()
    }

    private func protection(_ s: IntimacyStats) -> some View {
        let data = s.byProtection
        let color: (Protection) -> Color = { p in
            switch p { case .condom: return Theme.teal; case .none: return Theme.coral; case .withdrawal: return Theme.peach; case .other: return Theme.lavender }
        }
        return VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "Защита", icon: "shield.lefthalf.filled", color: Theme.teal)
            HStack(spacing: 16) {
                Chart(data, id: \.0) { x in
                    SectorMark(angle: .value("Раз", x.1), innerRadius: .ratio(0.62), angularInset: 2)
                        .foregroundStyle(color(x.0)).cornerRadius(4)
                }
                .frame(width: 120, height: 120)
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(data, id: \.0) { x in
                        HStack(spacing: 8) {
                            Circle().fill(color(x.0)).frame(width: 10, height: 10)
                            Text(x.0.title).font(.subheadline).foregroundStyle(Theme.ink)
                            Spacer()
                            Text("\(Int((Double(x.1) / Double(max(s.total, 1)) * 100).rounded()))%").font(.roundedStyle(.subheadline, .semibold)).foregroundStyle(Theme.subtle)
                        }
                    }
                }
            }
        }.card()
    }

    private func details(_ s: IntimacyStats) -> some View {
        VStack(spacing: 0) {
            if !store.isPartner, let r = s.orgasmRate {     // партнёру это поле не передаётся, был бы ложный 0%
                row("Оргазм", "\(Int((r * 100).rounded()))%", "heart.text.square")
            }
            if !store.isPartner { row("Мастурбация", "\(s.solo) \(timesText(s.solo))", "hand.raised") }
            row("В среднем за месяц", dec(s.perWeek * 30 / 7), "calendar.badge.clock")
        }.card(6)
    }

    private func row(_ t: String, _ v: String, _ icon: String) -> some View {
        HStack {
            Image(systemName: icon).foregroundStyle(Theme.coral).frame(width: 24)
            Text(t).foregroundStyle(Theme.ink)
            Spacer()
            Text(v).font(.roundedStyle(.subheadline, .semibold)).foregroundStyle(Theme.subtle)
        }
        .padding(.horizontal, 10).frame(minHeight: 44)
    }
}

/// Одна цифра после запятой, по-русски: 0,6.
func dec(_ v: Double) -> String { v.formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "ru_RU"))) }

func timesText(_ n: Int) -> String {
    let a = abs(n) % 100, b = a % 10
    if a > 10 && a < 20 { return "раз" }
    if (2...4).contains(b) { return "раза" }
    return "раз"
}
