import Charts
import SwiftUI

/// The 统计 tab. Everything is on this one page instead of behind rows: today's rings, the last
/// week, all-time totals, then how well the kana and words are known, the mix-ups, favourites and
/// recent kana.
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
                    todayCard
                    week
                    totals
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

    // MARK: Today

    private static let green = Color.hex(0x34C759)
    private static let teal = Color.hex(0x30B0C7)

    /// Fitness-style rings: today's work done (outer) and today's accuracy (inner).
    private var todayCard: some View {
        let t = store.today
        let (done, due, fresh) = store.todayProgress
        let total = done + due + fresh
        let progress = total == 0 ? 1 : Double(done) / Double(total)
        let accuracy: Double? = t.reviewed == 0 ? nil : Double(t.correct) / Double(t.reviewed)
        let reaction: Double? = t.rtN == 0 ? nil : t.rtSum / Double(t.rtN)
        return VStack(alignment: .leading, spacing: 16) {
            title("今天")
            HStack(spacing: 24) {
                ZStack {
                    Ring(value: progress, color: theme.accent, lineWidth: 17)
                    Ring(value: accuracy ?? 0, color: Self.green, lineWidth: 17)
                        .padding(21)
                }
                .frame(width: 132, height: 132)
                VStack(alignment: .leading, spacing: 12) {
                    ringValue("完成", "\(done)", "/ \(total)", theme.accent)
                    ringValue("正确率", accuracy.map { "\(Int(($0 * 100).rounded()))" } ?? "–", "%", Self.green)
                    HStack(spacing: 16) {
                        small("用时", "\(Int(t.seconds / 60))", "分钟")
                        small("反应", reaction.map { String(format: "%.1f", $0) } ?? "–", "秒")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .contentCard(theme)
    }

    private func ringValue(_ label: String, _ value: String, _ unit: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label).font(.system(size: 13)).foregroundStyle(theme.secondaryInk)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value).font(.system(size: 28, weight: .semibold, design: .rounded)).foregroundStyle(color)
                Text(unit).font(.system(size: 13, design: .rounded)).foregroundStyle(theme.secondaryInk)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func small(_ label: String, _ value: String, _ unit: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label).font(.system(size: 12)).foregroundStyle(theme.secondaryInk)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value).font(.system(size: 17, weight: .medium, design: .rounded)).foregroundStyle(theme.ink)
                Text(unit).font(.system(size: 11)).foregroundStyle(theme.secondaryInk)
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Last 7 days

    private var week: some View {
        let data = store.lastDays(7)
        let answers = data.reduce(0) { $0 + $1.stat.reviewed }
        let correct = data.reduce(0) { $0 + $1.stat.correct }
        let minutes = Int(data.reduce(0) { $0 + $1.stat.seconds } / 60)
        let activeDays = data.filter { $0.stat.reviewed > 0 }.count
        let average = activeDays == 0 ? 0 : Double(answers) / Double(activeDays)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                title("最近 7 天")
                Spacer()
                Text("学了 \(activeDays) 天").font(.system(size: 13)).foregroundStyle(theme.secondaryInk)
            }
            HStack(spacing: 0) {
                small("答题", "\(answers)", "题")
                    .frame(maxWidth: .infinity, alignment: .leading)
                small("正确率", answers == 0 ? "–" : "\(Int((Double(correct) / Double(answers) * 100).rounded()))", "%")
                    .frame(maxWidth: .infinity, alignment: .leading)
                small("用时", "\(minutes)", "分钟")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Chart {
                ForEach(data, id: \.date) { d in
                    // all answers as a pale bar, the correct ones drawn over it from the bottom
                    BarMark(x: .value("日期", d.date, unit: .day), y: .value("题数", d.stat.reviewed),
                            width: .ratio(0.5), stacking: .unstacked)
                        .foregroundStyle(theme.accent.opacity(0.22))
                        .clipShape(.rect(cornerRadius: 6))
                        .annotation(position: .top, spacing: 3) {
                            if d.stat.reviewed > 0 {
                                Text("\(d.stat.reviewed)")
                                    .font(.system(size: 10, weight: .medium, design: .rounded))
                                    .foregroundStyle(theme.secondaryInk)
                            }
                        }
                    BarMark(x: .value("日期", d.date, unit: .day), y: .value("题数", d.stat.correct),
                            width: .ratio(0.5), stacking: .unstacked)
                        .foregroundStyle(theme.accent.gradient)
                        .clipShape(.rect(cornerRadius: 6))
                }
                if average > 0 {
                    RuleMark(y: .value("平均", average))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 4]))
                        .foregroundStyle(theme.ink.opacity(0.3))
                }
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .day)) { v in
                    AxisValueLabel {
                        if let d = v.as(Date.self) {
                            Text(Calendar.current.isDateInToday(d) ? "今天" : d.formatted(.dateTime.weekday(.narrow)))
                                .font(.system(size: 11))
                        }
                    }
                }
            }
            .chartYAxis {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) {
                    AxisGridLine().foregroundStyle(theme.ink.opacity(0.08))
                    AxisValueLabel().font(.system(size: 10))
                }
            }
            .frame(height: 160)
            HStack(spacing: 14) {
                legendDot(theme.accent, "答对")
                legendDot(theme.accent.opacity(0.22), "答错")
                if average > 0 {
                    HStack(spacing: 5) {
                        Rectangle().fill(theme.ink.opacity(0.3)).frame(width: 12, height: 1.5)
                        Text("每天平均").font(.system(size: 11)).foregroundStyle(theme.secondaryInk)
                    }
                }
            }
        }
        .contentCard(theme)
    }

    private func legendDot(_ color: Color, _ label: String) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 3).fill(color).frame(width: 10, height: 10)
            Text(label).font(.system(size: 11)).foregroundStyle(theme.secondaryInk)
        }
    }

    // MARK: All time

    private var totals: some View {
        let kanaTotal = KanaLibrary.shared.items.count
        let wordTotal = VocabLibrary.shared.words.count
        return VStack(alignment: .leading, spacing: 16) {
            title("累计")
            HStack(spacing: 0) {
                gauge("假名", store.totalLearned, of: kanaTotal, theme.accent)
                gauge("单词", store.wordsStarted, of: wordTotal, Self.teal)
                gauge("熟练单词", store.wordsSettled, of: wordTotal, Self.green)
            }
            Rectangle().fill(theme.ink.opacity(0.08)).frame(height: 0.7)
            HStack(spacing: 0) {
                small("正确率", store.overallAccuracy.map { "\(Int(($0 * 100).rounded()))" } ?? "–", "%")
                    .frame(maxWidth: .infinity, alignment: .leading)
                small("平均反应", store.averageReaction.map { String(format: "%.1f", $0) } ?? "–", "秒")
                    .frame(maxWidth: .infinity, alignment: .leading)
                small("学习时长", "\(Int(store.totalSeconds / 60))", "分钟")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .contentCard(theme)
    }

    private func gauge(_ label: String, _ n: Int, of total: Int, _ color: Color) -> some View {
        let value = total == 0 ? 0 : Double(n) / Double(total)
        return VStack(spacing: 8) {
            Ring(value: value, color: color, lineWidth: 8)
                .frame(width: 70, height: 70)
                .overlay {
                    Text("\(Int((value * 100).rounded()))%")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(theme.ink)
                }
            VStack(spacing: 1) {
                Text(label).font(.system(size: 12)).foregroundStyle(theme.secondaryInk)
                Text("\(n) / \(total)").font(.system(size: 13, weight: .medium, design: .rounded)).foregroundStyle(theme.ink)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    // MARK: Kana and words

    /// Donut of the current kana book by level, with the counts beside it.
    private var levels: some View {
        let items = store.bookItems
        let counts = Proficiency.allCases.map { (level: $0, n: store.count($0, in: items)) }
        let started = items.count - store.count(.new, in: items)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                title("假名掌握程度")
                Spacer()
                Text(store.book.title).font(.system(size: 13)).foregroundStyle(theme.secondaryInk)
            }
            HStack(spacing: 22) {
                // strongest first, so the coloured part runs clockwise from the top and 未学习 closes the ring
                Chart(counts.reversed().filter { $0.n > 0 }, id: \.level) { c in
                    SectorMark(angle: .value("数量", c.n), innerRadius: .ratio(0.66), angularInset: 1)
                        .cornerRadius(4)
                        .foregroundStyle(c.level == .new ? theme.ink.opacity(0.08) : heatColor(c.level, theme))
                }
                .chartLegend(.hidden)
                .frame(width: 132, height: 132)
                .overlay {
                    VStack(spacing: 0) {
                        Text("\(started)").font(.system(size: 26, weight: .semibold, design: .rounded))
                        Text("/ \(items.count)").font(.system(size: 12, design: .rounded)).foregroundStyle(theme.secondaryInk)
                    }
                    .foregroundStyle(theme.ink)
                }
                VStack(spacing: 6) {
                    ForEach(counts.reversed(), id: \.level) { c in
                        HStack(spacing: 8) {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(c.level == .new ? theme.ink.opacity(0.12) : heatColor(c.level, theme))
                                .frame(width: 11, height: 11)
                            Text(c.level.label).font(.system(size: 13)).foregroundStyle(theme.ink)
                            Spacer()
                            Text("\(c.n)").font(.system(size: 13, weight: .medium, design: .rounded))
                                .foregroundStyle(c.n == 0 ? theme.secondaryInk : theme.ink)
                        }
                    }
                }
            }
            Text("根据正确率和反应时间判断，答得越快越准，等级越高。")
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

/// One Fitness-style ring, filled clockwise from the top.
struct Ring: View {
    let value: Double
    let color: Color
    var lineWidth: CGFloat = 14

    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.16), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.002, min(value, 1)))
                .stroke(color.gradient, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .padding(lineWidth / 2)
        .animation(.smooth(duration: 0.6), value: value)
    }
}
