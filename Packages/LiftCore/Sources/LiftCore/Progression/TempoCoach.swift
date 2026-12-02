import Foundation

/// A short cue shown mid-set. Haptic-first, <= 4 words, per the UI rules.
public struct CoachingCue: Equatable, Sendable {
    public let text: String
    public let kind: Kind
    public let haptic: Haptic

    public enum Kind: String, Sendable, Equatable {
        case slowEccentric   // dropping the weight
        case pauseBottom     // bouncing out of the hole
        case nearFailure     // bar speed falling off
        case steady          // doing well, occasional reinforcement
    }

    public enum Haptic: String, Sendable, Equatable {
        case directionUp, directionDown, notification, success
    }

    public init(text: String, kind: Kind, haptic: Haptic) {
        self.text = text
        self.kind = kind
        self.haptic = haptic
    }

    public static let slowTheLowering = CoachingCue(
        text: "Slow the lowering", kind: .slowEccentric, haptic: .directionDown)
    public static let pauseAtBottom = CoachingCue(
        text: "Pause at bottom", kind: .pauseBottom, haptic: .directionUp)
    public static let nearFailure = CoachingCue(
        text: "Reps slowing", kind: .nearFailure, haptic: .notification)
    public static let stayTight = CoachingCue(
        text: "Stay tight", kind: .steady, haptic: .success)
}

/// Decides when to interrupt mid-set with a cue.
///
/// Deliberately conservative: a cue on every rep is noise, and noise gets
/// ignored. At most one cue per `minRepsBetweenCues`, and never on the first
/// two reps since there's no baseline to compare against yet.
public enum TempoCoach {

    /// Eccentric faster than this (seconds) counts as dropping the weight.
    public static let minHealthyEccentric = 1.2
    /// Fraction of baseline rep speed below which we call near-failure.
    public static let failureVelocityDrop = 0.70
    /// Reps that must pass between two cues.
    public static let minRepsBetweenCues = 2
    /// Reps used to establish the set's baseline tempo.
    public static let baselineReps = 2

    public static func evaluate(
        reps: [DetectedRep],
        lastCueRepIndex: Int?
    ) -> CoachingCue? {
        guard reps.count > baselineReps else { return nil }

        let index = reps.count - 1
        if let last = lastCueRepIndex, index - last < minRepsBetweenCues { return nil }

        guard let current = reps.last else { return nil }
        let baseline = Array(reps.prefix(baselineReps))

        // 1. Near failure takes priority — it's the safety-relevant one.
        let baselineDuration = baseline.map(\.duration).reduce(0, +) / Double(baseline.count)
        if baselineDuration > 0 {
            let speedRatio = baselineDuration / current.duration
            if speedRatio < failureVelocityDrop {
                return .nearFailure
            }
        }

        // 2. Dropping the weight.
        if current.eccentric < minHealthyEccentric {
            return .slowTheLowering
        }

        // 3. Bouncing: eccentric flows straight into concentric with no
        //    transition, showing up as an unusually short eccentric relative
        //    to this lifter's own baseline for the set.
        let baselineEccentric = baseline.map(\.eccentric).reduce(0, +) / Double(baseline.count)
        if baselineEccentric > 0, current.eccentric < baselineEccentric * 0.6 {
            return .pauseAtBottom
        }

        return nil
    }

    /// Post-set summary line, shown on the rest screen.
    public static func summary(for result: RepDetectionResult) -> String? {
        guard result.count >= 3,
              let ecc = result.eccentricAvg,
              let con = result.concentricAvg else { return nil }

        if ecc < minHealthyEccentric {
            return String(format: "Eccentric %.1fs — aim for 2s", ecc)
        }
        let ratio = ecc / Swift.max(con, 0.01)
        if ratio > 1.4 {
            return String(format: "Good control — %.1fs down", ecc)
        }
        return String(format: "%.1fs up / %.1fs down", con, ecc)
    }
}
