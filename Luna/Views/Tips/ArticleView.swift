import SwiftUI

struct ArticleView: View {
    let article: Article
    let saved: Bool
    let toggle: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ZStack {
                    LinearGradient(colors: [article.color, article.color.opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    Image(systemName: article.icon).font(.system(size: 72)).foregroundStyle(.white.opacity(0.92))
                }
                .frame(height: 170)
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))

                Text(article.category.uppercased()).font(.caption.weight(.semibold)).foregroundStyle(article.color)
                Text(article.title).font(.roundedStyle(.title, .bold)).foregroundStyle(Theme.ink)
                ForEach(Array(article.body.enumerated()), id: \.offset) { _, p in
                    Text(p).font(.body).foregroundStyle(Theme.ink).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                }
                Text("Информация общая и не заменяет консультацию врача.")
                    .font(.footnote).foregroundStyle(Theme.subtle).padding(.top, 8)
            }
            .frame(maxWidth: 560).frame(maxWidth: .infinity)
            .padding(.horizontal, 20).padding(.bottom, 32)
        }
        .background(Theme.bg)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(action: toggle) { Image(systemName: saved ? "bookmark.fill" : "bookmark") }.accessibilityLabel("В закладки")
            }
        }
    }
}
