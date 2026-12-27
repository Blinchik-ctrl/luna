import SwiftUI
import UniformTypeIdentifiers

struct MoreView: View {
    @Environment(Store.self) private var store
    var inSheet = false
    @Environment(\.dismiss) private var dismiss
    @State private var pendingBackup: Data?
    @State private var importing = false
    @State private var confirmDelete = false
    @State private var message: String?
    @AppStorage("assistant.shareData") private var shareWithAssistant = true

    var body: some View {
        @Bindable var store = store
        NavigationStack {
            List {
                Group {
                if store.isPartner { partnerSection } else { ownerSections(store: $store) }
                Section("Безопасность") {
                    Toggle(isOn: $store.lockEnabled) { Label("Блокировка Face ID / код", systemImage: "faceid") }
                }
                if !store.isPartner { dataSection }
                Section("О приложении") {
                    NavigationLink { Disclaimer() } label: { Label("Важно знать", systemImage: "info.circle") }
                    Text("Записи хранятся на этом устройстве. Партнёр видит лишь то, что разрешено, и только по коду. Ассистент получает короткую сводку цикла, если это включено.")
                        .font(.footnote).foregroundStyle(Theme.subtle)
                }
                if store.isPartner {
                    Section { Button("Отключиться", role: .destructive) { store.disconnectPartner() } }
                }
                }.listRowBackground(Theme.card)
            }
            .scrollContentBackground(.hidden).background(Theme.bg)
            .navigationTitle(inSheet ? "Настройки" : "Ещё")
            .tint(Theme.coral)
            .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) { Button("Ок") {} }
            .confirmationDialog("Удалить все данные?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Удалить всё", role: .destructive) { store.deleteAll() }
            } message: { Text("Записи, настройки и доступ партнёра будут стёрты без возможности восстановления.") }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { res in
                guard case .success(let url) = res else { return }
                let ok = url.startAccessingSecurityScopedResource(); defer { if ok { url.stopAccessingSecurityScopedResource() } }
                guard let d = try? Data(contentsOf: url), (try? JSONDecoder().decode(Backup.self, from: d)) != nil else { message = "Это не резервная копия «Луны»"; return }
                pendingBackup = d
            }
            .confirmationDialog("Заменить все записи?", isPresented: Binding(get: { pendingBackup != nil }, set: { if !$0 { pendingBackup = nil } }), titleVisibility: .visible) {
                Button("Заменить", role: .destructive) { if let d = pendingBackup { message = store.importBackup(d) ? "Данные восстановлены" : "Не удалось прочитать файл" } }
            } message: { Text("Текущие записи будут заменены записями из копии.") }
            .toolbar { if inSheet { ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } } } }
        }
    }

    private var partnerSection: some View {
        Section("Синхронизация") {
            Button { Task { await store.refreshPartner() } } label: { Label("Обновить", systemImage: "arrow.clockwise") }
            if let t = store.snapshot?.updated { LabeledContent("Данные от", value: t.fmt("d MMM, HH:mm")) }
            if let s = store.syncStatus { Text(s).font(.footnote).foregroundStyle(Theme.subtle) }
        }
    }

    @ViewBuilder private func ownerSections(store: Bindable<Store>) -> some View {
        Section("Уведомления и доступ") {
            NavigationLink { RemindersView() } label: { Label("Напоминания", systemImage: "bell.badge") }
            NavigationLink { PartnerOwnerView() } label: {
                Label { HStack { Text("Партнёр"); Spacer(); Text(store.wrappedValue.share.enabled ? "включён" : "выкл").foregroundStyle(Theme.subtle) } } icon: { Image(systemName: "person.2.fill") }
            }
        }
        Section("Профиль") {
            Picker("Цель", selection: store.profile.goal) { ForEach(Goal.allCases) { Text($0.title).tag($0) } }.pickerStyle(.navigationLink)
            Stepper("Цикл: \(daysText(store.wrappedValue.profile.cycleLength))", value: store.profile.cycleLength, in: 21...45)
            Stepper("Месячные: \(daysText(store.wrappedValue.profile.periodLength))", value: store.profile.periodLength, in: 2...10)
            Picker("Год рождения", selection: Binding(get: { store.wrappedValue.profile.birthYear ?? 0 }, set: { store.wrappedValue.profile.birthYear = $0 == 0 ? nil : $0 })) {
                Text("Не указан").tag(0)
                ForEach((1950...Cal.cal.component(.year, from: Date())).reversed(), id: \.self) { Text(String($0)).tag($0) }
            }
        }
        Section {
            Toggle(isOn: $shareWithAssistant) { Label("Делиться данными цикла с ассистентом", systemImage: "sparkles") }
        } header: { Text("Ассистент") } footer: { Text("Данные уходят в DeepSeek через сервер Луны и не сохраняются на нём.") }
    }

    private var dataSection: some View {
        Section("Данные") {
            ShareLink(item: BackupFile(backup: store.backup), preview: SharePreview("Копия «Луны»")) { Label("Экспорт резервной копии", systemImage: "square.and.arrow.up") }
            Button { importing = true } label: { Label("Импорт резервной копии", systemImage: "square.and.arrow.down") }
            NavigationLink { FloImportView() } label: { Label("Перенести данные из Flo", systemImage: "arrow.down.doc") }
            Button(role: .destructive) { confirmDelete = true } label: { Label("Удалить все данные", systemImage: "trash") }
            #if DEBUG
            Button { store.replaceLogs(DemoData.generate(today: Date().day)); message = "Демо-данные добавлены" } label: { Label("Заполнить демо", systemImage: "wand.and.stars") }
            #endif
        }
    }
}

struct Disclaimer: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Self.points, id: \.self) { Text($0).foregroundStyle(Theme.ink) }
            }.padding(20)
        }.background(Theme.bg).navigationTitle("Важно знать")
    }
    static let points = [
        "Приложение не является средством контрацепции и не заменяет врача. Прогнозы основаны на ваших записях и средних значениях и могут быть неточными.",
        "Беременность возможна в любой день цикла. Не используйте прогнозы фертильных дней как единственный способ предохранения.",
        "Если месячные нерегулярны, вы принимаете гормональные препараты, кормите грудью или недавно были роды или аборт, прогнозы менее точны.",
        "При тревожных симптомах (очень обильное кровотечение, сильная боль, обморок, задержка с положительным тестом) обратитесь к врачу или вызовите скорую помощь.",
        "Приложение не защищает от ИППП.",
        "Изображение Луны: NASA Lunar Reconnaissance Orbiter, CGI Moon Kit (NASA Scientific Visualization Studio)."]
}

struct RemindersView: View {
    @Environment(Store.self) private var store
    @State private var denied = false

    var body: some View {
        @Bindable var store = store
        Form {
            Group {
            Section {
                Toggle("Спрашивать про месячные", isOn: gate($store.reminders.periodCheck))
                if store.reminders.periodCheck { DatePicker("Время", selection: time($store.reminders.periodCheckMinutes), displayedComponents: .hourAndMinute) }
            } footer: { Text("Вечером в дни прогноза: «Начались?», во время месячных: «Ещё идут?». Ответ «Да» или «Нет» прямо в уведомлении.") }
            Section {
                Toggle("Месячные через 2 дня", isOn: gate($store.reminders.periodSoon))
                Toggle("Начало фертильного окна", isOn: gate($store.reminders.fertile))
            }
            Section {
                Toggle("Таблетка", isOn: gate($store.reminders.pill))
                if store.reminders.pill { DatePicker("Время", selection: time($store.reminders.pillMinutes), displayedComponents: .hourAndMinute) }
                Toggle("Ежедневная отметка", isOn: gate($store.reminders.daily))
                if store.reminders.daily { DatePicker("Время", selection: time($store.reminders.dailyMinutes), displayedComponents: .hourAndMinute) }
            }
            if denied {
                Section {
                    Button("Открыть настройки iOS") { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } }
                } footer: { Text("Уведомления для «Луны» выключены в настройках iOS, напоминания не придут.").foregroundStyle(Theme.coral) }
            }
            }.listRowBackground(Theme.card)
        }
        .scrollContentBackground(.hidden).background(Theme.bg)
        .navigationTitle("Напоминания").tint(Theme.coral)
        .task { denied = store.reminders.anyOn ? await Notifier.isDenied() : false }
    }

    private func gate(_ b: Binding<Bool>) -> Binding<Bool> {
        Binding(get: { b.wrappedValue }, set: { on in
            b.wrappedValue = on
            if on { Task { denied = !(await Notifier.requestAuth()); store.refreshToday() } }
        })
    }

    private func time(_ m: Binding<Int>) -> Binding<Date> {
        Binding(get: { Cal.cal.date(bySettingHour: m.wrappedValue / 60, minute: m.wrappedValue % 60, second: 0, of: Date())! },
                set: { let c = Cal.cal.dateComponents([.hour, .minute], from: $0); m.wrappedValue = c.hour! * 60 + c.minute! })
    }
}

/// Файл копии создаётся только в момент отправки: раньше незашифрованная копия писалась при каждом открытии настроек.
struct BackupFile: Transferable {
    let backup: Backup
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .json) { f in
            let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("Luna-backup.json")
            try enc.encode(f.backup).write(to: url, options: [.atomic, .completeFileProtectionUnlessOpen])
            return SentTransferredFile(url)
        }
    }
}
