import Foundation

/// FSRS-6 memory model (Free Spaced Repetition Scheduler, open-spaced-repetition, MIT), with its
/// default parameters. Each record has a stability (days until recall drops to 90%) and a
/// difficulty (1…10, how hard it is to make the memory last longer). The next review is placed
/// where the predicted chance of remembering falls to the target retention.
nonisolated enum FSRS {
    /// 栞 grades from correctness and reaction time instead of asking the user:
    /// wrong → again, slow → hard, normal → good, fast → easy (recall answers only).
    enum Rating: Int { case again = 1, hard, good, easy }

    struct Memory: Equatable {
        var stability: Double
        var difficulty: Double
    }

    static let w: [Double] = [
        0.212, 1.2931, 2.3065, 8.2956, 6.4133, 0.8334, 3.0194, 0.001, 1.8722, 0.1666, 0.796,
        1.4835, 0.0614, 0.2629, 1.6483, 0.6014, 1.8729, 0.5425, 0.0912, 0.0658, 0.1542,
    ]
    static let decay = -w[20]
    static let factor = pow(0.9, 1 / decay) - 1

    /// Chance of recalling it after `days` days.
    static func retrievability(days: Double, stability s: Double) -> Double {
        pow(1 + factor * days / s, decay)
    }

    /// Days until recall falls to `retention`.
    static func interval(stability s: Double, retention: Double) -> Double {
        s / factor * (pow(retention, 1 / decay) - 1)
    }

    /// Memory after one rating. `elapsedDays` counts study days since the previous rating
    /// (0 = same day, which uses the short-term update).
    static func next(_ m: Memory?, elapsedDays: Int, rating g: Rating) -> Memory {
        guard let m else {
            return Memory(stability: max(w[g.rawValue - 1], 0.001), difficulty: clamp(initialDifficulty(g)))
        }
        let s: Double
        if elapsedDays < 1 {
            s = shortTermStability(m.stability, g)
        } else {
            let r = retrievability(days: Double(elapsedDays), stability: m.stability)
            s = g == .again ? forgetStability(m.difficulty, m.stability, r) : recallStability(m.difficulty, m.stability, r, g)
        }
        return Memory(stability: max(s, 0.001), difficulty: nextDifficulty(m.difficulty, g))
    }

    /// Whole days for an interval, spread a little so reviews don't bunch up on one day.
    static func fuzzed(_ days: Double) -> Int {
        let ivl = min(max(days, 1), 3650)
        guard ivl >= 2.5 else { return max(1, Int(ivl.rounded())) }
        var delta = 1.0
        delta += 0.15 * max(0, min(ivl, 7) - 2.5)
        delta += 0.10 * max(0, min(ivl, 20) - 7)
        delta += 0.05 * max(0, ivl - 20)
        let lo = max(2, Int((ivl - delta).rounded()))
        let hi = max(lo, Int((ivl + delta).rounded()))
        return Int.random(in: lo...hi)
    }

    // MARK: Model

    private static func clamp(_ d: Double) -> Double { min(max(d, 1), 10) }

    private static func initialDifficulty(_ g: Rating) -> Double {
        w[4] - exp(w[5] * Double(g.rawValue - 1)) + 1
    }

    private static func nextDifficulty(_ d: Double, _ g: Rating) -> Double {
        let delta = -w[6] * Double(g.rawValue - 3)
        let damped = d + (10 - d) * delta / 9
        // mean reversion towards the difficulty of an "easy" first answer
        return clamp(w[7] * initialDifficulty(.easy) + (1 - w[7]) * damped)
    }

    private static func shortTermStability(_ s: Double, _ g: Rating) -> Double {
        var inc = exp(w[17] * (Double(g.rawValue) - 3 + w[18])) * pow(s, -w[19])
        if g != .again { inc = max(inc, 1) }
        return s * inc
    }

    private static func recallStability(_ d: Double, _ s: Double, _ r: Double, _ g: Rating) -> Double {
        let hard = g == .hard ? w[15] : 1
        let easy = g == .easy ? w[16] : 1
        return s * (1 + exp(w[8]) * (11 - d) * pow(s, -w[9]) * (exp((1 - r) * w[10]) - 1) * hard * easy)
    }

    private static func forgetStability(_ d: Double, _ s: Double, _ r: Double) -> Double {
        let longTerm = w[11] * pow(d, -w[12]) * (pow(s + 1, w[13]) - 1) * exp((1 - r) * w[14])
        let shortTerm = s / exp(w[17] * w[18])
        return min(longTerm, shortTerm)
    }
}
