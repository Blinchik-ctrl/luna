import SwiftUI
import UIKit

extension Color {
    init(light: UInt32, dark: UInt32) {
        self.init(UIColor { t in
            let h = t.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((h >> 16) & 255) / 255, green: CGFloat((h >> 8) & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: 1)
        })
    }
}

enum Theme {
    static let bg = Color(light: 0xFFF8F5, dark: 0x14111A)
    static let card = Color(light: 0xFFFFFF, dark: 0x211C29)
    static let cardAlt = Color(light: 0xFBEFEB, dark: 0x2A2433)
    static let ink = Color(light: 0x2B2230, dark: 0xF5EEF2)
    static let subtle = Color(light: 0x7C6F80, dark: 0xB3A8B8)
    static let line = Color(light: 0xEBDDD8, dark: 0x3A3243)

    static let coral = Color(light: 0xE85D75, dark: 0xFF7A90)       // месячные
    static let peach = Color(light: 0xF4A261, dark: 0xF7B27A)       // фолликулярная
    static let teal = Color(light: 0x1FA89A, dark: 0x4FD1C1)        // фертильное окно
    static let violet = Color(light: 0x7B5CD6, dark: 0xA68BFF)      // овуляция
    static let lavender = Color(light: 0x9A8FD8, dark: 0xB7ADF0)    // лютеиновая
    static let fertileBand = Color(light: 0xCBE8E3, dark: 0x234341)
    static let moon = Color(light: 0xFFF3D6, dark: 0xFFF1CC)

    static func color(_ p: Phase) -> Color {
        switch p { case .menstrual: return coral; case .follicular: return peach; case .ovulatory: return violet; case .luteal: return lavender }
    }
    static func icon(_ p: Phase) -> String {
        switch p { case .menstrual: return "drop.fill"; case .follicular: return "leaf.fill"; case .ovulatory: return "smallcircle.filled.circle"; case .luteal: return "moon.stars.fill" }
    }
    static func chance(_ c: Chance) -> Color { c == .high ? teal : c == .medium ? peach : subtle }

    static func background(_ p: Phase?) -> LinearGradient {
        let c = p.map(color) ?? coral
        return LinearGradient(colors: [c.opacity(0.28), bg, bg], startPoint: .top, endPoint: .center)
    }
}

extension Font {
    static func rounded(_ size: CGFloat, _ w: Font.Weight = .semibold) -> Font { .system(size: size, weight: w, design: .rounded) }
    static func roundedStyle(_ s: Font.TextStyle, _ w: Font.Weight = .semibold) -> Font { .system(s, design: .rounded, weight: w) }
}

extension View {
    func card(_ pad: CGFloat = 16, radius: CGFloat = 24) -> some View {
        padding(pad)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Theme.card)
                    .shadow(color: .black.opacity(0.06), radius: 12, y: 4)   // тень только у фигуры: дёшево при прокрутке
            )
    }
}

enum Haptic {
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func select() { UISelectionFeedbackGenerator().selectionChanged() }
}
