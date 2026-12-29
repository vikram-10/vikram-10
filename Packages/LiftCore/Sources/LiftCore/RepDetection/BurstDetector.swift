import Foundation

/// A stretch of rhythmic movement that looks like a set but was never logged.
public struct MovementBurst: Equatable, Sendable {
    public let startTime: Double
    public let endTime: Double
    public let estimatedReps: Int
    public let confidence: Double

    public var duration: Double { endTime - startTime }

    public init(startTime: Double, endTime: Double, estimatedReps: Int, confidence: Double) {
        self.startTime = startTime
        self.endTime = endTime
        self.estimatedReps = estimatedReps
        self.confidence = confidence
    }
}

/// Finds sets the user forgot to log (PLAN.md M7).
///
/// Runs over the low-rate between-sets stream. The goal is a short
/// end-of-workout prompt — "looked like 3 more sets, add them?" — so the
/// bar for flagging is deliberately high: sustained, rhythmic, repeated
/// movement only. Walking and fidgeting must not trigger it.
public enum BurstDetector {

    /// A burst must contain at least this many plausible reps.
    public static let minReps = 3
    /// And last at least this long, to exclude incidental movement.
    public static let minDuration = 6.0
    /// Gap that separates two bursts.
    public static let minGapBetweenBursts = 5.0
    /// Rhythm requirement: coefficient of variation of rep spacing.
    public static let maxRepSpacingCV = 0.25
    /// Steps and arm swings are just as steady as reps, but quicker.
    public static let minRepSpacing = 1.3
    /// Amplitude consistency. Band-pass filtering smooths cadence enough that
    /// spacing alone lets irregular movement through; reps in a real set are
    /// also of similar size, whereas incidental motion varies a lot.
    public static let maxAmplitudeCV = 0.25

    public static func detect(
        magnitude: [Double],
        sampleRate: Double,
        profile: RepProfile = RepProfile(),
        loggedSetTimes: [ClosedRange<Double>] = []
    ) -> [MovementBurst] {
        guard magnitude.count > Int(sampleRate * minDuration) else { return [] }

        let detector = RepDetector(profile: profile, sampleRate: sampleRate)
        let result = detector.detect(magnitude: magnitude)
        guard result.reps.count >= minReps else { return [] }

        // Group reps into bursts separated by quiet gaps.
        var groups: [[DetectedRep]] = []
        var current: [DetectedRep] = []
        for rep in result.reps {
            if let last = current.last, rep.startTime - last.endTime > minGapBetweenBursts {
                groups.append(current)
                current = []
            }
            current.append(rep)
        }
        if !current.isEmpty { groups.append(current) }

        return groups.compactMap { group -> MovementBurst? in
            guard group.count >= minReps, let first = group.first, let last = group.last else { return nil }
            let span = last.endTime - first.startTime
            guard span >= minDuration else { return nil }

            // Rhythm check: real sets have evenly spaced reps.
            guard group.count >= 2 else { return nil }
            var spacings: [Double] = []
            for i in 1..<group.count {
                spacings.append(group[i].peakTime - group[i - 1].peakTime)
            }
            let meanSpacing = Signal.mean(spacings)
            guard meanSpacing >= minRepSpacing else { return nil }
            let cv = Signal.standardDeviation(spacings) / meanSpacing
            guard cv <= maxRepSpacingCV else { return nil }

            let amplitudes = group.map(\.amplitude)
            let meanAmp = Signal.mean(amplitudes)
            guard meanAmp > 0 else { return nil }
            let ampCV = Signal.standardDeviation(amplitudes) / meanAmp
            guard ampCV <= maxAmplitudeCV else { return nil }

            // Skip anything overlapping a set the user already logged.
            let range = first.startTime...last.endTime
            if loggedSetTimes.contains(where: { $0.overlaps(range) }) { return nil }

            let rhythmScore = Swift.max(0, 1 - cv / maxRepSpacingCV)
            let lengthScore = Swift.min(1, Double(group.count) / 8)
            return MovementBurst(
                startTime: first.startTime,
                endTime: last.endTime,
                estimatedReps: group.count,
                confidence: Swift.min(1, 0.6 * rhythmScore + 0.4 * lengthScore)
            )
        }
    }
}
