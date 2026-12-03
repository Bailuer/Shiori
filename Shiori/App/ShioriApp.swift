import SwiftUI

@main
struct ShioriApp: App {
    @State private var store = StudyStore()
    @State private var photos = PhotoStore()
    @State private var app = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .themed()
                .environment(store)
                .environment(photos)
                .environment(app)
                .environment(\.locale, Locale(identifier: "ja_JP"))
                .onChange(of: store.prefs.speechRate, initial: true) { _, rate in
                    Speaker.shared.rate = Float(rate)
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { Speaker.shared.refreshVoice() }
                    if phase == .background { store.save() }
                }
                .task { Speaker.shared.warmUp() }
        }
    }
}

enum AppTab: Hashable { case home, kana, library, search }

@Observable
final class AppModel {
    var tab: AppTab = .home
    /// Tab to return to when leaving search
    var lastTab: AppTab = .home
    /// On home the tabs are folded into one circle; tapping it expands them in place of 学習を始める
    var tabsExpanded = false
    var searchQuery = ""
    var session: PracticeSession?
    var toast: String?
    @ObservationIgnored private var toastTask: Task<Void, Never>?

    func start(_ focus: PracticeFocus = .auto, store: StudyStore) {
        if let s = PracticeSession(store: store, focus: focus) {
            session = s
        } else {
            flash(focus == .confusion ? "まちがえやすい組み合わせはまだありません"
                  : "今日の学習はすべて終わりました 🎉")
        }
    }

    func flash(_ text: String) {
        toastTask?.cancel()
        withAnimation(.spring) { toast = text }
        toastTask = Task {
            try? await Task.sleep(for: .seconds(2.4))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut) { toast = nil }
        }
    }
}
