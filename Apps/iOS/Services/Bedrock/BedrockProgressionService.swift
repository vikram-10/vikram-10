import Foundation
import SwiftData
import LiftCore
import LiftData

final class BedrockProgressionService: Sendable {
    static let shared = BedrockProgressionService()
    private init() {}

    struct Suggestion: Codable {
        let exerciseID: String
        let exerciseName: String
        let weight: Double
        let unit: String
        let repsLow: Int
        let repsHigh: Int
        let rationale: String
    }

    @MainActor
    func generateSuggestions(for sessionUUID: String, context: ModelContext) async -> [ConnectivityMessage.ExerciseSuggestion] {
        let history = buildHistory(sessionUUID: sessionUUID, context: context)
        guard !history.isEmpty else { return [] }

        let prompt = buildPrompt(history: history)
        let system = """
        You are a strength training progression expert.
        Given training history JSON, return a JSON array of suggestions.
        Each suggestion: {"exerciseID","exerciseName","weight","unit","repsLow","repsHigh","rationale"}.
        Be data-driven. If volume or reps increased consistently, suggest weight increase.
        Return ONLY the JSON array, no markdown, no commentary.
        """

        guard let raw = try? await BedrockClient.shared.invoke(prompt: prompt, systemPrompt: system) else {
            return []
        }

        let cleaned = BedrockJSON.extract(from: raw)
        guard let data = cleaned.data(using: .utf8),
              let suggestions = try? JSONDecoder().decode([Suggestion].self, from: data)
        else { return [] }

        return suggestions.map {
            ConnectivityMessage.ExerciseSuggestion(
                exerciseID: $0.exerciseID,
                exerciseName: $0.exerciseName,
                weight: $0.weight,
                unit: $0.unit,
                repsLow: $0.repsLow,
                repsHigh: $0.repsHigh,
                rationale: $0.rationale
            )
        }
    }

    private struct SetHistory: Codable {
        let exerciseID: String
        let exerciseName: String
        let weight: Double
        let unit: String
        let reps: Int
        let date: String
    }

    private struct SessionHistory: Codable {
        let sessionDate: String
        let sets: [SetHistory]
    }

    private func buildHistory(sessionUUID: String, context: ModelContext) -> [SessionHistory] {
        let desc = FetchDescriptor<WorkoutSession>(
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)]
        )
        guard let sessions = try? context.fetch(desc) else { return [] }
        let relevant = sessions.prefix(5)
        let formatter = ISO8601DateFormatter()
        return relevant.map { session in
            let sets = (session.sets ?? [])
                .sorted { $0.order < $1.order }
                .map { set in
                    let name = ExerciseCatalog.find(id: set.exerciseID)?.name ?? set.exerciseID
                    return SetHistory(
                        exerciseID: set.exerciseID,
                        exerciseName: name,
                        weight: set.weight,
                        unit: set.unit,
                        reps: set.reps,
                        date: formatter.string(from: session.startedAt)
                    )
                }
            return SessionHistory(
                sessionDate: formatter.string(from: session.startedAt),
                sets: sets
            )
        }
    }

    private func buildPrompt(history: [SessionHistory]) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .prettyPrinted
        let data = (try? encoder.encode(history)) ?? Data()
        let json = String(data: data, encoding: .utf8) ?? ""
        return "Training history (most recent first):\n\(json)\n\nGenerate progression suggestions for each unique exercise."
    }
}
