import Foundation

/// The prompt and response contract shared by every `ExerciseGuesser`.
///
/// Kept here, and pure, so the wording and the parsing are unit-tested once
/// instead of twice in two app targets against two different backends.
public enum GuessPrompt {

    /// Privacy: only the user's own words and the candidate names ever go to a
    /// cloud model — never weights, reps, heart rate or any other health data.
    public static let system = """
        You identify strength-training exercises from a user's description.
        You are given a numbered list of candidate exercises. Reply with a JSON \
        array of up to 3 candidate ids, best match first, and nothing else. \
        Use only ids from the list. If none of them fit, reply with [].
        """

    public static func user(description: String, candidates: [ExerciseDef]) -> String {
        let list = candidates
            .map { "- \($0.id): \($0.name) (\($0.equipment), \($0.primaryMuscles.joined(separator: "/")))" }
            .joined(separator: "\n")
        return """
            Description: "\(description)"

            Candidates:
            \(list)
            """
    }

    /// Pulls exercise IDs out of a model reply, tolerating markdown fences and
    /// prose around the payload, which models add despite instructions.
    ///
    /// Returns IDs in reply order. Filtering to the candidate set is the
    /// caller's job (see `ExerciseGuesser.guess(_:library:limit:)`), so this
    /// stays a pure string→IDs function.
    public static func parseIDs(_ raw: String) -> [String] {
        let payload = extractJSON(from: raw)
        guard let data = payload.data(using: .utf8) else { return [] }

        if let ids = try? JSONDecoder().decode([String].self, from: data) {
            return ids.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        }
        // Some models answer [{"id": "..."}] despite the instruction.
        if let objects = try? JSONDecoder().decode([[String: String]].self, from: data) {
            return objects.compactMap { $0["id"] }.filter { !$0.isEmpty }
        }
        return []
    }

    /// Returns the substring most likely to be the JSON payload, or the
    /// trimmed input when there is no array or object in it.
    static func extractJSON(from raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)

        if text.hasPrefix("```") {
            var body = text.dropFirst(3)
            if let newline = body.firstIndex(of: "\n") {
                let tag = body[body.startIndex..<newline]
                if !tag.isEmpty, tag.allSatisfy({ $0.isLetter }) {
                    body = body[body.index(after: newline)...]
                }
            }
            if let fence = body.range(of: "```", options: .backwards) {
                body = body[body.startIndex..<fence.lowerBound]
            }
            text = String(body).trimmingCharacters(in: .whitespacesAndNewlines)
        }

        if text.hasPrefix("[") || text.hasPrefix("{") { return text }
        if let span = outermostJSONSpan(in: text) { return String(text[span]) }
        return text
    }

    private static func outermostJSONSpan(in s: String) -> Range<String.Index>? {
        let openers: Set<Character> = ["[", "{"]
        guard let start = s.firstIndex(where: { openers.contains($0) }) else { return nil }
        let opener = s[start]
        let closer: Character = opener == "[" ? "]" : "}"

        var depth = 0
        var inString = false
        var escaped = false
        var index = start

        while index < s.endIndex {
            let c = s[index]
            if escaped {
                escaped = false
            } else if c == "\\" && inString {
                escaped = true
            } else if c == "\"" {
                inString.toggle()
            } else if !inString {
                if c == opener {
                    depth += 1
                } else if c == closer {
                    depth -= 1
                    if depth == 0 { return start..<s.index(after: index) }
                }
            }
            index = s.index(after: index)
        }
        return nil
    }
}
