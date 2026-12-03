import SwiftUI

/// Search kana by romaji or kana, and example words by kana, kanji or meaning.
struct SearchView: View {
    @Environment(StudyStore.self) private var store
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme
    @State private var opened: KanaItem?
    @State private var openedWord: Vocab?

    private var lib: KanaLibrary { .shared }

    var body: some View {
        NavigationStack {
            List {
                // the search field is in the bottom bar (ShioriBar)
                // spaces dropped: the Pinyin keyboard inserts them while composing ("sa sa")
                let q = app.searchQuery.lowercased().filter { !$0.isWhitespace }
                if q.isEmpty {
                    Section {
                        ForEach(KanaGroup.allCases, id: \.self) { g in
                            NavigationLink {
                                GroupListView(group: g)
                            } label: {
                                Label(g.label, systemImage: icon(g))
                                    .font(.system(size: 18))
                                    .foregroundStyle(theme.ink)
                            }
                            .listRowBackground(Color.clear)
                        }
                    } header: {
                        Text("カテゴリ")
                    }
                } else {
                    let kana = kanaResults(q)
                    let vocab = vocabResults(q)
                    let words = wordResults(q, excluding: Set(VocabLibrary.shared.words.map(\.reading)))
                    if kana.isEmpty && words.isEmpty && vocab.isEmpty {
                        ContentUnavailableView.search(text: app.searchQuery)
                            .listRowBackground(Color.clear)
                    }
                    if !kana.isEmpty {
                        Section("かな") {
                            ForEach(kana) { item in
                                Button { opened = item } label: { KanaRow(item: item) }
                                    .buttonStyle(.plain)
                                    .listRowBackground(Color.clear)
                            }
                        }
                    }
                    if !vocab.isEmpty {
                        Section("単語帳") {
                            ForEach(vocab) { w in
                                Button { openedWord = w } label: { VocabRow(word: w) }
                                    .buttonStyle(.plain)
                                    .listRowBackground(Color.clear)
                            }
                        }
                    }
                    if !words.isEmpty {
                        Section("例語") {
                            ForEach(words) { w in
                                Button { Speaker.shared.speak(w.w) } label: { WordRow(word: w) }
                                    .buttonStyle(.plain)
                                    .listRowBackground(Color.clear)
                            }
                        }
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background { ThemeBackground(theme: theme, showDunes: false, showMoon: false) }
            .scrollDismissesKeyboard(.immediately)
            .navigationTitle("検索")
        }
        .sheet(item: $opened) { KanaDetailSheet(item: $0).themed().environment(store) }
        .sheet(item: $openedWord) { WordDetailSheet(word: $0).themed().environment(store) }
    }

    private func icon(_ g: KanaGroup) -> String {
        switch g {
        case .seion: "a.circle"
        case .dakuon: "circle.circle"
        case .handakuon: "circle.dotted"
        case .yoon: "textformat.size.smaller"
        case .special: "sparkles"
        }
    }

    private func kanaResults(_ q: String) -> [KanaItem] {
        let hira = Romaji.toHiragana(q)
        return lib.items.filter { i in
            i.romaji.hasPrefix(q) || i.alts.contains(q) || i.kana == q || Romaji.toHiragana(i.kana) == hira
        }
        .sorted { a, b in
            let ea = a.romaji == q || a.kana == q, eb = b.romaji == q || b.kana == q
            return ea != eb ? ea : a.order < b.order
        }
        .prefix(24)
        .map { $0 }
    }

    private func vocabResults(_ q: String) -> [Vocab] {
        let n = Romaji.normalize(q)
        let hira = Romaji.toHiragana(q)
        return VocabLibrary.shared.words.filter { w in
            w.written.contains(q) || w.reading.hasPrefix(hira) || w.meaning.contains(q)
                || Romaji.normalize(w.romaji).hasPrefix(n)
        }
        .prefix(40)
        .map { $0 }
    }

    private func wordResults(_ q: String, excluding: Set<String>) -> [WordEntry] {
        let n = Romaji.normalize(q)
        return lib.words.filter { w in
            !excluding.contains(w.w)
                && (w.w.contains(q) || w.s.lowercased().contains(q) || w.m.contains(q) || Romaji.normalize(w.romaji).hasPrefix(n))
        }
        .prefix(40)
        .map { $0 }
    }
}

struct KanaRow: View {
    let item: KanaItem
    @Environment(StudyStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 14) {
            HeatCell(item: item, height: 52).frame(width: 52)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.romaji).font(.system(size: 18, weight: .medium))
                Text("\(item.script.label) · \(item.row) · \(store.proficiency(item.id).label)")
                    .font(.system(size: 13))
                    .foregroundStyle(theme.secondaryInk)
            }
            Spacer()
        }
        .foregroundStyle(theme.ink)
        .contentShape(.rect)
    }
}

struct WordRow: View {
    let word: WordEntry
    @Environment(StudyStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(word.w).font(KanaFont.font(store.prefs.fontStyle, size: 21, bold: false))
                    if let s = word.written {
                        Text(s).font(.system(size: 15)).foregroundStyle(theme.secondaryInk)
                    }
                }
                Text(word.romaji).font(.system(size: 12, design: .rounded)).foregroundStyle(theme.secondaryInk)
            }
            Spacer(minLength: 8)
            Text(word.m).font(.system(size: 15)).multilineTextAlignment(.trailing)
            Image(systemName: "speaker.wave.2").font(.system(size: 12)).foregroundStyle(theme.secondaryInk)
        }
        .foregroundStyle(theme.ink)
        .contentShape(.rect)
    }
}

struct GroupListView: View {
    let group: KanaGroup
    @Environment(StudyStore.self) private var store
    @Environment(\.theme) private var theme
    @State private var opened: KanaItem?

    var body: some View {
        List {
            ForEach(KanaLibrary.shared.items.filter { $0.group == group }) { item in
                Button { opened = item } label: { KanaRow(item: item) }
                    .buttonStyle(.plain)
                    .listRowBackground(Color.clear)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background { ThemeBackground(theme: theme, showDunes: false, showMoon: false) }
        .navigationTitle(group.label)
        .sheet(item: $opened) { KanaDetailSheet(item: $0).themed().environment(store) }
    }
}
