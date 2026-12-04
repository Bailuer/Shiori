import Foundation

// MARK: - Raw JSON (Resources/kana.json)

struct KanaFile: Decodable {
    let version: Int
    let sounds: [RawSound]
    let notes: [RuleNote]
}

struct RawSound: Decodable {
    let id: String
    let romaji: String
    let alts: [String]
    let group: String
    let row: String
    let col: Int
    let tip: String
    let hira: RawGlyph?
    let kata: RawGlyph
}

struct RawGlyph: Decodable {
    let kana: String
    let origin: String
    let originNote: String
    let mnemonic: String
    let similar: [String]
    let words: [ExampleWord]
}

struct ExampleWord: Decodable, Hashable {
    /// Written in kana (reading)
    let w: String
    /// Usual written form (kanji) or loanword source
    let s: String
    /// Chinese meaning
    let m: String
}

/// A real word built from kana items — used for 実際に読む (reading) and 聞き取り (dictation).
struct WordEntry: Identifiable, Hashable {
    let w: String
    let s: String
    let m: String
    /// Kana items in the word (っ / ー are not items and are skipped)
    let parts: [KanaItem]
    var id: String { w }
    var romaji: String { Romaji.convert(w) }
    /// Usual written form when it differs from the kana (漢字 or loanword source)
    var written: String? { s != w && !s.isEmpty ? s : nil }
}

struct RuleNote: Decodable, Hashable, Identifiable {
    let title: String
    let body: String
    var id: String { title }
}

// MARK: - App model

enum Script: String, Codable, CaseIterable, Identifiable {
    case hiragana, katakana
    var id: String { rawValue }
    var label: String { self == .hiragana ? "ひらがな" : "カタカナ" }
    var short: String { self == .hiragana ? "ひら" : "カタ" }
}

enum KanaGroup: String, Codable, CaseIterable {
    case seion, dakuon, handakuon, yoon, special

    var label: String {
        switch self {
        case .seion: "清音"
        case .dakuon: "濁音"
        case .handakuon: "半濁音"
        case .yoon: "拗音"
        case .special: "特殊音"
        }
    }
}

struct KanaItem: Identifiable, Hashable {
    /// "h:a" / "k:a"
    let id: String
    let soundID: String
    let kana: String
    let script: Script
    let romaji: String
    let alts: [String]
    let group: KanaGroup
    let row: String
    let col: Int
    let tip: String
    let origin: String
    let originNote: String
    let mnemonic: String
    let similar: [String]
    let words: [ExampleWord]
    let counterpartID: String?
    /// Position in the global learning order
    let order: Int

    var acceptedAnswers: Set<String> {
        Set(([romaji] + alts).map { $0.lowercased() })
    }

    /// Text handed to the speech synthesizer. Single hiragana like は/へ can be read as particles,
    /// so speak the katakana form when we have it (を is the exception: its sound *is* the particle).
    var speechText: String {
        if script == .hiragana, kana != "を", kana.count == 1, let k = KanaLibrary.shared.item(counterpartID) {
            return k.kana
        }
        return kana
    }

    func hash(into hasher: inout Hasher) { hasher.combine(id) }
    static func == (a: KanaItem, b: KanaItem) -> Bool { a.id == b.id }
}

// MARK: - Books

enum Book: String, Codable, CaseIterable, Identifiable {
    case hiragana, katakana, all
    var id: String { rawValue }

    var title: String {
        switch self {
        case .hiragana: "ひらがな"
        case .katakana: "カタカナ"
        case .all: "五十音まるごと"
        }
    }

    var subtitle: String {
        switch self {
        case .hiragana: "清音、濁音、拗音"
        case .katakana: "清音、濁音、拗音、外来語の音"
        case .all: "ひらがな＋カタカナ"
        }
    }

    var coverGlyph: String {
        switch self {
        case .hiragana: "あ"
        case .katakana: "ア"
        case .all: "あア"
        }
    }
}

// MARK: - Library

final class KanaLibrary {
    static let shared = KanaLibrary()

    let items: [KanaItem]
    let notes: [RuleNote]
    let words: [WordEntry]
    private let byID: [String: KanaItem]
    private let byKana: [String: KanaItem]
    private let byRomaji: [String: KanaItem]
    private let wordsByItem: [String: [WordEntry]]

    private init() {
        guard let url = Bundle.main.url(forResource: "kana", withExtension: "json"),
              let data = try? Data(contentsOf: url) else {
            fatalError("kana.json missing from bundle")
        }
        let file: KanaFile
        do {
            file = try JSONDecoder().decode(KanaFile.self, from: data)
        } catch {
            fatalError("kana.json decode failed: \(error)")
        }

        var hira: [KanaItem] = []
        var kata: [KanaItem] = []
        var order = 0
        for s in file.sounds {
            let group = KanaGroup(rawValue: s.group) ?? .special
            if let h = s.hira {
                hira.append(KanaItem(
                    id: "h:\(s.id)", soundID: s.id, kana: h.kana, script: .hiragana,
                    romaji: s.romaji, alts: s.alts, group: group, row: s.row, col: s.col, tip: s.tip,
                    origin: h.origin, originNote: h.originNote, mnemonic: h.mnemonic,
                    similar: h.similar, words: h.words, counterpartID: "k:\(s.id)", order: order))
                order += 1
            }
            let k = s.kata
            kata.append(KanaItem(
                id: "k:\(s.id)", soundID: s.id, kana: k.kana, script: .katakana,
                romaji: s.romaji, alts: s.alts, group: group, row: s.row, col: s.col, tip: s.tip,
                origin: k.origin, originNote: k.originNote, mnemonic: k.mnemonic,
                similar: k.similar, words: k.words,
                counterpartID: s.hira == nil ? nil : "h:\(s.id)", order: 1000 + order))
            order += 1
        }
        items = hira + kata
        notes = file.notes
        byID = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
        let kanaIndex = Dictionary(items.map { ($0.kana, $0) }, uniquingKeysWith: { a, _ in a })
        byKana = kanaIndex
        var romajiIndex: [String: KanaItem] = [:]
        for i in items {
            for r in [i.romaji] + i.alts where romajiIndex["\(i.script.rawValue):\(r)"] == nil {
                romajiIndex["\(i.script.rawValue):\(r)"] = i
            }
        }
        byRomaji = romajiIndex

        var seen = Set<String>()
        var ws: [WordEntry] = []
        for i in items {
            for w in i.words where !seen.contains(w.w) {
                seen.insert(w.w)
                if let parts = Self.split(w.w, kanaIndex) {
                    ws.append(WordEntry(w: w.w, s: w.s, m: w.m, parts: parts))
                }
            }
        }
        // The vocabulary books are reading material too (04 読解 / 聞き取り): read their kana readings.
        for row in Self.vocabRows() where row.count == 4 && !seen.contains(row[1]) {
            seen.insert(row[1])
            if let parts = Self.split(row[1], kanaIndex) {
                ws.append(WordEntry(w: row[1], s: row[0], m: row[2], parts: parts))
            }
        }
        words = ws
        var index: [String: [WordEntry]] = [:]
        for w in ws {
            for id in Set(w.parts.map(\.id)) { index[id, default: []].append(w) }
        }
        wordsByItem = index
    }

    private struct VocabRows: Decodable { let words: [[String]] }

    private static func vocabRows() -> [[String]] {
        guard let url = Bundle.main.url(forResource: "vocab_n5", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(VocabRows.self, from: data) else { return [] }
        return file.words
    }

    /// The kana items a kana string is made of (nil if it contains anything else)
    func split(_ word: String) -> [KanaItem]? { Self.split(word, byKana) }

    private static func split(_ word: String, _ byKana: [String: KanaItem]) -> [KanaItem]? {
        let chars = Array(word)
        var out: [KanaItem] = []
        var i = 0
        while i < chars.count {
            if i + 1 < chars.count, let k = byKana[String(chars[i...i + 1])] {
                out.append(k); i += 2
            } else if let k = byKana[String(chars[i])] {
                out.append(k); i += 1
            } else if "っッー".contains(chars[i]) {
                i += 1
            } else {
                return nil
            }
        }
        return out.isEmpty ? nil : out
    }

    func words(containing id: String) -> [WordEntry] { wordsByItem[id] ?? [] }

    /// The kana of `script` read as `romaji` (used to detect which kana a wrong typed answer belongs to)
    func item(romaji: String, script: Script) -> KanaItem? { byRomaji["\(script.rawValue):\(romaji)"] }

    func item(_ id: String?) -> KanaItem? {
        guard let id else { return nil }
        return byID[id]
    }

    func item(kana: String) -> KanaItem? { byKana[kana] }

    func items(script: Script) -> [KanaItem] { items.filter { $0.script == script } }

    /// Learning order of a book
    func items(for book: Book) -> [KanaItem] {
        switch book {
        case .hiragana: items(script: .hiragana)
        case .katakana: items(script: .katakana)
        case .all: items(script: .hiragana) + items(script: .katakana)
        }
    }
}
