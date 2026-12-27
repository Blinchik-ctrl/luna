import SwiftUI

struct RootView: View {
    @Environment(Store.self) private var store
    @Environment(AppLock.self) private var lock
    @State private var router = Router()
    #if DEBUG
    @State private var full: Router.Sheet?
    #endif

    var body: some View {
        ZStack {
            if store.blocked { LockBackdrop() }           // записи зашифрованы, пока телефон заблокирован
            else if !store.profile.onboarded { OnboardingView().transition(.opacity) }
            else { tabs }
            #if DEBUG
            if let s = full { content(s) }                // лист на весь экран: на Mac он шире телефона
            #endif
            if lock.isLocked || lock.cover { LockBackdrop() }
        }
        .background(Theme.bg.ignoresSafeArea())
        .overlay(alignment: .bottom) {
            if let t = store.toast { ToastView(toast: t).padding(.bottom, 74).transition(.move(edge: .bottom).combined(with: .opacity)) }
        }
        .animation(.spring(duration: 0.45), value: store.toast)
        .animation(.easeInOut(duration: 0.4), value: store.profile.onboarded)
        .sheet(item: $router.sheet) { s in
            content(s).environment(store).environment(router)
        }
        // отдельное окно поверх листов: раньше открытый лист с записями оставался виден на заблокированном экране
        .onChange(of: lock.isLocked || lock.cover, initial: true) { _, on in LockWindow.set(on, lock) }
        .environment(router)
        #if DEBUG
        .task { debugStart(); await Snap.run() }
        .preferredColorScheme(Snap.env("LUNA_SCHEME") == "light" ? .light : Snap.env("LUNA_SCHEME") == "dark" ? .dark : nil)
        #endif
    }

    @ViewBuilder private func content(_ s: Router.Sheet) -> some View {
        switch s {
        case .day(let d, let section): DaySheet(date: d, section: section)
        case .sex(let d): SexEntryEditor(entry: .new(on: d), date: d, isNew: true)
        case .period: PeriodEditor()
        case .settings: MoreView(inSheet: true)
        case .assistant: AssistantView()
        }
    }

    private var tabs: some View {
        TabView(selection: $router.tab) {
            TodayView().tabItem { Label("Сегодня", systemImage: "moon.stars.fill") }.tag(Router.Tab.today)
            CalendarView().tabItem { Label("Календарь", systemImage: "calendar") }.tag(Router.Tab.calendar)
            if store.isPartner {
                PartnerInsightsView().tabItem { Label("Анализ", systemImage: "chart.xyaxis.line") }.tag(Router.Tab.insights)
                MoreView().tabItem { Label("Ещё", systemImage: "ellipsis.circle.fill") }.tag(Router.Tab.more)
            } else {
                Theme.bg.ignoresSafeArea().tabItem { Label("Отметить", systemImage: "plus.circle.fill") }.tag(Router.Tab.log)
                InsightsView().tabItem { Label("Анализ", systemImage: "chart.xyaxis.line") }.tag(Router.Tab.insights)
                TipsView().tabItem { Label("Советы", systemImage: "square.grid.2x2.fill") }.tag(Router.Tab.tips)
            }
        }
        .tint(Theme.coral)
        .onChange(of: router.tab) { old, new in
            guard new == Router.Tab.log else { return }        // «плюс» - кнопка, а не экран: остаёмся где были
            router.tab = old; Haptic.tap(); router.sheet = .day(store.today, nil)
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in store.refreshToday() }
    }

    #if DEBUG
    private func debugPartner() async {
        var share = ShareConfig(); share.showMood = true; share.showSex = true; share.ownerName = "Демо"
        share.showFertility = Snap.env("LUNA_PARTNER") != "hidden"
        let code = SyncCrypto.generateCode(), token = SyncCrypto.generateToken()
        do {
            try await SyncClient.put(code: code, token: token, snapshot: .build(engine: store.engine, logs: store.logs, share: share, profile: store.profile))
            try await store.connectPartner(code: code)
            print("PARTNER ok, циклов", store.snapshot?.cycles.count ?? 0)
        } catch { print("PARTNER error", error) }
        await SyncClient.delete(code: code, token: token)
        Secrets.delete("partnerCode")
    }

    /// Для проверки без кликов: LUNA_DEMO=1, LUNA_TAB=0..4, LUNA_SHEET=sex|day|period|settings|assistant, LUNA_SECTION, LUNA_DAY (день цикла).
    private func debugStart() {
        if Snap.env("LUNA_DEMO") != nil {
            store.profile.onboarded = true
            store.replaceLogs(DemoData.generate(today: Date().day, cycleDay: Int(Snap.num("LUNA_DAY", 12))))
        }
        router.tab = Int(Snap.num("LUNA_TAB", 0))
        if Snap.env("LUNA_PLUS") != nil { Task { try? await Task.sleep(for: .seconds(1)); router.tab = Router.Tab.log; try? await Task.sleep(for: .seconds(1)); print("PLUS tab", router.tab, "sheet", router.sheet?.id ?? "нет") } }
        if Snap.env("LUNA_MARK") != nil { Task { try? await Task.sleep(for: .seconds(1)); store.startPeriod(on: store.today) } }
        if Snap.env("LUNA_PARTNER") != nil { Task { await debugPartner() } }     // живой сервер: демо-снимок туда и обратно
        if Snap.env("LUNA_ONBOARD") != nil { store.profile.onboarded = false }
        if Snap.env("LUNA_LOCK") != nil { lock.cover = true }
        if Snap.env("LUNA_EMPTY") != nil { store.replaceLogs([:]) }
        guard let s = Snap.env("LUNA_SHEET") else { return }
        Task {
            try? await Task.sleep(for: .seconds(0.8))
            let t = store.today
            switch s {
            case "sex": full = .sex(t)
            case "period": full = .period
            case "settings": full = .settings
            case "assistant": full = .assistant
            default: full = .day(t, Snap.env("LUNA_SECTION").flatMap(LogSection.init))
            }
        }
    }
    #endif
}

struct LockBackdrop: View {
    var body: some View {
        LinearGradient(colors: [Color(hex: 0x2A2145), Color(hex: 0x120E1F)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
    }
}

struct LockView: View {
    @Environment(AppLock.self) private var lock
    var body: some View {
        ZStack {
            LockBackdrop()
            VStack(spacing: 22) {
                MoonView(fraction: 0.55, waxing: true).frame(width: 120, height: 120)
                Text("Луна").font(.rounded(34, .bold)).foregroundStyle(.white)
                if lock.isLocked {
                    Button { Task { await lock.unlock() } } label: { Label("Разблокировать", systemImage: "faceid") }
                        .buttonStyle(PrimaryButtonStyle()).frame(maxWidth: 260)
                }
            }
        }
        .task(id: lock.isLocked) { if lock.isLocked { await lock.unlock() } }
    }
}

/// Экран блокировки в собственном окне: закрывает листы, меню и выбор файла.
@MainActor enum LockWindow {
    private static var window: UIWindow?
    static func set(_ on: Bool, _ lock: AppLock) {
        guard on else { window?.isHidden = true; window = nil; return }
        guard window == nil, let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        let w = UIWindow(windowScene: scene)
        w.windowLevel = .alert + 1
        w.rootViewController = UIHostingController(rootView: LockView().environment(lock))
        w.isHidden = false
        window = w
    }
}
