import SwiftUI
import UIKit

/// Перетаскивание через UIKit: жест SwiftUI внутри ScrollView либо блокирует прокрутку, либо сам обрывается.
struct PanCatcher: UIViewRepresentable {
    enum Event { case began(CGPoint), moved(CGPoint, CGSize), ended(CGSize) }
    var horizontalOnly = false
    var hit: (CGPoint, CGSize) -> Bool = { _, _ in true }
    let on: (Event, CGSize) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> HitView {
        let v = HitView()
        v.backgroundColor = .clear
        let g = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pan(_:)))
        g.delegate = context.coordinator
        g.maximumNumberOfTouches = 1
        v.addGestureRecognizer(g)
        update(v, context)
        return v
    }
    func updateUIView(_ v: HitView, context: Context) { update(v, context) }
    private func update(_ v: HitView, _ c: Context) { v.hit = hit; c.coordinator.on = on; c.coordinator.horizontalOnly = horizontalOnly }

    final class HitView: UIView {
        var hit: (CGPoint, CGSize) -> Bool = { _, _ in true }
        override func point(inside p: CGPoint, with event: UIEvent?) -> Bool { super.point(inside: p, with: event) && hit(p, bounds.size) }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var on: (Event, CGSize) -> Void = { _, _ in }
        var horizontalOnly = false
        @objc func pan(_ g: UIPanGestureRecognizer) {
            guard let v = g.view else { return }
            let p = g.location(in: v), t = g.translation(in: v), s = v.bounds.size
            switch g.state {
            case .began: on(.began(p), s)
            case .changed: on(.moved(p, CGSize(width: t.x, height: t.y)), s)
            case .ended, .cancelled, .failed: let q = g.velocity(in: v); on(.ended(CGSize(width: q.x, height: q.y)), s)
            default: break
            }
        }
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard horizontalOnly, let p = g as? UIPanGestureRecognizer else { return true }
            let v = p.velocity(in: p.view); return abs(v.x) > abs(v.y)
        }
    }
}

/// Всплеск капель при отметке.
struct Burst: View {
    let trigger: Int
    var color: Color = Theme.coral
    var icon = "drop.fill"
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var p = 1.0

    var body: some View {
        ZStack {
            ForEach(0..<14, id: \.self) { i in
                let a = Double(i) / 14 * 2 * .pi + (i % 2 == 0 ? 0.2 : 0)
                let r = (i % 3 == 0 ? 150.0 : i % 3 == 1 ? 115.0 : 185.0) * p
                Image(systemName: icon).font(.system(size: i % 2 == 0 ? 18 : 12)).foregroundStyle(i % 3 == 0 ? .white : color)
                    .scaleEffect(1.2 - p * 0.7).offset(x: cos(a) * r, y: sin(a) * r + 40 * p * p)
            }
        }
        .opacity(p >= 1 ? 0 : min(1, (1 - p) * 2))
        .allowsHitTesting(false).accessibilityHidden(true)
        .onChange(of: trigger) {
            guard !reduceMotion else { return }
            p = 0
            withAnimation(.easeOut(duration: 1.0)) { p = 1 }
        }
    }
}

private struct Reveal: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
        content.scrollTransition(topLeading: .identity, bottomTrailing: .animated(.smooth(duration: 0.45)).threshold(.visible(0.08))) { [reduceMotion] v, phase in
            v.opacity(phase.isIdentity || reduceMotion ? 1 : 0.25)
                .scaleEffect(phase.isIdentity || reduceMotion ? 1 : 0.94)
                .offset(y: phase.isIdentity || reduceMotion ? 0 : 26)
        }
    }
}

/// Лёгкое нажатие для плиток и иконок.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration c: Configuration) -> some View {
        c.label.scaleEffect(c.isPressed ? 0.93 : 1).animation(.spring(duration: 0.25, bounce: 0.5), value: c.isPressed)
    }
}

extension View {
    /// Карточка мягко всплывает, когда доезжает до экрана.
    func reveal() -> some View { modifier(Reveal()) }

    /// Видна ли часть экрана: тяжёлую анимацию за пределами экрана не рисуем. До iOS 18 всегда true.
    @ViewBuilder func onVisible(_ f: @escaping (Bool) -> Void) -> some View {
        if #available(iOS 18.0, *) { onScrollVisibilityChange(threshold: 0.05, f) } else { self }
    }
}

/// Плашка «готово» с отменой.
struct ToastView: View {
    @Environment(Store.self) private var store
    let toast: Store.Toast
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.teal).symbolEffect(.bounce, value: toast.id)
            Text(toast.text).font(.roundedStyle(.subheadline)).foregroundStyle(Theme.ink)
            Button("Отменить") { withAnimation(.spring) { store.undo(toast) }; Haptic.tap() }
                .font(.roundedStyle(.subheadline, .bold)).foregroundStyle(Theme.coral)
                .frame(minHeight: 44)
        }
        .padding(.horizontal, 18)
        .background(Theme.card, in: Capsule())
        .overlay(Capsule().stroke(Theme.line))
        .shadow(color: .black.opacity(0.25), radius: 16, y: 6)
        .task(id: toast.id) {
            try? await Task.sleep(for: .seconds(5))
            if !Task.isCancelled, store.toast == toast { withAnimation(.spring) { store.toast = nil } }
        }
    }
}
