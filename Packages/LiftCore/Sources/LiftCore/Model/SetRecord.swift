import Foundation

public struct SetRecord: Codable, Sendable, Identifiable, Equatable {
    public var id: String
    public var exerciseID: String
    public var order: Int
    public var weight: Double
    public var unit: Units
    public var reps: Int
    public var isWarmup: Bool
    public var source: SetSource
    public var repConfidence: Double?
    public var repTimestamps: [Double]
    public var concentricAvg: Double?
    public var eccentricAvg: Double?
    public var rawDataFile: String?
    public var performedAt: Date
    public var modifiedAt: Date

    public init(
        id: String = UUID().uuidString,
        exerciseID: String,
        order: Int,
        weight: Double,
        unit: Units = .lb,
        reps: Int,
        isWarmup: Bool = false,
        source: SetSource = .tap,
        performedAt: Date = Date(),
        modifiedAt: Date = Date()
    ) {
        self.id = id
        self.exerciseID = exerciseID
        self.order = order
        self.weight = weight
        self.unit = unit
        self.reps = reps
        self.isWarmup = isWarmup
        self.source = source
        self.repConfidence = nil
        self.repTimestamps = []
        self.concentricAvg = nil
        self.eccentricAvg = nil
        self.rawDataFile = nil
        self.performedAt = performedAt
        self.modifiedAt = modifiedAt
    }
}
