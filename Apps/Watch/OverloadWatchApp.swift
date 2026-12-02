import SwiftUI
import LiftCore

@main
struct OverloadWatchApp: App {
    var body: some Scene {
        WindowGroup {
            Text("Overload \(LiftCoreInfo.version)")
        }
    }
}
