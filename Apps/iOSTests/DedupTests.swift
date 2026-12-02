import Testing
import Foundation
@testable import Overload
import LiftData
import SwiftData

@Suite("Dedup")
struct DedupTests {
    private func makeContainer() throws -> ModelContainer {
        let schema = Schema(LiftDataSchema.models)
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: [config])
    }

    @Test @MainActor func dedupKeepsNewestSession() throws {
        let container = try makeContainer()
        let context = container.mainContext

        let uuid = UUID().uuidString
        let old = WorkoutSession(uuid: uuid, startedAt: Date(timeIntervalSinceNow: -100))
        old.modifiedAt = Date(timeIntervalSinceNow: -100)
        let newer = WorkoutSession(uuid: uuid, startedAt: Date(timeIntervalSinceNow: -50))
        newer.modifiedAt = Date(timeIntervalSinceNow: -50)

        context.insert(old)
        context.insert(newer)
        try context.save()

        try runDedupPass(context: context)
        try context.save()

        let remaining = try context.fetch(FetchDescriptor<WorkoutSession>())
        #expect(remaining.count == 1)
        #expect(remaining[0].modifiedAt >= newer.modifiedAt)
    }

    @Test @MainActor func dedupLeavesUniqueSessionsAlone() throws {
        let container = try makeContainer()
        let context = container.mainContext

        context.insert(WorkoutSession(uuid: UUID().uuidString, startedAt: Date(timeIntervalSinceNow: -200)))
        context.insert(WorkoutSession(uuid: UUID().uuidString, startedAt: Date(timeIntervalSinceNow: -100)))
        context.insert(WorkoutSession(uuid: UUID().uuidString, startedAt: Date()))
        try context.save()

        try runDedupPass(context: context)

        let remaining = try context.fetch(FetchDescriptor<WorkoutSession>())
        #expect(remaining.count == 3)
    }
}
