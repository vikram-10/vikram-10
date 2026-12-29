import Foundation

/// What a wrist feels when it moves a real distance in a real time, rather
/// than a wave of whatever size suits the detector.
struct LiftedSet {
    var reps = 8
    /// Metres the hand travels.
    var travel = 0.4
    var up = 1.0
    var down = 1.5
    var pauseTop = 0.0
    var pauseBottom = 0.0
    /// Still time before and after, in seconds.
    var lead = 3.0
    var tail = 3.0
    /// Tremor, in g.
    var tremor = 0.015
    /// Bench and squat start by lowering; rows and deadlifts by lifting.
    var lowersFirst = false

    /// Total acceleration in g.
    func magnitude(sampleRate: Double = 50, seed: UInt64 = 1) -> [Double] {
        var rng = RepDetectorTests.SeededRNG(seed: seed)
        let rep = up + pauseTop + down + pauseBottom
        let total = lead + Double(reps) * rep + tail
        return (0..<Int(total * sampleRate)).map { i in
            let t = Double(i) / sampleRate - lead
            var a = 0.0
            if t >= 0, t < Double(reps) * rep {
                let phase = t.truncatingRemainder(dividingBy: rep)
                a = lowersFirst
                    ? -stroke(phase, down) + stroke(phase - down - pauseBottom, up)
                    : stroke(phase, up) - stroke(phase - up - pauseTop, down)
            }
            return 1 + a / 9.81 + rng.nextGaussian() * tremor
        }
    }

    /// Acceleration of a smooth (minimum-jerk) move, zero outside it.
    private func stroke(_ t: Double, _ duration: Double) -> Double {
        guard t >= 0, t < duration else { return 0 }
        let s = t / duration
        return travel / (duration * duration) * (60 * s - 180 * s * s + 120 * s * s * s)
    }
}
