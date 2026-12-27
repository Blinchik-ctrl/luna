import SwiftUI

struct CalendarView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @State private var page = 0
    @State private var selected: Date?
    @State private var legend = false

    private let rowH: CGFloat = 53
    private func month(_ off: Int) -> Date { Cal.cal.date(byAdding: .month, value: off, to: Cal.monthStart(store.today))! }
    private func offset(_ d: Date) -> Int { Cal.cal.dateComponents([.month], from: Cal.monthStart(store.today), to: Cal.monthStart(d)).month ?? 0 }
    /// Листается до самой первой записи, а не на фиксированные три года.
    private var pages: ClosedRange<Int> { min(-12, store.logs.keys.min()?.asDay.map(offset) ?? 0)...6 }
    private var day: Date { selected ?? store.today }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                header
                VStack(spacing: 6) {
                    Weekdays().padding(.horizontal, 12)
                    TabView(selection: $page) {
                        ForEach(pages, id: \.self) { off in
                            MonthGrid(month: month(off), rowHeight: rowH) { d in
                                Button { select(d) } label: { DayCell(date: d, engine: store.engine, log: store.log(for: d), selected: d == day) }.buttonStyle(PressableStyle())
                            }
                            .padding(.horizontal, 12).frame(maxHeight: .infinity, alignment: .top)
                            .tag(off)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                    .frame(height: rowH * CGFloat(MonthGrid<EmptyView>.rows(month(page))))
                    .animation(.smooth(duration: 0.3), value: page)
                }
                if legend { legendView.transition(.opacity.combined(with: .move(edge: .top))) }
                DayPanel(date: day).padding(.horizontal, 16)
                monthSummary.reveal()
            }
            .frame(maxWidth: 560).frame(maxWidth: .infinity).padding(.bottom, 24)
        }
        .background(Theme.bg)
        .onAppear(perform: open)
        .onChange(of: router.calendarDay) { open() }
    }

    private func open() {
        guard let d = router.calendarDay else { return }
        router.calendarDay = nil; selected = d; page = min(max(offset(d), pages.lowerBound), pages.upperBound)
    }

    private func select(_ d: Date) { Haptic.select(); withAnimation(.spring(duration: 0.3)) { selected = d } }

    private var header: some View {
        HStack(spacing: 0) {
            Text(month(page).fmt("LLLL yyyy").capitalizedFirst)
                .font(.system(.title2, design: .rounded, weight: .bold)).foregroundStyle(Theme.ink).lineLimit(1).minimumScaleFactor(0.7)
                .contentTransition(.numericText()).animation(.snappy, value: page)
            Spacer(minLength: 8)
            if page != 0 || day != store.today {
                Button("Сегодня") { withAnimation { page = 0; selected = nil }; Haptic.tap() }.font(.roundedStyle(.subheadline)).frame(minHeight: 44).padding(.trailing, 4)
                    .transition(.opacity)
            }
            icon("info.circle", "Обозначения") { withAnimation(.spring(duration: 0.35)) { legend.toggle() } }
            icon("chevron.left", "Предыдущий месяц") { withAnimation { page = max(page - 1, pages.lowerBound) } }
            icon("chevron.right", "Следующий месяц") { withAnimation { page = min(page + 1, pages.upperBound) } }
        }
        .padding(.leading, 20).padding(.trailing, 8).padding(.top, 8).tint(Theme.coral)
    }

    private func icon(_ n: String, _ label: String, _ f: @escaping () -> Void) -> some View {
        Button(action: f) { Image(systemName: n).font(.headline).frame(width: 42, height: 44) }.accessibilityLabel(label)
    }

    private var monthSummary: some View {
        let m = month(page), e = store.engine
        let days = (0..<MonthGrid<EmptyView>.count(m)).map { m.adding($0) }
        let fertile = days.filter { e.isFertile($0) }, period = days.filter { e.isActualPeriod($0) || e.isPredictedPeriod($0) }
        let sex = days.reduce(0) { $0 + store.log(for: $1).partnerSex.count }
        // в месяце бывает два отрезка: в начале и в конце
        func spans(_ d: [Date]) -> String {
            var out: [(Date, Date)] = []
            for x in d { if let l = out.last, l.1.days(to: x) == 1 { out[out.count - 1].1 = x } else { out.append((x, x)) } }
            return out.isEmpty ? "нет" : out.map { $0.0 == $0.1 ? $0.0.fmt("d") : "\($0.0.fmt("d"))–\($0.1.fmt("d"))" }.joined(separator: " и ") + " " + m.fmt("MMM")
        }
        return VStack(spacing: 10) {
            row("drop.fill", Theme.coral, "Месячные", spans(period))
            if !store.isPartner || store.snapshot?.showFertility == true {
                row("leaf.fill", Theme.teal, "Фертильное окно", spans(fertile))
                row("smallcircle.filled.circle", Theme.violet, "Овуляция", days.first { e.isOvulation($0) }?.fmt("d MMMM") ?? "нет")
            }
            if !store.isPartner || store.snapshot?.showSex == true { row("heart.fill", Theme.coral, "Близость", sex == 0 ? "нет отметок" : "\(sex) \(timesText(sex))") }
        }
        .frame(maxWidth: .infinity).card().padding(.horizontal, 16)
        .animation(.snappy, value: page)
    }

    private func row(_ icon: String, _ color: Color, _ title: String, _ value: String) -> some View {
        HStack {
            Image(systemName: icon).foregroundStyle(color).frame(width: 22)
            Text(title).font(.subheadline).foregroundStyle(Theme.subtle)
            Spacer()
            Text(value).font(.roundedStyle(.subheadline, .semibold)).foregroundStyle(Theme.ink).contentTransition(.numericText())
        }
    }

    private var legendView: some View {
        FlowLayout(spacing: 12) {
            LegendItem("Месячные") { Circle().fill(Theme.coral).frame(width: 12, height: 12) }
            LegendItem("Прогноз") { Circle().strokeBorder(Theme.coral, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2])).frame(width: 12, height: 12) }
            LegendItem("Фертильное окно") { Circle().fill(Theme.teal.opacity(0.28)).frame(width: 12, height: 12) }
            LegendItem("Овуляция") { Circle().strokeBorder(Theme.violet, lineWidth: 2).frame(width: 12, height: 12) }
            LegendItem("Секс без защиты") { Image(systemName: "heart.fill").font(.system(size: 10)).foregroundStyle(Theme.coral) }
            LegendItem("С защитой") { Image(systemName: "heart").font(.system(size: 10)).foregroundStyle(Theme.coral) }
            LegendItem("Настроение, симптомы") { Circle().fill(Theme.peach).frame(width: 6, height: 6) }
        }
        .card(14, radius: 20).padding(.horizontal, 16)
    }
}

struct LegendItem<V: View>: View {
    let text: String; let v: V
    init(_ t: String, @ViewBuilder _ v: () -> V) { text = t; self.v = v() }
    var body: some View { HStack(spacing: 5) { v; Text(text).font(.caption).foregroundStyle(Theme.subtle) } }
}

/// Выбранный день под сеткой: что за день, что записано и отметки в одно касание.
struct DayPanel: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    let date: Date

    var body: some View {
        let e = store.engine, l = store.log(for: date), off = store.today.days(to: date)
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(date.fmt("d MMMM, EE")).font(.roundedStyle(.title3, .bold)).foregroundStyle(Theme.ink).contentTransition(.numericText())
                Spacer()
                Text(off == 0 ? "сегодня" : off > 0 ? "через \(daysText(off))" : "\(daysText(-off)) назад").font(.footnote).foregroundStyle(Theme.subtle)
            }
            FlowLayout {
                if let c = e.cycle(containing: date), let p = e.phase(on: date) {
                    tag("День \(c.start.days(to: date) + 1), \(p.title.lowercased())", Theme.icon(p), Theme.color(p))
                }
                if e.isPredictedPeriod(date) { tag("Прогноз месячных", "drop", Theme.coral) }
                if e.isOvulation(date) { tag("Овуляция", "smallcircle.filled.circle", Theme.violet) }
                if e.isFertile(date) { tag("Шанс забеременеть \(e.chance(on: date).title)", "heart.circle", Theme.teal) }
            }
            if l.hasNotes { DayEntries(l: l) }
            if store.isPartner { EmptyView() }
            else if off > 0 { Text("Отметить можно будет, когда этот день наступит.").font(.footnote).foregroundStyle(Theme.subtle) }
            else {
                HStack(spacing: 0) {
                    action("drop.fill", l.hasFlow ? "Снять" : "Месячные", Theme.coral, l.hasFlow) { withAnimation(.spring) { store.togglePeriod(date) }; Haptic.success() }
                    action("heart.fill", "Секс", Theme.coral, !l.partnerSex.isEmpty) { router.sheet = l.partnerSex.isEmpty ? .sex(date) : .day(date, .sex) }
                    action("face.smiling", "Настроение", Theme.violet, !l.moods.isEmpty) { router.sheet = .day(date, .mood) }
                    action("bandage.fill", "Симптомы", Theme.peach, !l.symptoms.isEmpty) { router.sheet = .day(date, .symptoms) }
                    action("ellipsis", "Ещё", Theme.lavender, false) { router.sheet = .day(date, nil) }
                }
                Button { router.sheet = .period } label: {
                    Label("Изменить даты месячных", systemImage: "calendar.badge.plus").font(.roundedStyle(.subheadline)).foregroundStyle(Theme.coral).frame(maxWidth: .infinity, minHeight: 44)
                        .background(Theme.coral.opacity(0.12), in: Capsule())
                }.buttonStyle(PressableStyle())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).card()
        .animation(.spring(duration: 0.3), value: date)
    }

    private func tag(_ t: String, _ icon: String, _ c: Color) -> some View {
        Label(t, systemImage: icon).font(.roundedStyle(.footnote)).foregroundStyle(c).padding(.horizontal, 10).padding(.vertical, 6).background(c.opacity(0.14), in: Capsule())
    }

    private func action(_ icon: String, _ t: String, _ c: Color, _ on: Bool, _ f: @escaping () -> Void) -> some View {
        Button(action: f) {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.title3).foregroundStyle(on ? .white : c).symbolEffect(.bounce, value: on)
                    .frame(width: 50, height: 50).background(on ? AnyShapeStyle(c.gradient) : AnyShapeStyle(c.opacity(0.14)), in: Circle())
                Text(t).font(.caption2).foregroundStyle(Theme.subtle).lineLimit(1).minimumScaleFactor(0.8)
            }.frame(maxWidth: .infinity)
        }.buttonStyle(PressableStyle())
    }
}
