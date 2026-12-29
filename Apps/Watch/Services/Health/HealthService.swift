import HealthKit
import Foundation

@MainActor
final class HealthService {
    private let store = HKHealthStore()
    private var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?

    static let shareTypes: Set<HKSampleType> = [
        HKQuantityType(.activeEnergyBurned),
        HKQuantityType(.heartRate),
        HKObjectType.workoutType(),
    ]
    static let readTypes: Set<HKObjectType> = [
        HKQuantityType(.heartRate),
        HKQuantityType(.stepCount),
        HKObjectType.workoutType(),
    ]

    func requestAuthorization() async throws {
        try await store.requestAuthorization(toShare: Self.shareTypes, read: Self.readTypes)
    }

    func startSession() async throws {
        try await requestAuthorization()
        let config = HKWorkoutConfiguration()
        config.activityType = .traditionalStrengthTraining
        config.locationType = .indoor
        let s = try HKWorkoutSession(healthStore: store, configuration: config)
        let b = s.associatedWorkoutBuilder()
        b.dataSource = HKLiveWorkoutDataSource(healthStore: store, workoutConfiguration: config)
        self.session = s
        self.builder = b
        let start = Date()
        s.startActivity(with: start)
        try await b.beginCollection(at: start)
        // Throws when the phone isn't nearby, which is no reason not to lift.
        try? await s.startMirroringToCompanionDevice()
    }

    func addSetMarker(exerciseName: String, reps: Int) {
        guard let builder else { return }
        let event = HKWorkoutEvent(
            type: .segment,
            dateInterval: DateInterval(start: Date(), duration: 1),
            metadata: [HKMetadataKeyWorkoutBrandName: exerciseName, "reps": reps]
        )
        builder.addWorkoutEvents([event]) { @Sendable _, _ in }
    }

    func endSession() async {
        guard let session, let builder else { return }
        session.end()
        try? await builder.endCollection(at: Date())
        _ = try? await builder.finishWorkout()
        self.session = nil
        self.builder = nil
    }

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }
}
