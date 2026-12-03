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

    var title: String {
        switch self {
        case .intro: "はじめまして"
        case .kanaToRomaji: "読みを選ぶ"
        case .romajiToKana: "かなを選ぶ"
        case .listening: "聞いて選ぶ"
        case .recall: "読みを入力"
        case .confusion: "まちがえやすいかな"
        case .wordReading: "単語を読む"
        case .counterpart: "ひらがな ↔ カタカナ"
        case .dictation: "単語の聞き取り"
        }
    }

    var isTyping: Bool { self == .recall || self == .wordReading }

    /// (fast, ok) limits in seconds for a correct answer. Typing is measured from the first
    /// keystroke plus hesitation, so plain typing time isn't counted as recall time.
    func speedLimits(parts: Int) -> (Double, Double) {
        switch self {
        case .recall: (2.2, 5.5)
        case .wordReading: (1.2 + 0.6 * Double(parts), 3 + 1.3 * Double(parts))
        case .listening, .dictation: (2.6, 5.8)
        default: (2.0, 5.0)
        }
    }
}

struct Choice: Identifiable, Equatable {
    let id: String
    let label: String
    let correct: Bool
    /// the kana this option stands for (to record confusions)
    var itemID: String?
}

struct Exercise: Identifiable, Equatable {
    let id = UUID()
    let kind: ExerciseKind
    let item: KanaItem
    var options: [Choice] = []
    var word: WordEntry?
    /// confusion drill: true = show the glyph, choose the reading; false = hear it, choose the glyph
    var showGlyph = true
    /// the counterpart to choose (`.counterpart`)
    var target: KanaItem?

    static func == (a: Exercise, b: Exercise) -> Bool { a.id == b.id }

    var optionsAreGlyphs: Bool {
        switch kind {
        case .romajiToKana, .listening, .counterpart: true
        case .confusion: !showGlyph
        default: false
        }
    }
}

struct Outcome: Equatable {
    let correct: Bool
    let seconds: Double
    let grade: SpeedGrade?
    var chosenID: String?
    var typed: String?
    var confusedWith: KanaItem?
    var gaveUp = false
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
    /// weakest kana + confusion drills, no new kana
    case weak
    /// only confusion drills
    case confusion
}

// MARK: - Session

/// One continuous practice run. The user never picks what comes next: due reviews, learning steps,
/// confusion drills, new kana and word reading are interleaved from the memory state.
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
    private(set) var roundNew: [String] = []
    private(set) var roundConfusions = 0
    /// item → answered correctly every time this round
    private(set) var roundItems: [(id: String, clean: Bool)] = []

    var roundSize: Int { store.prefs.roundSize }

    private struct LearnState {
        var remaining: Int
        var mistakes: Int
        var isNew: Bool
        var dueStep: Int
        var lastGrade: SpeedGrade?
        var claimedKnown = false
    }

    @ObservationIgnored private var learning: [String: LearnState] = [:]
    @ObservationIgnored private var step = 0
    @ObservationIgnored private var recent: [String] = []
    @ObservationIgnored private var gradedThisSession: Set<String> = []
    @ObservationIgnored private var lastDrillStep = -10
    @ObservationIgnored private var extraNew = 0
    @ObservationIgnored private var shownAt = Date.now
    @ObservationIgnored private var firstKeyAt: Date?
    @ObservationIgnored private var pending: Task<Void, Never>?

    private var lib: KanaLibrary { .shared }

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
        if !choice.correct, let other = choice.itemID, other != ex.item.id {
            confused = lib.item(other)
        }
        resolve(correct: choice.correct, seconds: secs, chosenID: choice.id, typed: nil, confusedWith: confused)
    }

    func submit(_ text: String) {
        guard phase == .question, let ex = exercise else { return }
        let typed = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !typed.isEmpty else { return }
        let secs = elapsed(typedCount: typed.count)
        var ok: Bool
        var confused: KanaItem?
        if ex.kind == .wordReading, let w = ex.word {
            ok = Romaji.normalize(typed) == Romaji.normalize(w.romaji)
        } else {
            ok = ex.item.acceptedAnswers.contains(typed) || Romaji.normalize(typed) == Romaji.normalize(ex.item.romaji)
            if !ok, let other = lib.item(romaji: typed, script: ex.item.script), other.id != ex.item.id {
                confused = other
            }
        }
        resolve(correct: ok, seconds: secs, chosenID: nil, typed: typed, confusedWith: confused)
    }

    /// わからない
    func giveUp() {
        guard phase == .question else { return }
        resolve(correct: false, seconds: elapsed(), chosenID: nil, typed: nil, confusedWith: nil, gaveUp: true)
    }

    private func resolve(correct: Bool, seconds: Double, chosenID: String?, typed: String?,
                         confusedWith: KanaItem?, gaveUp: Bool = false) {
        guard let ex = exercise else { return }
        let item = ex.item
        let id = item.id
        let (fast, ok) = ex.kind.speedLimits(parts: ex.word?.parts.count ?? 1)
        let grade: SpeedGrade? = correct ? (seconds <= fast ? .fast : (seconds <= ok ? .ok : .slow)) : nil

        // confusion bookkeeping
        if let other = confusedWith {
            store.noteConfusion(id, other.id)
            roundConfusions += 1
        }
        if ex.kind == .confusion, correct, grade != .slow {
            for o in ex.options where o.itemID != nil && o.itemID != id { store.relieveConfusion(id, o.itemID!) }
        }

        store.log(id, ok: correct, seconds: seconds, grade: grade)

        // stage progress
        if correct {
            switch ex.kind {
            case .kanaToRomaji, .romajiToKana, .listening, .confusion, .counterpart: store.promote(id, to: 2)
            case .recall: store.promote(id, to: 3)
            case .wordReading, .dictation: store.promote(id, to: 4)
            case .intro: break
            }
        }

        // scheduling
        if var st = learning[id] {
            if correct {
                st.remaining -= 1
                st.lastGrade = grade
                if st.claimedKnown, grade == .fast { st.remaining = 0 }
            } else {
                st.remaining = max(st.remaining, 2)
                st.mistakes += 1
                st.claimedKnown = false
            }
            st.dueStep = step + (correct ? Int.random(in: 3...4) : 2)
            if st.remaining <= 0 {
                learning[id] = nil
                if st.isNew { store.graduate(id, mistakes: st.mistakes, grade: st.lastGrade) }
            } else {
                learning[id] = st
            }
        } else if !gradedThisSession.contains(id), store.isDue(id) {
            store.schedule(id, correct: correct, grade: grade)
            gradedThisSession.insert(id)
            if !correct {
                learning[id] = LearnState(remaining: 2, mistakes: 1, isNew: false, dueStep: step + 2)
            }
        } else if !correct {
            learning[id] = LearnState(remaining: 1, mistakes: 1, isNew: false, dueStep: step + 2)
        }

        roundAnswers += 1
        if correct {
            roundCorrect += 1
            roundTimes.append(seconds)
        }
        if let i = roundItems.firstIndex(where: { $0.id == id }) {
            if !correct { roundItems[i].clean = false }
        } else {
            roundItems.append((id, correct))
        }

        let outcome = Outcome(correct: correct, seconds: seconds, grade: grade, chosenID: chosenID,
                              typed: typed, confusedWith: confusedWith, gaveUp: gaveUp)
        phase = .feedback(outcome)

        // quick correct answers move on by themselves; words always show their meaning
        if correct && ex.kind != .wordReading && ex.kind != .dictation {
            let exID = ex.id
            pending = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(650))
                guard let self, !Task.isCancelled, self.exercise?.id == exID else { return }
                self.next()
            }
        }
    }

    // MARK: Flow

    /// 覚えた / もう知ってる on the intro card
    func acknowledgeIntro(alreadyKnown: Bool) {
        guard let ex = exercise, ex.kind == .intro else { return }
        store.introduce(ex.item.id)
        roundNew.append(ex.item.id)
        learning[ex.item.id] = LearnState(remaining: alreadyKnown ? 1 : 2, mistakes: 0, isNew: true,
                                          dueStep: step + (alreadyKnown ? 1 : 2), claimedKnown: alreadyKnown)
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

    /// 今日はもう少し新しいかなを
    func allowMoreNew() {
        extraNew += 5
        advance(skipCheckpoint: true)
    }

    /// 済 — already know this kana well
    func master() {
        guard let ex = exercise else { return }
        pending?.cancel()
        store.markMastered(ex.item.id)
        learning[ex.item.id] = nil
        advance()
    }

    private func advance(skipCheckpoint: Bool = false) {
        step += 1
        if !skipCheckpoint && roundAnswers >= roundSize {
            phase = .checkpoint
            return
        }
        if let ex = exercise {
            recent.append(ex.item.id)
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
        // 1. learning steps that are due
        if let e = learning.filter({ $0.value.dueStep <= step }).min(by: { $0.value.dueStep < $1.value.dueStep }),
           let item = lib.item(e.key) {
            return learningExercise(item, e.value)
        }
        // 2. confusion drills from the user's own mistakes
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
        // 3. spaced reviews
        if let id = store.dueIDs().first(where: { !gradedThisSession.contains($0) && learning[$0] == nil && !recent.suffix(3).contains($0) }),
           let item = lib.item(id) {
            return reviewExercise(item)
        }
        // 4. a new kana, when not too many are in flight
        if focus == .auto, learning.values.filter(\.isNew).count < 3,
           store.today.learned < store.prefs.dailyNew + extraNew,
           let item = store.nextNewItem(excluding: Set(learning.keys)) {
            return Exercise(kind: .intro, item: item)
        }
        // 5. learning items that aren't due yet (rather than idling)
        if let e = learning.min(by: { $0.value.dueStep < $1.value.dueStep }), let item = lib.item(e.key) {
            return learningExercise(item, e.value)
        }
        // 6. extra practice on the weakest kana
        if let id = store.weakestIDs().first(where: { !recent.contains($0) }), let item = lib.item(id) {
            return reviewExercise(item)
        }
        return nil
    }

    private func learningExercise(_ item: KanaItem, _ st: LearnState) -> Exercise {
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

    /// Pick an open confusion pair (weighted by how often it happened) and drill just those kana.
    private func confusionExercise() -> Exercise? {
        let pairs = store.confusionPairs.filter { !recent.suffix(2).contains($0.a.id) && !recent.suffix(2).contains($0.b.id) }
        guard !pairs.isEmpty else { return nil }
        let total = pairs.reduce(0) { $0 + $1.stat.count }
        var r = Int.random(in: 0..<max(total, 1))
        var chosen = pairs[0]
        for p in pairs {
            if r < p.stat.count { chosen = p; break }
            r -= p.stat.count
        }
        let target = Bool.random() ? chosen.a : chosen.b
        var set = [target, target.id == chosen.a.id ? chosen.b : chosen.a]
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
