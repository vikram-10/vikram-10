import HealthKit
import Foundation
import WatchKit

@Observable @MainActor
final class StepsService {
    private(set) var todaySteps: Int = 0
    private(set) var dailyGoal: Int = 8000

    private let store = HKHealthStore()
    private var lastUpdateDate: Date? = nil

    var progress: Double {
        guard dailyGoal > 0 else { return 0 }
        return min(1.0, Double(todaySteps) / Double(dailyGoal))
    }

    var isGoalMet: Bool { todaySteps >= dailyGoal }

    func start(goal: Int) {
        dailyGoal = goal
        Task { await fetchSteps() }
        setupObserver()
    }

    func updateGoal(_ goal: Int) {
        dailyGoal = goal
    }

    private func fetchSteps() async {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        let stepType = HKQuantityType(.stepCount)
        let start = Calendar.current.startOfDay(for: Date())
        let predicate = HKQuery.predicateForSamples(withStart: start, end: Date(), options: .strictEndDate)
        let result = await withCheckedContinuation { (continuation: CheckedContinuation<Double, Never>) in
            let query = HKStatisticsQuery(
                quantityType: stepType,
                quantitySamplePredicate: predicate,
                options: .cumulativeSum
            ) { _, stats, _ in
                continuation.resume(returning: stats?.sumQuantity()?.doubleValue(for: .count()) ?? 0)
            }
            store.execute(query)
        }
        todaySteps = Int(result)
        lastUpdateDate = Date()
        checkWalkReminder()
    }

    private func setupObserver() {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        let stepType = HKQuantityType(.stepCount)
        let query = HKObserverQuery(sampleType: stepType, predicate: nil) { [weak self] _, _, _ in
            Task { @MainActor [weak self] in
                await self?.fetchSteps()
            }
        }
        store.execute(query)
        store.enableBackgroundDelivery(for: stepType, frequency: .hourly) { _, _ in }
    }

    private func checkWalkReminder() {
        let hour = Calendar.current.component(.hour, from: Date())
        guard hour >= 18, !isGoalMet else { return }
        let remaining = dailyGoal - todaySteps
        guard remaining > 500 else { return }
        WKInterfaceDevice.current().play(.notification)
    }
}
