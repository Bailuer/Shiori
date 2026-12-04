import SwiftUI

/// App shell: the four screens, with one merged Liquid Glass bar at the bottom (see `ShioriBar`).
/// Screens stay alive while hidden, so each keeps its scroll position and navigation.
struct RootView: View {
    @Environment(StudyStore.self) private var store
    @Environment(PhotoStore.self) private var photos
    @Environment(AppModel.self) private var app

    var body: some View {
        @Bindable var app = app
        ZStack {
            screen(.home) { HomeView() }
            screen(.kana) { KanaMapView() }
            screen(.library) { LibraryView() }
            screen(.search) { SearchView() }
        }
        .safeAreaBar(edge: .bottom) { ShioriBar() }
        .fullScreenCover(item: $app.session) { s in
            PracticeView(session: s)
                .themed()
                .environment(store)
                .environment(photos)
                .environment(app)
                .environment(\.locale, Locale(identifier: "zh_Hans_CN"))
        }
        .overlay(alignment: .top) {
            if let t = app.toast {
                Toast(text: t)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
    }

    private func screen(_ tab: AppTab, @ViewBuilder content: () -> some View) -> some View {
        let shown = app.tab == tab
        return content()
            .opacity(shown ? 1 : 0)
            .allowsHitTesting(shown)
            .accessibilityHidden(!shown)
            .animation(.easeInOut(duration: 0.18), value: shown)
    }
}
