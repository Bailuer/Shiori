import SwiftUI

/// Full-bleed Unsplash photo (swipe left/right to change it), laid out like an Apple Music album page:
/// big title, subtitle, one capsule Play button flanked by two circles.
struct HomeView: View {
    @Environment(StudyStore.self) private var store
    @Environment(PhotoStore.self) private var photos
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme
    @State private var page: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Spacer(minLength: 0)
            hero
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 18)
        .foregroundStyle(.white)
        .background {
            // in the background so the full-screen pager doesn't change the layout
            PhotoPager(page: $page)
            PhotoScrim()
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 0) {
                Text(Date.now, format: .dateTime.month().day().weekday(.wide))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                Text("栞")
                    .font(KanaFont.mincho(46, bold: true))
                    .shadow(color: .black.opacity(0.25), radius: 8, y: 2)
            }
            Spacer()
            if store.streak > 0 {
                Label("\(store.streak)日連続", systemImage: "flame.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.horizontal, 12)
                    .frame(height: 34)
                    .glassEffect(.regular.interactive(), in: .capsule)
                    .padding(.top, 6)
            }
        }
        .padding(.top, 4)
    }

    // MARK: Hero

    private var hero: some View {
        let items = store.bookItems
        let settled = items.filter { store.proficiency($0.id) >= .familiar }.count
        let started = items.filter { store.record($0.id) != nil }.count
        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Menu {
                    Picker("教材", selection: Binding(get: { store.book }, set: { store.book = $0 })) {
                        ForEach(Book.allCases) { b in Text(b.title).tag(b) }
                    }
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(store.book.title)
                            .font(.system(size: 36, weight: .bold))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 17, weight: .bold))
                            .opacity(0.75)
                    }
                    .foregroundStyle(.white)
                }
                Text(store.book.subtitle)
                    .font(.system(size: 18))
                    .foregroundStyle(.white.opacity(0.88))
                Text("習熟 \(settled) · 学習済み \(started) / \(items.count)")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(.top, 2)
            }
            .shadow(color: .black.opacity(0.3), radius: 10, y: 2)

            MasteryStrip(items: items)
                .frame(height: 6)

            controls

            todayLine
            credit
        }
    }

    private var controls: some View {
        GlassEffectContainer(spacing: 16) {
            HStack(spacing: 16) {
                Button {
                    app.start(.weak, store: store)
                } label: {
                    Image(systemName: "scope")
                        .font(.system(size: 21, weight: .semibold))
                        .frame(width: 58, height: 58)
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
                .accessibilityLabel("弱点ドリル")

                Button {
                    app.start(.auto, store: store)
                } label: {
                    Label("学習を始める", systemImage: "play.fill")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .frame(height: 58)
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.tint(.white.opacity(0.92)).interactive(), in: .capsule)

                Button {
                    withAnimation(.smooth(duration: 0.75)) { page = (page ?? 0) + 1 }
                } label: {
                    Image(systemName: "shuffle")
                        .font(.system(size: 20, weight: .semibold))
                        .frame(width: 58, height: 58)
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
                .accessibilityLabel("写真を変える")
            }
        }
    }

    private var todayLine: some View {
        let t = store.today
        var parts: [String] = []
        if store.dueCount > 0 { parts.append("復習 \(store.dueCount)") }
        if store.newAvailableToday > 0 { parts.append("新規 \(store.newAvailableToday)") }
        if !store.confusionPairs.isEmpty { parts.append("混同 \(store.confusionPairs.count)組") }
        if t.reviewed > 0 { parts.append("今日 \(t.reviewed)問") }
        return Text(parts.isEmpty ? "今日の分は完了。▶ で自由に練習できます" : parts.joined(separator: "  ·  "))
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(.white.opacity(0.8))
            .frame(maxWidth: .infinity)
    }

    private var credit: some View {
        let p = photos.current
        var name = AttributedString(p.author)
        name.link = p.profileURL
        var site = AttributedString("Unsplash")
        site.link = ShioriPhoto.unsplashURL
        var text = AttributedString("Photo: ") + name + AttributedString(" / ") + site
        if let loc = p.location, !loc.isEmpty { text += AttributedString(" · \(loc)") }
        return Text(text)
            .font(.system(size: 11))
            .foregroundStyle(.white.opacity(0.7))
            .tint(.white.opacity(0.9))
            .frame(maxWidth: .infinity)
            .contentTransition(.opacity)
            .animation(.smooth, value: p.id)
    }
}

/// The photos behind the home screen. Swipe left/right to page through them;
/// the list repeats so there is no end in either direction.
struct PhotoPager: View {
    @Binding var page: Int?
    @Environment(PhotoStore.self) private var photos
    @State private var width: CGFloat = 402
    private static let copies = 200

    var body: some View {
        let list = photos.all
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(0..<(list.count * Self.copies), id: \.self) { i in
                    let photo = list[i % list.count]
                    PhotoPage(photo: photo, initial: photos.cachedImage(for: photo))
                        .containerRelativeFrame([.horizontal, .vertical])
                        .clipped()
                        .overlay(alignment: .leading) { EdgeShadow(viewWidth: width) }
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollIndicators(.hidden)
        .scrollPosition(id: $page)
        .scrollEdgeEffectHidden(true, for: .all)
        .ignoresSafeArea()
        .background(.black)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .onAppear { if page == nil { page = start(list) } }
        .onChange(of: page) { _, p in
            if let p, !list.isEmpty { photos.select(p % list.count) }
        }
        .onChange(of: list.count) { page = start(photos.all) }
        .onChange(of: photos.current) { _, shown in
            // e.g. "新しい写真を取得" jumped to a new photo
            if let p = page, !list.isEmpty, list[p % list.count] != shown { page = start(list) }
        }
    }

    private func start(_ list: [ShioriPhoto]) -> Int {
        list.count * Self.copies / 2 + photos.currentIndex
    }
}

/// One photo. Like a navigation push: the photo on the right always follows the finger, while the
/// one on the left drifts at 30% speed (parallax) and dims, as if it sits underneath.
private struct PhotoPage: View {
    let photo: ShioriPhoto
    @Environment(PhotoStore.self) private var photos
    @State private var image: UIImage?

    init(photo: ShioriPhoto, initial: UIImage?) {
        self.photo = photo
        _image = State(initialValue: initial)
    }

    var body: some View {
        Color.black
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.35), value: image != nil)
            .visualEffect { content, proxy in
                let x = proxy.frame(in: .scrollView(axis: .horizontal)).minX
                let under = min(max(-x / max(proxy.size.width, 1), 0), 1)
                return content
                    .offset(x: max(-x, 0) * 0.7)
                    .brightness(-under * 0.3)
            }
            .task(id: photo.id) {
                if image == nil { image = await photos.image(for: photo) }
            }
    }
}

/// Soft shadow just left of a page, cast on the photo underneath while this one slides over it.
/// Fades in only once the page has moved onto the screen.
private struct EdgeShadow: View {
    let viewWidth: CGFloat
    private static let size: CGFloat = 44

    var body: some View {
        LinearGradient(colors: [.clear, .black.opacity(0.32)], startPoint: .leading, endPoint: .trailing)
            .frame(width: Self.size)
            .visualEffect { [viewWidth] content, proxy in
                let pageX = proxy.frame(in: .scrollView(axis: .horizontal)).minX
                return content.opacity(min(max((viewWidth - pageX) / 80, 0), 1))
            }
            .offset(x: -Self.size)
            .allowsHitTesting(false)
    }
}

/// Gradients over the photo so the white text stays readable. Doesn't take touches.
struct PhotoScrim: View {
    var body: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [.black.opacity(0.42), .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: 220)
            Spacer()
            LinearGradient(colors: [.clear, .black.opacity(0.35), .black.opacity(0.7)],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: 520)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

/// Thin bar showing how a book's kana are spread across proficiency levels.
struct MasteryStrip: View {
    let items: [KanaItem]
    var onDark = true
    @Environment(StudyStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        GeometryReader { g in
            HStack(spacing: 2) {
                ForEach(Array(Proficiency.allCases.reversed())) { p in
                    let n = store.count(p, in: items)
                    if n > 0 {
                        Capsule()
                            .fill(color(p))
                            .frame(width: max(3, (g.size.width - 12) * CGFloat(n) / CGFloat(max(items.count, 1))))
                    }
                }
            }
        }
    }

    private func color(_ p: Proficiency) -> Color {
        if p == .new { return onDark ? .white.opacity(0.22) : theme.ink.opacity(0.1) }
        return onDark ? .white.opacity(0.35 + 0.65 * p.heat) : theme.accent.opacity(0.2 + 0.8 * p.heat)
    }
}
