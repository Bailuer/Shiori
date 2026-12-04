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
    static let lightGlass: Glass = .regular.tint(.white.opacity(0.2)).interactive()
    /// A little bounce; more would squeeze the tab circle into a pill when it springs back.
    private let morph = Animation.spring(duration: 0.45, bounce: 0.2)

    private var studyOpen: Bool { app.tab == .home && !app.tabsExpanded }

    private var showsTabs: Bool {
        switch app.tab {
        case .home: app.tabsExpanded
        case .kana, .library: true
        case .search: false
        }
    }

    var body: some View {
        GlassEffectContainer(spacing: 14) {
            HStack(spacing: 0) {
                tabs
                // Always here: when the tabs or the search field grow, they squeeze it into a drop
                // that melts into the glass, and it swells back out when they shrink.
                StudyCapsule(glass: glass, open: studyOpen)
                    .padding(.leading, studyOpen ? 14 : 0)
                search
                    .padding(.leading, 14)
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 2)
    }

    // MARK: Tabs

    /// One glass shape that stretches between the collapsed circle and the full tab capsule.
    /// (Swapping a circle view for a capsule view with the same glassEffectID didn't morph: the
    /// circle shrank to a dot while the capsule grew out of the middle.)
    private var tabs: some View {
        ZStack(alignment: .leading) {
            if showsTabs {
                tabRow
                    .transition(.opacity)
            } else {
                tabCircle
                    .transition(.opacity)
            }
        }
        .frame(width: showsTabs ? nil : Self.height, height: Self.height)
        .clipShape(.capsule)
        .glassEffect(Self.lightGlass, in: .capsule)
        .glassEffectID("tabs", in: glass)
    }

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
                // the icon slides to its place in the row instead of fading out next to a copy of itself
                .matchedGeometryEffect(id: "icon-\(shown)", in: selection)
                .frame(width: Self.height, height: Self.height)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(app.tab == .search ? "返回" : "标签")
    }

    private var tabRow: some View {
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
                            .matchedGeometryEffect(id: "icon-\(t)", in: selection)
                        Text(t.label).font(.system(size: 10, weight: .medium))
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
    }

    // MARK: Search

    /// Like `tabs`: one glass shape that stretches from the circle into the search field.
    private var search: some View {
        let open = app.tab == .search
        return ZStack(alignment: .trailing) {
            if open {
                searchField
                    .transition(.opacity)
            } else {
                searchCircle
                    .transition(.opacity)
            }
        }
        .frame(width: open ? nil : Self.height, height: Self.height)
        .clipShape(.capsule)
        .glassEffect(Self.lightGlass, in: .capsule)
        .glassEffectID("search", in: glass)
    }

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
                .matchedGeometryEffect(id: "icon-search", in: selection)
                .frame(width: Self.height, height: Self.height)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("搜索")
    }

    private var searchField: some View {
        @Bindable var app = app
        return HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .matchedGeometryEffect(id: "icon-search", in: selection)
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
        .task {
            // let the circle finish stretching into the field before the keyboard comes up
            try? await Task.sleep(for: .milliseconds(280))
            searchFocused = true
        }
    }
}

/// 开始学习. Closed, it shrinks to nothing between its neighbours, taking on their tint and dropping
/// its label on the way, so it reads as a drop of the same glass being absorbed rather than a
/// separate button left behind.
private struct StudyCapsule: View {
    let glass: Namespace.ID
    let open: Bool
    @Environment(AppModel.self) private var app
    @Environment(StudyStore.self) private var store

    var body: some View {
        Button {
            app.start(.auto, store: store)
        } label: {
            // the glass is sized by this clear shape; the label sits on it at its natural size,
            // so while the shape squeezes or swells the text stays centred instead of sliding
            Color.clear
                .frame(maxWidth: open ? .infinity : 0)
                .frame(height: open ? ShioriBar.height : 0)
                .overlay {
                    Label("开始学习", systemImage: "play.fill")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(.black)
                        .lineLimit(1)
                        .fixedSize()
                        .opacity(open ? 1 : 0)
                        // gone at once when squeezed; back only once there is room for it
                        .animation(open ? .easeOut(duration: 0.25).delay(0.15) : nil, value: open)
                }
                .clipShape(.capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .glassEffect(open ? .regular.tint(.white.opacity(0.4)).interactive() : ShioriBar.lightGlass, in: .capsule)
        .glassEffectID("study", in: glass)
        .allowsHitTesting(open)
        .accessibilityHidden(!open)
        .contextMenu {
            Button("弱项练习", systemImage: "scope") { app.start(.weak, store: store) }
            Button("只练易混假名", systemImage: "arrow.left.arrow.right") { app.start(.confusion, store: store) }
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
