import SwiftUI
import HealthKit
import WatchKit
import LiftCore
import LiftData

/// Receives the phone's "start a workout" (gym arrival, or Siri on the phone).
final class WatchAppDelegate: NSObject, WKApplicationDelegate {
    func handle(_ workoutConfiguration: HKWorkoutConfiguration) {
        IntentInbox.shared.post(.startWorkout)
    }
}

@main
struct OverloadWatchApp: App {
    @WKApplicationDelegateAdaptor private var delegate: WatchAppDelegate
    @State private var workoutController = WorkoutController()
    @State private var nutritionController = NutritionController()
    @State private var selectedTab: Tab
    private let connectivity = WatchConnectivityService.shared

    enum Tab: Int { case lift = 0, food = 1 }

    init() {
        // Test hook: `-startTab food` launches straight into a tab so each
        // screen can be captured and verified without manual swiping.
        let arg = UserDefaults.standard.string(forKey: "startTab")?.lowercased()
        let initial: Tab = switch arg {
            case "food": .food
            default: .lift
        }
        _selectedTab = State(initialValue: initial)
    }

    var body: some Scene {
        WindowGroup {
            Group {
                // A workout takes the whole app: a stray swipe mid-set must
                // not land on the food log.
                if workoutController.isWorkingOut {
                    NavigationStack { ActiveWorkoutView() }
                } else {
                    TabView(selection: $selectedTab) {
                        NavigationStack { StartWorkoutView() }.tag(Tab.lift)
                        NavigationStack { NutritionView() }.tag(Tab.food)
                    }
                }
            }
            .environment(workoutController)
            .environment(nutritionController)
            .onAppear {
                nutritionController.syncFromContext()
                takeRequests()
                #if DEBUG
                if let demo = UserDefaults.standard.string(forKey: "demo") { workoutController.loadDemo(demo) }
                #endif
            }
            .onChange(of: IntentInbox.shared.requests) { _, _ in takeRequests() }
            .onChange(of: connectivity.watchContext) { _, _ in
                workoutController.syncGuidance()
                nutritionController.syncFromContext()
            }
        }
    }

    /// Siri, the Action button and the phone all arrive here.
    private func takeRequests() {
        for request in IntentInbox.shared.takeAll() {
            selectedTab = .lift
            switch request {
            case .startWorkout: workoutController.start()
            case .speech(let text): if !workoutController.hear(text) { workoutController.show("Didn’t get “\(text)”") }
            case .openMic: workoutController.wantsMic = true
            }
        }
    }
}
