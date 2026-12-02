import Foundation

public struct ProgressionSuggestion: Equatable, Sendable {
    public let exerciseID: String
    public let weight: Double
    public let unit: Units
    public let repsLow: Int
    public let repsHigh: Int
    public let action: Action
    public let rationale: String

    public enum Action: String, Sendable, Equatable {
        case increaseWeight
        case addReps
        case hold
        case deload
        case firstTime
    }

    /// One short line for the Watch: "Try 230 · aim for 5".
    public var displayLine: String {
        let w = weight.rounded() == weight
            ? String(format: "%.0f", weight)
            : String(format: "%.1f", weight)
        return repsLow == repsHigh
            ? "\(w)\(unit.symbol) · \(repsLow)"
            : "\(w)\(unit.symbol) · \(repsLow)–\(repsHigh)"
    }
}

/// Deterministic progression, used offline and as the fallback when Bedrock
/// is unreachable or returns something unusable.
///
/// Rules, in priority order:
///  - No history: suggest the exercise's default range, no weight opinion.
///  - Two consecutive sessions hitting the top of the range: add weight.
///  - Hit the top of the range once: hold weight, aim for the top again.
///  - Below the bottom of the range twice running: deload 10%.
///  - Otherwise: hold and add reps.
public enum ProgressionEngine {

    public static let deloadFraction = 0.90
    public static let sessionsBeforeIncrease = 2
    public static let sessionsBeforeDeload = 2

    public static func suggest(
        exercise: ExerciseDef,
        history: [SessionRecord],
        unit: Units = .lb
    ) -> ProgressionSuggestion {
        let working = workingSets(for: exercise.id, in: history)

        guard let latest = working.first, !latest.isEmpty else {
            return ProgressionSuggestion(
                exerciseID: exercise.id,
                weight: 0,
                unit: unit,
                repsLow: exercise.defaultRepRangeLow,
                repsHigh: exercise.defaultRepRangeHigh,
                action: .firstTime,
                rationale: "No history yet — start at a weight you can control."
            )
        }

        let topSet = latest.max { $0.weight < $1.weight }!
        let currentWeight = topSet.weight
        let bestReps = latest.filter { $0.weight == currentWeight }.map(\.reps).max() ?? 0
        let low = exercise.defaultRepRangeLow
        let high = exercise.defaultRepRangeHigh
        let increment = exercise.defaultIncrement

        // Did the previous session also hit the top of the range at this weight?
        let previousHitTop: Bool = {
            guard working.count > 1 else { return false }
            let prev = working[1]
            guard let prevTop = prev.max(by: { $0.weight < $1.weight }) else { return false }
            guard prevTop.weight >= currentWeight else { return false }
            let prevBest = prev.filter { $0.weight == prevTop.weight }.map(\.reps).max() ?? 0
            return prevBest >= high
        }()

        let previousBelowLow: Bool = {
            guard working.count > 1 else { return false }
            let prev = working[1]
            guard let prevTop = prev.max(by: { $0.weight < $1.weight }) else { return false }
            let prevBest = prev.filter { $0.weight == prevTop.weight }.map(\.reps).max() ?? 0
            return prevBest < low
        }()

        if bestReps >= high && previousHitTop {
            let next = roundToPlate(currentWeight + increment, increment: increment)
            return ProgressionSuggestion(
                exerciseID: exercise.id, weight: next, unit: unit,
                repsLow: low, repsHigh: high, action: .increaseWeight,
                rationale: "You hit \(bestReps) at \(fmt(currentWeight)) twice running. Add \(fmt(increment))."
            )
        }

        if bestReps >= high {
            return ProgressionSuggestion(
                exerciseID: exercise.id, weight: currentWeight, unit: unit,
                repsLow: high, repsHigh: high, action: .hold,
                rationale: "Top of the range once. Repeat \(high) to earn the jump."
            )
        }

        if bestReps < low && previousBelowLow {
            let next = roundToPlate(currentWeight * deloadFraction, increment: increment)
            return ProgressionSuggestion(
                exerciseID: exercise.id, weight: next, unit: unit,
                repsLow: low, repsHigh: high, action: .deload,
                rationale: "Short of \(low) reps twice. Back off to \(fmt(next)) and rebuild."
            )
        }

        return ProgressionSuggestion(
            exerciseID: exercise.id, weight: currentWeight, unit: unit,
            repsLow: Swift.min(bestReps + 1, high), repsHigh: high, action: .addReps,
            rationale: "Stay at \(fmt(currentWeight)) and chase \(Swift.min(bestReps + 1, high)) reps."
        )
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

    // MARK: - Helpers

    /// Working sets per session, newest session first, warmups excluded.
    private static func workingSets(for exerciseID: String, in history: [SessionRecord]) -> [[SetRecord]] {
        history
            .sorted { $0.startedAt > $1.startedAt }
            .map { session in
                session.sets.filter { $0.exerciseID == exerciseID && !$0.isWarmup }
            }
            .filter { !$0.isEmpty }
    }

    private static func fmt(_ v: Double) -> String {
        v.rounded() == v ? String(format: "%.0f", v) : String(format: "%.1f", v)
    }
}
