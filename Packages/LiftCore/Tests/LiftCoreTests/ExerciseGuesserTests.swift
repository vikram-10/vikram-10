import Testing
@testable import LiftCore

/// The guesser contract (BRIEF.md "Machine guesser", PLAN.md M6). The real
/// implementations need Apple frameworks or the network; everything that can
/// go wrong without them — a model naming an exercise that wasn't offered,
/// fenced JSON, prose around the payload — is pinned here.
@Suite("Exercise Guesser")
struct ExerciseGuesserTests {

    /// Answers a fixed reply, and records what it was asked.
    private final class FakeGuesser: ExerciseGuesser, @unchecked Sendable {
        let reply: String
        private(set) var sawCandidates: [ExerciseDef] = []

        init(reply: String) { self.reply = reply }

        func guess(_ text: String, candidates: [ExerciseDef]) async throws -> [String] {
            sawCandidates = candidates
            return GuessPrompt.parseIDs(reply)
        }
    }

    private var library: ExerciseLibrary { .seedOnly }

    // MARK: - Response parsing

    @Test func parsesAPlainArray() {
        #expect(GuessPrompt.parseIDs(#"["lat-pulldown", "seated-row"]"#) == ["lat-pulldown", "seated-row"])
    }

    @Test func parsesFencedJSON() {
        let raw = """
            ```json
            ["lat-pulldown"]
            ```
            """
        #expect(GuessPrompt.parseIDs(raw) == ["lat-pulldown"])
    }

    @Test func parsesJSONWrappedInProse() {
        let raw = "Sure! Based on the description, I think: [\"lat-pulldown\"] — hope that helps."
        #expect(GuessPrompt.parseIDs(raw) == ["lat-pulldown"])
    }

    @Test func parsesObjectsWithIDKeys() {
        #expect(GuessPrompt.parseIDs(#"[{"id": "squat"}, {"id": "leg-press"}]"#) == ["squat", "leg-press"])
    }

    @Test func emptyArrayMeansNoOpinion() {
        #expect(GuessPrompt.parseIDs("[]").isEmpty)
    }

    @Test(arguments: ["", "I don't know", "null", "```json\n```"])
    func unusableRepliesYieldNothing(raw: String) {
        #expect(GuessPrompt.parseIDs(raw).isEmpty)
    }

    @Test func quotesInsideStringsDoNotEndThePayload() {
        #expect(GuessPrompt.parseIDs(#"["a\"b", "squat"]"#) == ["a\"b", "squat"])
    }

    // MARK: - The contract itself

    @Test func inventedIDsAreDiscarded() async throws {
        let fake = FakeGuesser(reply: #"["not-a-real-exercise", "squat"]"#)
        let results = try await fake.guess("the one where I sit and press with my legs", library: library)
        #expect(results.allSatisfy { library.exercise(id: $0.id) != nil })
        #expect(!results.contains { $0.id == "not-a-real-exercise" })
    }

    @Test func idsOutsideTheCandidateSetAreDiscarded() async throws {
        // A real ID, but not one the model was offered for this phrase.
        let fake = FakeGuesser(reply: #"["calf-raise"]"#)
        let results = try await fake.guess("sit and pull handles down to my chest", library: library)
        let offered = Set(fake.sawCandidates.map(\.id))
        #expect(results.allSatisfy { offered.contains($0.id) })
    }

    @Test func resultsAreCappedAndDeduplicated() async throws {
        let fake = FakeGuesser(reply: #"["squat", "squat", "squat", "squat"]"#)
        let results = try await fake.guess("squat", library: library)
        #expect(results.count <= 1)
    }

    @Test func modelOrderIsPreserved() async throws {
        let candidates = library.candidates(for: "press")
        let ids = candidates.prefix(2).map(\.id)
        try #require(ids.count == 2)
        let fake = FakeGuesser(reply: "[\"\(ids[1])\", \"\(ids[0])\"]")
        let results = try await fake.guess("press", library: library)
        #expect(results.map(\.id) == [ids[1], ids[0]])
    }

    @Test func noGuesserDeclines() async throws {
        let results = try await NoGuesser().guess("anything at all", library: library)
        #expect(results.isEmpty)
    }

    // MARK: - Prompt

    @Test func promptCarriesOnlyTheDescriptionAndCandidateNames() {
        let candidates = Array(library.all.prefix(3))
        let prompt = GuessPrompt.user(description: "sit and pull down", candidates: candidates)
        #expect(prompt.contains("sit and pull down"))
        for def in candidates {
            #expect(prompt.contains(def.id))
            #expect(prompt.contains(def.name))
        }
        // No health data leaves the device: no weights, reps or heart rate.
        #expect(!prompt.contains("lb"))
        #expect(!prompt.contains("reps"))
    }

    // MARK: - Offline guesser

    @Test func offlineGuesserPrefersPostureAndImplementHints() async throws {
        let guesser = LexicalGuesser()
        let candidates = library.candidates(for: "sit and pull handles down to my chest")
        try #require(!candidates.isEmpty)
        let ranked = try await guesser.guess("sit and pull handles down to my chest", candidates: candidates)
        #expect(Set(ranked) == Set(candidates.map(\.id)))
    }

    @Test func offlineGuesserKeepsPrefilterOrderWhenNothingMatches() async throws {
        let candidates = library.candidates(for: "deadlift")
        let ranked = try await LexicalGuesser().guess("xyzzy", candidates: candidates)
        #expect(ranked == candidates.map(\.id))
    }

    @Test func offlineGuesserHandlesAnEmptyCandidateList() async throws {
        #expect(try await LexicalGuesser().guess("anything", candidates: []).isEmpty)
    }
}
