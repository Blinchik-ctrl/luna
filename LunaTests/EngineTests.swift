import XCTest
@testable import Luna

final class EngineTests: XCTestCase {
    let d0 = Cal.date(2026, 1, 1)

    /// Логи с началом месячных в днях `offsets` от d0 (по 4 дня кровотечения).
    func logs(starts offsets: [Int], extra: [Int: DayLog] = [:]) -> [String: DayLog] {
        var out: [String: DayLog] = [:]
        for o in offsets { for i in 0..<4 { out[d0.adding(o + i).key] = { var l = DayLog(); l.flow = .medium; return l }() } }
        for (o, x) in extra { var l = out[d0.adding(o).key] ?? DayLog(); l.bbt = x.bbt ?? l.bbt; if x.lh != .none { l.lh = x.lh }; out[d0.adding(o).key] = l }
        return out
    }

    func engine(_ l: [String: DayLog], today: Int) -> CycleEngine {
        CycleEngine(logs: l, profile: Profile(), today: d0.adding(today))
    }

    func testForecastFromHistory() {
        let e = engine(logs(starts: [0, 28, 56, 84]), today: 90)
        XCTAssertEqual(e.lengths, [28, 28, 28])
        XCTAssertEqual(e.predictedLength, 28)
        XCTAssertEqual(e.rawNextStart, d0.adding(112))
        XCTAssertEqual(e.cycles.last { !$0.predicted }?.ovulation, d0.adding(98))
    }

    func testOutliersExcluded() {
        let f = CycleEngine.forecastLength([28, 120, 28, 10, 28], fallback: 30)
        XCTAssertEqual(f.length, 28, accuracy: 0.001)
        XCTAssertEqual(CycleEngine.forecastLength([], fallback: 31).length, 31)
    }

    func testWeightedFavorsRecent() {
        let f = CycleEngine.forecastLength([24, 24, 24, 32], fallback: 28).length
        XCTAssertGreaterThan(f, 26.5)
        XCTAssertLessThan(f, 28)
    }

    func testSpottingDoesNotStartCycle() {
        var l = logs(starts: [0])
        var sp = DayLog(); sp.flow = .spotting
        l[d0.adding(20).key] = sp
        XCTAssertEqual(engine(l, today: 25).starts.count, 1)
    }

    func testLHPositiveMovesOvulation() {
        var lh = DayLog(); lh.lh = .positive
        let e = engine(logs(starts: [0, 28, 56], extra: [70: lh]), today: 75)
        let c = e.cycles.first { !$0.predicted && $0.start == d0.adding(56) }
        XCTAssertEqual(c?.ovulation, d0.adding(71))
        XCTAssertEqual(c?.confirmed, true)
    }

    func testBBTShift() {
        var extra: [Int: DayLog] = [:]
        for i in 0..<14 { var l = DayLog(); l.bbt = i < 8 ? 36.3 : 36.6; extra[28 + i] = l }
        let e = engine(logs(starts: [0, 28, 56], extra: extra), today: 60)
        let c = e.cycles.first { $0.start == d0.adding(28) }
        XCTAssertEqual(c?.ovulation, d0.adding(35))   // подъём в день 36, овуляция накануне
        XCTAssertEqual(c?.confirmed, true)
    }

    func testFertileWindowAndChance() {
        let e = engine(logs(starts: [0, 28, 56, 84]), today: 94)
        let ovu = d0.adding(98)
        XCTAssertTrue(e.isFertile(ovu.adding(-5)))
        XCTAssertFalse(e.isFertile(ovu.adding(-6)))
        XCTAssertFalse(e.isFertile(ovu.adding(1)))
        XCTAssertEqual(e.chance(on: ovu), .high)
        XCTAssertEqual(e.chance(on: ovu.adding(-5)), .low)
    }

    func testDelayAndPhase() {
        let e = engine(logs(starts: [0, 28, 56]), today: 88)      // ожидались на 84
        let s = e.status()
        XCTAssertEqual(s?.delay, 4)
        XCTAssertEqual(s?.phase, .luteal)
        XCTAssertEqual(s?.cycleDay, 33)
    }

    func testPhases() {
        let e = engine(logs(starts: [0, 28, 56]), today: 56 + 11)
        XCTAssertEqual(e.phase(on: d0.adding(56)), .menstrual)
        XCTAssertEqual(e.phase(on: d0.adding(56 + 8)), .follicular)
        XCTAssertEqual(e.phase(on: d0.adding(56 + 14)), .ovulatory)
        XCTAssertEqual(e.phase(on: d0.adding(56 + 20)), .luteal)
        XCTAssertEqual(e.status()?.daysToPeriod, 28 - 11)
    }

    func testImpreciseWidensWindow() {
        let e = engine(logs(starts: [0, 21, 56, 77, 112, 133]), today: 140)
        XCTAssertTrue(e.imprecise)
        let c = e.cycles.last { $0.predicted }!
        XCTAssertGreaterThan(c.fertileStart!.days(to: c.fertileEnd!) + 1, 6)
    }

    func testEmptyData() {
        let e = engine([:], today: 0)
        XCTAssertNil(e.status())
        XCTAssertTrue(e.healthCards(logs: [:], profile: Profile()).isEmpty)
    }

    func testHealthCards() {
        let e = engine(logs(starts: [0, 50, 100]), today: 110)
        XCTAssertTrue(e.healthCards(logs: [:], profile: Profile()).contains { $0.id == "len" })
    }

    func testSnapshotRoundTrip() throws {
        let l = logs(starts: [0, 28, 56])
        let e = engine(l, today: 60)
        var share = ShareConfig(); share.showFertility = true
        let snap = PartnerSnapshot.build(engine: e, logs: l, share: share, profile: Profile())
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        let back = try dec.decode(PartnerSnapshot.self, from: try enc.encode(snap))
        XCTAssertEqual(back.cycles, snap.cycles)
        let pe = CycleEngine(snapshot: snap, today: d0.adding(60))
        XCTAssertEqual(pe.status()?.cycleDay, e.status()?.cycleDay)
    }

    func testMasturbationIsNotSex() {
        var l = DayLog(); var e = SexEntry(); e.type = .masturbation; e.protection = .none
        l.sex = [e]
        XCTAssertFalse(l.hasUnprotectedSex); XCTAssertFalse(l.hasProtectedSex); XCTAssertEqual(l.masturbationCount, 1)
    }
}
