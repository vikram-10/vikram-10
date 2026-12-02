import SwiftUI
import LiftCore
import LiftData

@main
struct OverloadWatchApp: App {
    @State private var workoutController = WorkoutController()
    @State private var nutritionController = NutritionController()
    @State private var stepsService = StepsService()
    @State private var selectedTab: Tab
    private let connectivity = WatchConnectivityService.shared

    enum Tab: Int { case lift = 0, food = 1, steps = 2 }

    init() {
        // Test hook: `-startTab food` launches straight into a tab so each
        // screen can be captured and verified without manual swiping.
        let arg = UserDefaults.standard.string(forKey: "startTab")?.lowercased()
        let initial: Tab = switch arg {
            case "food": .food
            case "steps": .steps
            default: .lift
        }
        _selectedTab = State(initialValue: initial)
    }

    var body: some Scene {
        WindowGroup {
            TabView(selection: $selectedTab) {
                NavigationStack { StartWorkoutView() }
                    .tag(Tab.lift)
                    .tabItem { Label("Lift", systemImage: "dumbbell.fill") }

                NavigationStack { NutritionView() }
                    .tag(Tab.food)
                    .tabItem { Label("Food", systemImage: "fork.knife") }

                NavigationStack { StepsView() }
                    .tag(Tab.steps)
                    .tabItem { Label("Steps", systemImage: "figure.walk") }
            }
            .environment(workoutController)
            .environment(nutritionController)
            .environment(stepsService)
            .onAppear {
                stepsService.start(goal: connectivity.watchContext.dailyStepsGoal)
                nutritionController.syncFromContext()
            }
            .onChange(of: connectivity.watchContext.dailyStepsGoal) { _, goal in
                stepsService.updateGoal(goal)
                nutritionController.syncFromContext()
            }
        }
    }
}
