import UIKit

/// PDF-отчёт для врача: последние 6 циклов, средние, симптомы, отметки здоровья.
enum ReportPDF {
    @MainActor
    static func make(store: Store) -> URL? {
        let data = InsightsData(engine: store.engine, logs: store.logs)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Luna-report.pdf")
        let page = CGRect(x: 0, y: 0, width: 595, height: 842)
        let r = UIGraphicsPDFRenderer(bounds: page)
        let h1: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 22, weight: .bold)]
        let h2: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 14, weight: .semibold)]
        let tx: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 11)]
        let gray: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 9), .foregroundColor: UIColor.gray]
        let margin: CGFloat = 40
        var y: CGFloat = margin

        do {
            try r.writePDF(to: url) { ctx in
                func newPage() { ctx.beginPage(); y = margin }
                func line(_ s: String, _ a: [NSAttributedString.Key: Any], gap: CGFloat = 4) {
                    let rect = CGRect(x: margin, y: 0, width: page.width - margin * 2, height: .greatestFiniteMagnitude)
                    let h = (s as NSString).boundingRect(with: rect.size, options: .usesLineFragmentOrigin, attributes: a, context: nil).height
                    if y + h > page.height - margin { newPage() }
                    (s as NSString).draw(in: CGRect(x: margin, y: y, width: rect.width, height: h), withAttributes: a)
                    y += h + gap
                }
                newPage()
                line("Отчёт о цикле", h1, gap: 6)
                line("Составлен \(Date().fmt("d MMMM yyyy")). Данные внесены пользователем, это не диагноз.", gray, gap: 14)

                line("Средние значения", h2)
                line("Длина цикла: \(data.avgCycle.map { String(format: "%.1f дн.", $0) } ?? "нет данных")", tx)
                line("Длина месячных: \(data.avgPeriod.map { String(format: "%.1f дн.", $0) } ?? "нет данных")", tx)
                if let g = data.regularity { line("Регулярность: \(g.text.lowercased()), разброс \(g.spread) дн.", tx) }
                line("Прогноз следующих месячных: \(store.engine.rawNextStart?.fmt("d MMMM yyyy") ?? "нет данных")", tx, gap: 14)

                line("Последние циклы", h2)
                let cycles = Array(data.completed.suffix(6))
                if cycles.isEmpty { line("Завершённых циклов нет.", tx) }
                for c in cycles {
                    line("\(c.start.fmt("d MMM yyyy"))  ·  цикл \(c.length) дн.  ·  месячные \(c.periodDays) дн.  ·  овуляция \(c.ovulation.map { $0.fmt("d MMM") + (c.confirmed ? " (подтв.)" : " (расчёт)") } ?? "нет данных")", tx)
                }
                if !cycles.isEmpty {
                    y += 6
                    let mx = CGFloat(cycles.map(\.length).max() ?? 35)
                    if y + 90 > page.height - margin { newPage() }
                    let bw: CGFloat = 40
                    for (i, c) in cycles.enumerated() {
                        let hgt = CGFloat(c.length) / mx * 70
                        UIColor(red: 0.91, green: 0.36, blue: 0.46, alpha: 1).setFill()
                        UIBezierPath(roundedRect: CGRect(x: margin + CGFloat(i) * (bw + 12), y: y + 70 - hgt, width: bw, height: hgt), cornerRadius: 4).fill()
                        ("\(c.length)" as NSString).draw(at: CGPoint(x: margin + CGFloat(i) * (bw + 12) + 12, y: y + 72), withAttributes: gray)
                    }
                    y += 96
                }

                line("Частые симптомы по фазам", h2)
                if !data.hasSymptoms { line("Отметок нет.", tx) }
                for (p, items) in data.symptomsByPhase(limit: 4) where !items.isEmpty {
                    line("\(p.title): " + items.map { "\($0.0) (\($0.1))" }.joined(separator: ", "), tx)
                }
                y += 10
                line("Прогноз симптомов на ближайшие дни", h2)
                let fc = SymptomForecast.upcoming(engine: store.engine, logs: store.logs, horizon: 7)
                if fc.isEmpty { line("Повторяющихся отметок пока нет.", tx) }
                for r in fc { line("\(r.item.name): \(r.item.hits) из \(r.item.total) циклов, \(r.ahead == 1 ? "завтра" : "через \(r.ahead) дн.")", tx) }
                y += 10
                line("Отметки здоровья", h2)
                let cards = store.engine.healthCards(logs: store.logs, profile: store.profile)
                if cards.isEmpty { line("Отклонений от типичных значений не отмечено.", tx) }
                for c in cards { line("• \(c.title). \(c.text)", tx) }
                y += 10
                line("Приложение «Луна» не является средством контрацепции и не ставит диагноз. Прогнозы приблизительны.", gray)
            }
            return url
        } catch { return nil }
    }
}
