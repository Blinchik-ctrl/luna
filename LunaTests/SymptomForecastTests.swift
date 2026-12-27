import XCTest
@testable import Luna

final class SymptomForecastTests: XCTestCase {
    let d0 = Cal.date(2026, 1, 1)

    /// Циклы по 28 дней, начало в днях `starts`; `marks` - смещения дня от начала цикла по номеру цикла.
    func build(cycles n: Int, headacheIn hit: Set<Int>, dayInCycle: Int = 10) -> (CycleEngine, [String: DayLog]) {
        var logs: [String: DayLog] = [:]
        for c in 0..<n {
            let s = c * 28
            for i in 0..<4 { var l = DayLog(); l.flow = .medium; logs[d0.adding(s + i).key] = l }
            if hit.contains(c) { var l = logs[d0.adding(s + dayInCycle).key] ?? DayLog(); l.symptoms = ["Головная боль"]; logs[d0.adding(s + dayInCycle).key] = l }
        }
        // сегодня: 8-й день последнего цикла, завтра = день 9 (индекс 8), окно ±1 ловит день 10
        let today = d0.adding((n - 1) * 28 + 8)
        return (CycleEngine(logs: logs, profile: Profile(), today: today), logs)
    }

    func testPatternFoundTwoOfThree() {
        // 4 начала => 3 завершённых цикла; симптом в двух из них
        let (e, l) = build(cycles: 4, headacheIn: [0, 2])
        let p = SymptomForecast.predictions(engine: e, logs: l, on: e.today.adding(2))
        XCTAssertEqual(p.first?.name, "Головная боль")
        XCTAssertEqual(p.first?.hits, 2)
        XCTAssertEqual(p.first?.total, 3)
    }

    func testNoPatternOneOfThree() {
        let (e, l) = build(cycles: 4, headacheIn: [1])
        XCTAssertTrue(SymptomForecast.predictions(engine: e, logs: l, on: e.today.adding(2)).isEmpty)
    }

    func testEmptyWithLessThanTwoCycles() {
        let (e, l) = build(cycles: 2, headacheIn: [0])   // один завершённый цикл
        XCTAssertTrue(SymptomForecast.predictions(engine: e, logs: l, on: e.today.adding(2)).isEmpty)
        XCTAssertTrue(SymptomForecast.upcoming(engine: e, logs: l).isEmpty)
    }

    func testUpcomingFindsTomorrowWindow() {
        let (e, l) = build(cycles: 4, headacheIn: [0, 1, 2])
        XCTAssertEqual(SymptomForecast.upcoming(engine: e, logs: l, horizon: 3).first?.item.name, "Головная боль")
    }
}
