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

    public var isComplete: Bool { exerciseID != nil && weight != nil && reps != nil }

    public init(
        exerciseID: String? = nil,
        exerciseName: String,
        weight: Double? = nil,
        unit: Units? = nil,
        reps: Int? = nil,
        isWarmup: Bool = false,
        transcript: String
    ) {
        self.exerciseID = exerciseID
        self.exerciseName = exerciseName
        self.weight = weight
        self.unit = unit
        self.reps = reps
        self.isWarmup = isWarmup
        self.transcript = transcript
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

    public static func parse(_ raw: String, library: [ExerciseDef] = ExerciseDef.seed) -> SetCommand? {
        let transcript = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !transcript.isEmpty else { return nil }

        var text = transcript.lowercased()
        text = text.replacingOccurrences(of: "-", with: " ")
        text = text.replacingOccurrences(of: ",", with: "")

        // Siri punctuates: "Deadlift 225 for 5." and "bench 185 for 8!".
        // Trailing punctuation must come off each token or "8!" stops being a
        // number and "five." stops being a word-number. A decimal point
        // between digits ("22.5") has to survive, so this only trims the ends.
        text = text
            .split(separator: " ")
            .map { token -> Substring in
                var t = token
                while let last = t.last, ".!?;:".contains(last) { t = t.dropLast() }
                while let first = t.first, ".!?;:".contains(first) { t = t.dropFirst() }
                return t
            }
            .filter { !$0.isEmpty }
            .joined(separator: " ")

        // Warmup flag
        var isWarmup = false
        for marker in ["warmup", "warm up", "warm-up"] {
            if text.contains(marker) {
                isWarmup = true
                text = text.replacingOccurrences(of: marker, with: " ")
            }
        }

        // Unit, if stated
        var unit: Units? = nil
        for (needles, u) in [(["kilos", "kilogram", "kilograms", "kilo", "kg", "kgs"], Units.kg),
                             (["pounds", "pound", "lbs", "lb"], Units.lb)] {
            for n in needles where containsWord(text, n) {
                unit = u
                text = removeWord(text, n)
                break
            }
            if unit != nil { break }
        }

        // Normalise separators people say between weight and reps
        for sep in [" for ", " by ", " times ", " x ", " × "] {
            text = text.replacingOccurrences(of: sep, with: " @ ")
        }
        text = text.replacingOccurrences(of: " reps", with: " ")
        text = text.replacingOccurrences(of: " rep", with: " ")

        // Exercise match: longest alias/name wins so "romanian deadlift"
        // beats "deadlift".
        let match = bestExerciseMatch(in: text, library: library)
        var remainder = text
        if let m = match {
            remainder = removePhrase(remainder, m.matchedPhrase)
        }

        let numbers = extractNumbers(from: remainder)

        var weight: Double? = nil
        var reps: Int? = nil
        if numbers.count >= 2 {
            weight = numbers[0]
            reps = Int(numbers[1])
        } else if numbers.count == 1 {
            // A lone number after a bodyweight movement reads as reps.
            if let def = match?.def, def.equipment == "bodyweight" {
                reps = Int(numbers[0])
            } else {
                weight = numbers[0]
            }
        }

        guard match != nil || weight != nil || reps != nil else { return nil }

        return SetCommand(
            exerciseID: match?.def.id,
            exerciseName: match?.def.name ?? "",
            weight: weight,
            unit: unit,
            reps: reps,
            isWarmup: isWarmup,
            transcript: transcript
        )
    }

    // MARK: - Exercise matching

    private struct Match { let def: ExerciseDef; let matchedPhrase: String }

    private static func bestExerciseMatch(in text: String, library: [ExerciseDef]) -> Match? {
        var best: Match? = nil
        for def in library {
            let phrases = ([def.name] + def.aliases).map {
                $0.lowercased().replacingOccurrences(of: "-", with: " ")
            }
            for phrase in phrases {
                guard containsPhrase(text, phrase) else { continue }
                if best == nil || phrase.count > best!.matchedPhrase.count {
                    best = Match(def: def, matchedPhrase: phrase)
                }
            }
        }
        return best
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
            } else if let d = Double(token) {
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

    // MARK: - Word helpers (avoid matching inside other words)

    private static func containsWord(_ text: String, _ word: String) -> Bool {
        text.split(separator: " ").contains { $0 == Substring(word) }
    }

    private static func removeWord(_ text: String, _ word: String) -> String {
        text.split(separator: " ").filter { $0 != Substring(word) }.joined(separator: " ")
    }

    private static func containsPhrase(_ text: String, _ phrase: String) -> Bool {
        let padded = " \(text) "
        return padded.contains(" \(phrase) ")
    }

    private static func removePhrase(_ text: String, _ phrase: String) -> String {
        let padded = " \(text) "
        return padded.replacingOccurrences(of: " \(phrase) ", with: " ")
            .trimmingCharacters(in: .whitespaces)
    }
}
