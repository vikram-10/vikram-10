import Foundation

/// Everything the user can say mid-workout (BRIEF.md "Voice input",
/// PLAN.md §4). `SetCommandParser` handles the set announcement itself;
/// this wraps it so one entry point covers the whole vocabulary.
public enum VoiceCommand: Equatable, Sendable {
    /// "deadlift 225 for 5"
    case setAnnounce(SetCommand)
    /// "no, 8" / "make it 8" — fix the rep count the detector just proposed.
    case correctReps(Int)
    /// "same again" — repeat the last set's exercise, weight and reps.
    case sameAgain
    /// "add 5" (+5) / "drop 10" (−10), in the current unit.
    case adjust(Double)
    case undo
    /// "next" — cycle to the next guess, or the next exercise in a routine.
    case next
    /// "yes" / "confirm" / "got it"
    case confirm
    /// "rest two minutes"
    case rest(TimeInterval)
    /// "start push day" — the spoken name, resolved against saved routines by
    /// the caller, which is the only side that knows them.
    case startRoutine(String)
    /// "start workout", with no routine named.
    case startWorkout
    case finish
    /// "what weight today"
    case queryWeight
}

public enum VoiceCommandParser {

    /// Order matters: commands are checked before the set parser, because
    /// "add 5" and "rest 2 minutes" both look like a bare weight to it.
    public static func parse(
        _ raw: String,
        library: [ExerciseDef] = ExerciseDef.seed
    ) -> VoiceCommand? {
        parse(raw, phrases: PhraseBook(library: library))
    }

    public static func parse(_ raw: String, phrases: PhraseBook) -> VoiceCommand? {
        let text = normalize(raw)
        guard !text.isEmpty else { return nil }

        if let command = control(text) { return command }
        if let reps = correction(text) { return .correctReps(reps) }
        if let seconds = restDuration(text) { return .rest(seconds) }
        if let delta = adjustment(text) { return .adjust(delta) }
        if let routine = routine(text) { return .startRoutine(routine) }
        guard let set = SetCommandParser.read(raw, phrases: phrases) else { return nil }
        if set.exerciseID != nil || set.weight != nil || set.reps != nil { return .setAnnounce(set) }
        // Nothing but unknown words: a machine description, if there is enough
        // of it to be one rather than a cough.
        let isDescription = set.unresolved.map { $0.split(separator: " ").count >= 2 } ?? false
        return isDescription ? .setAnnounce(set) : nil
    }

    // MARK: - Fixed phrases

    private static let exact: [(phrases: [String], command: VoiceCommand)] = [
        (["same again", "same weight", "again", "one more", "another one", "repeat"], .sameAgain),
        (["undo", "undo that", "delete that", "scratch that", "cancel that", "oops"], .undo),
        (["next", "next one", "next guess", "next exercise", "skip"], .next),
        (["yes", "yeah", "yep", "yup", "correct", "confirm", "got it", "that's right", "thats right", "ok", "okay"], .confirm),
        (["start", "start workout", "start a workout", "start the workout", "start my workout", "begin workout", "let's go", "lets go", "start lifting"], .startWorkout),
        (["finish", "finish workout", "end the workout", "finish the workout", "stop workout", "done", "i'm done", "im done", "end workout", "finished", "that's it", "thats it"], .finish),
        (["what weight", "what weight today", "what should i lift", "what's my weight", "whats my weight", "how much", "what's next", "whats next"], .queryWeight),
    ]

    private static func control(_ text: String) -> VoiceCommand? {
        for (phrases, command) in exact where phrases.contains(text) {
            return command
        }
        return nil
    }

    // MARK: - Patterns

    /// "no, 8" / "make it 8" / "it was 8" / "8 reps" after a proposed count.
    private static func correction(_ text: String) -> Int? {
        let leads = ["no ", "nope ", "make it ", "it was ", "actually ", "change it to ", "correction "]
        guard leads.contains(where: { text.hasPrefix($0) }) else { return nil }
        let numbers = SetCommandParser.extractNumbers(from: text)
        guard let first = numbers.first, first >= 1, first <= 50 else { return nil }
        return Int(first)
    }

    /// "rest two minutes", "rest 90 seconds", "rest 2 min", bare "rest".
    private static func restDuration(_ text: String) -> TimeInterval? {
        guard text == "rest" || text.hasPrefix("rest ") || text.hasPrefix("set a timer")
                || text.hasPrefix("timer ") else { return nil }
        let numbers = SetCommandParser.extractNumbers(from: text)
        guard let value = numbers.first else {
            return text == "rest" ? VoiceCommandParser.defaultRest : nil
        }
        let isMinutes = text.contains("minute") || text.contains(" min")
        let seconds = isMinutes ? value * 60 : value
        guard seconds >= 5, seconds <= 60 * 30 else { return nil }
        return seconds
    }

    /// Caller substitutes its own default when the user just says "rest".
    public static let defaultRest: TimeInterval = 120

    /// "add 5", "plus 10", "go up 5" / "drop 10", "minus 5", "take off 10".
    private static func adjustment(_ text: String) -> Double? {
        let up = ["add ", "plus ", "go up ", "up ", "increase ", "bump "]
        let down = ["drop ", "minus ", "take off ", "go down ", "down ", "reduce ", "lower "]

        let sign: Double
        if up.contains(where: { text.hasPrefix($0) }) {
            sign = 1
        } else if down.contains(where: { text.hasPrefix($0) }) {
            sign = -1
        } else {
            return nil
        }

        let numbers = SetCommandParser.extractNumbers(from: text)
        guard let magnitude = numbers.first, magnitude > 0, magnitude <= 500 else { return nil }
        return sign * magnitude
    }

    /// "start push day", "begin pull day", "start leg day".
    /// Returns the spoken routine name; matching it to a saved routine is the
    /// caller's job, since LiftCore does not know the user's routines.
    private static func routine(_ text: String) -> String? {
        for lead in ["start ", "begin ", "let's do ", "lets do ", "do "] where text.hasPrefix(lead) {
            let name = String(text.dropFirst(lead.count)).trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty else { return nil }
            // "start 225 for 5" is a set, not a routine.
            guard SetCommandParser.extractNumbers(from: name).isEmpty else { return nil }
            guard name != "workout" && name != "a workout" && name != "the workout" else { return nil }
            return name
        }
        return nil
    }

    // MARK: - Text

    static func normalize(_ raw: String) -> String {
        var text = raw.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        text = text.replacingOccurrences(of: ",", with: "")
        // Strip sentence punctuation, but keep a decimal point: 2.5 kg
        // increments are real and "up 2.5" must not become "up 25".
        text = text.replacingOccurrences(
            of: "(?<![0-9])\\.|\\.(?![0-9])",
            with: "",
            options: .regularExpression
        )
        text = text.replacingOccurrences(of: "!", with: "")
        text = text.replacingOccurrences(of: "?", with: "")
        while text.contains("  ") {
            text = text.replacingOccurrences(of: "  ", with: " ")
        }
        return text
    }
}
