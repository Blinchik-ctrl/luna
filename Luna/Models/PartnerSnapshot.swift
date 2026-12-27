import Foundation

struct SnapCycle: Codable, Equatable {
    var start: String
    var end: String
    var periodDays: Int
    var ovulation: String?
    var confirmed: Bool
    var fertileStart: String?
    var fertileEnd: String?
    var predicted: Bool
    var imprecise: Bool
}

struct SnapSex: Codable, Equatable {
    var time: Date
    var protection: Protection
    var type: SexType
}

struct SnapDay: Codable, Equatable {
    var date: String
    var moods: [String] = []
    var symptoms: [String] = []
    var sex: [SnapSex] = []
}

/// Что видит партнёр. Шифруется кодом приглашения.
struct PartnerSnapshot: Codable, Equatable {
    var version = 1
    var updated = Date()
    var ownerName: String? = nil
    var cycleLength = 28
    var periodLength = 5
    var phase: String? = nil
    var cycleDay: Int? = nil
    var cycles: [SnapCycle] = []
    var periodDays: [String] = []
    var showFertility = true
    var showMood = false
    var showSex = false
    var days: [SnapDay] = []
}

extension PartnerSnapshot {
    static func build(engine e: CycleEngine, logs: [String: DayLog], share: ShareConfig, profile: Profile) -> PartnerSnapshot {
        let today = e.today
        let all = e.cycles
        // 3 цикла назад, текущий и все прогнозы
        let curIdx = all.lastIndex { !$0.predicted } ?? 0
        let slice = all.enumerated().filter { $0.offset >= curIdx - 3 }.map { $0.element }
        var s = PartnerSnapshot()
        s.ownerName = share.ownerName.isEmpty ? nil : share.ownerName
        s.cycleLength = e.predictedLength
        s.periodLength = e.periodLength
        s.phase = e.phase(on: today)?.rawValue
        s.cycleDay = e.status()?.cycleDay
        s.showFertility = share.showFertility
        s.showMood = share.showMood
        s.showSex = share.showSex
        s.cycles = slice.map { c in
            SnapCycle(start: c.start.key, end: c.end.key, periodDays: c.periodDays,
                      ovulation: share.showFertility ? c.ovulation?.key : nil, confirmed: c.confirmed,
                      fertileStart: share.showFertility ? c.fertileStart?.key : nil,
                      fertileEnd: share.showFertility ? c.fertileEnd?.key : nil,
                      predicted: c.predicted, imprecise: c.imprecise)
        }
        let first = slice.first?.start ?? today
        s.periodDays = e.periodDaySet.filter { $0 >= first }.map(\.key).sorted()
        let moodFrom = today.adding(-14), sexFrom = today.adding(-364)
        for (k, l) in logs {
            guard let d = k.asDay, d >= sexFrom, d <= today else { continue }
            var sd = SnapDay(date: k)
            if share.showMood, d >= moodFrom { sd.moods = l.moods; sd.symptoms = l.symptoms }
            if share.showSex { sd.sex = l.sex.filter { $0.type != .masturbation }.map { SnapSex(time: $0.time, protection: $0.protection, type: $0.type) } }
            if !sd.moods.isEmpty || !sd.symptoms.isEmpty || !sd.sex.isEmpty { s.days.append(sd) }
        }
        s.days.sort { $0.date < $1.date }
        return s
    }

    /// Синтетические логи для календаря партнёра (только чтение).
    func syntheticLogs() -> [String: DayLog] {
        var out: [String: DayLog] = [:]
        for k in periodDays { out[k, default: DayLog()].flow = .medium }
        for d in days {
            var l = out[d.date] ?? DayLog()
            l.moods = d.moods; l.symptoms = d.symptoms
            l.sex = d.sex.map { SexEntry(time: $0.time, protection: $0.protection, type: $0.type) }
            out[d.date] = l
        }
        return out
    }
}
