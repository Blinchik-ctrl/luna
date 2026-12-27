import SwiftUI

struct AssistantView: View {
    @Environment(Store.self) private var store
    @AppStorage("assistant.shareData") private var shareData = true
    @State private var input = ""
    @FocusState private var focused: Bool

    private static let suggestions = [
        "Почему перед месячными болит голова?", "Когда лучше пробовать забеременеть?",
        "Нормальна ли моя длина цикла?", "Что поесть при спазмах?",
        "Как понять, что была овуляция?", "Как секс влияет на цикл?"]

    private var chat: AssistantStore { store.chat }
    private func context() -> String { shareData ? AssistantContext.build(engine: store.engine, logs: store.logs, profile: store.profile) : "" }

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if chat.messages.isEmpty && !chat.sending { empty } else { messages }
                inputBar
            }
            .background(Theme.bg)
            .navigationTitle("Ассистент")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Закрыть") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button(role: .destructive) { chat.clear() } label: { Label("Очистить чат", systemImage: "trash") }
                            .disabled(chat.messages.isEmpty)
                    } label: { Image(systemName: "ellipsis.circle") }
                }
            }
            .tint(Theme.coral)
        }
    }

    private var empty: some View {
        ScrollView {
            VStack(spacing: 18) {
                Image(systemName: "sparkles").font(.system(size: 40)).foregroundStyle(Theme.violet)
                    .frame(width: 96, height: 96).background(Circle().fill(Theme.violet.opacity(0.12)))
                Text("Привет, я Луна").font(.rounded(24, .bold)).foregroundStyle(Theme.ink)
                Text("Спрашивай о цикле, самочувствии, сексе, планировании беременности, обо всём, что волнует.")
                    .font(.subheadline).foregroundStyle(Theme.subtle).multilineTextAlignment(.center)
                FlowLayout {
                    ForEach(Self.suggestions, id: \.self) { s in
                        Chip(title: s, color: Theme.violet, selected: false) { chat.send(s, context: context) }
                    }
                }
                Text("Я не врач и не ставлю диагнозы. При тревожных симптомах обратись к врачу.")
                    .font(.footnote).foregroundStyle(Theme.subtle).multilineTextAlignment(.center)
            }
            .padding(24).frame(maxWidth: 520).frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private var messages: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(chat.messages) { Bubble(message: $0) }
                    if chat.sending { Typing() }
                    if let e = chat.error {
                        VStack(spacing: 8) {
                            Text(e).font(.subheadline).foregroundStyle(Theme.subtle).multilineTextAlignment(.center)
                            Button("Повторить") { chat.retry(context: context) }
                                .buttonStyle(PrimaryButtonStyle()).frame(maxWidth: 180)
                        }.padding(.vertical, 8)
                    }
                    Color.clear.frame(height: 1).id("end")
                }
                .padding(.horizontal, 16).padding(.top, 12)
                .frame(maxWidth: 520).frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: chat.messages.count) { scroll(proxy) }
            .onChange(of: chat.sending) { scroll(proxy) }
            .onChange(of: chat.error) { scroll(proxy) }
            .onAppear { proxy.scrollTo("end") }
        }
    }

    private func scroll(_ p: ScrollViewProxy) { withAnimation(.easeOut(duration: 0.25)) { p.scrollTo("end") } }

    private var inputBar: some View {
        HStack(alignment: .bottom, spacing: 10) {
            TextField("Спроси что угодно", text: $input, axis: .vertical)
                .lineLimit(1...5).focused($focused)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Theme.line, lineWidth: 1))
            Button {
                let t = input; input = ""; Haptic.tap()
                chat.send(t, context: context)
            } label: {
                Image(systemName: "arrow.up").font(.system(size: 17, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 40, height: 40).background(Theme.coral, in: Circle())
            }
            .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || chat.sending)
            .opacity(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || chat.sending ? 0.4 : 1)
            .accessibilityLabel("Отправить")
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .frame(maxWidth: 520).frame(maxWidth: .infinity)
        .background(Theme.bg)
    }
}

private struct Bubble: View {
    let message: ChatMessage
    private var mine: Bool { message.role == .user }

    private var text: AttributedString {
        let src = message.text.split(separator: "\n", omittingEmptySubsequences: false).map { l -> String in
            let t = l.drop { $0 == " " }
            return (t.hasPrefix("- ") || t.hasPrefix("* ")) ? "• " + t.dropFirst(2) : String(l)
        }.joined(separator: "\n")
        return (try? AttributedString(markdown: src, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(message.text)
    }

    var body: some View {
        HStack {
            if mine { Spacer(minLength: 48) }
            Text(text)
                .font(.body).foregroundStyle(mine ? Color.white : Theme.ink)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(mine ? AnyShapeStyle(LinearGradient(colors: [Theme.coral, Theme.coral.opacity(0.85)], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(Theme.card),
                            in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .shadow(color: .black.opacity(mine ? 0 : 0.05), radius: 6, y: 2)
                .textSelection(.enabled)
            if !mine { Spacer(minLength: 48) }
        }
    }
}

private struct Typing: View {
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var on = false
    var body: some View {
        HStack {
            HStack(spacing: 8) {
                Image(systemName: "sparkles").foregroundStyle(Theme.violet).opacity(on ? 1 : 0.4)
                Text("печатает…").font(.subheadline).foregroundStyle(Theme.subtle)
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            Spacer()
        }
        .onAppear { if !reduce { withAnimation(.easeInOut(duration: 0.8).repeatForever()) { on = true } } else { on = true } }
    }
}
