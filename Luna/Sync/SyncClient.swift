import Foundation

enum SyncError: Error { case notFound, forbidden, rateLimited, server, badData }

struct SyncClient {
    static let base = URL(string: "https://luna.example.com")!

    private static func request(_ method: String, room: String, token: String? = nil, body: Data? = nil) async throws -> Data {
        var r = URLRequest(url: base.appendingPathComponent("v1/rooms/\(room)"))
        r.httpMethod = method
        r.timeoutInterval = 15
        if let token { r.setValue(token, forHTTPHeaderField: "X-Write-Token") }
        if let body { r.httpBody = body; r.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type") }
        let (data, resp) = try await URLSession.shared.data(for: r)
        switch (resp as? HTTPURLResponse)?.statusCode ?? 0 {
        case 200, 204: return data
        case 404: throw SyncError.notFound
        case 403: throw SyncError.forbidden
        case 429: throw SyncError.rateLimited
        default: throw SyncError.server
        }
    }

    static func put(code: String, token: String, snapshot: PartnerSnapshot) async throws {
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601
        let sealed = try SyncCrypto.seal(try enc.encode(snapshot), code: code)
        _ = try await request("PUT", room: SyncCrypto.roomId(code), token: token, body: sealed)
    }

    static func get(code: String) async throws -> PartnerSnapshot {
        let data = try await request("GET", room: SyncCrypto.roomId(code))
        guard let plain = try? SyncCrypto.open(data, code: code) else { throw SyncError.badData }
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        guard let s = try? dec.decode(PartnerSnapshot.self, from: plain) else { throw SyncError.badData }
        return s
    }

    static func delete(code: String, token: String) async {
        _ = try? await request("DELETE", room: SyncCrypto.roomId(code), token: token)
    }
}
