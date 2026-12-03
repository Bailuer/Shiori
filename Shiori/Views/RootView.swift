import SwiftUI

/// Apple Music–style shell: floating Liquid Glass tab bar with a separate search button.
struct RootView: View {
    @Environment(StudyStore.self) private var store
    @Environment(PhotoStore.self) private var photos
    @Environment(AppModel.self) private var app

    var body: some View {
        @Bindable var app = app
        TabView(selection: $app.tab) {
            Tab("ホーム", systemImage: "house.fill", value: AppTab.home) {
                HomeView()
            }
            Tab("五十音", systemImage: "square.grid.3x3.fill", value: AppTab.kana) {
                KanaMapView()
            }
            Tab("ライブラリ", systemImage: "books.vertical.fill", value: AppTab.library) {
                LibraryView()
            }
            Tab(value: AppTab.search, role: .search) {
                SearchView()
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .tabViewSearchActivation(.searchTabSelection)
        .fullScreenCover(item: $app.session) { s in
            PracticeView(session: s)
                .themed()
                .environment(store)
                .environment(photos)
                .environment(app)
                .environment(\.locale, Locale(identifier: "ja_JP"))
        }
        .overlay(alignment: .top) {
            if let t = app.toast {
                Toast(text: t)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
    }
}
