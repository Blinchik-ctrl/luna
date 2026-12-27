import SwiftUI
import Charts

struct InsightsView: View {
    @Environment(Store.self) private var store
    @State private var pdfURL: URL?

    private var data: InsightsData { InsightsData(engine: store.engine, logs: store.logs) }

    var body: some View {
        let d = data
        NavigationStack {
        ScrollView {
            VStack(spacing: 16) {
                HStack { Text("Анализ").font(.system(.largeTitle, design: .rounded, weight: .bold)).foregroundStyle(Theme.ink); Spacer() }.padding(.top, 8)
                if d.engine.lengths.isEmpty {
                    EmptyState(icon: "chart.bar.xaxis", title: "Пока мало данных", hint: "Отметь начало месячных хотя бы в двух циклах, а в листе дня добавь симптомы и температуру: здесь появятся графики.").card()
                }
                summary(d)
                irregularBanner(d)
                if !d.engine.lengths.isEmpty { SymptomForecastCard(horizon: 7) }
                if d.engine.lengths.count >= 1 { cycleChart(d).reveal() }
                if d.engine.periodLengths.count >= 1 { periodChart(d).reveal() }
                bbt(d).reveal()
                symptoms(d).reveal()
                sex(d).reveal()
                history(d).reveal()
                report
            }
            .frame(maxWidth: 520).frame(maxWidth: .infinity)
            .padding(.horizontal, 20).padding(.bottom, 24)
        }
        .background(Theme.bg)
        .toolbar(.hidden, for: .navigationBar)
        }
    }

    private func stat(_ title: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.footnote).foregroundStyle(Theme.subtle)
            Text(value).font(.system(.title3, design: .rounded, weight: .bold)).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.6).contentTransition(.numericText())
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func summary(_ d: InsightsData) -> some View {
        HStack(alignment: .top) {
            stat("Средний цикл", d.avgCycle.map { daysText(Int($0.rounded())) } ?? "нет", Theme.coral)
            stat("Месячные", d.avgPeriod.map { daysText(Int($0.rounded())) } ?? "нет", Theme.peach)
            stat("Регулярность", d.regularity?.text ?? "мало данных", Theme.teal)
        }.card()
    }

    @ViewBuilder private func irregularBanner(_ d: InsightsData) -> some View {
        if let g = d.regularity, g.spread > 7 {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "waveform.path.ecg").foregroundStyle(Theme.peach)
                Text("Цикл стал менее регулярным: разброс \(daysText(g.spread)) за последние циклы. Если так продолжится, стоит обсудить с врачом.")
                    .font(.footnote).foregroundStyle(Theme.ink)
                Spacer(minLength: 0)
            }.card(14, radius: 20)
        }
    }

    private func cycleChart(_ d: InsightsData) -> some View {
        let items = Array(d.completed.suffix(12))
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                SectionTitle(text: "Длина циклов", icon: "chart.bar.fill", color: Theme.coral)
                Spacer()
                Label("норма 21–35", systemImage: "square.fill").font(.caption).foregroundStyle(Theme.teal)
            }
            Chart {
                RectangleMark(yStart: .value("Норма", 21), yEnd: .value("Норма", 35))
                    .foregroundStyle(Theme.teal.opacity(0.10))
                ForEach(items, id: \.start) { c in
                    BarMark(x: .value("Цикл", c.start.fmt("d MMM")), y: .value("Дней", c.length), width: .ratio(0.55))
                        .foregroundStyle(Theme.coral.gradient).cornerRadius(8)
                        .annotation(position: .top) { Text("\(c.length)").font(.caption2.weight(.semibold)).foregroundStyle(Theme.ink) }
                }
            }
            .chartYScale(domain: 0...((items.map(\.length).max() ?? 35) + 8))
            .chartYAxis(.hidden)
            .frame(height: 180)
        }.card()
    }

    private func periodChart(_ d: InsightsData) -> some View {
        let items = Array(d.completed.suffix(12))
        return VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "Длина месячных", icon: "drop.fill", color: Theme.peach)
            Chart(items, id: \.start) { c in
                BarMark(x: .value("Цикл", c.start.fmt("d MMM")), y: .value("Дней", c.periodDays), width: .ratio(0.55))
                    .foregroundStyle(Theme.peach.gradient).cornerRadius(8)
                    .annotation(position: .top) { Text("\(c.periodDays)").font(.caption2.weight(.semibold)).foregroundStyle(Theme.ink) }
            }
            .chartYScale(domain: 0...((items.map(\.periodDays).max() ?? 7) + 3))
            .chartYAxis(.hidden)
            .frame(height: 140)
        }.card()
    }

    private func bbt(_ d: InsightsData) -> some View {
        let pts = d.bbtCurrent()
        return VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "Температура в этом цикле", icon: "thermometer.medium", color: Theme.violet)
            if pts.count < 2 {
                EmptyState(icon: "thermometer.medium", title: "Нет температуры", hint: "Измеряй утром до подъёма и отмечай в листе дня: по сдвигу видно овуляцию.")
            } else {
                Chart {
                    ForEach(pts, id: \.0) { p in
                        LineMark(x: .value("День", p.0, unit: .day), y: .value("°C", p.1)).foregroundStyle(Theme.violet).interpolationMethod(.catmullRom)
                        PointMark(x: .value("День", p.0, unit: .day), y: .value("°C", p.1)).foregroundStyle(Theme.violet)
                    }
                    if let o = d.engine.currentCycle?.ovulation, d.engine.currentCycle?.confirmed == true, o <= d.engine.today {
                        RuleMark(x: .value("Овуляция", o, unit: .day)).foregroundStyle(Theme.teal)
                            .annotation(position: .top, alignment: .leading) { Text("овуляция").font(.caption2).foregroundStyle(Theme.teal) }
                    }
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .frame(height: 170)
            }
        }.card()
    }

    private func symptoms(_ d: InsightsData) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "Частые симптомы по фазам", icon: "heart.text.square", color: Theme.peach)
            if !d.hasSymptoms {
                EmptyState(icon: "heart.text.square", title: "Симптомов пока нет", hint: "Отмечай самочувствие в листе дня: здесь увидишь, что чаще бывает в какой фазе.")
            } else {
                ForEach(d.symptomsByPhase(), id: \.0) { p, items in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: Theme.icon(p)).foregroundStyle(Theme.color(p)).frame(width: 22)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(p.title).font(.roundedStyle(.subheadline)).foregroundStyle(Theme.ink)
                            Text(items.isEmpty ? "Нет отметок" : items.map { "\($0.0) (\($0.1))" }.joined(separator: ", "))
                                .font(.footnote).foregroundStyle(Theme.subtle)
                        }
                    }
                }
            }
        }.frame(maxWidth: .infinity, alignment: .leading).card()
    }

    private func sex(_ d: InsightsData) -> some View {
        let st = IntimacyStats(logs: store.logs, engine: store.engine, days: 30)
        return NavigationLink { IntimacyView() } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    SectionTitle(text: "Близость", icon: "heart.fill", color: Theme.coral)
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.subtle)
                }
                HStack(alignment: .firstTextBaseline, spacing: 18) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(st.total)").font(.system(.title, design: .rounded, weight: .bold)).foregroundStyle(Theme.ink)
                        Text("\(timesText(st.total)) за 30 дней").font(.caption).foregroundStyle(Theme.subtle)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(dec(st.perWeek)).font(.system(.title, design: .rounded, weight: .bold)).foregroundStyle(Theme.ink)
                        Text("в неделю").font(.caption).foregroundStyle(Theme.subtle)
                    }
                    Spacer()
                }
                Text("Ритм, фазы цикла, дни недели, защита").font(.footnote).foregroundStyle(Theme.coral)
            }
            .frame(maxWidth: .infinity, alignment: .leading).card()
        }
        .buttonStyle(.plain)
    }

    private func history(_ d: InsightsData) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "История циклов", icon: "clock.arrow.circlepath", color: Theme.lavender)
            let h = d.history()
            if h.isEmpty { Text("Завершённых циклов пока нет.").font(.footnote).foregroundStyle(Theme.subtle) }
            ForEach(h, id: \.0.start) { c, len in
                HStack {
                    Text(c.start.fmt("d MMM yyyy")).foregroundStyle(Theme.ink)
                    Spacer()
                    Text("\(daysText(len)) · месячные \(c.periodDays)").foregroundStyle(Theme.subtle)
                }.font(.subheadline)
                Divider()
            }
        }.frame(maxWidth: .infinity, alignment: .leading).card()
    }

    private var report: some View {
        VStack(spacing: 10) {
            Button {
                pdfURL = ReportPDF.make(store: store)
                Haptic.success()
            } label: { Label("Отчёт для врача (PDF)", systemImage: "doc.richtext") }
                .buttonStyle(PrimaryButtonStyle(color: Theme.violet))
            if let u = pdfURL {
                ShareLink(item: u) { Label("Поделиться отчётом", systemImage: "square.and.arrow.up").font(.roundedStyle(.subheadline)).foregroundStyle(Theme.violet) }
            }
        }
    }
}
