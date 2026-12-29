import Foundation

/// How long a set keeps the muscle loaded, and the time to aim for.
///
/// No single duration is proven best, so the default simply follows the rep
/// range: the middle of the range at a controlled pace. That keeps the timer
/// and the rep target pointing at the same finish line. Lifters can override it
/// per exercise.
public enum TimeUnderTension {

    /// A controlled rep: roughly one second up, three down.
    public static let secondsPerRep = 4.0
    /// Settable range, and the bounds of the default.
    public static let allowed = 15...90

    public static func defaultTarget(repsLow: Int, repsHigh: Int) -> Int {
        let middle = Double(repsLow + repsHigh) / 2
        let target = Int((middle * secondsPerRep / 5).rounded()) * 5
        return Swift.min(Swift.max(target, 20), 60)
    }
}

public extension RepDetectionResult {
    /// From the start of the first rep to the end of the last: a pause between
    /// reps still holds the weight.
    var timeUnderTension: Double {
        guard let first = reps.first, let last = reps.last else { return 0 }
        return Swift.max(0, last.endTime - first.startTime)
    }
}

/// Runs during a set. Starts itself at the first counted rep, so time spent
/// getting into position doesn't count.
public struct TensionClock: Equatable, Sendable {
    public let target: Double
    /// Time from before a false finish, when a set is resumed.
    public let carried: Double
    public private(set) var startedAt: Date?
    public private(set) var hasReachedTarget = false

    public init(target: Double, carried: Double = 0) {
        self.target = target
        self.carried = carried
        hasReachedTarget = carried >= target
    }

    /// `date` is when the first rep began, which is a little before it is
    /// counted. Later calls change nothing.
    public mutating func start(at date: Date) {
        if startedAt == nil { startedAt = date }
    }

    public func elapsed(at now: Date) -> Double {
        carried + (startedAt.map { Swift.max(0, now.timeIntervalSince($0)) } ?? 0)
    }

    public func progress(at now: Date) -> Double {
        target > 0 ? Swift.min(1, elapsed(at: now) / target) : 0
    }

    /// True exactly once, at the moment to tell the lifter.
    public mutating func reachesTarget(at now: Date) -> Bool {
        guard !hasReachedTarget, startedAt != nil, elapsed(at: now) >= target else { return false }
        hasReachedTarget = true
        return true
    }
}
