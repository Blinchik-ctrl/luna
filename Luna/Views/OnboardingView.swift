import SwiftUI

struct OnboardingView: View {
    @Environment(Store.self) private var store
    enum Role { case none, owner, partner }
    @State private var role: Role = .none
    @State private var step = 0
    @State private var goal: Goal = .track
    @State private var lastPeriod = Date().adding(-10)
    @State private var knowDate = true
    @State private var cycle = 28
    @State private var period = 5
    @State private var knowLengths = true
    @State private var agreed = false

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            LinearGradient(colors: [Theme.coral.opacity(0.25), .clear], startPoint: .top, endPoint: .center).ignoresSafeArea()
            switch role {
            case .none: chooser.background(NightSky(tint: Theme.coral).ignoresSafeArea())
            case .partner: PartnerJoinView().overlay(alignment: .topLeading) { back { role = .none } }
            case .owner: owner
            }
        }
        .animation(.spring(duration: 0.4), value: role)
    }

    private func back(_ f: @escaping () -> Void) -> some View {
        Button(action: f) { Image(systemName: "chevron.left").font(.headline).padding(16) }.tint(Theme.coral)
    }

    private var chooser: some View {
        VStack(spacing: 22) {
            Spacer()
            Moon3DView(fraction: 0.72, waxing: true, tint: UIColor(Theme.peach))
                .frame(width: 220, height: 220)
                .background(Circle().fill(Theme.peach.opacity(0.25)).blur(radius: 40).scaleEffect(1.3))
            Text("Луна").font(.rounded(46, .bold)).foregroundStyle(.white)
            Text("Цикл как живая луна: понятный прогноз, отметки и забота о себе.").font(.body).foregroundStyle(.white.opacity(0.7)).multilineTextAlignment(.center)
            Spacer()
            Button { role = .owner } label: { Label("Я веду цикл", systemImage: "moon.stars.fill") }.buttonStyle(PrimaryButtonStyle())
            Button { role = .partner } label: { Label("Я партнёр", systemImage: "person.2.fill") }.buttonStyle(PrimaryButtonStyle(color: Theme.violet))
        }.padding(28)
    }

    private var owner: some View {
        VStack(spacing: 18) {
            HStack { back { if step == 0 { role = .none } else { step -= 1 } }; Spacer()
                HStack(spacing: 6) { ForEach(0..<4) { Capsule().fill($0 <= step ? Theme.coral : Theme.line).frame(width: $0 == step ? 22 : 8, height: 8) } }.animation(.spring, value: step)
                Spacer(); Color.clear.frame(width: 44) }
            ScrollView {
                VStack(spacing: 16) {
                    switch step {
                    case 0: goalStep
                    case 1: dateStep
                    case 2: lengthStep
                    default: finalStep
                    }
                }.padding(.horizontal, 24)
            }
            Button(step == 3 ? "Начать" : "Дальше") {
                if step == 3 { finish() } else { step += 1 }
            }
            .buttonStyle(PrimaryButtonStyle()).disabled(step == 3 && !agreed).opacity(step == 3 && !agreed ? 0.5 : 1)
            .padding(.horizontal, 24).padding(.bottom, 12)
        }
    }

    private var goalStep: some View {
        VStack(spacing: 14) {
            title("Что для тебя главное?")
            ForEach(Goal.allCases) { g in
                Button { goal = g; Haptic.select() } label: {
                    HStack { Image(systemName: g.icon).frame(width: 30).foregroundStyle(Theme.coral)
                        Text(g.title).font(.roundedStyle(.headline)).foregroundStyle(Theme.ink); Spacer()
                        if goal == g { Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.coral) } }
                        .card().overlay(RoundedRectangle(cornerRadius: 24).stroke(goal == g ? Theme.coral : .clear, lineWidth: 2))
                }.buttonStyle(.plain)
            }
        }
    }

    private var dateStep: some View {
        VStack(spacing: 14) {
            title("Когда начались последние месячные?")
            DatePicker("", selection: $lastPeriod, in: ...Date(), displayedComponents: .date).datePickerStyle(.graphical).labelsHidden()
                .tint(Theme.coral).card(8).disabled(!knowDate).opacity(knowDate ? 1 : 0.4)
            Toggle("Не помню", isOn: Binding(get: { !knowDate }, set: { knowDate = !$0 })).tint(Theme.coral)
        }
    }

    private var lengthStep: some View {
        VStack(spacing: 14) {
            title("Длина цикла и месячных")
            VStack(spacing: 14) {
                Stepper("Цикл: \(daysText(cycle))", value: $cycle, in: 21...45).disabled(!knowLengths)
                Stepper("Месячные: \(daysText(period))", value: $period, in: 2...10).disabled(!knowLengths)
            }.font(.roundedStyle(.headline)).card().opacity(knowLengths ? 1 : 0.4)
            Toggle("Не знаю", isOn: Binding(get: { !knowLengths }, set: { knowLengths = !$0; if !knowLengths { cycle = 28; period = 5 } })).tint(Theme.coral)
            Text("Не страшно: «Луна» уточнит прогноз по твоим записям.").font(.footnote).foregroundStyle(Theme.subtle)
        }
    }

    private var finalStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            title("Важно знать")
            ForEach(Disclaimer.points, id: \.self) { Text($0).font(.subheadline).foregroundStyle(Theme.ink) }
            Toggle("Понимаю", isOn: $agreed).font(.roundedStyle(.headline)).tint(Theme.coral).card()
        }
    }

    private func title(_ t: String) -> some View {
        Text(t).font(.rounded(28, .bold)).foregroundStyle(Theme.ink).multilineTextAlignment(.center).frame(maxWidth: .infinity)
    }

    private func finish() {
        store.finishOnboarding(goal: goal, lastPeriod: knowDate ? lastPeriod.day : nil, cycleLength: cycle, periodLength: period)
        Haptic.success()
    }
}
