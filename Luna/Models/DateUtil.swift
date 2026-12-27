import Foundation

enum Cal {
    static let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.locale = Locale(identifier: "ru_RU")
        c.firstWeekday = 2
        return c
    }()
    static func monthStart(_ d: Date) -> Date { cal.date(from: cal.dateComponents([.year, .month], from: d))! }
    static func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d))!
    }
}

private enum DateFmt {
    static let lock = NSLock()
    nonisolated(unsafe) static var cache: [String: DateFormatter] = [:]
}

extension Date {
    var day: Date { Cal.cal.startOfDay(for: self) }
    func adding(_ n: Int) -> Date { Cal.cal.date(byAdding: .day, value: n, to: day)!.day }
    func days(to other: Date) -> Int { Cal.cal.dateComponents([.day], from: day, to: other.day).day! }
    var key: String {
        // без String(format:): ключ берётся сотни раз за отрисовку календаря
        let c = Cal.cal.dateComponents([.year, .month, .day], from: self)
        let y = String(c.year!), m = c.month!, d = c.day!
        return String(repeating: "0", count: max(0, 4 - y.count)) + y + (m < 10 ? "-0" : "-") + String(m) + (d < 10 ? "-0" : "-") + String(d)
    }
    /// DateFormatter дорогой: кешируем по шаблону (ленты и календарь зовут fmt сотни раз за кадр).
    func fmt(_ f: String) -> String {
        DateFmt.lock.lock(); defer { DateFmt.lock.unlock() }
        if let d = DateFmt.cache[f] { return d.string(from: self) }
        let d = DateFormatter(); d.locale = Locale(identifier: "ru_RU"); d.calendar = Cal.cal; d.dateFormat = f
        DateFmt.cache[f] = d
        return d.string(from: self)
    }
}

extension String {
    var asDay: Date? {
        let p = split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        return Cal.cal.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))
    }
}

extension StringProtocol {
    /// «декабрь 2026» → «Декабрь 2026».
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

extension Array where Element: Equatable {
    func toggling(_ v: Element) -> [Element] { contains(v) ? filter { $0 != v } : self + [v] }
}

/// 1 день, 2 дня, 5 дней.
func daysText(_ n: Int) -> String {
    let a = abs(n) % 100, b = a % 10
    if a > 10 && a < 20 { return "\(n) дней" }
    if b == 1 { return "\(n) день" }
    if (2...4).contains(b) { return "\(n) дня" }
    return "\(n) дней"
}
