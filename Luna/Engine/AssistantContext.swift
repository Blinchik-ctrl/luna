import Foundation

/// Краткая сводка для ассистента. Без имени и года рождения.
enum AssistantContext {
    static func build(engine: CycleEngine, logs: [String: DayLog], profile: Profile) -> String {
        var l: [String] = ["Цель: \(profile.goal.title.lowercased())"]
        if let s = engine.status() {
            l.append("Сегодня день \(s.cycleDay) цикла, фаза: \(s.phase.title.lowercased()), шанс зачатия: \(s.chance.title)")
            if s.delay > 0 { l.append("Задержка месячных: \(s.delay) дн.") }
            else if let d = s.daysToPeriod { l.append("До следующих месячных: \(d) дн.") }
            if let o = s.daysToOvulation { l.append("До овуляции: \(o) дн.") }
        }
        l.append("Средняя длина цикла: \(engine.predictedLength) дн., месячных: \(engine.periodLength) дн." + (engine.imprecise ? " (цикл нерегулярный)" : ""))
        if let n = engine.cycles.first(where: { $0.predicted && $0.start > engine.today }) {
            l.append("Прогноз следующих месячных: \(n.start.fmt("d MMM"))")
        }
        if let c = engine.currentCycle, let a = c.fertileStart, let b = c.fertileEnd { l.append("Фертильное окно: \(a.fmt("d MMM")) - \(b.fmt("d MMM"))") }
        var recent: [String] = []
        for i in (0..<7).reversed() {
            let d = engine.today.adding(-i)
            guard let x = logs[d.key] else { continue }
            let items = x.symptoms + x.moods + (x.flow != .none ? ["месячные"] : [])
            if !items.isEmpty { recent.append("\(d.fmt("d MMM")): \(items.joined(separator: ", "))") }
        }
        if !recent.isEmpty { l.append("За последние 7 дней: " + recent.joined(separator: "; ")) }
        let f = SymptomForecast.upcoming(engine: engine, logs: logs, horizon: 3)
        if !f.isEmpty { l.append("Обычно в ближайшие дни бывает: " + f.map { "\($0.item.name) (через \($0.ahead) дн.)" }.joined(separator: ", ")) }
        return l.joined(separator: "\n")
    }
}
