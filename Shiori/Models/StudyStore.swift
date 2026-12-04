import Foundation
import Observation

// MARK: - Memory model (shared by every practice type)

/// How quickly a correct answer came. Thresholds depend on the exercise (see `ExerciseKind.speedLimits`).
enum SpeedGrade: Int, Codable, Comparable {
    case fast, ok, slow
    static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    var label: String {
        switch self {
        case .fast: "速い"
        case .ok: "ふつう"
        case .slow: "ゆっくり"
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
        case .new: "未学習"
        case .unlearned: "未習得"
        case .fragile: "うろ覚え"
        case .basic: "基本"
        case .familiar: "習熟"
        case .fluent: "定着"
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
        case ...0: "未学習"
        case 1: "出会い"
        case 2: "識別"
        case 3: "想起"
        default: "読解"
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

    static func fresh() -> MemoryRecord {
        MemoryRecord(introducedAt: .now, stage: 1, due: .now.addingTimeInterval(10 * 60), interval: 0, ease: 2.4,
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
        case .mincho: "明朝"
        case .gothic: "ゴシック"
        case .rounded: "丸ゴシック"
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

    var newAvailableToday: Int { max(0, min(prefs.dailyNew - today.learned, unlearnedInBook.count)) }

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

    private func dueDate(afterDays interval: Double) -> Date {
        let cal = Calendar.current
        let start = cal.startOfDay(for: .now)
        let days = max(1, Int(interval.rounded()))
        // due at 4am so an evening session doesn't leave "tomorrow" items due right after midnight
        return cal.date(byAdding: .hour, value: 4, to: cal.date(byAdding: .day, value: days, to: start)!)!
    }

    /// 01 初めて見る — creates the record (stage 1). It stays due in 10 minutes until it graduates.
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

    /// A new kana passed its in-session learning steps → first spaced interval.
    func graduate(_ id: String, mistakes: Int, grade: SpeedGrade?) {
        guard var r = records[id], !r.graduated else { return }
        r.graduated = true
        r.interval = (mistakes == 0 && grade == .fast) ? 2 : 1
        r.ease = mistakes == 0 ? 2.5 : (mistakes == 1 ? 2.3 : 2.1)
        r.reps = 1
        r.due = dueDate(afterDays: r.interval)
        records[id] = r
    }

    /// First answer on a due item: spaced-repetition update, scaled by reaction speed.
    func schedule(_ id: String, correct: Bool, grade: SpeedGrade?) {
        guard var r = records[id] else { return }
        if correct {
            switch grade ?? .ok {
            case .fast:
                r.interval = max(1, max(r.interval, 1) * r.ease * 1.15)
                r.ease = min(3.0, r.ease + 0.05)
            case .ok:
                r.interval = max(1, max(r.interval, 1) * r.ease)
            case .slow:
                r.interval = max(1, max(r.interval, 1) * 1.2)
                r.ease = max(1.3, r.ease - 0.1)
            }
            r.reps += 1
        } else {
            r.interval = 1
            r.ease = max(1.3, r.ease - 0.2)
            r.lapses += 1
        }
        r.graduated = true
        r.due = dueDate(afterDays: r.interval)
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
