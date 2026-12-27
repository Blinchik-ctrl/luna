import SwiftUI

/// Отметка месячных за любые дни. Касание пустого дня ставит сразу обычную длину, лишние дни снимаются по одному.
/// Прогноз внизу пересчитывается на каждое касание, запись - только по «Сохранить».
struct PeriodEditor: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var days: Set<String> = []
    @State private var engine: CycleEngine?
    @State private var original: Set<String> = []

    private var months: [Date] {
        let cur = Cal.monthStart(store.today)
        let first = min(store.logs.keys.min()?.asDay.map(Cal.monthStart) ?? cur, Cal.cal.date(byAdding: .month, value: -11, to: cur)!)
        let n = Cal.cal.dateComponents([.month], from: first, to: cur).month ?? 11
        return (0...(n + 1)).map { Cal.cal.date(byAdding: .month, value: $0, to: first)! }
    }

    var body: some View {
        let e = engine ?? store.engine
        NavigationStack {
            VStack(spacing: 0) {
                Weekdays().padding(.horizontal, 12).padding(.vertical, 8)
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 18) {
                            ForEach(months, id: \.self) { m in
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(m.fmt("LLLL yyyy").capitalizedFirst).font(.roundedStyle(.title3, .bold)).foregroundStyle(Theme.ink).padding(.leading, 8)
                                    MonthGrid(month: m, rowHeight: 50) { d in cell(d, e) }
                                }.id(m)
                            }
                        }.padding(.horizontal, 12).padding(.bottom, 16)
                    }
                    .onAppear { proxy.scrollTo(Cal.monthStart(store.today), anchor: .center) }
                }
            }
            .background(Theme.bg)
            .safeAreaInset(edge: .bottom) { footer(e) }
            .navigationTitle("Когда шли месячные?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } } }
            .tint(Theme.coral)
        }
        .interactiveDismissDisabled(days != original)
        .onAppear {
            guard engine == nil else { return }
            original = Set(store.logs.filter { $0.value.hasFlow }.keys); days = original; engine = store.engine
        }
    }

    private func cell(_ d: Date, _ e: CycleEngine) -> some View {
        let on = days.contains(d.key), future = d > store.today
        return Button { tap(d) } label: {
            ZStack {
                if on { DayBand(date: d, size: 40, fill: AnyShapeStyle(Theme.coral.gradient)) { days.contains($0.key) } }
                else if e.isPredictedPeriod(d) { Circle().strokeBorder(Theme.coral, style: StrokeStyle(lineWidth: 1.5, dash: [3, 3])).frame(width: 40, height: 40) }
                else if !future { Circle().strokeBorder(Theme.line, lineWidth: 1.5).frame(width: 40, height: 40) }
                if d == store.today { Circle().strokeBorder(Theme.ink, lineWidth: 2).frame(width: 46, height: 46) }
                Text("\(Cal.cal.component(.day, from: d))").font(.rounded(16, .semibold)).foregroundStyle(on ? .white : future ? Theme.subtle : Theme.ink)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle()).disabled(future)
        .accessibilityLabel("\(d.fmt("d MMMM"))\(on ? ", месячные" : "")")
    }

    private func tap(_ d: Date) {
        withAnimation(.spring(duration: 0.3)) {
            if days.contains(d.key) { days.remove(d.key); Haptic.tap() }
            else if days.contains(d.adding(-1).key) || days.contains(d.adding(1).key) { days.insert(d.key); Haptic.select() }
            else {
                for i in 0..<store.engine.periodLength where d.adding(i) <= store.today { days.insert(d.adding(i).key) }
                Haptic.success()
            }
            engine = store.preview(days)
        }
    }

    private func footer(_ e: CycleEngine) -> some View {
        VStack(spacing: 10) {
            Group {
                if let p = e.periodNow { Text("Закончатся примерно \(p.end.fmt("d MMMM")), следующие \(e.rawNextStart?.fmt("d MMMM") ?? "")") }
                else if let n = e.rawNextStart { Text("Следующие ожидаются \(n.fmt("d MMMM"))") }
                else { Text("Коснись первого дня последних месячных") }
            }
            .font(.roundedStyle(.subheadline, .medium)).foregroundStyle(Theme.ink).multilineTextAlignment(.center).contentTransition(.numericText())
            Button { store.setPeriodDays(days); Haptic.success(); dismiss() } label: { Label("Сохранить", systemImage: "checkmark") }
                .buttonStyle(PrimaryButtonStyle()).disabled(days == original).opacity(days == original ? 0.5 : 1)
        }
        .padding(.horizontal, 20).padding(.vertical, 12).background(.ultraThinMaterial)
    }
}
