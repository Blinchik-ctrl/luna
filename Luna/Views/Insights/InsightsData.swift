import Foundation

/// Сводка по записям для экрана «Анализ» и PDF.
struct InsightsData {
    let engine: CycleEngine
    let logs: [String: DayLog]

    var completed: [CycleInfo] { engine.cycles.filter { !$0.predicted }.dropLast() }   // без текущего
    var avgCycle: Double? { engine.lengths.isEmpty ? nil : Double(engine.lengths.reduce(0, +)) / Double(engine.lengths.count) }
    var avgPeriod: Double? { engine.periodLengths.isEmpty ? nil : Double(engine.periodLengths.reduce(0, +)) / Double(engine.periodLengths.count) }

    var regularity: (text: String, spread: Int)? {
        let l = Array(engine.lengths.suffix(6))
        guard l.count >= 3, let mx = l.max(), let mn = l.min() else { return nil }
        let s = mx - mn
        return (s <= 7 ? "Регулярные" : s <= 9 ? "Пограничные" : "Нерегулярные", s)
    }

    /// Топ симптомов по фазам.
    func symptomsByPhase(limit: Int = 3) -> [(Phase, [(String, Int)])] {
        var counts: [Phase: [String: Int]] = [:]
        for (k, l) in logs {
            guard let d = k.asDay, let p = engine.phase(on: d), d <= engine.today else { continue }
            for s in l.symptoms where s != "Нет симптомов" { counts[p, default: [:]][s, default: 0] += 1 }
        }
        return Phase.allCases.map { p in (p, (counts[p] ?? [:]).sorted { $0.value > $1.value }.prefix(limit).map { ($0.key, $0.value) }) }
    }

    var hasSymptoms: Bool { symptomsByPhase().contains { !$0.1.isEmpty } }

    func sexByMonth(months: Int = 6) -> [(Date, Int)] {
        let cur = Cal.cal.date(from: Cal.cal.dateComponents([.year, .month], from: engine.today))!
        return (0..<months).reversed().map { i in
            let m = Cal.cal.date(byAdding: .month, value: -i, to: cur)!
            let n = logs.reduce(0) { acc, kv in
                guard let d = kv.key.asDay, Cal.cal.isDate(d, equalTo: m, toGranularity: .month) else { return acc }
                return acc + kv.value.sex.filter { $0.type != .masturbation }.count
            }
            return (m, n)
        }
    }

    func sexByPhase() -> [(Phase, Int)] {
        var c: [Phase: Int] = [:]
        for (k, l) in logs {
            guard let d = k.asDay, let p = engine.phase(on: d) else { continue }
            c[p, default: 0] += l.sex.filter { $0.type != .masturbation }.count
        }
        return Phase.allCases.map { ($0, c[$0] ?? 0) }
    }

    /// Температуры текущего цикла.
    func bbtCurrent() -> [(Date, Double)] {
        guard let c = engine.currentCycle else { return [] }
        return logs.compactMap { k, l -> (Date, Double)? in
            guard let d = k.asDay, d >= c.start, d <= engine.today, let t = l.bbt else { return nil }
            return (d, t)
        }.sorted { $0.0 < $1.0 }
    }

    /// Последние завершённые циклы: (дата начала, длина, дней месячных).
    func history(_ n: Int = 12) -> [(CycleInfo, Int)] {
        Array(completed.suffix(n).reversed()).map { ($0, $0.length) }
    }
}
