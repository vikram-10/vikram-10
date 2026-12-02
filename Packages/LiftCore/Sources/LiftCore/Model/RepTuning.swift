/// Per-exercise EWMA amplitude/period stats updated after each confirmed set.
public struct RepTuning: Codable, Sendable, Equatable {
    public var amplitudeMean: Double
    public var amplitudeStd: Double
    public var periodMean: Double
    public var periodStd: Double
    public var sampleCount: Int

    public init() {
        amplitudeMean = 0; amplitudeStd = 0
        periodMean = 0; periodStd = 0
        sampleCount = 0
    }
}
