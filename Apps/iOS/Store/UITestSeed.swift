import Foundation
import SwiftData
import LiftCore
import LiftData

/// Deterministic sample history, used only when the app is launched with
/// `-UITestSeedData`. Lets screenshot tests exercise populated layouts.
enum UITestSeed {

    @MainActor
    static func populate(context: ModelContext) {
        // Idempotent: never stack seeds across repeated launches.
        let existing = (try? context.fetch(FetchDescriptor<WorkoutSession>())) ?? []
        guard existing.isEmpty else { return }

        // Eight weeks of a simple linear progression, ending today.
        let plan: [(weeksAgo: Int, bench: Double, squat: Double, dead: Double)] = [
            (7, 155, 185, 245),
            (6, 160, 195, 255),
            (5, 165, 205, 265),
            (4, 165, 215, 275),
            (3, 170, 225, 285),
            (2, 175, 235, 295),
            (1, 180, 245, 305),
            (0, 185, 255, 315),
        ]

        for entry in plan {
            let start = Calendar.current.date(
                byAdding: .day, value: -entry.weeksAgo * 7, to: Date())!
            let session = WorkoutSession(startedAt: start)
            session.endedAt = start.addingTimeInterval(62 * 60)
            context.insert(session)

            var order = 0
            func add(_ id: String, _ weight: Double, _ reps: Int, warmup: Bool = false) {
                let set = LoggedSet(
                    exerciseID: id, order: order, weight: weight,
                    unit: .lb, reps: reps, isWarmup: warmup,
                    source: order.isMultiple(of: 2) ? .voice : .tap,
                    performedAt: start.addingTimeInterval(Double(order) * 180)
                )
                set.session = session
                context.insert(set)
                session.sets = (session.sets ?? []) + [set]
                order += 1
            }

            add("barbell-bench-press-medium-grip", 45, 10, warmup: true)
            add("barbell-bench-press-medium-grip", entry.bench, 8)
            add("barbell-bench-press-medium-grip", entry.bench, 7)
            add("barbell-bench-press-medium-grip", entry.bench, 6)
            add("barbell-squat", entry.squat, 5)
            add("barbell-squat", entry.squat, 5)
            add("barbell-deadlift", entry.dead, 5)
            add("barbell-deadlift", entry.dead, 3)
        }

        try? context.save()
    }
}
