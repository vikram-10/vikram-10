import Testing
import Foundation
@testable import LiftCore

@Suite("Set Recording")
struct SetRecordingTests {
    private func recording(rate: Double, reps: Int) -> SetRecording {
        SetRecording(header: .init(setID: "s", exerciseID: "bench", reps: reps, sampleRate: rate,
                                   startedAt: Date(timeIntervalSince1970: 1_800_000_000)),
                     samples: LiftedSet(reps: reps).magnitude(sampleRate: rate).map { .init(ax: 0, ay: 0, az: Float($0 - 1), dx: 0, dy: 0, dz: -1, gx: 0.5) })
    }

    @Test func survivesTheRoundTrip() throws {
        let original = recording(rate: 100, reps: 3)
        #expect(try SetRecording(decoding: original.encoded()) == original)
    }

    @Test func rejectsWhatItCannotRead() throws {
        #expect(throws: SetRecording.Failure.notARecording) { try SetRecording(decoding: Data("hello world".utf8)) }
        #expect(throws: SetRecording.Failure.notARecording) { try SetRecording(decoding: Data()) }
        let whole = try recording(rate: 50, reps: 1).encoded()
        #expect(throws: SetRecording.Failure.damaged) { try SetRecording(decoding: whole.dropLast(3)) }
        #expect(throws: SetRecording.Failure.damaged) { try SetRecording(decoding: whole.prefix(12)) }
    }

    /// The same set must count the same whichever sensor recorded it.
    @Test(arguments: [50.0, 100, 200])
    func replayCountsTheSameAtAnyRate(rate: Double) {
        #expect(recording(rate: rate, reps: 8).replay().count == 8)
    }

    @Test func averagingDropsOnlyTheIncompleteTail() {
        let samples = [1, 3, 5, 7, 9].map { SetRecording.Sample(ax: $0, ay: 0, az: 0, dx: 0, dy: 0, dz: -1) }
        #expect(Decimator.average(samples, by: 2).map(\.ax) == [2, 6])
        #expect(Decimator.average(samples, by: 1) == samples)
    }
}
