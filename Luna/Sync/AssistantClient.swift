import Foundation

struct ChatMessage: Codable, Identifiable, Equatable {
    enum Role: String, Codable { case user, assistant }
    var id = UUID()
    var role: Role
    var text: String
    var date = Date()
}

enum AssistantError: Error { case rateLimited, unavailable, offline }

struct AssistantClient {
    // shortcut: токен в приложении извлекаем, защищает только от случайных ботов; при публикации в App Store нужна App Attest
    private static let appToken = "CHANGE_ME"

    /// Последние сообщения в пределах лимита сервера (64 КБ на запрос): иначе длинный чат переставал отвечать.
    static func window(_ m: [ChatMessage], maxBytes: Int = 40_000) -> [ChatMessage] {
        var size = 0, out: [ChatMessage] = []
        for x in m.suffix(20).reversed() {
            size += x.text.utf8.count
            if size > maxBytes, !out.isEmpty { break }
            out.append(x)
        }
        return out.reversed()
    }

    static func send(messages: [ChatMessage], context: String) async throws -> String {
        var r = URLRequest(url: SyncClient.base.appendingPathComponent("v1/chat"))
        r.httpMethod = "POST"
        r.timeoutInterval = 70
        r.setValue(appToken, forHTTPHeaderField: "X-App-Token")
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = ["messages": window(messages).map { ["role": $0.role.rawValue, "content": $0.text] }, "context": context]
        r.httpBody = try JSONSerialization.data(withJSONObject: body)
        let data: Data, resp: URLResponse
        do { (data, resp) = try await URLSession.shared.data(for: r) } catch { throw AssistantError.offline }
        switch (resp as? HTTPURLResponse)?.statusCode ?? 0 {
        case 200:
            guard let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let t = j["reply"] as? String, !t.isEmpty else { throw AssistantError.unavailable }
            return t
        case 429: throw AssistantError.rateLimited
        default: throw AssistantError.unavailable
        }
    }
}
