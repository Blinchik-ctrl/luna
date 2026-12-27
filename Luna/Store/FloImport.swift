import Foundation

/// Импорт выгрузки Flo (JSON, который присылает поддержка Flo по запросу «скачать мои данные»).
/// Достоверно известна только структура месячных: operationalData.cycles[].period_start_date / period_end_date
/// (так её читает открытый конвертер github.com/SaraVieira/flo-to-drip). Остальные отметки Flo не документирует,
/// поэтому разбираем их терпимо: ищем объекты с датой и узнаём смысл по ключевым словам в строках.
enum FloImport {
    struct Result {
        var logs: [String: DayLog] = [:]
        var periods = 0, sex = 0, symptoms = 0, moods = 0, temps = 0, other = 0
        var summary: String {
            var p = ["циклов: \(periods)"]
            if sex > 0 { p.append("секс: \(sex)") }
            if symptoms > 0 { p.append("симптомы: \(symptoms)") }
            if moods > 0 { p.append("настроение: \(moods)") }
            if temps > 0 { p.append("температура: \(temps)") }
            if other > 0 { p.append("другое: \(other)") }
            return p.joined(separator: ", ")
        }
    }

    enum ImportError: Error { case notJSON, noData }

    static func parse(_ data: Data) throws -> Result {
        guard let root = try? JSONSerialization.jsonObject(with: data) else { throw ImportError.notJSON }
        var r = Result()

        // 1. Месячные: надёжная часть.
        let op = (root as? [String: Any])?["operationalData"] as? [String: Any]
        for c in (op?["cycles"] as? [[String: Any]]) ?? [] {
            guard let s = day(c["period_start_date"]) else { continue }
            let e = day(c["period_end_date"]) ?? s.adding(4)
            guard s <= e, s.days(to: e) < 15 else { continue }
            r.periods += 1
            var d = s
            while d <= e {
                r.logs[d.key, default: DayLog()].flow = .medium
                d = d.adding(1)
            }
        }

        // 2. Остальные отметки: обход всего дерева.
        walk(root) { obj in
            guard let date = dateIn(obj) else { return }
            let text = strings(obj).joined(separator: " ").lowercased()
            guard !text.isEmpty else { return }
            var l = r.logs[date.key] ?? DayLog()
            let before = l
            apply(text, obj, to: &l, result: &r, date: date)
            if l != before { r.logs[date.key] = l }
        }

        guard !r.logs.isEmpty else { throw ImportError.noData }
        return r
    }

    // MARK: Распознавание

    private static let symptomWords: [(String, String)] = [
        ("cramp", "Спазмы внизу живота"), ("backache", "Боль в пояснице"), ("back pain", "Боль в пояснице"),
        ("headache", "Головная боль"), ("migraine", "Мигрень"), ("tender breast", "Боль в груди"), ("breast", "Боль в груди"),
        ("joint", "Боль в суставах"), ("bloat", "Вздутие"), ("nausea", "Тошнота"), ("constipation", "Запор"),
        ("diarrhea", "Диарея"), ("craving", "Тяга к сладкому"), ("acne", "Акне"), ("fatigue", "Слабость"),
        ("dizz", "Головокружение"), ("insomnia", "Бессонница"), ("chills", "Озноб"), ("fever", "Жар"),
        ("swelling", "Отёки"), ("ovulation pain", "Боль при овуляции"), ("itch", "Зуд"), ("everything is fine", "Нет симптомов"),
    ]
    private static let moodWords: [(String, String)] = [
        ("happy", "Радостное"), ("energetic", "Энергичное"), ("calm", "Спокойное"), ("playful", "Довольное"),
        ("neutral", "Нейтральное"), ("tired", "Усталое"), ("apathetic", "Апатичное"), ("sad", "Грустное"),
        ("depressed", "Грустное"), ("anxious", "Тревожное"), ("irritat", "Раздражённое"), ("angry", "Злое"),
        ("mood swing", "Перепады"), ("stress", "Стресс"), ("feel guilty", "Чувствительность"), ("very self-critical", "Чувствительность"),
    ]

    private static func apply(_ t: String, _ obj: [String: Any], to l: inout DayLog, result r: inout Result, date: Date) {
        if t.contains("sex") || t.contains("intercourse") || t.contains("masturbat") {
            if t.contains("libido") || t.contains("sex drive") {
                l.libido = t.contains("high") ? .high : t.contains("low") ? .low : .normal; r.other += 1
            } else if !t.contains("didn't have") && !t.contains("no sex") {
                var e = SexEntry()
                e.time = Cal.cal.date(bySettingHour: 22, minute: 0, second: 0, of: date) ?? date
                e.type = t.contains("masturbat") ? .masturbation : t.contains("oral") ? .oral : .vaginal
                e.protection = t.contains("unprotected") || t.contains("without protection") ? .none
                    : t.contains("withdraw") ? .withdrawal : t.contains("protected") || t.contains("condom") ? .condom : .other
                e.orgasm = t.contains("orgasm")
                // одна запись на день: Flo хранит факт за день, а не каждый раз
                if !l.sex.contains(where: { $0.type == e.type }) { l.sex.append(e); r.sex += 1 }
            }
        }
        for (w, s) in symptomWords where t.contains(w) && !l.symptoms.contains(s) { l.symptoms.append(s); r.symptoms += 1 }
        for (w, m) in moodWords where t.contains(w) && !l.moods.contains(m) { l.moods.append(m); r.moods += 1 }
        if t.contains("spotting"), l.flow == .none { l.flow = .spotting; r.other += 1 }
        if t.contains("ovulation test") || t.contains("lh test") || t.hasPrefix("lh ") || t.contains(" lh ") {
            if t.contains("positive") { l.lh = .positive; r.other += 1 } else if t.contains("negative") { l.lh = .negative; r.other += 1 }
        }
        if t.contains("pregnancy test") {
            if t.contains("positive") { l.preg = .positive; r.other += 1 } else if t.contains("negative") { l.preg = .negative; r.other += 1 }
        }
        if t.contains("temperature") || t.contains("bbt"), var v = number(obj) {
            if (93...108).contains(v) { v = (v - 32) * 5 / 9 }   // Фаренгейт
            guard (34.5...42).contains(v) else { return }
            l.bbt = (v * 100).rounded() / 100; r.temps += 1
        }
        if t.contains("weight"), let v = number(obj), (25...300).contains(v), l.weight == nil { l.weight = v; r.other += 1 }
    }

    // MARK: Обход JSON

    private static func walk(_ v: Any, _ f: ([String: Any]) -> Void) {
        if let o = v as? [String: Any] { f(o); o.values.forEach { walk($0, f) } }
        else if let a = v as? [Any] { a.forEach { walk($0, f) } }
    }

    /// Строки только этого уровня (вложенные объекты разбираются отдельно), кроме дат и идентификаторов.
    private static func strings(_ o: [String: Any]) -> [String] {
        o.compactMap { k, v -> String? in
            guard let s = v as? String, day(s) == nil, !k.lowercased().hasSuffix("id"), s.count < 120 else { return nil }
            return k.lowercased().contains("type") || k.lowercased().contains("categ") || k.lowercased().contains("value")
                || k.lowercased().contains("name") || k.lowercased().contains("event") ? words(s) : nil
        }
    }

    /// "OvulationTest" / "basal_temperature" → "Ovulation Test" / "basal temperature".
    private static func words(_ s: String) -> String {
        s.replacingOccurrences(of: "_", with: " ").replacingOccurrences(of: "([a-z])([A-Z])", with: "$1 $2", options: .regularExpression)
    }

    private static func dateIn(_ o: [String: Any]) -> Date? {
        for k in ["date", "day", "start_date", "local_date", "event_date", "timestamp", "time", "created_at"] {
            if let d = day(o[k]) { return d }
        }
        return nil
    }

    private static func number(_ o: [String: Any]) -> Double? {
        for k in ["value", "temperature", "weight", "amount", "number"] {
            if let n = o[k] as? Double { return n }
            if let n = o[k] as? Int { return Double(n) }
            if let s = o[k] as? String, let n = Double(s.replacingOccurrences(of: ",", with: ".")) { return n }
        }
        return nil
    }

    /// "2024-03-05", "2024-03-05T10:00:00Z", "2024-03-05 10:00:00" или Unix-время (с/мс).
    static func day(_ v: Any?) -> Date? {
        if let s = v as? String, s.count >= 10 {
            let head = String(s.prefix(10))
            guard head.dropFirst(4).first == "-", let d = head.asDay else { return nil }
            return d.day
        }
        if let n = v as? Double ?? (v as? Int).map(Double.init), n > 946_684_800 {   // после 2000 года
            return Date(timeIntervalSince1970: n > 1e12 ? n / 1000 : n).day
        }
        return nil
    }
}
