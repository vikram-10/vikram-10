import Foundation

/// The bundled read-only exercise catalogue (~876 entries).
///
/// Kept out of SwiftData deliberately: it never changes per user, so syncing
/// it through CloudKit would be pure overhead.
public struct ExerciseLibrary: Sendable {
    public let all: [ExerciseDef]
    private let byID: [String: ExerciseDef]
    /// Normalised phrase -> exercise id. Includes names and every alias.
    private let phraseIndex: [String: String]

    public init(exercises: [ExerciseDef]) {
        self.all = exercises
        self.byID = Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })

        var index: [String: String] = [:]
        for def in exercises {
            for phrase in [def.name] + def.aliases {
                let key = ExerciseLibrary.normalize(phrase)
                guard !key.isEmpty else { continue }
                // Shorter canonical names win ties, so "squat" resolves to
                // "Barbell Squat" rather than "Single Leg Squat To Bench".
                if let existing = index[key], existing.count <= def.id.count { continue }
                index[key] = def.id
            }
        }
        self.phraseIndex = index
    }

    /// Loads `exercises.json` from a bundle, falling back to the seed list.
    public static func load(from url: URL?) -> ExerciseLibrary {
        guard let url,
              let data = try? Data(contentsOf: url),
              let defs = try? JSONDecoder().decode([ExerciseDef].self, from: data),
              !defs.isEmpty
        else {
            return ExerciseLibrary(exercises: ExerciseDef.seed)
        }
        return ExerciseLibrary(exercises: defs)
    }

    public static let seedOnly = ExerciseLibrary(exercises: ExerciseDef.seed)

    // MARK: - Lookup

    public func exercise(id: String) -> ExerciseDef? { byID[id] }

    /// Exact match on a name or alias.
    public func exact(_ phrase: String) -> ExerciseDef? {
        phraseIndex[Self.normalize(phrase)].flatMap { byID[$0] }
    }

    /// Best match for a spoken phrase, with a confidence score in 0...1.
    /// Returns nil below `threshold` so callers can escalate to the
    /// machine guesser rather than logging a wrong exercise.
    public func match(_ phrase: String, threshold: Double = 0.72) -> (def: ExerciseDef, score: Double)? {
        let q = Self.normalize(phrase)
        guard !q.isEmpty else { return nil }

        if let exact = phraseIndex[q].flatMap({ byID[$0] }) {
            return 1.0 >= threshold ? (exact, 1.0) : nil
        }

        var best: (ExerciseDef, Double)? = nil
        for def in all {
            for candidate in [def.name] + def.aliases {
                let score = Self.similarity(q, Self.normalize(candidate))
                if score > (best?.1 ?? 0) { best = (def, score) }
            }
        }
        guard let (def, score) = best, score >= threshold else { return nil }
        return (def, score)
    }

    /// Lexical prefilter: narrows the catalogue to plausible candidates before
    /// handing off to an on-device or cloud model (PLAN.md M6).
    public func candidates(for phrase: String, limit: Int = 30) -> [ExerciseDef] {
        let q = Self.normalize(phrase)
        let tokens = Set(q.split(separator: " ").map(String.init))
        guard !tokens.isEmpty else { return Array(all.prefix(limit)) }

        let scored = all.map { def -> (ExerciseDef, Double) in
            let hay = Self.normalize(([def.name] + def.aliases + def.primaryMuscles + [def.equipment]).joined(separator: " "))
            let hayTokens = Set(hay.split(separator: " ").map(String.init))
            let overlap = Double(tokens.intersection(hayTokens).count)
            let best = Self.similarity(q, Self.normalize(def.name))
            return (def, overlap * 2 + best)
        }
        let hinted = MovementHints.ids(for: phrase).compactMap { byID[$0] }
        let hintedIDs = Set(hinted.map(\.id))
        let ranked = scored
            .filter { $0.1 > 0 && !hintedIDs.contains($0.0.id) }
            .sorted { $0.1 > $1.1 }
            .map(\.0)
        return Array((hinted + ranked).prefix(limit))
    }

    public func search(_ query: String) -> [ExerciseDef] {
        let q = Self.normalize(query)
        guard !q.isEmpty else { return all }
        return all.filter { def in
            Self.normalize(def.name).contains(q)
                || def.aliases.contains { Self.normalize($0).contains(q) }
                || def.primaryMuscles.contains { Self.normalize($0).contains(q) }
        }
    }

    // MARK: - Text utilities

    public static func normalize(_ s: String) -> String {
        let lowered = s.lowercased()
        let cleaned = lowered.map { ch -> Character in
            if ch.isLetter || ch.isNumber { return ch }
            return " "
        }
        return String(cleaned)
            .split(separator: " ")
            .joined(separator: " ")
    }

    /// Token-set similarity blended with Jaro-Winkler, per PLAN.md.
    /// Token-set alone misses typos; Jaro-Winkler alone misses word order.
    ///
    /// Dictation routinely drops or inserts spaces ("benchpress", "dead lift"),
    /// which destroys token overlap, so we also compare the space-stripped
    /// forms and keep whichever reading is stronger.
    static func similarity(_ a: String, _ b: String) -> Double {
        guard !a.isEmpty, !b.isEmpty else { return 0 }
        if a == b { return 1 }

        let ta = Set(a.split(separator: " "))
        let tb = Set(b.split(separator: " "))
        let tokenScore: Double
        if ta.isEmpty || tb.isEmpty {
            tokenScore = 0
        } else {
            tokenScore = Double(ta.intersection(tb).count) / Double(ta.union(tb).count)
        }
        let spaced = 0.6 * tokenScore + 0.4 * jaroWinkler(a, b)

        let da = a.replacingOccurrences(of: " ", with: "")
        let db = b.replacingOccurrences(of: " ", with: "")
        guard da != a || db != b else { return spaced }
        let collapsed = da == db ? 1.0 : jaroWinkler(da, db)

        return Swift.max(spaced, collapsed)
    }

    static func jaroWinkler(_ s1: String, _ s2: String) -> Double {
        let a = Array(s1), b = Array(s2)
        if a.isEmpty || b.isEmpty { return 0 }
        if a == b { return 1 }

        let window = max(a.count, b.count) / 2 - 1
        guard window >= 0 else { return a == b ? 1 : 0 }

        var aMatched = [Bool](repeating: false, count: a.count)
        var bMatched = [Bool](repeating: false, count: b.count)
        var matches = 0

        for i in 0..<a.count {
            let lo = max(0, i - window)
            let hi = min(i + window + 1, b.count)
            guard lo < hi else { continue }
            for j in lo..<hi where !bMatched[j] && a[i] == b[j] {
                aMatched[i] = true
                bMatched[j] = true
                matches += 1
                break
            }
        }
        guard matches > 0 else { return 0 }

        var transpositions = 0
        var k = 0
        for i in 0..<a.count where aMatched[i] {
            while !bMatched[k] { k += 1 }
            if a[i] != b[k] { transpositions += 1 }
            k += 1
        }

        let m = Double(matches)
        let jaro = (m / Double(a.count) + m / Double(b.count)
                    + (m - Double(transpositions) / 2) / m) / 3

        // Winkler bonus for a shared prefix, capped at 4 characters.
        var prefix = 0
        for i in 0..<min(4, min(a.count, b.count)) {
            if a[i] == b[i] { prefix += 1 } else { break }
        }
        return jaro + Double(prefix) * 0.1 * (1 - jaro)
    }
}
