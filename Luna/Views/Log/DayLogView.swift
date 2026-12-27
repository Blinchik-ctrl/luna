import SwiftUI

/// Все отметки одного дня. Лента разделов сверху прокручивает к нужному, стрелки в шапке меняют день.
struct DayLogView: View {
    struct Editing: Identifiable { let entry: SexEntry; let isNew: Bool; var id: UUID { entry.id } }

    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    let date: Date
    @Binding var pos: LogSection?
    @State private var editing: Editing?
    @State private var openPeriods = false

    private var l: DayLog { store.log(for: date) }

    var body: some View {
        VStack(spacing: 0) {
            nav
            ScrollView {
                VStack(spacing: 14) {
                    flow.id(LogSection.period)
                    sex.id(LogSection.sex)
                    moods.id(LogSection.mood)
                    symptoms.id(LogSection.symptoms)
                    discharge.id(LogSection.discharge)
                    tests.id(LogSection.tests)
                    measures.id(LogSection.body)
                    pills.id(LogSection.pills)
                    note.id(LogSection.note)
                }
                .scrollTargetLayout()
                .padding(16)
            }
            .scrollPosition(id: $pos, anchor: .top)
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Theme.bg)
        .sheet(item: $editing) { SexEntryEditor(entry: $0.entry, date: date, isNew: $0.isNew).environment(store) }  // вложенный лист теряет environment
        .sheet(isPresented: $openPeriods) { PeriodEditor().environment(store) }
    }

    private var nav: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(LogSection.allCases) { s in
                        let on = (pos ?? .period) == s
                        Button { Haptic.select(); withAnimation(.smooth(duration: 0.4)) { pos = s } } label: {
                            VStack(spacing: 4) {
                                Image(systemName: s.icon).font(.body.weight(.semibold)).foregroundStyle(on ? .white : s.color)
                                    .frame(width: 42, height: 42)
                                    .background(on ? AnyShapeStyle(s.color.gradient) : AnyShapeStyle(s.color.opacity(0.14)), in: Circle())
                                    .overlay(alignment: .topTrailing) { if s.filled(l) { Circle().fill(Theme.teal).frame(width: 11, height: 11).overlay(Circle().stroke(Theme.bg, lineWidth: 2)) } }
                                Text(s.title).font(.caption2.weight(on ? .semibold : .regular)).foregroundStyle(on ? Theme.ink : Theme.subtle).lineLimit(1)
                            }.frame(minWidth: 62)
                        }
                        .buttonStyle(PressableStyle()).id(s)
                        .accessibilityLabel(s.title + (s.filled(l) ? ", отмечено" : "")).accessibilityAddTraits(on ? .isSelected : [])
                    }
                }.padding(.horizontal, 12).padding(.vertical, 8)
            }
            .onChange(of: pos) { _, p in if let p { withAnimation(.smooth) { proxy.scrollTo(p, anchor: .center) } } }
        }
        .animation(.spring(duration: 0.3), value: pos)
    }

    private func section<C: View>(_ s: LogSection, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: s.title, icon: s.icon, color: s.color)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading).card()
    }

    private var flow: some View {
        section(.period) {
            FlowLayout {
                Chip(title: Flow.none.title, icon: "xmark", color: Theme.lavender, selected: l.flow == .none && l.noFlow) {
                    store.update(date) { $0.noFlow = !($0.flow == .none && $0.noFlow); $0.flow = .none }
                }
                ForEach(Flow.allCases.filter { $0 != .none }) { f in
                    Chip(title: f.title, icon: "drop.fill", color: Theme.coral, selected: l.flow == f) {
                        store.update(date) { $0.flow = $0.flow == f ? .none : f }
                    }
                }
            }
            Button { openPeriods = true } label: {
                Label("Отметить несколько дней сразу", systemImage: "calendar.badge.plus").font(.roundedStyle(.subheadline)).foregroundStyle(Theme.coral).frame(minHeight: 44)
            }
        }
    }

    private var sex: some View {
        section(.sex) {
            ForEach(l.partnerSex) { e in
                HStack {
                    Image(systemName: e.protection.isProtected ? "heart" : "heart.fill").foregroundStyle(Theme.coral)
                    VStack(alignment: .leading) {
                        Text("\(e.time.fmt("HH:mm")) · \(e.type.title)").font(.subheadline).foregroundStyle(Theme.ink)
                        Text(e.protection.title + (e.orgasm ? " · оргазм" : "")).font(.footnote).foregroundStyle(Theme.subtle)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.subtle)
                }
                .frame(minHeight: 44).contentShape(Rectangle())
                .onTapGesture { editing = Editing(entry: e, isNew: false) }
                .accessibilityAddTraits(.isButton)
            }
            Button { editing = Editing(entry: .new(on: date), isNew: true) } label: {
                Label("Добавить секс", systemImage: "plus.circle.fill").font(.roundedStyle(.subheadline)).foregroundStyle(Theme.coral).frame(minHeight: 44)
            }
            Text("Либидо").font(.footnote).foregroundStyle(Theme.subtle)
            FlowLayout { ForEach(Libido.allCases) { x in
                Chip(title: x.title, icon: "flame.fill", color: Theme.coral, selected: l.libido == x) {
                    store.update(date) { $0.libido = $0.libido == x ? nil : x }
                }
            } }
            masturbation
        }
    }

    @ViewBuilder private var masturbation: some View {
        let n = l.masturbationCount
        Divider()
        Stepper(value: Binding(get: { n }, set: { v in
            store.update(date) { d in
                if v > n { d.sex.append(.new(on: date, solo: true)) }
                else if let i = d.sex.lastIndex(where: { $0.type == .masturbation }) { d.sex.remove(at: i) }
            }
        }), in: 0...20) {
            Label("Мастурбация: \(n)", systemImage: "sparkle").foregroundStyle(Theme.ink)
        }
        if n > 0 {
            Toggle("Оргазм", isOn: Binding(get: { l.sex.filter { $0.type == .masturbation }.allSatisfy(\.orgasm) }, set: { v in
                store.update(date) { d in for i in d.sex.indices where d.sex[i].type == .masturbation { d.sex[i].orgasm = v } }
            })).tint(Theme.lavender)
        }
    }

    private var moods: some View {
        section(.mood) {
            FlowLayout { ForEach(Catalog.moods, id: \.self) { m in
                Chip(title: m, icon: Catalog.icon(m), color: Theme.violet, selected: l.moods.contains(m)) { store.update(date) { $0.moods = $0.moods.toggling(m) } }
            } }
        }
    }

    private var symptoms: some View {
        section(.symptoms) {
            Chip(title: "Нет симптомов", icon: "checkmark.circle", color: Theme.teal, selected: l.symptoms.contains("Нет симптомов")) {
                store.update(date) { $0.symptoms = $0.symptoms.contains("Нет симптомов") ? [] : ["Нет симптомов"] }
            }
            ForEach(Catalog.symptomGroups, id: \.0) { g in
                Text(g.0).font(.footnote.weight(.medium)).foregroundStyle(Theme.subtle).padding(.top, 4)
                FlowLayout { ForEach(g.1, id: \.self) { m in
                    Chip(title: m, icon: Catalog.icon(m), color: Theme.peach, selected: l.symptoms.contains(m)) {
                        store.update(date) { $0.symptoms = $0.symptoms.filter { $0 != "Нет симптомов" }.toggling(m) }
                    }
                } }
            }
        }
    }

    private var discharge: some View {
        section(.discharge) {
            FlowLayout { ForEach(Discharge.allCases) { d in
                Chip(title: d.title, icon: "drop", color: Theme.teal, selected: l.discharge == d) { store.update(date) { $0.discharge = $0.discharge == d ? nil : d } }
            } }
        }
    }

    private var tests: some View {
        section(.tests) {
            Text("Тест на овуляцию (ЛГ)").font(.footnote).foregroundStyle(Theme.subtle)
            FlowLayout { ForEach(LHTest.allCases.filter { $0 != .none }) { t in
                Chip(title: t.title, icon: "scope", color: Theme.lavender, selected: l.lh == t) { store.update(date) { $0.lh = $0.lh == t ? .none : t } }
            } }
            Text("Тест на беременность").font(.footnote).foregroundStyle(Theme.subtle)
            FlowLayout { ForEach(PregTest.allCases.filter { $0 != .none }) { t in
                Chip(title: t.title, icon: "plus.forwardslash.minus", color: Theme.lavender, selected: l.preg == t) { store.update(date) { $0.preg = $0.preg == t ? .none : t } }
            } }
        }
    }

    private var measures: some View {
        section(.body) {
            NumberField(title: "Базальная температура", unit: "°C", range: 34...42, value: Binding(get: { l.bbt }, set: { v in store.update(date) { $0.bbt = v } }))
            Text("Утром, до подъёма с кровати").font(.caption).foregroundStyle(Theme.subtle)
            Divider()
            NumberField(title: "Вес", unit: "кг", range: 25...300, value: Binding(get: { l.weight }, set: { v in store.update(date) { $0.weight = v } }))
            Divider()
            HStack { Text("Вода").foregroundStyle(Theme.ink); Spacer(); Text(l.water == 0 ? "нет" : "\(l.water) стак.").font(.roundedStyle(.subheadline)).foregroundStyle(Theme.subtle).contentTransition(.numericText()) }
            HStack(spacing: 0) {
                ForEach(1...8, id: \.self) { i in
                    Button { Haptic.select(); store.update(date) { $0.water = $0.water == i ? i - 1 : i } } label: {
                        Image(systemName: i <= l.water ? "drop.fill" : "drop").font(.title2).foregroundStyle(Theme.teal.opacity(i <= l.water ? 1 : 0.45))
                            .symbolEffect(.bounce, value: i <= l.water).frame(maxWidth: .infinity, minHeight: 44)
                    }.buttonStyle(PressableStyle()).accessibilityLabel("Стаканов воды: \(i)")
                }
            }.animation(.spring(duration: 0.3), value: l.water)
            Divider()
            // первое касание ставит 8 часов, а не полчаса
            Stepper(value: Binding(get: { l.sleep ?? 7.5 }, set: { v in store.update(date) { $0.sleep = v } }), in: 0.5...16, step: 0.5) {
                Label("Сон: \(l.sleep.map { "\(dec($0)) ч" } ?? "не отмечен")", systemImage: "bed.double.fill").foregroundStyle(Theme.ink)
            }
            if l.sleep != nil { Button("Убрать отметку сна") { store.update(date) { $0.sleep = nil } }.font(.footnote).foregroundStyle(Theme.subtle) }
        }
    }

    private var pills: some View {
        section(.pills) {
            FlowLayout { ForEach(Catalog.pills, id: \.self) { m in
                Chip(title: m, icon: m == "Контрацептив" ? "pills.fill" : "cross.vial", color: Theme.violet, selected: l.pills.contains(m)) { store.update(date) { $0.pills = $0.pills.toggling(m) } }
            } }
        }
    }

    private var note: some View {
        section(.note) {
            TextField("Что важно запомнить", text: Binding(get: { l.note }, set: { v in store.update(date) { $0.note = String(v.prefix(1000)) } }), axis: .vertical)
                .lineLimit(2...6).padding(10).background(Theme.cardAlt, in: RoundedRectangle(cornerRadius: 12))
        }
    }
}

/// Лист дня: редактор с переключением дат.
struct DaySheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var date: Date
    @State private var pos: LogSection?
    private let start: LogSection?

    init(date: Date, section: LogSection?) { _date = State(initialValue: date); start = section }

    var body: some View {
        NavigationStack {
            DayLogView(date: date, pos: $pos).id(date)     // другой день - чистые поля ввода
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .principal) {
                        HStack(spacing: 2) {
                            arrow("chevron.left", "Предыдущий день", true) { date = date.adding(-1) }
                            Text(date == store.today ? "Сегодня, \(date.fmt("d MMM"))" : date.fmt("EE, d MMM").capitalizedFirst)
                                .font(.roundedStyle(.headline)).foregroundStyle(Theme.ink).contentTransition(.numericText()).frame(minWidth: 130)
                            arrow("chevron.right", "Следующий день", date < store.today) { date = date.adding(1) }
                        }
                    }
                    ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() }.fontWeight(.semibold) }
                    ToolbarItemGroup(placement: .keyboard) {      // у цифровой клавиатуры нет своей кнопки закрытия
                        Spacer()
                        Button("Готово") { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
                    }
                }
                .tint(Theme.coral)
        }
        .presentationDragIndicator(.visible)
        .task { if let start { try? await Task.sleep(for: .milliseconds(80)); pos = start } }
    }

    private func arrow(_ i: String, _ label: String, _ on: Bool, _ f: @escaping () -> Void) -> some View {
        Button { Haptic.select(); withAnimation(.snappy) { f() } } label: { Image(systemName: i).font(.subheadline.weight(.bold)).frame(width: 44, height: 44) }
            .disabled(!on).opacity(on ? 1 : 0.25).accessibilityLabel(label)
    }
}

/// Что записано за день: для календаря.
struct DayEntries: View {
    let l: DayLog
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if l.flow != .none { row("drop.fill", "Месячные", l.flow.title, Theme.coral) }
            if !l.moods.isEmpty { row("face.smiling", "Настроение", l.moods.joined(separator: ", "), Theme.violet) }
            if !l.symptoms.isEmpty { row("heart.text.square", "Симптомы", l.symptoms.joined(separator: ", "), Theme.peach) }
            if let d = l.discharge { row("drop.halffull", "Выделения", d.title, Theme.teal) }
            ForEach(l.partnerSex) { s in row(s.protection.isProtected ? "heart" : "heart.fill", "Секс \(s.time.fmt("HH:mm"))", "\(s.type.title), \(s.protection.title)", Theme.coral) }
            if l.masturbationCount > 0 { row("sparkle", "Мастурбация", "\(l.masturbationCount) раз" + (l.sex.contains { $0.type == .masturbation && $0.orgasm } ? ", оргазм" : ""), Theme.lavender) }
            if let b = l.bbt { row("thermometer.medium", "Температура", String(format: "%.2f °C", b).replacingOccurrences(of: ".", with: ","), Theme.coral) }
            if l.lh != .none { row("scope", "Тест ЛГ", l.lh.title, Theme.lavender) }
            if l.preg != .none { row("plus.forwardslash.minus", "Тест на беременность", l.preg.title, Theme.lavender) }
            if let w = l.weight { row("scalemass", "Вес", "\(dec(w)) кг", Theme.teal) }
            if l.water > 0 { row("drop.fill", "Вода", "\(l.water) стак.", Theme.teal) }
            if let s = l.sleep { row("bed.double.fill", "Сон", "\(dec(s)) ч", Theme.teal) }
            if !l.pills.isEmpty { row("pills.fill", "Лекарства", l.pills.joined(separator: ", "), Theme.violet) }
            if !l.note.isEmpty { row("note.text", "Заметка", l.note, Theme.subtle) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(_ icon: String, _ title: String, _ value: String, _ c: Color) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon).foregroundStyle(c).frame(width: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.footnote).foregroundStyle(Theme.subtle)
                Text(value).font(.subheadline).foregroundStyle(Theme.ink)
            }
        }
    }
}
