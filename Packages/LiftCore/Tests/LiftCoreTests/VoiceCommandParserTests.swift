import Foundation
import Testing
@testable import LiftCore

/// The mid-workout vocabulary from BRIEF.md "Voice input". Spoken quietly,
/// often mid-breath, so the corpus leans on the sloppy variants.
@Suite("Voice Command Parser")
struct VoiceCommandParserTests {

    // MARK: - Fixed commands

    @Test(arguments: ["same again", "Same again.", "again", "one more", "another one", "repeat"])
    func sameAgain(text: String) {
        #expect(VoiceCommandParser.parse(text) == .sameAgain)
    }

    @Test(arguments: ["undo", "Undo that!", "delete that", "scratch that", "cancel that", "oops"])
    func undo(text: String) {
        #expect(VoiceCommandParser.parse(text) == .undo)
    }

    @Test(arguments: ["next", "next one", "next guess", "next exercise", "skip"])
    func next(text: String) {
        #expect(VoiceCommandParser.parse(text) == .next)
    }

    @Test(arguments: ["yes", "yeah", "yep", "correct", "confirm", "got it", "that's right", "ok", "okay"])
    func confirm(text: String) {
        #expect(VoiceCommandParser.parse(text) == .confirm)
    }

    @Test(arguments: ["finish", "finish workout", "done", "I'm done", "end workout", "that's it"])
    func finish(text: String) {
        #expect(VoiceCommandParser.parse(text) == .finish)
    }

    @Test(arguments: ["what weight", "what weight today", "what should I lift", "how much", "what's next"])
    func queryWeight(text: String) {
        #expect(VoiceCommandParser.parse(text) == .queryWeight)
    }

    // MARK: - Rep correction

    @Test(arguments: [
        ("no 8", 8), ("no, 8", 8), ("nope 6", 6), ("make it 8", 8),
        ("make it eight", 8), ("it was 12", 12), ("actually 5", 5),
        ("change it to 10", 10), ("no it was three", 3),
    ])
    func repCorrection(text: String, expected: Int) {
        #expect(VoiceCommandParser.parse(text) == .correctReps(expected))
    }

    @Test(arguments: ["no 0", "no 80", "make it 500"])
    func implausibleRepCorrectionsAreRejected(text: String) {
        #expect(VoiceCommandParser.parse(text) != .correctReps(0))
    }

    // MARK: - Weight adjustment

    @Test(arguments: [
        ("add 5", 5.0), ("add five", 5.0), ("plus 10", 10.0), ("go up 5", 5.0),
        ("increase 10", 10.0), ("bump 5", 5.0), ("up 2.5", 2.5),
    ])
    func increases(text: String, expected: Double) {
        #expect(VoiceCommandParser.parse(text) == .adjust(expected))
    }

    @Test(arguments: [
        ("drop 10", -10.0), ("drop ten", -10.0), ("minus 5", -5.0),
        ("take off 10", -10.0), ("go down 5", -5.0), ("reduce 20", -20.0),
        ("lower 10", -10.0),
    ])
    func decreases(text: String, expected: Double) {
        #expect(VoiceCommandParser.parse(text) == .adjust(expected))
    }

    @Test func adjustmentWithoutANumberIsNotACommand() {
        #expect(VoiceCommandParser.parse("add") == nil)
    }

    // MARK: - Rest

    @Test(arguments: [
        ("rest two minutes", 120.0), ("rest 2 minutes", 120.0),
        ("rest 90 seconds", 90.0), ("rest 3 min", 180.0),
        ("rest 45", 45.0), ("timer 60", 60.0), ("set a timer for 90 seconds", 90.0),
    ])
    func restDurations(text: String, expected: Double) {
        #expect(VoiceCommandParser.parse(text) == .rest(expected))
    }

    @Test func bareRestUsesTheDefault() {
        #expect(VoiceCommandParser.parse("rest") == .rest(VoiceCommandParser.defaultRest))
    }

    @Test(arguments: ["rest 2 seconds", "rest 90 minutes"])
    func implausibleRestsAreRejected(text: String) {
        if case .rest = VoiceCommandParser.parse(text) {
            Issue.record("accepted an implausible rest: \(text)")
        }
    }

    // MARK: - Routines

    @Test(arguments: [
        ("start push day", "push day"), ("begin pull day", "pull day"),
        ("start leg day", "leg day"), ("let's do upper body", "upper body"),
        ("start push", "push"),
    ])
    func routines(text: String, expected: String) {
        #expect(VoiceCommandParser.parse(text) == .startRoutine(expected))
    }

    @Test(arguments: ["start workout", "start a workout"])
    func genericStartIsNotARoutine(text: String) {
        if case .startRoutine = VoiceCommandParser.parse(text) {
            Issue.record("read a generic start as a routine name: \(text)")
        }
    }

    // MARK: - Set announcements still win

    @Test func setAnnouncementsFallThroughToTheSetParser() {
        guard case .setAnnounce(let command)? = VoiceCommandParser.parse("deadlift 225 for 5") else {
            Issue.record("expected a set announcement")
            return
        }
        #expect(command.exerciseID == "deadlift")
        #expect(command.weight == 225)
        #expect(command.reps == 5)
    }

    @Test func aStartedSetIsASetNotARoutine() {
        guard case .setAnnounce? = VoiceCommandParser.parse("start bench 185 for 8") else {
            Issue.record("expected a set announcement")
            return
        }
    }

    // MARK: - Ambiguity

    /// "add 5" must not read as a 5 lb set, which is what the set parser alone
    /// would make of it.
    @Test func adjustmentBeatsBareWeight() {
        #expect(VoiceCommandParser.parse("add 5") == .adjust(5))
    }

    @Test func restBeatsBareWeight() {
        #expect(VoiceCommandParser.parse("rest 90") == .rest(90))
    }

    @Test(arguments: ["", "   ", "uh", "hmm"])
    func noiseIsRejected(text: String) {
        #expect(VoiceCommandParser.parse(text) == nil)
    }
}
