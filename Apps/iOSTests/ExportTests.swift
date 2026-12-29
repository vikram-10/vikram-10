import Testing
import Foundation
import SwiftData
import LiftCore
import LiftData
@testable import Overload

@Suite("Export") @MainActor
struct ExportTests {
    @Test func csvHoldsEverySetByName() throws {
        let container = try ModelContainer(for: Schema(LiftDataSchema.models),
                                           configurations: [ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)])
        _ = SpokenSetLogger.log("bench 185 for 8", in: container.mainContext)
        _ = SpokenSetLogger.log("leg press 270 for 10", in: container.mainContext)
        let rows = try String(contentsOf: SetsCSV.makeFile(in: container.mainContext), encoding: .utf8).split(separator: "\n")
        #expect(rows.count == 3)
        #expect(rows.contains { $0.contains("Bench Press") && $0.contains(",185,lb,8,") })
        #expect(rows.contains { $0.contains(",270,lb,10,") })
    }

    @Test func onlyRecordingsAreKept() throws {
        let temp = FileManager.default.temporaryDirectory
        let good = temp.appending(path: "test-\(UUID().uuidString).spotset"), bad = temp.appending(path: "x.txt")
        try Data([1]).write(to: good); try Data([1]).write(to: bad)
        RecordingStore.adopt(good); RecordingStore.adopt(bad)
        let kept = RecordingStore.directory.appending(path: good.lastPathComponent)
        defer { try? FileManager.default.removeItem(at: kept); try? FileManager.default.removeItem(at: bad) }
        #expect(RecordingStore.files.map(\.lastPathComponent).contains(good.lastPathComponent))
        #expect(!RecordingStore.files.contains { $0.lastPathComponent == "x.txt" })
    }
}
