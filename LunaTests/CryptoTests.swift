import XCTest
@testable import Luna

final class CryptoTests: XCTestCase {
    func testRoundTrip() throws {
        let code = SyncCrypto.generateCode()
        XCTAssertTrue(SyncCrypto.isValid(code))
        let msg = Data("привет, цикл".utf8)
        let sealed = try SyncCrypto.seal(msg, code: code)
        XCTAssertEqual(try SyncCrypto.open(sealed, code: SyncCrypto.format(code).lowercased()), msg)
        XCTAssertThrowsError(try SyncCrypto.open(sealed, code: SyncCrypto.generateCode()))
    }

    func testRoomIdDeterministic() {
        let a = SyncCrypto.roomId("ABCD-EFGH-JKLM-NPQR")
        XCTAssertEqual(a, SyncCrypto.roomId("abcdefghjklmnpqr"))
        XCTAssertEqual(a.count, 64)
        XCTAssertNotEqual(a, SyncCrypto.roomId("ABCDEFGHJKLMNPQS"))
    }

    func testTokenAndFormat() {
        XCTAssertEqual(SyncCrypto.generateToken().count, 64)
        XCTAssertEqual(SyncCrypto.format("ABCDEFGHJKLMNPQR"), "ABCD-EFGH-JKLM-NPQR")
        XCTAssertFalse(SyncCrypto.isValid("ABCDEFGHJKLMNPQ0"))
    }
}
