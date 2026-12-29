import Testing
import Foundation
@testable import LiftCore

/// PLAN.md M5: "table-driven engine cases".
@Suite("Progression Engine")
struct ProgressionEngineTests {

    private let bench = ExerciseDef.find(id: "bench-press")!

    private func session(_ daysAgo: Int, _ sets: [(Double, Int)], warmups: [(Double, Int)] = []) -> SessionRecord {
        let date = Date().addingTimeInterval(-Double(daysAgo) * 86_400)
        var records: [SetRecord] = []
        for (i, w) in warmups.enumerated() {
            records.append(SetRecord(exerciseID: "bench-press", order: i,
                                     weight: w.0, reps: w.1, isWarmup: true, performedAt: date))
        }
        for (i, s) in sets.enumerated() {
            records.append(SetRecord(exerciseID: "bench-press", order: warmups.count + i,
                                     weight: s.0, reps: s.1, isWarmup: false, performedAt: date))
        }
        return SessionRecord(startedAt: date, sets: records)
    }

    // MARK: - No history

    @Test func noHistorySuggestsDefaultRange() {
        let s = ProgressionEngine.suggest(exercise: bench, history: [])
        #expect(s.action == .firstTime)
        #expect(s.repsLow == bench.defaultRepRangeLow)
        #expect(s.repsHigh == bench.defaultRepRangeHigh)
    }

    @Test func historyWithOnlyWarmupsCountsAsNoHistory() {
        let h = [session(1, [], warmups: [(45, 10), (95, 5)])]
        #expect(ProgressionEngine.suggest(exercise: bench, history: h).action == .firstTime)
    }

    // MARK: - Increase

    /// BRIEF.md: "Hit top of range on all working sets last session → increase".
    @Test func topOfRangeOnEverySetIncreasesWeight() {
        let h = [session(2, [(185, 10), (185, 10)])]
        let s = ProgressionEngine.suggest(exercise: bench, history: h)
        #expect(s.action == .increaseWeight)
        #expect(s.weight == 190)   // 185 + 5 increment
    }

    @Test func topOfRangeOnOnlySomeSetsHolds() {
        let h = [session(2, [(185, 10), (185, 8)])]
        let s = ProgressionEngine.suggest(exercise: bench, history: h)
        #expect(s.action == .hold)
        #expect(s.weight == 185)
        #expect(s.repsLow == 10 && s.repsHigh == 10)
    }

    @Test func lighterBackOffSetsDoNotBlockAnIncrease() {
        let h = [session(2, [(135, 5), (185, 10), (185, 10), (155, 6)])]
        #expect(ProgressionEngine.suggest(exercise: bench, history: h).weight == 190)
    }

    // MARK: - User targets

    @Test func theUsersOwnRangeAndIncrementWin() {
        let h = [session(2, [(185, 5), (185, 5)])]
        let config = ProgressionConfig(repsLow: 3, repsHigh: 5, increment: 2.5)
        let s = ProgressionEngine.suggest(exercise: bench, history: h, config: config)
        #expect(s.action == .increaseWeight)
        #expect(s.weight == 187.5)
        #expect(s.repsLow == 3 && s.repsHigh == 5)
    }

    // MARK: - Units

    @Test func kilogramHistoryStaysInKilogramsWithKilogramSteps() {
        let date = Date()
        let h = [SessionRecord(startedAt: date, sets: [
            SetRecord(exerciseID: "bench-press", order: 0, weight: 80, unit: .kg, reps: 10, performedAt: date)])]
        let s = ProgressionEngine.suggest(exercise: bench, history: h)
        #expect(s.unit == .kg)
        #expect(s.weight == 82.5)
    }

    // MARK: - Stalls

    @Test func twoFlatWeeksDeloads() {
        let h = [session(1, [(185, 8)]), session(8, [(185, 8)]), session(16, [(185, 8)])]
        let s = ProgressionEngine.suggest(exercise: bench, history: h)
        #expect(s.action == .deload)
        #expect(s.weight == 165)   // 166.5 rounded to 5 lb
    }

    @Test func addingRepsIsNotAStall() {
        let h = [session(1, [(185, 9)]), session(8, [(185, 8)]), session(16, [(185, 7)])]
        #expect(ProgressionEngine.suggest(exercise: bench, history: h).action == .addReps)
    }

    @Test func rebuildingAfterADeloadIsNotAStall() {
        let h = [session(1, [(165, 8)]), session(8, [(185, 8)]), session(16, [(185, 8)]), session(24, [(185, 8)])]
        #expect(ProgressionEngine.suggest(exercise: bench, history: h).action == .addReps)
    }

    @Test func aDeloadAlwaysGetsLighter() {
        let h = [session(2, [(10, 4)]), session(9, [(10, 4)])]
        let s = ProgressionEngine.suggest(exercise: bench, history: h)
        #expect(s.action == .deload)
        #expect(s.weight == 5)
    }

    // MARK: - Bodyweight

    @Test func bodyweightProgressesByReps() {
        let h = [session(2, [(0, 12), (0, 12)])]
        let s = ProgressionEngine.suggest(exercise: bench, history: h)
        #expect(s.action == .addReps)
        #expect(s.weight == 0 && s.repsLow == 13)
    }

    // MARK: - Add reps

    @Test func midRangeChasesOneMoreRep() {
        let h = [session(2, [(185, 7)])]
        let s = ProgressionEngine.suggest(exercise: bench, history: h)
        #expect(s.action == .addReps)
        #expect(s.weight == 185)
        #expect(s.repsLow == 8)
    }

    @Test func addRepsNeverExceedsTopOfRange() {
        let h = [session(2, [(185, 9)])]
        let s = ProgressionEngine.suggest(exercise: bench, history: h)
        #expect(s.repsLow <= bench.defaultRepRangeHigh)
    }

    // MARK: - Deload

    @Test func twoSessionsBelowRangeTriggersDeload() {
        let h = [session(2, [(225, 4)]),
                 session(9, [(225, 5)])]
        let s = ProgressionEngine.suggest(exercise: bench, history: h)
        #expect(s.action == .deload)
        #expect(s.weight < 225)
        #expect(s.weight == 205)   // 225 * 0.9 = 202.5, rounded to 5 lb
    }

    @Test func singleBadSessionDoesNotDeload() {
        let h = [session(2, [(225, 4)]),
                 session(9, [(225, 8)])]
        #expect(ProgressionEngine.suggest(exercise: bench, history: h).action != .deload)
    }

    // MARK: - Warmups must not influence decisions

    @Test func warmupsAreIgnoredWhenPickingTopSet() {
        let h = [session(2, [(185, 10), (185, 10)], warmups: [(315, 1)]),
                 session(9, [(185, 10), (185, 10)], warmups: [(315, 1)])]
        let s = ProgressionEngine.suggest(exercise: bench, history: h)
        #expect(s.weight == 190, "a 315 warmup must not be read as the working weight")
    }

    // MARK: - Ordering

    @Test func mostRecentSessionWinsRegardlessOfArrayOrder() {
        let older = session(30, [(135, 10), (135, 10)])
        let newer = session(1, [(185, 6)])
        let a = ProgressionEngine.suggest(exercise: bench, history: [older, newer])
        let b = ProgressionEngine.suggest(exercise: bench, history: [newer, older])
        #expect(a == b)
        #expect(a.weight == 185)
    }

    // MARK: - Plate rounding

    @Test(arguments: [
        (202.5, 5.0, 205.0),
        (187.3, 5.0, 185.0),
        (100.0, 2.5, 100.0),
        (101.0, 2.5, 100.0),
        (102.0, 2.5, 102.5),
    ])
    func roundsToLoadablePlates(_ c: (Double, Double, Double)) {
        #expect(ProgressionEngine.roundToPlate(c.0, increment: c.1) == c.2)
    }

    @Test func zeroIncrementLeavesWeightUnchanged() {
        #expect(ProgressionEngine.roundToPlate(187.3, increment: 0) == 187.3)
    }

    // MARK: - e1RM

    @Test func epleyOneRepMax() {
        #expect(ProgressionEngine.estimatedOneRepMax(weight: 225, reps: 1) == 225)
        let five = ProgressionEngine.estimatedOneRepMax(weight: 225, reps: 5)
        #expect(abs(five - 262.5) < 0.01, "got \(five)")
    }

    @Test func zeroRepsHasNoOneRepMax() {
        #expect(ProgressionEngine.estimatedOneRepMax(weight: 225, reps: 0) == 0)
    }

    // MARK: - Volume

    @Test func volumeExcludesWarmups() {
        let s = session(1, [(185, 10), (185, 8)], warmups: [(45, 10)])
        let v = ProgressionEngine.volume(exerciseID: "bench-press", in: s)
        #expect(v == 185 * 10 + 185 * 8)
    }

    // MARK: - Display

    @Test func displayLineIsShortEnoughForAWatch() {
        let h = [session(2, [(185, 10), (185, 10)]), session(9, [(185, 10), (185, 10)])]
        let s = ProgressionEngine.suggest(exercise: bench, history: h)
        #expect(s.displayLine.count <= 20, "too long: \(s.displayLine)")
        #expect(s.displayLine.contains("190"))
    }

    @Test func everySuggestionCarriesARationale() {
        let cases: [[SessionRecord]] = [
            [],
            [session(2, [(185, 7)])],
            [session(2, [(185, 10)]), session(9, [(185, 10)])],
            [session(2, [(225, 4)]), session(9, [(225, 4)])],
        ]
        for h in cases {
            let s = ProgressionEngine.suggest(exercise: bench, history: h)
            #expect(!s.rationale.isEmpty, "\(s.action) had no rationale")
        }
    }
}

@Suite("Tempo Coach")
struct TempoCoachTests {

    private func rep(_ start: Double, concentric: Double, eccentric: Double) -> DetectedRep {
        DetectedRep(startTime: start,
                    endTime: start + concentric + eccentric,
                    peakTime: start + concentric,
                    amplitude: 1.0)
    }

    private func steadyReps(_ n: Int, concentric: Double = 1.0, eccentric: Double = 2.0) -> [DetectedRep] {
        var out: [DetectedRep] = []
        var t = 0.0
        for _ in 0..<n {
            out.append(rep(t, concentric: concentric, eccentric: eccentric))
            t += concentric + eccentric
        }
        return out
    }

    @Test func noCueBeforeBaselineEstablished() {
        #expect(TempoCoach.evaluate(reps: steadyReps(1), lastCueRepIndex: nil) == nil)
        #expect(TempoCoach.evaluate(reps: steadyReps(2), lastCueRepIndex: nil) == nil)
    }

    @Test func steadySetProducesNoCue() {
        #expect(TempoCoach.evaluate(reps: steadyReps(6), lastCueRepIndex: nil) == nil)
    }

    @Test func fastEccentricTriggersSlowTheLowering() {
        var reps = steadyReps(3)
        reps.append(rep(9.0, concentric: 1.0, eccentric: 0.5))   // dropped it
        let cue = TempoCoach.evaluate(reps: reps, lastCueRepIndex: nil)
        #expect(cue?.kind == .slowEccentric)
    }

    @Test func slowingRepsTriggerNearFailure() {
        var reps = steadyReps(3, concentric: 1.0, eccentric: 2.0)  // 3s baseline
        reps.append(rep(9.0, concentric: 3.5, eccentric: 2.5))      // 6s — grinding
        let cue = TempoCoach.evaluate(reps: reps, lastCueRepIndex: nil)
        #expect(cue?.kind == .nearFailure)
    }

    @Test func cuesAreRateLimited() {
        var reps = steadyReps(3)
        reps.append(rep(9.0, concentric: 1.0, eccentric: 0.5))
        // A cue was just given on the previous rep.
        #expect(TempoCoach.evaluate(reps: reps, lastCueRepIndex: reps.count - 1) == nil)
    }

    @Test func cuesAreShortEnoughToReadMidSet() {
        let all: [CoachingCue] = [.slowTheLowering, .pauseAtBottom, .nearFailure, .stayTight]
        for cue in all {
            #expect(cue.text.split(separator: " ").count <= 4, "too wordy: \(cue.text)")
        }
    }

    @Test func summaryFlagsFastEccentric() {
        let result = RepDetectionResult(
            reps: steadyReps(5, concentric: 1.0, eccentric: 0.8),
            confidence: 0.9, setEndTime: nil)
        let summary = TempoCoach.summary(for: result)
        #expect(summary?.contains("aim for") == true, "got \(summary ?? "nil")")
    }

    @Test func summaryPraisesControlledEccentric() {
        let result = RepDetectionResult(
            reps: steadyReps(5, concentric: 1.0, eccentric: 2.5),
            confidence: 0.9, setEndTime: nil)
        #expect(TempoCoach.summary(for: result)?.contains("Good control") == true)
    }

    @Test func noSummaryForTrivialSets() {
        let result = RepDetectionResult(reps: steadyReps(2), confidence: 0.5, setEndTime: nil)
        #expect(TempoCoach.summary(for: result) == nil)
    }
}
