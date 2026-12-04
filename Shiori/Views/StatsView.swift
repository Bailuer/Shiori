import Charts
import SwiftUI

/// The 统计 tab. Everything is on this one page instead of behind rows: numbers and the last week
/// first, then how well the kana and words are known, the mix-ups, favourites and recent kana.
/// Settings sit behind the gear; the kana book is picked on the home page.
struct StatsView: View {
    @Environment(StudyStore.self) private var store
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme
    @State private var opened: KanaItem?
    @State private var openedWord: Vocab?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    overview
                    chart
                    levels
                    words
                    confusion
                    starred
                    recent
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 30)
            }
            .scrollEdgeEffectStyle(.soft, for: .all)
            .background { ThemeBackground(theme: theme, showDunes: false, showMoon: false) }
            .navigationTitle("统计")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        SettingsView()
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("设置")
                }
            }
        }
        .sheet(item: $opened) { KanaDetailSheet(item: $0).themed().environment(store) }
        .sheet(item: $openedWord) { WordDetailSheet(word: $0).themed().environment(store) }
    }

    private func title(_ text: String) -> some View {
        Text(text).font(.system(size: 18, weight: .medium)).foregroundStyle(theme.ink)
    }

    // MARK: Numbers

    private var overview: some View {
        let t = store.today
        return Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 20) {
            GridRow {
                stat("今天答题", "\(t.reviewed)", "题", "checkmark.circle", .orange)
                stat("今天学习时长", "\(Int(t.seconds / 60))", "分钟", "clock", .pink)
            }
            GridRow {
                stat("正确率", store.overallAccuracy.map { "\(Int(($0 * 100).rounded()))" } ?? "–", "%", "target", .green)
                stat("平均反应时间", store.averageReaction.map { String(format: "%.1f", $0) } ?? "–", "秒", "bolt", .yellow)
            }
            GridRow {
                stat("学过的假名", "\(store.totalLearned)", "个", "character.book.closed", .blue)
                stat("学过的单词", "\(store.wordsStarted)", "个", "text.book.closed", .teal)
            }
            GridRow {
                stat("熟练的单词", "\(store.wordsSettled)", "个", "checkmark.seal", .mint)
                stat("累计学习时长", "\(Int(store.totalSeconds / 60))", "分钟", "clock.fill", .purple)
            }
        }
        .contentCard(theme)
    }

    private func stat(_ title: String, _ value: String, _ unit: String, _ icon: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: icon)
                .font(.system(size: 13, weight: .regular))
                .foregroundStyle(theme.ink)
                .labelStyle(TintedIconLabel(color: color))
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value).font(.system(size: 34, weight: .regular, design: .rounded))
                Text(unit).font(.system(size: 12)).foregroundStyle(theme.secondaryInk)
            }
            .foregroundStyle(theme.ink)
            .padding(.leading, 28)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var chart: some View {
        let data = store.lastDays(7)
        return VStack(alignment: .leading, spacing: 12) {
            title("最近 7 天")
            Chart {
                ForEach(data, id: \.date) { d in
                    BarMark(x: .value("日期", d.date, unit: .day), y: .value("数量", d.stat.correct))
                        .foregroundStyle(by: .value("类型", "答对"))
                    BarMark(x: .value("日期", d.date, unit: .day), y: .value("数量", d.stat.reviewed - d.stat.correct))
                        .foregroundStyle(by: .value("类型", "答错"))
                }
            }
            .chartForegroundStyleScale(["答对": theme.accent, "答错": theme.accent.opacity(0.3)])
            .chartXAxis {
                AxisMarks(values: .stride(by: .day)) { _ in
                    AxisValueLabel(format: .dateTime.weekday(.narrow))
                }
            }
            .frame(height: 150)
        }
        .contentCard(theme)
    }

    // MARK: Kana and words

    private var levels: some View {
        VStack(alignment: .leading, spacing: 12) {
            title("假名掌握程度（\(store.book.title)）")
            HeatLegend(items: store.bookItems)
                .padding(-14)
            Text("阶段：初识 → 辨认（选择）→ 回忆（输入）→ 阅读（单词）")
                .font(.system(size: 12))
                .foregroundStyle(theme.secondaryInk)
        }
        .contentCard(theme)
    }

    /// The word book's progress, with the full word list one tap away.
    private var words: some View {
        let lib = VocabLibrary.shared
        let started = store.wordsStarted
        return NavigationLink {
            WordBookView()
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 14) {
                    VocabBookCover(book: lib.book, width: 54)
                    VStack(alignment: .leading, spacing: 4) {
                        title("单词本")
                        Text(lib.book.title).font(.system(size: 13)).foregroundStyle(theme.secondaryInk)
                        Text("已学 \(started) / \(lib.words.count)　熟练 \(store.wordsSettled)")
                            .font(.system(size: 13, design: .rounded))
                            .foregroundStyle(theme.secondaryInk)
                        if store.dueWordCount > 0 {
                            Text("待复习 \(store.dueWordCount)")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(theme.accent)
                        }
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(theme.secondaryInk)
                }
                ProgressLine(value: Double(started) / Double(max(lib.words.count, 1)))
            }
            .contentCard(theme)
        }
        .buttonStyle(.plain)
    }

    // MARK: Mix-ups

    private var confusion: some View {
        let pairs = store.confusionPairs
        let wordPairs = store.wordConfusionPairs
        let empty = pairs.isEmpty && wordPairs.isEmpty
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                title("易混淆组合")
                Spacer()
                if !empty {
                    Text("\(pairs.count + wordPairs.count) 组")
                        .font(.system(size: 13, design: .rounded))
                        .foregroundStyle(theme.secondaryInk)
                }
            }
            Text(empty ? "答错过的组合会记在这里，练习中会自动出辨别题。"
                       : "你真正答错过的组合。练习中会自动出辨别题，答得又快又对，记录就会慢慢减少。")
                .font(.system(size: 12))
                .foregroundStyle(theme.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(wordPairs, id: \.pair.id) { entry in
                WordConfusionRow(pair: entry.pair, stat: entry.stat)
            }
            if !pairs.isEmpty {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 2), spacing: 8) {
                    ForEach(pairs.indices, id: \.self) { i in
                        pairChip(pairs[i].a, pairs[i].b, count: pairs[i].stat.count)
                    }
                }
            }
            if !empty {
                Button {
                    app.start(.confusion, store: store)
                } label: {
                    Label("只练易混淆的", systemImage: "play.fill")
                        .font(.system(size: 17, weight: .medium))
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                }
                .buttonStyle(.glassProminent)
                .padding(.top, 4)
            }
        }
        .contentCard(theme)
    }

    private func pairChip(_ a: KanaItem, _ b: KanaItem, count: Int) -> some View {
        HStack(spacing: 8) {
            Text(a.kana).font(KanaFont.font(store.prefs.fontStyle, size: 24))
            Image(systemName: "arrow.left.arrow.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(theme.secondaryInk)
            Text(b.kana).font(KanaFont.font(store.prefs.fontStyle, size: 24))
            Spacer(minLength: 4)
            Text("\(count) 次").font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(theme.secondaryInk)
        }
        .foregroundStyle(theme.ink)
        .padding(.horizontal, 12)
        .frame(height: 50)
        .background(theme.ink.opacity(0.05), in: .rect(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    // MARK: Favourites and recent

    private var starred: some View {
        let items = store.starred.compactMap { KanaLibrary.shared.item($0) }.sorted { $0.order < $1.order }
        let words = store.starredWords
        return VStack(alignment: .leading, spacing: 12) {
            title("收藏")
            if items.isEmpty && words.isEmpty {
                Text("学习时点右上角的 ☆，就会加到这里。")
                    .font(.system(size: 13))
                    .foregroundStyle(theme.secondaryInk)
            }
            if !words.isEmpty {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                    ForEach(words) { w in
                        Button { openedWord = w } label: { WordChip(word: w) }
                            .buttonStyle(.plain)
                    }
                }
            }
            if !items.isEmpty {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
                    ForEach(items) { item in
                        Button { opened = item } label: { HeatCell(item: item, height: 64) }
                            .buttonStyle(.plain)
                    }
                }
            }
        }
        .contentCard(theme)
    }

    private var recent: some View {
        let recent = store.records.sorted { $0.value.lastSeen > $1.value.lastSeen }
            .compactMap { KanaLibrary.shared.item($0.key) }
            .prefix(15)
        return VStack(alignment: .leading, spacing: 12) {
            title("最近学过的假名")
            if recent.isEmpty {
                Text("还没有学过的假名。从首页的 ▶ 开始吧。")
                    .font(.system(size: 13))
                    .foregroundStyle(theme.secondaryInk)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
                    ForEach(recent) { item in
                        Button { opened = item } label: { HeatCell(item: item, height: 64) }
                            .buttonStyle(.plain)
                    }
                }
            }
        }
        .contentCard(theme)
    }
}

struct TintedIconLabel: LabelStyle {
    let color: Color
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            configuration.icon.foregroundStyle(color).frame(width: 20)
            configuration.title
        }
    }
}


/// One recorded word / kanji mix-up.
struct WordConfusionRow: View {
    let pair: WordConfusion
    let stat: ConfusionStat
    @Environment(StudyStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 14) {
            switch pair {
            case let .words(a, b, d):
                side(a, d)
                Image(systemName: "arrow.left.arrow.right").foregroundStyle(theme.secondaryInk)
                side(b, d)
                Spacer()
                Label(d.label, systemImage: d.icon)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(theme.accent)
            case let .kanji(a, b):
                glyph(String(a))
                Image(systemName: "arrow.left.arrow.right").foregroundStyle(theme.secondaryInk)
                glyph(String(b))
                Spacer()
                Label("字形", systemImage: WordDimension.form.icon)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(theme.accent)
            }
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(stat.count) 次").font(.system(size: 17, weight: .medium, design: .rounded))
                Text("累计 \(stat.total)").font(.system(size: 12)).foregroundStyle(theme.secondaryInk)
            }
            .foregroundStyle(theme.ink)
        }
        .padding(.vertical, 4)
    }

    private func side(_ w: Vocab, _ d: WordDimension) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(w.written).font(KanaFont.font(store.prefs.fontStyle, size: 20, bold: false)).lineLimit(1)
            Text(d == .meaning ? w.meaning : w.reading)
                .font(.system(size: 11)).foregroundStyle(theme.secondaryInk).lineLimit(1)
        }
        .foregroundStyle(theme.ink)
        .frame(maxWidth: 96, alignment: .leading)
    }

    private func glyph(_ k: String) -> some View {
        Text(k).font(KanaFont.font(store.prefs.fontStyle, size: 34)).foregroundStyle(theme.ink).frame(width: 50)
    }
}
