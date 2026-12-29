import Testing
import Foundation
import SwiftData
import LiftCore
import LiftData
@testable import Overload

/// Watch → phone → next weight, against a real store.
@Suite("Workout Inbox") @MainActor
struct WorkoutInboxTests {

    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }
    private let inbox: WorkoutInbox
    private let bench = "barbell-bench-press-medium-grip"

    init() throws {
        container = try ModelContainer(for: Schema(LiftDataSchema.models),
                                       configurations: [ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)])
        inbox = WorkoutInbox(context: container.mainContext)
    }

    private func send<T: WatchMessage>(_ message: T) throws { inbox.receive([T.key: try JSONEncoder().encode(message)]) }

    private func set(_ id: String, session: String = "s", weight: Double = 185, unit: String = "lb", reps: Int = 10,
                     order: Int = 0, at date: Date = Date()) -> ConnectivityMessage.SetLogged {
        .init(sessionUUID: session, setUUID: id, exerciseID: bench, order: order, weight: weight, unit: unit,
              reps: reps, isWarmup: false, source: "voice", performedAt: date)
    }

    private func sets() throws -> [LoggedSet] { try context.fetch(FetchDescriptor<LoggedSet>()) }

    @Test func aSetArrivingBeforeItsWorkoutIsKept() throws {
        try send(set("a"))
        let start = Date(timeIntervalSinceNow: -600)
        try send(ConnectivityMessage.WorkoutStarted(sessionUUID: "s", startedAt: start))
        let sessions = try context.fetch(FetchDescriptor<WorkoutSession>())
        #expect(sessions.count == 1)
        #expect(sessions.first?.startedAt == start)
        #expect(sessions.first?.sets?.count == 1)
    }

    @Test func aRepeatedMessageDoesNotDuplicateTheSet() throws {
        try send(set("a"))
        try send(set("a"))
        #expect(try sets().count == 1)
    }

    @Test func aCorrectionUpdatesTheSameSet() throws {
        try send(set("a", reps: 8))
        try send(set("a", reps: 6))
        #expect(try sets().map(\.reps) == [6])
    }

    @Test func undoRemovesTheSetEvenIfItArrivesFirst() throws {
        try send(ConnectivityMessage.SetRemoved(sessionUUID: "s", setUUID: "a"))
        try send(set("a"))
        try send(set("b"))
        try send(ConnectivityMessage.SetRemoved(sessionUUID: "s", setUUID: "b"))
        #expect(try sets().isEmpty)
    }

    @Test func aFinishedWorkoutProducesTheNextWeight() throws {
        try send(ConnectivityMessage.WorkoutStarted(sessionUUID: "s", startedAt: Date()))
        try send(set("a"))
        try send(set("b", order: 1))
        #expect(CoachingService.suggestions(in: context).isEmpty, "a live workout must not count yet")
        try send(ConnectivityMessage.WorkoutEnded(sessionUUID: "s", endedAt: Date()))

        let forWatch = CoachingService.watchContext(in: context)
        #expect(forWatch.suggestions.first?.exerciseID == bench)
        #expect(forWatch.suggestions.first?.weight == 190)
    }

    @Test func yourOwnTargetsReachTheWatch() throws {
        let mine = ExerciseSettings(exerciseID: bench)
        mine.repRangeLow = 8; mine.repRangeHigh = 12; mine.restSeconds = 200
        context.insert(mine)
        try send(set("a"))
        try send(ConnectivityMessage.WorkoutEnded(sessionUUID: "s", endedAt: Date()))
        let s = try #require(CoachingService.watchContext(in: context).suggestions.first)
        #expect(s.weight == 185)
        #expect(s.repsHigh == 12)
        #expect(s.restSeconds == 200)
    }

    @Test func aLearnedPhraseReachesTheWatch() throws {
        try send(ConnectivityMessage.AliasLearned(phrase: "The Squeezy One", exerciseID: "butterfly"))
        try send(ConnectivityMessage.AliasLearned(phrase: "the squeezy one", exerciseID: "cable-crossover"))
        #expect(CoachingService.watchContext(in: context).aliases == ["the squeezy one": "cable-crossover"])
    }

    @Test func anOlderPhoneContextStillDecodes() throws {
        let build3 = #"{"suggestions":[],"dailyStepsGoal":8000,"dailyNutrition":{"calories":0,"proteinG":0,"carbsG":0,"fatG":0,"calorieGoal":2000,"proteinGoal":160}}"#
        let decoded = try JSONDecoder().decode(ConnectivityMessage.WatchContext.self, from: Data(build3.utf8))
        #expect(decoded.routines.isEmpty && decoded.defaultRestSeconds == 120)
    }

    @Test func aSetAddedAfterTheEndRefreshesTheWeights() throws {
        try send(set("a"))
        try send(ConnectivityMessage.WorkoutEnded(sessionUUID: "s", endedAt: Date()))
        let late = inbox.receive([ConnectivityMessage.SetLogged.key: try JSONEncoder().encode(set("b", order: 1))])
        #expect(late.count == 1)
        #expect(try sets().count == 2)
    }

    @Test func aCorrectionKeepsTheMotionRecording() throws {
        var first = set("a")
        first.rawDataFile = "a.spotset"
        try send(first)
        try send(set("a", reps: 9))
        #expect(try sets().first?.rawDataFile == "a.spotset")
        #expect(try sets().first?.reps == 9)
    }
}
