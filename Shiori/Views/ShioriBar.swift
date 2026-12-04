import SwiftUI

/// The bottom bar: tabs, study button and search merged into one Liquid Glass row (Apple Music style).
///
/// - Home: `[tabs (collapsed)] [开始学习] [search]`. Tapping the collapsed tabs expands them,
///   replacing 开始学习; choosing ホーム collapses them again.
/// - 五十音 / ライブラリ: `[ホーム 五十音 ライブラリ] [search]`
/// - Search: `[back to previous tab] [search field]`
struct ShioriBar: View {
    @Environment(AppModel.self) private var app
    @Environment(StudyStore.self) private var store
    @Namespace private var glass
    @Namespace private var selection
    @FocusState private var searchFocused: Bool

    static let height: CGFloat = 58
    /// Liquid Glass darkens itself over dark parts of the photo, which would hide the black icons;
    /// a white tint keeps the bar light on any photo.
    static let lightGlass: Glass = .regular.tint(.white.opacity(0.65)).interactive()
    private let morph = Animation.bouncy(duration: 0.45, extraBounce: 0.05)

    private var showsTabs: Bool {
        switch app.tab {
        case .home: app.tabsExpanded
        case .kana, .library: true
        case .search: false
        }
    }

    var body: some View {
        GlassEffectContainer(spacing: 14) {
            HStack(spacing: 14) {
                if showsTabs {
                    tabCapsule
                } else {
                    tabCircle
                }
                if app.tab == .search {
                    searchField
                } else {
                    if !showsTabs { studyCapsule }
                    searchCircle
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 2)
    }

    // MARK: Tabs

    private var tabCircle: some View {
        let shown = app.tab == .search ? app.lastTab : app.tab
        return Button {
            withAnimation(morph) {
                if app.tab == .search {
                    searchFocused = false
                    app.tab = app.lastTab
                } else {
                    app.tabsExpanded = true
                }
            }
        } label: {
            Image(systemName: shown.icon)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.black)
                .frame(width: Self.height, height: Self.height)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .glassEffect(Self.lightGlass, in: .circle)
        .glassEffectID("tabs", in: glass)
        .accessibilityLabel(app.tab == .search ? "返回" : "标签")
    }

    private var tabCapsule: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.main, id: \.self) { t in
                Button {
                    withAnimation(morph) {
                        app.tab = t
                        app.tabsExpanded = false
                    }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: t.icon).font(.system(size: 19, weight: .semibold))
                        Text(t.label).font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background {
                        if app.tab == t {
                            Capsule()
                                .fill(Color.black.opacity(0.1))
                                .matchedGeometryEffect(id: "selected", in: selection)
                        }
                    }
                    .contentShape(.capsule)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .frame(height: Self.height)
        .glassEffect(Self.lightGlass, in: .capsule)
        .glassEffectID("tabs", in: glass)
    }

    // MARK: Study

    private var studyCapsule: some View {
        Button {
            app.start(.auto, store: store)
        } label: {
            Label("开始学习", systemImage: "play.fill")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.black)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .frame(height: Self.height)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.tint(.white.opacity(0.92)).interactive(), in: .capsule)
        .glassEffectID("study", in: glass)
        .contextMenu {
            Button("弱项练习", systemImage: "scope") { app.start(.weak, store: store) }
            Button("只练易混假名", systemImage: "arrow.left.arrow.right") { app.start(.confusion, store: store) }
        }
    }

    // MARK: Search

    private var searchCircle: some View {
        Button {
            withAnimation(morph) {
                app.lastTab = app.tab
                app.tabsExpanded = false
                app.tab = .search
            }
        } label: {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.black)
                .frame(width: Self.height, height: Self.height)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .glassEffect(Self.lightGlass, in: .circle)
        .glassEffectID("search", in: glass)
        .accessibilityLabel("搜索")
    }

    private var searchField: some View {
        @Bindable var app = app
        return HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("罗马音、假名、单词、中文意思", text: $app.searchQuery)
                .focused($searchFocused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            if !app.searchQuery.isEmpty {
                Button {
                    app.searchQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("清除")
            }
        }
        .font(.system(size: 17))
        .padding(.horizontal, 18)
        .frame(height: Self.height)
        .glassEffect(Self.lightGlass, in: .capsule)
        .glassEffectID("search", in: glass)
        .task {
            // let the circle finish morphing into the field before the keyboard comes up
            try? await Task.sleep(for: .milliseconds(280))
            searchFocused = true
        }
    }
}

extension AppTab {
    /// Tabs shown in the tab capsule (search has its own button)
    static let main: [AppTab] = [.home, .kana, .library]

    var label: String {
        switch self {
        case .home: "首页"
        case .kana: "五十音"
        case .library: "资料库"
        case .search: "搜索"
        }
    }

    var icon: String {
        switch self {
        case .home: "house.fill"
        case .kana: "square.grid.3x3.fill"
        case .library: "books.vertical.fill"
        case .search: "magnifyingglass"
        }
    }
}
