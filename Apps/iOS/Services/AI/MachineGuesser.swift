import Foundation
import FoundationModels
import LiftCore
import LiftData

/// Names a machine from a description, as well as this phone and the lifter's
/// settings allow. Only the description and exercise names are ever used.
enum MachineGuesser {

    /// Best first, always at least the offline ranking when anything matches.
    static func guess(_ text: String, mode: UserPrefs.GuesserMode, limit: Int = 5) async -> [String] {
        let library = ExerciseCatalog.shared
        let smart: any ExerciseGuesser = switch mode {
        case .ondevice: OnDeviceGuesser()
        case .cloud: CloudGuesser()
        case .off: NoGuesser()
        }
        let best = (try? await smart.guess(text, library: library, limit: 3)) ?? []
        let offline = (try? await LexicalGuesser().guess(text, library: library, limit: limit)) ?? []
        var ids: [String] = []
        for exercise in best + offline where !ids.contains(exercise.id) { ids.append(exercise.id) }
        return Array(ids.prefix(limit))
    }
}

/// Apple's on-device model. It can only answer with an ID it was offered.
struct OnDeviceGuesser: ExerciseGuesser {
    func guess(_ text: String, candidates: [ExerciseDef]) async throws -> [String] {
        guard case .available = SystemLanguageModel.default.availability, !candidates.isEmpty else { return [] }
        let id = DynamicGenerationSchema(name: "ExerciseID", anyOf: candidates.map(\.id))
        let ids = DynamicGenerationSchema(arrayOf: DynamicGenerationSchema(referenceTo: "ExerciseID"),
                                          minimumElements: 1, maximumElements: 3)
        let answer = DynamicGenerationSchema(name: "Answer", properties: [.init(name: "ids", schema: ids)])
        let session = LanguageModelSession(instructions: """
            You identify gym exercises and machines from a lifter's description. \
            Pick the ids that fit best, best first.
            """)
        let response = try await session.respond(
            to: GuessPrompt.user(description: text, candidates: candidates),
            schema: try GenerationSchema(root: answer, dependencies: [id]))
        return try response.content.value([String].self, forProperty: "ids")
    }
}

/// The lifter's own API key, only when they chose Cloud in Settings.
struct CloudGuesser: ExerciseGuesser {
    func guess(_ text: String, candidates: [ExerciseDef]) async throws -> [String] {
        guard let reply = await AI.invoke(prompt: GuessPrompt.user(description: text, candidates: candidates),
                                          systemPrompt: GuessPrompt.system) else { return [] }
        return GuessPrompt.parseIDs(reply)
    }
}
