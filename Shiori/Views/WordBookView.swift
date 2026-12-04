import SwiftUI

// MARK: - 単語帳 (mastery view)

/// JLPT N5: overall progress, a heat legend per dimension (字形 / 読み / 意味), and every word
/// with its three dimension squares. Nothing here chooses what to study — words come up in practice
/// by themselves once their kana are known.
struct WordBookView: View {
    @Environment(StudyStore.self) private var store
    @Environment(\.theme) private var theme
    @State private var filter: Filter = .learning
    @State private var opened: Vocab?

    enum Filter: String, CaseIterable, Identifiable {
        case learning = "学习中", weak = "薄弱", upcoming = "未学习", all = "全部"
        var id: String { rawValue }
    }

    private var lib: VocabLibrary { .shared }

    var body: some View {
        let words = filtered
        List {
            Section {
                header
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                ForEach(WordDimension.learningOrder) { d in
                    DimensionLegend(dimension: d)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                }
            }
            Section {
                if words.isEmpty {
                    Text(emptyText)
                        .font(.system(size: 14))
                        .foregroundStyle(theme.secondaryInk)
                        .padding(.vertical, 12)
                        .listRowBackground(Color.clear)
                }
                ForEach(words) { w in
                    Button { opened = w } label: { VocabRow(word: w) }
                        .buttonStyle(.plain)
                        .listRowBackground(Color.clear)
                }
            } header: {
                Picker("显示", selection: $filter) {
                    ForEach(Filter.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.vertical, 8)
                .textCase(nil)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background { ThemeBackground(theme: theme, showDunes: false, showMoon: false) }
        .navigationTitle(lib.book.title)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $opened) { WordDetailSheet(word: $0).themed().environment(store) }
    }

    private var filtered: [Vocab] {
        switch filter {
        case .all: lib.words
        case .learning: lib.words.filter { store.isIntroduced($0) }
            .sorted { store.proficiency($0) != store.proficiency($1) ? store.proficiency($0) < store.proficiency($1) : $0.order < $1.order }
        case .weak: lib.words.filter { store.isIntroduced($0) && store.proficiency($0) <= .fragile && !store.isWordMastered($0) }
        case .upcoming: lib.words.filter { !store.isIntroduced($0) }
            .sorted { store.isUnlocked($0) != store.isUnlocked($1) ? store.isUnlocked($0) : $0.order < $1.order }
        }
    }

    private var emptyText: String {
        switch filter {
        case .learning: "还没有单词。随着假名学会，能读的单词会自动出题。"
        case .weak: "没有薄弱的单词。"
        case .upcoming: "所有单词都学过了。"
        case .all: ""
        }
    }

    private var header: some View {
        let started = store.wordsStarted
        let settled = store.wordsSettled
        let ready = store.unlockedNewWords
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 16) {
                VocabBookCover(book: lib.book, width: 96)
                VStack(alignment: .leading, spacing: 6) {
                    Text(lib.book.title).font(.system(size: 22, weight: .regular))
                    Text(lib.book.subtitle).font(.system(size: 14)).foregroundStyle(theme.secondaryInk)
                    Text("已学 \(started) / \(lib.words.count)　熟练 \(settled)")
                        .font(.system(size: 13, weight: .regular, design: .rounded))
                        .foregroundStyle(theme.secondaryInk)
                    if store.dueWordCount > 0 || ready > 0 {
                        Text([store.dueWordCount > 0 ? "待复习 \(store.dueWordCount)" : nil,
                              ready > 0 ? "待出题 \(ready) 个" : nil].compactMap { $0 }.joined(separator: "　"))
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(theme.accent)
                    }
                }
                .foregroundStyle(theme.ink)
            }
            ProgressLine(value: Double(started) / Double(max(lib.words.count, 1)))
            Text("读音里的假名都学会了的单词，会自动混进练习。字形、读音、意思分别记录，各自按反应速度决定掌握程度。")
                .font(.system(size: 13))
                .foregroundStyle(theme.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 8)
    }
}

/// One dimension across the whole book: how many words sit at each proficiency level.
struct DimensionLegend: View {
    let dimension: WordDimension
    @Environment(StudyStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        let total = store.wordCount(dimension)
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(dimension.label, systemImage: dimension.icon)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(theme.ink)
                Spacer()
                Text("\(total) 个").font(.system(size: 12, design: .rounded)).foregroundStyle(theme.secondaryInk)
            }
            HStack(spacing: 4) {
                ForEach(Proficiency.allCases) { p in
                    VStack(spacing: 5) {
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(heatColor(p, theme))
                            .frame(height: 22)
                            .overlay {
                                Text("\(store.count(p, dimension: dimension))")
                                    .font(.system(size: 12, weight: .medium, design: .rounded))
                                    .foregroundStyle(p.heat >= 0.5 ? .white : theme.ink.opacity(0.7))
                            }
                        Text(p.label)
                            .font(.system(size: 10.5))
                            .foregroundStyle(theme.secondaryInk)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
            }
            Text(dimension.explanation).font(.system(size: 12)).foregroundStyle(theme.secondaryInk)
        }
        .contentCard(theme, padding: 14)
    }
}

struct VocabRow: View {
    let word: Vocab
    @Environment(StudyStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        let introduced = store.isIntroduced(word)
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                if word.written != word.reading {
                    Text(word.reading).font(.system(size: 11)).foregroundStyle(theme.secondaryInk)
                }
                HStack(spacing: 4) {
                    Text(word.written).font(KanaFont.font(store.prefs.fontStyle, size: 21, bold: false))
                    if store.starred.contains(word.unitID) {
                        Image(systemName: "star.fill").font(.system(size: 9)).foregroundStyle(.yellow)
                    }
                }
            }
            Spacer(minLength: 8)
            Text(word.meaning)
                .font(.system(size: 14))
                .foregroundStyle(theme.ink.opacity(0.8))
                .lineLimit(1)
                .multilineTextAlignment(.trailing)
            if introduced {
                DimensionDots(word: word, size: 18)
            } else if !store.isUnlocked(word) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(theme.secondaryInk)
                    .frame(width: 60)
                    .accessibilityLabel("学会假名后才会出题")
            } else {
                Text("待出题")
                    .font(.system(size: 11, weight: .regular))
                    .foregroundStyle(theme.accent)
                    .frame(width: 60)
            }
        }
        .foregroundStyle(theme.ink)
        .padding(.vertical, 2)
        .contentShape(.rect)
    }
}

struct VocabBookCover: View {
    let book: VocabBook
    var width: CGFloat = 96
    @Environment(\.theme) private var theme

    var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [theme.ink.opacity(0.85), theme.accent.opacity(0.9)], startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle().fill(.white.opacity(0.14)).frame(width: width * 0.9).offset(x: width * 0.4, y: width * 0.6)
            VStack(alignment: .leading, spacing: 2) {
                Text("WORDS").font(.system(size: width * 0.12, weight: .heavy)).tracking(1)
                Spacer()
                Text("単語").font(KanaFont.mincho(width * 0.2, bold: true))
                Text(book.coverLabel).font(.system(size: width * 0.3, weight: .heavy, design: .rounded))
            }
            .foregroundStyle(.white)
            .padding(width * 0.1)
        }
        .frame(width: width, height: width * 1.3)
        .clipShape(.rect(cornerRadius: 8))
        .shadow(color: .black.opacity(0.15), radius: 5, y: 2)
    }
}

// MARK: - Word detail

struct WordDetailSheet: View {
    let word: Vocab
    @Environment(StudyStore.self) private var store
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                ThemeBackground(theme: theme, showDunes: false, showMoon: false)
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        header
                        meaningCard
                        if store.isIntroduced(word) {
                            ForEach(word.dimensions) { d in WordMemoryCard(word: word, dimension: d) }
                            masteryButton
                        } else {
                            Label(store.isUnlocked(word) ? "还没学过，会在练习中自动出现。"
                                  : "读音里的假名都学会后，会在练习中出现。",
                                  systemImage: store.isUnlocked(word) ? "clock" : "lock")
                                .font(.system(size: 14))
                                .foregroundStyle(theme.secondaryInk)
                                .contentCard(theme, padding: 16)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 24)
                }
                .scrollIndicators(.hidden)
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("关闭", systemImage: "xmark") { dismiss() }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    let starred = store.starred.contains(word.unitID)
                    Button(starred ? "取消收藏" : "加入收藏", systemImage: starred ? "star.fill" : "star") {
                        store.toggleStar(word.unitID)
                    }
                    .tint(starred ? .yellow : theme.ink)
                    Button("发音", systemImage: "speaker.wave.2") { Speaker.shared.speak(word.speechText) }
                }
            }
        }
        .presentationDetents([.large])
        .onAppear { if store.prefs.autoPlay { Speaker.shared.speak(word.speechText) } }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            WordHeading(word: word, size: 80)
            HStack(spacing: 8) {
                Text(word.posLabel)
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(theme.ink.opacity(0.65))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(theme.ink.opacity(0.07), in: .capsule)
                Text(word.romaji).font(.system(size: 15, design: .rounded)).foregroundStyle(theme.secondaryInk)
                Spacer()
                if store.isIntroduced(word) { DimensionDots(word: word, size: 22) }
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
    }

    private var meaningCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(word.meaning)
                .font(.system(size: 24, weight: .regular))
                .foregroundStyle(theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            if !word.parts.isEmpty {
                Divider().opacity(0.4)
                KanaBreakdown(word: word)
            }
            let similar = VocabLibrary.shared.sharingKanji(word).prefix(6)
            if !similar.isEmpty {
                Divider().opacity(0.4)
                VStack(alignment: .leading, spacing: 6) {
                    Text("用同一个汉字的单词").font(.system(size: 13, weight: .medium)).foregroundStyle(theme.accent)
                    ForEach(Array(similar)) { o in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(o.written).font(KanaFont.font(store.prefs.fontStyle, size: 17, bold: false))
                            Text(o.reading).font(.system(size: 12)).foregroundStyle(theme.secondaryInk)
                            Spacer()
                            Text(o.meaning).font(.system(size: 13)).foregroundStyle(theme.ink.opacity(0.75)).lineLimit(1)
                        }
                    }
                }
            }
        }
        .contentCard(theme)
    }

    @ViewBuilder
    private var masteryButton: some View {
        if store.isWordMastered(word) {
            Button("取消「斩」（重新出题）") { store.unmasterWord(word) }
                .font(.system(size: 14))
                .frame(maxWidth: .infinity)
        } else {
            Button("斩（已经会了，不再出题）") { store.markWordMastered(word) }
                .font(.system(size: 14))
                .frame(maxWidth: .infinity)
        }
    }
}

/// What the memory system knows about one dimension of a word.
struct WordMemoryCard: View {
    let word: Vocab
    let dimension: WordDimension
    @Environment(StudyStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        if let r = store.record(word, dimension) {
            let p = r.proficiency
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Label(dimension.label, systemImage: dimension.icon)
                        .font(.system(size: 15, weight: .medium))
                    Text(p.label)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(p.heat >= 0.5 ? .white : theme.ink)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(heatColor(p, theme), in: .capsule)
                    Spacer()
                    Text("阶段：\(Stage.label(r.stage))").font(.system(size: 13, weight: .regular))
                }
                HStack(spacing: 0) {
                    metric("正确率", r.accuracy.map { "\(Int(($0 * 100).rounded()))%" } ?? "–")
                    metric("平均反应", r.averageTime.map { String(format: "%.1f 秒", $0) } ?? "–")
                    metric("下次复习", nextReview(r))
                }
                let partners = store.partners(of: word.key(dimension))
                if !partners.isEmpty {
                    HStack(spacing: 6) {
                        Text("曾混淆的对象").font(.system(size: 13)).foregroundStyle(theme.secondaryInk)
                        ForEach(partners.prefix(3), id: \.self) { id in
                            Text(confusionLabel(id))
                                .font(KanaFont.font(store.prefs.fontStyle, size: 15, bold: false))
                                .lineLimit(1)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(Color.hex(0xEF4B3C).opacity(0.12), in: .rect(cornerRadius: 8))
                        }
                    }
                }
            }
            .foregroundStyle(theme.ink)
            .contentCard(theme, padding: 16)
        }
    }

    private func metric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 12)).foregroundStyle(theme.secondaryInk)
            Text(value).font(.system(size: 19, weight: .regular, design: .rounded))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func nextReview(_ r: MemoryRecord) -> String {
        if r.mastered { return "无" }
        let cal = Calendar.current
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: .now), to: cal.startOfDay(for: r.due)).day ?? 0
        return days <= 0 ? "今天" : (days == 1 ? "明天" : "\(days) 天后")
    }
}
