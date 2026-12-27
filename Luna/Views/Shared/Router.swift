import SwiftUI
import Observation

/// Одно место для вкладок и листов: до любой отметки одно-два касания с любого экрана.
@MainActor @Observable
final class Router {
    enum Sheet: Identifiable, Equatable {
        case day(Date, LogSection?), sex(Date), period, settings, assistant
        var id: String {
            switch self {
            case .day(let d, let s): return "day-\(d.key)-\(s?.rawValue ?? "")"
            case .sex(let d): return "sex-\(d.key)"
            case .period: return "period"
            case .settings: return "settings"
            case .assistant: return "assistant"
            }
        }
    }
    enum Tab { static let today = 0, calendar = 1, insights = 2, more = 3, tips = 4, log = 9 }

    var tab = Tab.today
    var sheet: Sheet?
    var calendarDay: Date?

    func showInCalendar(_ d: Date) { calendarDay = d; tab = Tab.calendar }
}

/// Разделы листа дня: лента сверху прокручивает прямо к нужному.
enum LogSection: String, CaseIterable, Identifiable {
    case period, sex, mood, symptoms, discharge, tests, body, pills, note
    var id: String { rawValue }
    var title: String {
        switch self {
        case .period: return "Месячные"
        case .sex: return "Близость"
        case .mood: return "Настроение"
        case .symptoms: return "Симптомы"
        case .discharge: return "Выделения"
        case .tests: return "Тесты"
        case .body: return "Тело"
        case .pills: return "Лекарства"
        case .note: return "Заметка"
        }
    }
    var icon: String {
        switch self {
        case .period: return "drop.fill"
        case .sex: return "heart.fill"
        case .mood: return "face.smiling"
        case .symptoms: return "bandage.fill"
        case .discharge: return "drop.halffull"
        case .tests: return "testtube.2"
        case .body: return "thermometer.medium"
        case .pills: return "pills.fill"
        case .note: return "note.text"
        }
    }
    var color: Color {
        switch self {
        case .period, .sex: return Theme.coral
        case .mood, .pills: return Theme.violet
        case .symptoms: return Theme.peach
        case .discharge, .body: return Theme.teal
        case .tests, .note: return Theme.lavender
        }
    }
    func filled(_ l: DayLog) -> Bool {
        switch self {
        case .period: return l.flow != .none || l.noFlow
        case .sex: return !l.sex.isEmpty || l.libido != nil
        case .mood: return !l.moods.isEmpty
        case .symptoms: return !l.symptoms.isEmpty
        case .discharge: return l.discharge != nil
        case .tests: return l.lh != .none || l.preg != .none
        case .body: return l.bbt != nil || l.weight != nil || l.water > 0 || l.sleep != nil
        case .pills: return !l.pills.isEmpty
        case .note: return !l.note.isEmpty
        }
    }
}
