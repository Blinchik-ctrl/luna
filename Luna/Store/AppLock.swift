import Foundation
import LocalAuthentication
import Observation

@MainActor @Observable
final class AppLock {
    var isLocked = false
    var cover = false
    private var busy = false

    func lockIfNeeded(_ enabled: Bool) { if enabled { isLocked = true } }

    func unlock() async {
        guard isLocked, !busy else { return }
        busy = true; defer { busy = false }
        let ctx = LAContext()
        var err: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: &err) else { isLocked = false; return }
        if (try? await ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Открой «Луну»")) == true { isLocked = false }
    }
}
