import Foundation

/// Builds the word exercises. Distractors come from the user's own mix-ups first,
/// then from what is genuinely easy to confuse: look-alike kanji, homophones, words sharing a kanji,
/// long vowels / っ / dakuten in readings, look-alike katakana in spellings.
struct VocabQuiz {
    let store: StudyStore

    private var lib: VocabLibrary { .shared }
    private var kana: KanaLibrary { .shared }

    // MARK: 意味

    /// See the word, choose its meaning.
    func meaning(_ w: Vocab, kind: ExerciseKind = .wordMeaning, forced: [Vocab] = []) -> Exercise {
        let others = distractors(for: w, dimension: .meaning, forced: forced)
        let options = (others.map { wordChoice($0, label: $0.meaning, target: w, d: .meaning) }
                       + [Choice(id: w.id, label: w.meaning, correct: true, itemID: w.id)]).shuffled()
        return Exercise(kind: kind, options: options, vocab: w, dimension: .meaning,
                        hint: !lib.sameWritten(w).isEmpty)
    }

    /// Other words to offer next to `w`: the user's own mix-ups, then same part of speech nearby in the book.
    private func distractors(for w: Vocab, dimension d: WordDimension, forced: [Vocab] = [],
                             preferKnown: Bool = false, count: Int = 3) -> [Vocab] {
        let senses = w.senses
        let label: (Vocab) -> String = d == .meaning ? { $0.meaning } : { $0.written }
        var picked: [Vocab] = []
        var labels: Set<String> = [label(w), w.written]
        func ok(_ o: Vocab) -> Bool {
            o.id != w.id && o.written != w.written && senses.isDisjoint(with: o.senses)
                && !labels.contains(label(o)) && !labels.contains(o.written)
        }
        func add(_ cands: [Vocab], limit: Int) {
            var n = 0
            for c in cands where picked.count < count && n < limit && ok(c) {
                picked.append(c); labels.insert(label(c)); labels.insert(c.written); n += 1
            }
        }
        add(forced, limit: count)
        add(partners(of: w, d), limit: 2)
        let samePOS = lib.words.filter { $0.pos == w.pos }
        let near = samePOS.filter { abs($0.order - w.order) < 90 }
        if preferKnown {
            add(near.filter(store.isIntroduced).shuffled(), limit: 2)
        }
        add(near.shuffled(), limit: count)
        add(samePOS.shuffled(), limit: count)
        add(lib.words.shuffled(), limit: count)
        return picked
    }

    /// Words the user has mixed up with `w` on this dimension, most often first
    private func partners(of w: Vocab, _ d: WordDimension) -> [Vocab] {
        store.partners(of: w.key(d)).compactMap { lib.parse($0)?.word }
    }

    private func wordChoice(_ o: Vocab, label: String, target w: Vocab, d: WordDimension) -> Choice {
        Choice(id: o.id, label: label, correct: false, itemID: o.id, confusion: [w.key(d), o.key(d)])
    }

    // MARK: 読み

    /// 拼写: from the meaning (and the kanji, if any) type how it's read.
    func spell(_ w: Vocab) -> Exercise {
        Exercise(kind: .wordSpell, vocab: w, dimension: .reading)
    }

    private func readingOptions(_ w: Vocab, forced: [Vocab]) -> [Choice] {
        // other valid readings of the same characters can't be offered as wrong answers
        var used: Set<String> = Set([w.reading] + lib.sameWritten(w).map(\.reading))
        var out: [Choice] = []
        func addWord(_ o: Vocab) {
            guard out.count < 3, o.written != w.written, used.insert(o.reading).inserted else { return }
            out.append(Choice(id: o.id, label: o.reading, correct: false, itemID: o.id,
                              confusion: [w.key(.reading), o.key(.reading)]))
        }
        func addVariant(_ r: String) {
            guard out.count < 3, used.insert(r).inserted else { return }
            out.append(Choice(id: "r:" + r, label: r, correct: false))
        }
        forced.forEach(addWord)
        partners(of: w, .reading).prefix(1).forEach(addWord)
        lib.sharingKanji(w).filter { $0.hasKanji }.shuffled().prefix(1).forEach(addWord)
        ReadingVariants.make(w.reading).shuffled().forEach(addVariant)
        let len = w.reading.count
        lib.words.filter { $0.hasKanji && abs($0.reading.count - len) <= 1 }.shuffled().forEach(addWord)
        return (out + [Choice(id: w.id, label: w.reading, correct: true, itemID: w.id)]).shuffled()
    }

    // MARK: 字形

    /// From the reading (and, with `hint`, the meaning) choose how the word is written.
    func form(_ w: Vocab, hint: Bool, forced: [Vocab] = [], forcedSwap: (Character, Character)? = nil,
              kind: ExerciseKind = .wordConfusion) -> Exercise {
        var used: Set<String> = [w.written]
        var out: [Choice] = []
        func addWord(_ o: Vocab) {
            // without the meaning, a homophone would be a second right answer
            guard out.count < 3, hint || o.reading != w.reading, used.insert(o.written).inserted else { return }
            out.append(Choice(id: o.id, label: o.written, correct: false, itemID: o.id,
                              confusion: [w.key(.form), o.key(.form)]))
        }
        func addVariant(_ v: String, _ pair: [String]?) {
            guard out.count < 3, !used.contains(v) else { return }
            // a swap that happens to spell another real word is offered as that word
            if let real = lib.words(written: v).first { return addWord(real) }
            used.insert(v)
            out.append(Choice(id: "f:" + v, label: v, correct: false, confusion: pair))
        }
        forced.forEach(addWord)
        if let (a, b) = forcedSwap {
            addVariant(w.written.replacingOccurrences(of: String(a), with: String(b)), ["j:\(a)", "j:\(b)"])
        }
        partners(of: w, .form).prefix(1).forEach(addWord)
        if w.hasKanji {
            kanjiVariants(w).prefix(2).forEach { addVariant($0.text, $0.pair) }
            if hint { lib.sameReading(w).shuffled().prefix(1).forEach(addWord) }
            lib.sharingKanji(w).filter { abs($0.written.count - w.written.count) <= 1 }.shuffled().forEach(addWord)
            kanjiVariants(w).forEach { addVariant($0.text, $0.pair) }
            lib.words.filter { $0.hasKanji && $0.written.count == w.written.count }.shuffled().forEach(addWord)
        } else {
            katakanaVariants(w).forEach { addVariant($0.text, $0.pair) }
            lib.words.filter { $0.isKatakana && abs($0.written.count - w.written.count) <= 1 }.shuffled().forEach(addWord)
        }
        let options = (out + [Choice(id: w.id, label: w.written, correct: true, itemID: w.id)]).shuffled()
        return Exercise(kind: kind, options: options, vocab: w, dimension: .form, hint: hint)
    }

    /// The word with one kanji swapped for a look-alike (大きい → 太きい), each tagged with the kanji pair.
    private func kanjiVariants(_ w: Vocab) -> [(text: String, pair: [String])] {
        var out: [(String, [String])] = []
        for k in Set(w.kanji) {
            for alt in lib.lookalikes(k) {
                out.append((w.written.replacingOccurrences(of: String(k), with: String(alt)), ["j:\(k)", "j:\(alt)"]))
            }
        }
        return out.shuffled()
    }

    /// Katakana spelling slips: a look-alike kana (ソ/ン), a missing or extra ー, ッ, or dakuten.
    private func katakanaVariants(_ w: Vocab) -> [(text: String, pair: [String]?)] {
        var out: [(String, [String]?)] = []
        let chars = Array(w.written)
        for (i, c) in chars.enumerated() {
            guard let item = kana.item(kana: String(c)) else { continue }
            for s in item.similar {
                guard let alt = kana.item(kana: s), alt.script == .katakana, alt.kana.count == 1 else { continue }
                var v = chars
                v[i] = Character(alt.kana)
                out.append((String(v), [item.id, alt.id]))
            }
        }
        for v in ReadingVariants.make(Romaji.toHiragana(w.written), longMark: true) {
            out.append((Romaji.toKatakana(v), nil))
        }
        return out.shuffled()
    }

    // MARK: まちがえやすい単語

    /// Drill a pair the user actually mixed up, with the other word(s) among the options.
    func drill(_ w: Vocab, _ d: WordDimension, against others: [Vocab]) -> Exercise {
        switch d {
        case .meaning: meaning(w, kind: .wordConfusion, forced: others)
        case .reading:
            Exercise(kind: .wordConfusion, options: readingOptions(w, forced: others), vocab: w, dimension: .reading, hint: true)
        case .form: form(w, hint: true, forced: others, kind: .wordConfusion)
        }
    }

    /// Two look-alike kanji: pick a learned word with one of them and offer the swapped spelling.
    func kanjiDrill(_ a: Character, _ b: Character, avoiding recent: [String]) -> Exercise? {
        let cands = (lib.words(withKanji: a).map { ($0, a, b) } + lib.words(withKanji: b).map { ($0, b, a) })
            .filter { store.record($0.0.key(.form)) != nil && !recent.contains($0.0.unitID) }
        guard let (w, from, to) = cands.randomElement() else { return nil }
        return form(w, hint: true, forcedSwap: (from, to), kind: .wordConfusion)
    }
}

// MARK: - Reading slips

/// Plausible wrong readings: long vowels (きょう/きょ), small っ (がっこう/がこう), dakuten (か/が), yōon size (りょ/りよ).
enum ReadingVariants {
    private static let voiced: [Character: Character] = [
        "か": "が", "き": "ぎ", "く": "ぐ", "け": "げ", "こ": "ご", "さ": "ざ", "し": "じ", "す": "ず", "せ": "ぜ", "そ": "ぞ",
        "た": "だ", "て": "で", "と": "ど", "は": "ば", "ひ": "び", "ふ": "ぶ", "へ": "べ", "ほ": "ぼ",
    ]
    private static let small: [Character: Character] = ["ゃ": "や", "ゅ": "ゆ", "ょ": "よ"]

    static func make(_ reading: String, longMark: Bool = false) -> [String] {
        let r = Array(reading)
        var out: Set<String> = []
        let unvoiced = Dictionary(uniqueKeysWithValues: voiced.map { ($1, $0) })
        func vowel(_ i: Int) -> Character? {
            // vowel of the mora ending at i (handles ゃゅょ)
            Romaji.convert(String(r[i])).last
        }
        for i in r.indices {
            let c = r[i]
            // dakuten on / off
            if let v = voiced[c] ?? unvoiced[c] {
                var x = r; x[i] = v; out.insert(String(x))
            }
            // ょ ↔ よ
            if let big = small[c] {
                var x = r; x[i] = big; out.insert(String(x))
            }
            // drop っ / ー / a lengthening う・い
            if c == "っ" || c == "ー" {
                var x = r; x.remove(at: i); out.insert(String(x))
            }
            if i > 0, (c == "う" && "ou".contains(vowel(i - 1) ?? "x")) || (c == "い" && vowel(i - 1) == "e") {
                var x = r; x.remove(at: i); out.insert(String(x))
            }
            // add a long vowel or っ after a mora that doesn't have one
            if i + 1 < r.count, !"ゃゅょっーんうい".contains(r[i + 1]), let v = vowel(i), !"ゃゅょっーん".contains(c) {
                if longMark {
                    var x = r; x.insert("ー", at: i + 1); out.insert(String(x))
                } else if "ou".contains(v) {
                    var x = r; x.insert("う", at: i + 1); out.insert(String(x))
                }
                if "かきくけこさしすせそたちつてとぱぴぷぺぽ".contains(r[i + 1]) {
                    var x = r; x.insert("っ", at: i + 1); out.insert(String(x))
                }
            }
        }
        out.remove(reading)
        return Array(out)
    }
}
