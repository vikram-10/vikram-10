import Foundation

/// Models frequently wrap JSON in markdown fences or add a sentence of prose
/// around it despite instructions not to. Decoding the raw text then fails
/// silently and the user just sees nothing. This pulls the JSON value out.
enum BedrockJSON {

    /// Returns the substring most likely to be the JSON payload.
    /// Falls back to the trimmed input if no object/array is found.
    static func extract(from raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)

        // Strip ```json ... ``` or ``` ... ``` fences.
        let defenced: String
        if trimmed.hasPrefix("```") {
            var body = trimmed.dropFirst(3)
            if let nl = body.firstIndex(of: "\n") {
                let firstLine = body[body.startIndex..<nl]
                // Drop a language tag like "json"
                if firstLine.allSatisfy({ $0.isLetter }) {
                    body = body[body.index(after: nl)...]
                }
            }
            if let fenceEnd = body.range(of: "```", options: .backwards) {
                body = body[body.startIndex..<fenceEnd.lowerBound]
            }
            defenced = String(body).trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            defenced = trimmed
        }

        if defenced.hasPrefix("{") || defenced.hasPrefix("[") {
            return defenced
        }

        // Prose around the payload: take the outermost balanced {...} or [...].
        if let span = outermostJSONSpan(in: defenced) {
            return String(defenced[span])
        }
        return defenced
    }

    private static func outermostJSONSpan(in s: String) -> Range<String.Index>? {
        let openers: Set<Character> = ["{", "["]
        guard let start = s.firstIndex(where: { openers.contains($0) }) else { return nil }
        let opener = s[start]
        let closer: Character = opener == "{" ? "}" : "]"

        var depth = 0
        var inString = false
        var escaped = false
        var i = start
        while i < s.endIndex {
            let c = s[i]
            if escaped {
                escaped = false
            } else if c == "\\" && inString {
                escaped = true
            } else if c == "\"" {
                inString.toggle()
            } else if !inString {
                if c == opener { depth += 1 }
                else if c == closer {
                    depth -= 1
                    if depth == 0 { return start..<s.index(after: i) }
                }
            }
            i = s.index(after: i)
        }
        return nil
    }
}
