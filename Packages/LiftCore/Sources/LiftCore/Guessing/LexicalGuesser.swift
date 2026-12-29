import Foundation

/// The offline guesser: no model, no network, always available.
///
/// It re-ranks the library's lexical candidates using the vocabulary people
/// actually use when they describe a machine they don't know the name of —
/// posture ("sit", "lying"), the implement ("handles", "cable", "machine") and
/// the direction of travel ("pull down", "press up") — because those words map
/// onto equipment and muscle fields even when no exercise name is spoken.
///
/// It is deliberately conservative: when nothing in the description matches, it
/// returns the prefilter's own order rather than inventing a ranking.
public struct LexicalGuesser: ExerciseGuesser {

    public init() {}

    /// Description word → the equipment/muscle terms it hints at.
    private static let hints: [String: [String]] = [
        "sit": ["machine", "cable"],
        "sitting": ["machine", "cable"],
        "seated": ["machine", "cable"],
        "lying": ["bench", "machine"],
        "lie": ["bench", "machine"],
        "bench": ["bench", "barbell", "dumbbell"],
        "handle": ["cable", "machine"],
        "handles": ["cable", "machine"],
        "bar": ["barbell"],
        "barbell": ["barbell"],
        "dumbbell": ["dumbbell"],
        "dumbbells": ["dumbbell"],
        "cable": ["cable"],
        "machine": ["machine"],
        "rope": ["cable"],
        "pulley": ["cable"],
        "bodyweight": ["body only"],
        "down": ["lats", "back"],
        "overhead": ["shoulders"],
        "chest": ["chest"],
        "back": ["back", "lats"],
        "legs": ["quadriceps", "hamstrings"],
        "leg": ["quadriceps", "hamstrings"],
        "arms": ["biceps", "triceps"],
        "shoulder": ["shoulders"],
        "shoulders": ["shoulders"],
        "calf": ["calves"],
        "calves": ["calves"],
        "glute": ["glutes"],
        "glutes": ["glutes"],
        "abs": ["abdominals"],
        "core": ["abdominals"],
    ]

    public func guess(_ text: String, candidates: [ExerciseDef]) async throws -> [String] {
        guard !candidates.isEmpty else { return [] }

        let words = Set(ExerciseLibrary.normalize(text).split(separator: " ").map(String.init))
        let wanted = Set(words.flatMap { Self.hints[$0] ?? [] })
        // A recognised movement beats any amount of word overlap.
        let hinted = MovementHints.ids(for: text)
        guard !wanted.isEmpty || !hinted.isEmpty else { return candidates.map(\.id) }

        // Stable sort: a candidate only moves ahead of another on a strictly
        // better hint score, so the prefilter's ranking breaks every tie.
        let scored = candidates.enumerated().map { position, def -> (id: String, score: Int, position: Int) in
            let haystack = ([def.equipment] + def.primaryMuscles).map { ExerciseLibrary.normalize($0) }
            let score = wanted.reduce(0) { total, term in
                total + (haystack.contains { $0.contains(term) } ? 1 : 0)
            }
            let movement = hinted.firstIndex(of: def.id).map { 100 - $0 } ?? 0
            return (def.id, score + movement, position)
        }

        return scored
            .sorted { $0.score != $1.score ? $0.score > $1.score : $0.position < $1.position }
            .map(\.id)
    }
}
