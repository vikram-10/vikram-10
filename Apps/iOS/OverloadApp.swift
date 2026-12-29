import SwiftUI
import SwiftData
import LiftData
import WatchConnectivity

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
        // Asked only of people with the Watch app, who are the ones it helps.
        if WCSession.isSupported(), WCSession.default.isWatchAppInstalled { await Transcriber.requestPermission() }
        if gymMonitor.isEnabled { gymMonitor.start() }
    }
}

struct RootView: View {
    // `-startTab 2` opens a tab directly, for looking at one screen.
    @State private var tab = UserDefaults.standard.integer(forKey: "startTab")

    var body: some View {
        TabView(selection: $tab) {
            TodayView()
                .tag(0)
                .tabItem { Label("Today", systemImage: "sun.max") }

            HistoryView()
                .tag(1)
                .tabItem { Label("History", systemImage: "clock.arrow.circlepath") }

            ProgressTabView()
                .tag(2)
                .tabItem { Label("Progress", systemImage: "chart.line.uptrend.xyaxis") }

            ExercisesView()
                .tag(3)
                .tabItem { Label("Exercises", systemImage: "dumbbell") }

            SettingsView()
                .tag(4)
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
        .tint(DS.Palette.accent)
        .fontDesign(.rounded)
    }
}
