import SwiftUI
import LiftCore

@main
struct OverloadApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

struct ContentView: View {
    var body: some View {
        NavigationStack {
            Text("Overload \(LiftCoreInfo.version)")
                .navigationTitle("Today")
        }
    }
}
