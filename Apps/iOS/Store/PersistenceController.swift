import SwiftData
import Foundation
import LiftData
import LiftCore

@MainActor
final class PersistenceController {
    static let shared = PersistenceController()

    let container: ModelContainer

    private init() {
        let schema = Schema(LiftDataSchema.models)
        // UI tests start empty, so one run can't leave data for the next.
        if Self.isUITest, let fresh = try? ModelContainer(for: schema, configurations: [
            ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        ]) {
            container = fresh
            return
        }
        // CloudKit requires the entitlement to be embedded (i.e. a signed build with a team).
        // Skip it when running unsigned (CI, test runner) to avoid an uncatchable Obj-C crash
        // from the iCloud framework. The ubiquity token is non-nil only when both signed and
        // iCloud is available on the device/account.
        let canUseCloudKit = !Self.isRunningTests &&
            FileManager.default.ubiquityIdentityToken != nil
        if canUseCloudKit {
            let bundleID = Bundle.main.bundleIdentifier ?? "dev.example.overload"
            let cloudConfig = ModelConfiguration(
                schema: schema,
                cloudKitDatabase: .private("iCloud.\(bundleID)")
            )
            if let c = try? ModelContainer(for: schema, configurations: [cloudConfig]) {
                container = c
                return
            }
        }
        let localConfig = ModelConfiguration(schema: schema)
        container = try! ModelContainer(for: schema, configurations: [localConfig])
    }

    private static var isUITest: Bool {
        !Set(ProcessInfo.processInfo.arguments).isDisjoint(with: ["-UITestMode", "-UITestSeedData"])
    }

    private static var isRunningTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil ||
        ProcessInfo.processInfo.environment["XCTestBundlePath"] != nil
    }

    static let preview: PersistenceController = {
        PersistenceController()
    }()
}
