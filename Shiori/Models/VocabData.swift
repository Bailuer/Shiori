import Foundation

// MARK: - Dimensions

/// A word is remembered along three separate lines, each with its own memory record:
/// 字形 (recognising how it's written), 読み (reading the kanji), 意味 (knowing what it means).
/// Record keys are "<dimension>:<word id>", e.g. "wr:あさ・朝", so they sit beside the kana ids "h:a" / "k:a".
enum WordDimension: String, CaseIterable, Identifiable, Codable {
    case form = "wf"
    case reading = "wr"
    case meaning = "wm"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .form: "字形"
        case .reading: "読み"
        case .meaning: "意味"
        }
    }

    var short: String {
        switch self {
        case .form: "字"
        case .reading: "読"
        case .meaning: "意"
        }
    }

    var icon: String {
        switch self {
        case .form: "paintbrush.pointed"
        case .reading: "mouth"
        case .meaning: "text.bubble"
        }
    }

    var explanation: String {
        switch self {
        case .form: "読みと意味から正しい表記（漢字やカタカナ）を選べるか"
        case .reading: "漢字を見て読み方がわかるか"
        case .meaning: "単語を見たり聞いたりして意味がわかるか"
        }
    }

    /// Order a new word is practised in: meaning first, then reading, then the written form.
    static let learningOrder: [WordDimension] = [.meaning, .reading, .form]
}

// MARK: - Word

struct Vocab: Identifiable, Hashable {
    /// "あさ・朝" (reading・written), or just the reading for words written in kana
    let id: String
    let written: String
    let reading: String
    /// Chinese meaning; senses separated by "；"
    let meaning: String
    let pos: String
    /// Position in the book's learning order
    let order: Int
    /// Kana of the reading (っ / ー are skipped)
    let parts: [KanaItem]
    let hasKanji: Bool
    let isKatakana: Bool

    var unitID: String { "w:\(id)" }

    func key(_ d: WordDimension) -> String { "\(d.rawValue):\(id)" }

    /// The dimensions that make sense for this word: a word written in hiragana has no separate
    /// reading or written form to learn, a katakana word has no reading to learn.
    var dimensions: [WordDimension] {
        if hasKanji { return WordDimension.learningOrder }
        if isKatakana { return [.meaning, .form] }
        return [.meaning]
    }

    var keys: [String] { dimensions.map(key) }

    var romaji: String { Romaji.convert(reading) }

    var senses: Set<String> { Set(meaning.split(separator: "；").map { String($0) }) }

    var kanji: [Character] { written.filter(\.isKanji) }

    /// Single hiragana like は (歯) would be read as a particle, so speak the katakana form.
    var speechText: String {
        reading.count == 1 && !isKatakana ? Romaji.toKatakana(reading) : reading
    }

    var posLabel: String {
        switch pos {
        case "名": "名詞"
        case "代": "代名詞"
        case "動5": "動詞（五段）"
        case "動1": "動詞（一段）"
        case "動3": "動詞（不規則）"
        case "い": "い形容詞"
        case "な": "な形容詞"
        case "副": "副詞"
        case "連体": "連体詞"
        case "接": "接続詞"
        case "感": "あいさつ"
        case "数": "数詞"
        default: pos
        }
    }

    func hash(into hasher: inout Hasher) { hasher.combine(id) }
    static func == (a: Vocab, b: Vocab) -> Bool { a.id == b.id }
}

extension Character {
    var isKanji: Bool {
        guard let v = unicodeScalars.first?.value else { return false }
        return (0x4E00...0x9FFF).contains(v) || v == 0x3005
    }

    var isKatakana: Bool {
        guard let v = unicodeScalars.first?.value else { return false }
        return (0x30A1...0x30FA).contains(v)
    }
}

// MARK: - Books

enum VocabBook: String, CaseIterable, Identifiable {
    case n5
    var id: String { rawValue }
    var title: String { "JLPT N5 単語" }
    var subtitle: String { "字形と読みと意味で覚える基本語彙" }
    var coverLabel: String { "N5" }
}

// MARK: - Library

private struct VocabFile: Decodable {
    let version: Int
    let title: String
    /// [written, reading, meaning, part of speech]
    let words: [[String]]
    /// kanji → visually similar kanji (used to build 字形 distractors)
    let lookalikes: [String: String]
}

final class VocabLibrary {
    static let shared = VocabLibrary()

    let book: VocabBook = .n5
    let words: [Vocab]
    private let byID: [String: Vocab]
    private let byWritten: [String: [Vocab]]
    private let byReading: [String: [Vocab]]
    private let byRomaji: [String: [Vocab]]
    private let byKanji: [Character: [Vocab]]
    private let lookalikeMap: [Character: [Character]]

    private init() {
        guard let url = Bundle.main.url(forResource: "vocab_n5", withExtension: "json"),
              let data = try? Data(contentsOf: url) else {
            fatalError("vocab_n5.json missing from bundle")
        }
        let file: VocabFile
        do {
            file = try JSONDecoder().decode(VocabFile.self, from: data)
        } catch {
            fatalError("vocab_n5.json decode failed: \(error)")
        }
        let kana = KanaLibrary.shared
        var list: [Vocab] = []
        for (i, row) in file.words.enumerated() where row.count == 4 {
            let (written, reading, meaning, pos) = (row[0], row[1], row[2], row[3])
            list.append(Vocab(
                id: written == reading ? reading : "\(reading)・\(written)",
                written: written, reading: reading, meaning: meaning, pos: pos, order: i,
                parts: kana.split(reading) ?? [],
                hasKanji: written.contains(where: \.isKanji),
                isKatakana: reading.contains(where: \.isKatakana)))
        }
        words = list
        byID = Dictionary(list.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        byWritten = Dictionary(grouping: list, by: \.written)
        byReading = Dictionary(grouping: list, by: \.reading)
        byRomaji = Dictionary(grouping: list, by: { Romaji.normalize($0.romaji) })
        var kanjiIndex: [Character: [Vocab]] = [:]
        for w in list {
            for k in Set(w.kanji) { kanjiIndex[k, default: []].append(w) }
        }
        byKanji = kanjiIndex
        // make the look-alike relation symmetric
        var looks: [Character: [Character]] = [:]
        for (k, v) in file.lookalikes {
            guard let a = k.first else { continue }
            for b in v where b != a {
                if !(looks[a]?.contains(b) ?? false) { looks[a, default: []].append(b) }
                if !(looks[b]?.contains(a) ?? false) { looks[b, default: []].append(a) }
            }
        }
        lookalikeMap = looks
    }

    func word(_ id: String) -> Vocab? { byID[id] }

    /// "w:あさ・朝" → word
    func word(unit: String) -> Vocab? {
        guard unit.hasPrefix("w:") else { return nil }
        return byID[String(unit.dropFirst(2))]
    }

    /// "wr:あさ・朝" → (word, .reading)
    func parse(_ key: String) -> (word: Vocab, dimension: WordDimension)? {
        guard key.count > 3, key.hasPrefix("w"),
              let colon = key.firstIndex(of: ":"),
              let d = WordDimension(rawValue: String(key[..<colon])),
              let w = byID[String(key[key.index(after: colon)...])] else { return nil }
        return (w, d)
    }

    nonisolated static func isWordKey(_ key: String) -> Bool {
        key.hasPrefix("wf:") || key.hasPrefix("wr:") || key.hasPrefix("wm:")
    }

    /// The unit a record belongs to: the word ("w:…") for a word dimension, otherwise the key itself.
    func unit(of key: String) -> String {
        if let (w, _) = parse(key) { return w.unitID }
        return key
    }

    /// Other words written the same way (一日 = いちにち / ついたち)
    func sameWritten(_ w: Vocab) -> [Vocab] { (byWritten[w.written] ?? []).filter { $0.id != w.id } }

    func words(written: String) -> [Vocab] { byWritten[written] ?? [] }

    /// Homophones (橋 / 箸)
    func sameReading(_ w: Vocab) -> [Vocab] { (byReading[w.reading] ?? []).filter { $0.id != w.id } }

    func words(romaji: String) -> [Vocab] { byRomaji[Romaji.normalize(romaji)] ?? [] }

    func words(withKanji k: Character) -> [Vocab] { byKanji[k] ?? [] }

    /// Words sharing at least one kanji with `w`
    func sharingKanji(_ w: Vocab) -> [Vocab] {
        var seen: Set<String> = [w.id]
        var out: [Vocab] = []
        for k in w.kanji {
            for o in byKanji[k] ?? [] where seen.insert(o.id).inserted { out.append(o) }
        }
        return out
    }

    func lookalikes(_ k: Character) -> [Character] { lookalikeMap[k] ?? [] }
}

extension Romaji {
    /// Hiragana → katakana
    nonisolated static func toKatakana(_ s: String) -> String {
        String(String.UnicodeScalarView(s.unicodeScalars.map { u in
            (0x3041...0x3096).contains(u.value) ? Unicode.Scalar(u.value + 0x60)! : u
        }))
    }
}
