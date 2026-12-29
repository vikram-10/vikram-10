import Foundation

/// Turns three axes of wrist motion into the one that carries the lift.
///
/// Most lifts travel up and down, and the Watch always knows which way that
/// is. Rows and seated presses travel level, in whatever direction the lifter
/// happens to face, so that direction is found from the movement itself.
public enum Movement {

    /// Level travel wins only when it clearly dominates. A curl swings the
    /// hand out and back once each way, which on its own would count double.
    public static let levelPreference = 2.0

    /// Acceleration in g along the lift.
    public static func alongLift(_ samples: [SetRecording.Sample], sampleRate: Double,
                                 profile: RepProfile = RepProfile()) -> [Double] {
        let up = samples.map(\.upward)
        let level = samples.map(\.level)
        let axis = mainDirection(level)
        let side = level.map { $0.x * axis.x + $0.y * axis.y + $0.z * axis.z }

        let detector = RepDetector(profile: profile, sampleRate: sampleRate)
        let upSpeed = Signal.standardDeviation(detector.speed(of: up))
        let sideSpeed = Signal.standardDeviation(detector.speed(of: side))
        return sideSpeed > upSpeed * levelPreference ? side : up
    }

    struct Vector: Equatable { var x = 0.0, y = 0.0, z = 0.0 }

    /// The direction with the most movement in it, by power iteration.
    static func mainDirection(_ v: [Vector]) -> Vector {
        var xx = 0.0, yy = 0.0, zz = 0.0, xy = 0.0, xz = 0.0, yz = 0.0
        for p in v {
            xx += p.x * p.x; yy += p.y * p.y; zz += p.z * p.z
            xy += p.x * p.y; xz += p.x * p.z; yz += p.y * p.z
        }
        // Starting from the liveliest axis can't be at right angles to the answer.
        var d = xx >= yy && xx >= zz ? Vector(x: 1) : (yy >= zz ? Vector(y: 1) : Vector(z: 1))
        for _ in 0..<30 {
            let n = Vector(x: xx * d.x + xy * d.y + xz * d.z,
                           y: xy * d.x + yy * d.y + yz * d.z,
                           z: xz * d.x + yz * d.y + zz * d.z)
            let length = (n.x * n.x + n.y * n.y + n.z * n.z).squareRoot()
            guard length > 1e-12 else { return d }
            d = Vector(x: n.x / length, y: n.y / length, z: n.z / length)
        }
        return d
    }
}

extension SetRecording.Sample {
    /// Acceleration against gravity.
    var upward: Double { -(Double(ax) * Double(dx) + Double(ay) * Double(dy) + Double(az) * Double(dz)) }

    /// What is left once the vertical part is taken out.
    var level: Movement.Vector {
        let u = upward
        return .init(x: Double(ax) + u * Double(dx), y: Double(ay) + u * Double(dy), z: Double(az) + u * Double(dz))
    }
}
