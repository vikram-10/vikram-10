import Foundation
import HealthKit
import WatchKit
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

    /// Reps the motion detector has counted in the current set. Shown live so
    /// you can confirm the count without stopping to look at the phone.
    private(set) var liveRepCount: Int = 0
    /// Current coaching cue, cleared a few seconds after it appears.
    private(set) var activeCue: CoachingCue? = nil
    /// Tempo summary for the set just finished, shown on the rest screen.
    private(set) var lastTempoSummary: String? = nil

    private var lastCueRepIndex: Int? = nil
    private var cueClearTask: Task<Void, Never>? = nil

    private var sessionUUID = UUID().uuidString
    private var sessionStart: Date = Date()
    private var elapsedTimer: Timer? = nil
    private var restTimer: Timer? = nil

    private let health = HealthService()
    private let motion = MotionService()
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
        var concentricAvg: Double? = nil
        var eccentricAvg: Double? = nil
        var repConfidence: Double? = nil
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

        liveRepCount = 0
        activeCue = nil
        lastCueRepIndex = nil

        let profile = ExerciseCatalog.find(id: exerciseID)?.repProfile ?? RepProfile()
        motion.onRep = { [weak self] _, result in
            Task { @MainActor [weak self] in self?.handleDetectedRep(result) }
        }
        motion.beginSet(profile: profile)
    }

    /// Live rep feedback and tempo coaching while a set is in progress.
    private func handleDetectedRep(_ result: RepDetectionResult) {
        liveRepCount = result.count

        guard let cue = TempoCoach.evaluate(reps: result.reps, lastCueRepIndex: lastCueRepIndex)
        else { return }

        lastCueRepIndex = result.count - 1
        activeCue = cue
        playHaptic(for: cue)

        // Cues are transient; leaving one on screen makes the next one
        // unreadable and the screen noisy.
        cueClearTask?.cancel()
        cueClearTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            self?.activeCue = nil
        }
    }

    private func playHaptic(for cue: CoachingCue) {
        switch cue.haptic {
        case .directionUp: WKInterfaceDevice.current().play(.directionUp)
        case .directionDown: WKInterfaceDevice.current().play(.directionDown)
        case .notification: WKInterfaceDevice.current().play(.notification)
        case .success: WKInterfaceDevice.current().play(.success)
        }
    }

    func commitSet(reps: Int, isWarmup: Bool = false, restSeconds: Int = 90, source: SetSource = .tap) {
        guard case .armed(let exerciseID, let exerciseName, let weight, let unit) = phase else { return }

        let motionResult = motion.endSet()
        lastTempoSummary = TempoCoach.summary(for: motionResult)
        activeCue = nil
        cueClearTask?.cancel()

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
            performedAt: Date(),
            concentricAvg: motionResult.concentricAvg,
            eccentricAvg: motionResult.eccentricAvg,
            repConfidence: motionResult.count > 0 ? motionResult.confidence : nil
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
            performedAt: entry.performedAt,
            concentricAvg: entry.concentricAvg,
            eccentricAvg: entry.eccentricAvg,
            repConfidence: entry.repConfidence
        ))

        let hint = lastTempoSummary
            ?? suggestion.map { s in "Next: \(String(format: "%.0f", s.weight))\(s.unit) × \(s.repsLow)–\(s.repsHigh)" }
            ?? ""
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
        motion.stop()
        cueClearTask?.cancel()
        await health.endSession()
        connectivity.send(ConnectivityMessage.WorkoutEnded(sessionUUID: sessionUUID, endedAt: Date()))
        phase = .summary(duration: duration, setCount: count)
    }

    /// Drains anything parked by a Siri intent while the app was cold.
    /// Called when the workout UI appears.
    func drainPendingIntent() async {
        let inbox = PendingSetInbox.shared

        if inbox.consumeStartRequest(), case .idle = phase {
            await startWorkout()
        }

        guard let command = inbox.consumeCommand(), let id = command.exerciseID else { return }

        // A set can only be armed from .active; if a workout isn't running,
        // start one first so a Siri-dictated set isn't silently dropped.
        if case .idle = phase { await startWorkout() }
        guard case .active = phase else { return }

        armSet(
            exerciseID: id,
            exerciseName: command.exerciseName,
            weight: command.weight ?? 0,
            unit: command.unit ?? .lb
        )
        if let reps = command.reps, command.isComplete {
            commitSet(reps: reps, isWarmup: command.isWarmup, source: .siri)
        }
    }

    func resetToIdle() {
        phase = .idle
        elapsedSeconds = 0
        sessionSets = []
        lastSet = nil
        liveRepCount = 0
        activeCue = nil
        lastTempoSummary = nil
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
