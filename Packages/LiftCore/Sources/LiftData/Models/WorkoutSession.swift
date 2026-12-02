#if canImport(SwiftData)
import SwiftData
import Foundation

@Model
public final class WorkoutSession {
    public var uuid: String = UUID().uuidString
    public var startedAt: Date = Date()
    public var endedAt: Date? = nil
    public var routineID: String? = nil
    public var healthKitWorkoutID: String? = nil
    public var notes: String = ""
    public var modifiedAt: Date = Date()
    @Relationship(deleteRule: .cascade) public var sets: [LoggedSet]? = []

    public init(
        uuid: String = UUID().uuidString,
        startedAt: Date = Date(),
        notes: String = ""
    ) {
        self.uuid = uuid
        self.startedAt = startedAt
        self.endedAt = nil
        self.routineID = nil
        self.healthKitWorkoutID = nil
        self.notes = notes
        self.modifiedAt = Date()
        self.sets = []
    }
}
#endif
