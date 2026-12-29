import Testing
import Foundation
@testable import LiftCore

/// PLAN.md M4: "synthetic fixtures (sine+noise+pauses per lift)".
/// Real recorded sets come later; these pin the detector's behaviour so a
/// regression in the filter or peak picker fails loudly.
@Suite("Rep Detector")
struct RepDetectorTests {

    // MARK: - Fixture generation

    /// A set of `reps` reps at `period` seconds each, with optional noise and
    /// a trailing quiet period representing racking the bar.
    static func syntheticSet(
        reps: Int,
        period: Double,
        sampleRate: Double = 50,
        amplitude: Double = 1.0,
        noise: Double = 0.0,
        trailingSilence: Double = 0.0,
        leadingSilence: Double = 0.0,
        seed: UInt64 = 42
    ) -> [Double] {
        var rng = SeededRNG(seed: seed)
        var out: [Double] = []

        let leadCount = Int(leadingSilence * sampleRate)
        for _ in 0..<leadCount {
            out.append(1.0 + (noise > 0 ? rng.nextGaussian() * noise : 0))
        }

        let totalSamples = Int(Double(reps) * period * sampleRate)
        for i in 0..<totalSamples {
            let t = Double(i) / sampleRate
            // Gravity baseline 1g plus the rep oscillation.
            var v = 1.0 + amplitude * sin(2 * .pi * t / period)
            if noise > 0 { v += rng.nextGaussian() * noise }
            out.append(v)
        }

        let tailCount = Int(trailingSilence * sampleRate)
        for _ in 0..<tailCount {
            out.append(1.0 + (noise > 0 ? rng.nextGaussian() * noise : 0))
        }
        return out
    }

    struct SeededRNG {
        var state: UInt64
        init(seed: UInt64) { state = seed &* 6364136223846793005 &+ 1442695040888963407 }
        mutating func next() -> Double {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Double((state >> 11) & 0x1F_FFFF_FFFF_FFFF) / Double(0x20_0000_0000_0000)
        }
        mutating func nextGaussian() -> Double {
            let u1 = Swift.max(next(), 1e-12), u2 = next()
            return (-2 * Foundation.log(u1)).squareRoot() * Foundation.cos(2 * .pi * u2)
        }
    }

    // MARK: - Counting

    @Test(arguments: [3, 5, 8, 10, 12])
    func countsCleanReps(_ reps: Int) {
        let signal = Self.syntheticSet(reps: reps, period: 2.0)
        let result = RepDetector(sampleRate: 50).detect(magnitude: signal)
        // Edge reps can be clipped by the window; allow +/-1.
        #expect(abs(result.count - reps) <= 1,
                "expected ~\(reps), got \(result.count)")
    }

    @Test(arguments: [5, 8, 10])
    func countsRepsWithNoise(_ reps: Int) {
        let signal = Self.syntheticSet(reps: reps, period: 2.0, noise: 0.08)
        let result = RepDetector(sampleRate: 50).detect(magnitude: signal)
        #expect(abs(result.count - reps) <= 1,
                "expected ~\(reps), got \(result.count)")
    }

    @Test func countsSlowDeadliftTempo() {
        let signal = Self.syntheticSet(reps: 5, period: 4.0, noise: 0.05)
        let result = RepDetector(profile: .deadlift, sampleRate: 50).detect(magnitude: signal)
        #expect(abs(result.count - 5) <= 1, "got \(result.count)")
    }

    @Test func countsFastCalfRaises() {
        let signal = Self.syntheticSet(reps: 15, period: 1.2, amplitude: 0.3, noise: 0.03)
        let result = RepDetector(profile: .calfRaise, sampleRate: 50).detect(magnitude: signal)
        #expect(abs(result.count - 15) <= 2, "got \(result.count)")
    }

    // MARK: - Degenerate input

    @Test func emptySignalYieldsNoReps() {
        let r = RepDetector().detect(magnitude: [])
        #expect(r.count == 0)
        #expect(r.confidence == 0)
    }

    @Test func pureNoiseYieldsFewRepsAndLowConfidence() {
        var rng = SeededRNG(seed: 7)
        let signal = (0..<500).map { _ in 1.0 + rng.nextGaussian() * 0.02 }
        let r = RepDetector().detect(magnitude: signal)
        #expect(r.confidence < 0.6, "noise should not be confidently counted")
    }

    @Test func flatSignalYieldsNoReps() {
        let signal = [Double](repeating: 1.0, count: 500)
        let r = RepDetector().detect(magnitude: signal)
        #expect(r.count == 0)
    }

    // MARK: - Tempo split (feeds the coaching cues)

    @Test func reportsConcentricAndEccentric() {
        let signal = Self.syntheticSet(reps: 8, period: 2.0)
        let r = RepDetector(sampleRate: 50).detect(magnitude: signal)
        #expect(r.concentricAvg != nil)
        #expect(r.eccentricAvg != nil)
        if let c = r.concentricAvg, let e = r.eccentricAvg {
            #expect(c > 0 && e > 0)
            // Symmetric sine: phases should be roughly equal.
            #expect(abs(c - e) < 1.0, "c=\(c) e=\(e)")
        }
    }

    @Test func repDurationsAreWithinProfileBounds() {
        let signal = Self.syntheticSet(reps: 6, period: 2.0)
        let detector = RepDetector(sampleRate: 50)
        let r = detector.detect(magnitude: signal)
        for rep in r.reps {
            #expect(rep.duration >= detector.profile.minRepDuration)
            #expect(rep.duration <= detector.profile.maxRepDuration)
        }
    }

    @Test func timestampsAreMonotonic() {
        let signal = Self.syntheticSet(reps: 10, period: 2.0)
        let ts = RepDetector(sampleRate: 50).detect(magnitude: signal).timestamps
        #expect(ts == ts.sorted(), "rep timestamps must increase")
    }

    // MARK: - Set end

    @Test func detectsSilenceAfterSet() {
        let signal = Self.syntheticSet(reps: 5, period: 2.0, noise: 0.01, trailingSilence: 5.0)
        let r = RepDetector(sampleRate: 50).detect(magnitude: signal)
        #expect(r.setEndTime != nil, "should detect the bar being racked")
        if let end = r.setEndTime {
            // Should land near the end of the reps (10s), not at time zero.
            #expect(end > 5.0, "set end too early: \(end)")
        }
    }

    /// Standing still between saying the lift and unracking the bar used to
    /// end the set on the first rep.
    @Test func quietBeforeTheFirstRepDoesNotEndTheSet() {
        let still = [Double](repeating: 1.0, count: 50 * 8)
        let lifting = still + Self.syntheticSet(reps: 5, period: 2.0, noise: 0.01)
        #expect(RepDetector(sampleRate: 50).detect(magnitude: lifting).setEndTime == nil)

        let racked = still + Self.syntheticSet(reps: 5, period: 2.0, noise: 0.01, trailingSilence: 6.0)
        let end = RepDetector(sampleRate: 50).detect(magnitude: racked).setEndTime
        #expect((end ?? 0) > 15, "got \(String(describing: end))")
    }

    @Test func noSetEndWhileStillMoving() {
        let signal = Self.syntheticSet(reps: 10, period: 2.0, noise: 0.01)
        let r = RepDetector(sampleRate: 50).detect(magnitude: signal)
        #expect(r.setEndTime == nil, "should not end a set mid-movement")
    }

    // MARK: - Confidence

    @Test func cleanRegularSetIsHighConfidence() {
        let signal = Self.syntheticSet(reps: 8, period: 2.0, noise: 0.01)
        let r = RepDetector(sampleRate: 50).detect(magnitude: signal)
        #expect(r.confidence > 0.5, "got \(r.confidence)")
    }

    @Test func confidenceIsBounded() {
        for reps in [0, 1, 3, 10] {
            let signal = reps == 0 ? [] : Self.syntheticSet(reps: reps, period: 2.0)
            let c = RepDetector(sampleRate: 50).detect(magnitude: signal).confidence
            #expect(c >= 0 && c <= 1, "confidence out of range: \(c)")
        }
    }

    // MARK: - Filters

    @Test func bandPassRemovesDCOffset() {
        let dc = [Double](repeating: 5.0, count: 500)
        let out = BandPass(low: 0.15, high: 3.0, sampleRate: 50).filtfilt(dc)
        let tail = Array(out.suffix(100))
        #expect(abs(Signal.mean(tail)) < 0.1, "DC should be removed")
    }

    @Test func bandPassPreservesInBandSine() {
        let sr = 50.0
        let signal = (0..<500).map { sin(2 * .pi * 0.5 * Double($0) / sr) }
        let out = BandPass(low: 0.15, high: 3.0, sampleRate: sr).filtfilt(signal)
        let inAmp = signal.map(abs).max() ?? 0
        let outAmp = out.map(abs).max() ?? 0
        #expect(outAmp > inAmp * 0.5, "in-band signal was over-attenuated")
    }

    @Test func bandPassRejectsHighFrequency() {
        let sr = 50.0
        let signal = (0..<500).map { sin(2 * .pi * 15.0 * Double($0) / sr) }
        let out = BandPass(low: 0.15, high: 3.0, sampleRate: sr).filtfilt(signal)
        let outAmp = out.map(abs).max() ?? 0
        #expect(outAmp < 0.2, "15 Hz should be rejected, got \(outAmp)")
    }

    @Test func magnitudeIsEuclidean() {
        let m = Signal.magnitude(x: [3], y: [4], z: [0])
        #expect(m == [5.0])
    }

    @Test func standardDeviationMatchesKnownValue() {
        let sd = Signal.standardDeviation([2, 4, 4, 4, 5, 5, 7, 9])
        #expect(abs(sd - 2.1380899) < 0.0001, "got \(sd)")
    }

    // MARK: - Sets as a wrist feels them

    /// At the slowest settings the library ships, not ones chosen to pass.
    private static let shipped = RepProfile(minRepDuration: 1, amplitudeFloor: 0.15)

    @Test(arguments: [
        LiftedSet(lowersFirst: true),
        LiftedSet(up: 1.5, down: 2.5, lowersFirst: true),
        LiftedSet(up: 0.7, down: 0.8),
        LiftedSet(pauseTop: 1),
        LiftedSet(pauseBottom: 1, lowersFirst: true),
        LiftedSet(pauseTop: 0.8, pauseBottom: 0.8),
        LiftedSet(reps: 5, travel: 0.55, pauseTop: 0.5, pauseBottom: 1.5),
        LiftedSet(travel: 0.3),
        LiftedSet(tremor: 0.04),
        LiftedSet(reps: 1),
        LiftedSet(reps: 20),
    ])
    func countsRealMovementExactly(_ set: LiftedSet) {
        for seed in 1...5 as ClosedRange<UInt64> {
            #expect(RepDetector(profile: Self.shipped).detect(magnitude: set.magnitude(seed: seed)).count == set.reps)
        }
    }

    @Test func aStillWristCountsNothing() {
        for seed in 1...5 as ClosedRange<UInt64> {
            let still = LiftedSet(reps: 0, lead: 15, tail: 15).magnitude(seed: seed)
            #expect(RepDetector(profile: Self.shipped).detect(magnitude: still).count == 0)
        }
    }

    @Test func splitsLiftingFromLowering() throws {
        let set = LiftedSet(up: 1, down: 2, tail: 8)
        let result = RepDetector(profile: Self.shipped).detect(magnitude: set.magnitude())
        let up = try #require(result.concentricAvg), down = try #require(result.eccentricAvg)
        #expect(abs(up - 1) < 0.35)
        #expect(abs(down - 2) < 0.5)
        #expect(abs(result.timeUnderTension - 24) < 1.5)
        #expect(abs((result.setEndTime ?? 0) - 27) < 1.5)
    }
}
