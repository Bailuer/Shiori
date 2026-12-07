import Foundation
import Observation

// MARK: - Exercises

enum ExerciseKind: String, Equatable {
    /// a new kana: glyph, sound, origin
    case intro
    /// glyph → choose the reading
    case kanaToRomaji
    /// 拼写: glyph → type the reading
    case recall
    /// two kana the user mixed up
    case confusion
    /// a new word: written form, reading, meaning
    case wordIntro
    /// word → choose the meaning
    case wordMeaning
    /// 拼写: meaning (and the kanji) → type the reading
    case wordSpell
    /// a word or kanji pair the user mixed up
    case wordConfusion

    var title: String {
        switch self {
        case .intro: "新假名"
        case .kanaToRomaji: "选读音"
        case .recall, .wordSpell: "拼写"
        case .confusion: "易混假名"
        case .wordIntro: "新单词"
        case .wordMeaning: "选意思"
        case .wordConfusion: "易混单词"
        }
    }

    var isTyping: Bool { self == .recall || self == .wordSpell }

    var isIntro: Bool { self == .intro || self == .wordIntro }

    /// (fast, ok) limits in seconds for a correct answer. Typing is measured from the first
    /// keystroke plus hesitation, so plain typing time isn't counted as recall time.
    func speedLimits(parts: Int) -> (Double, Double) {
        switch self {
        case .recall: (2.2, 5.5)
        case .wordSpell: (1.2 + 0.6 * Double(parts), 3 + 1.3 * Double(parts))
        case .wordMeaning: (2.5, 6.0)
        case .wordConfusion: (2.6, 6.0)
        default: (2.0, 5.0)
        }
    }
}

struct Choice: Identifiable, Equatable {
    let id: String
    let label: String
    let correct: Bool
    /// the kana (or word) this option stands for (to record confusions)
    var itemID: String?
    /// word exercises: the pair of ids to record as a confusion if this wrong option is picked
    /// (two word dimension keys, two kanji "j:大"/"j:太", or two kana ids)
    var confusion: [String]?
}

struct Exercise: Identifiable, Equatable {
    let id = UUID()
    let kind: ExerciseKind
    /// the kana being practised (kana exercises)
    var item: KanaItem?
    var options: [Choice] = []
    /// kana confusion drill: true = show the glyph, choose the reading; false = hear it, choose the glyph
    var showGlyph = true
    /// the word being practised (word exercises)
    var vocab: Vocab?
    /// word confusion drills: the side of the word the pair was mixed up on
    var dimension: WordDimension?
    /// word exercises: show the extra clue (the meaning on 読み/字形 drills, the reading when the spelling is ambiguous)
    var hint = false

    static func == (a: Exercise, b: Exercise) -> Bool { a.id == b.id }

    /// The kana or the word ("w:…")
    var unitID: String { vocab?.unitID ?? item?.id ?? "" }

    var title: String { kind.title }

    var optionsAreGlyphs: Bool { kind == .confusion && !showGlyph }

    /// Word exercises whose options are Japanese words (vs Chinese meanings)
    var optionsAreWords: Bool { kind == .wordConfusion && dimension != .meaning }

    /// Mora count used for typing speed limits
    var parts: Int { vocab?.parts.count ?? 1 }
}

struct Outcome: Equatable {
    let correct: Bool
    let seconds: Double
    let grade: SpeedGrade?
    var chosenID: String?
    var typed: String?
    var confusedWith: KanaItem?
    var gaveUp = false
    /// the confusion pair recorded by this answer (word exercises)
    var noted: [String]?
}

enum PracticePhase: Equatable {
    case question
    case feedback(Outcome)
    /// the group's questions are answered: spelling is offered
    case groupDone
    /// 小结: the group's items and how each went
    case summary
    /// nothing left for today
    case dayDone
}

enum PracticeFocus: Equatable {
    /// due reviews, then new kana and words
    case auto
    /// the weakest kana and words, nothing new
    case weak
    /// only pairs the user mixed up
    case confusion
}

/// What a group is for. Kana and words never share a group.
enum GroupKind: Equatable {
    case review, new, weak, confusion
}

enum GroupStage: Equatable {
    /// new items, one card each
    case intro
    /// one question per item; a wrong one comes back at the end
    case quiz
    /// optional: type the reading
    case spell
}

enum ItemResult: Equatable {
    case pending
    /// right the first time
    case right
    /// wrong, asked again at the end
    case missed
    /// wrong first, right later
    case recovered
    /// 斩
    case skipped
}

struct GroupItem: Identifiable, Equatable {
    /// kana id, word unit "w:…", or a confusion pair key
    let id: String
    /// confusion practice: the two ids mixed up
    var pair: [String]?
    var result: ItemResult = .pending
    var inSpelling = false
    var spell: ItemResult = .pending
    /// もう知ってる on the intro card
    var claimedKnown = false

    var kana: KanaItem? { KanaLibrary.shared.item(id) }
    var word: Vocab? { VocabLibrary.shared.word(unit: id) }
}

/// One dot of the progress row on top of a group.
struct ProgressDot: Equatable {
    enum State { case todo, seen, right, wrong, fixed, skipped }
    var state: State
    var current: Bool
}

// MARK: - Session

/// One study run, a group of ten at a time, like a word app: due reviews first, then new kana and
/// new words. Each item gets one question and its answer card; wrong ones are asked again at the
/// end of the group. Then spelling (optional) and a short summary.
@Observable
final class PracticeSession: Identifiable {
    static let groupSize = 10

    let id = UUID()
    let store: StudyStore
    let focus: PracticeFocus

    private(set) var kind: GroupKind = .review
    private(set) var items: [GroupItem] = []
    private(set) var stage: GroupStage = .quiz
    /// ids still to ask in this stage; the first is on screen, a wrong answer goes to the back
    private(set) var queue: [String] = []
    private(set) var exercise: Exercise?
    private(set) var phase: PracticePhase = .question
    /// 💡 presses on the current spelling question
    private(set) var hints = 0

    /// groups finished in this run (item ids)
    @ObservationIgnored private var finished: Set<String> = []
    @ObservationIgnored private var extraNew = 0
    @ObservationIgnored private var extraNewWords = 0
    /// starts true so the first new group is kana (learning kana unlocks more words)
    @ObservationIgnored private var lastNewWasWords = true
    @ObservationIgnored private var shownAt = Date.now
    @ObservationIgnored private var firstKeyAt: Date?

    private var lib: KanaLibrary { .shared }
    private var vocab: VocabLibrary { .shared }
    private var quiz: VocabQuiz { VocabQuiz(store: store) }

    init?(store: StudyStore, focus: PracticeFocus = .auto) {
        self.store = store
        self.focus = focus
        guard startNextGroup() else { return nil }
    }

    // MARK: Timing

    /// Called when the question is on screen.
    func begin() {
        shownAt = .now
        firstKeyAt = nil
    }

    func noteKeystroke() {
        if firstKeyAt == nil { firstKeyAt = .now }
    }

    private func elapsed(typedCount: Int = 0) -> Double {
        let now = Date.now
        guard let first = firstKeyAt else { return now.timeIntervalSince(shownAt) }
        let hesitation = max(0, now.timeIntervalSince(first) - Double(typedCount) * 0.32)
        return first.timeIntervalSince(shownAt) + hesitation
    }

    // MARK: Answers

    func choose(_ choice: Choice) {
        guard phase == .question, let ex = exercise else { return }
        var confused: KanaItem?
        if ex.vocab == nil, !choice.correct, let other = choice.itemID, other != ex.item?.id {
            confused = lib.item(other)
        }
        resolve(correct: choice.correct, seconds: elapsed(), chosen: choice, typed: nil, confusedWith: confused)
    }

    func submit(_ text: String) {
        guard phase == .question, let ex = exercise, ex.kind.isTyping else { return }
        let typed = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !typed.isEmpty else { return }
        let secs = elapsed(typedCount: typed.count)
        var ok = false
        var confused: KanaItem?
        var noted: [String]?
        if let v = ex.vocab {
            ok = Romaji.normalize(typed) == Romaji.normalize(v.romaji) || Romaji.toHiragana(typed) == v.reading
            // typed the reading of another word that shares a kanji (今日 → いま): a real mix-up
            if !ok, let other = vocab.words(romaji: typed).first(where: { o in
                o.id != v.id && o.hasKanji && !Set(o.kanji).isDisjoint(with: v.kanji)
            }) {
                noted = [v.key(.reading), other.key(.reading)]
            }
        } else if let item = ex.item {
            ok = item.acceptedAnswers.contains(typed) || Romaji.normalize(typed) == Romaji.normalize(item.romaji)
            if !ok, let other = lib.item(romaji: typed, script: item.script), other.id != item.id {
                confused = other
            }
        }
        resolve(correct: ok, seconds: secs, chosen: nil, typed: typed, confusedWith: confused, noted: noted)
    }

    /// 不知道 — a tap in the first moments is a stray double-tap from the last card, not an answer.
    func giveUp() {
        guard phase == .question, Date.now.timeIntervalSince(shownAt) > 0.45 else { return }
        resolve(correct: false, seconds: elapsed(), chosen: nil, typed: nil, confusedWith: nil, gaveUp: true)
    }

    /// 💡 — show one more character of the answer
    func hint() {
        guard phase == .question, exercise?.kind.isTyping == true else { return }
        hints += 1
    }

    private func resolve(correct: Bool, seconds: Double, chosen: Choice?, typed: String?,
                         confusedWith: KanaItem?, noted: [String]? = nil, gaveUp: Bool = false) {
        guard let ex = exercise, let id = queue.first, let i = items.firstIndex(where: { $0.id == id }) else { return }
        let unit = ex.unitID
        let (fast, ok) = ex.kind.speedLimits(parts: ex.parts)
        let grade: SpeedGrade? = correct ? (seconds <= fast ? .fast : (seconds <= ok ? .ok : .slow)) : nil

        // mix-ups: kana …
        if let other = confusedWith, let item = ex.item { store.noteConfusion(item.id, other.id) }
        if ex.kind == .confusion, correct, grade != .slow, let item = ex.item {
            for o in ex.options where o.itemID != nil && o.itemID != item.id { store.relieveConfusion(item.id, o.itemID!) }
        }
        // … and words: the pair behind the wrong option (or the typed reading)
        let pair = correct ? nil : (chosen?.confusion ?? noted)
        if let pair, pair.count == 2 { store.noteConfusion(pair[0], pair[1]) }
        if ex.kind == .wordConfusion, correct, grade != .slow {
            for o in ex.options { if let p = o.confusion, p.count == 2 { store.relieveConfusion(p[0], p[1]) } }
        }

        store.logUnit(unit, ok: correct, seconds: seconds, grade: grade)

        if stage == .spell {
            // practice: it doesn't move the schedule
            if correct, ex.item != nil { store.promoteUnit(unit, to: 3) }
            items[i].spell = correct ? (items[i].spell == .pending ? .right : .recovered) : .missed
        } else {
            let first = items[i].result == .pending
            if correct { store.promoteUnit(unit, to: 2) }
            switch kind {
            case .review, .new:
                // only the first answer is graded; asking again at the end is practice
                if first { store.reviewUnit(unit, rating(correct: correct, grade: grade, item: items[i])) }
            case .weak, .confusion:
                // extra practice: a miss means it was weaker than its schedule assumed
                if first && !correct { store.reviewUnit(unit, .again) }
            }
            items[i].result = correct ? (first ? .right : .recovered) : .missed
        }
        if !correct { queue.append(id) }

        phase = .feedback(Outcome(correct: correct, seconds: seconds, grade: grade, chosenID: chosen?.id,
                                  typed: typed, confusedWith: confusedWith, gaveUp: gaveUp, noted: pair))
    }

    /// wrong → again, slow → hard, otherwise good. A quick pick among choices can be recognition or
    /// luck, so it's "easy" only for a new item the user said they already knew.
    private func rating(correct: Bool, grade: SpeedGrade?, item: GroupItem) -> FSRS.Rating {
        guard correct else { return .again }
        switch grade ?? .ok {
        case .slow: return .hard
        case .ok: return .good
        case .fast: return kind == .new && item.claimedKnown ? .easy : .good
        }
    }

    // MARK: Flow

    /// → on the answer card
    func next() {
        guard case .feedback = phase, !queue.isEmpty else { return }
        queue.removeFirst()
        showCurrent()
    }

    /// 记住了 / 已经会了 on an intro card
    func acknowledgeIntro(alreadyKnown: Bool) {
        guard phase == .question, stage == .intro, let id = queue.first,
              let i = items.firstIndex(where: { $0.id == id }) else { return }
        store.introduceUnit(id)
        items[i].claimedKnown = alreadyKnown
        queue.removeFirst()
        showCurrent()
    }

    /// 斩 — already know it well: never asked again
    func master() {
        guard let id = queue.first, let i = items.firstIndex(where: { $0.id == id }), items[i].pair == nil else { return }
        store.masterUnit(id)
        items[i].result = .skipped
        items[i].spell = .skipped
        queue.removeAll { $0 == id }
        showCurrent()
    }

    var canMaster: Bool {
        guard let id = queue.first else { return false }
        return items.first { $0.id == id }?.pair == nil
    }

    /// 拼全部 / 拼错的
    func spell(onlyMissed: Bool) {
        guard phase == .groupDone else { return }
        for i in items.indices {
            items[i].inSpelling = items[i].result != .skipped && (!onlyMissed || items[i].result != .right)
            items[i].spell = .pending
        }
        stage = .spell
        queue = items.filter(\.inSpelling).map(\.id).shuffled()
        showCurrent()
    }

    /// → on the group-done page
    func skipSpelling() {
        guard phase == .groupDone else { return }
        phase = .summary
    }

    /// 继续 on the summary
    func continueAfterSummary() {
        guard phase == .summary else { return }
        finished.formUnion(items.map(\.id))
        if !startNextGroup() {
            exercise = nil
            phase = .dayDone
        }
    }

    /// 再学一组 on the day-done page
    func learnMore() {
        guard phase == .dayDone, focus == .auto else { return }
        extraNew += Self.groupSize
        extraNewWords += Self.groupSize
        startNextGroup()
    }

    var canLearnMore: Bool {
        focus == .auto && (!store.unlearnedInBook.isEmpty || store.unlockedNewWords > 0)
    }

    /// Show the first item in the queue, skipping anything that can't be asked; at the end, move on.
    private func showCurrent() {
        hints = 0
        while let id = queue.first {
            if let it = items.first(where: { $0.id == id }), it.result != .skipped, let ex = makeExercise(it) {
                exercise = ex
                phase = .question
                return
            }
            queue.removeFirst()
        }
        finishStage()
    }

    private func finishStage() {
        exercise = nil
        switch stage {
        case .intro:
            stage = .quiz
            queue = items.filter { $0.result != .skipped }.map(\.id).shuffled()
            if queue.isEmpty { phase = .summary } else { showCurrent() }
        case .quiz:
            let asked = items.contains { $0.result != .skipped }
            phase = asked && kind != .confusion ? .groupDone : .summary
        case .spell:
            phase = .summary
        }
    }

    // MARK: Groups

    @discardableResult
    private func startNextGroup() -> Bool {
        guard let (k, list) = nextGroup(), !list.isEmpty else { return false }
        kind = k
        items = list
        if k == .new {
            stage = .intro
            queue = list.map(\.id)
        } else {
            stage = .quiz
            queue = list.map(\.id).shuffled()
        }
        showCurrent()
        return exercise != nil
    }

    private func nextGroup() -> (GroupKind, [GroupItem])? {
        switch focus {
        case .confusion: confusionGroup().map { (GroupKind.confusion, $0) }
        case .weak: weakGroup().map { (GroupKind.weak, $0) }
        case .auto: reviewGroup().map { (GroupKind.review, $0) } ?? newGroup().map { (GroupKind.new, $0) }
        }
    }

    /// The most overdue reviews, all kana or all words (whichever is most overdue).
    private func reviewGroup() -> [GroupItem]? {
        let due = store.dueUnits().filter { !finished.contains($0) }
        guard let first = due.first else { return nil }
        let words = first.hasPrefix("w:")
        return due.filter { $0.hasPrefix("w:") == words }.prefix(Self.groupSize).map { GroupItem(id: $0) }
    }

    /// New kana or new words, taking turns when both are waiting.
    private func newGroup() -> [GroupItem]? {
        let kana = newKana(), words = newWords()
        let useWords: Bool
        switch (kana.isEmpty, words.isEmpty) {
        case (true, true): return nil
        case (false, true): useWords = false
        case (true, false): useWords = true
        case (false, false): useWords = !lastNewWasWords
        }
        lastNewWasWords = useWords
        return (useWords ? words : kana).map { GroupItem(id: $0) }
    }

    private var kanaRoom: Int { max(0, store.dailyNewLimit + extraNew - store.today.learned) }
    private var wordRoom: Int { max(0, store.dailyNewWordsLimit + extraNewWords - store.today.wordsLearned) }

    private func newKana() -> [String] {
        Array(store.unlearnedInBook.lazy.map(\.id).filter { !self.finished.contains($0) }
            .prefix(min(kanaRoom, Self.groupSize)))
    }

    private func newWords() -> [String] {
        Array(store.vocabWords.lazy
            .filter { !self.store.isIntroduced($0) && self.store.isUnlocked($0) && !self.finished.contains($0.unitID) }
            .map(\.unitID)
            .prefix(min(wordRoom, Self.groupSize)))
    }

    /// The weakest kana or words (whichever comes first), nothing new.
    private func weakGroup() -> [GroupItem]? {
        var seen: Set<String> = []
        var units: [String] = []
        for key in store.weakestIDs() {
            let u = vocab.unit(of: key)
            guard !finished.contains(u), u.hasPrefix("w:") || lib.item(u) != nil, seen.insert(u).inserted else { continue }
            units.append(u)
        }
        guard let first = units.first else { return nil }
        let words = first.hasPrefix("w:")
        return units.filter { $0.hasPrefix("w:") == words }.prefix(Self.groupSize).map { GroupItem(id: $0) }
    }

    /// Pairs the user mixed up, most often first.
    private func confusionGroup() -> [GroupItem]? {
        let pairs = store.confusions.filter { $0.value.count > 0 && !finished.contains($0.key) }
            .sorted { $0.value.count != $1.value.count ? $0.value.count > $1.value.count : $0.value.last > $1.value.last }
        var out: [GroupItem] = []
        for (key, _) in pairs where out.count < Self.groupSize {
            let ids = key.split(separator: "|").map(String.init)
            guard ids.count == 2, drill(ids) != nil else { continue }
            out.append(GroupItem(id: key, pair: ids))
        }
        return out.isEmpty ? nil : out
    }

    // MARK: Progress and summary

    var stageLabel: String {
        switch stage {
        case .intro: "新学"
        case .spell: "拼写"
        case .quiz:
            switch kind {
            case .review: "复习"
            case .new: "检验"
            case .weak: "弱项"
            case .confusion: "易混"
            }
        }
    }

    /// The dots on top: one per item of this stage, and how many are cleared.
    var progress: (cleared: Int, total: Int, dots: [ProgressDot]) {
        let current = phase == .question || isFeedback ? queue.first : nil
        let list = stage == .spell ? items.filter(\.inSpelling) : items
        let dots = list.map { it -> ProgressDot in
            let isCurrent = it.id == current
            if stage == .intro {
                let seen = !queue.contains(it.id) && it.result != .skipped
                return ProgressDot(state: it.result == .skipped ? .skipped : (seen ? .seen : .todo), current: isCurrent)
            }
            let state: ProgressDot.State = switch stage == .spell ? it.spell : it.result {
            case .pending: .todo
            case .right: .right
            case .missed: .wrong
            case .recovered: .fixed
            case .skipped: .skipped
            }
            return ProgressDot(state: state, current: isCurrent)
        }
        let cleared = dots.filter { $0.state != .todo && $0.state != .wrong }.count
        return (cleared, dots.count, dots)
    }

    private var isFeedback: Bool {
        if case .feedback = phase { return true }
        return false
    }

    var rightCount: Int { items.filter { $0.result == .right }.count }
    var missedCount: Int { items.filter { $0.result == .missed || $0.result == .recovered }.count }
    var askedCount: Int { items.filter { $0.result != .skipped }.count }

    var groupDoneTitle: String {
        switch kind {
        case .review: "本组复习完成"
        case .new: "本组新学完成"
        case .weak, .confusion: "本组练习完成"
        }
    }

    /// Reviews still due today (not counting what this run has done)
    var dueLeft: Int {
        let here = Set(items.map(\.id))
        return store.dueUnits().filter { !finished.contains($0) && !here.contains($0) }.count
    }

    /// New kana and words still allowed today
    var newLeft: Int {
        min(kanaRoom, store.unlearnedInBook.count) + min(wordRoom, store.unlockedNewWords)
    }

    /// The line under the summary, like 「今日已复习 9 个，还剩 110 个」
    var summaryNote: String {
        switch kind {
        case .review:
            let left = dueLeft
            return "今日已复习 \(store.reviewedUnitsToday) 个，"
                + (left > 0 ? "还剩 \(left) 个" : newLeft > 0 ? "复习完了，接下来学新的" : "今天的都完成了")
        case .new:
            let left = newLeft
            return "今日已新学 \(store.learnedUnitsToday) 个，" + (left > 0 ? "还剩 \(left) 个" : "今天的新内容学完了")
        case .weak, .confusion:
            return "本组答对 \(rightCount) 个，共 \(askedCount) 个"
        }
    }

    // MARK: Building questions

    private func makeExercise(_ it: GroupItem) -> Exercise? {
        if let pair = it.pair { return drill(pair) }
        switch stage {
        case .intro:
            if let w = it.word { return Exercise(kind: .wordIntro, vocab: w) }
            if let k = it.kana { return Exercise(kind: .intro, item: k) }
        case .quiz:
            if let w = it.word { return quiz.meaning(w) }
            if let k = it.kana { return choiceExercise(k) }
        case .spell:
            if let w = it.word { return quiz.spell(w) }
            if let k = it.kana { return Exercise(kind: .recall, item: k) }
        }
        return nil
    }

    /// を is pronounced like お, so treat them as the same sound
    private func sound(_ i: KanaItem) -> String { i.soundID == "wo" ? "o" : i.romaji }

    /// Distractors: the user's own confusions first, then look-alikes, same row, same group, anything.
    private func distractors(for target: KanaItem, count: Int = 3, label: (KanaItem) -> String) -> [KanaItem] {
        let pool = lib.items(script: target.script)
        let known = Set(store.records.keys)
        var picked: [KanaItem] = []
        var labels: Set<String> = [label(target)]
        var sounds: Set<String> = [sound(target)]
        func add(_ cands: [KanaItem], limit: Int, shuffle: Bool = true) {
            var n = 0
            for c in (shuffle ? cands.shuffled() : cands) where picked.count < count && n < limit {
                guard c.id != target.id, !sounds.contains(sound(c)), !labels.contains(label(c)) else { continue }
                picked.append(c); labels.insert(label(c)); sounds.insert(sound(c)); n += 1
            }
        }
        add(store.partners(of: target.id).compactMap { lib.item($0) }, limit: 2, shuffle: false)
        add(target.similar.compactMap { lib.item(kana: $0) }.filter { $0.script == target.script }, limit: 2)
        add(pool.filter { $0.row == target.row }, limit: 1)
        add(pool.filter { $0.group == target.group && known.contains($0.id) }, limit: 3)
        add(pool.filter { $0.group == target.group }, limit: 3)
        add(pool, limit: 3)
        return picked
    }

    /// The kana, four readings to choose from
    private func choiceExercise(_ item: KanaItem) -> Exercise {
        let others = distractors(for: item) { $0.romaji }
        let options = (others.map { Choice(id: $0.id, label: $0.romaji, correct: false, itemID: $0.id) }
                       + [Choice(id: item.id, label: item.romaji, correct: true, itemID: item.id)]).shuffled()
        return Exercise(kind: .kanaToRomaji, item: item, options: options)
    }

    /// A question on a pair the user mixed up: two kana, two words, or two look-alike kanji.
    private func drill(_ ids: [String]) -> Exercise? {
        if let a = lib.item(ids[0]), let b = lib.item(ids[1]) { return kanaDrill(a, b) }
        if let a = vocab.parse(ids[0]), let b = vocab.parse(ids[1]), a.dimension == b.dimension {
            // ask about a word the user has met (both, usually)
            let known = [a.word, b.word].filter { store.record($0, a.dimension) != nil }
            guard let target = known.randomElement() else { return nil }
            let other = target == a.word ? b.word : a.word
            let more = store.partners(of: target.key(a.dimension)).compactMap { vocab.parse($0)?.word }
            return quiz.drill(target, a.dimension, against: [other] + more)
        }
        if ids[0].hasPrefix("j:"), ids[1].hasPrefix("j:"), let a = ids[0].last, let b = ids[1].last {
            return quiz.kanjiDrill(a, b, avoiding: [])
        }
        return nil
    }

    /// Just the two kana the user mixed up (plus their other partners).
    private func kanaDrill(_ a: KanaItem, _ b: KanaItem) -> Exercise {
        let target = Bool.random() ? a : b
        var set = [target, target.id == a.id ? b : a]
        for pid in store.partners(of: target.id) where set.count < 4 {
            if let p = lib.item(pid), !set.contains(p), sound(p) != sound(target) { set.append(p) }
        }
        // romaji labels must differ (を/お), otherwise drill by sound → glyph
        let distinct = set.reduce(into: [KanaItem]()) { acc, i in
            if !acc.contains(where: { $0.romaji == i.romaji }) { acc.append(i) }
        }
        let showGlyph = distinct.count >= 2 && Bool.random()
        if showGlyph { set = distinct }
        let options = set.map { Choice(id: $0.id, label: showGlyph ? $0.romaji : $0.kana, correct: $0.id == target.id, itemID: $0.id) }
            .shuffled()
        return Exercise(kind: .confusion, item: target, options: options, showGlyph: showGlyph)
    }
}
