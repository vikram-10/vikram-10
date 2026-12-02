import Foundation

public struct SessionRecord: Codable, Sendable, Identifiable {
    public var id: String
    public var startedAt: Date
    public var endedAt: Date?
    public var routineID: String?
    public var healthKitWorkoutID: String?
    public var notes: String
    public var modifiedAt: Date
    public var sets: [SetRecord]

    public init(
        id: String = UUID().uuidString,
        startedAt: Date = Date(),
        endedAt: Date? = nil,
        notes: String = "",
        modifiedAt: Date = Date(),
        sets: [SetRecord] = []
    ) {
        self.id = id
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.routineID = nil
        self.healthKitWorkoutID = nil
        self.notes = notes
        self.modifiedAt = modifiedAt
        self.sets = sets
    }
}
