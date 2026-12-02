import Foundation
import HealthKit
import SwiftData
import LiftCore
import LiftData

@Observable @MainActor
final class WorkoutController {

    enum Phase: Equatable {
        case idle
        case starting
        case active
        case armed(exerciseID: String, exerciseName: String, weight: Double, unit: Units)
        case rest(endTime: Date, nextHint: String)
        case ending
        case summary(duration: TimeInterval, setCount: Int)
    }

    private(set) var phase: Phase = .idle
    private(set) var elapsedSeconds: Int = 0
    private(set) var lastSet: LogSetEntry? = nil
    private(set) var sessionSets: [LogSetEntry] = []

    var suggestion: ConnectivityMessage.ExerciseSuggestion? = nil

    private var sessionUUID = UUID().uuidString
    private var sessionStart: Date = Date()
    private var elapsedTimer: Timer? = nil
    private var restTimer: Timer? = nil

    private let health = HealthService()
    let connectivity = WatchConnectivityService.shared

    struct LogSetEntry: Identifiable {
        let id: String
        let exerciseID: String
        let exerciseName: String
        let weight: Double
        let unit: Units
        let reps: Int
        let isWarmup: Bool
        let source: SetSource
        let order: Int
        let performedAt: Date
    }

    func startWorkout() async {
        guard case .idle = phase else { return }
        phase = .starting
        sessionUUID = UUID().uuidString
        sessionStart = Date()
        sessionSets = []
        lastSet = nil

        do {
            try await health.startSession()
        } catch {
            phase = .idle
            return
        }

        connectivity.send(
            ConnectivityMessage.WorkoutStarted(sessionUUID: sessionUUID, startedAt: sessionStart)
        )

        phase = .active
        startElapsedTimer()
    }

    func armSet(exerciseID: String, exerciseName: String, weight: Double, unit: Units) {
        guard case .active = phase else { return }
        phase = .armed(exerciseID: exerciseID, exerciseName: exerciseName, weight: weight, unit: unit)
    }

    func commitSet(reps: Int, isWarmup: Bool = false, restSeconds: Int = 90, source: SetSource = .tap) {
        guard case .armed(let exerciseID, let exerciseName, let weight, let unit) = phase else { return }
        let entry = LogSetEntry(
            id: UUID().uuidString,
            exerciseID: exerciseID,
            exerciseName: exerciseName,
            weight: weight,
            unit: unit,
            reps: reps,
            isWarmup: isWarmup,
            source: source,
            order: sessionSets.count,
            performedAt: Date()
        )
        sessionSets.append(entry)
        lastSet = entry
        health.addSetMarker(exerciseName: exerciseName, reps: reps)
        connectivity.send(ConnectivityMessage.SetLogged(
            sessionUUID: sessionUUID,
            setUUID: entry.id,
            exerciseID: exerciseID,
            order: entry.order,
            weight: weight,
            unit: unit.rawValue,
            reps: reps,
            isWarmup: isWarmup,
            source: source.rawValue,
            performedAt: entry.performedAt
        ))

        let hint = suggestion.map { s in "Next: \(String(format: "%.0f", s.weight))\(s.unit) × \(s.repsLow)–\(s.repsHigh)" } ?? ""
        let endTime = Date().addingTimeInterval(TimeInterval(restSeconds))
        phase = .rest(endTime: endTime, nextHint: hint)
        scheduleRestEnd(at: endTime)
    }

    func skipRest() {
        restTimer?.invalidate()
        restTimer = nil
        phase = .active
    }

    func finishWorkout() async {
        elapsedTimer?.invalidate()
        restTimer?.invalidate()
        let duration = Date().timeIntervalSince(sessionStart)
        let count = sessionSets.count
        phase = .ending
        await health.endSession()
        connectivity.send(ConnectivityMessage.WorkoutEnded(sessionUUID: sessionUUID, endedAt: Date()))
        phase = .summary(duration: duration, setCount: count)
    }

    func resetToIdle() {
        phase = .idle
        elapsedSeconds = 0
        sessionSets = []
        lastSet = nil
    }

    private func startElapsedTimer() {
        elapsedTimer?.invalidate()
        elapsedSeconds = 0
        elapsedTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.elapsedSeconds += 1
            }
        }
    }

    private func scheduleRestEnd(at endTime: Date) {
        restTimer?.invalidate()
        let interval = endTime.timeIntervalSinceNow
        guard interval > 0 else { phase = .active; return }
        restTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.phase = .active
            }
        }
    }

    var elapsedFormatted: String {
        let m = elapsedSeconds / 60
        let s = elapsedSeconds % 60
        return String(format: "%d:%02d", m, s)
    }
}
