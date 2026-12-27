import Foundation

/// Повторяющийся симптом или настроение: «обычно бывает в этот день цикла».
struct SymptomPrediction: Equatable {
    var name: String
    var hits: Int          // в скольких циклах отмечено рядом с этим днём
    var total: Int         // сколько завершённых циклов учтено
    var fromPeriod: Bool   // true: смещение считается до следующих месячных, иначе от начала цикла
    var offset: Int        // от начала цикла (0 = первый день) или до месячных (-2 = за 2 дня)
}

/// Чистая логика, без UI. Окно ±1 день вокруг смещения, минимум 2 цикла в истории,
/// закономерность: отмечено минимум в 2 циклах и не меньше чем в половине учтённых (последние 6).
enum SymptomForecast {
    static let maxCycles = 6
    static let ignored: Set<String> = ["Нет симптомов"]

    /// Прогноз на конкретную дату. Берёт якорь (начало цикла или месячные), где повтор устойчивее.
    static func predictions(engine: CycleEngine, logs: [String: DayLog], on date: Date) -> [SymptomPrediction] {
        let hist = Array(engine.cycles.filter { !$0.predicted }.dropLast().suffix(maxCycles))
        guard hist.count >= 2, let cur = engine.cycles.last(where: { !$0.predicted }) else { return [] }
        let date = date.day
        let nextStart = engine.rawNextStart ?? cur.start.adding(engine.predictedLength)
        let fromStart = cur.start.days(to: date)
        let fromEnd = nextStart.days(to: date)
        guard fromStart >= 0, fromEnd < 0 else { return [] }

        func names(_ l: DayLog) -> [String] { (l.symptoms + l.moods).filter { !ignored.contains($0) } }
        // имя -> число циклов, где оно было в окне ±1 от смещения
        func count(anchorIsEnd: Bool, offset: Int) -> [String: Int] {
            var out: [String: Int] = [:]
            for c in hist {
                let anchor = anchorIsEnd ? c.end.adding(1) : c.start
                var seen = Set<String>()
                for k in -1...1 {
                    let d = anchor.adding(offset + k)
                    guard d >= c.start, d <= c.end, let l = logs[d.key] else { continue }
                    seen.formUnion(names(l))
                }
                for n in seen { out[n, default: 0] += 1 }
            }
            return out
        }
        let a = count(anchorIsEnd: false, offset: fromStart), b = count(anchorIsEnd: true, offset: fromEnd)
        var res: [SymptomPrediction] = []
        for n in Set(a.keys).union(b.keys) {
            let ha = a[n] ?? 0, hb = b[n] ?? 0
            let useEnd = hb > ha
            let h = max(ha, hb)
            guard h >= 2, h * 2 >= hist.count else { continue }
            res.append(.init(name: n, hits: h, total: hist.count, fromPeriod: useEnd, offset: useEnd ? fromEnd : fromStart))
        }
        return res.sorted { ($0.hits, $1.name) > ($1.hits, $0.name) }
    }

    /// Ближайшие `horizon` дней после сегодня: день вперёд (1 = завтра) и прогноз.
    /// Симптом показывается один раз, в самый ранний день.
    static func upcoming(engine: CycleEngine, logs: [String: DayLog], horizon: Int = 3) -> [(ahead: Int, item: SymptomPrediction)] {
        var seen = Set<String>(), out: [(Int, SymptomPrediction)] = []
        for i in 1...max(1, horizon) {
            for p in predictions(engine: engine, logs: logs, on: engine.today.adding(i)) where seen.insert(p.name).inserted { out.append((i, p)) }
        }
        return out
    }

    /// Короткий текст на следующий после `day` день для уведомления: «головная боль, спазмы».
    static func nextDayText(engine: CycleEngine, logs: [String: DayLog], after day: Date, limit: Int = 3) -> String? {
        let n = predictions(engine: engine, logs: logs, on: day.adding(1)).prefix(limit).map { $0.name.lowercased() }
        return n.isEmpty ? nil : n.joined(separator: ", ")
    }
}
