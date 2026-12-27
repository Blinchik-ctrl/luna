import SwiftUI

/// Сетка месяца: недели строками, ячейку рисует вызывающий.
struct MonthGrid<Cell: View>: View {
    let month: Date
    let rowHeight: CGFloat
    @ViewBuilder let cell: (Date) -> Cell

    static func lead(_ m: Date) -> Int { (Cal.cal.component(.weekday, from: m) + 5) % 7 }
    static func count(_ m: Date) -> Int { Cal.cal.range(of: .day, in: .month, for: m)?.count ?? 30 }
    static func rows(_ m: Date) -> Int { (lead(m) + count(m) + 6) / 7 }

    var body: some View {
        let lead = Self.lead(month), count = Self.count(month)
        VStack(spacing: 0) {
            ForEach(0..<Self.rows(month), id: \.self) { w in
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { i in
                        let n = w * 7 + i - lead
                        Group { if n >= 0, n < count { cell(month.adding(n)) } else { Color.clear } }
                            .frame(maxWidth: .infinity).frame(height: rowHeight)
                    }
                }
            }
        }
    }
}

struct Weekdays: View {
    var body: some View {
        HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { i in
                Text(Cal.cal.shortWeekdaySymbols[(i + 1) % 7].uppercased()).font(.caption2.weight(.semibold)).foregroundStyle(Theme.subtle).frame(maxWidth: .infinity)
            }
        }.accessibilityHidden(true)
    }
}

/// Внахлёст на пункт и непрозрачным цветом, чтобы между днями не было шва.
/// Сплошная полоса под соседними днями: месячные и фертильное окно читаются отрезком, а не россыпью кружков.
struct DayBand: View {
    let date: Date
    let size: CGFloat
    let fill: AnyShapeStyle
    let on: (Date) -> Bool

    var body: some View {
        let wd = (Cal.cal.component(.weekday, from: date) + 5) % 7, day = Cal.cal.component(.day, from: date)
        let left = wd > 0 && day > 1 && on(date.adding(-1))
        let right = wd < 6 && day < MonthGrid<EmptyView>.count(date) && on(date.adding(1))
        let r = size / 2
        GeometryReader { g in
            let x0 = left ? 0 : (g.size.width - size) / 2, x1 = right ? g.size.width + 1 : (g.size.width + size) / 2
            UnevenRoundedRectangle(topLeadingRadius: left ? 0 : r, bottomLeadingRadius: left ? 0 : r, bottomTrailingRadius: right ? 0 : r, topTrailingRadius: right ? 0 : r)
                .fill(fill).frame(width: x1 - x0, height: size).offset(x: x0)
        }
        .frame(height: size)
    }
}

struct DayCell: View {
    let date: Date; let engine: CycleEngine; let log: DayLog; var selected = false
    private let dot: CGFloat = 36

    var body: some View {
        VStack(spacing: 2) {
            ZStack {
                if engine.isFertile(date), !engine.isActualPeriod(date) { DayBand(date: date, size: dot, fill: AnyShapeStyle(Theme.fertileBand)) { engine.isFertile($0) && !engine.isActualPeriod($0) } }
                if engine.isActualPeriod(date) { DayBand(date: date, size: dot, fill: AnyShapeStyle(Theme.coral.gradient), on: engine.isActualPeriod) }
                DayDot(date: date, engine: engine, size: dot, band: true, selected: selected)
            }
            HStack(spacing: 2) {
                if log.masturbationCount > 0 { Image(systemName: "sparkle").font(.system(size: 8, weight: .bold)).foregroundStyle(Theme.lavender) }
                if !log.partnerSex.isEmpty { Image(systemName: log.hasUnprotectedSex ? "heart.fill" : "heart").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.coral) }
                if !log.symptoms.isEmpty || !log.moods.isEmpty || !log.note.isEmpty { Circle().fill(Theme.peach).frame(width: 5, height: 5) }
            }.frame(height: 11)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.label(date, engine, log))
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }

    static func label(_ date: Date, _ engine: CycleEngine, _ log: DayLog) -> String {
        var p = [date.fmt("d MMMM")]
        if engine.isActualPeriod(date) { p.append("месячные") }
        if engine.isPredictedPeriod(date) { p.append("прогноз месячных") }
        if engine.isOvulation(date) { p.append("овуляция") }
        if engine.isFertile(date) { p.append("фертильное окно") }
        if !log.partnerSex.isEmpty { p.append("секс") }
        if log.masturbationCount > 0 { p.append("мастурбация") }
        if log.hasNotes { p.append("есть записи") }
        return p.joined(separator: ", ")
    }
}
