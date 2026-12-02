#if canImport(SwiftData)
import LiftCore

public extension LoggedSet {
    func toSetRecord() -> SetRecord {
        SetRecord(
            id: uuid,
            exerciseID: exerciseID,
            order: order,
            weight: weight,
            unit: unitEnum,
            reps: reps,
            isWarmup: isWarmup,
            source: sourceEnum,
            performedAt: performedAt,
            modifiedAt: modifiedAt
        )
    }
}

public extension SetRecord {
    @discardableResult
    func toLoggedSet(session: WorkoutSession) -> LoggedSet {
        let s = LoggedSet(
            uuid: id,
            exerciseID: exerciseID,
            order: order,
            weight: weight,
            unit: unit,
            reps: reps,
            isWarmup: isWarmup,
            source: source,
            performedAt: performedAt
        )
        s.modifiedAt = modifiedAt
        s.repConfidence = repConfidence
        s.repTimestamps = repTimestamps
        s.concentricAvg = concentricAvg
        s.eccentricAvg = eccentricAvg
        s.rawDataFile = rawDataFile
        s.session = session
        return s
    }
}
#endif
