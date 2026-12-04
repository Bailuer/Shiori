import Foundation

/// A mix-up recorded from a real mistake on a word exercise.
enum WordConfusion: Identifiable {
    /// two words mixed up on one dimension (朝 ⇄ 昼 on 意味, 今日 ⇄ 今 on 読み …)
    case words(Vocab, Vocab, WordDimension)
    /// two look-alike kanji picked for each other on 字形 (大 ⇄ 太)
    case kanji(Character, Character)

    var id: String {
        switch self {
        case let .words(a, b, d): StudyStore.pairKey(a.key(d), b.key(d))
        case let .kanji(a, b): StudyStore.pairKey("j:\(a)", "j:\(b)")
        }
    }
}

/// Vocabulary on top of the shared memory system: every word dimension is an ordinary
/// `MemoryRecord` keyed "wf:/wr:/wm:<word id>", scheduled, graded and drilled exactly like a kana.
extension StudyStore {
    // MARK: Queries

    var vocabWords: [Vocab] { vocab.words }

    func record(_ w: Vocab, _ d: WordDimension) -> MemoryRecord? { records[w.key(d)] }

    func proficiency(_ w: Vocab, _ d: WordDimension) -> Proficiency { proficiency(w.key(d)) }

    /// A word is only as known as its weakest dimension.
    func proficiency(_ w: Vocab) -> Proficiency {
        w.dimensions.map { proficiency(w, $0) }.min() ?? .new
    }

    func isIntroduced(_ w: Vocab) -> Bool { w.keys.contains { records[$0] != nil } }

    func isWordMastered(_ w: Vocab) -> Bool { w.keys.allSatisfy { records[$0]?.mastered ?? false } }

    /// A word can come up once every kana of its reading is recognised (stage ≥ 2).
    func isUnlocked(_ w: Vocab) -> Bool {
        !w.parts.isEmpty && w.parts.allSatisfy { stage($0.id) >= 2 }
    }

    func nextNewWord(excluding: Set<String> = []) -> Vocab? {
        vocab.words.first { !excluding.contains($0.unitID) && !isIntroduced($0) && isUnlocked($0) }
    }

    var unlockedNewWords: Int { vocab.words.filter { !isIntroduced($0) && isUnlocked($0) }.count }

    var newWordsAvailableToday: Int {
        guard prefs.modeVocab else { return 0 }
        return max(0, min(dailyNewWordsLimit - today.wordsLearned, unlockedNewWords))
    }

    /// Records today's remaining new words will add (one per dimension) — for today's progress bar.
    var newWordRecordsToday: Int {
        var left = newWordsAvailableToday, total = 0
        for w in vocab.words where left > 0 && !isIntroduced(w) && isUnlocked(w) {
            total += w.dimensions.count
            left -= 1
        }
        return total
    }

    var wordsStarted: Int { vocab.words.filter(isIntroduced).count }

    /// Words whose weakest dimension is at least 習熟
    var wordsSettled: Int { vocab.words.filter { isIntroduced($0) && proficiency($0) >= .familiar }.count }

    func count(_ p: Proficiency, dimension d: WordDimension) -> Int {
        vocab.words.filter { $0.dimensions.contains(d) && proficiency($0, d) == p }.count
    }

    func wordCount(_ d: WordDimension) -> Int { vocab.words.filter { $0.dimensions.contains(d) }.count }

    var dueWordCount: Int { dueIDs().filter(VocabLibrary.isWordKey).count }

    var starredWords: [Vocab] {
        starred.compactMap { vocab.word(unit: $0) }.sorted { $0.order < $1.order }
    }

    // MARK: Mutations

    /// 新しい単語 — one record per dimension, all due in 10 minutes until they graduate.
    func introduceWord(_ w: Vocab) {
        guard !isIntroduced(w) else { return }
        for k in w.keys where records[k] == nil { records[k] = .fresh() }
        days[Self.dayKey(), default: DayStat()].wordsLearned += 1
    }

    /// 済 on a word — like 不背单词's 斩: the whole word is known, every dimension stops being scheduled.
    func markWordMastered(_ w: Vocab) {
        if !isIntroduced(w) { days[Self.dayKey(), default: DayStat()].wordsLearned += 1 }
        for k in w.keys { markMastered(k) }
    }

    func unmasterWord(_ w: Vocab) {
        for k in w.keys { unmaster(k) }
    }

    // MARK: Confusions

    /// Open word / kanji confusion pairs, most frequent first
    var wordConfusionPairs: [(pair: WordConfusion, stat: ConfusionStat)] {
        confusions
            .compactMap { key, stat -> (WordConfusion, ConfusionStat)? in
                let ids = key.split(separator: "|").map(String.init)
                guard ids.count == 2 else { return nil }
                if let a = vocab.parse(ids[0]), let b = vocab.parse(ids[1]), a.dimension == b.dimension {
                    return (.words(a.word, b.word, a.dimension), stat)
                }
                if ids[0].hasPrefix("j:"), ids[1].hasPrefix("j:"), let a = ids[0].last, let b = ids[1].last {
                    return (.kanji(a, b), stat)
                }
                return nil
            }
            .sorted { $0.1.count != $1.1.count ? $0.1.count > $1.1.count : $0.1.last > $1.1.last }
            .map { (pair: $0.0, stat: $0.1) }
    }

    /// Kana + word + kanji pairs still open
    var allConfusionCount: Int { confusionPairs.count + wordConfusionPairs.count }
}

// MARK: - Today's plan

extension StudyStore {
    /// Today's work: kana and word dimensions finished today, reviews still due, and new items
    /// still waiting (today's new kana + the dimensions of today's new words).
    var todayProgress: (done: Int, due: Int, fresh: Int) {
        let due = Set(dueIDs().filter { prefs.modeVocab || !VocabLibrary.isWordKey($0) })
        let done = records.filter { Calendar.current.isDateInToday($0.value.lastSeen) && !due.contains($0.key) }.count
        return (done, due.count, newAvailableToday + newWordRecordsToday)
    }
}
