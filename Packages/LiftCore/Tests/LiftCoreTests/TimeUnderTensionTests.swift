import Testing
import Foundation
@testable import LiftCore

@Suite("Time Under Tension")
struct TimeUnderTensionTests {
    private let t0 = Date(timeIntervalSince1970: 1_000)

    /// `#expect` cannot call a mutating method directly.
    private func reached(_ clock: inout TensionClock, _ now: Date) -> Bool { clock.reachesTarget(at: now) }

    @Test(arguments: [(6, 10, 30), (8, 12, 40), (3, 6, 20), (1, 1, 20), (15, 25, 60)])
    func defaultFollowsTheRepRange(low: Int, high: Int, expected: Int) {
        #expect(TimeUnderTension.defaultTarget(repsLow: low, repsHigh: high) == expected)
    }

    @Test func nothingCountsBeforeTheFirstRep() {
        var clock = TensionClock(target: 30)
        #expect(clock.elapsed(at: t0.addingTimeInterval(60)) == 0)
        let r1 = reached(&clock, t0.addingTimeInterval(60)); #expect(r1 == false)
    }

    @Test func targetIsAnnouncedOnce() {
        var clock = TensionClock(target: 30)
        clock.start(at: t0)
        clock.start(at: t0.addingTimeInterval(10)) // ignored
        let r2 = reached(&clock, t0.addingTimeInterval(29)); #expect(r2 == false)
        let r3 = reached(&clock, t0.addingTimeInterval(30)); #expect(r3 == true)
        let r4 = reached(&clock, t0.addingTimeInterval(31)); #expect(r4 == false)
        #expect(clock.progress(at: t0.addingTimeInterval(45)) == 1)
    }

    @Test func aResumedSetKeepsItsTime() {
        var clock = TensionClock(target: 30, carried: 20)
        clock.start(at: t0)
        #expect(clock.elapsed(at: t0.addingTimeInterval(5)) == 25)
        let r5 = reached(&clock, t0.addingTimeInterval(10)); #expect(r5 == true)
    }

    @Test func aSetResumedPastTheTargetStaysQuiet() {
        var clock = TensionClock(target: 30, carried: 34)
        clock.start(at: t0)
        let r6 = reached(&clock, t0.addingTimeInterval(1)); #expect(r6 == false)
    }

    @Test func measuredFromFirstRepToLast() {
        let reps = [DetectedRep(startTime: 2, endTime: 5, peakTime: 3, amplitude: 1),
                    DetectedRep(startTime: 6, endTime: 10, peakTime: 7, amplitude: 1)]
        #expect(RepDetectionResult(reps: reps, confidence: 1, setEndTime: nil).timeUnderTension == 8)
        #expect(RepDetectionResult(reps: [], confidence: 0, setEndTime: nil).timeUnderTension == 0)
    }
}
