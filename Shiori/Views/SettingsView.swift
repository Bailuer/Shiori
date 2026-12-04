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
                    Text("照片").font(KanaFont.mincho(17)).foregroundStyle(.white)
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
                Picker("每轮题数", selection: $store.prefs.roundSize) {
                    ForEach([10, 20, 30, 50], id: \.self) { Text("\($0) 题").tag($0) }
                }
                Picker("每天新假名", selection: $store.prefs.dailyNew) {
                    ForEach([5, 10, 15, 20, 30], id: \.self) { Text("\($0) 个").tag($0) }
                }
                Picker("每天新单词", selection: $store.prefs.dailyNewWords) {
                    ForEach([5, 10, 15, 20, 30], id: \.self) { Text("\($0) 个").tag($0) }
                }
                Toggle("自动发音", isOn: $store.prefs.autoPlay)
            } header: {
                Text("学习")
            } footer: {
                Text("下一题练什么，由记忆状态自动决定。复习、新假名、新单词和易混淆组合会混在一起出。当天要复习的超过 80 个时，新内容减半；超过 150 个时，当天暂停新内容。")
            }

            Section {
                Picker("复习强度", selection: $store.prefs.retention) {
                    Text("轻松").tag(0.85)
                    Text("标准").tag(0.9)
                    Text("冲刺").tag(0.95)
                }
                .pickerStyle(.segmented)
            } header: {
                Text("复习周期")
            } footer: {
                Text(retentionNote(store.prefs.retention))
            }

            Section {
                Toggle("罗马音 → 假名", isOn: $store.prefs.modeReverse)
                Toggle("听音 → 假名", isOn: $store.prefs.modeListening)
                Toggle("读单词", isOn: $store.prefs.modeWords)
                Toggle("单词听写", isOn: $store.prefs.modeDictation)
                Toggle("平假名 ↔ 片假名", isOn: $store.prefs.modeCounterpart)
                Toggle("单词本（JLPT N5）", isOn: $store.prefs.modeVocab)
            } header: {
                Text("题型")
            } footer: {
                Text("「假名 → 读音」「输入读音」「易混假名」一直会出。单词本里，读音的假名都会了的单词才会出，分字形、读音、意思三项考。")
            }

            Section("假名字体") {
                Picker("字体", selection: $store.prefs.fontStyle) {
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
                Text("主题")
            } footer: {
                Text("选「照片」时，背景和强调色会跟着首页照片变；其他是日本传统色。")
            }

            Section {
                LabeledContent("当前语音", value: Speaker.shared.voiceDescription)
                VStack(alignment: .leading) {
                    Text("语速")
                    Slider(value: $store.prefs.speechRate, in: 0.25...0.6) {
                        Text("语速")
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
                Text("发音")
            } footer: {
                if !Speaker.shared.hasHighQualityVoice {
                    Text("想让发音更自然：设置 → 辅助功能 → 朗读内容 → 声音 → 日语，下载「Kyoko（增强）」或「O-ren（高级）」，回到 App 后会自动切换。")
                } else {
                    Text("正在使用高质量日语语音。")
                }
            }

            Section {
                LabeledContent("Unsplash API", value: photos.hasAPIKey ? "已连接" : "未设置")
                if photos.hasAPIKey {
                    LabeledContent("已获取的照片", value: "\(photos.fetchedCount) 张")
                    Button {
                        Task { await photos.refreshIfNeeded(force: true) }
                    } label: {
                        HStack {
                            Text("获取新照片")
                            if photos.fetching { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(photos.fetching)
                }
                if let s = photos.status {
                    Text(s).foregroundStyle(.red)
                }
            } header: {
                Text("首页照片")
            } footer: {
                if photos.hasAPIKey {
                    Text("每隔几天从 Unsplash 获取一批日本照片。")
                } else {
                    Text("在 Config/Secrets.xcconfig 里设置 UNSPLASH_ACCESS_KEY 后，会从 Unsplash 获取新照片；没设置时使用自带的照片。")
                }
            }

            Section {
                Button("重置全部学习记录", role: .destructive) { confirmReset = true }
                    .confirmationDialog("要清除全部学习记录、收藏和统计吗？此操作无法撤销。",
                                        isPresented: $confirmReset, titleVisibility: .visible) {
                        Button("清除", role: .destructive) { store.resetAll() }
                    }
            }
        }
        .scrollContentBackground(.hidden)
        .background { ThemeBackground(theme: theme, showDunes: false, showMoon: false) }
        .navigationTitle("设置")
    }

    private func retentionNote(_ r: Double) -> String {
        let base = "每个假名和单词都按 FSRS 记忆模型安排：在预计快要记不住的时候再考，答得又对又快，间隔就拉得更长。"
        switch r {
        case ..<0.875: return base + "轻松：复习时约 85% 还记得，间隔约为标准的 2 倍，复习少，适合时间不多的时候。"
        case ..<0.925: return base + "标准：复习时约 90% 还记得，复习量和记忆效果最平衡。"
        default: return base + "冲刺：复习时约 95% 还记得，间隔不到标准的一半，复习量多很多，适合考试前。"
        }
    }
}
