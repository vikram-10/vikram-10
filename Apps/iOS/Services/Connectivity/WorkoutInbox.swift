import Foundation
import SwiftData
import LiftCore
import LiftData

/// Turns messages from the Watch into saved workouts.
///
/// Messages can repeat, or arrive out of order once some went through the
/// offline queue, so every one is an upsert and none assumes an earlier one.
@MainActor
final class WorkoutInbox {
    private let context: ModelContext
    /// Sets undone before their own message arrived.
    private var removed: Set<String> = []

    init(context: ModelContext) { self.context = context }

    enum Outcome { case workoutEnded, aliasLearned, nutrition(ConnectivityMessage.NutritionLogged) }

    @discardableResult
    func receive(_ payload: [String: Data]) -> [Outcome] {
        var outcomes: [Outcome] = []

        if let m = decode(ConnectivityMessage.WorkoutStarted.self, payload) {
            let session = session(m.sessionUUID, startingAt: m.startedAt)
            session.startedAt = m.startedAt
            session.routineID = m.routineID
        }
        if let m = decode(ConnectivityMessage.SetLogged.self, payload) {
            save(m)
            // Added from the summary, after the weights were worked out.
            if set(m.setUUID)?.session?.endedAt != nil { outcomes.append(.workoutEnded) }
        }
        if let m = decode(ConnectivityMessage.SetRemoved.self, payload) {
            removed.insert(m.setUUID)
            if let set = set(m.setUUID) { context.delete(set) }
        }
        if let m = decode(ConnectivityMessage.WorkoutEnded.self, payload) {
            let session = session(m.sessionUUID, startingAt: m.endedAt)
            session.endedAt = m.endedAt
            session.modifiedAt = Date()
            outcomes.append(.workoutEnded)
        }
        if let m = decode(ConnectivityMessage.AliasLearned.self, payload) {
            learn(m)
            outcomes.append(.aliasLearned)
        }
        if let m = decode(ConnectivityMessage.NutritionLogged.self, payload) {
            outcomes.append(.nutrition(m))
        }
        try? context.save()
        return outcomes
    }

    private func save(_ m: ConnectivityMessage.SetLogged) {
        guard !removed.contains(m.setUUID) else { return }
        let session = session(m.sessionUUID, startingAt: m.performedAt)
        let set = set(m.setUUID) ?? {
            let new = LoggedSet(uuid: m.setUUID, exerciseID: m.exerciseID, order: m.order, weight: m.weight, reps: m.reps)
            context.insert(new)
            new.session = session
            return new
        }()
        set.exerciseID = m.exerciseID
        set.order = m.order
        set.weight = m.weight
        set.unit = (Units(rawValue: m.unit) ?? .lb).rawValue
        set.reps = m.reps
        set.isWarmup = m.isWarmup
        set.source = (SetSource(rawValue: m.source) ?? .tap).rawValue
        set.performedAt = m.performedAt
        set.concentricAvg = m.concentricAvg
        set.eccentricAvg = m.eccentricAvg
        set.repConfidence = m.repConfidence
        set.repTimestamps = m.repTimestamps ?? []
        set.rawDataFile = m.rawDataFile ?? set.rawDataFile
        set.modifiedAt = Date()
    }

    private func learn(_ m: ConnectivityMessage.AliasLearned) {
        let alias = ExerciseAlias(phrase: m.phrase, exerciseID: m.exerciseID)
        let phrase = alias.phrase
        let known = try? context.fetch(FetchDescriptor<ExerciseAlias>(predicate: #Predicate { $0.phrase == phrase })).first
        if let known {
            known.exerciseID = m.exerciseID
            known.useCount += 1
        } else {
            context.insert(alias)
        }
    }

    private func session(_ uuid: String, startingAt date: Date) -> WorkoutSession {
        let match = FetchDescriptor<WorkoutSession>(predicate: #Predicate { $0.uuid == uuid })
        if let found = try? context.fetch(match).first { return found }
        let new = WorkoutSession(uuid: uuid, startedAt: date)
        context.insert(new)
        return new
    }

    private func set(_ uuid: String) -> LoggedSet? {
        try? context.fetch(FetchDescriptor<LoggedSet>(predicate: #Predicate { $0.uuid == uuid })).first
    }

    private func decode<T: WatchMessage>(_ type: T.Type, _ payload: [String: Data]) -> T? {
        payload[T.key].flatMap { try? JSONDecoder().decode(type, from: $0) }
    }
}
