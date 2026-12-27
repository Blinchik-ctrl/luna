import SwiftUI

struct PartnerJoinView: View {
    @Environment(Store.self) private var store
    @State private var code = ""
    @State private var busy = false
    @State private var errText: String?

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "person.2.fill").font(.system(.largeTitle)).imageScale(.large).foregroundStyle(Theme.coral)
            Text("Введите код партнёрши").font(.system(.title2, design: .rounded, weight: .bold)).foregroundStyle(Theme.ink).multilineTextAlignment(.center)
            Text("Код 16 символов из раздела «Ещё → Партнёр». Его можно вставить из буфера.").font(.subheadline).foregroundStyle(Theme.subtle).multilineTextAlignment(.center)
            TextField("XXXX-XXXX-XXXX-XXXX", text: $code)
                .font(.system(.title2, design: .monospaced, weight: .semibold)).multilineTextAlignment(.center)
                .textInputAutocapitalization(.characters).autocorrectionDisabled()
                .padding(14).background(Theme.card, in: RoundedRectangle(cornerRadius: 16))
                .onChange(of: code) { _, v in
                    let f = SyncCrypto.format(SyncCrypto.extract(v))
                    if f != v { code = f }
                }
            Button { code = SyncCrypto.format(SyncCrypto.extract(UIPasteboard.general.string ?? "")) } label: { Label("Вставить", systemImage: "doc.on.clipboard") }
                .font(.roundedStyle(.subheadline)).tint(Theme.coral)
            if let errText { Text(errText).font(.footnote).foregroundStyle(Theme.coral) }
            Button { connect() } label: { if busy { ProgressView().tint(.white) } else { Text("Подключиться") } }
                .buttonStyle(PrimaryButtonStyle()).disabled(!SyncCrypto.isValid(code) || busy).opacity(SyncCrypto.isValid(code) ? 1 : 0.5)
        }
        .padding(24)
    }

    private func connect() {
        busy = true; errText = nil
        Task {
            do { try await store.connectPartner(code: code); Haptic.success() }
            catch SyncError.notFound { errText = "Такого кода нет. Проверьте символы." }
            catch SyncError.badData { errText = "Не удалось расшифровать данные." }
            catch { errText = "Нет связи с сервером. Попробуйте позже." }
            busy = false
        }
    }
}
