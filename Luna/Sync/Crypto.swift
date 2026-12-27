import Foundation
import CryptoKit

/// Схема из ТЗ: код 16 символов → roomId (SHA256) и ключ AES-GCM (HKDF).
enum SyncCrypto {
    static let alphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")

    static func normalize(_ s: String) -> String {
        s.uppercased().filter { $0 != "-" && !$0.isWhitespace }
    }

    static func isValid(_ code: String) -> Bool {
        let c = normalize(code)
        return c.count == 16 && c.allSatisfy { alphabet.contains($0) }
    }

    /// Код из целого сообщения: партнёр обычно копирует «Код для «Луны»: ABCD-…» целиком.
    static func extract(_ text: String) -> String {
        let t = text.uppercased()
        if let r = t.range(of: "[A-HJ-NP-Z2-9]{4}(-?[A-HJ-NP-Z2-9]{4}){3}", options: .regularExpression) { return normalize(String(t[r])) }
        return String(normalize(t).filter { alphabet.contains($0) }.prefix(16))
    }

    static func generateCode() -> String {
        var g = SystemRandomNumberGenerator()
        return String((0..<16).map { _ in alphabet.randomElement(using: &g)! })
    }

    static func format(_ code: String) -> String {
        let c = Array(normalize(code))
        return stride(from: 0, to: c.count, by: 4).map { String(c[$0..<min($0 + 4, c.count)]) }.joined(separator: "-")
    }

    static func generateToken() -> String {
        (0..<32).map { _ in String(format: "%02x", UInt8.random(in: 0...255)) }.joined()
    }

    static func roomId(_ code: String) -> String {
        let h = SHA256.hash(data: Data(("cyclesync-room:" + normalize(code)).utf8))
        return h.map { String(format: "%02x", $0) }.joined()
    }

    static func key(_ code: String) -> SymmetricKey {
        HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: Data(normalize(code).utf8)),
                               salt: Data("cyclesync-v1".utf8), info: Data("key".utf8), outputByteCount: 32)
    }

    static func seal(_ data: Data, code: String) throws -> Data {
        try AES.GCM.seal(data, using: key(code)).combined!
    }

    static func open(_ data: Data, code: String) throws -> Data {
        try AES.GCM.open(try AES.GCM.SealedBox(combined: data), using: key(code))
    }
}
