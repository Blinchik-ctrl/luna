import Foundation

/// Вопрос дня с ответом «да» или «нет». «Да» сразу превращается в обычную отметку.
struct DayQuestion: Identifiable, Equatable {
    enum Kind: Equatable { case period(PeriodAsk), symptom(String), mood(String), discharge(Discharge), pill(String), sex, reminders }
    var id: String
    var text: String
    var hint: String
    var icon: String
    var kind: Kind
}

enum DailyQuestions {
    static let perDay = 5

    private static let symptomText: [String: (String, String)] = [
        "Спазмы внизу живота": ("Болит низ живота?", "bolt.heart.fill"), "Боль в пояснице": ("Тянет поясницу?", "figure.stand"),
        "Головная боль": ("Болит голова?", "brain.head.profile"), "Мигрень": ("Есть мигрень?", "cloud.bolt.fill"),
        "Боль в груди": ("Чувствительна грудь?", "heart.fill"), "Вздутие": ("Есть вздутие?", "wind"),
        "Тошнота": ("Подташнивает?", "exclamationmark.circle"), "Тяга к сладкому": ("Тянет на сладкое?", "birthday.cake.fill"),
        "Повышенный аппетит": ("Аппетит больше обычного?", "fork.knife"), "Акне": ("Появились высыпания?", "circle.dotted"),
        "Слабость": ("Есть слабость?", "battery.25"), "Бессонница": ("Плохо спалось?", "moon.zzz.fill"),
        "Сонливость": ("Клонит в сон?", "zzz"), "Боль при овуляции": ("Покалывает сбоку живота?", "smallcircle.filled.circle"),
        "Отёки": ("Есть отёки?", "drop.triangle")]

    private static func symptom(_ n: String, _ hint: String) -> DayQuestion? {
        symptomText[n].map { DayQuestion(id: "s:" + n, text: $0.0, hint: hint, icon: $0.1, kind: .symptom(n)) }
    }

    /// Ещё не отвеченные вопросы на сегодня: сначала месячные, потом то, что обычно повторяется, потом типичное для фазы.
    static func today(engine e: CycleEngine, logs: [String: DayLog], reminders r: Reminders, askReminders: Bool) -> [DayQuestion] {
        guard let st = e.status() else { return [] }
        let l = logs[e.today.key] ?? DayLog()
        var q: [DayQuestion] = []

        switch e.periodAsk {
        case .ongoing: q.append(.init(id: "period", text: "Месячные ещё идут?", hint: "Сегодня день \(st.cycleDay)", icon: "drop.fill", kind: .period(.ongoing)))
        case .started: q.append(.init(id: "period", text: "Месячные начались?", hint: st.delay > 0 ? "Задержка \(daysText(st.delay))" : "Ожидаются со дня на день", icon: "drop.fill", kind: .period(.started)))
        case nil: break
        }
        if askReminders { q.append(.init(id: "reminders", text: "Напоминать отметить месячные?", hint: "Вечером в нужные дни, ответ одной кнопкой", icon: "bell.badge.fill", kind: .reminders)) }
        let pill = "Контрацептив"
        if r.pill || (1...7).contains(where: { logs[e.today.adding(-$0).key]?.pills.contains(pill) == true }) {
            q.append(.init(id: "pill", text: "Таблетку выпила?", hint: "Контрацептив", icon: "pills.fill", kind: .pill(pill)))
        }
        q += SymptomForecast.predictions(engine: e, logs: logs, on: e.today).prefix(2).compactMap { symptom($0.name, "Обычно бывает у тебя в эти дни") }

        let common: [String]
        switch st.phase {
        case .menstrual: common = ["Спазмы внизу живота", "Слабость", "Боль в пояснице"]
        case .follicular: common = ["Акне"]
        case .ovulatory: common = ["Боль при овуляции", "Боль в груди"]
        case .luteal: common = ["Вздутие", "Тяга к сладкому", "Боль в груди"]
        }
        if st.phase == .ovulatory { q.append(.init(id: "egg", text: "Выделения тянутся, как яичный белок?", hint: "Так бывает ближе к овуляции", icon: "drop.halffull", kind: .discharge(.eggWhite))) }
        if st.phase == .follicular { q.append(.init(id: "energy", text: "Чувствуешь прилив сил?", hint: "Частое дело в эту фазу", icon: "bolt.fill", kind: .mood("Энергичное"))) }
        q += common.compactMap { symptom($0, "Частое дело в эту фазу") }
        q.append(.init(id: "sex", text: "Был секс?", hint: "Видно только тебе", icon: "heart.fill", kind: .sex))

        var seen = Set<String>()
        return Array(q.filter { seen.insert($0.id).inserted && l.answers[$0.id] == nil && !done($0, l) }.prefix(max(0, perDay - l.answers.count)))
    }

    /// Уже отмечено вручную: спрашивать незачем.
    private static func done(_ q: DayQuestion, _ l: DayLog) -> Bool {
        switch q.kind {
        case .symptom(let s): return l.symptoms.contains(s) || l.symptoms.contains("Нет симптомов")
        case .mood(let m): return l.moods.contains(m)
        case .discharge: return l.discharge != nil
        case .pill(let p): return l.pills.contains(p)
        case .sex: return !l.partnerSex.isEmpty
        case .period, .reminders: return false
        }
    }
}

extension Store {
    func answer(_ q: DayQuestion, _ yes: Bool) {
        if case .period(let ask) = q.kind { answerPeriod(ask, yes) }
        if case .reminders = q.kind, yes { reminders.periodCheck = true }
        update(today) { l in
            l.answers[q.id] = yes
            guard yes else { return }
            switch q.kind {
            case .symptom(let s): if !l.symptoms.contains(s) { l.symptoms.append(s) }
            case .mood(let m): if !l.moods.contains(m) { l.moods.append(m) }
            case .discharge(let d): l.discharge = d
            case .pill(let p): if !l.pills.contains(p) { l.pills.append(p) }
            case .period, .sex, .reminders: break
            }
        }
    }
}
