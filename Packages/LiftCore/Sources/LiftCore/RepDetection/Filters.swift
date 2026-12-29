import Foundation

/// Direct-form-II biquad. Used to band-pass accelerometer magnitude into the
/// frequency range a human rep actually occupies (~0.15–3 Hz), which removes
/// both gravity drift and hand tremor / impact spikes.
public struct Biquad: Sendable {
    private var b0: Double, b1: Double, b2: Double, a1: Double, a2: Double
    private var z1: Double = 0, z2: Double = 0

    public init(b0: Double, b1: Double, b2: Double, a0: Double, a1: Double, a2: Double) {
        self.b0 = b0 / a0; self.b1 = b1 / a0; self.b2 = b2 / a0
        self.a1 = a1 / a0; self.a2 = a2 / a0
    }

    public mutating func reset() { z1 = 0; z2 = 0 }

    public mutating func process(_ x: Double) -> Double {
        let y = b0 * x + z1
        z1 = b1 * x - a1 * y + z2
        z2 = b2 * x - a2 * y
        return y
    }

    public mutating func process(_ xs: [Double]) -> [Double] {
        xs.map { process($0) }
    }

    public static func lowPass(cutoff: Double, sampleRate: Double, q: Double = 0.70710678) -> Biquad {
        let w0 = 2 * Double.pi * cutoff / sampleRate
        let cw = cos(w0), sw = sin(w0)
        let alpha = sw / (2 * q)
        return Biquad(
            b0: (1 - cw) / 2, b1: 1 - cw, b2: (1 - cw) / 2,
            a0: 1 + alpha,    a1: -2 * cw, a2: 1 - alpha
        )
    }

    public static func highPass(cutoff: Double, sampleRate: Double, q: Double = 0.70710678) -> Biquad {
        let w0 = 2 * Double.pi * cutoff / sampleRate
        let cw = cos(w0), sw = sin(w0)
        let alpha = sw / (2 * q)
        return Biquad(
            b0: (1 + cw) / 2, b1: -(1 + cw), b2: (1 + cw) / 2,
            a0: 1 + alpha,    a1: -2 * cw,   a2: 1 - alpha
        )
    }
}

/// Cascaded high-pass then low-pass, applied forward then backward so the
/// output has zero phase lag. Lag matters here: a shifted signal would put
/// rep boundaries in the wrong place and corrupt tempo measurements.
public struct BandPass: Sendable {
    private let low: Double
    private let high: Double
    private let sampleRate: Double

    public init(low: Double, high: Double, sampleRate: Double) {
        self.low = low
        self.high = high
        self.sampleRate = sampleRate
    }

    public func filtfilt(_ input: [Double]) -> [Double] {
        guard input.count > 6 else { return input }
        var hp = Biquad.highPass(cutoff: low, sampleRate: sampleRate)
        var lp = Biquad.lowPass(cutoff: high, sampleRate: sampleRate)

        let forward = lp.process(hp.process(input))

        var hp2 = Biquad.highPass(cutoff: low, sampleRate: sampleRate)
        var lp2 = Biquad.lowPass(cutoff: high, sampleRate: sampleRate)
        let backward = lp2.process(hp2.process(forward.reversed()))

        return Array(backward.reversed())
    }
}

public enum Signal {
    /// Magnitude of a 3-axis sample, gravity included.
    public static func magnitude(x: [Double], y: [Double], z: [Double]) -> [Double] {
        let n = min(x.count, min(y.count, z.count))
        var out = [Double](repeating: 0, count: n)
        for i in 0..<n {
            let xi = x[i], yi = y[i], zi = z[i]
            let sumSq: Double = xi * xi + yi * yi + zi * zi
            out[i] = sumSq.squareRoot()
        }
        return out
    }

    public static func mean(_ v: [Double]) -> Double {
        guard !v.isEmpty else { return 0 }
        return v.reduce(0, +) / Double(v.count)
    }

    public static func median(_ v: [Double]) -> Double {
        guard !v.isEmpty else { return 0 }
        let sorted = v.sorted()
        let mid = sorted.count / 2
        return sorted.count % 2 == 1 ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2
    }

    public static func standardDeviation(_ v: [Double]) -> Double {
        guard v.count > 1 else { return 0 }
        let m = mean(v)
        let sumSq = v.reduce(0) { $0 + ($1 - m) * ($1 - m) }
        return (sumSq / Double(v.count - 1)).squareRoot()
    }

    /// RMS over a sliding window — the envelope used for set-end detection.
    public static func rmsEnvelope(_ v: [Double], window: Int) -> [Double] {
        guard window > 1, v.count >= window else { return v.map(abs) }
        var out = [Double](repeating: 0, count: v.count)
        var sumSq = 0.0
        for i in 0..<v.count {
            sumSq += v[i] * v[i]
            if i >= window { sumSq -= v[i - window] * v[i - window] }
            let n = Swift.min(i + 1, window)
            out[i] = (sumSq / Double(n)).squareRoot()
        }
        return out
    }
}
