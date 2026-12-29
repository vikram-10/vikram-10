import Foundation

/// A spoken set, parsed out of free dictation like "deadlift 225 for 5".
public struct SetCommand: Equatable, Sendable {
    public var exerciseID: String?
    public var exerciseName: String
    public var weight: Double?
    public var unit: Units?
    public var reps: Int?
    public var isWarmup: Bool
    /// Raw text we parsed, kept for display and for learning aliases later.
    public var transcript: String
    /// Set when words were spoken that name no known exercise, so the caller
    /// can hand them to the machine guesser instead of dropping them.
    public var unresolved: String?

    public var isComplete: Bool { exerciseID != nil && weight != nil && reps != nil }

    public init(
        exerciseID: String? = nil,
        exerciseName: String,
        weight: Double? = nil,
        unit: Units? = nil,
        reps: Int? = nil,
        isWarmup: Bool = false,
        transcript: String,
        unresolved: String? = nil
    ) {
        self.exerciseID = exerciseID
        self.exerciseName = exerciseName
        self.weight = weight
        self.unit = unit
        self.reps = reps
        self.isWarmup = isWarmup
        self.transcript = transcript
        self.unresolved = unresolved
    }
}

/// Turns dictation into a loggable set.
///
/// Handles the way people actually talk in a gym:
///   "deadlift 225 for 5"        "bench 185 by 8"
///   "squat 100 kilos 5 reps"    "overhead press 95 times 6"
///   "warmup bench 135 for 10"   "dl 315 x 3"
///   "two twenty five for five"  (spelled-out numbers)
public enum SetCommandParser {

    /// Convenience for tests and one-off use. The app holds one `PhraseBook`.
    public static func parse(_ raw: String, library: [ExerciseDef] = ExerciseDef.seed) -> SetCommand? {
        parse(raw, phrases: PhraseBook(library: library))
    }

    public static func parse(_ raw: String, phrases: PhraseBook) -> SetCommand? {
        guard let read = read(raw, phrases: phrases) else { return nil }
        guard read.exerciseID != nil || read.weight != nil || read.reps != nil else { return nil }
        return read
    }

    /// Everything that could be understood, including the case where nothing
    /// but an unknown description was spoken.
    static func read(_ raw: String, phrases: PhraseBook) -> SetCommand? {
        let transcript = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !transcript.isEmpty else { return nil }

        var tokens = tokenize(transcript)

        var isWarmup = false
        if let i = tokens.firstIndex(of: "warmup") {
            isWarmup = true
            tokens.remove(at: i)
        } else if let i = tokens.firstIndex(of: "warm"), i + 1 < tokens.count, tokens[i + 1] == "up" {
            isWarmup = true
            tokens.removeSubrange(i...(i + 1))
        }

        var unit: Units?
        if tokens.contains(where: kiloWords.contains) { unit = .kg }
        else if tokens.contains(where: poundWords.contains) { unit = .lb }
        tokens.removeAll { kiloWords.contains($0) || poundWords.contains($0) || $0 == "rep" || $0 == "reps" }

        var def: ExerciseDef?
        if let match = phrases.match(in: tokens) {
            def = match.def
            tokens.removeSubrange(match.range)
        }

        // "bench for 6", "x 8": a separator with no weight before it still
        // says the number after it is reps.
        var loneReps: Int?
        if let i = tokens.firstIndex(where: separators.contains), i + 1 < tokens.count,
           !tokens[..<i].contains(where: { startsWithDigit($0) || wordNumbers[$0] != nil }) {
            let after = extractNumbers(from: tokens[(i + 1)...].joined(separator: " "))
            if after.count == 1, let n = Int(exactly: after[0]), (1...50).contains(n) {
                loneReps = n
                tokens.removeSubrange(i...)
            }
        }

        // Words left over once numbers and filler are gone.
        let words = tokens.filter {
            $0 != "@" && wordNumbers[$0] == nil && !startsWithDigit($0) && !filler.contains($0)
        }
        if def == nil, !words.isEmpty, words.count <= 4, let near = phrases.closest(to: words) {
            def = near
            tokens.removeAll { words.contains($0) }
        }

        var numbers: [Double]
        if def == nil, words.count >= 3 {
            // A description such as "the one where I sit and pull": its number
            // words are grammar, so only digits count.
            numbers = tokens.filter(startsWithDigit).compactMap(Double.init)
        } else {
            numbers = extractNumbers(from: tokens.joined(separator: " "))
        }
        // "two plates" is per side: 225 on a bar, 180 on a sled.
        if let i = tokens.firstIndex(where: { $0 == "plate" }), i > 0,
           let count = numbers.first, count >= 1, count <= 10 {
            let bar = def?.equipment == "barbell"
            numbers[0] = unit == .kg ? count * 40 + (bar ? 20 : 0) : count * 90 + (bar ? 45 : 0)
        }
        // "185 four eight" is dictation hearing "185 for 8".
        if numbers.count == 3, numbers[1] == 4, numbers[2] <= 50 { numbers.remove(at: 1) }

        var weight: Double?
        var reps = loneReps
        if numbers.count >= 2 {
            weight = numbers[0]
            reps = Int(exactly: numbers[1].rounded())
        } else if let only = numbers.first {
            // A lone number after a bodyweight movement reads as reps.
            if def?.equipment == "bodyweight" {
                reps = Int(exactly: only.rounded())
            } else {
                weight = only
            }
        }
        if let r = reps, !(1...200).contains(r) { reps = nil }
        if let w = weight, !(0...2000).contains(w) { weight = nil }

        return SetCommand(
            exerciseID: def?.id,
            exerciseName: def?.name ?? "",
            weight: weight,
            unit: unit,
            reps: reps,
            isWarmup: isWarmup,
            transcript: transcript,
            unresolved: def == nil && !words.isEmpty ? transcript : nil
        )
    }

    // MARK: - Tokens

    private static let kiloWords: Set<String> = ["kilo", "kilos", "kilogram", "kg", "kgs"]
    private static let poundWords: Set<String> = ["pound", "pounds", "lb", "lbs"]
    private static let separators: Set<String> = ["for", "by", "times", "time", "x", "×"]
    private static let filler: Set<String> = [
        "a", "an", "the", "my", "some", "um", "uh", "hmm", "please", "with", "at", "of", "set",
        "start", "starting", "doing", "do", "log", "and", "on", "to", "now", "just", "i", "im", "did",
    ]

    private static func startsWithDigit(_ token: String) -> Bool {
        token.first.map { "0123456789".contains($0) } ?? false
    }

    private static func tokenize(_ raw: String) -> [String] {
        var text = raw.lowercased()
        text = text.replacingOccurrences(of: ",", with: "")
        text = text.replacingOccurrences(of: "×", with: " x ")
        // "225lbs", "225x5", "x8": dictation runs numbers into letters.
        text = text.replacingOccurrences(of: "([0-9])([a-z])", with: "$1 $2", options: .regularExpression)
        text = text.replacingOccurrences(of: "\\bx([0-9])", with: "x $1", options: .regularExpression)
        // Siri punctuates. Keep a decimal point between digits ("22.5").
        text = text.replacingOccurrences(
            of: "(?<![0-9])[.]|[.](?![0-9])", with: " ", options: .regularExpression)

        var out: [String] = []
        for token in PhraseBook.tokens(text) {
            // A separator only divides numbers when one has been spoken.
            let afterNumber = out.last.map { startsWithDigit($0) || wordNumbers[$0] != nil || kiloWords.contains($0) || poundWords.contains($0) } ?? false
            out.append(separators.contains(token) && afterNumber ? "@" : token)
        }
        return out
    }

    // MARK: - Numbers

    private static let wordNumbers: [String: Double] = [
        "zero": 0, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5,
        "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10,
        "eleven": 11, "twelve": 12, "thirteen": 13, "fourteen": 14,
        "fifteen": 15, "sixteen": 16, "seventeen": 17, "eighteen": 18,
        "nineteen": 19, "twenty": 20, "thirty": 30, "forty": 40,
        "fifty": 50, "sixty": 60, "seventy": 70, "eighty": 80,
        "ninety": 90, "hundred": 100,
        "oh": 0, "o": 0,
    ]

    /// Pulls out numbers in order, accepting digits and spoken forms.
    /// "two twenty five" -> 225, "one hundred thirty five" -> 135.
    ///
    /// `@` marks the weight/reps boundary (substituted earlier for "for",
    /// "by", "x"). Spoken digits must not run across it, or
    /// "thirty for twelve" collapses into a single 42.
    static func extractNumbers(from text: String) -> [Double] {
        var results: [Double] = []
        var pending: [Double] = []

        func flushPending() {
            guard !pending.isEmpty else { return }
            results.append(combine(pending))
            pending = []
        }

        // Keep "@" as its own token so it can act as a hard boundary.
        let spaced = text.replacingOccurrences(of: "@", with: " @ ")
        for token in spaced.split(separator: " ").map(String.init) {
            if token == "@" {
                flushPending()
            } else if startsWithDigit(token), let d = Double(token) {
                flushPending()
                results.append(d)
            } else if let w = wordNumbers[token] {
                pending.append(w)
            } else if token == "and" && !pending.isEmpty {
                continue
            } else {
                flushPending()
            }
        }
        flushPending()
        return results
    }

    /// "two twenty five" -> 225; "one hundred thirty five" -> 135;
    /// "thirty five" -> 35; "four oh five" -> 405.
    private static func combine(_ parts: [Double]) -> Double {
        guard parts.count > 1 else { return parts.first ?? 0 }

        // Explicit "hundred" multiplier: "two hundred", "one hundred thirty five".
        if let hIdx = parts.firstIndex(of: 100) {
            let multiplier = hIdx > 0 ? parts[..<hIdx].reduce(0, +) : 1
            let rest = parts[(hIdx + 1)...].reduce(0, +)
            return multiplier * 100 + rest
        }

        // Digit-by-digit: "four oh five" = 405. Only when every part is a
        // single digit, which spoken weights like "two twenty" never are.
        if parts.allSatisfy({ $0 < 10 }) {
            return parts.reduce(0) { $0 * 10 + $1 }
        }

        // Spoken shorthand: "two twenty five" = 2 * 100 + 25.
        if parts[0] < 10, let second = parts.dropFirst().first, second >= 10 {
            let tail = parts.dropFirst().reduce(0, +)
            if tail < 100 { return parts[0] * 100 + tail }
        }

        return parts.reduce(0, +)
    }
}
