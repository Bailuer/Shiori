import Charts
import SwiftUI

/// Apple Music "Library": tinted icons, large rows with chevrons, then recently studied kana.
struct LibraryView: View {
    @Environment(StudyStore.self) private var store
    @Environment(\.theme) private var theme
    @State private var opened: KanaItem?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    row("教材", "books.vertical", detail: store.book.title) { BookPickerView() }
                    row("単語帳", "character.book.closed",
                        detail: "\(store.wordsStarted) / \(VocabLibrary.shared.words.count)") { WordBookView() }
                    row("ブックマーク", "star", detail: store.starred.isEmpty ? nil : "\(store.starred.count)") { StarredView() }
                    row("まちがえやすい組み合わせ", "arrow.left.arrow.right",
                        detail: store.allConfusionCount == 0 ? nil : "\(store.allConfusionCount)組") { ConfusionView() }
                    row("統計", "chart.bar.xaxis") { StatsView() }
                    row("発音と表記のルール", "text.book.closed") { RuleNotesView() }
                    row("設定", "gearshape") { SettingsView() }
                }
                .listRowBackground(Color.clear)

                Section {
                    recentGrid
                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 24, trailing: 16))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                } header: {
                    Text("最近学習したかな")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(theme.ink)
                        .textCase(nil)
                        .padding(.top, 18)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background { ThemeBackground(theme: theme, showDunes: false, showMoon: false) }
            .navigationTitle("ライブラリ")
        }
        .sheet(item: $opened) { KanaDetailSheet(item: $0).themed().environment(store) }
    }

    private func row<D: View>(_ title: String, _ icon: String, detail: String? = nil,
                              @ViewBuilder destination: @escaping () -> D) -> some View {
        NavigationLink(destination: destination) {
            HStack(spacing: 16) {
                Image(systemName: icon)
                    .font(.system(size: 22))
                    .foregroundStyle(theme.accent)
                    .frame(width: 32)
                Text(title)
                    .font(.system(size: 20))
                    .foregroundStyle(theme.ink)
                Spacer()
                if let detail {
                    Text(detail).font(.system(size: 15)).foregroundStyle(theme.secondaryInk)
                }
            }
            .padding(.vertical, 8)
        }
    }

    @ViewBuilder
    private var recentGrid: some View {
        let recent = store.records.sorted { $0.value.lastSeen > $1.value.lastSeen }
            .compactMap { KanaLibrary.shared.item($0.key) }
            .prefix(12)
        if recent.isEmpty {
            Text("まだ学習したかなはありません。ホームの ▶ から始めましょう。")
                .font(.system(size: 15))
                .foregroundStyle(theme.secondaryInk)
                .padding(.vertical, 12)
        } else {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                ForEach(recent) { item in
                    Button { opened = item } label: { KanaTile(item: item) }
                        .buttonStyle(.plain)
                }
            }
        }
    }
}

/// Album-art-like square for one kana
struct KanaTile: View {
    let item: KanaItem
    @Environment(StudyStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        let p = store.proficiency(item.id)
        VStack(alignment: .leading, spacing: 6) {
            ZStack {
                LinearGradient(colors: [theme.accent.opacity(0.25 + 0.6 * p.heat), theme.accent.opacity(0.1 + 0.4 * p.heat)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                Text(item.kana)
                    .font(KanaFont.font(store.prefs.fontStyle, size: item.kana.count > 1 ? 34 : 46))
                    .foregroundStyle(p.heat >= 0.5 ? .white : theme.ink)
            }
            .aspectRatio(1, contentMode: .fit)
            .clipShape(.rect(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 0) {
                Text(item.romaji).font(.system(size: 14, weight: .medium)).foregroundStyle(theme.ink)
                Text(p.label).font(.system(size: 12)).foregroundStyle(theme.secondaryInk)
            }
        }
    }
}

// MARK: - 教材

struct BookPickerView: View {
    @Environment(StudyStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        List {
            ForEach(Book.allCases) { b in
                let items = KanaLibrary.shared.items(for: b)
                let started = items.filter { store.record($0.id) != nil }.count
                Button {
                    store.book = b
                } label: {
                    HStack(spacing: 16) {
                        BookCover(book: b, width: 64)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(b.title).font(.system(size: 18, weight: .semibold))
                            Text(b.subtitle).font(.system(size: 13)).foregroundStyle(theme.secondaryInk)
                            Text("\(started) / \(items.count)").font(.system(size: 13, design: .rounded))
                                .foregroundStyle(theme.secondaryInk)
                        }
                        Spacer()
                        if store.book == b {
                            Image(systemName: "checkmark.circle.fill").font(.title2).foregroundStyle(theme.accent)
                        }
                    }
                    .foregroundStyle(theme.ink)
                    .padding(.vertical, 6)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .listRowBackground(Color.clear)
            }
            Section {
                ForEach(VocabBook.allCases) { b in
                    NavigationLink { WordBookView() } label: {
                        HStack(spacing: 16) {
                            VocabBookCover(book: b, width: 64)
                            VStack(alignment: .leading, spacing: 6) {
                                Text(b.title).font(.system(size: 18, weight: .semibold))
                                Text(b.subtitle).font(.system(size: 13)).foregroundStyle(theme.secondaryInk)
                                Text("\(store.wordsStarted) / \(VocabLibrary.shared.words.count)")
                                    .font(.system(size: 13, design: .rounded))
                                    .foregroundStyle(theme.secondaryInk)
                            }
                            Spacer()
                            Text(store.prefs.modeVocab ? "自動" : "オフ")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(store.prefs.modeVocab ? theme.accent : theme.secondaryInk)
                        }
                        .foregroundStyle(theme.ink)
                        .padding(.vertical, 6)
                    }
                    .listRowBackground(Color.clear)
                }
            } header: {
                Text("単語帳").font(.system(size: 20, weight: .bold)).foregroundStyle(theme.ink).textCase(nil)
            } footer: {
                Text("単語は選ばなくても、読みのかなを覚えたものから練習に自動で混ざります。")
                    .font(.system(size: 12)).foregroundStyle(theme.secondaryInk)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background { ThemeBackground(theme: theme, showDunes: false, showMoon: false) }
        .navigationTitle("教材")
    }
}

struct BookCover: View {
    let book: Book
    var width: CGFloat = 96
    @Environment(\.theme) private var theme

    var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [theme.accent, theme.accent.opacity(0.65)], startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle().fill(.white.opacity(0.18)).frame(width: width * 0.9).offset(x: width * 0.35, y: width * 0.55)
            VStack(alignment: .leading, spacing: 2) {
                Text("KANA").font(.system(size: width * 0.13, weight: .heavy)).tracking(1)
                Spacer()
                Text(book.coverGlyph).font(KanaFont.mincho(book == .all ? width * 0.28 : width * 0.4, bold: true))
            }
            .foregroundStyle(.white)
            .padding(width * 0.1)
        }
        .frame(width: width, height: width * 1.3)
        .clipShape(.rect(cornerRadius: 8))
        .shadow(color: .black.opacity(0.15), radius: 5, y: 2)
    }
}

// MARK: - ブックマーク

struct StarredView: View {
    @Environment(StudyStore.self) private var store
    @Environment(\.theme) private var theme
    @State private var opened: KanaItem?

    @State private var openedWord: Vocab?

    var body: some View {
        let items = store.starred.compactMap { KanaLibrary.shared.item($0) }.sorted { $0.order < $1.order }
        let words = store.starredWords
        Group {
            if items.isEmpty && words.isEmpty {
                ContentUnavailableView("ブックマークはまだありません", systemImage: "star",
                                       description: Text("学習中に右上の ☆ をタップすると、ここに追加されます。"))
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if !words.isEmpty {
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                                ForEach(words) { w in
                                    Button { openedWord = w } label: { WordChip(word: w) }
                                        .buttonStyle(.plain)
                                }
                            }
                        }
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
                            ForEach(items) { item in
                                Button { opened = item } label: { HeatCell(item: item, height: 70) }
                                    .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(16)
                }
            }
        }
        .background { ThemeBackground(theme: theme, showDunes: false, showMoon: false) }
        .navigationTitle("ブックマーク")
        .sheet(item: $opened) { KanaDetailSheet(item: $0).themed().environment(store) }
        .sheet(item: $openedWord) { WordDetailSheet(word: $0).themed().environment(store) }
    }
}

// MARK: - 混同

struct ConfusionView: View {
    @Environment(StudyStore.self) private var store
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme

    var body: some View {
        let pairs = store.confusionPairs
        let wordPairs = store.wordConfusionPairs
        List {
            Section {
                Text("実際に答えを間違えた組み合わせを記録しています。練習中に自動で辨別ドリルが出題され、素早く正解すると記録が減っていきます。")
                    .font(.system(size: 14))
                    .foregroundStyle(theme.secondaryInk)
                    .listRowBackground(Color.clear)
                if !pairs.isEmpty || !wordPairs.isEmpty {
                    Button {
                        app.start(.confusion, store: store)
                    } label: {
                        Label("まちがえやすいものだけ練習", systemImage: "play.fill")
                            .font(.system(size: 17, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                    }
                    .buttonStyle(.glassProminent)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
            }
            if pairs.isEmpty && wordPairs.isEmpty {
                ContentUnavailableView("まだ記録はありません", systemImage: "checkmark.seal",
                                       description: Text("間違えた組み合わせがここに表示されます"))
                    .listRowBackground(Color.clear)
            }
            if !wordPairs.isEmpty {
                Section {
                    ForEach(wordPairs, id: \.pair.id) { entry in
                        WordConfusionRow(pair: entry.pair, stat: entry.stat)
                            .listRowBackground(Color.clear)
                    }
                } header: {
                    Text("単語と漢字").font(.system(size: 15, weight: .bold)).foregroundStyle(theme.ink).textCase(nil)
                }
            }
            if !pairs.isEmpty {
                ForEach(pairs.indices, id: \.self) { i in
                    let p = pairs[i]
                    HStack(spacing: 14) {
                        pairGlyph(p.a)
                        Image(systemName: "arrow.left.arrow.right").foregroundStyle(theme.secondaryInk)
                        pairGlyph(p.b)
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("\(p.stat.count)回").font(.system(size: 17, weight: .semibold, design: .rounded))
                            Text("累計 \(p.stat.total)").font(.system(size: 12)).foregroundStyle(theme.secondaryInk)
                        }
                        .foregroundStyle(theme.ink)
                    }
                    .padding(.vertical, 4)
                    .listRowBackground(Color.clear)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background { ThemeBackground(theme: theme, showDunes: false, showMoon: false) }
        .navigationTitle("まちがえやすい組み合わせ")
    }

    private func pairGlyph(_ k: KanaItem) -> some View {
        VStack(spacing: 0) {
            Text(k.kana).font(KanaFont.font(store.prefs.fontStyle, size: 34))
            Text(k.romaji).font(.system(size: 12, design: .rounded)).foregroundStyle(theme.secondaryInk)
        }
        .foregroundStyle(theme.ink)
        .frame(width: 58)
    }
}

// MARK: - 統計

struct StatsView: View {
    @Environment(StudyStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                overview
                chart
                levels
            }
            .padding(16)
        }
        .background { ThemeBackground(theme: theme, showDunes: false, showMoon: false) }
        .navigationTitle("統計")
    }

    private var overview: some View {
        let t = store.today
        return Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 20) {
            GridRow {
                stat("今日の解答", "\(t.reviewed)", "問", "checkmark.circle", .orange)
                stat("今日の学習時間", "\(Int(t.seconds / 60))", "分", "clock", .pink)
            }
            GridRow {
                stat("正答率", store.overallAccuracy.map { "\(Int(($0 * 100).rounded()))" } ?? "–", "%", "target", .green)
                stat("平均反応時間", store.averageReaction.map { String(format: "%.1f", $0) } ?? "–", "秒", "bolt", .yellow)
            }
            GridRow {
                stat("学習したかな", "\(store.totalLearned)", "個", "character.book.closed", .blue)
                stat("学習した単語", "\(store.wordsStarted)", "語", "text.book.closed", .teal)
            }
            GridRow {
                stat("習熟した単語", "\(store.wordsSettled)", "語", "checkmark.seal", .mint)
                stat("累計学習時間", "\(Int(store.totalSeconds / 60))", "分", "clock.fill", .purple)
            }
        }
        .contentCard(theme)
    }

    private func stat(_ title: String, _ value: String, _ unit: String, _ icon: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: icon)
                .font(.system(size: 13, weight: .medium))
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
            Text("過去7日間").font(.system(size: 18, weight: .bold)).foregroundStyle(theme.ink)
            Chart {
                ForEach(data, id: \.date) { d in
                    BarMark(x: .value("日付", d.date, unit: .day), y: .value("数", d.stat.correct))
                        .foregroundStyle(by: .value("種類", "正解"))
                    BarMark(x: .value("日付", d.date, unit: .day), y: .value("数", d.stat.reviewed - d.stat.correct))
                        .foregroundStyle(by: .value("種類", "不正解"))
                }
            }
            .chartForegroundStyleScale(["正解": theme.accent, "不正解": theme.accent.opacity(0.3)])
            .chartXAxis {
                AxisMarks(values: .stride(by: .day)) { _ in
                    AxisValueLabel(format: .dateTime.weekday(.narrow))
                }
            }
            .frame(height: 150)
        }
        .contentCard(theme)
    }

    private var levels: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("習熟度（\(store.book.title)）").font(.system(size: 18, weight: .bold)).foregroundStyle(theme.ink)
            HeatLegend(items: store.bookItems)
                .padding(-14)
            Text("段階：出会い → 識別（選択）→ 想起（入力）→ 読解（単語）")
                .font(.system(size: 12))
                .foregroundStyle(theme.secondaryInk)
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
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(theme.accent)
            case let .kanji(a, b):
                glyph(String(a))
                Image(systemName: "arrow.left.arrow.right").foregroundStyle(theme.secondaryInk)
                glyph(String(b))
                Spacer()
                Label("字形", systemImage: WordDimension.form.icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(theme.accent)
            }
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(stat.count)回").font(.system(size: 17, weight: .semibold, design: .rounded))
                Text("累計 \(stat.total)").font(.system(size: 12)).foregroundStyle(theme.secondaryInk)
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
