import SwiftUI
import UniformTypeIdentifiers

/// Перенос истории из Flo: инструкция, как получить выгрузку, и выбор файла.
struct FloImportView: View {
    @Environment(Store.self) private var store
    @State private var picking = false
    @State private var result: String?
    @State private var failed = false

    private let steps = [
        "Во Flo нажми на аватар → «Помощь» → «Связаться с нами».",
        "Напиши в чат: «Пришлите копию моих данных в формате JSON».",
        "Flo пришлёт на почту архив и отдельным письмом пароль к нему.",
        "Открой архив в «Файлах» и сохрани JSON-файл в iCloud Drive или «На iPhone».",
        "Нажми кнопку ниже и выбери этот файл.",
    ]

    var body: some View {
        List {
            Section {
                ForEach(Array(steps.enumerated()), id: \.offset) { i, s in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text("\(i + 1)").font(.roundedStyle(.subheadline, .bold)).foregroundStyle(.white)
                            .frame(width: 26, height: 26).background(Theme.coral, in: Circle())
                        Text(s).foregroundStyle(Theme.ink)
                    }
                    .padding(.vertical, 2)
                }
            } header: { Text("Как получить данные из Flo") }
            footer: { Text("Flo присылает выгрузку вручную, обычно в течение нескольких дней. Без регистрации во Flo (анонимный режим) выгрузку не дают.") }

            Section {
                Button { picking = true } label: { Label("Выбрать файл Flo (.json)", systemImage: "doc.badge.arrow.up") }
                    .background(Color.clear.fileImporter(isPresented: $picking, allowedContentTypes: [.json, .plainText, .data]) { res in
                guard case .success(let url) = res else { failed = true; result = "Файл не выбран или не открылся"; return }
                let ok = url.startAccessingSecurityScopedResource(); defer { if ok { url.stopAccessingSecurityScopedResource() } }
                guard let data = try? Data(contentsOf: url) else { failed = true; result = "Не удалось открыть файл"; return }
                if let r = store.importFlo(data) {
                    failed = false; result = "Перенесено: \(r.summary)"; Haptic.success()
                } else {
                    failed = true; result = "В файле не нашлось данных Flo. Нужен JSON из архива, а не TXT."
                }
            })
                Button {
                    guard let t = UIPasteboard.general.string, let data = t.data(using: .utf8) else { failed = true; result = "В буфере нет текста"; return }
                    if let r = store.importFlo(data) {
                        failed = false; result = "Перенесено: \(r.summary)"; Haptic.success()
                    } else {
                        failed = true; result = "В буфере нет данных Flo (нужен JSON)"
                    }
                } label: { Label("Вставить JSON из буфера", systemImage: "doc.on.clipboard") }
                if let result {
                    Label(result, systemImage: failed ? "exclamationmark.triangle" : "checkmark.circle.fill")
                        .foregroundStyle(failed ? Theme.coral : Theme.teal)
                }
            } footer: {
                Text("Записи добавляются к твоим, ничего не стирается. Даты месячных переносятся всегда; секс, симптомы, настроение и температура, если они есть в файле.")
            }
        }
        .scrollContentBackground(.hidden).background(Theme.bg)
        .navigationTitle("Перенос из Flo")
        .navigationBarTitleDisplayMode(.inline)
    }
}
