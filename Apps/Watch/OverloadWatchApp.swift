import SwiftUI
import LiftCore
import LiftData

@main
struct OverloadWatchApp: App {
    @State private var workoutController = WorkoutController()
    @State private var nutritionController = NutritionController()
    @State private var stepsService = StepsService()
    private let connectivity = WatchConnectivityService.shared

    var body: some Scene {
        WindowGroup {
            NavigationStack {
                TabView {
                    NavigationStack { StartWorkoutView() }
                        .tabItem { Label("Lift", systemImage: "dumbbell.fill") }

                    NavigationStack { NutritionView() }
                        .tabItem { Label("Food", systemImage: "fork.knife") }

                    NavigationStack { StepsView() }
                        .tabItem { Label("Steps", systemImage: "figure.walk") }
                }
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
