#if canImport(SwiftData)
import SwiftData
import Foundation
import LiftCore

@Model
public final class LoggedSet {
    public var uuid: String = UUID().uuidString
    public var exerciseID: String = ""
    public var order: Int = 0
    public var weight: Double = 0
    public var unit: String = "lb"
    public var reps: Int = 0
    public var isWarmup: Bool = false
    public var source: String = "tap"
    public var repConfidence: Double? = nil
    public var repTimestamps: [Double] = []
    public var concentricAvg: Double? = nil
    public var eccentricAvg: Double? = nil
    public var rawDataFile: String? = nil
    public var performedAt: Date = Date()
    public var modifiedAt: Date = Date()
    @Relationship public var session: WorkoutSession? = nil

    public init(
        uuid: String = UUID().uuidString,
        exerciseID: String,
        order: Int,
        weight: Double,
        unit: Units = .lb,
        reps: Int,
        isWarmup: Bool = false,
        source: SetSource = .tap,
        performedAt: Date = Date()
    ) {
        self.uuid = uuid
        self.exerciseID = exerciseID
        self.order = order
        self.weight = weight
        self.unit = unit.rawValue
        self.reps = reps
        self.isWarmup = isWarmup
        self.source = source.rawValue
        self.repConfidence = nil
        self.repTimestamps = []
        self.concentricAvg = nil
        self.eccentricAvg = nil
        self.rawDataFile = nil
        self.performedAt = performedAt
        self.modifiedAt = Date()
        self.session = nil
    }

    public var unitEnum: Units { Units(rawValue: unit) ?? .lb }
    public var sourceEnum: SetSource { SetSource(rawValue: source) ?? .tap }
}
#endif
