import Testing
import Foundation
import SwiftData
import LiftCore
import LiftData
@testable import Overload

/// Routines made on the phone have to mean the same thing on the Watch.
@Suite("Routines") @MainActor
struct RoutineTests {
    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }

    init() throws {
        container = try ModelContainer(for: Schema(LiftDataSchema.models),
                                       configurations: [ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)])
    }

    @Test func everyTemplateExerciseExists() {
        for template in RoutineTemplate.all {
            for id in template.exerciseIDs { #expect(ExerciseCatalog.find(id: id) != nil, "\(template.name): \(id)") }
        }
    }

    @Test(arguments: [("push day", "Push Day"), ("chest day", "Push Day"), ("back day", "Pull Day"), ("legs", "Leg Day")])
    func theWatchFindsARoutineByWhatYouCallIt(spoken: String, expected: String) {
        RoutineTemplate.all.forEach { _ = $0.insert(into: context) }
        let plans = CoachingService.watchContext(in: context).routines
        #expect(plans.count == 3)
        #expect(RoutinePlan.matching(spoken, in: plans)?.name == expected)
    }

    @Test func orderSurvivesTheTrip() {
        let routine = RoutineTemplate.all[0].insert(into: context)
        #expect(routine.plan.items.map(\.exerciseID) == RoutineTemplate.all[0].exerciseIDs)
    }

    @Test func anEmptyRoutineIsNotSent() {
        _ = RoutineTemplate(name: "Empty", exerciseIDs: []).insert(into: context)
        #expect(CoachingService.watchContext(in: context).routines.isEmpty)
    }
}
