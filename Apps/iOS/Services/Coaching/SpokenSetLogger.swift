import Foundation
import SwiftData
import LiftCore
import LiftData

/// Saves a set dictated to Siri on the phone.
@MainActor
enum SpokenSetLogger {

    /// Returns what to say back.
    static func log(_ text: String, in context: ModelContext, now: Date = Date()) -> String {
        let shared = CoachingService.watchContext(in: context)
        let phrases = PhraseBook(library: ExerciseCatalog.all, aliases: shared.aliases)
        guard let spoken = SetCommandParser.parse(text, phrases: phrases),
              let id = spoken.exerciseID, let exercise = ExerciseCatalog.find(id: id) else {
            return "I couldn't tell which exercise that was. Try \"bench 185 for 8\"."
        }
        guard let reps = spoken.reps else { return "How many reps? Try \"\(exercise.shortName) 185 for 8\"." }

        // Mid-visit, leaving the weight out means the one already on the bar.
        // The suggestion is for the next visit.
        let visit = recentSession(in: context, now: now)
        let earlier = (visit?.sets ?? []).filter { $0.exerciseID == id && !$0.isWarmup }.max { $0.order < $1.order }
        let suggested = shared.suggestions.first { $0.exerciseID == id }?.guidance
        let unit = spoken.unit ?? earlier.flatMap { Units(rawValue: $0.unit) } ?? suggested?.unit ?? shared.unit
        guard let weight = spoken.weight ?? earlier?.weight ?? suggested?.weight ?? (exercise.equipment == "bodyweight" ? 0 : nil) else {
            return "What weight? Try \"\(exercise.shortName) 185 for \(reps)\"."
        }

        let session = visit ?? {
            let new = WorkoutSession(startedAt: now, notes: note)
            context.insert(new)
            return new
        }()
        let set = LoggedSet(
            exerciseID: id,
            order: ((session.sets ?? []).map(\.order).max() ?? -1) + 1,
            weight: weight, unit: unit, reps: reps,
            isWarmup: spoken.isWarmup, source: .siri, performedAt: now)
        context.insert(set)
        set.session = session
        // Sets logged this way have no "finish", so the session ends with them.
        if session.healthKitWorkoutID == nil, session.notes == Self.note { session.endedAt = now }
        try? context.save()
        CoachingService.syncWatch(from: context)
        let load = weight > 0 ? "\(ProgressionEngine.format(weight)) \(set.unit)" : "bodyweight"
        return "Logged \(exercise.shortName), \(load) for \(reps)."
    }

    private static let note = "Logged with Siri"

    /// The visit still going on, if there is one.
    private static func recentSession(in context: ModelContext, now: Date) -> WorkoutSession? {
        let cutoff = now.addingTimeInterval(-3 * 3600)
        let recent = FetchDescriptor<WorkoutSession>(predicate: #Predicate { $0.startedAt >= cutoff },
                                                     sortBy: [SortDescriptor(\.startedAt, order: .reverse)])
        return try? context.fetch(recent).first
    }
}
