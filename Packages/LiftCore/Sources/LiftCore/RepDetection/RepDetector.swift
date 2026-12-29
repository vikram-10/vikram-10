import Foundation

/// One detected repetition, including the phase split that tempo coaching needs.
public struct DetectedRep: Equatable, Sendable {
    public let startTime: Double
    public let endTime: Double
    public let peakTime: Double
    public let amplitude: Double

    public var duration: Double { endTime - startTime }
    /// Lifting phase — start to peak.
    public var concentric: Double { peakTime - startTime }
    /// Lowering phase — peak to end. This is the one lifters rush.
    public var eccentric: Double { endTime - peakTime }

    public init(startTime: Double, endTime: Double, peakTime: Double, amplitude: Double) {
        self.startTime = startTime
        self.endTime = endTime
        self.peakTime = peakTime
        self.amplitude = amplitude
    }
}

public struct RepDetectionResult: Equatable, Sendable {
    public let reps: [DetectedRep]
    public let confidence: Double
    public let setEndTime: Double?

    public var count: Int { reps.count }
    public var concentricAvg: Double? {
        reps.isEmpty ? nil : reps.map(\.concentric).reduce(0, +) / Double(reps.count)
    }
    public var eccentricAvg: Double? {
        reps.isEmpty ? nil : reps.map(\.eccentric).reduce(0, +) / Double(reps.count)
    }
    public var timestamps: [Double] { reps.map(\.peakTime) }

    public init(reps: [DetectedRep], confidence: Double, setEndTime: Double?) {
        self.reps = reps
        self.confidence = confidence
        self.setEndTime = setEndTime
    }
}

/// Counts reps from an accelerometer magnitude stream.
///
/// Approach: band-pass to the rep frequency band, then find peaks separated by
/// at least the minimum plausible rep duration and exceeding an amplitude floor
/// derived from the signal's own noise level. Rep boundaries are the troughs
/// either side of each peak, which is what makes the concentric/eccentric split
/// meaningful rather than an arbitrary halving.
public struct RepDetector: Sendable {
    public let profile: RepProfile
    public let sampleRate: Double

    public init(profile: RepProfile = RepProfile(), sampleRate: Double = 50) {
        self.profile = profile
        self.sampleRate = sampleRate
    }

    public func detect(magnitude: [Double], startTime: Double = 0) -> RepDetectionResult {
        guard magnitude.count > Int(sampleRate) else {
            return RepDetectionResult(reps: [], confidence: 0, setEndTime: nil)
        }

        // A signal with no variation cannot contain reps. Checking before
        // filtering avoids counting the filter's own edge transient as a rep.
        guard Signal.standardDeviation(magnitude) > 1e-6 else {
            return RepDetectionResult(reps: [], confidence: 0, setEndTime: nil)
        }

        let band = BandPass(low: profile.freqLow, high: profile.freqHigh, sampleRate: sampleRate)
        var filtered = band.filtfilt(magnitude)

        // Suppress the settling transient at both ends of the filtered signal.
        let edge = Swift.min(filtered.count / 2, Int(0.5 * sampleRate))
        if edge > 0 {
            for i in 0..<edge { filtered[i] = 0 }
            for i in (filtered.count - edge)..<filtered.count { filtered[i] = 0 }
        }

        let noise = Signal.standardDeviation(filtered)
        let threshold = Swift.max(profile.amplitudeFloor, noise * 0.5)

        let peaks = findPeaks(filtered, minSeparation: Int(profile.minRepDuration * sampleRate),
                              threshold: threshold)

        var reps: [DetectedRep] = []
        for (i, p) in peaks.enumerated() {
            let prevPeak = i > 0 ? peaks[i - 1] : 0
            let nextPeak = i < peaks.count - 1 ? peaks[i + 1] : filtered.count - 1

            let repStart = troughIndex(filtered, from: prevPeak, to: p)
            let repEnd = troughIndex(filtered, from: p, to: nextPeak)

            let dur = Double(repEnd - repStart) / sampleRate
            guard dur >= profile.minRepDuration, dur <= profile.maxRepDuration else { continue }

            reps.append(DetectedRep(
                startTime: startTime + Double(repStart) / sampleRate,
                endTime: startTime + Double(repEnd) / sampleRate,
                peakTime: startTime + Double(p) / sampleRate,
                amplitude: filtered[p]
            ))
        }

        // Only quiet after the last rep can end a set. Standing still between
        // arming and unracking is quiet too, and must not end it on rep one.
        let setEnd = reps.last.flatMap { last in
            detectSetEnd(filtered, threshold: threshold, startTime: startTime,
                         from: Int((last.peakTime - startTime) * sampleRate))
        }
        return RepDetectionResult(
            reps: reps,
            confidence: confidence(for: reps, noise: noise, threshold: threshold),
            setEndTime: setEnd
        )
    }

    // MARK: - Peak picking

    func findPeaks(_ v: [Double], minSeparation: Int, threshold: Double) -> [Int] {
        guard v.count > 2 else { return [] }
        var candidates: [(index: Int, value: Double)] = []
        for i in 1..<(v.count - 1) where v[i] > threshold && v[i] >= v[i-1] && v[i] > v[i+1] {
            candidates.append((i, v[i]))
        }
        // Greedy: strongest peaks first, suppressing anything too close.
        candidates.sort { $0.value > $1.value }
        var accepted: [Int] = []
        for c in candidates {
            if accepted.allSatisfy({ abs($0 - c.index) >= Swift.max(1, minSeparation) }) {
                accepted.append(c.index)
            }
        }
        return accepted.sorted()
    }

    private func troughIndex(_ v: [Double], from: Int, to: Int) -> Int {
        guard from < to, to < v.count else { return Swift.max(0, Swift.min(from, v.count - 1)) }
        var best = from
        var bestVal = v[from]
        for i in from...to where v[i] < bestVal {
            bestVal = v[i]
            best = i
        }
        return best
    }

    // MARK: - Set end

    /// The set is over once the envelope stays quiet for `setEndSilence`.
    private func detectSetEnd(_ filtered: [Double], threshold: Double, startTime: Double, from first: Int) -> Double? {
        let window = Swift.max(2, Int(0.5 * sampleRate))
        let env = Signal.rmsEnvelope(filtered, window: window)
        let quiet = threshold * 0.35
        let needed = Int(profile.setEndSilence * sampleRate)
        guard needed > 0 else { return nil }

        var run = 0
        for i in Swift.min(Swift.max(0, first), env.count)..<env.count {
            if env[i] < quiet {
                run += 1
                if run >= needed {
                    let idx = i - needed + 1
                    return startTime + Double(idx) / sampleRate
                }
            } else {
                run = 0
            }
        }
        return nil
    }

    // MARK: - Confidence

    /// Low when reps are irregular or barely above noise — the app asks the
    /// user to confirm instead of silently logging a wrong count.
    private func confidence(for reps: [DetectedRep], noise: Double, threshold: Double) -> Double {
        guard reps.count >= 2 else { return reps.isEmpty ? 0 : 0.4 }

        let durations = reps.map(\.duration)
        let meanDur = Signal.mean(durations)
        guard meanDur > 0 else { return 0 }
        let cv = Signal.standardDeviation(durations) / meanDur
        let regularity = Swift.max(0, 1 - cv * 2)

        let amps = reps.map(\.amplitude)
        let snr = noise > 0 ? Signal.mean(amps) / noise : 2
        let snrScore = Swift.min(1, snr / 3)

        return Swift.min(1, 0.6 * regularity + 0.4 * snrScore)
    }
}
