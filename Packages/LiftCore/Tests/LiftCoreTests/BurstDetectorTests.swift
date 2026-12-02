import Testing
import Foundation
@testable import LiftCore

/// PLAN.md M7: "burst detector fixtures".
/// The cost of a false positive here is nagging the user about sets they
/// never did, so most of these tests are about *not* firing.
@Suite("Burst Detector")
struct BurstDetectorTests {

    private typealias Fixture = RepDetectorTests

    private func quiet(_ seconds: Double, sampleRate: Double = 50, noise: Double = 0.01, seed: UInt64 = 3) -> [Double] {
        var rng = Fixture.SeededRNG(seed: seed)
        return (0..<Int(seconds * sampleRate)).map { _ in 1.0 + rng.nextGaussian() * noise }
    }

    // MARK: - Positive detection

    @Test func findsASingleUnloggedSet() {
        let signal = quiet(3) + Fixture.syntheticSet(reps: 8, period: 2.0, noise: 0.02) + quiet(5)
        let bursts = BurstDetector.detect(magnitude: signal, sampleRate: 50)
        #expect(bursts.count >= 1, "should flag one unlogged set")
        if let b = bursts.first {
            #expect(b.estimatedReps >= BurstDetector.minReps)
            #expect(b.confidence > 0)
        }
    }

    @Test func separatesTwoSetsByTheGapBetweenThem() {
        let signal = Fixture.syntheticSet(reps: 6, period: 2.0, noise: 0.02)
            + quiet(20)
            + Fixture.syntheticSet(reps: 6, period: 2.0, noise: 0.02)
        let bursts = BurstDetector.detect(magnitude: signal, sampleRate: 50)
        #expect(bursts.count >= 2, "a 20s rest should split the bursts, got \(bursts.count)")
    }

    // MARK: - Must not fire

    @Test func ignoresStillness() {
        #expect(BurstDetector.detect(magnitude: quiet(60), sampleRate: 50).isEmpty)
    }

    @Test func ignoresEmptyInput() {
        #expect(BurstDetector.detect(magnitude: [], sampleRate: 50).isEmpty)
    }

    @Test func ignoresTooFewReps() {
        let signal = quiet(3) + Fixture.syntheticSet(reps: 2, period: 2.0, noise: 0.02) + quiet(3)
        let bursts = BurstDetector.detect(magnitude: signal, sampleRate: 50)
        #expect(bursts.allSatisfy { $0.estimatedReps >= BurstDetector.minReps })
    }

    @Test func ignoresBriefMovement() {
        let signal = quiet(2) + Fixture.syntheticSet(reps: 3, period: 0.8, noise: 0.02) + quiet(2)
        let bursts = BurstDetector.detect(magnitude: signal, sampleRate: 50)
        #expect(bursts.allSatisfy { $0.duration >= BurstDetector.minDuration })
    }

    @Test func ignoresArrhythmicMovement() {
        // Gesturing / reaching: both cadence *and* effort vary from motion to
        // motion. Uniform-amplitude oscillation at a varying tempo would just
        // be a set performed with inconsistent timing, so the amplitude
        // variation is the part that makes this genuinely not a set.
        var rng = Fixture.SeededRNG(seed: 11)
        var signal: [Double] = []
        for _ in 0..<12 {
            let period = 0.6 + rng.next() * 2.4
            let amplitude = 0.15 + rng.next() * 1.6
            signal += Fixture.syntheticSet(reps: 1, period: period,
                                           amplitude: amplitude, noise: 0.05)
            signal += quiet(rng.next() * 1.5, seed: 5)
        }
        let bursts = BurstDetector.detect(magnitude: signal, sampleRate: 50)
        #expect(bursts.isEmpty, "irregular movement should not be flagged, got \(bursts.count)")
    }

    /// Known limitation, pinned so it is a deliberate choice rather than a
    /// surprise: walking is rhythmic and evenly-sized, so it reads like a set
    /// on signal shape alone. Disambiguating it needs a different input
    /// (HealthKit activity type or step cadence), not a better threshold.
    @Test func walkingIsIndistinguishableOnSignalShapeAlone() {
        let walking = Fixture.syntheticSet(reps: 20, period: 1.0,
                                           amplitude: 0.35, noise: 0.03)
        let bursts = BurstDetector.detect(magnitude: walking, sampleRate: 50)
        #expect(!bursts.isEmpty,
                "documents that shape alone cannot reject walking")
    }

    // MARK: - Suppression of already-logged sets

    @Test func skipsSetsTheUserAlreadyLogged() {
        let signal = quiet(3) + Fixture.syntheticSet(reps: 8, period: 2.0, noise: 0.02) + quiet(5)
        let all = BurstDetector.detect(magnitude: signal, sampleRate: 50)
        guard let first = all.first else { return }

        let suppressed = BurstDetector.detect(
            magnitude: signal, sampleRate: 50,
            loggedSetTimes: [first.startTime...first.endTime]
        )
        #expect(suppressed.count < all.count, "an already-logged set must not be re-flagged")
    }

    @Test func nonOverlappingLogDoesNotSuppress() {
        let signal = quiet(3) + Fixture.syntheticSet(reps: 8, period: 2.0, noise: 0.02) + quiet(5)
        let all = BurstDetector.detect(magnitude: signal, sampleRate: 50)
        let withFarLog = BurstDetector.detect(
            magnitude: signal, sampleRate: 50,
            loggedSetTimes: [1000.0...1100.0]
        )
        #expect(withFarLog.count == all.count)
    }

    // MARK: - Invariants

    @Test func burstsAreWellFormed() {
        let signal = quiet(3) + Fixture.syntheticSet(reps: 10, period: 2.0, noise: 0.02) + quiet(8)
        for b in BurstDetector.detect(magnitude: signal, sampleRate: 50) {
            #expect(b.endTime > b.startTime)
            #expect(b.estimatedReps > 0)
            #expect(b.confidence >= 0 && b.confidence <= 1)
        }
    }
}
