import Foundation

/// What to lift next for one exercise, computed on the phone from history.
public struct ExerciseGuidance: Codable, Sendable, Equatable {
    public var exerciseID: String
    public var weight: Double
    public var unit: Units
    public var repsLow: Int
    public var repsHigh: Int
    public var rationale: String
    /// The rationale in two or three words.
    public var headline: String
    public var restSeconds: Int?
    /// Time-under-tension target the lifter set; nil follows the rep range.
    public var tensionSeconds: Int?

    public init(exerciseID: String, weight: Double, unit: Units, repsLow: Int, repsHigh: Int,
                rationale: String = "", headline: String = "", restSeconds: Int? = nil, tensionSeconds: Int? = nil) {
        self.exerciseID = exerciseID
        self.weight = weight
        self.unit = unit
        self.repsLow = repsLow
        self.repsHigh = repsHigh
        self.rationale = rationale
        self.headline = headline
        self.restSeconds = restSeconds
        self.tensionSeconds = tensionSeconds
    }
}

/// A saved routine in the form both devices share.
public struct RoutinePlan: Codable, Sendable, Equatable, Identifiable {
    public struct Item: Codable, Sendable, Equatable {
        public var exerciseID: String
        public var targetSets: Int
        public init(exerciseID: String, targetSets: Int = 3) {
            self.exerciseID = exerciseID
            self.targetSets = targetSets
        }
    }
    public var id: String
    public var name: String
    public var spokenNames: [String]
    public var items: [Item]

    public init(id: String, name: String, spokenNames: [String] = [], items: [Item]) {
        self.id = id
        self.name = name
        self.spokenNames = spokenNames
        self.items = items
    }

    /// Finds the routine someone means by "push day".
    public static func matching(_ spoken: String, in routines: [RoutinePlan]) -> RoutinePlan? {
        func key(_ s: String) -> String {
            let noise: Set<String> = ["day", "workout", "routine", "the", "my", "session", "a"]
            let words = ExerciseLibrary.normalize(s).split(separator: " ").map(String.init)
            let kept = words.filter { !noise.contains($0) }
            return (kept.isEmpty ? words : kept)
                .map { $0.count > 3 && $0.hasSuffix("s") ? String($0.dropLast()) : $0 }
                .joined(separator: " ")
        }
        let wanted = key(spoken)
        guard !wanted.isEmpty else { return nil }
        func names(_ r: RoutinePlan) -> [String] { ([r.name] + r.spokenNames).map(key) }
        return routines.first { names($0).contains(wanted) }
            ?? routines.first { names($0).contains { ExerciseLibrary.jaroWinkler($0, wanted) >= 0.9 } }
    }
}

/// The set being lifted, or about to be.
public struct ActiveSet: Equatable, Sendable {
    public var exerciseID: String
    public var exerciseName: String
    public var weight: Double
    public var unit: Units
    public var repsLow: Int
    public var repsHigh: Int
    public var isWarmup = false
    public var source: SetSource = .tap
    /// Reps already counted when a set is resumed after a false finish.
    public var carriedReps = 0

    public var repTarget: String { repsLow == repsHigh ? "\(repsLow)" : "\(repsLow)–\(repsHigh)" }
    public var load: String { weight > 0 ? "\(ProgressionEngine.format(weight)) \(unit.symbol)" : "bodyweight" }
}

/// What the motion detector measured, attached to the set when it is logged.
public struct SetMeasurement: Equatable, Sendable {
    public var confidence: Double
    public var concentricAvg: Double?
    public var eccentricAvg: Double?
    public var repTimestamps: [Double]

    public init(_ result: RepDetectionResult) {
        confidence = result.confidence
        concentricAvg = result.concentricAvg
        eccentricAvg = result.eccentricAvg
        repTimestamps = result.timestamps
    }
}

/// A finished set waiting for the lifter to agree with the count.
public struct PendingSet: Equatable, Sendable {
    public var set: ActiveSet
    public var reps: Int
    public var measurement: SetMeasurement?
    /// Nil when the count is too unsure to log without being asked.
    public var autoCommitAt: Date?
}

/// The whole workout as a pure state machine.
///
/// The Watch owns sensors, haptics and Health; this owns every decision. That
/// keeps the part that must not go wrong testable without a Watch.
public struct WorkoutFlow: Sendable {

    public enum Phase: Equatable, Sendable {
        case idle
        case ready
        case armed(ActiveSet)
        case confirming(PendingSet)
        case resting(until: Date)
    }

    public enum Effect: Equatable, Sendable {
        case startWorkout
        case finishWorkout
        case armSensors(exerciseID: String)
        case stopSensors
        /// A new set, or a corrected version of one already logged (same id).
        case logged(SetRecord)
        case removed(id: String)
        case restEnded
        case learnedAlias(phrase: String, exerciseID: String)
        /// The words name no known exercise: ask the guesser, then call
        /// `resolve(_:as:now:)`.
        case needsGuess(SetCommand)
        /// Something to tell the lifter in one line.
        case notice(String)
    }

    public static let autoCommitDelay: TimeInterval = 4
    public static let minConfidence = 0.6

    public private(set) var phase: Phase = .idle
    public private(set) var sets: [SetRecord] = []
    public private(set) var next: ActiveSet?
    public private(set) var routine: RoutinePlan?
    /// Exercises moved past with "next".
    private var skipped: Set<String> = []

    public var guidance: [String: ExerciseGuidance] = [:]
    public var routines: [RoutinePlan] = []
    public var defaultRest: TimeInterval = 120
    public var defaultUnit: Units = .lb

    private let library: ExerciseLibrary

    public init(library: ExerciseLibrary) { self.library = library }

    // MARK: - Lifecycle

    public mutating func start(routine plan: RoutinePlan? = nil) -> [Effect] {
        guard phase == .idle else { return [] }
        phase = .ready
        sets = []
        skipped = []
        routine = plan
        next = plan.flatMap { _ in nextInRoutine() }
        return [.startWorkout]
    }

    public mutating func finish(now: Date) -> [Effect] {
        guard phase != .idle else { return [] }
        var effects: [Effect] = []
        if case .confirming(let pending) = phase { effects += commit(pending, now: now) }
        if case .armed = phase { effects.append(.stopSensors) }
        phase = .idle
        next = nil
        routine = nil
        return effects + [.finishWorkout]
    }

    // MARK: - Voice

    public mutating func handle(_ command: VoiceCommand, liveReps: Int = 0, now: Date) -> [Effect] {
        switch command {
        case .setAnnounce(let set):
            return announce(set, now: now)

        case .correctReps(let reps):
            return correct(reps: reps, now: now)

        case .sameAgain:
            if case .confirming(let pending) = phase {
                let last = sets.last { $0.exerciseID == pending.set.exerciseID }
                return commit(pending, reps: last?.reps, now: now)
            }
            guard let last = sets.last else { return [.notice("Nothing to repeat yet")] }
            return arm(activeSet(repeating: last), source: .voice)

        case .adjust(let delta):
            return adjust(by: delta)

        case .undo:
            return undo()

        case .next:
            return skipToNext()

        case .confirm:
            if case .confirming(let pending) = phase { return commit(pending, now: now) }
            guard phase != .idle else { return start() }
            guard let next else { return [.notice("Say an exercise")] }
            return arm(next, source: .voice)

        case .rest(let seconds):
            guard phase == .ready || isResting else { return [.notice("Finish this set first")] }
            phase = .resting(until: now.addingTimeInterval(seconds))
            return []

        case .startRoutine(let spoken):
            guard let plan = RoutinePlan.matching(spoken, in: routines) else {
                return start() + [.notice("No routine called \(spoken)")]
            }
            if phase == .idle { return start(routine: plan) }
            routine = plan
            skipped = []
            next = nextInRoutine()
            return [.notice(plan.name)]

        case .startWorkout:
            return start()

        case .finish:
            // Mid-set, "done" means the set, not the workout.
            if case .armed = phase, liveReps > 0 { return endSet(count: liveReps, measured: nil, now: now) }
            return finish(now: now)

        case .queryWeight:
            guard let target = current ?? next else { return [.notice("Say an exercise")] }
            let why = guidance[target.exerciseID]?.rationale ?? ""
            let line = "\(target.exerciseName): \(target.load) × \(target.repTarget)"
            return [.notice(why.isEmpty ? line : "\(line). \(why)")]
        }
    }

    private mutating func announce(_ command: SetCommand, now: Date) -> [Effect] {
        // While a count is on screen, a bare small number is the reps.
        if case .confirming(let pending) = phase, command.exerciseID == nil, command.unresolved == nil {
            if let reps = command.reps { return commit(pending, reps: reps, now: now) }
            if let n = command.weight, n >= 1, n <= 50, n == n.rounded() {
                return commit(pending, reps: Int(n), now: now)
            }
        }

        if command.exerciseID == nil, command.unresolved != nil {
            return start() + [.needsGuess(command)]
        }

        let id = command.exerciseID ?? current?.exerciseID ?? next?.exerciseID ?? sets.last?.exerciseID
        guard let id, library.exercise(id: id) != nil else {
            return start() + [.notice("Which exercise?")]
        }

        var effects = start()
        // Announcing the next lift accepts the count still on screen.
        if case .confirming(let pending) = phase { effects += commit(pending, now: now) }

        var set = plan(for: id)
        if let unit = command.unit, unit != set.unit {
            set.weight = ProgressionEngine.roundToPlate(set.unit.convert(set.weight, to: unit), increment: unit == .kg ? 2.5 : 5)
            set.unit = unit
        }
        if let weight = command.weight { set.weight = weight }
        set.isWarmup = command.isWarmup
        set.source = .voice

        if let reps = command.reps {
            if case .armed = phase { effects.append(.stopSensors) }
            phase = .confirming(PendingSet(set: set, reps: reps, measurement: nil,
                                           autoCommitAt: now.addingTimeInterval(Self.autoCommitDelay)))
            return effects
        }
        return effects + arm(set, source: .voice)
    }

    /// The guesser's answer, once the lifter has agreed to it.
    public mutating func resolve(_ command: SetCommand, as exerciseID: String, now: Date) -> [Effect] {
        var known = command
        known.exerciseID = exerciseID
        let phrase = command.unresolved ?? ""
        known.unresolved = nil
        let learned: [Effect] = phrase.isEmpty ? [] : [.learnedAlias(phrase: phrase, exerciseID: exerciseID)]
        return learned + announce(known, now: now)
    }

    // MARK: - Set

    /// Picks an exercise at its suggested weight and starts counting.
    public mutating func arm(exerciseID: String) -> [Effect] {
        let started = start()
        return started + arm(plan(for: exerciseID), source: .tap)
    }

    /// Starts the set shown as "next".
    public mutating func armNext() -> [Effect] {
        guard let next else { return [] }
        return arm(next, source: .tap)
    }

    private mutating func arm(_ set: ActiveSet, source: SetSource) -> [Effect] {
        var set = set
        set.source = source
        phase = .armed(set)
        return [.armSensors(exerciseID: set.exerciseID)]
    }

    public mutating func setWeight(_ weight: Double, unit: Units? = nil) {
        let weight = Swift.max(0, weight)
        switch phase {
        case .armed(var set):
            set.weight = weight
            if let unit { set.unit = unit }
            phase = .armed(set)
        case .confirming(var pending):
            pending.set.weight = weight
            if let unit { pending.set.unit = unit }
            phase = .confirming(pending)
        default:
            next?.weight = weight
            if let unit { next?.unit = unit }
        }
    }

    public mutating func setWarmup(_ on: Bool) {
        if case .armed(var set) = phase { set.isWarmup = on; phase = .armed(set) }
        if case .confirming(var pending) = phase { pending.set.isWarmup = on; phase = .confirming(pending) }
    }

    /// The set is over, either because the bar went quiet or because the
    /// lifter tapped Done.
    public mutating func endSet(_ result: RepDetectionResult, now: Date) -> [Effect] {
        endSet(count: result.count, measured: result.count > 0 ? SetMeasurement(result) : nil, now: now)
    }

    private mutating func endSet(count: Int, measured: SetMeasurement?, now: Date) -> [Effect] {
        guard case .armed(let set) = phase else { return [] }
        let counted = count + set.carriedReps
        let trusted = counted >= 2 && (measured?.confidence ?? 0) >= Self.minConfidence
        phase = .confirming(PendingSet(
            set: set,
            reps: counted > 0 ? counted : set.repsLow,
            measurement: measured,
            autoCommitAt: trusted ? now.addingTimeInterval(Self.autoCommitDelay) : nil))
        return [.stopSensors]
    }

    /// Editing the count means someone is looking, so the clock stops.
    public mutating func setPendingReps(_ reps: Int) {
        guard case .confirming(var pending) = phase else { return }
        pending.reps = Swift.min(200, Swift.max(1, reps))
        pending.autoCommitAt = nil
        phase = .confirming(pending)
    }

    public mutating func confirmPending(now: Date) -> [Effect] {
        guard case .confirming(let pending) = phase else { return [] }
        return commit(pending, now: now)
    }

    /// The detector called it too early: carry on counting from here.
    public mutating func resumeSet() -> [Effect] {
        guard case .confirming(let pending) = phase else { return [] }
        var set = pending.set
        set.carriedReps = pending.measurement == nil ? 0 : pending.reps
        phase = .armed(set)
        return [.armSensors(exerciseID: set.exerciseID)]
    }

    public mutating func cancelSet() -> [Effect] {
        switch phase {
        case .armed(let set):
            next = set
            phase = .ready
            return [.stopSensors]
        case .confirming(let pending):
            next = pending.set
            phase = .ready
            return []
        default:
            return []
        }
    }

    private mutating func commit(_ pending: PendingSet, reps: Int? = nil, now: Date) -> [Effect] {
        let set = pending.set
        var record = SetRecord(
            exerciseID: set.exerciseID,
            order: (sets.map(\.order).max() ?? -1) + 1,
            weight: set.weight,
            unit: set.unit,
            reps: reps ?? pending.reps,
            isWarmup: set.isWarmup,
            source: set.source,
            performedAt: now,
            modifiedAt: now)
        if let m = pending.measurement {
            record.repConfidence = m.confidence
            record.concentricAvg = m.concentricAvg
            record.eccentricAvg = m.eccentricAvg
            record.repTimestamps = m.repTimestamps
        }
        sets.append(record)
        next = upcoming(after: record)
        let rest = guidance[set.exerciseID]?.restSeconds.map(TimeInterval.init) ?? defaultRest
        phase = .resting(until: now.addingTimeInterval(rest))
        return [.logged(record)]
    }

    /// Adds a set that was done but never logged. Doesn't disturb the flow.
    public mutating func backfill(exerciseID: String, weight: Double, unit: Units, reps: Int, at date: Date) -> [Effect] {
        let record = SetRecord(exerciseID: exerciseID, order: (sets.map(\.order).max() ?? -1) + 1,
                               weight: weight, unit: unit, reps: reps, source: .backfill,
                               performedAt: date, modifiedAt: date)
        sets.append(record)
        return [.logged(record)]
    }

    /// How long after lifting someone might still say what they did.
    static let announceWindow: TimeInterval = 300

    /// Which of these bursts of movement belong to no logged set. A set spoken
    /// after the fact was felt between sets, so it accounts for the last burst
    /// before it.
    public func unexplained(_ bursts: [Date]) -> [Date] {
        var left = bursts.sorted()
        for set in sets where set.repConfidence == nil && set.source != .backfill {
            if let i = left.lastIndex(where: { $0 <= set.performedAt && set.performedAt.timeIntervalSince($0) < Self.announceWindow }) {
                left.remove(at: i)
            }
        }
        return left
    }

    // MARK: - Corrections

    private mutating func correct(reps: Int, now: Date) -> [Effect] {
        if case .confirming(let pending) = phase { return commit(pending, reps: reps, now: now) }
        guard var last = sets.last else { return [.notice("No set to correct")] }
        last.reps = reps
        last.modifiedAt = now
        sets[sets.count - 1] = last
        return [.logged(last), .notice("Changed to \(reps)")]
    }

    private mutating func adjust(by delta: Double) -> [Effect] {
        if case .armed(let set) = phase { setWeight(set.weight + delta); return [] }
        if case .confirming(let pending) = phase { setWeight(pending.set.weight + delta); return [] }
        guard let upcoming = next else { return [.notice("Say an exercise")] }
        setWeight(upcoming.weight + delta)
        return [.notice("Next: \(next?.load ?? "")")]
    }

    private mutating func undo() -> [Effect] {
        switch phase {
        case .armed, .confirming:
            return cancelSet() + [.notice("Set cancelled")]
        default:
            guard let last = sets.popLast() else { return [.notice("Nothing to undo")] }
            next = activeSet(repeating: last)
            if phase != .idle { phase = .ready }
            return [.removed(id: last.id), .notice("Removed last set")]
        }
    }

    // MARK: - What comes next

    private mutating func skipToNext() -> [Effect] {
        guard routine != nil else { return [.notice("Say the next exercise")] }
        var effects: [Effect] = []
        if case .armed(let set) = phase { skipped.insert(set.exerciseID); effects.append(.stopSensors); phase = .ready }
        else if let id = next?.exerciseID { skipped.insert(id) }
        next = nextInRoutine()
        return effects + [.notice(next.map { "Next: \($0.exerciseName)" } ?? "Routine done")]
    }

    private func upcoming(after record: SetRecord) -> ActiveSet? {
        // Off-plan lifts repeat; planned ones follow the routine.
        if let routine, routine.items.contains(where: { $0.exerciseID == record.exerciseID }) {
            guard let planned = nextInRoutine() else { return nil }
            return planned.exerciseID == record.exerciseID && !record.isWarmup ? activeSet(repeating: record) : planned
        }
        return record.isWarmup ? plan(for: record.exerciseID) : activeSet(repeating: record)
    }

    private func nextInRoutine() -> ActiveSet? {
        routine?.items.first { item in
            !skipped.contains(item.exerciseID) && workingSets(of: item.exerciseID) < item.targetSets
        }.map { plan(for: $0.exerciseID) }
    }

    public func workingSets(of exerciseID: String) -> Int {
        sets.filter { $0.exerciseID == exerciseID && !$0.isWarmup }.count
    }

    /// This week's suggestion for a lift, else what was used earlier today.
    private func plan(for id: String) -> ActiveSet {
        let def = library.exercise(id: id)
        let g = guidance[id]
        let earlier = sets.last { $0.exerciseID == id && !$0.isWarmup }
        return ActiveSet(
            exerciseID: id,
            exerciseName: def?.shortName ?? id,
            weight: earlier?.weight ?? g?.weight ?? 0,
            unit: earlier?.unit ?? g?.unit ?? defaultUnit,
            repsLow: g?.repsLow ?? def?.defaultRepRangeLow ?? 6,
            repsHigh: g?.repsHigh ?? def?.defaultRepRangeHigh ?? 10)
    }

    private func activeSet(repeating record: SetRecord) -> ActiveSet {
        var set = plan(for: record.exerciseID)
        set.weight = record.weight
        set.unit = record.unit
        return set
    }

    // MARK: - Clock

    /// Call a few times a second. Returns effects when a deadline passes.
    public mutating func tick(now: Date) -> [Effect] {
        switch phase {
        case .confirming(let pending):
            guard let deadline = pending.autoCommitAt, now >= deadline else { return [] }
            return commit(pending, now: now)
        case .resting(let until):
            guard now >= until else { return [] }
            phase = .ready
            return [.restEnded]
        default:
            return []
        }
    }

    public mutating func skipRest() {
        if isResting { phase = .ready }
    }

    /// Fresh guidance can arrive mid-workout. An untouched "next" picks it up.
    public mutating func refreshNext() {
        guard let current = next, workingSets(of: current.exerciseID) == 0 else { return }
        next = plan(for: current.exerciseID)
    }

    private var isResting: Bool { if case .resting = phase { true } else { false } }

    private var current: ActiveSet? {
        switch phase {
        case .armed(let set): set
        case .confirming(let pending): pending.set
        default: nil
        }
    }
}
