import SwiftUI

/// Apple Music–style shell: floating Liquid Glass tab bar, a separate search button,
/// and a "now learning" accessory that continues today's practice from any tab.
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
        .tabViewBottomAccessory {
            NowLearningBar()
        }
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

/// The mini-player: what's waiting today, with play (continue) and forward (weak-spot drill).
struct NowLearningBar: View {
    @Environment(StudyStore.self) private var store
    @Environment(PhotoStore.self) private var photos
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme

    var body: some View {
        let due = store.dueCount
        let new = store.newAvailableToday
        let next = store.nextNewItem()
        HStack(spacing: 12) {
            ZStack {
                if let t = photos.thumb {
                    Image(uiImage: t).resizable().scaledToFill()
                } else {
                    theme.accent
                }
                Color.black.opacity(0.18)
                Text(next?.kana ?? "栞")
                    .font(KanaFont.mincho(next.map { $0.kana.count > 1 ? 13 : 18 } ?? 18, bold: true))
                    .foregroundStyle(.white)
            }
            .frame(width: 34, height: 34)
            .clipShape(.rect(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 1) {
                Text(due + new > 0 ? "学習を続ける" : "今日の分は完了")
                    .font(.system(size: 15, weight: .semibold))
                    .lineLimit(1)
                Text(subtitle(due: due, new: new))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            Button {
                app.start(.auto, store: store)
            } label: {
                Image(systemName: "play.fill").font(.system(size: 20))
                    .frame(width: 36, height: 36)
                    .contentShape(.rect)
            }
            Button {
                app.start(.weak, store: store)
            } label: {
                Image(systemName: "forward.fill").font(.system(size: 19))
                    .frame(width: 36, height: 36)
                    .contentShape(.rect)
            }
            .accessibilityLabel("弱点ドリル")
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .padding(.horizontal, 12)
        .contentShape(.rect)
        .onTapGesture { app.start(.auto, store: store) }
    }

    private func subtitle(due: Int, new: Int) -> String {
        var parts: [String] = []
        if due > 0 { parts.append("復習 \(due)") }
        if new > 0 { parts.append("新規 \(new)") }
        let c = store.confusionPairs.count
        if c > 0 { parts.append("混同 \(c)") }
        return parts.isEmpty ? "▶ で弱点を練習" : parts.joined(separator: " · ")
    }
}
