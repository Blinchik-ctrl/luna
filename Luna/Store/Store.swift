import Foundation
import Observation

@MainActor @Observable
final class Store {
    var profile = Profile() { didSet { if profile != oldValue { commit() } } }
    private(set) var logs: [String: DayLog] = [:]
    var share = ShareConfig() { didSet { if share != oldValue { commit() } } }
    var reminders = Reminders() { didSet { if reminders != oldValue { commit() } } }
    var lockEnabled = false { didSet { if lockEnabled != oldValue { save() } } }
    private(set) var snapshot: PartnerSnapshot?
    private(set) var engine: CycleEngine
    var today = Date().day
    var syncStatus: String?
    var lastSync: Date?

    private let fileURL: URL
    let chat: AssistantStore
    private var syncTask: Task<Void, Never>?
    private var saveTask: Task<Void, Never>?
    private var notifyTask: Task<Void, Never>?
    private var loading = true
    /// Файл есть, но сейчас не читается (телефон заблокирован): писать нельзя, иначе затрём записи пустотой.
    private(set) var blocked = false
    nonisolated private static let io = DispatchQueue(label: "luna.store.io", qos: .utility)
    nonisolated(unsafe) private static var written: [URL: Int] = [:]   // только внутри io
    private var version = 0

    var isPartner: Bool { profile.mode == .partner }
    var ownerCode: String? { Secrets.get("ownerCode") }
    var partnerCode: String? { Secrets.get("partnerCode") }

    init(fileURL: URL? = nil) {
        let url = fileURL ?? {
            var dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            #if DEBUG
            if let p = ProcessInfo.processInfo.environment["LUNA_DATA"] { dir = URL(fileURLWithPath: p) }
            #endif
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            return dir.appendingPathComponent("luna.json")
        }()
        self.fileURL = url
        chat = AssistantStore(url: url.deletingLastPathComponent().appendingPathComponent("luna-chat.json"))
        engine = CycleEngine(logs: [:], profile: Profile(), today: Date())
        load()
    }

    private func load() {
        loading = true; defer { loading = false }
        var data = AppData()
        blocked = false
        if FileManager.default.fileExists(atPath: fileURL.path) {
            guard let raw = try? Data(contentsOf: fileURL) else { blocked = true; return }
            if let a = try? JSONDecoder().decode(AppData.self, from: raw) { data = a } else {
                // повреждённый файл не затираем: кладём рядом, его можно восстановить
                try? raw.write(to: fileURL.deletingPathExtension().appendingPathExtension("broken.json"), options: .completeFileProtectionUnlessOpen)
            }
        }
        profile = data.profile; logs = data.logs; share = data.share; reminders = data.reminders
        lockEnabled = data.lockEnabled; snapshot = data.snapshot
        rebuild()
    }

    // MARK: Расчёт и сохранение

    private func rebuild() {
        today = Date().day
        if isPartner, let s = snapshot {
            logs = s.syntheticLogs()
            engine = CycleEngine(snapshot: s, today: today)
        } else {
            engine = CycleEngine(logs: logs, profile: profile, today: today)
        }
    }

    private func commit(recalc: Bool = true) {
        guard !loading else { return }
        if recalc { rebuild() }
        save()
        if !isPartner {
            notifyTask?.cancel()
            notifyTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, let self else { return }
                Notifier.reschedule(engine: self.engine, reminders: self.reminders, logs: self.logs)
            }
            if share.enabled { scheduleSync() }
        }
    }

    /// Возврат в приложение или смена суток: новый «сегодня», свежие напоминания (ежедневные расписаны на 30 дней вперёд).
    func refreshToday() {
        if blocked { load() }
        rebuild()
        if !isPartner, !blocked { Notifier.reschedule(engine: engine, reminders: reminders, logs: logs) }
    }

    private var appData: AppData { AppData(profile: profile, logs: isPartner ? [:] : logs, share: share, reminders: reminders, lockEnabled: lockEnabled, snapshot: snapshot) }

    /// Запись с задержкой и вне главного потока: частые касания в листе дня не ждут диска.
    private func save() {
        guard !blocked, !loading else { return }
        version += 1
        let d = appData, url = fileURL, v = version
        saveTask?.cancel()
        saveTask = Task.detached(priority: .utility) {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            Store.io.async { Store.write(d, to: url, version: v) }
        }
    }

    /// Немедленная запись (уход в фон), чтобы последнее касание не потерялось.
    func flush() {
        guard !blocked else { return }
        saveTask?.cancel()
        version += 1
        let d = appData, url = fileURL, v = version
        Store.io.sync { Store.write(d, to: url, version: v) }
    }

    /// UnlessOpen: файл зашифрован, но дописать его можно и на заблокированном телефоне (с .complete запись молча терялась).
    /// Только в очереди io: старая версия не ложится поверх более новой.
    nonisolated private static func write(_ d: AppData, to url: URL, version: Int) {
        guard version >= written[url] ?? 0 else { return }
        written[url] = version
        guard let data = try? JSONEncoder().encode(d) else { return }
        try? data.write(to: url, options: [.atomic, .completeFileProtectionUnlessOpen])
    }

    // MARK: Записи дней

    func log(for d: Date) -> DayLog { logs[d.key] ?? DayLog() }

    func update(_ d: Date, _ f: (inout DayLog) -> Void) {
        guard !isPartner, !blocked else { return }
        let old = log(for: d)
        var l = old
        f(&l)
        if l.hasFlow { l.noFlow = false }
        guard l != old else { return }
        if l.isEmpty { logs.removeValue(forKey: d.key) } else { logs[d.key] = l }
        // заметка или настроение на расчёт цикла не влияют: не пересчитываем на каждую букву
        commit(recalc: l.flow != old.flow || l.noFlow != old.noFlow || l.lh != old.lh || l.bbt != old.bbt)
    }

    // MARK: Месячные

    /// Начало месячных: от `d` до сегодня, но не дольше обычной длины.
    func startPeriod(on d: Date) {
        change("Месячные отмечены") { logs in
            for i in 0..<engine.periodLength where d.adding(i) <= today { Self.mark(&logs, d.adding(i), true) }
        }
    }

    /// Ответ на «Ещё идут?». Пропущенные дни после последней отметки считаем месячными: приложение просто не открывали.
    func continuePeriod(_ goingOn: Bool) {
        guard let last = engine.lastFlow, last.days(to: today) <= 10 else { return }
        change(goingOn ? "День месячных отмечен" : "Месячные закончились") { logs in
            var d = last.adding(1)
            while d < today { Self.mark(&logs, d, true); d = d.adding(1) }
            Self.mark(&logs, today, goingOn)
        }
    }

    /// Касание дня в календаре: снять, продлить соседние или начать новые на обычную длину.
    func togglePeriod(_ d: Date) {
        guard d <= today else { return }
        if log(for: d).hasFlow { change("Отметка снята") { Self.mark(&$0, d, false) } }
        else if log(for: d.adding(-1)).hasFlow || log(for: d.adding(1)).hasFlow { change("День месячных отмечен") { Self.mark(&$0, d, true) } }
        else { startPeriod(on: d) }
    }

    /// Прогноз для ещё не сохранённых дат в редакторе.
    func preview(_ days: Set<String>) -> CycleEngine { CycleEngine(logs: Self.applying(days, to: logs), profile: profile, today: today) }

    private static func applying(_ days: Set<String>, to src: [String: DayLog]) -> [String: DayLog] {
        var logs = src
        let old = Set(src.filter { $0.value.hasFlow }.keys)
        for k in old.subtracting(days) { if let d = k.asDay { mark(&logs, d, false) } }
        for k in days.subtracting(old) { if let d = k.asDay { mark(&logs, d, true) } }
        return logs
    }

    func answerPeriod(_ ask: PeriodAsk, _ yes: Bool) {
        switch ask {
        case .ongoing: continuePeriod(yes)
        case .started: if yes { startPeriod(on: today) } else { update(today) { $0.noFlow = true } }
        }
    }

    /// Правка дат в редакторе: `days` - итоговый набор отмеченных дней.
    func setPeriodDays(_ days: Set<String>) {
        change("Даты месячных сохранены") { $0 = Self.applying(days, to: $0) }
    }

    private static func mark(_ logs: inout [String: DayLog], _ d: Date, _ on: Bool) {
        var l = logs[d.key] ?? DayLog()
        if on { if !l.hasFlow { l.flow = .medium }; l.noFlow = false } else { l.flow = .none; l.noFlow = true }
        logs[d.key] = l
    }

    /// Массовая правка с возможностью отменить.
    private func change(_ title: String, _ f: (inout [String: DayLog]) -> Void) {
        guard !isPartner, !blocked else { return }
        let before = logs
        f(&logs)
        guard logs != before else { return }
        commit()
        toast = Toast(text: title, undo: before)
    }

    struct Toast: Equatable { let id = UUID(); let text: String; let undo: [String: DayLog] }
    var toast: Toast?

    func undo(_ t: Toast) { toast = nil; replaceLogs(t.undo) }

    // MARK: Онбординг и данные

    func finishOnboarding(goal: Goal, lastPeriod: Date?, cycleLength: Int, periodLength: Int) {
        loading = true
        profile.goal = goal; profile.cycleLength = cycleLength; profile.periodLength = periodLength
        profile.mode = .owner; profile.onboarded = true
        if let s = lastPeriod {
            for i in 0..<periodLength where s.adding(i) <= Date().day {
                logs[s.adding(i).key, default: DayLog()].flow = .medium
            }
        }
        loading = false
        commit()
    }

    func deleteAll() {
        let old = (ownerCode, Secrets.get("writeToken"))
        if let c = old.0, let t = old.1 { Task { await SyncClient.delete(code: c, token: t) } }
        ["ownerCode", "writeToken", "partnerCode"].forEach(Secrets.delete)
        chat.clear()
        let fm = FileManager.default
        try? fm.removeItem(at: fileURL.deletingPathExtension().appendingPathExtension("broken.json"))
        ["Luna-backup.json", "Luna-report.pdf"].forEach { try? fm.removeItem(at: fm.temporaryDirectory.appendingPathComponent($0)) }
        toast = nil; blocked = false
        loading = true
        profile = Profile(); logs = [:]; share = ShareConfig(); reminders = Reminders(); snapshot = nil; lockEnabled = false
        loading = false
        rebuild(); save()
        Notifier.reschedule(engine: engine, reminders: Reminders())
    }

    var backup: Backup { Backup(profile: profile, logs: logs, reminders: reminders) }

    @discardableResult
    func importBackup(_ data: Data) -> Bool {
        guard let b = try? JSONDecoder().decode(Backup.self, from: data) else { return false }
        loading = true
        profile = b.profile; profile.mode = .owner; logs = b.logs; reminders = b.reminders
        loading = false
        commit()
        return true
    }

    func replaceLogs(_ new: [String: DayLog]) { logs = new; commit() }

    /// Импорт из Flo: дополняет записи, ничего не стирая.
    func importFlo(_ data: Data) -> FloImport.Result? {
        guard let r = try? FloImport.parse(data) else { return nil }
        for (k, n) in r.logs {
            var l = logs[k] ?? DayLog()
            if n.flow.rawValue > l.flow.rawValue { l.flow = n.flow }
            l.symptoms += n.symptoms.filter { !l.symptoms.contains($0) }
            l.moods += n.moods.filter { !l.moods.contains($0) }
            if l.sex.isEmpty { l.sex = n.sex }
            l.libido = l.libido ?? n.libido
            l.bbt = l.bbt ?? n.bbt
            l.weight = l.weight ?? n.weight
            if l.lh == .none { l.lh = n.lh }
            if l.preg == .none { l.preg = n.preg }
            logs[k] = l
        }
        if !profile.onboarded || profile.mode != .owner { profile.mode = .owner; profile.onboarded = true }
        commit()
        return r
    }

    // MARK: Партнёр: владелец

    func enableSharing() {
        Secrets.set("ownerCode", SyncCrypto.generateCode())
        Secrets.set("writeToken", SyncCrypto.generateToken())
        share.enabled = true
        pushNow()
    }

    func changeCode() {
        if let c = ownerCode, let t = Secrets.get("writeToken") { Task { await SyncClient.delete(code: c, token: t) } }
        Secrets.set("ownerCode", SyncCrypto.generateCode())
        Secrets.set("writeToken", SyncCrypto.generateToken())
        pushNow()
    }

    func disableSharing() {
        if let c = ownerCode, let t = Secrets.get("writeToken") { Task { await SyncClient.delete(code: c, token: t) } }
        Secrets.delete("ownerCode"); Secrets.delete("writeToken")
        syncTask?.cancel()
        share.enabled = false
    }

    func scheduleSync() {
        syncTask?.cancel()
        syncTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            await self?.push()
        }
    }

    func pushNow() { syncTask?.cancel(); syncTask = Task { [weak self] in await self?.push() } }

    private func push() async {
        guard share.enabled, let code = ownerCode, let token = Secrets.get("writeToken") else { return }
        let snap = PartnerSnapshot.build(engine: engine, logs: logs, share: share, profile: profile)
        do {
            try await SyncClient.put(code: code, token: token, snapshot: snap)
            syncStatus = nil; lastSync = Date()
        } catch { syncStatus = "Не удалось обновить" }
    }

    // MARK: Партнёр: гость

    /// Бросает SyncError; текст ошибки решает экран.
    func connectPartner(code: String) async throws {
        let s = try await SyncClient.get(code: code)
        Secrets.set("partnerCode", SyncCrypto.normalize(code))
        loading = true
        profile.mode = .partner; profile.onboarded = true
        snapshot = s
        loading = false
        syncStatus = nil; lastSync = Date()
        rebuild(); save()
    }

    func refreshPartner() async {
        guard isPartner, let code = partnerCode else { return }
        do {
            snapshot = try await SyncClient.get(code: code)
            syncStatus = nil; lastSync = Date()
            rebuild(); save()
        } catch { syncStatus = "Не удалось обновить" }
    }

    func disconnectPartner() {
        Secrets.delete("partnerCode")
        loading = true
        profile = Profile(); logs = [:]; snapshot = nil
        loading = false
        rebuild(); save()
    }
}
