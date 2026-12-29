import Testing
@testable import LiftCore

@Suite("Speech End")
struct SpeechEndDetectorTests {
    /// Levels every 0.1 s until a verdict other than waiting or speaking.
    private func run(_ level: (Double) -> Double) -> (SpeechEndDetector.Verdict, Double) {
        var detector = SpeechEndDetector()
        var step = 0
        while true {
            let t = Double(step) / 10
            let verdict = detector.hear(level: level(t), at: t)
            if verdict == .finished || verdict == .heardNothing { return (verdict, t) }
            step += 1
        }
    }

    @Test func stopsSoonAfterAPhrase() {
        let (verdict, time) = run { $0 > 0.5 && $0 < 2.0 ? -18 : -55 }
        #expect(verdict == .finished)
        #expect(time > 2.5 && time < 3.3)
    }

    @Test func worksOverLoudMusic() {
        let (verdict, time) = run { t in (t > 0.5 && t < 2.0 ? -8 : -26) + (Int(t * 10) % 2 == 0 ? 2 : -2) }
        #expect(verdict == .finished)
        #expect(time > 2.5 && time < 3.5)
    }

    @Test func aShortPauseBetweenWordsIsNotTheEnd() {
        let (_, time) = run { t in (t > 0.4 && t < 1.2) || (t > 1.7 && t < 2.6) ? -18 : -55 }
        #expect(time > 3.2)
    }

    @Test func givesUpWhenNobodySpeaks() {
        let (verdict, time) = run { _ in -40 }
        #expect(verdict == .heardNothing)
        #expect(time < 4.2)
    }

    @Test func talkingFromTheFirstInstantStillEnds() {
        let (verdict, time) = run { $0 < 1.5 ? -18 : -55 }
        #expect(verdict == .finished)
        #expect(time < 3)
    }

    @Test func neverRunsForever() {
        let (_, time) = run { Int($0 * 10) % 2 == 0 ? -10 : -40 }
        #expect(time <= 7.1)
    }
}
