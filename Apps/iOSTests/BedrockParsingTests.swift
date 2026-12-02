import Testing
import Foundation
@testable import Overload

/// Bedrock returns free-form text that we parse as JSON. If the model wraps
/// output in markdown fences or adds prose, parsing silently returns nothing
/// and the user sees no suggestions with no error. These tests pin the
/// contract and cover the failure modes.
@Suite("Bedrock Response Parsing")
struct BedrockParsingTests {

    private struct Suggestion: Codable, Equatable {
        let exerciseID: String
        let exerciseName: String
        let weight: Double
        let unit: String
        let repsLow: Int
        let repsHigh: Int
        let rationale: String
    }

    private struct MacroResult: Codable, Equatable {
        let calories: Double
        let proteinG: Double
        let carbsG: Double
        let fatG: Double
    }

    @Test func parsesCleanSuggestionArray() throws {
        let raw = """
        [{"exerciseID":"deadlift","exerciseName":"Deadlift","weight":235,"unit":"lb","repsLow":3,"repsHigh":5,"rationale":"Completed 225x5 twice."}]
        """
        let parsed = try JSONDecoder().decode([Suggestion].self, from: Data(raw.utf8))
        #expect(parsed.count == 1)
        #expect(parsed[0].exerciseID == "deadlift")
        #expect(parsed[0].weight == 235)
        #expect(parsed[0].repsHigh == 5)
    }

    @Test func parsesCleanMacroObject() throws {
        let raw = #"{"calories":620,"proteinG":48,"carbsG":72,"fatG":14}"#
        let parsed = try JSONDecoder().decode(MacroResult.self, from: Data(raw.utf8))
        #expect(parsed.calories == 620)
        #expect(parsed.proteinG == 48)
    }

    @Test func markdownFencedResponseFailsWithoutStripping() {
        // This is the realistic failure: models love ```json fences.
        let raw = """
        ```json
        {"calories":620,"proteinG":48,"carbsG":72,"fatG":14}
        ```
        """
        let parsed = try? JSONDecoder().decode(MacroResult.self, from: Data(raw.utf8))
        #expect(parsed == nil, "Raw fenced output should not parse — strip fences first")
    }

    @Test func stripFencesRecoversFencedJSON() throws {
        let raw = """
        ```json
        {"calories":620,"proteinG":48,"carbsG":72,"fatG":14}
        ```
        """
        let cleaned = BedrockJSON.extract(from: raw)
        let parsed = try JSONDecoder().decode(MacroResult.self, from: Data(cleaned.utf8))
        #expect(parsed.calories == 620)
    }

    @Test func stripFencesHandlesProsePreamble() throws {
        let raw = """
        Sure! Here are the macros you asked for:
        {"calories":300,"proteinG":25,"carbsG":10,"fatG":18}
        Let me know if you want anything else.
        """
        let cleaned = BedrockJSON.extract(from: raw)
        let parsed = try JSONDecoder().decode(MacroResult.self, from: Data(cleaned.utf8))
        #expect(parsed.calories == 300)
        #expect(parsed.fatG == 18)
    }

    @Test func stripFencesHandlesArrayWithPreamble() throws {
        let raw = """
        Here is the progression:
        ```
        [{"exerciseID":"squat","exerciseName":"Squat","weight":250,"unit":"lb","repsLow":5,"repsHigh":8,"rationale":"Steady."}]
        ```
        """
        let cleaned = BedrockJSON.extract(from: raw)
        let parsed = try JSONDecoder().decode([Suggestion].self, from: Data(cleaned.utf8))
        #expect(parsed.first?.exerciseName == "Squat")
    }

    @Test func extractReturnsOriginalWhenAlreadyClean() {
        let raw = #"{"calories":1}"#
        #expect(BedrockJSON.extract(from: raw) == raw)
    }

    @Test func extractHandlesGarbageGracefully() {
        let cleaned = BedrockJSON.extract(from: "I cannot help with that.")
        let parsed = try? JSONDecoder().decode(MacroResult.self, from: Data(cleaned.utf8))
        #expect(parsed == nil)
    }
}
