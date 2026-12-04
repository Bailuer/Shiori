import SwiftUI

struct SettingsView: View {
    @Environment(StudyStore.self) private var store
    @Environment(PhotoStore.self) private var photos
    @Environment(\.theme) private var theme
    @State private var confirmReset = false

    /// First theme tile: colours taken from the current home photo
    private var photoThemeTile: some View {
        let selected = store.prefs.followPhoto
        let t = photos.palette.map(Theme.photo)
        return Button {
            withAnimation(.smooth) { store.prefs.followPhoto = true }
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    if let thumb = photos.thumb {
                        Image(uiImage: thumb).resizable().scaledToFill()
                    } else if let t {
                        MeshGradient(width: 3, height: 3, points: [
                            [0, 0], [0.5, 0], [1, 0], [0, 0.5], [0.5, 0.5], [1, 0.5], [0, 1], [0.5, 1], [1, 1],
                        ], colors: t.mesh)
                    }
                    Text("写真").font(KanaFont.mincho(17)).foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.4), radius: 3)
                }
                .frame(width: 76, height: 100)
                .clipShape(.rect(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(selected ? (t?.accent ?? theme.accent) : .clear, lineWidth: 3))
                Text("しゃしん").font(.system(size: 10)).foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.plain)
    }

    var body: some View {
        @Bindable var store = store
        Form {
            Section {
                Picker("1ラウンドの問題数", selection: $store.prefs.roundSize) {
                    ForEach([10, 20, 30, 50], id: \.self) { Text("\($0)問").tag($0) }
                }
                Picker("1日の新しいかな", selection: $store.prefs.dailyNew) {
                    ForEach([5, 10, 15, 20, 30], id: \.self) { Text("\($0)個").tag($0) }
                }
                Picker("1日の新しい単語", selection: $store.prefs.dailyNewWords) {
                    ForEach([5, 10, 15, 20, 30], id: \.self) { Text("\($0)語").tag($0) }
                }
                Toggle("自動で発音", isOn: $store.prefs.autoPlay)
            } header: {
                Text("学習")
            } footer: {
                Text("次に何を練習するかは、記憶の状態から自動で決まります。復習、新しいかな、新しい単語、まちがえやすい組み合わせが混ざって出題されます。")
            }

            Section {
                Toggle("ローマ字 → かな", isOn: $store.prefs.modeReverse)
                Toggle("音声 → かな", isOn: $store.prefs.modeListening)
                Toggle("単語を読む", isOn: $store.prefs.modeWords)
                Toggle("単語の聞き取り", isOn: $store.prefs.modeDictation)
                Toggle("ひらがな ↔ カタカナ", isOn: $store.prefs.modeCounterpart)
                Toggle("単語帳（JLPT N5）", isOn: $store.prefs.modeVocab)
            } header: {
                Text("出題形式")
            } footer: {
                Text("「かな → 読み」「読みを入力」「まちがえやすいかな」は常に出題されます。単語帳は、読みのかなを覚えた単語から字形、読み、意味の3つに分けて出題されます。")
            }

            Section("かなのフォント") {
                Picker("フォント", selection: $store.prefs.fontStyle) {
                    ForEach(KanaFontStyle.allCases) { s in Text(s.label).tag(s) }
                }
                .pickerStyle(.segmented)
                HStack {
                    Spacer()
                    Text("あいうえお アイウエオ").font(KanaFont.font(store.prefs.fontStyle, size: 26))
                    Spacer()
                }
                .padding(.vertical, 4)
            }

            Section {
                ScrollView(.horizontal) {
                    HStack(spacing: 12) {
                        photoThemeTile
                        ForEach(Theme.all) { t in
                            Button {
                                withAnimation(.smooth) {
                                    store.prefs.themeID = t.id
                                    store.prefs.followPhoto = false
                                }
                            } label: {
                                VStack(spacing: 6) {
                                    MeshGradient(width: 3, height: 3, points: [
                                        [0, 0], [0.5, 0], [1, 0], [0, 0.5], [0.5, 0.5], [1, 0.5], [0, 1], [0.5, 1], [1, 1],
                                    ], colors: t.mesh)
                                    .overlay { Text(t.name).font(KanaFont.mincho(17)).foregroundStyle(t.ink) }
                                    .frame(width: 76, height: 100)
                                    .clipShape(.rect(cornerRadius: 14, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .strokeBorder(!store.prefs.followPhoto && t.id == store.prefs.themeID ? t.accent : .clear,
                                                      lineWidth: 3))
                                    Text(t.reading).font(.system(size: 10)).foregroundStyle(.secondary)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 6)
                }
                .scrollIndicators(.hidden)
            } header: {
                Text("テーマ")
            } footer: {
                Text("「写真」を選ぶと、ホームの写真に合わせて背景とアクセントの色が変わります。ほかは日本の伝統色です。")
            }

            Section {
                LabeledContent("現在の音声", value: Speaker.shared.voiceDescription)
                VStack(alignment: .leading) {
                    Text("話す速さ")
                    Slider(value: $store.prefs.speechRate, in: 0.25...0.6) {
                        Text("話す速さ")
                    } minimumValueLabel: {
                        Image(systemName: "tortoise")
                    } maximumValueLabel: {
                        Image(systemName: "hare")
                    } onEditingChanged: { editing in
                        if !editing {
                            Speaker.shared.rate = Float(store.prefs.speechRate)
                            Speaker.shared.speak("あいうえお")
                        }
                    }
                }
            } header: {
                Text("発音")
            } footer: {
                if !Speaker.shared.hasHighQualityVoice {
                    Text("より自然な発音にするには：設定 → アクセシビリティ → 読み上げコンテンツ → 声 → 日本語 で「Kyoko（拡張）」または「O-ren（プレミアム）」をダウンロードしてください。アプリに戻ると自動で切り替わります。")
                } else {
                    Text("高品質の日本語音声を使用中です。")
                }
            }

            Section {
                LabeledContent("Unsplash API", value: photos.hasAPIKey ? "接続済み" : "未設定")
                if photos.hasAPIKey {
                    LabeledContent("取得済みの写真", value: "\(photos.fetchedCount)枚")
                    Button {
                        Task { await photos.refreshIfNeeded(force: true) }
                    } label: {
                        HStack {
                            Text("新しい写真を取得")
                            if photos.fetching { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(photos.fetching)
                }
                if let s = photos.status {
                    Text(s).foregroundStyle(.red)
                }
            } header: {
                Text("ホームの写真")
            } footer: {
                if photos.hasAPIKey {
                    Text("Unsplash から日本の写真を数日ごとに取得します。")
                } else {
                    Text("Config/Secrets.xcconfig に UNSPLASH_ACCESS_KEY を設定すると、Unsplash から新しい写真を取得します。未設定の間は同梱の写真を使います。")
                }
            }

            Section {
                Button("学習記録をすべてリセット", role: .destructive) { confirmReset = true }
                    .confirmationDialog("学習記録、ブックマーク、統計をすべて消去しますか？この操作は取り消せません。",
                                        isPresented: $confirmReset, titleVisibility: .visible) {
                        Button("消去", role: .destructive) { store.resetAll() }
                    }
            }
        }
        .scrollContentBackground(.hidden)
        .background { ThemeBackground(theme: theme, showDunes: false, showMoon: false) }
        .navigationTitle("設定")
    }
}
