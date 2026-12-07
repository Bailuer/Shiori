import SwiftUI

@main
struct ShioriApp: App {
    @State private var store = StudyStore()
    @State private var photos = PhotoStore()
    @State private var app = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // The default bold navigation titles look heavy in Chinese (PingFang), so use lighter ones.
        let bar = UINavigationBar.appearance()
        bar.largeTitleTextAttributes = [.font: UIFont.systemFont(ofSize: 32, weight: .regular)]
        bar.titleTextAttributes = [.font: UIFont.systemFont(ofSize: 17, weight: .medium)]
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .themed()
                .environment(store)
                .environment(photos)
                .environment(app)
                .environment(\.locale, Locale(identifier: "zh_Hans_CN"))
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

enum AppTab: Hashable { case home, kana, stats, search }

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
            let note = switch focus {
            case .confusion: "还没有易混淆的组合"
            case .weak: "还没有可以练的弱项"
            case .auto: "今天的学习都完成了"
            }
            flash(note)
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
