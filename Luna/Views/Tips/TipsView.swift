import SwiftUI

/// Библиотека статей по рубрикам, как во Flo.
struct TipsView: View {
    @AppStorage("luna.bookmarks") private var saved = ""
    @State private var onlySaved = false
    @Environment(Router.self) private var router

    private var ids: Set<String> { Set(saved.split(separator: ",").map(String.init)) }

    func toggle(_ id: String) {
        var s = ids
        if s.contains(id) { s.remove(id) } else { s.insert(id) }
        saved = s.sorted().joined(separator: ",")
        Haptic.tap()
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Button { router.sheet = .assistant } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "sparkles").font(.title2).foregroundStyle(Theme.violet)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Спросить ассистента").font(.roundedStyle(.headline)).foregroundStyle(Theme.ink)
                                Text("Ответы по твоему циклу и самочувствию").font(.footnote).foregroundStyle(Theme.subtle)
                            }
                            Spacer(); Image(systemName: "chevron.right").foregroundStyle(Theme.subtle)
                        }
                        .card(14, radius: 20)
                    }.buttonStyle(.plain)

                    if onlySaved && ids.isEmpty {
                        EmptyState(icon: "bookmark", title: "Пока нет сохранённых", hint: "Нажми на закладку на карточке или в статье.").card()
                    }
                    ForEach(Articles.categories, id: \.self) { c in
                        let items = Articles.list(in: c).filter { !onlySaved || ids.contains($0.id) }
                        if !items.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(c).font(.roundedStyle(.title3, .bold)).foregroundStyle(Theme.ink)
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 12) {
                                        ForEach(items) { a in
                                            NavigationLink(value: a) { card(a) }.buttonStyle(.plain)
                                                // закладка поверх ссылки, иначе нажатие уходит в навигацию
                                                .overlay(alignment: .topTrailing) { bookmark(a) }
                                        }
                                    }.padding(.vertical, 4)
                                }
                                .scrollClipDisabled()
                            }
                        }
                    }
                    Text("Информация общая и не заменяет консультацию врача.")
                        .font(.footnote).foregroundStyle(Theme.subtle).frame(maxWidth: .infinity, alignment: .center)
                }
                .frame(maxWidth: 560).frame(maxWidth: .infinity)
                .padding(.horizontal, 20).padding(.bottom, 24)
            }
            .background(Theme.bg)
            .navigationTitle("Советы")
            .navigationDestination(for: Article.self) { a in ArticleView(article: a, saved: ids.contains(a.id)) { toggle(a.id) } }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { onlySaved.toggle(); Haptic.select() } label: {
                        Image(systemName: onlySaved ? "bookmark.fill" : "bookmark")
                    }.accessibilityLabel("Сохранённые")
                }
            }
        }
    }

    private func card(_ a: Article) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: a.icon).font(.system(size: 54)).foregroundStyle(.white.opacity(0.92))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                Text(a.title).font(.roundedStyle(.subheadline, .bold)).foregroundStyle(.white)
                    .lineLimit(3).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            }
        .padding(14)
        .frame(width: 180, height: 230)
        .background(LinearGradient(colors: [a.color, a.color.opacity(0.62)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func bookmark(_ a: Article) -> some View {
        Button { toggle(a.id) } label: {
            Image(systemName: ids.contains(a.id) ? "bookmark.fill" : "bookmark").font(.subheadline).foregroundStyle(.white).padding(10)
        }.buttonStyle(.plain).accessibilityLabel(ids.contains(a.id) ? "Убрать из закладок" : "В закладки")
    }
}
