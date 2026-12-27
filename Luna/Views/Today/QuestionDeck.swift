import SwiftUI

/// Стопка вопросов дня: свайп вправо «да», влево «нет», или кнопки.
struct QuestionDeck: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("notify.asked") private var askedNotify = false
    @State private var drag = CGSize.zero
    @State private var leaving = false
    @State private var denied = false
    let onPeriod: () -> Void

    var body: some View {
        let q = DailyQuestions.today(engine: store.engine, logs: store.logs, reminders: store.reminders, askReminders: !askedNotify && !store.reminders.anyOn)
        let answered = store.log(for: store.today).answers.count
        VStack(spacing: 12) {
            if q.isEmpty {
                if answered > 0 {
                    HStack(spacing: 12) {
                        Image(systemName: "checkmark.seal.fill").font(.title2).foregroundStyle(Theme.teal).symbolEffect(.bounce, value: answered)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("На сегодня всё").font(.roundedStyle(.headline)).foregroundStyle(Theme.ink)
                            Text("Ответы уже учтены в прогнозе").font(.footnote).foregroundStyle(Theme.subtle)
                        }
                        Spacer()
                    }.card().transition(.scale(scale: 0.9).combined(with: .opacity))
                }
            } else {
                HStack {
                    SectionTitle(text: "Да или нет?", icon: "hand.tap.fill", color: Theme.violet)
                    Spacer()
                    HStack(spacing: 5) {
                        ForEach(0..<(answered + q.count), id: \.self) { i in
                            Capsule().fill(i < answered ? Theme.teal : i == answered ? Theme.violet : Theme.line).frame(width: i == answered ? 18 : 7, height: 7)
                        }
                    }
                    .accessibilityLabel("Осталось вопросов: \(q.count)")
                }
                ZStack {
                    ForEach(Array(q.prefix(3).enumerated()).reversed(), id: \.element.id) { i, item in
                        let k = min(1, abs(drag.width) / 160), depth = max(0, Double(i) - (i > 0 ? k : 0))
                        card(item, top: i == 0)
                            .scaleEffect(1 - depth * 0.05).offset(y: depth * 12)
                            .offset(x: i == 0 ? drag.width : 0)
                            .rotationEffect(.degrees(i == 0 && !reduceMotion ? drag.width / 22 : 0), anchor: .bottom)
                            .opacity(i == 2 ? 0.6 + 0.4 * k : 1)
                            .allowsHitTesting(i == 0 && !leaving)
                            .accessibilityHidden(i != 0)
                    }
                }
                .padding(.bottom, q.count > 1 ? 20 : 0)
            }
            if denied {
                Button { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } } label: {
                    Label("Уведомления выключены в iOS. Открыть настройки", systemImage: "bell.slash").font(.footnote).foregroundStyle(Theme.coral)
                }.frame(minHeight: 44)
            }
        }
        .animation(.spring(duration: 0.45), value: q.map(\.id))
    }

    private func tint(_ q: DayQuestion) -> Color {
        switch q.kind { case .period, .sex: return Theme.coral; case .symptom: return Theme.peach; case .discharge: return Theme.teal; default: return Theme.violet }
    }

    private func card(_ q: DayQuestion, top: Bool) -> some View {
        let c = tint(q), k = top ? drag.width / 110 : 0
        return VStack(spacing: 16) {
            HStack(spacing: 14) {
                Image(systemName: q.icon).font(.title2).foregroundStyle(.white).symbolEffect(.bounce, value: top)
                    .frame(width: 54, height: 54).background(c.gradient, in: Circle())
                VStack(alignment: .leading, spacing: 3) {
                    Text(q.text).font(.roundedStyle(.title3, .bold)).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
                    Text(q.hint).font(.footnote).foregroundStyle(Theme.subtle)
                }
                Spacer(minLength: 0)
            }
            .frame(minHeight: 60)
            .contentShape(Rectangle())
            .overlay { if top { PanCatcher(horizontalOnly: true) { e, _ in swipe(e, q) } } }
            HStack(spacing: 12) {
                answerButton("Нет", "xmark", Theme.subtle, max(0, -k)) { leave(q, false) }
                answerButton("Да", "checkmark", c, max(0, k)) { leave(q, true) }
            }
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Theme.card).shadow(color: .black.opacity(0.12), radius: 12, y: 5))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(k > 0 ? c.opacity(min(1, k)) : Theme.line.opacity(0.7), lineWidth: 1.5))
    }

    private func answerButton(_ t: String, _ icon: String, _ c: Color, _ k: Double, _ f: @escaping () -> Void) -> some View {
        Button(action: f) {
            Label(t, systemImage: icon).font(.roundedStyle(.headline)).foregroundStyle(k > 0.5 || t == "Да" ? .white : Theme.ink)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(t == "Да" ? AnyShapeStyle(c.gradient) : AnyShapeStyle(k > 0.5 ? c : Theme.cardAlt), in: Capsule())
                .scaleEffect(1 + min(0.06, k * 0.06))
        }.buttonStyle(PressableStyle())
    }

    private func swipe(_ e: PanCatcher.Event, _ q: DayQuestion) {
        guard !leaving else { return }
        switch e {
        case .began: break
        case .moved(_, let t):
            if (abs(t.width) > 100) != (abs(drag.width) > 100) { Haptic.tap() }
            drag = t
        case .ended(let v):
            if abs(drag.width) > 100 || abs(v.width) > 700 && abs(drag.width) > 30 { leave(q, drag.width > 0) }
            else { withAnimation(.spring(response: 0.45, dampingFraction: 0.6)) { drag = .zero } }
        }
    }

    private func leave(_ q: DayQuestion, _ yes: Bool) {
        guard !leaving else { return }
        leaving = true
        yes ? Haptic.success() : Haptic.tap()
        withAnimation(.easeIn(duration: reduceMotion ? 0.05 : 0.24)) { drag = CGSize(width: yes ? 560 : -560, height: 0) }
        Task {
            try? await Task.sleep(for: .seconds(reduceMotion ? 0.05 : 0.24))
            var t = Transaction(); t.disablesAnimations = true
            withTransaction(t) { store.answer(q, yes); drag = .zero }
            leaving = false
            switch q.kind {
            case .sex where yes: router.sheet = .sex(store.today)
            case .period where yes: onPeriod()
            case .reminders:
                askedNotify = true
                if yes { denied = !(await Notifier.requestAuth()); store.refreshToday() }
            default: break
            }
        }
    }
}
