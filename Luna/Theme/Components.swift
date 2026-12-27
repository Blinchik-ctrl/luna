import SwiftUI

/// Перенос чипов по строкам.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    func makeCache(subviews: Subviews) -> [CGSize] { subviews.map { $0.sizeThatFits(.unspecified) } }
    func updateCache(_ cache: inout [CGSize], subviews: Subviews) { cache = makeCache(subviews: subviews) }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout [CGSize]) -> CGSize {
        let w = proposal.width ?? 320
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0
        for sz in cache {
            if x + sz.width > w, x > 0 { x = 0; y += rowH + spacing; rowH = 0 }
            x += sz.width + spacing; rowH = max(rowH, sz.height)
        }
        return CGSize(width: w, height: y + rowH)
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout [CGSize]) {
        var x = b.minX, y = b.minY, rowH: CGFloat = 0
        for (s, sz) in zip(subviews, cache) {
            if x + sz.width > b.maxX, x > b.minX { x = b.minX; y += rowH + spacing; rowH = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: .unspecified)
            x += sz.width + spacing; rowH = max(rowH, sz.height)
        }
    }
}

/// Чип с иконкой; выбранный заливается цветом категории.
struct Chip: View {
    let title: String
    var icon: String? = nil
    let color: Color
    let selected: Bool
    let action: () -> Void
    var body: some View {
        Button {
            Haptic.select(); action()
        } label: {
            HStack(spacing: 6) {
                if let icon { Image(systemName: icon).symbolEffect(.bounce, value: selected) }
                Text(title)
            }
            .font(.roundedStyle(.subheadline, .medium))
            .padding(.horizontal, 12).padding(.vertical, 8)
            .foregroundStyle(selected ? Color.white : Theme.ink)
            .background(selected ? color : Theme.cardAlt, in: Capsule())
            .overlay(Capsule().stroke(selected ? .clear : Theme.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .animation(.spring(duration: 0.3), value: selected)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct SectionTitle: View {
    let text: String; var icon: String? = nil; var color: Color = Theme.subtle
    var body: some View {
        Label { Text(text).font(.roundedStyle(.headline)) } icon: { if let icon { Image(systemName: icon).foregroundStyle(color) } }
            .foregroundStyle(Theme.ink)
    }
}

/// Дружелюбное пустое состояние.
struct EmptyState: View {
    let icon: String; let title: String; let hint: String
    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle().fill(Theme.coral.opacity(0.12)).frame(width: 96, height: 96)
                Image(systemName: "moon.stars.fill").font(.system(size: 30)).foregroundStyle(Theme.violet).offset(x: -22, y: -22)
                Image(systemName: icon).font(.system(size: 40)).foregroundStyle(Theme.coral)
            }
            Text(title).font(.roundedStyle(.headline)).foregroundStyle(Theme.ink)
            Text(hint).font(.subheadline).foregroundStyle(Theme.subtle).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity).padding(20)
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var color: Color = Theme.coral
    func makeBody(configuration c: Configuration) -> some View {
        c.label
            .font(.roundedStyle(.headline))
            .foregroundStyle(.white)
            .padding(.horizontal, 22).padding(.vertical, 14)
            .frame(maxWidth: .infinity)
            .background(LinearGradient(colors: [color, color.opacity(0.8)], startPoint: .top, endPoint: .bottom), in: Capsule())
            .shadow(color: color.opacity(0.4), radius: 10, y: 5)
            .scaleEffect(c.isPressed ? 0.96 : 1)
            .animation(.spring(duration: 0.3, bounce: 0.5), value: c.isPressed)
    }
}

/// Дробное число с запятой или точкой.
struct NumberField: View {
    let title: String; let unit: String
    let range: ClosedRange<Double>
    @Binding var value: Double?
    @State private var text = ""
    @FocusState private var focused: Bool
    var body: some View {
        HStack {
            Text(title).foregroundStyle(Theme.ink)
            Spacer()
            TextField("—", text: $text)
                .keyboardType(.decimalPad).multilineTextAlignment(.trailing).focused($focused)
                .frame(width: 80, height: 44)
                .onChange(of: text) { _, t in value = Double(t.replacingOccurrences(of: ",", with: ".")).flatMap { range.contains($0) ? $0 : nil } }
            Text(unit).foregroundStyle(Theme.subtle)
        }
        .onAppear { text = value.map { String(format: "%g", $0).replacingOccurrences(of: ".", with: ",") } ?? "" }
    }
}
