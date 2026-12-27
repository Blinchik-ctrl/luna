import SwiftUI

@main
struct LunaApp: App {
    @State private var store: Store
    @State private var lock = AppLock()
    @Environment(\.scenePhase) private var phase

    init() {
        let s = Store()
        NotificationRouter.shared.attach(s)
        _store = State(initialValue: s)
        let l = AppLock(); l.isLocked = s.lockEnabled
        _lock = State(initialValue: l)
    }

    var body: some Scene {
        WindowGroup {
            RootView().environment(store).environment(lock)
        }
        .onChange(of: phase) { _, p in
            switch p {
            case .active:
                lock.cover = false
                store.refreshToday()
                if store.isPartner { Task { await store.refreshPartner() } } else if store.share.enabled { store.scheduleSync() }
            case .inactive: store.flush(); lock.cover = store.lockEnabled
            case .background: store.flush(); lock.lockIfNeeded(store.lockEnabled)
            @unknown default: break
            }
        }
    }
}
