import Foundation

enum Goal: String, Codable, CaseIterable, Identifiable {
    case track, conceive, avoid
    var id: String { rawValue }
    var title: String {
        switch self {
        case .track: return "Отслеживание цикла"
        case .conceive: return "Хочу забеременеть"
        case .avoid: return "Избегаю беременности"
        }
    }
    var icon: String {
        switch self {
        case .track: return "calendar"
        case .conceive: return "heart.circle"
        case .avoid: return "shield"
        }
    }
}

enum AppMode: String, Codable { case owner, partner }

struct Profile: Codable, Equatable {
    var goal: Goal = .track
    var cycleLength: Int = 28
    var periodLength: Int = 5
    var birthYear: Int? = nil
    var mode: AppMode = .owner
    var onboarded: Bool = false
    var name: String = ""

    /// Подростки: порог длины цикла 45 вместо 35.
    var isTeen: Bool {
        guard let y = birthYear else { return false }
        return Cal.cal.component(.year, from: Date()) - y < 18
    }
}

enum Flow: Int, Codable, CaseIterable, Identifiable {
    case none = 0, spotting, light, medium, heavy
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .none: return "Нет"
        case .spotting: return "Мажущие"
        case .light: return "Скудные"
        case .medium: return "Средние"
        case .heavy: return "Обильные"
        }
    }
}

enum Protection: String, Codable, CaseIterable, Identifiable {
    case condom, none, withdrawal, other
    var id: String { rawValue }
    var title: String {
        switch self {
        case .condom: return "Презерватив"
        case .none: return "Без защиты"
        case .withdrawal: return "Прерванный"
        case .other: return "Другое"
        }
    }
    var isProtected: Bool { self == .condom }
}

/// Терпимое чтение JSON: новое или испорченное поле не должно стирать всю историю.
extension KeyedDecodingContainer {
    func val<T: Decodable>(_ k: Key, _ d: T) -> T { (try? decodeIfPresent(T.self, forKey: k)) ?? d }
    func opt<T: Decodable>(_ k: Key) -> T? { try? decodeIfPresent(T.self, forKey: k) }
}

enum SexType: String, Codable, CaseIterable, Identifiable {
    case vaginal, oral, other, masturbation
    var id: String { rawValue }
    var title: String {
        switch self {
        case .vaginal: return "Вагинальный"
        case .oral: return "Оральный"
        case .other: return "Другое"
        case .masturbation: return "Мастурбация"
        }
    }
}

struct SexEntry: Codable, Identifiable, Equatable {
    var id = UUID()
    var time = Date()
    var protection: Protection = .condom
    var type: SexType = .vaginal
    var orgasm = false
    var bleeding = false
    var note = ""

    /// Новая запись за день `date`: время текущее, дата от дня (раньше запись за прошлое получала сегодняшнюю дату).
    static func new(on date: Date, solo: Bool = false) -> SexEntry {
        let c = Cal.cal.dateComponents([.hour, .minute], from: Date())
        var e = SexEntry()
        e.time = Cal.cal.date(bySettingHour: c.hour ?? 12, minute: c.minute ?? 0, second: 0, of: date) ?? date
        if solo { e.type = .masturbation; e.protection = .none }
        return e
    }
    /// Возможна беременность: оральный секс и мастурбация не считаются.
    var isRisky: Bool { (type == .vaginal || type == .other) && !protection.isProtected }
}

enum Libido: String, Codable, CaseIterable, Identifiable {
    case low, normal, high
    var id: String { rawValue }
    var title: String {
        switch self { case .low: return "Низкое"; case .normal: return "Обычное"; case .high: return "Высокое" }
    }
}

enum LHTest: String, Codable, CaseIterable, Identifiable {
    case none, negative, positive, peak
    var id: String { rawValue }
    var title: String {
        switch self {
        case .none: return "Не делала"
        case .negative: return "Отрицательный"
        case .positive: return "Положительный"
        case .peak: return "Пик"
        }
    }
    var isPositive: Bool { self == .positive || self == .peak }
}

enum PregTest: String, Codable, CaseIterable, Identifiable {
    case none, negative, positive, faint
    var id: String { rawValue }
    var title: String {
        switch self {
        case .none: return "Не делала"
        case .negative: return "Отрицательный"
        case .positive: return "Положительный"
        case .faint: return "Слабая полоска"
        }
    }
}

enum Discharge: String, Codable, CaseIterable, Identifiable {
    case dry, sticky, creamy, watery, eggWhite, unusual
    var id: String { rawValue }
    var title: String {
        switch self {
        case .dry: return "Сухо"
        case .sticky: return "Липкие"
        case .creamy: return "Кремообразные"
        case .watery: return "Водянистые"
        case .eggWhite: return "Как яичный белок"
        case .unusual: return "Необычные"
        }
    }
}

struct DayLog: Codable, Equatable {
    var flow: Flow = .none
    var symptoms: [String] = []
    var moods: [String] = []
    var discharge: Discharge? = nil
    var sex: [SexEntry] = []
    var libido: Libido? = nil
    var bbt: Double? = nil
    var lh: LHTest = .none
    var preg: PregTest = .none
    var weight: Double? = nil
    var water: Int = 0
    var sleep: Double? = nil
    var pills: [String] = []
    var note: String = ""
    var noFlow = false                    // явный ответ «месячных нет»: по нему понятно, что они закончились
    var answers: [String: Bool] = [:]     // ответы на вопросы дня, чтобы не спрашивать дважды

    var isEmpty: Bool { self == DayLog() }
    var hasFlow: Bool { flow.rawValue >= Flow.light.rawValue }
    /// Есть что показать человеку: служебные ответы «нет» не считаются записью.
    var hasNotes: Bool { var c = self; c.noFlow = false; c.answers = [:]; return !c.isEmpty }
    var masturbationCount: Int { sex.filter { $0.type == .masturbation }.count }
    var partnerSex: [SexEntry] { sex.filter { $0.type != .masturbation } }
    var hasUnprotectedSex: Bool { sex.contains(where: \.isRisky) }
    var hasProtectedSex: Bool { !partnerSex.isEmpty && !hasUnprotectedSex }
}

enum Catalog {
    static let moods = ["Радостное", "Энергичное", "Спокойное", "Довольное", "Нейтральное", "Усталое", "Апатичное", "Грустное", "Плаксивое", "Тревожное", "Раздражённое", "Злое", "Перепады", "Стресс", "Чувствительность"]
    static let symptoms = ["Спазмы внизу живота", "Боль в пояснице", "Головная боль", "Мигрень", "Боль в груди", "Боль в суставах", "Боль в мышцах", "Вздутие", "Тошнота", "Запор", "Диарея", "Тяга к сладкому", "Тяга к солёному", "Повышенный аппетит", "Акне", "Жирная кожа", "Слабость", "Головокружение", "Бессонница", "Сонливость", "Озноб", "Жар", "Отёки", "Боль при овуляции", "Боль при сексе", "Зуд", "Нет симптомов"]
    static let pills = ["Контрацептив", "Обезболивающее", "Железо", "Фолиевая кислота", "Витамин D", "Магний", "Омега-3", "Антибиотик", "Антигистаминное", "Гормональная терапия"]
}

struct ShareConfig: Codable, Equatable {
    var enabled = false
    var showFertility = true
    var showMood = false
    var showSex = false
    var ownerName = ""
}

struct Reminders: Codable, Equatable {
    var periodCheck = false               // «Месячные начались?» и «Ещё идут?» с ответом да/нет
    var periodCheckMinutes = 20 * 60
    var periodSoon = false
    var fertile = false
    var pill = false
    var pillMinutes = 9 * 60
    var daily = false
    var dailyMinutes = 21 * 60
    var anyOn: Bool { periodCheck || periodSoon || fertile || pill || daily }
}

/// Всё, что лежит в JSON-файле.
struct AppData: Codable {
    var profile = Profile()
    var logs: [String: DayLog] = [:]
    var share = ShareConfig()
    var reminders = Reminders()
    var lockEnabled = false
    var snapshot: PartnerSnapshot? = nil
}

/// Резервная копия: без ключей и состояния синхронизации.
struct Backup: Codable {
    var version = 1
    var profile: Profile
    var logs: [String: DayLog]
    var reminders: Reminders
}

// MARK: Чтение с запасом на будущее: отсутствующее поле получает значение по умолчанию.

extension Profile {
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        self.init()
        goal = c.val(.goal, goal); cycleLength = c.val(.cycleLength, cycleLength); periodLength = c.val(.periodLength, periodLength)
        birthYear = c.opt(.birthYear); mode = c.val(.mode, mode); onboarded = c.val(.onboarded, onboarded); name = c.val(.name, name)
    }
}

extension SexEntry {
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        self.init()
        id = c.val(.id, id); time = c.val(.time, time); protection = c.val(.protection, protection); type = c.val(.type, type)
        orgasm = c.val(.orgasm, orgasm); bleeding = c.val(.bleeding, bleeding); note = c.val(.note, note)
    }
}

extension DayLog {
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        self.init()
        flow = c.val(.flow, flow); symptoms = c.val(.symptoms, symptoms); moods = c.val(.moods, moods); discharge = c.opt(.discharge)
        sex = c.val(.sex, sex); libido = c.opt(.libido); bbt = c.opt(.bbt); lh = c.val(.lh, lh); preg = c.val(.preg, preg)
        weight = c.opt(.weight); water = c.val(.water, water); sleep = c.opt(.sleep); pills = c.val(.pills, pills); note = c.val(.note, note)
        noFlow = c.val(.noFlow, noFlow); answers = c.val(.answers, answers)
    }
}

extension ShareConfig {
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        self.init()
        enabled = c.val(.enabled, enabled); showFertility = c.val(.showFertility, showFertility); showMood = c.val(.showMood, showMood)
        showSex = c.val(.showSex, showSex); ownerName = c.val(.ownerName, ownerName)
    }
}

extension Reminders {
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        self.init()
        periodCheck = c.val(.periodCheck, periodCheck); periodCheckMinutes = c.val(.periodCheckMinutes, periodCheckMinutes)
        periodSoon = c.val(.periodSoon, periodSoon); fertile = c.val(.fertile, fertile)
        pill = c.val(.pill, pill); pillMinutes = c.val(.pillMinutes, pillMinutes)
        daily = c.val(.daily, daily); dailyMinutes = c.val(.dailyMinutes, dailyMinutes)
    }
}

extension AppData {
    /// Записи читаем строго: если они не разбираются, файл считается повреждённым и откладывается в копию, а не затирается.
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        self.init()
        profile = try c.decode(Profile.self, forKey: .profile)
        logs = try c.decode([String: DayLog].self, forKey: .logs)
        share = c.val(.share, share); reminders = c.val(.reminders, reminders); lockEnabled = c.val(.lockEnabled, lockEnabled); snapshot = c.opt(.snapshot)
    }
}
