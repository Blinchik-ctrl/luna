import SwiftUI
import CoreImage.CIFilterBuiltins

enum QR {
    static func image(_ text: String) -> UIImage? {
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(text.utf8); f.correctionLevel = "M"
        guard let out = f.outputImage?.transformed(by: CGAffineTransform(scaleX: 10, y: 10)),
              let cg = CIContext().createCGImage(out, from: out.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

struct PartnerOwnerView: View {
    @Environment(Store.self) private var store
    @State private var confirmChange = false
    @State private var confirmOff = false

    var body: some View {
        @Bindable var store = store
        Form {
            Section {
                Toggle("Доступ для партнёра", isOn: Binding(get: { store.share.enabled }, set: { $0 ? store.enableSharing() : (confirmOff = true) }))
                Text("Партнёр увидит прогноз и фазу, а как тебя поддержать, подскажет приложение. Данные шифруются кодом на твоём телефоне: сервер видит только шифр.")
                    .font(.footnote).foregroundStyle(Theme.subtle)
            }
            if store.share.enabled, let code = store.ownerCode {
                Section("Код приглашения") {
                    VStack(spacing: 12) {
                        Text(SyncCrypto.format(code)).font(.system(.title, design: .monospaced, weight: .bold)).minimumScaleFactor(0.6).lineLimit(1).foregroundStyle(Theme.ink)
                            .textSelection(.enabled)
                        if let q = QR.image(SyncCrypto.format(code)) {
                            Image(uiImage: q).interpolation(.none).resizable().frame(width: 170, height: 170)
                                .padding(10).background(.white, in: RoundedRectangle(cornerRadius: 16))
                        }
                        ShareLink(item: "Код для «Луны»: \(SyncCrypto.format(code))") { Label("Отправить код", systemImage: "square.and.arrow.up") }
                    }.frame(maxWidth: .infinity)
                }
                Section("Что видит партнёр") {
                    Toggle("Месячные и прогноз", isOn: .constant(true)).disabled(true)
                    Toggle("Фертильность и овуляция", isOn: $store.share.showFertility)
                    Toggle("Настроение и самочувствие", isOn: $store.share.showMood)
                    Toggle("Секс-отметки", isOn: $store.share.showSex)
                    TextField("Как к тебе обращаться (необязательно)", text: $store.share.ownerName)
                }
                Section {
                    Button("Сменить код") { confirmChange = true }
                    Button("Обновить сейчас") { store.pushNow() }
                    if let s = store.syncStatus { Text(s).font(.footnote).foregroundStyle(Theme.subtle) }
                    else if let t = store.lastSync { Text("Обновлено \(t.fmt("HH:mm"))").font(.footnote).foregroundStyle(Theme.subtle) }
                }
            }
        }
        .navigationTitle("Партнёр").tint(Theme.coral)
        .confirmationDialog("Сменить код?", isPresented: $confirmChange, titleVisibility: .visible) {
            Button("Сменить", role: .destructive) { store.changeCode() }
        } message: { Text("Старый код перестанет работать, партнёру нужно ввести новый.") }
        .confirmationDialog("Выключить доступ?", isPresented: $confirmOff, titleVisibility: .visible) {
            Button("Выключить", role: .destructive) { store.disableSharing() }
        } message: { Text("Данные на сервере будут удалены.") }
    }
}
