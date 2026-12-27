import Foundation

#if DEBUG
enum DemoData {
    /// 6 циклов истории + текущий (сегодня день cycleDay) со случайными симптомами и сексом.
    static func generate(today: Date, cycleDay: Int = 12) -> [String: DayLog] {
        var logs: [String: DayLog] = [:]
        let lens = [29, 27, 28, 30, 28, 27]
        var starts: [Date] = [today.adding(1 - cycleDay)]
        for l in lens.reversed().dropLast(0) { starts.insert(starts[0].adding(-l), at: 0) }
        let flows: [Flow] = [.medium, .heavy, .heavy, .medium, .light]
        let mood = ["Радостное", "Энергичное", "Спокойное", "Усталое", "Раздражённое", "Тревожное", "Чувствительность", "Грустное"]
        let sym: [Phase: [String]] = [
            .menstrual: ["Спазмы внизу живота", "Боль в пояснице", "Слабость", "Головная боль"],
            .follicular: ["Акне", "Повышенный аппетит", "Нет симптомов"],
            .ovulatory: ["Боль при овуляции", "Вздутие", "Боль в груди"],
            .luteal: ["Вздутие", "Тяга к сладкому", "Боль в груди", "Бессонница", "Головная боль"]]
        for (i, s) in starts.enumerated() {
            let len = i < lens.count ? lens[i] : 28
            let ovu = len - 14
            let end = i == starts.count - 1 ? cycleDay : len
            for d in 0..<end {
                let date = s.adding(d)
                if date > today { break }
                var l = DayLog()
                if d < 5 { l.flow = flows[d] }
                let ph: Phase = d < 5 ? .menstrual : d < ovu - 1 ? .follicular : d <= ovu + 1 ? .ovulatory : .luteal
                if Int.random(in: 0..<3) == 0 { l.symptoms = [sym[ph]!.randomElement()!] }
                if Int.random(in: 0..<3) == 0 { l.moods = [mood.randomElement()!] }
                if ph == .ovulatory && Bool.random() { l.discharge = .eggWhite }
                if d == ovu - 1 && i >= starts.count - 3 && i < starts.count - 1 { l.lh = .positive }
                if i >= starts.count - 2 {
                    l.bbt = (d <= ovu ? 36.35 : 36.7) + Double.random(in: -0.06...0.06)
                    l.bbt = (l.bbt! * 100).rounded() / 100
                }
                if Int.random(in: 0..<7) == 0 {
                    var e = SexEntry()
                    e.time = date.addingTimeInterval(Double.random(in: 20...23) * 3600)
                    e.protection = Bool.random() ? .condom : .none
                    e.orgasm = Bool.random()
                    l.sex = [e]
                }
                // повторяющиеся симптомы для прогноза: спазмы в 1-2 день, головная боль за 1-2 дня до месячных, вздутие за 15-16 дней до месячных
                func add(_ n: String) { if !l.symptoms.contains(n) { l.symptoms.append(n) } }
                if d <= 1 { add("Спазмы внизу живота") }
                if i < starts.count - 1 {
                    if len - d <= 2 { add("Головная боль") }
                    if len - d == 16 || len - d == 15 { add("Вздутие") }
                }
                if !l.isEmpty { logs[date.key] = l }
            }
        }
        return logs
    }
}
#endif
