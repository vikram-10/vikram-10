import HealthKit

/// Opens Spotter on the Watch straight into a workout.
@MainActor
enum WatchLauncher {
    private static let store = HKHealthStore()
    /// Held so HealthKit keeps this app alive while the Watch lifts.
    private static var mirrored: HKWorkoutSession?

    static func startWorkout() async -> Bool {
        guard HKHealthStore.isHealthDataAvailable() else { return false }
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .traditionalStrengthTraining
        configuration.locationType = .indoor
        do {
            try await store.startWatchApp(toHandle: configuration)
            return true
        } catch {
            return false
        }
    }

    /// Accepts the Watch's mirrored session. Must be set at launch: HealthKit
    /// starts this app in the background to deliver it.
    static func listenForMirroredWorkouts() {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        store.workoutSessionMirroringStartHandler = { @Sendable session in
            Task { @MainActor in mirrored = session }
        }
    }
}
