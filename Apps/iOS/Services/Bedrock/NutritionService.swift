import Foundation
import WatchConnectivity

actor NutritionService {
    static let shared = NutritionService()

    private struct MacroResult: Codable {
        let calories: Double
        let proteinG: Double
        let carbsG: Double
        let fatG: Double
    }

    func calculateAndReply(_ msg: ConnectivityMessage.NutritionLogged) async {
        let prompt = """
        Food description: "\(msg.description)"

        Estimate the macros for this food. Return ONLY a JSON object:
        {"calories": <kcal>, "proteinG": <grams>, "carbsG": <grams>, "fatG": <grams>}
        Use reasonable estimates. No markdown, no explanation.
        """
        let system = "You are a nutrition expert. Return only valid JSON with calorie and macro estimates."

        guard let raw = try? await BedrockClient.shared.invoke(prompt: prompt, systemPrompt: system),
              let data = BedrockJSON.extract(from: raw).data(using: .utf8),
              let macros = try? JSONDecoder().decode(MacroResult.self, from: data)
        else { return }

        let reply = ConnectivityMessage.NutritionLogged(
            uuid: msg.uuid,
            description: msg.description,
            loggedAt: msg.loggedAt,
            calories: macros.calories,
            proteinG: macros.proteinG,
            carbsG: macros.carbsG,
            fatG: macros.fatG
        )

        await MainActor.run {
            guard WCSession.default.isReachable,
                  let replyData = try? JSONEncoder().encode(reply) else { return }
            WCSession.default.sendMessage(
                [ConnectivityMessage.keyNutritionLogged: replyData],
                replyHandler: nil,
                errorHandler: nil
            )
        }
    }
}
