import SwiftUI

/// Запись о сексе. «Сохранить» закреплена снизу и всегда видна: раньше выпадающее колесо времени перекрывало кнопку в шапке.
struct SexEntryEditor: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var entry: SexEntry
    @State private var wheel = false
    let date: Date
    private let isNew: Bool

    init(entry: SexEntry, date: Date, isNew: Bool) { _entry = State(initialValue: entry); self.date = date; self.isNew = isNew }

    private static let parts: [(String, String, Int)] = [("Утро", "sunrise.fill", 8), ("День", "sun.max.fill", 14), ("Вечер", "sunset.fill", 20), ("Ночь", "moon.fill", 23)]
    private func part(_ h: Int) -> Int { h < 5 || h >= 23 ? 23 : h < 12 ? 8 : h < 17 ? 14 : 20 }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    block("Когда") {
                        HStack(spacing: 8) {
                            ForEach(Self.parts, id: \.2) { p in
                                let on = part(Cal.cal.component(.hour, from: entry.time)) == p.2
                                Button {
                                    Haptic.select()
                                    entry.time = Cal.cal.date(bySettingHour: p.2, minute: 0, second: 0, of: date) ?? date
                                } label: {
                                    VStack(spacing: 6) { Image(systemName: p.1).font(.title3); Text(p.0).font(.roundedStyle(.caption)) }
                                        .foregroundStyle(on ? .white : Theme.ink).frame(maxWidth: .infinity, minHeight: 62)
                                        .background(on ? AnyShapeStyle(Theme.coral.gradient) : AnyShapeStyle(Theme.card), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                                }.buttonStyle(PressableStyle()).accessibilityAddTraits(on ? .isSelected : [])
                            }
                        }
                        Button { withAnimation(.spring(duration: 0.35)) { wheel.toggle() } } label: {
                            HStack {
                                Label("Точное время", systemImage: "clock").foregroundStyle(Theme.ink)
                                Spacer()
                                Text(entry.time.fmt("HH:mm")).font(.roundedStyle(.body, .bold)).foregroundStyle(Theme.coral).contentTransition(.numericText())
                                Image(systemName: "chevron.down").font(.footnote.weight(.semibold)).foregroundStyle(Theme.subtle).rotationEffect(.degrees(wheel ? 180 : 0))
                            }.padding(.horizontal, 14).frame(minHeight: 48).background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        }.buttonStyle(.plain)
                        if wheel {   // колесо раскрывается внутри листа и ничего не перекрывает
                            DatePicker("", selection: $entry.time, displayedComponents: .hourAndMinute).datePickerStyle(.wheel).labelsHidden()
                                .frame(maxWidth: .infinity).frame(height: 150).clipped()
                                .transition(.opacity.combined(with: .move(edge: .top)))
                        }
                    }
                    block("Защита") {
                        FlowLayout { ForEach(Protection.allCases) { p in
                            Chip(title: p.title, icon: p.isProtected ? "shield.fill" : nil, color: p.isProtected ? Theme.teal : Theme.coral, selected: entry.protection == p) { entry.protection = p }
                        } }
                    }
                    block("Тип") {
                        FlowLayout { ForEach(SexType.allCases.filter { $0 != .masturbation }) { t in
                            Chip(title: t.title, color: Theme.coral, selected: entry.type == t) { entry.type = t }
                        } }
                    }
                    block("Как прошло") {
                        FlowLayout {
                            Chip(title: "Оргазм", icon: "sparkles", color: Theme.violet, selected: entry.orgasm) { entry.orgasm.toggle() }
                            Chip(title: "Кровь после", icon: "drop.fill", color: Theme.coral, selected: entry.bleeding) { entry.bleeding.toggle() }
                        }
                        TextField("Заметка", text: $entry.note, axis: .vertical).lineLimit(1...4)
                            .padding(14).background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }
                    if !isNew {
                        Button(role: .destructive) { store.update(date) { $0.sex.removeAll { $0.id == entry.id } }; dismiss() } label: {
                            Label("Удалить запись", systemImage: "trash").frame(maxWidth: .infinity, minHeight: 44)
                        }.tint(Theme.coral)
                    }
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) {
                Button(action: save) { Label("Сохранить", systemImage: "checkmark") }.buttonStyle(PrimaryButtonStyle())
                    .padding(.horizontal, 20).padding(.vertical, 12).background(.ultraThinMaterial)
            }
            .background(Theme.bg)
            .navigationTitle("Секс, \(date.fmt("d MMMM"))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } } }
            .tint(Theme.coral)
        }
        .presentationDragIndicator(.visible)
        #if DEBUG
        .task { if Snap.env("LUNA_WHEEL") != nil { wheel = true } }
        #endif
    }

    private func block<C: View>(_ t: String, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) { Text(t).font(.roundedStyle(.headline)).foregroundStyle(Theme.ink); c() }
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func save() {
        store.update(date) { l in
            if let i = l.sex.firstIndex(where: { $0.id == entry.id }) { l.sex[i] = entry } else { l.sex.append(entry) }
        }
        Haptic.success(); dismiss()
    }
}
