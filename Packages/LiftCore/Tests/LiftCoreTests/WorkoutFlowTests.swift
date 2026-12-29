import Foundation
import Testing
@testable import LiftCore

/// The talk → lift → log → rest → next loop, driven exactly as the Watch
/// drives it.
@Suite("Workout Flow")
struct WorkoutFlowTests {

    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    private let phrases = PhraseBook(library: ExerciseDef.seed)

    private func makeFlow(started: Bool = true) -> WorkoutFlow {
        var flow = WorkoutFlow(library: .seedOnly)
        flow.guidance = [
            "bench-press": ExerciseGuidance(exerciseID: "bench-press", weight: 190, unit: .lb, repsLow: 6, repsHigh: 10,
                                            rationale: "Add 5.", restSeconds: 180),
            "squat": ExerciseGuidance(exerciseID: "squat", weight: 100, unit: .kg, repsLow: 5, repsHigh: 8),
        ]
        flow.routines = [
            RoutinePlan(id: "push", name: "Push Day", spokenNames: ["chest day"], items: [
                .init(exerciseID: "bench-press", targetSets: 2),
                .init(exerciseID: "overhead-press", targetSets: 1),
            ]),
            RoutinePlan(id: "legs", name: "Legs", items: [.init(exerciseID: "squat", targetSets: 3)]),
        ]
        if started { _ = flow.start() }
        return flow
    }

    @discardableResult
    private func say(_ text: String, _ flow: inout WorkoutFlow, liveReps: Int = 0, at offset: TimeInterval = 0) throws -> [WorkoutFlow.Effect] {
        let command = try #require(VoiceCommandParser.parse(text, phrases: phrases), "unparsed: \(text)")
        return flow.handle(command, liveReps: liveReps, now: t0.addingTimeInterval(offset))
    }

    private func detected(_ count: Int, confidence: Double = 0.9) -> RepDetectionResult {
        RepDetectionResult(reps: (0..<count).map {
            DetectedRep(startTime: Double($0) * 3, endTime: Double($0) * 3 + 3, peakTime: Double($0) * 3 + 1, amplitude: 1)
        }, confidence: confidence, setEndTime: nil)
    }

    private func armed(_ flow: WorkoutFlow) throws -> ActiveSet {
        guard case .armed(let set) = flow.phase else { Issue.record("not armed: \(flow.phase)"); throw CancellationError() }
        return set
    }

    // MARK: - Announcing a set

    @Test func sayingAWeightUsesThatWeight() throws {
        var flow = makeFlow()
        let effects = try say("bench 185", &flow)
        #expect(effects == [.armSensors(exerciseID: "bench-press")])
        #expect(try armed(flow).weight == 185)
    }

    @Test func sayingOnlyTheExerciseFillsInTheSuggestedWeight() throws {
        var flow = makeFlow()
        try say("bench", &flow)
        #expect(try armed(flow).weight == 190)
        #expect(try armed(flow).repTarget == "6–10")
    }

    @Test func kilogramLiftersStayInKilograms() throws {
        var flow = makeFlow()
        try say("squat", &flow)
        #expect(try armed(flow).unit == .kg)
        #expect(try armed(flow).weight == 100)
        try say("squat 102.5", &flow)
        #expect(try armed(flow).unit == .kg)
    }

    @Test func aBareWeightAppliesToTheCurrentLift() throws {
        var flow = makeFlow()
        try say("bench 185 for 8", &flow)
        _ = flow.confirmPending(now: t0)
        try say("195", &flow)
        #expect(try armed(flow).exerciseID == "bench-press")
        #expect(try armed(flow).weight == 195)
    }

    @Test func speakingBeforeStartingBeginsTheWorkout() throws {
        var flow = makeFlow(started: false)
        let effects = try say("bench 185", &flow)
        #expect(effects.first == .startWorkout)
        #expect(try armed(flow).weight == 185)
    }

    // MARK: - Counting and logging

    @Test func aConfidentCountLogsItselfAfterFourSeconds() throws {
        var flow = makeFlow()
        try say("deadlift 225", &flow)
        #expect(flow.endSet(detected(5), now: t0) == [.stopSensors])
        #expect(flow.tick(now: t0.addingTimeInterval(3.9)).isEmpty)
        let effects = flow.tick(now: t0.addingTimeInterval(4))
        guard case .logged(let record)? = effects.first else { Issue.record("not logged"); return }
        #expect(record.exerciseID == "deadlift" && record.weight == 225 && record.reps == 5)
        #expect(record.repTimestamps.count == 5)
        #expect(record.repConfidence == 0.9)
    }

    @Test func anUnsureCountWaitsToBeAsked() throws {
        var flow = makeFlow()
        try say("deadlift 225", &flow)
        _ = flow.endSet(detected(5, confidence: 0.3), now: t0)
        #expect(flow.tick(now: t0.addingTimeInterval(600)).isEmpty)
        #expect(flow.sets.isEmpty)
    }

    @Test func noDetectedRepsNeverLogsByItself() throws {
        var flow = makeFlow()
        try say("bench", &flow)
        _ = flow.endSet(detected(0, confidence: 0), now: t0)
        #expect(flow.tick(now: t0.addingTimeInterval(600)).isEmpty)
    }

    @Test(arguments: ["no 8", "8", "make it eight", "8 reps"])
    func theCountCanBeCorrectedByVoice(text: String) throws {
        var flow = makeFlow()
        try say("bench 185", &flow)
        _ = flow.endSet(detected(7), now: t0)
        try say(text, &flow)
        #expect(flow.sets.last?.reps == 8)
        #expect(flow.sets.last?.weight == 185)
    }

    @Test func aLoggedSetCanStillBeCorrected() throws {
        var flow = makeFlow()
        try say("bench 185 for 8", &flow)
        _ = flow.confirmPending(now: t0)
        let id = try #require(flow.sets.last?.id)
        let effects = try say("no 6", &flow)
        guard case .logged(let record)? = effects.first else { Issue.record("not updated"); return }
        #expect(record.id == id && record.reps == 6)
        #expect(flow.sets.count == 1)
    }

    @Test func changingTheWeightOnScreenChangesWhatIsLogged() throws {
        var flow = makeFlow()
        try say("bench", &flow)
        flow.setWeight(200)
        _ = flow.endSet(detected(6), now: t0)
        _ = flow.confirmPending(now: t0)
        #expect(flow.sets.last?.weight == 200)
    }

    @Test func announcingTheNextLiftKeepsTheSetOnScreen() throws {
        var flow = makeFlow()
        try say("bench 185", &flow)
        _ = flow.endSet(detected(7), now: t0)
        try say("squat 100", &flow)
        #expect(flow.sets.map(\.exerciseID) == ["bench-press"])
        #expect(try armed(flow).exerciseID == "squat")
    }

    @Test func aFalseFinishCanBeResumed() throws {
        var flow = makeFlow()
        try say("bench 185", &flow)
        _ = flow.endSet(detected(4), now: t0)
        #expect(flow.resumeSet() == [.armSensors(exerciseID: "bench-press")])
        _ = flow.endSet(detected(3), now: t0)
        _ = flow.confirmPending(now: t0)
        #expect(flow.sets.last?.reps == 7)
    }

    @Test func editingTheCountStopsTheAutoLog() throws {
        var flow = makeFlow()
        try say("bench 185", &flow)
        _ = flow.endSet(detected(7), now: t0)
        flow.setPendingReps(8)
        #expect(flow.tick(now: t0.addingTimeInterval(60)).isEmpty)
    }

    // MARK: - Rest and repeat

    @Test func restUsesTheExercisesOwnTimer() throws {
        var flow = makeFlow()
        try say("bench 185 for 8", &flow)
        _ = flow.confirmPending(now: t0)
        #expect(flow.phase == .resting(until: t0.addingTimeInterval(180)))
        #expect(flow.tick(now: t0.addingTimeInterval(180)) == [.restEnded])
        #expect(flow.phase == .ready)
        #expect(flow.next?.weight == 185)
    }

    @Test(arguments: ["same again", "yes"])
    func theNextSetIsOneWordAway(text: String) throws {
        var flow = makeFlow()
        try say("bench 185 for 8", &flow)
        _ = flow.confirmPending(now: t0)
        try say(text, &flow)
        #expect(try armed(flow).weight == 185)
    }

    @Test func addFiveDuringRestChangesTheNextSet() throws {
        var flow = makeFlow()
        try say("bench 185 for 8", &flow)
        _ = flow.confirmPending(now: t0)
        try say("add 5", &flow)
        #expect(flow.next?.weight == 190)
        guard case .resting = flow.phase else { Issue.record("rest was interrupted"); return }
        try say("drop 10", &flow)
        #expect(flow.next?.weight == 180)
    }

    @Test func undoRemovesTheLastSet() throws {
        var flow = makeFlow()
        try say("bench 185 for 8", &flow)
        _ = flow.confirmPending(now: t0)
        let id = try #require(flow.sets.last?.id)
        #expect(try say("undo", &flow).first == .removed(id: id))
        #expect(flow.sets.isEmpty)
    }

    @Test func undoMidSetCancelsWithoutTouchingHistory() throws {
        var flow = makeFlow()
        try say("bench 185 for 8", &flow)
        _ = flow.confirmPending(now: t0)
        try say("bench 185", &flow)
        #expect(try say("undo", &flow).first == .stopSensors)
        #expect(flow.sets.count == 1)
    }

    @Test func restCanBeSetByVoice() throws {
        var flow = makeFlow()
        try say("rest 90 seconds", &flow)
        #expect(flow.phase == .resting(until: t0.addingTimeInterval(90)))
    }

    @Test func aWarmupLeadsToTheWorkingWeight() throws {
        var flow = makeFlow()
        try say("warmup bench 95 for 10", &flow)
        _ = flow.confirmPending(now: t0)
        #expect(flow.sets.last?.isWarmup == true)
        #expect(flow.next?.weight == 190)
    }

    // MARK: - Finishing

    @Test func doneMidSetEndsTheSetNotTheWorkout() throws {
        var flow = makeFlow()
        try say("bench 185", &flow)
        let effects = try say("done", &flow, liveReps: 6)
        #expect(!effects.contains(.finishWorkout))
        guard case .confirming(let pending) = flow.phase else { Issue.record("not confirming"); return }
        #expect(pending.reps == 6)
    }

    @Test func finishingKeepsTheSetOnScreen() throws {
        var flow = makeFlow()
        try say("bench 185", &flow)
        _ = flow.endSet(detected(7), now: t0)
        let effects = try say("finish workout", &flow)
        #expect(effects.last == .finishWorkout)
        #expect(flow.sets.count == 1)
        #expect(flow.phase == .idle)
    }

    // MARK: - Routines

    @Test(arguments: ["start push day", "start push", "start chest day"])
    func routinesStartByName(text: String) throws {
        var flow = makeFlow(started: false)
        #expect(try say(text, &flow) == [.startWorkout])
        #expect(flow.routine?.id == "push")
        #expect(flow.next?.exerciseID == "bench-press")
        #expect(flow.next?.weight == 190)
    }

    @Test func aRoutineWalksThroughItsExercises() throws {
        var flow = makeFlow(started: false)
        try say("start push day", &flow)
        for _ in 0..<2 {
            try say("yes", &flow)
            _ = flow.endSet(detected(8), now: t0)
            _ = flow.confirmPending(now: t0)
        }
        #expect(flow.next?.exerciseID == "overhead-press")
        try say("next", &flow)
        #expect(flow.next == nil)
    }

    @Test func anUnknownRoutineStillStartsTheWorkout() throws {
        var flow = makeFlow(started: false)
        let effects = try say("start zebra day", &flow)
        #expect(effects.first == .startWorkout)
        #expect(flow.phase == .ready)
    }

    // MARK: - Unknown machines

    @Test func aDescriptionAsksTheGuesserAndLearnsTheAnswer() throws {
        var flow = makeFlow()
        let effects = try say("the one where I sit and pull handles down", &flow)
        guard case .needsGuess(let command)? = effects.last else { Issue.record("no guess asked for"); return }
        let resolved = flow.resolve(command, as: "lat-pulldown", now: t0)
        #expect(resolved.contains(.learnedAlias(phrase: "the one where I sit and pull handles down", exerciseID: "lat-pulldown")))
        #expect(try armed(flow).exerciseID == "lat-pulldown")
    }

    @Test func aLearnedPhraseResolvesNextTime() {
        let book = PhraseBook(library: ExerciseDef.seed, aliases: ["the squeezy one": "calf-raise"])
        guard case .setAnnounce(let set)? = VoiceCommandParser.parse("the squeezy one 90", phrases: book) else {
            Issue.record("not parsed"); return
        }
        #expect(set.exerciseID == "calf-raise")
        #expect(set.weight == 90)
    }

    @Test func whatWeightAnswersWithTheReason() throws {
        var flow = makeFlow()
        try say("bench", &flow)
        guard case .notice(let line)? = try say("what weight today", &flow).first else { Issue.record("silent"); return }
        #expect(line.contains("190") && line.contains("Add 5."))
    }

    @Test func backfilledSetsAreMarked() {
        var flow = makeFlow()
        _ = flow.backfill(exerciseID: "squat", weight: 100, unit: .kg, reps: 8, at: t0)
        #expect(flow.sets.last?.source == .backfill)
        #expect(flow.phase == .ready)
    }

    // MARK: - Forgotten sets

    @Test func aSetSpokenAfterwardsIsNotForgotten() throws {
        var flow = makeFlow()
        // Lifted at 100, said so at 150. The one at 400 was never mentioned.
        try say("bench 185 for 8", &flow, at: 150)
        if case .confirming = flow.phase { _ = flow.confirmPending(now: t0.addingTimeInterval(150)) }
        #expect(flow.sets.count == 1)
        #expect(flow.unexplained([t0.addingTimeInterval(100), t0.addingTimeInterval(400)]) == [t0.addingTimeInterval(400)])
        // Far too long before it to be the same set.
        #expect(flow.unexplained([t0.addingTimeInterval(-400)]).count == 1)
    }

    @Test func aCountedSetDoesNotExplainEarlierMovement() throws {
        var flow = makeFlow()
        try say("bench 185", &flow, at: 100)
        _ = flow.endSet(detected(8), now: t0.addingTimeInterval(130))
        if case .confirming = flow.phase { _ = flow.confirmPending(now: t0.addingTimeInterval(135)) }
        #expect(flow.sets.first?.repConfidence != nil)
        #expect(flow.unexplained([t0.addingTimeInterval(20)]).count == 1)
    }
}

/// Everyday phrases against the real 876-exercise catalogue. Before the
/// vocabulary table "leg press" logged a calf press.
@Suite("Gym Vocabulary")
struct GymVocabularyTests {

    static let library: ExerciseLibrary = {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        return .load(from: root.appendingPathComponent("Resources/ExerciseLibrary/exercises.json"))
    }()
    static let phrases = PhraseBook(library: library.all)

    @Test func theCatalogueLoaded() { #expect(Self.library.all.count > 800) }

    @Test func everyVocabularyIDExists() {
        for entry in GymVocabulary.phrases {
            #expect(Self.library.exercise(id: entry.id) != nil, "unknown id \(entry.id)")
        }
    }

    @Test func noPhraseIsClaimedTwice() {
        let all = GymVocabulary.phrases.flatMap { $0.phrases.map { PhraseBook.tokens($0).joined(separator: " ") } }
        let repeats = Dictionary(grouping: all, by: { $0 }).filter { $0.value.count > 1 }.keys.sorted()
        #expect(repeats.isEmpty, "\(repeats)")
    }

    @Test(arguments: [
        ("leg press", "leg-press"), ("leg curl", "lying-leg-curls"), ("hammer curls", "hammer-curls"),
        ("bench press", "barbell-bench-press-medium-grip"), ("bench", "barbell-bench-press-medium-grip"),
        ("db bench", "dumbbell-bench-press"), ("row", "bent-over-barbell-row"), ("dips", "dips-chest-version"),
        ("OHP", "standing-military-press"), ("pec deck", "butterfly"), ("skullcrushers", "ez-bar-skullcrusher"),
        ("lat pull-downs", "wide-grip-lat-pulldown"), ("pull-ups", "pullups"), ("T-bar row", "t-bar-row-with-handle"),
        ("dead lift", "barbell-deadlift"), ("dedlift", "barbell-deadlift"), ("RDLs", "romanian-deadlift"),
        ("bulgarian split squats", "split-squat-with-dumbbells"), ("lateral raises", "side-lateral-raise"),
        ("calf raises", "standing-calf-raises"), ("leg presses", "leg-press"),
    ])
    func resolves(_ c: (String, String)) {
        let command = SetCommandParser.parse("\(c.0) 100 for 8", phrases: Self.phrases)
        #expect(command?.exerciseID == c.1)
        #expect(command?.weight == 100)
        #expect(command?.reps == 8)
    }

    @Test(arguments: [
        ("bench 185lbs x8", 185.0, 8), ("bench 185x8", 185.0, 8), ("bench 185 four 8", 185.0, 8),
        ("bench two plates for 5", 225.0, 5), ("leg press 3 plates for 10", 270.0, 10),
    ])
    func readsSloppyNumbers(_ c: (String, Double, Int)) {
        let command = SetCommandParser.parse(c.0, phrases: Self.phrases)
        #expect(command?.weight == c.1)
        #expect(command?.reps == c.2)
    }

    @Test(arguments: ["bench nan for inf", "bench 99999999999999999999999 for 99999999999999999999999"])
    func absurdNumbersDoNotCrash(text: String) {
        let command = SetCommandParser.parse(text, phrases: Self.phrases)
        #expect(command?.reps == nil)
    }

    @Test(arguments: [
        ("the one where I sit and pull handles down to my chest", "wide-grip-lat-pulldown"),
        ("the machine where I push the platform away with my legs", "leg-press"),
        ("lying down curling my legs", "lying-leg-curls"),
        ("sit and squeeze my arms together in front of my chest", "butterfly"),
        ("sitting and straightening my knees", "leg-extensions"),
        ("pull the rope to my face", "face-pull"),
        ("sit and push the handles forward", "machine-bench-press"),
        ("sit and pull the handle to my stomach", "seated-cable-rows"),
    ])
    func offlineGuessesTheMachine(_ c: (String, String)) async throws {
        let guesses = try await LexicalGuesser().guess(c.0, library: Self.library)
        #expect(guesses.first?.id == c.1, "got \(guesses.map(\.id))")
    }
}

@Suite("Reps Without a Weight")
struct RepsWithoutWeightTests {
    @Test(arguments: ["bench for 6", "bench x 6", "bench for six reps", "bench press times 6"])
    func theNumberIsReps(text: String) throws {
        let set = try #require(SetCommandParser.parse(text, phrases: PhraseBook(library: ExerciseDef.seed, aliases: [:])))
        #expect(set.reps == 6)
        #expect(set.weight == nil)
        #expect(set.exerciseID != nil)
    }

    @Test func aBigNumberAfterForIsStillAWeight() throws {
        let set = try #require(SetCommandParser.parse("bench for 185", phrases: PhraseBook(library: ExerciseDef.seed, aliases: [:])))
        #expect(set.weight == 185)
        #expect(set.reps == nil)
    }
}
