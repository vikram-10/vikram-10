import HealthKit
import Foundation
import UserNotifications
import LiftCore

/// Watches step count and nudges you to walk when you're falling behind,
/// with the concrete number still needed.
///
/// Lives on the phone rather than the Watch: background HealthKit delivery is
/// far more reliable there, and notifications mirror to the Watch anyway, so
/// the nudge still lands on your wrist without needing a Watch tab.
@Observable @MainActor
final class StepReminderService {

    private(set) var todaySteps: Int = 0
    private(set) var lastNotifiedAt: Date?
    private(set) var isAuthorized = false

    var dailyGoal: Int {
        get {
            let v = UserDefaults.standard.integer(forKey: "dailyStepGoal")
            return v > 0 ? v : 8000
        }
        set { UserDefaults.standard.set(newValue, forKey: "dailyStepGoal") }
    }

    var remindersEnabled: Bool {
        get { UserDefaults.standard.object(forKey: "stepRemindersEnabled") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "stepRemindersEnabled") }
    }

    var progress: Double {
        guard dailyGoal > 0 else { return 0 }
        return min(1.0, Double(todaySteps) / Double(dailyGoal))
    }

    private let store = HKHealthStore()
    private static let lastNotifiedKey = "lastStepReminderAt"

    init() {
        lastNotifiedAt = UserDefaults.standard.object(forKey: Self.lastNotifiedKey) as? Date
    }

    // MARK: - Setup

    func start() async {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        let stepType = HKQuantityType(.stepCount)
        do {
            try await store.requestAuthorization(toShare: [], read: [stepType])
            isAuthorized = true
        } catch {
            return
        }

        _ = try? await UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound, .badge])

        await refresh()
        observeSteps()
    }

    private func observeSteps() {
        let stepType = HKQuantityType(.stepCount)
        let query = HKObserverQuery(sampleType: stepType, predicate: nil) { @Sendable [weak self] _, completion, _ in
            // HealthKit requires the completion handler on its own queue;
            // hop to the main actor for the refresh, then signal back.
            Task { @MainActor [weak self] in
                await self?.refresh()
            }
            completion()
        }
        store.execute(query)
        store.enableBackgroundDelivery(for: stepType, frequency: .hourly) { @Sendable _, _ in }
    }

    // MARK: - Reading

    func refresh() async {
        todaySteps = await fetchTodaySteps()
        await evaluateAndNotify()
    }

    private func fetchTodaySteps() async -> Int {
        let stepType = HKQuantityType(.stepCount)
        let start = Calendar.current.startOfDay(for: Date())
        let predicate = HKQuery.predicateForSamples(withStart: start, end: Date(), options: .strictEndDate)

        return await withCheckedContinuation { continuation in
            let query = HKStatisticsQuery(
                quantityType: stepType,
                quantitySamplePredicate: predicate,
                options: .cumulativeSum
            ) { @Sendable _, stats, _ in
                let count = stats?.sumQuantity()?.doubleValue(for: .count()) ?? 0
                continuation.resume(returning: Int(count))
            }
            self.store.execute(query)
        }
    }

    // MARK: - Notifying

    private func evaluateAndNotify() async {
        guard remindersEnabled else { return }
        guard let reminder = StepReminderPolicy.evaluate(
            steps: todaySteps,
            goal: dailyGoal,
            now: Date(),
            lastNotifiedAt: lastNotifiedAt
        ) else { return }

        await send(reminder)
    }

    private func send(_ reminder: StepReminder) async {
        let content = UNMutableNotificationContent()
        content.title = reminder.title
        content.body = reminder.body
        content.sound = .default
        content.categoryIdentifier = NotificationCategory.stepReminder
        content.interruptionLevel = reminder.urgency == .lastCall ? .timeSensitive : .active

        let request = UNNotificationRequest(
            identifier: "step-reminder-\(Int(Date().timeIntervalSince1970))",
            content: content,
            trigger: nil
        )
        do {
            try await UNUserNotificationCenter.current().add(request)
            let now = Date()
            lastNotifiedAt = now
            UserDefaults.standard.set(now, forKey: Self.lastNotifiedKey)
        } catch {
            // Delivery failure shouldn't poison the rate limiter.
        }
    }
}
