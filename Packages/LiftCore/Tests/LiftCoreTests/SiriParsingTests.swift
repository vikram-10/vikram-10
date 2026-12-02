import Testing
@testable import LiftCore

/// Siri dictation differs from the on-watch keyboard: it capitalises, adds
/// trailing punctuation, and often spells numbers out. The parser has to
/// survive all of it or the Siri path silently fails.
@Suite("Siri Dictation Shapes")
struct SiriParsingTests {

    @Test(arguments: [
        "Deadlift 225 for 5.",
        "Bench press 185 for 8!",
        "Squat, 315, for 3",
        "deadlift two twenty five for five.",
    ])
    func survivesDictationFormatting(_ text: String) {
        let cmd = SetCommandParser.parse(text)
        #expect(cmd != nil, "failed to parse: \(text)")
        #expect(cmd?.exerciseID != nil, "no exercise in: \(text)")
        #expect(cmd?.reps != nil, "no reps in: \(text)")
    }

    @Test func trailingPunctuationDoesNotCorruptReps() {
        #expect(SetCommandParser.parse("Deadlift 225 for 5.")?.reps == 5)
    }

    @Test func incompleteDictationStillIdentifiesExercise() {
        let cmd = SetCommandParser.parse("Deadlift")
        #expect(cmd?.exerciseID == "deadlift")
        #expect(cmd?.isComplete == false)
    }

    @Test func nonSetSpeechIsRejected() {
        #expect(SetCommandParser.parse("what's the weather") == nil)
    }
}
