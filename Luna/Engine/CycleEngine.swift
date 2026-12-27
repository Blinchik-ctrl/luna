import Foundation

enum Phase: String, Codable, CaseIterable {
    case menstrual, follicular, ovulatory, luteal
    var title: String {
        switch self {
        case .menstrual: return "Менструальная"
        case .follicular: return "Фолликулярная"
        case .ovulatory: return "Овуляторная"
        case .luteal: return "Лютеиновая"
        }
    }
}

enum Chance: Int, Comparable {
    case low, medium, high
    static func < (a: Chance, b: Chance) -> Bool { a.rawValue < b.rawValue }
    var title: String { ["низкий", "средний", "высокий"][rawValue] }
}

struct CycleInfo: Equatable {
    var start: Date
    var end: Date
    var periodDays: Int
    var ovulation: Date?
    var confirmed: Bool
    var fertileStart: Date?
    var fertileEnd: Date?
    var predicted: Bool
    var imprecise: Bool
    var length: Int { start.days(to: end) + 1 }
}

struct TodayStatus: Equatable {
    var cycleDay: Int
    var phase: Phase
    var daysToPeriod: Int?
    var delay: Int
    var daysToOvulation: Int?
    var chance: Chance
    var periodToday: Bool
    var imprecise: Bool
}

/// Идущие месячные: сегодня день `day`, по прогнозу осталось ещё `left` дней после сегодняшнего.
struct PeriodNow: Equatable {
    var day: Int
    var total: Int
    var end: Date
    var logged: Bool        // сегодня отмечено
    var left: Int { max(0, total - day) }
}

enum PeriodAsk: Equatable { case started, ongoing }

struct HealthCard: Identifiable, Equatable {
    var id: String
    var title: String
    var text: String
    var urgent = false
}

/// Чистый расчёт цикла. Всё считается в init, дальше только запросы.
struct CycleEngine {
    let today: Date
    private(set) var cycles: [CycleInfo] = []
    private(set) var periodDaySet: Set<Date> = []
    private(set) var spottingSet: Set<Date> = []
    private(set) var predictedLength = 28
    private(set) var periodLength = 5
    private(set) var sd = 0.0
    private(set) var window = 2
    private(set) var lengths: [Int] = []          // все завершённые циклы
    private(set) var periodLengths: [Int] = []    // длины месячных завершённых циклов
    private(set) var starts: [Date] = []
    private(set) var rawNextStart: Date?
    private(set) var delay = 0
    private(set) var lastFlow: Date?              // последний отмеченный день месячных
    private(set) var periodEnded = false          // после него есть явный ответ «нет»
    private(set) var answeredToday = false        // сегодня уже отмечено: да или нет

    var lastStart: Date? { starts.last }
    var imprecise: Bool { sd >= 5 }
    var hasData: Bool { !cycles.isEmpty }

    static let wilcox: [Int: Double] = [-5: 0.10, -4: 0.16, -3: 0.14, -2: 0.27, -1: 0.31, 0: 0.33]

    // MARK: Статистика

    static func weightedMean(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        var num = 0.0, den = 0.0
        for (i, v) in values.reversed().enumerated() { let w = pow(0.8, Double(i)); num += w * v; den += w }
        return num / den
    }

    static func stdDev(_ v: [Double]) -> Double {
        guard v.count >= 2 else { return 0 }
        let m = v.reduce(0, +) / Double(v.count)
        return (v.map { ($0 - m) * ($0 - m) }.reduce(0, +) / Double(v.count - 1)).squareRoot()
    }

    /// Прогноз длины: последние 6 циклов, выбросы <15 и >90 исключены, вес 0.8^возраст.
    static func forecastLength(_ lengths: [Int], fallback: Int) -> (length: Double, sd: Double) {
        let last6 = Array(lengths.suffix(6))
        // возраст считаем до фильтрации, чтобы выброс не «омолаживал» остальные
        var num = 0.0, den = 0.0
        var used: [Double] = []
        for (i, l) in last6.reversed().enumerated() where (15...90).contains(l) {
            let w = pow(0.8, Double(i)); num += w * Double(l); den += w; used.append(Double(l))
        }
        guard den > 0 else { return (Double(fallback), 0) }
        return (num / den, stdDev(used))
    }

    // MARK: Инициализация по записям

    init(logs: [String: DayLog], profile: Profile, today: Date) {
        self.today = today.day
        let days = logs.compactMap { k, v -> (Date, DayLog)? in k.asDay.map { ($0, v) } }.sorted { $0.0 < $1.0 }
        // будущие отметки не считаем: одна случайная ломала бы весь прогноз
        let flowDays = days.filter { $0.1.hasFlow && $0.0 <= self.today }.map(\.0)
        periodDaySet = Set(flowDays)
        spottingSet = Set(days.filter { $0.1.flow == .spotting }.map(\.0))

        // группы месячных: новый цикл после >=3 сухих дней
        var groups: [(start: Date, last: Date)] = []
        for d in flowDays {
            if let g = groups.last, g.last.days(to: d) < 4 { groups[groups.count - 1].last = d } else { groups.append((d, d)) }
        }
        starts = groups.map(\.start)
        lengths = zip(starts, starts.dropFirst()).map { $0.days(to: $1) }
        let pLens = groups.dropLast().map { Double($0.start.days(to: $0.last) + 1) }
        periodLengths = pLens.map { Int($0) }

        let f = Self.forecastLength(lengths, fallback: profile.cycleLength)
        predictedLength = Int(f.length.rounded())
        sd = f.sd
        window = max(2, Int(sd.rounded()))
        let pl = Self.weightedMean(Array(pLens.suffix(6))) ?? Double(profile.periodLength)
        periodLength = min(10, max(2, Int(pl.rounded())))
        guard !starts.isEmpty else { return }

        // завершённые
        for i in 0..<starts.count - 1 {
            let s = starts[i], next = starts[i + 1]
            let det = Self.detectOvulation(days: days, from: s, to: next.adding(-1))
            let ovu = det ?? next.adding(-14)
            cycles.append(CycleInfo(start: s, end: next.adding(-1), periodDays: Int(pLens[i]), ovulation: ovu, confirmed: det != nil,
                                    fertileStart: ovu.adding(-5), fertileEnd: ovu, predicted: false, imprecise: false))
        }
        // текущий
        let last = starts[starts.count - 1]
        let raw = last.adding(predictedLength)
        rawNextStart = raw
        delay = max(0, self.today.days(to: raw) * -1)
        // в сам ожидаемый день цикл ещё текущий: иначе заголовок прыгал на «овуляция через 14 дней»
        let eff = raw <= self.today ? self.today.adding(1) : raw
        let lastDay = groups[groups.count - 1].last
        lastFlow = lastDay
        periodEnded = days.contains { $0.0 > lastDay && $0.0 <= self.today && $0.1.noFlow }
        answeredToday = days.last { $0.0 == self.today }.map { $0.1.hasFlow || $0.1.noFlow } ?? false
        // пока месячные не закончились, достраиваем их до обычной длины
        let marked = last.days(to: lastDay) + 1
        let running = !periodEnded && self.today <= last.adding(periodLength - 1)
        let curPeriod = running ? max(marked, periodLength) : marked
        let det = Self.detectOvulation(days: days, from: last, to: eff.adding(-1))
        let ext = imprecise ? min(5, window) : 0
        func make(start: Date, end: Date, pd: Int, det: Date?, predicted: Bool, next: Date) -> CycleInfo {
            let ovu = det ?? next.adding(-14)
            let e = det == nil ? ext : 0
            return CycleInfo(start: start, end: end, periodDays: pd, ovulation: ovu, confirmed: det != nil,
                             fertileStart: ovu.adding(-5 - e), fertileEnd: ovu.adding(e), predicted: predicted, imprecise: det == nil && imprecise)
        }
        cycles.append(make(start: last, end: eff.adding(-1), pd: max(curPeriod, 1), det: det, predicted: false, next: eff))
        var s = eff
        for _ in 0..<6 {
            let n = s.adding(predictedLength)
            cycles.append(make(start: s, end: n.adding(-1), pd: periodLength, det: nil, predicted: true, next: n))
            s = n
        }
    }

    /// Из снимка партнёра: циклы готовые, прогнозов нет.
    init(snapshot: PartnerSnapshot, today: Date) {
        self.today = today.day
        predictedLength = snapshot.cycleLength
        periodLength = snapshot.periodLength
        periodDaySet = Set(snapshot.periodDays.compactMap(\.asDay))
        cycles = snapshot.cycles.compactMap { c in
            guard let s = c.start.asDay, let e = c.end.asDay else { return nil }
            return CycleInfo(start: s, end: e, periodDays: c.periodDays, ovulation: c.ovulation?.asDay, confirmed: c.confirmed,
                             fertileStart: c.fertileStart?.asDay, fertileEnd: c.fertileEnd?.asDay, predicted: c.predicted, imprecise: c.imprecise)
        }
        starts = cycles.filter { !$0.predicted }.map(\.start)
        if let n = cycles.first(where: { $0.predicted }) {
            rawNextStart = n.start
            delay = max(0, n.start.days(to: self.today))
            sd = n.imprecise ? 5 : 0
        }
        lastFlow = periodDaySet.max()
        answeredToday = periodDaySet.contains(self.today)
    }

    // MARK: Овуляция по сигналам

    /// ЛГ+ → день после; иначе BBT-сдвиг → день перед подъёмом. nil, если сигналов нет.
    static func detectOvulation(days: [(Date, DayLog)], from: Date, to: Date) -> Date? {
        let inRange = days.filter { $0.0 >= from && $0.0 <= to }
        if let lh = inRange.first(where: { $0.1.lh.isPositive }) { return lh.0.adding(1) }
        let temps = inRange.compactMap { d -> (Date, Double)? in d.1.bbt.map { (d.0, $0) } }
        guard temps.count >= 9 else { return nil }
        for i in 6..<(temps.count - 2) {
            let base = temps[(i - 6)..<i].map(\.1).max()! + 0.2 - 1e-9
            if temps[i].1 >= base, temps[i + 1].1 >= base, temps[i + 2].1 >= base, temps[i].0.days(to: temps[i + 2].0) <= 3 {
                return temps[i].0.adding(-1)
            }
        }
        return nil
    }

    // MARK: Запросы

    func cycle(containing d: Date) -> CycleInfo? {
        let d = d.day
        return cycles.last { $0.start <= d && d <= $0.end }
    }

    func phase(on d: Date) -> Phase? {
        let d = d.day
        guard let c = cycle(containing: d) else { return nil }
        if c.start.days(to: d) < c.periodDays || (!c.predicted && periodDaySet.contains(d)) { return .menstrual }
        // владелец скрыл фертильность: овуляторную фазу партнёру не показываем, но лютеиновая остаётся лютеиновой
        guard let o = c.ovulation else { return d <= c.end.adding(-13) ? .follicular : .luteal }
        if d >= o.adding(-1) && d <= o.adding(1) { return .ovulatory }
        return d < o ? .follicular : .luteal
    }

    func probability(on d: Date) -> Double {
        let d = d.day
        guard let c = cycle(containing: d), let o = c.ovulation, let fs = c.fertileStart, let fe = c.fertileEnd else { return 0 }
        guard d >= fs && d <= fe else { return 0 }
        return Self.wilcox[o.days(to: d)] ?? 0.08
    }

    func chance(on d: Date) -> Chance {
        let p = probability(on: d)
        return p >= 0.25 ? .high : p >= 0.12 ? .medium : .low
    }

    func isFertile(_ d: Date) -> Bool {
        let d = d.day
        guard let c = cycle(containing: d), let a = c.fertileStart, let b = c.fertileEnd else { return false }
        return d >= a && d <= b
    }

    func isOvulation(_ d: Date) -> Bool { cycle(containing: d)?.ovulation == d.day }
    func isActualPeriod(_ d: Date) -> Bool { periodDaySet.contains(d.day) }
    func isPredictedPeriod(_ d: Date) -> Bool {
        let d = d.day
        if d == today, d == rawNextStart, !answeredToday { return true }      // ждём именно сегодня
        guard !periodDaySet.contains(d), let c = cycle(containing: d), c.start.days(to: d) < c.periodDays else { return false }
        return c.predicted || (lastFlow.map { d > $0 } ?? false)              // хвост идущих месячных
    }

    /// Месячные, которые идут сейчас (отмечены или ожидаются до обычной длины).
    var periodNow: PeriodNow? {
        guard let c = cycles.last(where: { !$0.predicted }) else { return nil }
        let day = c.start.days(to: today) + 1
        guard day >= 1, day <= c.periodDays, !periodEnded else { return nil }
        return PeriodNow(day: day, total: c.periodDays, end: c.start.adding(c.periodDays - 1), logged: periodDaySet.contains(today))
    }

    /// О чём спросить сегодня: месячные ещё идут или уже начались. nil, если отвечено или спрашивать рано.
    var periodAsk: PeriodAsk? {
        guard hasData, !answeredToday else { return nil }
        if !periodEnded, periodNow != nil || lastFlow == today.adding(-1) { return .ongoing }
        guard let r = rawNextStart, today.days(to: r) <= 2 else { return nil }
        return .started
    }

    func status() -> TodayStatus? {
        guard let c = cycles.last(where: { !$0.predicted }), let ph = phase(on: today) else { return nil }
        let day = c.start.days(to: today) + 1
        var toPeriod: Int? = nil
        if let r = rawNextStart, delay == 0 { toPeriod = today.days(to: r) }
        var toOvu: Int? = nil
        if let o = cycle(containing: today)?.ovulation, o >= today { toOvu = today.days(to: o) }
        return TodayStatus(cycleDay: day, phase: ph, daysToPeriod: toPeriod, delay: delay, daysToOvulation: toOvu,
                           chance: chance(on: today), periodToday: periodDaySet.contains(today), imprecise: imprecise)
    }

    /// Сегодняшний цикл для кольца.
    var currentCycle: CycleInfo? { cycle(containing: today) ?? cycles.last(where: { !$0.predicted }) }

    // MARK: Здоровье

    func healthCards(logs: [String: DayLog], profile: Profile) -> [HealthCard] {
        var out: [HealthCard] = []
        let hi = profile.isTeen ? 45 : 35
        let last6 = Array(lengths.suffix(6))
        if let l = last6.last, l < 21 || l > hi {
            out.append(.init(id: "len", title: "Необычная длина цикла", text: "Последний цикл длился \(l) дн. Норма 21–\(hi). Если так повторяется, стоит обсудить с врачом."))
        } else if last6.filter({ $0 < 21 || $0 > hi }).count >= 2 {
            out.append(.init(id: "len2", title: "Циклы вне нормы", text: "Несколько последних циклов короче 21 или длиннее \(hi) дней. Стоит обсудить с врачом."))
        }
        if last6.count >= 3, let mx = last6.max(), let mn = last6.min(), mx - mn >= 8 {
            out.append(.init(id: "spread", title: "Большой разброс длины", text: "Циклы различаются на \(mx - mn) дн. Прогнозы менее точны; стоит обсудить с врачом."))
        }
        if periodLengths.suffix(2).filter({ $0 > 7 }).count >= 1 {
            out.append(.init(id: "long", title: "Долгие месячные", text: "Месячные длились больше 7 дней. Стоит обсудить с врачом."))
        }
        if delay >= 7 {
            out.append(.init(id: "delay", title: "Задержка \(delay) дн.", text: "Можно сделать тест на беременность. Если месячных нет и тест отрицательный, стоит обсудить с врачом."))
        }
        if let l = lastStart, l.days(to: today) > 90 {
            out.append(.init(id: "90", title: "Больше 90 дней без месячных", text: "Это повод обратиться к врачу.", urgent: true))
        }
        let from = today.adding(-60)
        let inter = spottingSet.contains { d in
            d >= from && !periodDaySet.contains(d) && !cycles.contains { c in
                !c.predicted ? (c.start.days(to: d) >= 0 && c.start.days(to: d) < c.periodDays + 2) || (c.end.days(to: d) >= -2 && c.end.days(to: d) <= 0) : false
            }
        }
        if inter { out.append(.init(id: "inter", title: "Кровь между месячными", text: "Мажущие выделения вне месячных за последние два месяца. Стоит обсудить с врачом.")) }
        let after = logs.contains { k, l in (k.asDay.map { $0 >= today.adding(-90) } ?? false) && l.sex.contains { $0.bleeding } }
        if after { out.append(.init(id: "sexbleed", title: "Кровь после секса", text: "Такое стоит обсудить с врачом.")) }
        return out
    }
}
