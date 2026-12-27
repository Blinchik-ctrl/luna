import SwiftUI

/// Прогноз симптомов на 1-3 дня вперёд. Не медицинский: «обычно у тебя».
struct SymptomForecastCard: View {
    @Environment(Store.self) private var store
    var horizon = 3

    private func whenText(_ n: Int) -> String { n == 1 ? "завтра" : "через \(daysText(n))" }

    var body: some View {
        let items = SymptomForecast.upcoming(engine: store.engine, logs: store.logs, horizon: horizon)
        let tomorrow = items.contains { $0.ahead == 1 }
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: tomorrow ? "Скорее всего завтра" : "В ближайшие дни", icon: "sparkles", color: Theme.violet)
            if items.isEmpty {
                Text(store.engine.lengths.count >= 2 && store.logs.values.contains { !$0.symptoms.isEmpty || !$0.moods.isEmpty }
                     ? "На ближайшие дни повторяющихся отметок нет."
                     : "Прогноз появится после двух циклов с отметками симптомов и настроения.")
                    .font(.footnote).foregroundStyle(Theme.subtle)
            } else {
                ForEach(items.prefix(4), id: \.item.name) { r in
                    HStack(spacing: 10) {
                        Image(systemName: Catalog.icon(r.item.name))
                            .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.violet)
                            .frame(width: 30, height: 30).background(Theme.violet.opacity(0.15), in: Circle())
                        VStack(alignment: .leading, spacing: 1) {
                            Text(r.item.name).font(.roundedStyle(.subheadline)).foregroundStyle(Theme.ink)
                            Text("обычно у тебя, \(r.item.hits) из \(r.item.total) циклов").font(.caption).foregroundStyle(Theme.subtle)
                        }
                        Spacer()
                        Text(whenText(r.ahead)).font(.caption.weight(.medium)).foregroundStyle(Theme.subtle)
                    }
                    .accessibilityElement(children: .combine)
                }
                Text("Это не диагноз, а повторы из твоих отметок.").font(.caption2).foregroundStyle(Theme.subtle)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}
