import Foundation

/// What practice works on: a kana ("h:a") or a word ("w:<id>"). A kana has one record; a word keeps one
/// record per dimension, but is asked, graded and scheduled as one: its meaning record leads and the
/// others follow it.
extension StudyStore {
    /// The records behind a unit that exist so far, the leading one first.
    func keys(of unit: String) -> [String] {
        if let w = vocab.word(unit: unit) {
            let lead = w.key(.meaning)
            return ([lead] + w.keys.filter { $0 != lead }).filter { records[$0] != nil }
        }
        return records[unit] != nil ? [unit] : []
    }

    /// Kana and words due now, most overdue first (a word is due when any of its records is).
    func dueUnits(now: Date = .now) -> [String] {
        var due: [String: Date] = [:]
        for (key, r) in records where !r.mastered && r.due <= now {
            let unit = vocab.unit(of: key)
            guard unit.hasPrefix("w:") || library.item(unit) != nil else { continue }
            due[unit] = min(due[unit] ?? r.due, r.due)
        }
        return due.sorted { $0.value < $1.value }.map(\.key)
    }

    /// Kana and words from earlier days reviewed this study day.
    var reviewedUnitsToday: Int {
        let start = Self.studyDayStart()
        return Set(records.filter { ($0.value.lastReview ?? .distantPast) >= start && $0.value.introducedAt < start }
            .map { vocab.unit(of: $0.key) }).count
    }

    /// New kana and words started today.
    var learnedUnitsToday: Int { today.learned + today.wordsLearned }

    /// Today's work, counted in kana and words: seen today, due now, and new ones still waiting today.
    var todayProgress: (done: Int, due: Int, fresh: Int) {
        let due = dueUnits()
        let seen = Set(records.filter { Calendar.current.isDateInToday($0.value.lastSeen) }.map { vocab.unit(of: $0.key) })
        return (seen.subtracting(due).count, due.count, newAvailableToday + newWordsAvailableToday)
    }

    // MARK: Mutations

    /// First time: create the records.
    func introduceUnit(_ unit: String) {
        if let w = vocab.word(unit: unit) { introduceWord(w) } else { introduce(unit) }
    }

    /// 斩 — already known, never scheduled again.
    func masterUnit(_ unit: String) {
        if let w = vocab.word(unit: unit) { markWordMastered(w) } else { markMastered(unit) }
    }

    /// One answer: every record of the unit keeps it in its history; today's stats count it once.
    func logUnit(_ unit: String, ok: Bool, seconds: Double, grade: SpeedGrade?) {
        for (i, k) in keys(of: unit).enumerated() {
            log(k, ok: ok, seconds: seconds, grade: grade, countDay: i == 0)
        }
    }

    func promoteUnit(_ unit: String, to stage: Int) {
        for k in keys(of: unit) { promote(k, to: stage) }
    }

    /// A graded answer → new FSRS memory and the next review. The other records of a word take the
    /// leading record's memory and due date, so the word comes back as one.
    func reviewUnit(_ unit: String, _ rating: FSRS.Rating, now: Date = .now) {
        let keys = keys(of: unit)
        guard let lead = keys.first else { return }
        rate(lead, rating, now: now)
        scheduleReview(lead)
        guard let l = records[lead] else { return }
        for k in keys.dropFirst() {
            guard var r = records[k], !r.mastered else { continue }
            r.stability = l.stability
            r.difficulty = l.difficulty
            r.lastReview = l.lastReview
            r.due = l.due
            r.interval = l.interval
            r.graduated = l.graduated
            r.reps = max(r.reps, l.reps)
            r.lapses = max(r.lapses, l.lapses)
            records[k] = r
        }
    }
}
