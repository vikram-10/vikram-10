public enum Units: String, Codable, Sendable, CaseIterable {
    case lb, kg

    public func convert(_ value: Double, to target: Units) -> Double {
        guard self != target else { return value }
        return self == .lb ? value * 0.453592 : value * 2.20462
    }

    public var symbol: String { rawValue }
}
