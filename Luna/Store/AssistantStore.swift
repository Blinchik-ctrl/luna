import Foundation
import Observation

/// История чата с ассистентом: отдельный файл, максимум 200 сообщений, сообщения на сервере не хранятся.
@MainActor @Observable
final class AssistantStore {
    private(set) var messages: [ChatMessage] = []
    private(set) var sending = false
    private(set) var error: String?
    private let url: URL
    private var task: Task<Void, Never>?

    init(url: URL) {
        self.url = url
        if let d = try? Data(contentsOf: url), let m = try? JSONDecoder().decode([ChatMessage].self, from: d) { messages = m }
    }

    func send(_ text: String, context: @escaping () -> String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !sending else { return }
        messages.append(ChatMessage(role: .user, text: String(t.prefix(4000))))
        deliver(context: context)
    }

    func retry(context: @escaping () -> String) {
        guard !sending, messages.last?.role == .user else { return }
        deliver(context: context)
    }

    private func deliver(context: () -> String) {
        error = nil; sending = true
        let history = messages, ctx = context()
        task = Task { [weak self] in
            do {
                let reply = try await AssistantClient.send(messages: history, context: ctx)
                guard let self, !Task.isCancelled else { return }
                self.messages.append(ChatMessage(role: .assistant, text: reply))
            } catch is CancellationError {
                return
            } catch {
                guard let self, !Task.isCancelled else { return }
                self.error = (error as? AssistantError) == .rateLimited
                    ? "Слишком много сообщений, давай чуть позже."
                    : "Не получилось связаться с Луной. Проверь интернет и попробуй ещё раз."
            }
            self?.sending = false
            self?.save()
        }
    }

    func clear() {
        task?.cancel(); sending = false; error = nil
        messages = []
        save()
    }

    private func save() {
        if messages.count > 200 { messages.removeFirst(messages.count - 200) }
        let m = messages, u = url
        Task.detached(priority: .utility) {
            guard let d = try? JSONEncoder().encode(m) else { return }
            try? d.write(to: u, options: [.atomic, .completeFileProtectionUnlessOpen])
        }
    }
}
