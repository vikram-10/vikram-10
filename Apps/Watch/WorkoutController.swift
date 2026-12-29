import Foundation
import WatchKit
import LiftCore

/// Runs a workout on the Watch: carries out what `WorkoutFlow` decides using
/// the sensors, Health, haptics and the phone. Decisions belong in the flow,
/// where they are tested.
@Observable @MainActor
final class WorkoutController {

    struct Summary: Equatable {
        let duration: TimeInterval
        /// Movement that looked like a set but was never logged.
        var missed: [MissedSet] = []
    }

    struct MissedSet: Equatable, Identifiable {
        let id = UUID()
        let exercise: ExerciseDef
        let weight: Double
        let unit: Units
        let reps: Int
        let date: Date
    }

    /// "The one where I pull the handles down": candidates to say yes or next to.
    struct Guess {
        let command: SetCommand
        var candidates: [ExerciseDef]?
        var index = 0
        var current: ExerciseDef? {
            guard let candidates, candidates.indices.contains(index) else { return nil }
            return candidates[index]
        }
    }

    private(set) var flow = WorkoutFlow(library: ExerciseCatalog.shared)
    private(set) var summary: Summary?
    private(set) var isSaving = false
    private(set) var elapsedSeconds = 0
    private(set) var notice: String?
    private(set) var guess: Guess?

    /// Reps counted so far in the current set.
    private(set) var liveRepCount = 0
    /// Current coaching cue, cleared a few seconds after it appears.
    private(set) var activeCue: CoachingCue?
    /// Tempo of the set just finished, shown while resting.
    private(set) var lastTempoSummary: String?

    /// Time under tension for the set in progress.
    private(set) var tension = TensionClock(target: 30)
    /// How long the set just finished kept the muscle loaded.
    private(set) var lastTension: Double = 0

    /// Whether the mic sheet is up. Here, not in a view, so the Action button
    /// can open it too.
    var wantsMic = false

    let connectivity = WatchConnectivityService.shared

    private let health = HealthService()
    private let motion = MotionService()
    @ObservationIgnored private var sessionUUID = UUID().uuidString
    @ObservationIgnored private var sessionStart = Date()
    @ObservationIgnored private var clock: Timer?
    @ObservationIgnored private var lastCueRepIndex: Int?
    @ObservationIgnored private var cueClearTask: Task<Void, Never>?
    @ObservationIgnored private var noticeTask: Task<Void, Never>?
    @ObservationIgnored private var loggedIDs: Set<String> = []
    /// Set ID → its motion recording, so a corrected set keeps it.
    @ObservationIgnored private var recordings: [String: String] = [:]
    @ObservationIgnored private var phrases: PhraseBook?
    @ObservationIgnored private var phraseAliases: [String: String] = [:]

    init() {
        motion.onRep = { [weak self] result in self?.repDetected(result) }
        motion.onSetEnd = { [weak self] in self?.endSet() }
        syncGuidance()
    }

    var isWorkingOut: Bool { flow.phase != .idle || isSaving || summary != nil }
    var carriedReps: Int { if case .armed(let set) = flow.phase { set.carriedReps } else { 0 } }

    // MARK: - From the phone

    /// Takes on the latest suggestions, routines and aliases.
    func syncGuidance() {
        let context = connectivity.watchContext
        flow.guidance = Dictionary(context.suggestions.map { ($0.exerciseID, $0.guidance) }, uniquingKeysWith: { a, _ in a })
        flow.routines = context.routines
        flow.defaultRest = TimeInterval(context.defaultRestSeconds)
        flow.defaultUnit = context.unit
        flow.refreshNext()
    }

    // MARK: - Voice

    /// Acts on something the lifter said. False when it made no sense, so the
    /// caller can ask again.
    @discardableResult
    func hear(_ text: String) -> Bool {
        guard let command = VoiceCommandParser.parse(text, phrases: phraseBook()) else { return false }

        if guess != nil {
            switch command {
            case .confirm: acceptGuess(); return true
            case .next: nextGuess(); return true
            default: guess = nil
            }
        }
        run(flow.handle(command, liveReps: liveRepCount + carriedReps, now: Date()))
        return true
    }

    private func phraseBook() -> PhraseBook {
        let aliases = connectivity.watchContext.aliases
        if let phrases, phraseAliases == aliases { return phrases }
        let book = PhraseBook(library: ExerciseCatalog.all, aliases: aliases)
        phrases = book
        phraseAliases = aliases
        return book
    }

    // MARK: - Machine guesses

    private func findGuesses(for command: SetCommand) {
        let text = command.unresolved ?? command.transcript
        guess = Guess(command: command)
        Task {
            // The phone's model is better at this; alone, the Watch still manages.
            var found = await connectivity.guess(text).compactMap { ExerciseCatalog.find(id: $0) }
            if found.isEmpty {
                found = (try? await LexicalGuesser().guess(text, library: ExerciseCatalog.shared, limit: 5)) ?? []
            }
            guard guess?.command == command else { return }
            guard !found.isEmpty else {
                guess = nil
                show("No idea. Try its name.")
                return
            }
            guess?.candidates = found
        }
    }

    func acceptGuess() {
        guard let guess, let exercise = guess.current else { return }
        self.guess = nil
        run(flow.resolve(guess.command, as: exercise.id, now: Date()))
    }

    func nextGuess() {
        guard let candidates = guess?.candidates, let index = guess?.index else { return }
        if index + 1 < candidates.count {
            guess?.index = index + 1
        } else {
            guess = nil
            show("Out of guesses. Try its name.")
        }
    }

    func dismissGuess() { guess = nil }

    // MARK: - Touch

    func start(routine: RoutinePlan? = nil) { run(flow.start(routine: routine)) }
    func arm(exerciseID: String) { run(flow.arm(exerciseID: exerciseID)) }
    func armNext() { run(flow.armNext()) }
    func setWeight(_ weight: Double) { flow.setWeight(weight) }
    func setUnit(_ unit: Units, weight: Double) { flow.setWeight(weight, unit: unit) }
    func setWarmup(_ on: Bool) { flow.setWarmup(on) }
    func setPendingReps(_ reps: Int) { flow.setPendingReps(reps) }
    func confirmPending() { run(flow.confirmPending(now: Date())) }
    func resumeSet() {
        let carried = lastTension
        run(flow.resumeSet())
        tension = TensionClock(target: tension.target, carried: carried)
    }
    func cancelSet() { run(flow.cancelSet()) }
    func undo() { run(flow.handle(.undo, now: Date())) }
    func skipRest() { flow.skipRest() }
    func finishWorkout() { run(flow.finish(now: Date())) }

    /// The set is over: read the final count and ask for agreement.
    func endSet() {
        guard case .armed = flow.phase else { return }
        let result = motion.endSet()
        lastTempoSummary = TempoCoach.summary(for: result)
        lastTension = tension.carried + result.timeUnderTension
        run(flow.endSet(result, now: Date()))
        haptic(.stop)
    }

    func resetToIdle() {
        summary = nil
        notice = nil
        lastTempoSummary = nil
        flow = WorkoutFlow(library: ExerciseCatalog.shared)
        syncGuidance()
    }

    // MARK: - Effects

    private func run(_ effects: [WorkoutFlow.Effect]) {
        for effect in effects {
            switch effect {
            case .startWorkout: beginSession()
            case .finishWorkout: endSession()
            case .armSensors(let id): beginCounting(id)
            case .stopSensors: stopCounting()
            case .logged(let record): log(record)
            case .removed(let id):
                connectivity.send(ConnectivityMessage.SetRemoved(sessionUUID: sessionUUID, setUUID: id))
                haptic(.click)
            case .restEnded: haptic(.notification)
            case .learnedAlias(let phrase, let id): connectivity.remember(alias: phrase, exerciseID: id)
            case .needsGuess(let command): findGuesses(for: command)
            case .notice(let text): show(text)
            }
        }
    }

    private func beginSession() {
        summary = nil
        sessionUUID = UUID().uuidString
        sessionStart = Date()
        elapsedSeconds = 0
        motion.watchForForgottenSets()
        lastTempoSummary = nil
        connectivity.send(ConnectivityMessage.WorkoutStarted(
            sessionUUID: sessionUUID, startedAt: sessionStart, routineID: flow.routine?.id))
        startClock()
        Task {
            // Logging must work even if Health says no.
            do { try await health.startSession() } catch { show("Not saving to Health") }
        }
    }

    private func endSession() {
        clock?.invalidate()
        clock = nil
        motion.stop()
        activeCue = nil
        cueClearTask?.cancel()
        guess = nil
        isSaving = true
        let ended = Date()
        connectivity.send(ConnectivityMessage.WorkoutEnded(sessionUUID: sessionUUID, endedAt: ended))
        Task {
            await health.endSession()
            isSaving = false
            summary = Summary(duration: ended.timeIntervalSince(sessionStart), missed: missedSets())
        }
    }

    /// Assumes a forgotten set was more of whatever came just before it.
    private func missedSets() -> [MissedSet] {
        let unexplained = flow.unexplained(motion.forgotten.map(\.date))
        return motion.forgotten.filter { unexplained.contains($0.date) }.compactMap { burst in
            let working = flow.sets.filter { !$0.isWarmup }
            guard let near = working.last(where: { $0.performedAt <= burst.date }) ?? working.first,
                  let exercise = ExerciseCatalog.find(id: near.exerciseID) else { return nil }
            return MissedSet(exercise: exercise, weight: near.weight, unit: near.unit, reps: burst.reps, date: burst.date)
        }
        .suffix(3)
    }

    func answer(_ missed: MissedSet, add: Bool) {
        summary?.missed.removeAll { $0.id == missed.id }
        guard add else { return }
        run(flow.backfill(exerciseID: missed.exercise.id, weight: missed.weight, unit: missed.unit,
                          reps: missed.reps, at: missed.date))
    }

    /// Something worth saying right now.
    var speechHint: String {
        switch flow.phase {
        case .confirming: "“no, 9” or “yes”"
        case .armed: "“add 5” or “done”"
        case .resting: "“same again”"
        case .idle, .ready: flow.sets.isEmpty ? "“bench 185”" : "“same again”"
        }
    }

    private func log(_ record: SetRecord) {
        let isNew = !loggedIDs.contains(record.id)
        loggedIDs.insert(record.id)
        if isNew {
            health.addSetMarker(exerciseName: ExerciseCatalog.find(id: record.exerciseID)?.name ?? record.exerciseID,
                                reps: record.reps)
            if record.repConfidence != nil { saveRecording(of: record) }
        }
        connectivity.send(ConnectivityMessage.SetLogged(
            sessionUUID: sessionUUID,
            setUUID: record.id,
            exerciseID: record.exerciseID,
            order: record.order,
            weight: record.weight,
            unit: record.unit.rawValue,
            reps: record.reps,
            isWarmup: record.isWarmup,
            source: record.source.rawValue,
            performedAt: record.performedAt,
            concentricAvg: record.concentricAvg,
            eccentricAvg: record.eccentricAvg,
            repConfidence: record.repConfidence,
            repTimestamps: record.repTimestamps,
            rawDataFile: recordings[record.id]
        ))
        haptic(.success)
    }

    private func saveRecording(of record: SetRecord) {
        guard let recording = motion.recording(setID: record.id, exerciseID: record.exerciseID, reps: record.reps) else { return }
        let name = "\(record.id).spotset"
        let url = URL.applicationSupportDirectory.appending(path: name)
        recordings[record.id] = name
        // Compressing a minute of samples is too slow for the main thread.
        Task.detached(priority: .utility) { [connectivity] in
            guard let packed = try? (recording.encoded() as NSData).compressed(using: .lzfse) as Data else { return }
            try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
            guard (try? packed.write(to: url)) != nil else { return }
            await connectivity.sendFile(url)
        }
    }

    // MARK: - Counting

    private func beginCounting(_ exerciseID: String) {
        liveRepCount = 0
        activeCue = nil
        lastCueRepIndex = nil
        lastTempoSummary = nil
        lastTension = 0
        tension = TensionClock(target: Double(tensionTarget(for: exerciseID)))
        motion.beginSet(profile: ExerciseCatalog.find(id: exerciseID)?.repProfile ?? RepProfile())
        haptic(.start)
    }

    private func tensionTarget(for exerciseID: String) -> Int {
        if let chosen = flow.guidance[exerciseID]?.tensionSeconds { return chosen }
        guard case .armed(let set) = flow.phase else { return 30 }
        return TimeUnderTension.defaultTarget(repsLow: set.repsLow, repsHigh: set.repsHigh)
    }

    /// Two taps, unlike any other cue, so it reads without looking.
    private func announceTensionTarget() {
        activeCue = nil
        haptic(.notification)
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            haptic(.notification)
        }
    }

    private func stopCounting() {
        _ = motion.endSet()
        liveRepCount = 0
        activeCue = nil
        cueClearTask?.cancel()
    }

    /// Live rep feedback and tempo coaching while a set is in progress.
    private func repDetected(_ result: RepDetectionResult) {
        guard case .armed = flow.phase else { return }
        liveRepCount = result.count
        if let first = result.reps.first {
            tension.start(at: motion.currentBufferStart.addingTimeInterval(first.startTime))
        }
        // Past the target the only message is to let go.
        guard !tension.hasReachedTarget else { return }

        guard let cue = TempoCoach.evaluate(reps: result.reps, lastCueRepIndex: lastCueRepIndex) else { return }
        lastCueRepIndex = result.count - 1
        activeCue = cue
        haptic(cue.haptic.watchHaptic)

        // Cues are transient; leaving one on screen makes the next unreadable.
        cueClearTask?.cancel()
        cueClearTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            self?.activeCue = nil
        }
    }

    // MARK: - Clock and feedback

    private func startClock() {
        clock?.invalidate()
        clock = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.tick() }
        }
    }

    private func tick() {
        let now = Date()
        let elapsed = Int(now.timeIntervalSince(sessionStart))
        if elapsed != elapsedSeconds { elapsedSeconds = elapsed }
        if case .armed = flow.phase {
            var ticking = tension
            if ticking.reachesTarget(at: now) {
                tension = ticking
                announceTensionTarget()
            }
        }
        // Work on a copy so an uneventful tick doesn't redraw every view.
        var ticked = flow
        let effects = ticked.tick(now: now)
        guard !effects.isEmpty else { return }
        flow = ticked
        run(effects)
    }

    func show(_ text: String) {
        notice = text
        noticeTask?.cancel()
        noticeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            self?.notice = nil
        }
    }

    private func haptic(_ type: WKHapticType) { WKInterfaceDevice.current().play(type) }

    var elapsedFormatted: String {
        elapsedSeconds >= 3600
            ? String(format: "%d:%02d:%02d", elapsedSeconds / 3600, elapsedSeconds / 60 % 60, elapsedSeconds % 60)
            : String(format: "%d:%02d", elapsedSeconds / 60, elapsedSeconds % 60)
    }
}

#if DEBUG
extension WorkoutController {
    /// `-demo <screen>` opens one screen with realistic data, so each can be
    /// looked at in the simulator without sensors, Health or a phone.
    func loadDemo(_ screen: String) {
        let bench = "barbell-bench-press-medium-grip", row = "seated-cable-rows"
        flow = WorkoutFlow(library: ExerciseCatalog.shared)
        flow.guidance = [
            bench: ExerciseGuidance(exerciseID: bench, weight: 190, unit: .lb, repsLow: 6, repsHigh: 10,
                                    rationale: "You hit 10 on every set at 185. Add 5.", headline: "Up 5 lb"),
            row: ExerciseGuidance(exerciseID: row, weight: 140, unit: .lb, repsLow: 9, repsHigh: 12,
                                  rationale: "Stay at 140 and chase 9 reps.", headline: "One more rep"),
        ]
        let push = RoutinePlan(id: "push", name: "Push Day", items: [.init(exerciseID: bench), .init(exerciseID: row)])
        flow.routines = [push]
        guard screen != "start" else { return }
        let now = Date()
        sessionStart = now.addingTimeInterval(-1_122)
        startClock()
        _ = flow.start(routine: screen == "empty" ? nil : push)

        func logBench(_ reps: Int) {
            _ = flow.handle(.setAnnounce(SetCommand(exerciseID: bench, exerciseName: "", weight: 190, reps: reps, transcript: "")), now: now)
            _ = flow.confirmPending(now: now)
        }
        switch screen {
        case "set", "release":
            logBench(9); flow.skipRest()
            _ = flow.armNext()
            liveRepCount = screen == "set" ? 5 : 8
            tension = TensionClock(target: 30)
            tension.start(at: now.addingTimeInterval(screen == "set" ? -14 : -29))
        case "confirm":
            _ = flow.armNext()
            _ = flow.handle(.setAnnounce(SetCommand(exerciseID: bench, exerciseName: "", weight: 190, reps: 8, transcript: "")),
                            now: now)
            lastTension = 33
        case "rest", "resting": logBench(9)
        case "guess":
            findGuesses(for: SetCommand(exerciseName: "", transcript: "pull the handles down", unresolved: "pull the handles down"))
        case "mic", "listen", "missed": wantsMic = true
        case "notice": show("Bench Press: 190 lb × 6–10. You hit 10 on every set at 185. Add 5.")
        case "summary":
            logBench(9); logBench(8); logBench(8)
            summary = Summary(duration: 2_840, missed: ExerciseCatalog.find(id: row).map {
                [MissedSet(exercise: $0, weight: 140, unit: .lb, reps: 9, date: now.addingTimeInterval(-600))]
            } ?? [])
        default: break
        }
    }
}
#endif

private extension CoachingCue.Haptic {
    var watchHaptic: WKHapticType {
        switch self {
        case .directionUp: .directionUp
        case .directionDown: .directionDown
        case .notification: .notification
        case .success: .success
        }
    }
}
