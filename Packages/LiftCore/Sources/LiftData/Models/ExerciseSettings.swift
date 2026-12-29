#if canImport(SwiftData)
import SwiftData
import Foundation
import LiftCore

@Model
public final class ExerciseSettings {
    public var exerciseID: String = ""
    public var repRangeLow: Int = 6
    public var repRangeHigh: Int = 10
    public var increment: Double = 5
    public var unitOverride: String? = nil
    public var restSeconds: Int? = nil
    /// Time-under-tension target in seconds; nil follows the rep range.
    public var tensionSeconds: Int? = nil
    public var repTuningData: Data? = nil
    public var modifiedAt: Date = Date()

    public init(exerciseID: String) {
        self.exerciseID = exerciseID
        self.repRangeLow = 6
        self.repRangeHigh = 10
        self.increment = 5
        self.unitOverride = nil
        self.restSeconds = nil
        self.repTuningData = nil
        self.modifiedAt = Date()
    }

    public var repTuning: RepTuning {
        get {
            guard let data = repTuningData,
                  let decoded = try? JSONDecoder().decode(RepTuning.self, from: data)
            else { return RepTuning() }
            return decoded
        }
        set {
            repTuningData = try? JSONEncoder().encode(newValue)
        }
    }

    public var unitOverrideEnum: Units? {
        guard let u = unitOverride else { return nil }
        return Units(rawValue: u)
    }
}
#endif
