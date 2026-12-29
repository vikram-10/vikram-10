#if canImport(SwiftData)
import Foundation
import LiftCore

public extension WorkoutSession {
    func toSessionRecord() -> SessionRecord {
        let mappedSets = (sets ?? [])
            .sorted { $0.order < $1.order }
            .map { $0.toSetRecord() }
        var record = SessionRecord(
            id: uuid,
            startedAt: startedAt,
            endedAt: endedAt,
            notes: notes,
            modifiedAt: modifiedAt,
            sets: mappedSets
        )
        record.routineID = routineID
        record.healthKitWorkoutID = healthKitWorkoutID
        return record
    }
}
#endif
