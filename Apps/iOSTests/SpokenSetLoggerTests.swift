import Testing
import Foundation
import SwiftData
import LiftCore
import LiftData
@testable import Overload

/// "Log a set in Spotter" on the phone.
@Suite("Siri Logging") @MainActor
struct SpokenSetLoggerTests {
    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }

    init() throws {
        container = try ModelContainer(for: Schema(LiftDataSchema.models),
                                       configurations: [ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)])
    }

    private func sets() throws -> [LoggedSet] {
        try context.fetch(FetchDescriptor<LoggedSet>(sortBy: [SortDescriptor(\.order)]))
    }

    @Test func aFullSetIsSaved() throws {
        let reply = SpokenSetLogger.log("bench 185 for 8", in: context)
        #expect(reply.contains("185 lb for 8"))
        let set = try #require(try sets().first)
        #expect(set.exerciseID == "barbell-bench-press-medium-grip")
        #expect(set.sourceEnum == .siri)
        #expect(set.session?.endedAt != nil)
    }

    @Test func setsInOneVisitShareASession() throws {
        _ = SpokenSetLogger.log("bench 185 for 8", in: context)
        _ = SpokenSetLogger.log("leg press 270 for 10", in: context, now: Date().addingTimeInterval(600))
        #expect(try context.fetch(FetchDescriptor<WorkoutSession>()).count == 1)
        #expect(try sets().map(\.order) == [0, 1])
    }

    @Test func aMissingWeightMidVisitRepeatsTodays() throws {
        _ = SpokenSetLogger.log("bench 185 for 10", in: context)
        _ = SpokenSetLogger.log("bench for 6", in: context, now: Date().addingTimeInterval(180))
        #expect(try sets().map(\.weight) == [185, 185])
    }

    @Test func aMissingWeightNextVisitUsesTheSuggestion() throws {
        _ = SpokenSetLogger.log("bench 185 for 12", in: context, now: Date().addingTimeInterval(-2 * 86_400))
        let suggested = try #require(CoachingService.suggestions(in: context).first?.weight)
        #expect(suggested > 185)
        _ = SpokenSetLogger.log("bench for 6", in: context)
        let newest = try #require(try sets().max { $0.performedAt < $1.performedAt })
        #expect(newest.weight == suggested)
    }

    @Test(arguments: ["bench", "bench 185", "blah blah blah", "leg press for 8"])
    func anythingUnclearIsAskedAboutNotSaved(text: String) throws {
        _ = SpokenSetLogger.log(text, in: context)
        #expect(try sets().isEmpty)
    }

    @Test func bodyweightNeedsNoWeight() throws {
        _ = SpokenSetLogger.log("pull ups 12", in: context)
        #expect(try sets().first?.reps == 12)
        #expect(try sets().first?.weight == 0)
    }
}
