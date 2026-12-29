import SwiftUI
import SwiftData
import LiftData

@main
struct OverloadApp: App {
    private let persistence = PersistenceController.shared
    @State private var stepService = StepReminderService()
    @State private var gymMonitor = GymMonitor()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // Before any view: iOS also launches the app in the background to
        // deliver sets from the Watch.
        PhoneConnectivityService.shared.configure(context: persistence.container.mainContext)
        WatchLauncher.listenForMirroredWorkouts()
        SpotterShortcuts.updateAppShortcutParameters()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .modelContainer(persistence.container)
                .environment(stepService)
                .environment(gymMonitor)
                .task { await runStartupTasks() }
        }
        // Edits to history, ranges and routines reach the Watch on the way out.
        .onChange(of: scenePhase) { _, _ in
            CoachingService.syncWatch(from: persistence.container.mainContext)
        }
    }

    @MainActor
    private func runStartupTasks() async {
        KeychainStore.migrateFromUserDefaults()
        try? runDedupPass(context: persistence.container.mainContext)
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
