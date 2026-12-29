public struct RepProfile: Codable, Sendable, Equatable, Hashable {
    public var primaryAxis: PrimaryAxis
    public var freqLow: Double
    public var freqHigh: Double
    public var minRepDuration: Double
    public var maxRepDuration: Double
    /// Slowest lifting speed that counts as a rep, in metres per second.
    public var amplitudeFloor: Double
    public var setEndSilence: Double

    public enum PrimaryAxis: String, Codable, Sendable {
        case vertical, horizontal, rotation
    }

    public init(
        primaryAxis: PrimaryAxis = .vertical,
        freqLow: Double = 0.15,
        freqHigh: Double = 3.0,
        minRepDuration: Double = 0.5,
        maxRepDuration: Double = 8.0,
        amplitudeFloor: Double = 0.12,
        setEndSilence: Double = 3.5
    ) {
        self.primaryAxis = primaryAxis
        self.freqLow = freqLow
        self.freqHigh = freqHigh
        self.minRepDuration = minRepDuration
        self.maxRepDuration = maxRepDuration
        self.amplitudeFloor = amplitudeFloor
        self.setEndSilence = setEndSilence
    }

    public static let calfRaise = RepProfile(amplitudeFloor: 0.1, setEndSilence: 2.5)
    public static let deadlift = RepProfile(minRepDuration: 1.5, maxRepDuration: 10.0)
}
