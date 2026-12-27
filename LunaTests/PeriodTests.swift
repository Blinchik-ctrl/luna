import XCTest
@testable import Luna

final class PeriodTests: XCTestCase {
    let d0 = Cal.date(2026, 1, 1)

    /// Месячные по `len` дней от каждого смещения; последние - `lastLen`.
    func logs(_ starts: [Int], len: Int = 5, lastLen: Int? = nil, no: [Int] = []) -> [String: DayLog] {
        var out: [String: DayLog] = [:]
        for (n, s) in starts.enumerated() {
            for i in 0..<(n == starts.count - 1 ? lastLen ?? len : len) { out[d0.adding(s + i).key, default: DayLog()].flow = .medium }
        }
        for n in no { out[d0.adding(n).key, default: DayLog()].noFlow = true }
        return out
    }
    func engine(_ l: [String: DayLog], _ today: Int) -> CycleEngine { CycleEngine(logs: l, profile: Profile(), today: d0.adding(today)) }

    func testForecastToEndOfPeriod() {
        let e = engine(logs([0, 28, 56], lastLen: 2), 57)        // второй день
        XCTAssertEqual(e.periodNow, PeriodNow(day: 2, total: 5, end: d0.adding(60), logged: true))
        XCTAssertEqual(e.periodNow?.left, 3)
        XCTAssertFalse(e.isPredictedPeriod(d0.adding(57)))
        XCTAssertTrue(e.isPredictedPeriod(d0.adding(58)))
        XCTAssertTrue(e.isPredictedPeriod(d0.adding(60)))
        XCTAssertFalse(e.isPredictedPeriod(d0.adding(61)))
        XCTAssertEqual(e.phase(on: d0.adding(60)), .menstrual)
    }

    func testExplicitNoEndsPeriod() {
        let e = engine(logs([0, 28, 56], lastLen: 3, no: [59]), 59)
        XCTAssertNil(e.periodNow); XCTAssertNil(e.periodAsk)
        XCTAssertFalse(e.isPredictedPeriod(d0.adding(60)))
        XCTAssertEqual(e.phase(on: d0.adding(60)), .follicular)
    }

    func testOldShortPeriodIsNotStretched() {
        let e = engine(logs([0, 28, 56], lastLen: 3), 70)        // давно закончились, хотя «нет» не отвечали
        XCTAssertEqual(e.cycles.last { !$0.predicted }?.periodDays, 3)
        XCTAssertFalse(e.isPredictedPeriod(d0.adding(59)))
    }

    func testAsk() {
        XCTAssertEqual(engine(logs([0, 28, 56], lastLen: 1), 58).periodAsk, .ongoing)
        XCTAssertNil(engine(logs([0, 28, 56], lastLen: 3), 58).periodAsk)       // сегодня уже отмечено
        XCTAssertEqual(engine(logs([0, 28, 56]), 61).periodAsk, .ongoing)       // вчера ещё шли, день 6
        XCTAssertNil(engine(logs([0, 28, 56]), 70).periodAsk)
        XCTAssertEqual(engine(logs([0, 28, 56]), 82).periodAsk, .started)
        XCTAssertEqual(engine(logs([0, 28, 56]), 90).periodAsk, .started)
        XCTAssertNil(engine(logs([0, 28, 56], no: [90]), 90).periodAsk)
    }

    func testExpectedDayStaysInCurrentCycle() {
        let e = engine(logs([0, 28, 56]), 84), s = e.status()
        XCTAssertEqual(s?.cycleDay, 29); XCTAssertEqual(s?.daysToPeriod, 0); XCTAssertEqual(s?.delay, 0)
        XCTAssertNil(s?.daysToOvulation); XCTAssertEqual(s?.phase, .luteal)
        XCTAssertTrue(e.isPredictedPeriod(d0.adding(84)))
    }

    func testFutureMarksIgnored() {
        var l = logs([0, 28, 56]); l[d0.adding(75).key] = { var x = DayLog(); x.flow = .heavy; return x }()
        XCTAssertEqual(engine(l, 65).starts.count, 3)
    }

    func testPartnerWithHiddenFertilityStillSeesLuteal() {
        let l = logs([0, 28, 56], lastLen: 2), e = engine(l, 57)
        var share = ShareConfig(); share.showFertility = false
        let p = CycleEngine(snapshot: .build(engine: e, logs: l, share: share, profile: Profile()), today: d0.adding(80))
        XCTAssertEqual(p.phase(on: d0.adding(80)), .luteal)
        XCTAssertNil(p.cycles.first?.ovulation)
        let now = CycleEngine(snapshot: .build(engine: e, logs: l, share: share, profile: Profile()), today: d0.adding(57))
        XCTAssertEqual(now.periodNow?.left, 3)
    }

    // MARK: Уведомления

    func testNotificationPlan() {
        var r = Reminders(); r.periodCheck = true
        let l = logs([0, 28, 56], lastLen: 2)
        let noon = d0.adding(57).addingTimeInterval(12 * 3600)
        let p = Notifier.plan(engine: engine(l, 57), reminders: r, logs: l, now: noon)
        XCTAssertEqual(p.filter { $0.category == Notifier.askOngoing }.map(\.id), (58...62).map { "ongoing-\(d0.adding($0).key)" })
        XCTAssertEqual(p.first { $0.category == Notifier.askStart }?.at, d0.adding(84).addingTimeInterval(20 * 3600))
        r = Reminders(periodCheck: true, periodSoon: true, fertile: true, pill: true, daily: true)
        let all = Notifier.plan(engine: engine(l, 57), reminders: r, logs: l, now: noon)
        XCTAssertLessThanOrEqual(all.count, 64); XCTAssertTrue(all.contains { $0.daily })
        XCTAssertEqual(Set(all.map(\.id)).count, all.count)
        XCTAssertTrue(all.allSatisfy { $0.daily || $0.at > noon })
        XCTAssertTrue(Notifier.plan(engine: engine(l, 57), reminders: Reminders(), logs: l, now: noon).isEmpty)
    }

    // MARK: Вопросы дня

    func testQuestions() {
        let l = logs([0, 28, 56], lastLen: 1), e = engine(l, 58)
        let q = DailyQuestions.today(engine: e, logs: l, reminders: Reminders(), askReminders: true)
        XCTAssertEqual(q.first?.kind, .period(.ongoing)); XCTAssertEqual(q[1].kind, .reminders)
        XCTAssertEqual(q.count, DailyQuestions.perDay); XCTAssertEqual(Set(q.map(\.id)).count, q.count)
        var l2 = l; l2[d0.adding(58).key, default: DayLog()].answers = ["a": true, "b": false, "c": true, "d": true, "e": false]
        XCTAssertTrue(DailyQuestions.today(engine: e, logs: l2, reminders: Reminders(), askReminders: true).isEmpty)
        XCTAssertTrue(DailyQuestions.today(engine: engine([:], 0), logs: [:], reminders: Reminders(), askReminders: true).isEmpty)
    }

    func testAssistantWindow() {
        let big = (0..<20).map { ChatMessage(role: $0 % 2 == 0 ? .user : .assistant, text: String(repeating: "я", count: 4000)) }
        XCTAssertEqual(AssistantClient.window(big).count, 5)
        XCTAssertEqual(AssistantClient.window(big).last, big.last)
        XCTAssertEqual(AssistantClient.window([big[0]], maxBytes: 10).count, 1)
    }

    func testCodeFromWholeMessage() {
        XCTAssertEqual(SyncCrypto.extract("Код для «Луны»: ABCD-EFGH-JKLM-NPQR"), "ABCDEFGHJKLMNPQR")
        XCTAssertEqual(SyncCrypto.extract("abcd efgh"), "ABCDEFGH")
    }

    func testOralIsNotRisky() {
        var e = SexEntry(); e.protection = .none; e.type = .oral
        var l = DayLog(); l.sex = [e]
        XCTAssertFalse(l.hasUnprotectedSex)
        l.sex[0].type = .vaginal; XCTAssertTrue(l.hasUnprotectedSex)
    }
}

@MainActor
final class StoreTests: XCTestCase {
    private func tmp() -> URL {
        // на заблокированном Mac защищённые файлы системного диска не читаются: scripts/test.sh даёт папку на внешнем
        let base = ProcessInfo.processInfo.environment["LUNA_TEST_TMP"].map { URL(fileURLWithPath: $0) } ?? FileManager.default.temporaryDirectory
        let d = base.appendingPathComponent("luna-\(UUID().uuidString)")
        try! FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d.appendingPathComponent("luna.json")
    }

    /// Файл прошлой версии (без новых полей) обязан открыться со всеми записями.
    func testOldFileKeepsRecords() throws {
        let url = tmp(), k = Date().adding(-3).key
        let old = #"{"profile":{"goal":"track","cycleLength":28,"periodLength":5,"mode":"owner","onboarded":true,"name":""},"logs":{"\#(k)":{"flow":3,"symptoms":["Акне"],"moods":[],"sex":[],"lh":"none","preg":"none","water":2,"pills":[],"note":"важное"}},"share":{"enabled":false,"showFertility":true,"showMood":false,"showSex":false,"ownerName":""},"reminders":{"periodSoon":true,"fertile":false,"pill":false,"pillMinutes":540,"daily":false,"dailyMinutes":1260},"lockEnabled":true}"#
        try Data(old.utf8).write(to: url)
        let s = Store(fileURL: url)
        XCTAssertEqual(s.logs[k]?.note, "важное"); XCTAssertEqual(s.logs[k]?.flow, .medium)
        XCTAssertTrue(s.reminders.periodSoon); XCTAssertFalse(s.reminders.periodCheck); XCTAssertTrue(s.lockEnabled)
        s.flush()
        XCTAssertEqual(Store(fileURL: url).logs[k]?.note, "важное")
    }

    func testBrokenFileIsKept() throws {
        let url = tmp(); try Data("{oops".utf8).write(to: url)
        let s = Store(fileURL: url); s.flush()
        XCTAssertEqual(try String(contentsOf: url.deletingPathExtension().appendingPathExtension("broken.json"), encoding: .utf8), "{oops")
    }

    func testUnreadableFileIsNotOverwritten() throws {
        let url = tmp(); try Data("secret".utf8).write(to: url)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: url.path)
        let s = Store(fileURL: url)
        XCTAssertTrue(s.blocked)
        s.update(Date()) { $0.water = 3 }; s.flush()
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "secret")
    }

    private func store(daysAgo: [Int] = []) -> Store {
        let s = Store(fileURL: tmp()); s.profile.onboarded = true
        for d in daysAgo { s.update(s.today.adding(-d)) { $0.flow = .medium } }
        return s
    }
    private func flow(_ s: Store, _ ago: Int) -> Bool { s.log(for: s.today.adding(-ago)).hasFlow }

    func testStartAndUndo() {
        let s = store()
        s.startPeriod(on: s.today.adding(-2))
        XCTAssertEqual([0, 1, 2, 3].map { flow(s, $0) }, [true, true, true, false])
        s.undo(s.toast!)
        XCTAssertTrue(s.logs.isEmpty); XCTAssertNil(s.toast)
    }

    func testStartInPastFillsUsualLength() {
        let s = store(); s.togglePeriod(s.today.adding(-20))
        XCTAssertEqual(s.logs.count, 5); XCTAssertTrue(flow(s, 16)); XCTAssertFalse(flow(s, 15))
        s.togglePeriod(s.today.adding(-15)); XCTAssertEqual(s.logs.values.filter(\.hasFlow).count, 6)      // продлили соседний день
        s.togglePeriod(s.today.adding(-15)); XCTAssertEqual(s.logs.values.filter(\.hasFlow).count, 5)
        s.togglePeriod(s.today.adding(1)); XCTAssertEqual(s.logs.values.filter(\.hasFlow).count, 5)       // будущее не отмечается
    }

    func testAnswerFillsSkippedDays() {
        let yes = store(daysAgo: [3]); yes.answerPeriod(.ongoing, true)
        XCTAssertEqual([0, 1, 2, 3].map { flow(yes, $0) }, [true, true, true, true])
        let no = store(daysAgo: [3]); no.answerPeriod(.ongoing, false)
        XCTAssertEqual([0, 1, 2, 3].map { flow(no, $0) }, [false, true, true, true])
        XCTAssertNil(no.engine.periodNow); XCTAssertNil(no.engine.periodAsk)
    }

    func testQuestionAnswers() {
        let s = store(daysAgo: [12])
        s.answer(DayQuestion(id: "s:Акне", text: "", hint: "", icon: "", kind: .symptom("Акне")), true)
        s.answer(DayQuestion(id: "s:Вздутие", text: "", hint: "", icon: "", kind: .symptom("Вздутие")), false)
        let l = s.log(for: s.today)
        XCTAssertEqual(l.symptoms, ["Акне"]); XCTAssertEqual(l.answers, ["s:Акне": true, "s:Вздутие": false])
        s.answer(DayQuestion(id: "reminders", text: "", hint: "", icon: "", kind: .reminders), true)
        XCTAssertTrue(s.reminders.periodCheck)
    }

    func testOnlyNegativeAnswersAreNotNotes() {
        var l = DayLog(); l.noFlow = true; l.answers = ["sex": false]
        XCTAssertFalse(l.hasNotes); XCTAssertFalse(l.isEmpty)
    }

    func testEditorSetsAndRemoves() {
        let s = store(daysAgo: [10, 9, 8]); s.update(s.today.adding(-9)) { $0.note = "x" }
        s.setPeriodDays([s.today.adding(-10).key, s.today.adding(-1).key])
        XCTAssertEqual([10, 9, 8, 1].map { flow(s, $0) }, [true, false, false, true])
        XCTAssertEqual(s.log(for: s.today.adding(-9)).note, "x")
        s.flush()
    }

    func testRandomJSONIsNotABackup() { XCTAssertNil(try? JSONDecoder().decode(Backup.self, from: Data("{\"a\":1}".utf8))) }
}
