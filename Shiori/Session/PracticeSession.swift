import Foundation
import Observation

// MARK: - Exercises

enum ExerciseKind: String, Equatable {
    /// 01 初めて見る — glyph, sound, origin
    case intro
    /// 02 識別 — glyph → choose romaji
    case kanaToRomaji
    /// romaji → choose glyph (reverse recall)
    case romajiToKana
    /// sound → choose glyph
    case listening
    /// 03 想起 — glyph → type romaji, no options
    case recall
    /// 易混淆辨析 — built from the user's own mistakes
    case confusion
    /// 04 読解 — read a real word made of known kana
    case wordReading
    /// ひらがな ↔ カタカナ
    case counterpart
    /// hear a real word → choose its spelling
    case dictation

    // Vocabulary — each exercise trains one dimension of one word
    /// 新しい単語 — written form, reading, meaning
    case wordIntro
    /// 意味: word → choose the meaning
    case wordMeaning
    /// 意味: meaning → choose the word
    case wordFromMeaning
    /// 意味: hear the word → choose the meaning
    case wordListening
    /// 読み: kanji → choose the reading
    case wordReadingChoice
    /// 読み: kanji → type the reading
    case wordReadingInput
    /// 字形: reading (+ meaning) → choose how it's written
    case wordForm
    /// まちがえやすい単語 — a pair the user mixed up
    case wordConfusion

    var title: String {
        switch self {
        case .intro: "初次见面"
        case .kanaToRomaji: "选读音"
        case .romajiToKana: "选假名"
        case .listening: "听音选择"
        case .recall: "输入读音"
        case .confusion: "易混假名"
        case .wordReading: "读单词"
        case .counterpart: "平假名 ↔ 片假名"
        case .dictation: "单词听写"
        case .wordIntro: "新单词"
        case .wordMeaning: "选意思"
        case .wordFromMeaning: "选单词"
        case .wordListening: "听音选意思"
        case .wordReadingChoice: "选读法"
        case .wordReadingInput: "输入读法"
        case .wordForm: "选写法"
        case .wordConfusion: "易混单词"
        }
    }

    var isTyping: Bool { self == .recall || self == .wordReading || self == .wordReadingInput }

    var isIntro: Bool { self == .intro || self == .wordIntro }

    /// (fast, ok) limits in seconds for a correct answer. Typing is measured from the first
    /// keystroke plus hesitation, so plain typing time isn't counted as recall time.
    /// Word questions get a little longer: there is a whole word (and Chinese options) to read.
    func speedLimits(parts: Int) -> (Double, Double) {
        switch self {
        case .recall: (2.2, 5.5)
        case .wordReading, .wordReadingInput: (1.2 + 0.6 * Double(parts), 3 + 1.3 * Double(parts))
        case .listening, .dictation: (2.6, 5.8)
        case .wordMeaning: (2.5, 6.0)
        case .wordFromMeaning: (2.8, 6.5)
        case .wordListening: (3.0, 6.5)
        case .wordReadingChoice: (2.4, 5.8)
        case .wordForm, .wordConfusion: (2.6, 6.0)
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
    var word: WordEntry?
    /// confusion drill: true = show the glyph, choose the reading; false = hear it, choose the glyph
    var showGlyph = true
    /// the counterpart to choose (`.counterpart`)
    var target: KanaItem?
    /// the word being practised (word exercises)
    var vocab: Vocab?
    /// which of the word's records this exercise trains (nil for the intro card)
    var dimension: WordDimension?
    /// word exercises: show the extra clue (the meaning on 読み/字形, the reading on 意味 when the spelling is ambiguous)
    var hint = false

    static func == (a: Exercise, b: Exercise) -> Bool { a.id == b.id }

    /// The memory record this exercise grades
    var recordID: String {
        if let v = vocab { return dimension.map(v.key) ?? v.unitID }
        return item?.id ?? ""
    }

    /// The kana or the word ("w:…") — used for spacing and bookmarks
    var unitID: String { vocab?.unitID ?? item?.id ?? "" }

    var title: String {
        if kind == .wordForm, let v = vocab { return v.hasKanji ? "选汉字" : "选拼写" }
        return kind.title
    }

    var optionsAreGlyphs: Bool {
        switch kind {
        case .romajiToKana, .listening, .counterpart: true
        case .confusion: !showGlyph
        default: false
        }
    }

    /// Word exercises whose options are Japanese words (vs Chinese meanings)
    var optionsAreWords: Bool {
        switch kind {
        case .wordFromMeaning, .wordReadingChoice, .wordForm: true
        case .wordConfusion: dimension != .meaning
        default: false
        }
    }

    /// Mora count used for typing speed limits
    var parts: Int { word?.parts.count ?? vocab?.parts.count ?? 1 }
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
    case checkpoint
    case empty
}

enum PracticeFocus: Equatable {
    /// the normal loop: the system decides everything
    case auto
    /// weakest kana and words + confusion drills, nothing new
    case weak
    /// only confusion drills
    case confusion
}

// MARK: - Session

/// One continuous practice run. The user never picks what comes next: due reviews, learning steps,
/// confusion drills, new kana, new words and word reading are interleaved from the memory state.
/// Kana and word dimensions share the same records, schedule and queue.
@Observable
final class PracticeSession: Identifiable {
    let id = UUID()
    let store: StudyStore
    let focus: PracticeFocus

    private(set) var exercise: Exercise?
    private(set) var phase: PracticePhase = .question
    private(set) var roundAnswers = 0
    private(set) var roundCorrect = 0
    private(set) var roundTimes: [Double] = []
    /// kana ids and word units ("w:…") introduced this round
    private(set) var roundNew: [String] = []
    private(set) var roundConfusions = 0
    /// kana id / word unit → answered correctly every time this round
    private(set) var roundItems: [(id: String, clean: Bool)] = []

    var roundSize: Int { store.prefs.roundSize }

    /// In-session learning steps, timed like Anki / FSRS: a check about a minute after the intro, then
    /// another about ten minutes later. Asking again right away only tests short-term memory.
    private static let learnSteps: [TimeInterval] = [60, 600]
    /// A review that was forgotten: the answer is shown, then checked again about ten minutes later.
    private static let relearnSteps: [TimeInterval] = [600]

    private struct LearnState {
        var steps: [TimeInterval]
        var step = 0
        var mistakes = 0
        var isNew: Bool
        var dueAt: Date
        /// earliest question index it may come back at, so it never repeats right away
        var notBefore: Int
        var claimedKnown = false
        var remaining: Int { steps.count - step }
    }

    /// record id → in-session learning steps (kana ids and word dimension keys alike)
    @ObservationIgnored private var learning: [String: LearnState] = [:]
    @ObservationIgnored private var step = 0
    /// last few units shown (kana ids / "w:…"), so the same thing doesn't come back right away
    @ObservationIgnored private var recent: [String] = []
    @ObservationIgnored private var gradedThisSession: Set<String> = []
    @ObservationIgnored private var lastDrillStep = -10
    @ObservationIgnored private var extraNew = 0
    @ObservationIgnored private var extraNewWords = 0
    @ObservationIgnored private var lastNewWasWord = false
    @ObservationIgnored private var shownAt = Date.now
    @ObservationIgnored private var firstKeyAt: Date?
    @ObservationIgnored private var pending: Task<Void, Never>?

    private var lib: KanaLibrary { .shared }
    private var vocab: VocabLibrary { .shared }
    private var quiz: VocabQuiz { VocabQuiz(store: store) }

    init?(store: StudyStore, focus: PracticeFocus = .auto) {
        self.store = store
        self.focus = focus
        guard let first = pickNext() else { return nil }
        exercise = first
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
        let secs = elapsed()
        var confused: KanaItem?
        if ex.vocab == nil, !choice.correct, let other = choice.itemID, other != ex.item?.id {
            confused = lib.item(other)
        }
        resolve(correct: choice.correct, seconds: secs, chosen: choice, typed: nil, confusedWith: confused)
    }

    func submit(_ text: String) {
        guard phase == .question, let ex = exercise else { return }
        let typed = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !typed.isEmpty else { return }
        let secs = elapsed(typedCount: typed.count)
        var ok: Bool
        var confused: KanaItem?
        var noted: [String]?
        if ex.kind == .wordReadingInput, let v = ex.vocab {
            ok = Romaji.normalize(typed) == Romaji.normalize(v.romaji) || Romaji.toHiragana(typed) == v.reading
            // typed the reading of another word that shares a kanji (今日 → いま): a real mix-up
            if !ok, let other = vocab.words(romaji: typed).first(where: { o in
                o.id != v.id && o.hasKanji && !Set(o.kanji).isDisjoint(with: v.kanji)
            }) {
                noted = [v.key(.reading), other.key(.reading)]
            }
        } else if ex.kind == .wordReading, let w = ex.word {
            ok = Romaji.normalize(typed) == Romaji.normalize(w.romaji)
        } else if let item = ex.item {
            ok = item.acceptedAnswers.contains(typed) || Romaji.normalize(typed) == Romaji.normalize(item.romaji)
            if !ok, let other = lib.item(romaji: typed, script: item.script), other.id != item.id {
                confused = other
            }
        } else {
            ok = false
        }
        resolve(correct: ok, seconds: secs, chosen: nil, typed: typed, confusedWith: confused, noted: noted)
    }

    /// わからない — sits where 次へ was, so a tap in the first moments is a stray double-tap, not an answer.
    func giveUp() {
        guard phase == .question, Date.now.timeIntervalSince(shownAt) > 0.45 else { return }
        resolve(correct: false, seconds: elapsed(), chosen: nil, typed: nil, confusedWith: nil, gaveUp: true)
    }

    private func resolve(correct: Bool, seconds: Double, chosen: Choice?, typed: String?,
                         confusedWith: KanaItem?, noted: [String]? = nil, gaveUp: Bool = false) {
        guard let ex = exercise else { return }
        let id = ex.recordID
        let (fast, ok) = ex.kind.speedLimits(parts: ex.parts)
        let grade: SpeedGrade? = correct ? (seconds <= fast ? .fast : (seconds <= ok ? .ok : .slow)) : nil

        // confusion bookkeeping — kana
        if let other = confusedWith, let item = ex.item {
            store.noteConfusion(item.id, other.id)
            roundConfusions += 1
        }
        if ex.kind == .confusion, correct, grade != .slow, let item = ex.item {
            for o in ex.options where o.itemID != nil && o.itemID != item.id { store.relieveConfusion(item.id, o.itemID!) }
        }
        // … and words: the pair behind the wrong option (or the typed reading)
        let pair = correct ? nil : (chosen?.confusion ?? noted)
        if let pair, pair.count == 2 {
            store.noteConfusion(pair[0], pair[1])
            roundConfusions += 1
        }
        if ex.kind == .wordConfusion, correct, grade != .slow {
            for o in ex.options { if let p = o.confusion, p.count == 2 { store.relieveConfusion(p[0], p[1]) } }
        }

        store.log(id, ok: correct, seconds: seconds, grade: grade)

        // stage progress
        if correct {
            switch ex.kind {
            case .kanaToRomaji, .romajiToKana, .listening, .confusion, .counterpart: store.promote(id, to: 2)
            case .recall: store.promote(id, to: 3)
            case .wordReading, .dictation: store.promote(id, to: 4)
            case .wordMeaning, .wordReadingChoice, .wordConfusion: store.promote(id, to: 2)
            case .wordFromMeaning, .wordListening, .wordReadingInput: store.promote(id, to: 3)
            case .wordForm: store.promote(id, to: ex.hint ? 2 : 3)
            case .intro, .wordIntro: break
            }
        }

        // scheduling (FSRS, graded from correctness and reaction time)
        let now = Date.now
        if var st = learning[id] {
            let g = rating(ex, correct: correct, grade: grade, learning: st)
            store.rate(id, g, now: now)
            var done = false
            switch g {
            case .again:
                st.steps = st.isNew ? Self.learnSteps : Self.relearnSteps
                st.step = 0
                st.mistakes += 1
                st.claimedKnown = false
                st.dueAt = now + st.steps[0]
            case .hard:
                // repeat this step (halfway to the next one if it's the first)
                st.dueAt = now + (st.step == 0 && st.steps.count > 1 ? (st.steps[0] + st.steps[1]) / 2 : st.steps[st.step])
            case .good:
                st.step += 1
                done = st.step >= st.steps.count
                if !done { st.dueAt = now + st.steps[st.step] }
            case .easy:
                done = true
            }
            st.notBefore = step + 3
            if done {
                learning[id] = nil
                store.scheduleReview(id)
            } else {
                learning[id] = st
                store.hold(id, until: st.dueAt)
            }
        } else if !gradedThisSession.contains(id), store.isDue(id) {
            // a spaced review, graded once per session
            gradedThisSession.insert(id)
            let g = rating(ex, correct: correct, grade: grade, learning: nil)
            store.rate(id, g, now: now)
            if g == .again { relearn(id, now: now) } else { store.scheduleReview(id) }
        } else if !correct {
            // extra practice that went wrong: it was weaker than its schedule assumed
            if gradedThisSession.insert(id).inserted { store.rate(id, .again, now: now) }
            relearn(id, now: now)
        }

        // the kana read to answer a word question count as a review of those kana
        if correct, grade != .slow {
            for part in kanaRead(in: ex) where store.isDue(part.id) && learning[part.id] == nil
                && !gradedThisSession.contains(part.id) {
                gradedThisSession.insert(part.id)
                store.rate(part.id, .good, now: now)
                store.scheduleReview(part.id)
            }
        }

        roundAnswers += 1
        if correct {
            roundCorrect += 1
            roundTimes.append(seconds)
        }
        let unit = ex.unitID
        if let i = roundItems.firstIndex(where: { $0.id == unit }) {
            if !correct { roundItems[i].clean = false }
        } else {
            roundItems.append((unit, correct))
        }

        let outcome = Outcome(correct: correct, seconds: seconds, grade: grade, chosenID: chosen?.id,
                              typed: typed, confusedWith: confusedWith, gaveUp: gaveUp, noted: pair)
        phase = .feedback(outcome)

        // quick correct answers move on by themselves; kana words always wait so their meaning can be read,
        // and a slow word answer waits too — it's worth a second look
        if !waitsForNext(ex, outcome) {
            let exID = ex.id
            let delay = ex.vocab == nil ? 650 : 1100
            pending = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(delay))
                guard let self, !Task.isCancelled, self.exercise?.id == exID else { return }
                self.next()
            }
        }
    }

    /// Whether the feedback stays until 次へ
    func waitsForNext(_ ex: Exercise, _ o: Outcome) -> Bool {
        !o.correct || ex.kind == .wordReading || ex.kind == .dictation || (ex.vocab != nil && o.grade == .slow)
    }

    // MARK: Flow

    /// 覚えた / もう知ってる on an intro card
    func acknowledgeIntro(alreadyKnown: Bool) {
        guard let ex = exercise, ex.kind.isIntro else { return }
        let now = Date.now
        if let v = ex.vocab {
            store.introduceWord(v)
            roundNew.append(v.unitID)
            // meaning after about a minute (and again after ten); reading and written form after about ten
            for (i, d) in v.dimensions.enumerated() {
                let first: TimeInterval = alreadyKnown ? 60 + Double(i) * 20 : (d == .meaning ? 60 : 600 + Double(i) * 60)
                let steps: [TimeInterval] = !alreadyKnown && d == .meaning ? Self.learnSteps : [first]
                learning[v.key(d)] = LearnState(steps: steps, isNew: true, dueAt: now + first, notBefore: step + 2 + i,
                                                claimedKnown: alreadyKnown)
                store.hold(v.key(d), until: now + first)
            }
        } else if let item = ex.item {
            store.introduce(item.id)
            roundNew.append(item.id)
            let steps: [TimeInterval] = alreadyKnown ? [60] : Self.learnSteps
            learning[item.id] = LearnState(steps: steps, isNew: true, dueAt: now + steps[0], notBefore: step + 2,
                                           claimedKnown: alreadyKnown)
            store.hold(item.id, until: now + steps[0])
        }
        advance()
    }

    func next() {
        pending?.cancel()
        pending = nil
        switch phase {
        case .feedback, .question: advance()
        default: break
        }
    }

    func continueAfterCheckpoint() {
        roundAnswers = 0
        roundCorrect = 0
        roundTimes = []
        roundNew = []
        roundConfusions = 0
        roundItems = []
        phase = .question
        advance(skipCheckpoint: true)
    }

    /// 新しく覚える +5
    func allowMoreNew() {
        extraNew += 5
        extraNewWords += 5
        advance(skipCheckpoint: true)
    }

    /// 済 — already know this kana / word well
    func master() {
        guard let ex = exercise else { return }
        pending?.cancel()
        if let v = ex.vocab {
            if ex.kind == .wordIntro { roundNew.append(v.unitID) }
            store.markWordMastered(v)
            for k in v.keys { learning[k] = nil }
        } else if let item = ex.item {
            store.markMastered(item.id)
            learning[item.id] = nil
        }
        advance()
    }

    private func advance(skipCheckpoint: Bool = false) {
        step += 1
        if !skipCheckpoint && roundAnswers >= roundSize {
            phase = .checkpoint
            return
        }
        if let ex = exercise {
            recent.append(ex.unitID)
            if recent.count > 6 { recent.removeFirst() }
        }
        if let n = pickNext() {
            exercise = n
            phase = .question
        } else {
            exercise = nil
            phase = roundAnswers > 0 ? .checkpoint : .empty
        }
    }

    // MARK: Choosing what comes next

    private func pickNext() -> Exercise? {
        let now = Date.now
        // 1. learning steps that are due
        let dueLearning = learning.filter { $0.value.dueAt <= now && $0.value.notBefore <= step }
            .sorted { $0.value.dueAt < $1.value.dueAt }
        for e in dueLearning {
            if let ex = learningExercise(e.key, e.value) { return ex }
        }
        // 2. confusion drills from the user's own mistakes (kana, words, kanji)
        let drillGap = focus == .auto ? 5 : 2
        if step - lastDrillStep >= drillGap, let ex = confusionExercise() {
            if focus == .confusion || Double.random(in: 0...1) < (focus == .auto ? 0.4 : 0.6) {
                lastDrillStep = step
                return ex
            }
        }
        if focus == .confusion {
            if let ex = confusionExercise() { lastDrillStep = step; return ex }
            return nil
        }
        // 3. spaced reviews, kana and word dimensions in one queue, most overdue first
        for id in store.dueIDs() where !gradedThisSession.contains(id) && learning[id] == nil
            && !recent.suffix(3).contains(vocab.unit(of: id)) && !siblingSeenRecently(id) {
            if let ex = reviewExercise(id) { return ex }
        }
        // 4. something new — a kana or a word — when not too much is in flight
        if focus == .auto, newInFlight < 3, let ex = newExercise() { return ex }
        // 5. first (one-minute) steps a little early, so the start of a session doesn't stall;
        //    the ten-minute steps keep waiting
        for e in learning.filter({ $0.value.steps[$0.value.step] < 300 && $0.value.notBefore <= step })
            .sorted(by: { $0.value.dueAt < $1.value.dueAt }) {
            if let ex = learningExercise(e.key, e.value) { return ex }
        }
        // 6. extra practice on the weakest kana / word dimensions while steps mature
        for id in store.weakestIDs() where learning[id] == nil && !recent.contains(vocab.unit(of: id))
            && !siblingSeenRecently(id) {
            if let ex = reviewExercise(id) { return ex }
        }
        return nil
    }

    private var wordsOn: Bool { store.prefs.modeVocab }

    /// Distinct new kana / words still on their first step (the ones waiting ten minutes don't hold up new ones)
    private var newInFlight: Int {
        Set(learning.filter { $0.value.isNew && $0.value.step == 0 }.keys.map { vocab.unit(of: $0) }).count
    }

    /// Learning checks still waiting for their time, and when the next one is due
    var waitingSteps: (count: Int, next: Date?) {
        (learning.count, learning.values.map(\.dueAt).min())
    }

    /// wrong → again, slow → hard, normal → good. Fast is "easy" only for a recalled answer (a quick pick
    /// among choices can be recognition or luck), and never while learning, where a quick answer is
    /// expected — unless the user said they already knew it.
    private func rating(_ ex: Exercise, correct: Bool, grade: SpeedGrade?, learning st: LearnState?) -> FSRS.Rating {
        guard correct else { return .again }
        switch grade ?? .ok {
        case .slow: return .hard
        case .ok: return .good
        case .fast:
            if let st { return st.claimedKnown ? .easy : .good }
            return ex.kind.isTyping || ex.kind == .dictation ? .easy : .good
        }
    }

    /// Forgotten: back into in-session steps (full learning steps if it never finished them).
    private func relearn(_ id: String, now: Date) {
        let graduated = store.record(id)?.graduated ?? false
        let steps = graduated ? Self.relearnSteps : Self.learnSteps
        learning[id] = LearnState(steps: steps, mistakes: 1, isNew: !graduated, dueAt: now + steps[0], notBefore: step + 3)
        store.hold(id, until: now + steps[0])
    }

    /// Kana the user had to read to answer a word question: the kana reading options, or the word
    /// itself when it is written in kana.
    private func kanaRead(in ex: Exercise) -> [KanaItem] {
        guard let w = ex.vocab, let d = ex.dimension else { return [] }
        let reads: Bool
        switch d {
        case .reading: reads = ex.kind == .wordReadingChoice || ex.kind == .wordConfusion
        case .meaning: reads = !w.hasKanji && [.wordMeaning, .wordFromMeaning, .wordConfusion].contains(ex.kind)
        case .form: reads = w.isKatakana
        }
        return reads ? w.parts : []
    }

    /// Another dimension of the same word was answered in the last 10 minutes: its answer is still on
    /// screen in the user's head, so wait before grading this one.
    private func siblingSeenRecently(_ id: String) -> Bool {
        guard let (w, d) = vocab.parse(id) else { return false }
        let since = Date.now.addingTimeInterval(-10 * 60)
        return w.dimensions.contains { $0 != d && (store.record(w, $0)?.lastSeen ?? .distantPast) > since }
    }

    private func newExercise() -> Exercise? {
        let kanaRoom = store.today.learned < store.dailyNewLimit + extraNew
        let wordRoom = wordsOn && store.today.wordsLearned < store.dailyNewWordsLimit + extraNewWords
        let k = kanaRoom ? store.nextNewItem(excluding: Set(learning.keys)) : nil
        let w = wordRoom ? store.nextNewWord() : nil
        // alternate when both are waiting
        let useWord: Bool
        switch (k, w) {
        case (nil, nil): return nil
        case (_?, nil): useWord = false
        case (nil, _?): useWord = true
        case (_?, _?): useWord = !lastNewWasWord
        }
        lastNewWasWord = useWord
        if useWord, let w { return Exercise(kind: .wordIntro, vocab: w) }
        if let k { return Exercise(kind: .intro, item: k) }
        return nil
    }

    private func learningExercise(_ key: String, _ st: LearnState) -> Exercise? {
        if let item = lib.item(key) { return kanaLearningExercise(item, st) }
        if let (w, d) = vocab.parse(key) {
            return quiz.learning(w, d, isNew: st.isNew, mistakes: st.mistakes, remaining: st.remaining,
                                 claimedKnown: st.claimedKnown)
        }
        return nil
    }

    private func reviewExercise(_ key: String) -> Exercise? {
        if let item = lib.item(key) { return reviewExercise(item) }
        if wordsOn, let (w, d) = vocab.parse(key) { return quiz.review(w, d) }
        return nil
    }

    private func kanaLearningExercise(_ item: KanaItem, _ st: LearnState) -> Exercise {
        if st.claimedKnown { return Exercise(kind: .recall, item: item) }
        if st.isNew && st.mistakes == 0 && st.remaining == 1 && store.prefs.modeListening {
            return choiceExercise(.listening, item)
        }
        if st.isNew { return choiceExercise(.kanaToRomaji, item) }
        return reviewExercise(item)
    }

    private func reviewExercise(_ item: KanaItem) -> Exercise {
        let prefs = store.prefs
        let stage = store.stage(item.id)
        let weak = store.proficiency(item.id) <= .fragile
        var pool: [(ExerciseKind, Double)]
        switch stage {
        case ...1: pool = [(.kanaToRomaji, 3), (.listening, 1)]
        case 2: pool = [(.kanaToRomaji, 2), (.romajiToKana, 2), (.listening, 2), (.recall, weak ? 1 : 3)]
        case 3: pool = [(.recall, 3), (.romajiToKana, 1), (.listening, 1), (.wordReading, 3), (.kanaToRomaji, weak ? 2 : 0)]
        default: pool = [(.wordReading, 3), (.recall, 2), (.dictation, 2), (.listening, 1)]
        }
        if let cp = item.counterpartID, store.stage(cp) >= 2, stage >= 2 { pool.append((.counterpart, 1)) }
        pool = pool.filter { kind, w in
            guard w > 0 else { return false }
            switch kind {
            case .romajiToKana: return prefs.modeReverse
            case .listening: return prefs.modeListening
            case .counterpart: return prefs.modeCounterpart
            case .wordReading: return prefs.modeWords && readableWord(for: item) != nil
            case .dictation: return prefs.modeDictation && readableWord(for: item) != nil
            default: return true
            }
        }
        let total = pool.reduce(0) { $0 + $1.1 }
        var r = Double.random(in: 0..<max(total, 0.001))
        var kind: ExerciseKind = .kanaToRomaji
        for (k, w) in pool {
            if r < w { kind = k; break }
            r -= w
        }
        switch kind {
        case .recall: return Exercise(kind: .recall, item: item)
        case .wordReading: return Exercise(kind: .wordReading, item: item, word: readableWord(for: item))
        case .dictation: return dictationExercise(item) ?? Exercise(kind: .recall, item: item)
        case .counterpart: return counterpartExercise(item) ?? choiceExercise(.kanaToRomaji, item)
        default: return choiceExercise(kind, item)
        }
    }

    /// A real word containing `item` whose other kana are already known (stage ≥ 2).
    private func readableWord(for item: KanaItem) -> WordEntry? {
        lib.words(containing: item.id)
            .filter { w in w.parts.count >= 2 && w.parts.allSatisfy { $0.id == item.id || store.stage($0.id) >= 2 } }
            .randomElement()
    }

    // MARK: Building options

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

    private func choiceExercise(_ kind: ExerciseKind, _ item: KanaItem) -> Exercise {
        let glyphs = kind != .kanaToRomaji
        let label: (KanaItem) -> String = { glyphs ? $0.kana : $0.romaji }
        let others = distractors(for: item, label: label)
        let options = (others.map { Choice(id: $0.id, label: label($0), correct: false, itemID: $0.id) }
                       + [Choice(id: item.id, label: label(item), correct: true, itemID: item.id)]).shuffled()
        return Exercise(kind: kind, item: item, options: options)
    }

    private func counterpartExercise(_ item: KanaItem) -> Exercise? {
        guard let target = lib.item(item.counterpartID) else { return nil }
        let others = distractors(for: target) { $0.kana }
        let options = (others.map { Choice(id: $0.id, label: $0.kana, correct: false, itemID: $0.id) }
                       + [Choice(id: target.id, label: target.kana, correct: true, itemID: target.id)]).shuffled()
        return Exercise(kind: .counterpart, item: item, options: options, target: target)
    }

    /// Pick an open confusion pair — kana, word or kanji — weighted by how often it happened, and drill it.
    private func confusionExercise() -> Exercise? {
        let avoid = recent.suffix(2)
        var pairs: [(ids: [String], count: Int)] = store.confusions.compactMap { key, stat in
            let ids = key.split(separator: "|").map(String.init)
            guard ids.count == 2, stat.count > 0 else { return nil }
            if !wordsOn, ids.contains(where: { VocabLibrary.isWordKey($0) || $0.hasPrefix("j:") }) { return nil }
            if ids.contains(where: { avoid.contains(vocab.unit(of: $0)) }) { return nil }
            return (ids, stat.count)
        }
        // weighted draw; a pair that can't be drilled right now (e.g. no learned word with that kanji) is skipped
        while !pairs.isEmpty {
            var r = Int.random(in: 0..<max(pairs.reduce(0) { $0 + $1.count }, 1))
            var index = 0
            for (i, p) in pairs.enumerated() {
                if r < p.count { index = i; break }
                r -= p.count
            }
            if let ex = drill(pairs[index].ids, avoiding: Array(avoid)) { return ex }
            pairs.remove(at: index)
        }
        return nil
    }

    private func drill(_ ids: [String], avoiding: [String]) -> Exercise? {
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
            return quiz.kanjiDrill(a, b, avoiding: avoiding)
        }
        return nil
    }

    /// Drill just two kana the user mixed up (plus their other partners).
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

    /// Hear a word, pick its spelling among versions with one kana swapped for a look-alike.
    private func dictationExercise(_ item: KanaItem) -> Exercise? {
        guard let word = readableWord(for: item) else { return nil }
        var spellings: Set<String> = [word.w]
        var options = [Choice(id: word.w, label: word.w, correct: true, itemID: item.id)]
        let swappable = [item] + word.parts.filter { $0.id != item.id }.shuffled()
        for part in swappable where options.count < 4 {
            for alt in distractors(for: part, count: 2, label: { $0.kana }) where options.count < 4 {
                let variant = word.w.replacingOccurrences(of: part.kana, with: alt.kana)
                if spellings.insert(variant).inserted {
                    options.append(Choice(id: variant, label: variant, correct: false, itemID: part.id == item.id ? alt.id : nil))
                }
            }
        }
        guard options.count >= 3 else { return nil }
        return Exercise(kind: .dictation, item: item, options: options.shuffled(), word: word)
    }

    // MARK: Round summary

    var roundAccuracy: Double? { roundAnswers == 0 ? nil : Double(roundCorrect) / Double(roundAnswers) }
    var roundAverage: Double? { roundTimes.isEmpty ? nil : roundTimes.reduce(0, +) / Double(roundTimes.count) }
}
