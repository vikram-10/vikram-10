import Testing
import Foundation
@testable import LiftCore

@Suite("Movement")
struct MovementTests {
    private struct V { var x, y, z: Double }

    /// A set travelling along `direction`, felt by a wrist held so that down is `down`.
    private func samples(_ set: LiftedSet, direction: V, down: V, rate: Double = 50) -> [SetRecording.Sample] {
        var rng = RepDetectorTests.SeededRNG(seed: 9)
        return set.magnitude(sampleRate: rate).map { value in
            let a = value - 1
            func n() -> Double { rng.nextGaussian() * 0.01 }
            return .init(ax: Float(a * direction.x + n()), ay: Float(a * direction.y + n()), az: Float(a * direction.z + n()),
                         dx: Float(down.x), dy: Float(down.y), dz: Float(down.z))
        }
    }

    private func count(_ samples: [SetRecording.Sample], rate: Double = 50) -> Int {
        let profile = RepProfile(minRepDuration: 1, amplitudeFloor: 0.15)
        return RepDetector(profile: profile, sampleRate: rate)
            .detect(magnitude: Movement.alongLift(samples, sampleRate: rate, profile: profile)).count
    }

    @Test func verticalLiftsCountHoweverTheWristIsHeld() {
        #expect(count(samples(LiftedSet(), direction: V(x: 0, y: 0, z: 1), down: V(x: 0, y: 0, z: -1))) == 8)
        #expect(count(samples(LiftedSet(), direction: V(x: 0.6, y: -0.8, z: 0), down: V(x: -0.6, y: 0.8, z: 0))) == 8)
    }

    /// Seated rows and chest-press machines, facing any way.
    @Test(arguments: [0.0, 0.5, 1.2, 2.0, 2.9])
    func levelLiftsCount(facing: Double) {
        let direction = V(x: cos(facing), y: sin(facing), z: 0), down = V(x: 0, y: 0, z: -1)
        #expect(count(samples(LiftedSet(), direction: direction, down: down)) == 8)
        #expect(count(samples(LiftedSet(pauseTop: 1), direction: direction, down: down)) == 8)
        #expect(count(samples(LiftedSet(reps: 12, up: 1.5, down: 2), direction: direction, down: down)) == 12)
    }

    /// The hand goes out and back on the way up, and again on the way down.
    @Test func aCurlIsNotCountedTwice() {
        let up = LiftedSet(travel: 0.5, up: 1, down: 1, tremor: 0)
        let out = LiftedSet(reps: 16, travel: 0.25, up: 0.5, down: 0.5, tremor: 0)
        let curl = zip(up.magnitude(), out.magnitude()).map { v, h in
            SetRecording.Sample(ax: Float(h - 1), ay: 0, az: Float(v - 1), dx: 0, dy: 0, dz: -1)
        }
        #expect(count(curl) == 8)
    }

    @Test func aStillWristHasNoDirection() {
        #expect(count(samples(LiftedSet(reps: 0, lead: 15, tail: 15), direction: V(x: 1, y: 0, z: 0), down: V(x: 0, y: 0, z: -1))) == 0)
        #expect(count([]) == 0)
    }
}
