import Foundation

/// Turns a free-text description of a machine or movement — "the one where I
/// sit and pull handles down to my chest" — into ranked exercise IDs.
///
/// The parser escalates here when `ExerciseLibrary.match` falls below its
/// threshold, so a guesser only ever sees phrases that fuzzy matching already
/// failed on. Implementations live in the app targets (on-device
/// FoundationModels on iPhone, Anthropic API as the opt-in cloud fallback);
/// everything they need that can be tested without Apple frameworks lives
/// here: the candidate prefilter, the prompt, and the response contract.
///
/// Contract: the returned IDs are a subset of `candidates`, best guess first,
/// and an empty array means "no opinion" rather than an error.
public protocol ExerciseGuesser: Sendable {
    func guess(_ text: String, candidates: [ExerciseDef]) async throws -> [String]
}

public extension ExerciseGuesser {

    /// Convenience: prefilter the library, guess, then resolve back to
    /// definitions, dropping any ID the model invented.
    func guess(
        _ text: String,
        library: ExerciseLibrary,
        limit: Int = 3
    ) async throws -> [ExerciseDef] {
        let candidates = library.candidates(for: text)
        guard !candidates.isEmpty else { return [] }
        let ids = try await guess(text, candidates: candidates)
        let allowed = Set(candidates.map(\.id))
        return ids
            .filter(allowed.contains)
            .compactMap(library.exercise(id:))
            .prefix(limit)
            .reduce(into: [ExerciseDef]()) { acc, def in
                if !acc.contains(where: { $0.id == def.id }) { acc.append(def) }
            }
    }
}

/// A guesser that always declines. Used when the user has AI turned off, so
/// callers need no optional-guesser branch.
public struct NoGuesser: ExerciseGuesser {
    public init() {}
    public func guess(_ text: String, candidates: [ExerciseDef]) async throws -> [String] { [] }
}
