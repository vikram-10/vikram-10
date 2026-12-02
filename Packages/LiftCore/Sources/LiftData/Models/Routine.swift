#if canImport(SwiftData)
import SwiftData
import Foundation

@Model
public final class Routine {
    public var uuid: String = UUID().uuidString
    public var name: String = ""
    public var spokenNames: [String] = []
    @Relationship(deleteRule: .cascade) public var items: [RoutineItem]? = []
    public var modifiedAt: Date = Date()

    public init(uuid: String = UUID().uuidString, name: String, spokenNames: [String] = []) {
        self.uuid = uuid
        self.name = name
        self.spokenNames = spokenNames
        self.items = []
        self.modifiedAt = Date()
    }
}

@Model
public final class RoutineItem {
    public var exerciseID: String = ""
    public var order: Int = 0
    public var targetSets: Int = 3
    @Relationship public var routine: Routine? = nil
    public var modifiedAt: Date = Date()

    public init(exerciseID: String, order: Int, targetSets: Int = 3) {
        self.exerciseID = exerciseID
        self.order = order
        self.targetSets = targetSets
        self.routine = nil
        self.modifiedAt = Date()
    }
}
#endif
