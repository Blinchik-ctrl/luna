import Foundation

extension Catalog {
    /// Иконка настроения или симптома: одна на всё приложение.
    static func icon(_ name: String) -> String { moodIcons[name] ?? symptomIcons[name] ?? "circle.dotted" }

    private static let moodIcons: [String: String] = ["Радостное": "face.smiling", "Энергичное": "bolt.fill", "Спокойное": "leaf", "Довольное": "hand.thumbsup", "Нейтральное": "minus.circle", "Усталое": "moon.zzz", "Апатичное": "cloud", "Грустное": "cloud.rain", "Плаксивое": "drop", "Тревожное": "waveform.path.ecg", "Раздражённое": "flame", "Злое": "exclamationmark.triangle", "Перепады": "arrow.up.arrow.down", "Стресс": "brain.head.profile", "Чувствительность": "hand.raised"]
    private static let symptomIcons: [String: String] = ["Спазмы внизу живота": "bolt.heart", "Боль в пояснице": "figure.stand", "Головная боль": "brain", "Мигрень": "cloud.bolt", "Боль в груди": "heart", "Боль в суставах": "figure.walk", "Боль в мышцах": "dumbbell", "Вздутие": "wind", "Тошнота": "exclamationmark.circle", "Запор": "minus.circle", "Диарея": "drop", "Тяга к сладкому": "birthday.cake", "Тяга к солёному": "fork.knife", "Повышенный аппетит": "fork.knife", "Акне": "circle.dotted", "Жирная кожа": "drop.fill", "Слабость": "battery.25", "Головокружение": "tornado", "Бессонница": "moon.zzz", "Сонливость": "zzz", "Озноб": "snowflake", "Жар": "thermometer.sun", "Отёки": "drop.triangle", "Боль при овуляции": "smallcircle.filled.circle", "Боль при сексе": "bolt.heart.fill", "Зуд": "hand.raised", "Нет симптомов": "checkmark.circle"]

    /// Симптомы по группам: искать среди 27 подряд долго.
    static let symptomGroups: [(String, [String])] = [
        ("Боль", ["Спазмы внизу живота", "Боль в пояснице", "Головная боль", "Мигрень", "Боль в груди", "Боль в суставах", "Боль в мышцах", "Боль при овуляции", "Боль при сексе"]),
        ("Живот и аппетит", ["Вздутие", "Тошнота", "Запор", "Диарея", "Тяга к сладкому", "Тяга к солёному", "Повышенный аппетит"]),
        ("Силы и сон", ["Слабость", "Сонливость", "Бессонница", "Головокружение", "Озноб", "Жар"]),
        ("Кожа и тело", ["Акне", "Жирная кожа", "Отёки", "Зуд"])]
}
