import Testing
import Foundation
@testable import Overload
import LiftData
import LiftCore
import SwiftData

@Suite("Model Mappers")
struct MapperTests {
    @Test func loggedSetRoundTrip() throws {
        let schema = Schema(LiftDataSchema.models)
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [config])
        let context = ModelContext(container)

        let session = WorkoutSession(startedAt: Date())
        context.insert(session)

        let set = LoggedSet(
            exerciseID: "bench-press",
            order: 0,
            weight: 225,
            unit: .lb,
            reps: 5,
            isWarmup: false,
            source: .tap
        )
        set.session = session
        context.insert(set)

        let record = set.toSetRecord()
        #expect(record.exerciseID == "bench-press")
        #expect(record.weight == 225)
        #expect(record.unit == .lb)
        #expect(record.reps == 5)
        #expect(record.source == .tap)
        #expect(!record.isWarmup)
    }

    @Test func sessionRoundTrip() throws {
        let schema = Schema(LiftDataSchema.models)
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [config])
        let context = ModelContext(container)

        let session = WorkoutSession(startedAt: Date(), notes: "Test")
        context.insert(session)

        let set1 = LoggedSet(exerciseID: "squat", order: 0, weight: 315, unit: .lb, reps: 3, isWarmup: false, source: .voice)
        let set2 = LoggedSet(exerciseID: "squat", order: 1, weight: 315, unit: .lb, reps: 3, isWarmup: false, source: .voice)
        set1.session = session
        set2.session = session
        session.sets = [set1, set2]
        context.insert(set1)
        context.insert(set2)

        let record = session.toSessionRecord()
        #expect(record.notes == "Test")
        #expect(record.sets.count == 2)
        #expect(record.sets[0].exerciseID == "squat")
        #expect(record.sets[0].order < record.sets[1].order)
    }
}
