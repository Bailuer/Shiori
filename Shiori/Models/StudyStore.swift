import Foundation
import Observation

// MARK: - Memory model (shared by every practice type)

/// How quickly a correct answer came. Thresholds depend on the exercise (see `ExerciseKind.speedLimits`).
enum SpeedGrade: Int, Codable, Comparable {
    case fast, ok, slow
    static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    var label: String {
        switch self {
        case .fast: "快"
        case .ok: "一般"
        case .slow: "慢"
        }
    }
}

/// Mastery of one kana, judged from accuracy *and* reaction time.
enum Proficiency: Int, CaseIterable, Comparable, Identifiable {
    /// never studied
    case new
    /// last answer wrong
    case unlearned
    /// correct but slow (> ~5 s)
    case fragile
    /// correct in 2–5 s
    case basic
    /// correct in under ~2 s
    case familiar
    /// fast several times in a row and passed spaced reviews
    case fluent

    var id: Int { rawValue }
    static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }

    var label: String {
        switch self {
        case .new: "未学习"
        case .unlearned: "未掌握"
        case .fragile: "模糊"
        case .basic: "基本"
        case .familiar: "熟练"
        case .fluent: "牢记"
        }
    }

    /// 0…1, used for the heat map
    var heat: Double {
        switch self {
        case .new: 0
        case .unlearned: 0.14
        case .fragile: 0.32
        case .basic: 0.52
        case .familiar: 0.74
        case .fluent: 1
        }
    }
}

struct Attempt: Codable, Equatable {
    var ok: Bool
    /// effective reaction time in seconds
    var t: Double
    var g: SpeedGrade?
    var at: Date
}

/// Learning stage of a kana: 1 出会い (seen) → 2 識別 (recognises in choices) → 3 想起 (recalls by typing) → 4 読解 (reads it inside words)
enum Stage {
    static func label(_ s: Int) -> String {
        switch s {
        case ...0: "未学习"
        case 1: "初识"
        case 2: "辨认"
        case 3: "回忆"
        default: "阅读"
        }
    }
}

struct MemoryRecord: Codable, Equatable {
    var introducedAt: Date
    var stage: Int
    var due: Date
    /// days
    var interval: Double
    var ease: Double
    /// successful spaced reviews
    var reps: Int
    var lapses: Int
    var mastered: Bool
    /// finished the in-session learning steps after being introduced
    var graduated: Bool
    var lastSeen: Date
    /// last 10 attempts, newest last
    var history: [Attempt]
    var total: Int
    var correct: Int
    var timeSum: Double
    var timeN: Int
    /// FSRS memory state, nil until the first rated answer
    var stability: Double?
    var difficulty: Double?
    /// when it was last rated (learning steps and spaced reviews)
    var lastReview: Date?

    static func fresh() -> MemoryRecord {
        MemoryRecord(introducedAt: .now, stage: 1, due: .now.addingTimeInterval(60), interval: 0, ease: 2.5,
                     reps: 0, lapses: 0, mastered: false, graduated: false, lastSeen: .now, history: [],
                     total: 0, correct: 0, timeSum: 0, timeN: 0)
    }

    var accuracy: Double? { total == 0 ? nil : Double(correct) / Double(total) }
    var averageTime: Double? { timeN == 0 ? nil : timeSum / Double(timeN) }

    var proficiency: Proficiency {
        if mastered { return .fluent }
        guard let last = history.last else { return .unlearned }
        if !last.ok { return .unlearned }
        let recent = history.suffix(3)
        if recent.count == 3, recent.allSatisfy({ $0.ok && $0.g == .fast }), reps >= 2, interval >= 4 {
            return .fluent
        }
        let grades = history.suffix(3).filter(\.ok).compactMap(\.g)
        guard !grades.isEmpty else { return .basic }
        let mean = Double(grades.map(\.rawValue).reduce(0, +)) / Double(grades.count)
        switch mean {
        case ..<0.5: return .familiar
        case ..<1.5: return .basic
        default: return .fragile
        }
    }
}

struct ConfusionStat: Codable, Equatable {
    /// open mistakes between the two kana (goes down when a drill on the pair is answered quickly)
    var count = 0
    var total = 0
    var last = Date.now
}

struct DayStat: Codable, Equatable {
    /// kana introduced
    var learned = 0
    /// words introduced
    var wordsLearned = 0
    /// answers given
    var reviewed = 0
    var correct = 0
    var seconds: Double = 0
    var rtSum: Double = 0
    var rtN = 0

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        learned = try c.decodeIfPresent(Int.self, forKey: .learned) ?? 0
        wordsLearned = try c.decodeIfPresent(Int.self, forKey: .wordsLearned) ?? 0
        reviewed = try c.decodeIfPresent(Int.self, forKey: .reviewed) ?? 0
        correct = try c.decodeIfPresent(Int.self, forKey: .correct) ?? 0
        seconds = try c.decodeIfPresent(Double.self, forKey: .seconds) ?? 0
        rtSum = try c.decodeIfPresent(Double.self, forKey: .rtSum) ?? 0
        rtN = try c.decodeIfPresent(Int.self, forKey: .rtN) ?? 0
    }
}

enum KanaFontStyle: String, Codable, CaseIterable, Identifiable {
    case mincho, gothic, rounded
    var id: String { rawValue }
    var label: String {
        switch self {
        case .mincho: "明朝体"
        case .gothic: "黑体"
        case .rounded: "圆体"
        }
    }
}

struct Preferences: Codable, Equatable {
    /// questions per round before a checkpoint
    var roundSize = 20
    /// new kana introduced per day
    var dailyNew = 10
    /// new words introduced per day
    var dailyNewWords = 10
    /// mix vocabulary (new words and word reviews) into practice
    var modeVocab = true
    var autoPlay = true
    var fontStyle: KanaFontStyle = .mincho
    var modeReverse = true
    var modeListening = true
    var modeWords = true
    var modeCounterpart = true
    var modeDictation = true
    var themeID = "sakura"
    /// background and accent follow the home photo; off when a traditional colour is picked
    var followPhoto = true
    var speechRate: Double = 0.42
    /// FSRS target: the chance of still remembering an item when it comes up for review
    var retention = 0.9

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Preferences()
        roundSize = try c.decodeIfPresent(Int.self, forKey: .roundSize) ?? d.roundSize
        dailyNew = try c.decodeIfPresent(Int.self, forKey: .dailyNew) ?? d.dailyNew
        dailyNewWords = try c.decodeIfPresent(Int.self, forKey: .dailyNewWords) ?? d.dailyNewWords
        modeVocab = try c.decodeIfPresent(Bool.self, forKey: .modeVocab) ?? d.modeVocab
        autoPlay = try c.decodeIfPresent(Bool.self, forKey: .autoPlay) ?? d.autoPlay
        fontStyle = try c.decodeIfPresent(KanaFontStyle.self, forKey: .fontStyle) ?? d.fontStyle
        modeReverse = try c.decodeIfPresent(Bool.self, forKey: .modeReverse) ?? d.modeReverse
        modeListening = try c.decodeIfPresent(Bool.self, forKey: .modeListening) ?? d.modeListening
        modeWords = try c.decodeIfPresent(Bool.self, forKey: .modeWords) ?? d.modeWords
        modeCounterpart = try c.decodeIfPresent(Bool.self, forKey: .modeCounterpart) ?? d.modeCounterpart
        modeDictation = try c.decodeIfPresent(Bool.self, forKey: .modeDictation) ?? d.modeDictation
        themeID = try c.decodeIfPresent(String.self, forKey: .themeID) ?? d.themeID
        followPhoto = try c.decodeIfPresent(Bool.self, forKey: .followPhoto) ?? d.followPhoto
        speechRate = try c.decodeIfPresent(Double.self, forKey: .speechRate) ?? d.speechRate
        retention = try c.decodeIfPresent(Double.self, forKey: .retention) ?? d.retention
    }
}

private struct PersistedState: Codable {
    var version = 2
    var records: [String: MemoryRecord] = [:]
    var confusions: [String: ConfusionStat] = [:]
    var starred: Set<String> = []
    var days: [String: DayStat] = [:]
    var prefs = Preferences()
    var book: Book = .hiragana
}

// MARK: - Store

@Observable
final class StudyStore {
    var records: [String: MemoryRecord] = [:] { didSet { scheduleSave() } }
    var confusions: [String: ConfusionStat] = [:] { didSet { scheduleSave() } }
    var starred: Set<String> = [] { didSet { scheduleSave() } }
    var days: [String: DayStat] = [:] { didSet { scheduleSave() } }
    var prefs = Preferences() { didSet { scheduleSave() } }
    var book: Book = .hiragana { didSet { scheduleSave() } }

    @ObservationIgnored private var loading = true
    @ObservationIgnored private var savePending = false
    @ObservationIgnored private let url: URL
    @ObservationIgnored let library = KanaLibrary.shared
    @ObservationIgnored let vocab = VocabLibrary.shared

    init(inMemory: Bool = false) {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        url = dir.appendingPathComponent("shiori.json")
        if !inMemory, let data = try? Data(contentsOf: url),
           let s = try? JSONDecoder.iso.decode(PersistedState.self, from: data) {
            records = s.records
            confusions = s.confusions
            starred = s.starred
            days = s.days
            prefs = s.prefs
            book = s.book
        }
        loading = false
    }

    /// Coalesce the several mutations one answer makes into a single write.
    private func scheduleSave() {
        guard !loading, !savePending else { return }
        savePending = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.savePending = false
            self.save()
        }
    }

    func save() {
        let s = PersistedState(records: records, confusions: confusions, starred: starred, days: days, prefs: prefs, book: book)
        if let data = try? JSONEncoder.iso.encode(s) {
            try? data.write(to: url, options: .atomic)
        }
    }

    // MARK: Queries

    var bookItems: [KanaItem] { library.items(for: book) }

    var unlearnedInBook: [KanaItem] { bookItems.filter { records[$0.id] == nil } }

    func nextNewItem(excluding: Set<String> = []) -> KanaItem? {
        bookItems.first { records[$0.id] == nil && !excluding.contains($0.id) }
    }

    func record(_ id: String) -> MemoryRecord? { records[id] }

    func proficiency(_ id: String) -> Proficiency { records[id]?.proficiency ?? .new }

    func stage(_ id: String) -> Int { records[id]?.stage ?? 0 }

    func isDue(_ id: String, now: Date = .now) -> Bool {
        guard let r = records[id] else { return false }
        return !r.mastered && r.due <= now
    }

    /// Most overdue first
    func dueIDs(now: Date = .now) -> [String] {
        records
            .filter { !$0.value.mastered && $0.value.due <= now }
            .sorted { $0.value.due < $1.value.due }
            .map(\.key)
    }

    /// Due kana and (when the word book is on) due word dimensions
    var dueCount: Int { dueIDs().filter { prefs.modeVocab || !VocabLibrary.isWordKey($0) }.count }

    /// Spaced reviews answered today (items from earlier days, rated since this study day began).
    var reviewsDoneToday: Int {
        let start = Self.studyDayStart()
        return records.values.filter { ($0.lastReview ?? .distantPast) >= start && $0.introducedAt < start }.count
    }

    /// Today's reviews: answered so far plus still waiting (items from earlier days only).
    var reviewLoadToday: Int {
        let start = Self.studyDayStart()
        let waiting = dueIDs().filter {
            (prefs.modeVocab || !VocabLibrary.isWordKey($0)) && (records[$0]?.introducedAt ?? .now) < start
        }.count
        return reviewsDoneToday + waiting
    }

    /// Share of the daily new-item limit allowed today. Every new item is future reviews, so when
    /// today's reviews pile up, fewer new ones come in until the pile is back under control.
    var newItemShare: Double {
        switch reviewLoadToday {
        case ..<80: 1
        case ..<150: 0.5
        default: 0
        }
    }

    var dailyNewLimit: Int { Int((Double(prefs.dailyNew) * newItemShare).rounded()) }
    var dailyNewWordsLimit: Int { Int((Double(prefs.dailyNewWords) * newItemShare).rounded()) }

    var newAvailableToday: Int { max(0, min(dailyNewLimit - today.learned, unlearnedInBook.count)) }

    /// Known, not-mastered items, weakest and least recently seen first
    func weakestIDs() -> [String] {
        records
            .filter { !$0.value.mastered }
            .sorted {
                let a = $0.value.proficiency, b = $1.value.proficiency
                return a != b ? a < b : $0.value.lastSeen < $1.value.lastSeen
            }
            .map(\.key)
    }

    /// kana with a record (word dimensions are counted by `wordsStarted`)
    var totalLearned: Int { records.keys.filter { library.item($0) != nil }.count }

    func count(_ p: Proficiency, in items: [KanaItem]) -> Int {
        items.filter { proficiency($0.id) == p }.count
    }

    // MARK: Confusions

    static func pairKey(_ a: String, _ b: String) -> String { a < b ? "\(a)|\(b)" : "\(b)|\(a)" }

    func noteConfusion(_ a: String, _ b: String) {
        guard a != b else { return }
        let k = Self.pairKey(a, b)
        var c = confusions[k] ?? ConfusionStat()
        c.count += 1
        c.total += 1
        c.last = .now
        confusions[k] = c
    }

    func relieveConfusion(_ a: String, _ b: String) {
        let k = Self.pairKey(a, b)
        guard var c = confusions[k] else { return }
        c.count -= 1
        if c.count <= 0 { confusions[k] = nil } else { confusions[k] = c }
    }

    /// Open kana confusion pairs, most frequent first (word and kanji pairs: `wordConfusionPairs`)
    var confusionPairs: [(a: KanaItem, b: KanaItem, stat: ConfusionStat)] {
        confusions
            .compactMap { key, stat -> (KanaItem, KanaItem, ConfusionStat)? in
                let ids = key.split(separator: "|").map(String.init)
                guard ids.count == 2, let a = library.item(ids[0]), let b = library.item(ids[1]) else { return nil }
                return (a, b, stat)
            }
            .sorted { $0.2.count != $1.2.count ? $0.2.count > $1.2.count : $0.2.last > $1.2.last }
            .map { (a: $0.0, b: $0.1, stat: $0.2) }
    }

    /// Kana the user has mixed up with `id`, most frequent first
    func partners(of id: String) -> [String] {
        confusions
            .compactMap { key, stat -> (String, Int)? in
                let ids = key.split(separator: "|").map(String.init)
                guard ids.count == 2, ids.contains(id) else { return nil }
                return (ids[0] == id ? ids[1] : ids[0], stat.count)
            }
            .sorted { $0.1 > $1.1 }
            .map(\.0)
    }

    // MARK: Stats

    static func dayKey(_ date: Date = .now) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    var today: DayStat { days[Self.dayKey()] ?? DayStat() }

    var totalSeconds: Double { days.values.reduce(0) { $0 + $1.seconds } }

    var totalAnswers: Int { days.values.reduce(0) { $0 + $1.reviewed } }

    var overallAccuracy: Double? {
        let n = totalAnswers
        return n == 0 ? nil : Double(days.values.reduce(0) { $0 + $1.correct }) / Double(n)
    }

    var averageReaction: Double? {
        let n = days.values.reduce(0) { $0 + $1.rtN }
        return n == 0 ? nil : days.values.reduce(0) { $0 + $1.rtSum } / Double(n)
    }

    func addTime(_ seconds: Double) {
        guard seconds > 0 else { return }
        days[Self.dayKey(), default: DayStat()].seconds += seconds
    }

    /// Consecutive days (ending today or yesterday) with any activity.
    var streak: Int {
        var count = 0
        var date = Date.now
        let cal = Calendar.current
        if (days[Self.dayKey(date)]?.reviewed ?? 0) + (days[Self.dayKey(date)]?.learned ?? 0) == 0 {
            date = cal.date(byAdding: .day, value: -1, to: date)!
        }
        while let d = days[Self.dayKey(date)], d.learned + d.reviewed > 0 {
            count += 1
            date = cal.date(byAdding: .day, value: -1, to: date)!
        }
        return count
    }

    func lastDays(_ n: Int) -> [(date: Date, stat: DayStat)] {
        let cal = Calendar.current
        let start = cal.startOfDay(for: .now)
        return (0..<n).reversed().map { offset in
            let d = cal.date(byAdding: .day, value: -offset, to: start)!
            return (d, days[Self.dayKey(d)] ?? DayStat())
        }
    }

    // MARK: Mutations

    /// Study days start at 4am, so an evening session doesn't leave "tomorrow" items due right after midnight.
    static func studyDayStart(_ date: Date = .now) -> Date {
        Calendar.current.startOfDay(for: date.addingTimeInterval(-4 * 3600)).addingTimeInterval(4 * 3600)
    }

    /// Study days between two moments (0 = the same study day).
    static func studyDays(from a: Date, to b: Date) -> Int {
        Calendar.current.dateComponents([.day], from: studyDayStart(a), to: studyDayStart(b)).day ?? 0
    }

    private func dueDate(afterDays days: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: max(1, days), to: Self.studyDayStart())!
    }

    /// 01 初めて見る — creates the record (stage 1). It comes back in about a minute for its first learning step.
    func introduce(_ id: String) {
        guard records[id] == nil else { return }
        records[id] = .fresh()
        days[Self.dayKey(), default: DayStat()].learned += 1
    }

    /// Every answer, of any exercise type.
    func log(_ id: String, ok: Bool, seconds: Double, grade: SpeedGrade?) {
        guard var r = records[id] else { return }
        r.history.append(Attempt(ok: ok, t: seconds, g: grade, at: .now))
        if r.history.count > 10 { r.history.removeFirst(r.history.count - 10) }
        r.total += 1
        if ok {
            r.correct += 1
            r.timeSum += seconds
            r.timeN += 1
        }
        r.lastSeen = .now
        records[id] = r
        var d = days[Self.dayKey()] ?? DayStat()
        d.reviewed += 1
        if ok {
            d.correct += 1
            d.rtSum += seconds
            d.rtN += 1
        }
        days[Self.dayKey()] = d
    }

    func promote(_ id: String, to stage: Int) {
        guard var r = records[id], r.stage < stage else { return }
        r.stage = stage
        records[id] = r
    }

    /// One rated answer → new FSRS memory state. Doesn't move the due date.
    func rate(_ id: String, _ rating: FSRS.Rating, now: Date = .now) {
        guard var r = records[id], !r.mastered else { return }
        var memory = r.stability.map { FSRS.Memory(stability: $0, difficulty: r.difficulty ?? 5) }
        if memory == nil, r.graduated {
            // scheduled by the old interval × ease algorithm: its interval was about where recall was ~90%
            memory = FSRS.Memory(stability: max(0.5, r.interval), difficulty: min(10, max(1, 5 + (2.5 - r.ease) * 5)))
            r.lastReview = min(now, max(r.introducedAt, r.due.addingTimeInterval(-max(1, r.interval) * 86400)))
        }
        let elapsed = Self.studyDays(from: r.lastReview ?? r.introducedAt, to: now)
        let next = FSRS.next(memory, elapsedDays: elapsed, rating: rating)
        r.stability = next.stability
        r.difficulty = next.difficulty
        r.lastReview = now
        if rating == .again, r.graduated { r.lapses += 1 }
        records[id] = r
    }

    /// Finished its learning steps (or passed a review) → next review where recall is predicted
    /// to fall to the target retention.
    func scheduleReview(_ id: String) {
        guard var r = records[id], !r.mastered, let s = r.stability else { return }
        let days = FSRS.fuzzed(FSRS.interval(stability: s, retention: prefs.retention))
        r.interval = Double(days)
        r.due = dueDate(afterDays: days)
        r.reps += 1
        r.graduated = true
        records[id] = r
    }

    /// Waiting on an in-session learning step: due again at `date` (also if the app is closed meanwhile).
    func hold(_ id: String, until date: Date) {
        guard var r = records[id], !r.mastered else { return }
        r.due = date
        records[id] = r
    }

    /// 済 — the user already knows it; never schedule again.
    func markMastered(_ id: String) {
        var r = records[id] ?? .fresh()
        if records[id] == nil, library.item(id) != nil { days[Self.dayKey(), default: DayStat()].learned += 1 }
        r.mastered = true
        r.graduated = true
        r.stage = max(r.stage, 3)
        r.due = .distantFuture
        records[id] = r
    }

    func unmaster(_ id: String) {
        guard var r = records[id] else { return }
        r.mastered = false
        r.interval = 1
        r.due = dueDate(afterDays: 1)
        if r.stability == nil { r.stability = 1; r.difficulty = 5; r.lastReview = .now }
        records[id] = r
    }

    func toggleStar(_ id: String) {
        if starred.contains(id) { starred.remove(id) } else { starred.insert(id) }
    }

    func resetAll() {
        records = [:]
        confusions = [:]
        starred = []
        days = [:]
    }
}

extension JSONDecoder {
    static let iso: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()
}

extension JSONEncoder {
    static let iso: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }()
}
