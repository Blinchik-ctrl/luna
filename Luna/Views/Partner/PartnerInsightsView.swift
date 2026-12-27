import SwiftUI

/// Анализ для партнёра: только то, что владелец открыл в снимке.
struct PartnerInsightsView: View {
    @Environment(Store.self) private var store

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if let snap = store.snapshot {
                        cycleCard(snap)
                        historyCard(snap)
                        intimacyCard(snap)
                        if snap.showMood { moodCard(snap) }
                    } else {
                        EmptyState(icon: "chart.xyaxis.line", title: "Данных пока нет", hint: "Потяните экран «Сегодня» вниз, чтобы обновить.").card()
                    }
                }
                .frame(maxWidth: 520).frame(maxWidth: .infinity)
                .padding(.horizontal, 20).padding(.bottom, 24)
            }
            .background(Theme.bg)
            .navigationTitle("Анализ")
        }
    }

    private func cycleCard(_ snap: PartnerSnapshot) -> some View {
        let e = store.engine
        let st = e.status()
        let next = e.cycles.first { $0.predicted }
        return VStack(alignment: .leading, spacing: 12) {
            SectionTitle(text: "Цикл", icon: "moon.stars.fill", color: Theme.violet)
            HStack(spacing: 0) {
                metric("\(snap.cycleLength)", "дней цикл")
                metric("\(snap.periodLength)", "дней месячные")
                if let st { metric("\(st.cycleDay)", "день цикла") }
            }
            if let st { row("Фаза", st.phase.title) }
            if let n = next { row("Следующие месячные", n.start.fmt("d MMMM")) }
            if snap.showFertility, let c = e.cycle(containing: e.today) {
                if let f = c.fertileStart, let g = c.fertileEnd { row("Фертильное окно", "\(f.fmt("d MMM")) - \(g.fmt("d MMM"))") }
                if let o = c.ovulation { row("Овуляция", o.fmt("d MMMM")) }
            }
        }.frame(maxWidth: .infinity, alignment: .leading).card()
    }

    private func historyCard(_ snap: PartnerSnapshot) -> some View {
        let past = snap.cycles.filter { !$0.predicted }.reversed()
        return VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "Последние циклы", icon: "clock.arrow.circlepath", color: Theme.lavender)
            if past.isEmpty {
                Text("Пока нет завершённых циклов").font(.footnote).foregroundStyle(Theme.subtle)
            }
            ForEach(Array(past.enumerated()), id: \.offset) { _, c in
                if let s = c.start.asDay, let en = c.end.asDay {
                    HStack {
                        Text(s.fmt("d MMM yyyy")).foregroundStyle(Theme.ink)
                        Spacer()
                        Text("\(s.days(to: en) + 1) дн, месячные \(c.periodDays)").font(.roundedStyle(.subheadline, .semibold)).foregroundStyle(Theme.subtle)
                    }.frame(minHeight: 32)
                }
            }
        }.frame(maxWidth: .infinity, alignment: .leading).card()
    }

    @ViewBuilder private func intimacyCard(_ snap: PartnerSnapshot) -> some View {
        if snap.showSex {
            let st = IntimacyStats(logs: store.logs, engine: store.engine, days: 30)
            NavigationLink { IntimacyView() } label: {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        SectionTitle(text: "Близость", icon: "heart.fill", color: Theme.coral)
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.subtle)
                    }
                    HStack(spacing: 0) {
                        metric("\(st.total)", "\(timesText(st.total)) за 30 дней")
                        metric(dec(st.perWeek), "в неделю")
                    }
                    Text("Ритм, фазы цикла, дни недели, защита").font(.footnote).foregroundStyle(Theme.coral)
                }
                .frame(maxWidth: .infinity, alignment: .leading).card()
            }.buttonStyle(.plain)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                SectionTitle(text: "Близость", icon: "heart.fill", color: Theme.coral)
                Text("Владелец не открыл доступ к этим данным.").font(.footnote).foregroundStyle(Theme.subtle)
            }.frame(maxWidth: .infinity, alignment: .leading).card()
        }
    }

    private func moodCard(_ snap: PartnerSnapshot) -> some View {
        func top(_ f: (SnapDay) -> [String]) -> [(String, Int)] {
            var c: [String: Int] = [:]
            for d in snap.days { for x in f(d) { c[x, default: 0] += 1 } }
            return c.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.prefix(5).map { ($0.key, $0.value) }
        }
        let moods = top(\.moods), syms = top(\.symptoms)
        return VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "Настроение и симптомы", icon: "face.smiling", color: Theme.peach)
            Text("За последние 14 дней").font(.caption).foregroundStyle(Theme.subtle)
            list("Настроение", moods)
            list("Симптомы", syms)
        }.frame(maxWidth: .infinity, alignment: .leading).card()
    }

    private func list(_ title: String, _ items: [(String, Int)]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.roundedStyle(.subheadline, .semibold)).foregroundStyle(Theme.ink)
            if items.isEmpty { Text("Нет отметок").font(.footnote).foregroundStyle(Theme.subtle) }
            ForEach(items, id: \.0) { row($0.0, "\($0.1)") }
        }
    }

    private func metric(_ v: String, _ t: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(v).font(.system(.title, design: .rounded, weight: .bold)).foregroundStyle(Theme.ink)
            Text(t).font(.caption).foregroundStyle(Theme.subtle)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(_ t: String, _ v: String) -> some View {
        HStack {
            Text(t).foregroundStyle(Theme.ink)
            Spacer()
            Text(v).font(.roundedStyle(.subheadline, .semibold)).foregroundStyle(Theme.subtle)
        }
    }
}
