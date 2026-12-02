import SwiftUI
import SwiftData
import LiftData

@main
struct OverloadApp: App {
    private let persistence = PersistenceController.shared
    @State private var stepService = StepReminderService()
    @State private var gymMonitor = GymMonitor()

    var body: some Scene {
        WindowGroup {
            RootView()
                .modelContainer(persistence.container)
                .environment(stepService)
                .environment(gymMonitor)
                .task { await runStartupTasks() }
        }
    }

    @MainActor
    private func runStartupTasks() async {
        KeychainStore.migrateFromUserDefaults()
        try? runDedupPass(context: persistence.container.mainContext)
        PhoneConnectivityService.shared.configure(context: persistence.container.mainContext)
        if ProcessInfo.processInfo.arguments.contains("-UITestSeedData") {
            UITestSeed.populate(context: persistence.container.mainContext)
        }
        await stepService.start()
        if gymMonitor.isEnabled { gymMonitor.start() }
    }
}

struct RootView: View {
    var body: some View {
        TabView {
            TodayView()
                .tabItem { Label("Today", systemImage: "calendar") }

            HistoryView()
                .tabItem { Label("History", systemImage: "clock.arrow.circlepath") }

            ProgressTabView()
                .tabItem { Label("Progress", systemImage: "chart.line.uptrend.xyaxis") }

            ExercisesView()
                .tabItem { Label("Exercises", systemImage: "dumbbell") }

            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
    }
}
