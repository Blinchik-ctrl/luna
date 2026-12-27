import Foundation
import UserNotifications

enum Notifier {
    /// Что и когда показать. Чистый план: его проверяют тесты, а iOS получает готовый список.
    struct Item: Equatable {
        var id: String, title: String, body: String
        var at: Date
        var category = ""
        var daily = false          // повтор каждый день в это время
    }

    static let askStart = "PERIOD_START", askOngoing = "PERIOD_ONGOING"
    static let limit = 60          // iOS хранит не больше 64 ожидающих уведомлений

    static func requestAuth() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    static func isDenied() async -> Bool {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
    }

    static func plan(engine e: CycleEngine, reminders r: Reminders, logs: [String: DayLog], now: Date = Date()) -> [Item] {
        var out: [Item] = []
        func at(_ d: Date, _ minutes: Int) -> Date { Cal.cal.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: d) ?? d }
        func add(_ i: Item) { if i.at > now { out.append(i) } }
        let next = e.cycles.filter(\.predicted)

        for cy in next {
            if r.periodSoon { add(Item(id: "period-\(cy.start.key)", title: "Скоро месячные", body: "Ожидаются примерно через 2 дня.", at: at(cy.start.adding(-2), 600))) }
            if r.fertile, let f = cy.fertileStart { add(Item(id: "fertile-\(f.key)", title: "Начинается фертильное окно", body: "Шанс забеременеть повышается. Прогноз приблизительный.", at: at(f, 600))) }
        }
        if r.periodCheck {
            // идут: спрашиваем каждый вечер до ожидаемого конца и ещё два дня
            if !e.periodEnded, let last = e.lastFlow, let c = e.cycles.last(where: { !$0.predicted }), last.days(to: e.today) <= 1 || e.periodNow != nil {
                let first = e.answeredToday ? e.today.adding(1) : e.today
                let end = max(c.start.adding(c.periodDays + 1), first)
                for i in 0...max(0, min(12, first.days(to: end))) {
                    let d = first.adding(i)
                    add(Item(id: "ongoing-\(d.key)", title: "Месячные ещё идут?", body: "День \(c.start.days(to: d) + 1). Ответь одним касанием, и прогноз станет точнее.", at: at(d, r.periodCheckMinutes), category: askOngoing))
                }
            }
            // ожидаются: в день прогноза и потом всё реже, пока не отметят
            var starts = next.dropFirst().prefix(1).map(\.start)
            if let raw = e.rawNextStart { starts.insert(raw, at: 0) }
            for s in starts {
                for late in [0, 1, 2, 4, 7, 14] {
                    let d = s.adding(late)
                    if d == e.today, e.answeredToday { continue }
                    add(Item(id: "start-\(d.key)", title: "Месячные начались?",
                             body: late == 0 ? "По прогнозу сегодня первый день." : "Ожидались \(daysText(late)) назад. Отметь, когда начнутся.",
                             at: at(d, r.periodCheckMinutes), category: askStart))
                }
            }
        }
        if r.daily {
            // 30 отдельных уведомлений вместо повтора: в текст попадает прогноз на завтра.
            // shortcut: без открытия приложения через 30 дней замолкают, при каждом открытии продлеваются.
            for i in 0..<30 {
                let day = e.today.adding(i)
                if i == 0, logs[day.key]?.hasNotes == true { continue }      // сегодня уже отмечено
                var body = i % 2 == 0 ? "Пара касаний: настроение и самочувствие." : "Ответь на пару вопросов «да» или «нет»."
                if let f = SymptomForecast.nextDayText(engine: e, logs: logs, after: day) { body += " Завтра обычно у тебя: \(f)." }
                add(Item(id: "daily-\(day.key)", title: "Как прошёл день?", body: body, at: at(day, r.dailyMinutes)))
            }
        }
        var res = Array(out.sorted { $0.at < $1.at }.prefix(limit))
        if r.pill { res.append(Item(id: "pill", title: "Время таблетки", body: "Не забудь принять.", at: at(e.today, r.pillMinutes), daily: true)) }
        return res
    }

    static func reschedule(engine: CycleEngine, reminders r: Reminders, logs: [String: DayLog] = [:]) {
        let c = UNUserNotificationCenter.current()
        c.removeAllPendingNotificationRequests()
        for i in plan(engine: engine, reminders: r, logs: logs) {
            let content = UNMutableNotificationContent()
            content.title = i.title; content.body = i.body; content.sound = .default; content.categoryIdentifier = i.category
            let comp = Cal.cal.dateComponents(i.daily ? [.hour, .minute] : [.year, .month, .day, .hour, .minute], from: i.at)
            c.add(UNNotificationRequest(identifier: i.id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: comp, repeats: i.daily)))
        }
    }
}

/// Кнопки «Да» и «Нет» прямо в уведомлении: месячные отмечаются без открытия приложения.
@MainActor
final class NotificationRouter: NSObject, @preconcurrency UNUserNotificationCenterDelegate {
    static let shared = NotificationRouter()
    private var store: Store?

    func attach(_ s: Store) {
        store = s
        let c = UNUserNotificationCenter.current()
        c.delegate = self
        // разблокировка обязательна: на заблокированном телефоне файл с записями зашифрован
        let yes = UNNotificationAction(identifier: "yes", title: "Да", options: [.authenticationRequired])
        let no = UNNotificationAction(identifier: "no", title: "Нет", options: [.authenticationRequired])
        c.setNotificationCategories(Set([Notifier.askStart, Notifier.askOngoing].map { UNNotificationCategory(identifier: $0, actions: [yes, no], intentIdentifiers: []) }))
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive r: UNNotificationResponse) async {
        guard let store, r.actionIdentifier == "yes" || r.actionIdentifier == "no" else { return }
        store.refreshToday()
        // уведомление могло пролежать: ответ относится к дню, когда его показали
        guard r.notification.date.day == store.today else { return }
        let ask: PeriodAsk = r.notification.request.content.categoryIdentifier == Notifier.askOngoing ? .ongoing : .started
        store.answerPeriod(ask, r.actionIdentifier == "yes")
        store.flush()
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent n: UNNotification) async -> UNNotificationPresentationOptions { [.banner, .sound] }
}
