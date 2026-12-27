import SwiftUI

struct TodayView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @State private var bump = 0

    private var e: CycleEngine { store.engine }
    private var showFertility: Bool { store.isPartner ? store.snapshot?.showFertility ?? false : true }

    var body: some View {
        let status = e.status()
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 18) {
                    header
                    if let status, let cycle = e.currentCycle {
                        weekStrip
                        HeroCard(engine: e, status: status, cycle: cycle, size: min(min(geo.size.width, 520) - 118, geo.size.height * 0.38), showFertility: showFertility, burst: bump)
                        if store.isPartner {
                            supportCard(status.phase).reveal()
                            predictionTiles(status).reveal()
                            if let s = store.syncStatus { Text(s).font(.footnote).foregroundStyle(Theme.subtle) }
                        } else {
                            periodActions(status)
                            urgent
                            QuestionDeck { bump += 1 }
                            QuickMarks().reveal()
                            predictionTiles(status).reveal()
                            SymptomForecastCard().reveal()
                            tips(status.phase).reveal()
                            health.reveal()
                        }
                    } else {
                        EmptyState(icon: "drop.circle", title: "Пока нет данных о месячных", hint: store.isPartner ? "Когда партнёрша отметит месячные, здесь появится прогноз." : "Отметь последние месячные, и «Луна» построит прогноз.").card()
                        if !store.isPartner {
                            Button { store.startPeriod(on: e.today); bump += 1; Haptic.success() } label: { Label("Начались сегодня", systemImage: "drop.fill") }.buttonStyle(PrimaryButtonStyle())
                            Button { router.sheet = .period } label: { Label("Выбрать даты", systemImage: "calendar") }.buttonStyle(PrimaryButtonStyle(color: Theme.lavender))
                            QuickMarks()
                        }
                    }
                    Text("Приложение не контрацепция и не заменяет врача.").font(.caption2).foregroundStyle(Theme.subtle).padding(.top, 6)
                }
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 20).padding(.bottom, 24)
            }
            .refreshable { if store.isPartner { await store.refreshPartner() } else { store.refreshToday() } }
        }
        .background(
            ZStack {
                Theme.bg
                Theme.background(status?.phase)
            }.ignoresSafeArea().animation(.easeInOut(duration: 0.8), value: status?.phase)
        )
        #if DEBUG
        .task { await debugBurst() }
        #endif
    }

    #if DEBUG
    private func debugBurst() async { if Snap.env("LUNA_BURST") != nil { try? await Task.sleep(for: .seconds(1.2)); bump += 1 } }
    #endif

    private var header: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 0) {
                Text(store.isPartner ? (store.snapshot?.ownerName.map { "Цикл: \($0)" } ?? "Цикл партнёрши") : store.today.fmt("d MMMM"))
                    .font(.system(.largeTitle, design: .rounded, weight: .bold)).foregroundStyle(Theme.ink).lineLimit(1).minimumScaleFactor(0.7)
                Text(store.today.fmt("EEEE").capitalizedFirst).font(.roundedStyle(.subheadline, .medium)).foregroundStyle(Theme.subtle)
            }
            Spacer()
            if !store.isPartner {
                headerButton("sparkles", Theme.violet, "Спросить ассистента") { router.sheet = .assistant }
                headerButton("gearshape.fill", Theme.subtle, "Настройки") { router.sheet = .settings }
            }
        }.padding(.top, 8)
    }

    private func headerButton(_ icon: String, _ c: Color, _ label: String, _ f: @escaping () -> Void) -> some View {
        Button(action: f) {
            Image(systemName: icon).font(.headline).foregroundStyle(c).frame(width: 44, height: 44).background(Theme.card, in: Circle())
        }.buttonStyle(PressableStyle()).accessibilityLabel(label)
    }

    // MARK: Месячные: одно касание

    private func periodActions(_ s: TodayStatus) -> some View {
        let going = s.periodToday || e.periodNow != nil
        return HStack(spacing: 10) {
            Button {
                withAnimation(.spring(response: 0.6, dampingFraction: 0.7)) {
                    if going { store.continuePeriod(false) } else { store.startPeriod(on: e.today); bump += 1 }
                }
                Haptic.success()
            } label: {
                Label(going ? "Месячные закончились" : "Месячные начались", systemImage: going ? "checkmark.circle.fill" : "drop.fill")
                    .lineLimit(1).minimumScaleFactor(0.8).contentTransition(.numericText())
            }
            .buttonStyle(PrimaryButtonStyle(color: going ? Theme.lavender : Theme.coral))
            Button { router.sheet = .period } label: {
                Image(systemName: "calendar.badge.plus").font(.title3.weight(.semibold)).foregroundStyle(Theme.coral)
                    .frame(width: 54, height: 54).background(Theme.card, in: Circle()).overlay(Circle().stroke(Theme.line))
            }
            .buttonStyle(PressableStyle()).accessibilityLabel("Отметить другие даты месячных")
        }
    }

    // MARK: Плитки прогноза

    private func predictionTiles(_ s: TodayStatus) -> some View {
        let t = e.today
        let next = e.cycles.first { $0.start > t }
        let cur = e.currentCycle
        let win: CycleInfo? = (cur?.fertileEnd.map { $0 >= t } ?? false) ? cur : next
        let ovu: Date? = [cur?.ovulation, next?.ovulation].compactMap { $0 }.first { $0 >= t }
        func range(_ a: Date?, _ b: Date?) -> String {
            guard let a, let b else { return "нет" }
            return Cal.cal.isDate(a, equalTo: b, toGranularity: .month) ? "\(a.fmt("d"))–\(b.fmt("d MMM"))" : "\(a.fmt("d MMM"))–\(b.fmt("d MMM"))"
        }
        let period: (String, String?) = s.delay > 0 ? ("ждём", "задержка \(daysText(s.delay))")
            : s.daysToPeriod == 0 ? ("сегодня", "по прогнозу") : (next?.start.fmt("d MMM") ?? "нет", next.map { "через \(daysText(t.days(to: $0.start)))" })
        return VStack(spacing: 10) {
            HStack(spacing: 10) {
                tile("drop.fill", Theme.coral, "Месячные", period.0, period.1)
                if showFertility {
                    tile("leaf.fill", Theme.teal, "Фертильность", range(win?.fertileStart, win?.fertileEnd), win?.fertileStart.map { $0 <= t ? "идёт сейчас" : "через \(daysText(t.days(to: $0)))" })
                    tile("smallcircle.filled.circle", Theme.violet, "Овуляция", ovu?.fmt("d MMM") ?? "нет", ovu.map { t.days(to: $0) == 0 ? "сегодня" : "через \(daysText(t.days(to: $0)))" })
                }
            }
            if showFertility { chanceCard(s) }
        }
    }

    private func tile(_ icon: String, _ color: Color, _ title: String, _ value: String, _ sub: String?) -> some View {
        Button { router.showInCalendar(e.today) } label: {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: icon).font(.subheadline.weight(.semibold)).foregroundStyle(color)
                    .frame(width: 30, height: 30).background(color.opacity(0.15), in: Circle())
                Text(title).font(.caption).foregroundStyle(Theme.subtle).lineLimit(1).minimumScaleFactor(0.8)
                Text(value).font(.system(.headline, design: .rounded, weight: .bold)).foregroundStyle(Theme.ink).lineLimit(1).minimumScaleFactor(0.6).contentTransition(.numericText())
                Text(sub ?? " ").font(.caption2).foregroundStyle(Theme.subtle).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(12, radius: 22)
        }
        .buttonStyle(PressableStyle())
        .accessibilityElement(children: .combine)
    }

    private func chanceCard(_ s: TodayStatus) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "heart.circle.fill").font(.title).foregroundStyle(Theme.chance(s.chance))
            VStack(alignment: .leading, spacing: 2) {
                Text("Шанс забеременеть: \(s.chance.title)").font(.roundedStyle(.headline)).foregroundStyle(Theme.ink)
                Text(store.profile.goal == .avoid ? "Прогноз приблизительный и не заменяет контрацепцию." : "По записям и средним значениям.")
                    .font(.footnote).foregroundStyle(Theme.subtle)
            }
            Spacer(minLength: 0)
        }
        .card(14, radius: 22)
        .accessibilityElement(children: .combine)
    }

    // MARK: Лента дней

    private var weekStrip: some View {
        let t = e.today
        return ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 2) {
                    ForEach(-21...21, id: \.self) { i in
                        let d = t.adding(i), l = store.log(for: d)
                        Button {
                            Haptic.select()
                            if i > 0 || store.isPartner { router.showInCalendar(d) } else { router.sheet = .day(d, nil) }
                        } label: {
                            VStack(spacing: 6) {
                                Text(i == 0 ? "Сегодня" : d.fmt("EEEEEE").capitalizedFirst).font(.caption2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                                    .foregroundStyle(i == 0 ? Theme.ink : Theme.subtle)
                                DayDot(date: d, engine: e, size: 36)
                                HStack(spacing: 3) {
                                    if !l.partnerSex.isEmpty { Image(systemName: "heart.fill").font(.system(size: 8)).foregroundStyle(Theme.coral) }
                                    if !l.symptoms.isEmpty || !l.moods.isEmpty { Circle().fill(Theme.peach).frame(width: 5, height: 5) }
                                }.frame(height: 9)
                            }
                            .frame(width: 48)
                        }
                        .buttonStyle(PressableStyle()).id(i)
                        .accessibilityLabel(DayCell.label(d, e, l))
                    }
                }
                .padding(.vertical, 4)
            }
            .scrollClipDisabled()
            .onAppear { proxy.scrollTo(0, anchor: .center) }
            .onChange(of: t) { proxy.scrollTo(0, anchor: .center) }
        }
    }

    private func tips(_ p: Phase) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "Советы на эту фазу", icon: Theme.icon(p), color: Theme.color(p))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(Advice.tips(p)) { t in
                        VStack(alignment: .leading, spacing: 10) {
                            Image(systemName: t.icon).font(.title2).foregroundStyle(Theme.color(p))
                            Text(t.category).font(.roundedStyle(.headline)).foregroundStyle(Theme.ink)
                            Text(t.text).font(.subheadline).foregroundStyle(Theme.subtle).fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .frame(width: 250, height: 190, alignment: .topLeading)
                        .card(18, radius: 24)
                        .scrollTransition(axis: .horizontal) { v, ph in v.scaleEffect(ph.isIdentity ? 1 : 0.92).opacity(ph.isIdentity ? 1 : 0.6) }
                    }
                }
                .padding(.vertical, 8).padding(.horizontal, 2)
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollClipDisabled()
        }
    }

    /// Срочное - сразу под кнопками, остальное - внизу.
    private var allHealth: [HealthCard] { e.healthCards(logs: store.logs, profile: store.profile) }
    @ViewBuilder private var urgent: some View { ForEach(allHealth.filter(\.urgent), content: healthRow) }
    @ViewBuilder private var health: some View {
        let hc = allHealth.filter { !$0.urgent }
        if !hc.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(text: "Стоит обсудить с врачом", icon: "stethoscope", color: Theme.coral)
                ForEach(hc, content: healthRow)
            }
        }
    }
    private func healthRow(_ c: HealthCard) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(c.title).font(.roundedStyle(.subheadline)).foregroundStyle(c.urgent ? Theme.coral : Theme.ink)
            Text(c.text).font(.footnote).foregroundStyle(Theme.subtle)
        }
        .frame(maxWidth: .infinity, alignment: .leading).card(14, radius: 20)
    }

    private func supportCard(_ p: Phase) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Как поддержать сегодня", systemImage: "hands.sparkles.fill")
                .font(.roundedStyle(.title3, .bold)).foregroundStyle(Theme.color(p))
            ForEach(Advice.partnerTips(p), id: \.self) { t in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "heart.fill").font(.caption).foregroundStyle(Theme.color(p)).padding(.top, 4)
                    Text(t).font(.body).foregroundStyle(Theme.ink)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(20, radius: 28)
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(Theme.color(p).opacity(0.4), lineWidth: 1.5))
    }
}

/// Настроение, самочувствие и близость в одно касание. Сначала то, что отмечалось чаще всего.
struct QuickMarks: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router

    private static func top(_ logs: [String: DayLog], _ base: [String], _ f: (DayLog) -> [String]) -> [String] {
        var c: [String: Int] = [:]
        for l in logs.values { for x in f(l) where x != "Нет симптомов" { c[x, default: 0] += 1 } }
        let mine = c.filter { $0.value >= 2 }.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.prefix(5).map(\.key)
        return mine + base.filter { !mine.contains($0) }.prefix(10 - mine.count)
    }
    @State private var moods: [String] = []
    @State private var symptoms: [String] = []

    var body: some View {
        let d = store.today, l = store.log(for: d)
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                SectionTitle(text: "Как ты сегодня?", icon: "face.smiling", color: Theme.violet)
                Spacer()
                Button { router.sheet = .day(d, .mood) } label: {
                    Text("Все отметки").font(.roundedStyle(.subheadline)).foregroundStyle(Theme.coral).frame(minHeight: 44).contentShape(Rectangle())
                }
            }
            row(moods) { m in
                IconMark(title: m, icon: Catalog.icon(m), color: Theme.violet, on: l.moods.contains(m)) { store.update(d) { $0.moods = $0.moods.toggling(m) } }
            }
            row(symptoms) { m in
                IconMark(title: m, icon: Catalog.icon(m), color: Theme.peach, on: l.symptoms.contains(m)) { store.update(d) { $0.symptoms = $0.symptoms.toggling(m) } }
            }
            HStack(spacing: 10) {
                Chip(title: l.partnerSex.isEmpty ? "Секс" : "Секс: \(l.partnerSex.count)", icon: "heart.fill", color: Theme.coral, selected: !l.partnerSex.isEmpty) { router.sheet = l.partnerSex.isEmpty ? .sex(d) : .day(d, .sex) }
                Chip(title: "Мастурбация", icon: "sparkle", color: Theme.lavender, selected: l.masturbationCount > 0) {
                    store.update(d) { x in
                        if x.masturbationCount > 0 { x.sex.removeAll { $0.type == .masturbation } } else { x.sex.append(.new(on: d, solo: true)) }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        // порядок фиксируем при появлении: иначе иконки прыгали бы под пальцем
        .onAppear {
            moods = Self.top(store.logs, Catalog.moods, \.moods)
            symptoms = Self.top(store.logs, ["Спазмы внизу живота", "Головная боль", "Вздутие", "Боль в груди", "Акне", "Слабость", "Боль в пояснице", "Тошнота", "Бессонница", "Тяга к сладкому"], \.symptoms)
        }
    }

    private func row<V: View>(_ items: [String], @ViewBuilder _ f: @escaping (String) -> V) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 6) { ForEach(items, id: \.self, content: f) }.padding(.horizontal, 16).padding(.vertical, 2)
        }
        .padding(.horizontal, -16)
    }
}

/// Круглая иконка с подписью: крупная цель для пальца.
struct IconMark: View {
    let title: String, icon: String, color: Color, on: Bool
    let action: () -> Void
    var body: some View {
        Button { Haptic.select(); action() } label: {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.title3).symbolEffect(.bounce, value: on)
                    .foregroundStyle(on ? .white : color)
                    .frame(width: 54, height: 54)
                    .background(on ? AnyShapeStyle(color.gradient) : AnyShapeStyle(color.opacity(0.14)), in: Circle())
                    .overlay(alignment: .bottomTrailing) {
                        if on { Image(systemName: "checkmark.circle.fill").font(.subheadline).foregroundStyle(.white, Theme.teal).transition(.scale.combined(with: .opacity)) }
                    }
                Text(title).font(.caption2.weight(on ? .semibold : .regular)).foregroundStyle(on ? Theme.ink : Theme.subtle)
                    .multilineTextAlignment(.center).lineLimit(2).frame(height: 28, alignment: .top)
            }
            .frame(width: 76)
        }
        .buttonStyle(PressableStyle())
        .animation(.spring(duration: 0.35, bounce: 0.4), value: on)
        .accessibilityLabel(title).accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Кружок дня: месячные, прогноз, фертильность, овуляция.
struct DayDot: View {
    let date: Date; let engine: CycleEngine; let size: CGFloat
    var band = false          // в сетке месяца заливку рисует сплошная полоса
    var selected = false
    var body: some View {
        let isToday = date.day == engine.today
        let actual = engine.isActualPeriod(date), pred = engine.isPredictedPeriod(date)
        ZStack {
            if engine.isFertile(date), !band { Circle().fill(Theme.teal.opacity(0.28)).overlay(Circle().strokeBorder(Theme.teal.opacity(0.7), lineWidth: 1)) }
            if actual, !band { Circle().fill(Theme.coral.gradient) }
            if pred { Circle().fill(Theme.coral.opacity(0.12)); Circle().strokeBorder(Theme.coral, style: StrokeStyle(lineWidth: 1.5, dash: [3, 3])) }
            if engine.isOvulation(date) { Circle().strokeBorder(Theme.violet, lineWidth: 2.5) }
            if isToday || selected { Circle().strokeBorder(selected ? Theme.violet : Theme.ink, lineWidth: 2).padding(-3) }
            Text("\(Cal.cal.component(.day, from: date))")
                .font(.rounded(size * 0.42, isToday ? .bold : .semibold)).foregroundStyle(actual ? .white : Theme.ink)
        }
        .frame(width: size, height: size)
    }
}
