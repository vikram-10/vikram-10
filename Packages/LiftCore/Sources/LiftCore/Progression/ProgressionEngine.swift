import Foundation

public struct ProgressionSuggestion: Equatable, Sendable {
    public let exerciseID: String
    public let weight: Double
    public let unit: Units
    public let repsLow: Int
    public let repsHigh: Int
    /// Suggested weight minus the last one.
    public var change: Double = 0
    public let action: Action
    public let rationale: String

    public enum Action: String, Sendable, Equatable {
        case increaseWeight
        case addReps
        case hold
        case deload
        case firstTime
    }

    /// One short line for the Watch: "230lb · 5–8".
    public var displayLine: String {
        let w = ProgressionEngine.format(weight)
        return repsLow == repsHigh
            ? "\(w)\(unit.symbol) · \(repsLow)"
            : "\(w)\(unit.symbol) · \(repsLow)–\(repsHigh)"
    }

    /// The rationale in a glance, for the Watch.
    public var headline: String {
        switch action {
        case .increaseWeight: "Up \(ProgressionEngine.format(change)) \(unit.symbol)"
        case .addReps: "One more rep"
        case .hold: "Same weight"
        case .deload: "Down \(ProgressionEngine.format(-change)), rebuild"
        case .firstTime: ""
        }
    }
}

/// A user's own targets for one lift. Anything nil uses the library default.
public struct ProgressionConfig: Equatable, Sendable {
    public var repsLow: Int?
    public var repsHigh: Int?
    /// In the unit the lift is logged in.
    public var increment: Double?
    public var unit: Units?

    public init(repsLow: Int? = nil, repsHigh: Int? = nil, increment: Double? = nil, unit: Units? = nil) {
        self.repsLow = repsLow
        self.repsHigh = repsHigh
        self.increment = increment
        self.unit = unit
    }
}

/// Double progression, as set out in BRIEF.md. Deterministic and offline: the
/// number on the bar never depends on a network call or a model's mood.
///
/// In priority order:
///  - No history: the default rep range, no opinion on weight.
///  - Top of the range on every working set last session: add weight.
///  - Same weight for 2+ weeks over 3+ sessions with no gain: deload 10%.
///  - Below the range two sessions running: deload 10%.
///  - Below the range once: hold the weight.
///  - Otherwise: same weight, one more rep.
public enum ProgressionEngine {

    public static let deloadFraction = 0.90
    public static let sessionsBeforeDeload = 2
    public static let stallSessions = 3
    public static let stallDays = 14.0
    /// Sets at or above this share of the session's top weight are working
    /// sets; lighter ones are ramp-up or back-off and don't decide anything.
    public static let workingSetFraction = 0.90

    public static func suggest(
        exercise: ExerciseDef,
        history: [SessionRecord],
        unit: Units = .lb,
        config: ProgressionConfig = ProgressionConfig()
    ) -> ProgressionSuggestion {
        let low = Swift.max(1, config.repsLow ?? exercise.defaultRepRangeLow)
        let high = Swift.max(low, config.repsHigh ?? exercise.defaultRepRangeHigh)

        // Stay in the unit the lift was last logged in unless told otherwise.
        let lastUnit = history
            .sorted { $0.startedAt > $1.startedAt }
            .lazy
            .compactMap { s in s.sets.last { $0.exerciseID == exercise.id && !$0.isWarmup }?.unit }
            .first
        let unit = config.unit ?? lastUnit ?? unit

        func result(_ weight: Double, _ lo: Int, _ hi: Int, _ action: ProgressionSuggestion.Action, _ why: String) -> ProgressionSuggestion {
            var s = ProgressionSuggestion(exerciseID: exercise.id, weight: weight, unit: unit,
                                          repsLow: lo, repsHigh: hi, action: action, rationale: why)
            if let last = efforts(for: exercise.id, in: history, unit: unit).first { s.change = weight - last.weight }
            return s
        }

        let sessions = efforts(for: exercise.id, in: history, unit: unit)
        guard let latest = sessions.first else {
            return result(0, low, high, .firstTime, "No history yet — start at a weight you can control.")
        }

        let increment = config.increment ?? defaultIncrement(for: exercise, unit: unit)
        let weight = latest.weight

        if latest.worstReps >= high {
            // Nothing on the bar to add to: more reps is the overload.
            if weight == 0 {
                return result(0, latest.bestReps + 1, latest.bestReps + 1, .addReps,
                              "All sets at \(high)+. Go for \(latest.bestReps + 1), or add weight.")
            }
            return result(weight + increment, low, high, .increaseWeight,
                          "You hit \(high) on every set at \(format(weight)). Add \(format(increment)).")
        }

        func deload(_ why: (String) -> String) -> ProgressionSuggestion {
            let rounded = roundToPlate(weight * deloadFraction, increment: increment)
            // Light dumbbells round back up to where they started.
            let next = Swift.max(0, rounded < weight ? rounded : weight - increment)
            return result(next, low, high, .deload, why(format(next)))
        }

        if weight > 0, isStalled(sessions) {
            return deload { "No gain at \(format(weight)) in two weeks. Drop to \($0) and rebuild." }
        }

        if latest.bestReps < low {
            let previousAlsoShort = sessions.dropFirst().first.map { $0.bestReps < low && $0.weight >= weight } ?? false
            if weight > 0, previousAlsoShort {
                return deload { "Short of \(low) reps twice. Back off to \($0) and rebuild." }
            }
            return result(weight, low, high, .hold, "Short of \(low) reps. Same weight, get \(low).")
        }

        if latest.bestReps >= high {
            return result(weight, high, high, .hold,
                          "Best set hit \(high). Get every set there to move up.")
        }

        let target = Swift.min(latest.bestReps + 1, high)
        return result(weight, target, high, .addReps, "Stay at \(format(weight)) and chase \(target) reps.")
    }

    /// Suggestions for every lift that appears in the history.
    public static func suggestAll(
        history: [SessionRecord],
        library: ExerciseLibrary,
        configs: [String: ProgressionConfig] = [:],
        unit: Units = .lb
    ) -> [ProgressionSuggestion] {
        Set(history.flatMap { $0.sets.filter { !$0.isWarmup }.map(\.exerciseID) })
            .sorted()
            .compactMap { id in
                guard let def = library.exercise(id: id) else { return nil }
                let s = suggest(exercise: def, history: history, unit: unit, config: configs[id] ?? ProgressionConfig())
                return s.action == .firstTime ? nil : s
            }
    }

    /// Library increments are in pounds; kilogram plates step in half that.
    public static func defaultIncrement(for exercise: ExerciseDef, unit: Units) -> Double {
        unit == .lb ? exercise.defaultIncrement : exercise.defaultIncrement / 2
    }

    /// Estimated 1RM (Epley). Used for progress charts and trend direction.
    public static func estimatedOneRepMax(weight: Double, reps: Int) -> Double {
        guard reps > 0 else { return 0 }
        if reps == 1 { return weight }
        return weight * (1 + Double(reps) / 30.0)
    }

    /// Total volume (weight x reps) across a session for one exercise.
    public static func volume(exerciseID: String, in session: SessionRecord) -> Double {
        session.sets
            .filter { $0.exerciseID == exerciseID && !$0.isWarmup }
            .reduce(0) { $0 + $1.weight * Double($1.reps) }
    }

    /// Rounds to something you can actually load on a bar.
    public static func roundToPlate(_ weight: Double, increment: Double) -> Double {
        guard increment > 0 else { return weight }
        return (weight / increment).rounded() * increment
    }

    public static func format(_ v: Double) -> String {
        if v.rounded() == v { return String(format: "%.0f", v) }
        return (v * 10).rounded() == v * 10 ? String(format: "%.1f", v) : String(format: "%.2f", v)
    }

    // MARK: - Helpers

    /// One session's worth of one lift, reduced to what the rules look at.
    private struct Effort {
        let date: Date
        let weight: Double
        let bestReps: Int
        let worstReps: Int
        var oneRepMax: Double { ProgressionEngine.estimatedOneRepMax(weight: weight, reps: bestReps) }
    }

    /// Newest first, warmups excluded.
    private static func efforts(for exerciseID: String, in history: [SessionRecord], unit: Units) -> [Effort] {
        history
            .sorted { $0.startedAt > $1.startedAt }
            .compactMap { session in
                let sets = session.sets
                    .filter { $0.exerciseID == exerciseID && !$0.isWarmup && $0.reps > 0 }
                    .map { (weight: converted($0.weight, from: $0.unit, to: unit), reps: $0.reps) }
                guard let top = sets.map(\.weight).max() else { return nil }
                let working = sets.filter { $0.weight >= top * workingSetFraction }.map(\.reps)
                let atTop = sets.filter { $0.weight == top }.map(\.reps)
                return Effort(date: session.startedAt, weight: top,
                              bestReps: atTop.max() ?? 0, worstReps: working.min() ?? 0)
            }
    }

    private static func converted(_ weight: Double, from: Units, to: Units) -> Double {
        from == to ? weight : (from.convert(weight, to: to) * 2).rounded() / 2
    }

    /// Only an unbroken run at the current weight counts, so the lighter
    /// sessions after a deload don't look like another stall.
    private static func isStalled(_ sessions: [Effort]) -> Bool {
        guard let latest = sessions.first else { return false }
        let run = sessions.prefix { $0.weight == latest.weight }
        guard run.count >= stallSessions, let first = run.last else { return false }
        guard latest.date.timeIntervalSince(first.date) >= stallDays * 86_400 else { return false }
        return latest.oneRepMax <= first.oneRepMax
    }
}
