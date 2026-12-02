import Foundation

/// Anything that can answer a structured prompt.
///
/// Two implementations: Bedrock (SigV4, uses the AWS account) and Anthropic
/// direct (API key). Both are optional — when neither is configured the app
/// falls back to the deterministic ProgressionEngine rather than degrading
/// into doing nothing.
protocol AIProvider: Sendable {
    var isConfigured: Bool { get }
    var displayName: String { get }
    func invoke(prompt: String, systemPrompt: String) async throws -> String
}

enum AIBackend: String, CaseIterable, Identifiable, Sendable {
    case anthropic
    case bedrock
    case off

    var id: String { rawValue }

    var label: String {
        switch self {
        case .anthropic: "Anthropic API"
        case .bedrock: "AWS Bedrock"
        case .off: "Off (offline engine)"
        }
    }
}

/// Chooses the active provider and gives every caller one entry point.
enum AI {

    private static let backendKey = "aiBackend"

    static var backend: AIBackend {
        get {
            guard let raw = UserDefaults.standard.string(forKey: backendKey),
                  let b = AIBackend(rawValue: raw) else { return .anthropic }
            return b
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: backendKey) }
    }

    static var current: (any AIProvider)? {
        switch backend {
        case .anthropic: AnthropicClient.shared
        case .bedrock: BedrockClient.shared
        case .off: nil
        }
    }

    static var isReady: Bool { current?.isConfigured == true }

    /// Returns nil rather than throwing, because every caller's correct
    /// response to an AI failure is the same: use the offline path.
    static func invoke(prompt: String, systemPrompt: String) async -> String? {
        guard let provider = current, provider.isConfigured else { return nil }
        return try? await provider.invoke(prompt: prompt, systemPrompt: systemPrompt)
    }
}

/// Direct Anthropic Messages API.
final class AnthropicClient: AIProvider {
    static let shared = AnthropicClient()
    private init() {}

    private let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!
    private let model = "claude-haiku-4-5-20251001"
    private let apiVersion = "2023-06-01"

    var displayName: String { "Anthropic API" }

    var isConfigured: Bool { KeychainStore.get(.anthropicAPIKey) != nil }

    enum Failure: LocalizedError {
        case missingKey
        case http(Int, String)
        case malformed

        var errorDescription: String? {
            switch self {
            case .missingKey: "No Anthropic API key set. Add one in Settings."
            case .http(let code, let body): "Anthropic API error \(code): \(body)"
            case .malformed: "Unexpected response shape from Anthropic."
            }
        }
    }

    func invoke(prompt: String, systemPrompt: String) async throws -> String {
        guard let key = KeychainStore.get(.anthropicAPIKey) else { throw Failure.missingKey }

        let payload: [String: Any] = [
            "model": model,
            "max_tokens": 512,
            "system": systemPrompt,
            "messages": [["role": "user", "content": prompt]],
        ]

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(key, forHTTPHeaderField: "x-api-key")
        request.setValue(apiVersion, forHTTPHeaderField: "anthropic-version")
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, response) = try await URLSession.shared.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? -1
        guard code == 200 else {
            throw Failure.http(code, String(data: data, encoding: .utf8)?.prefix(300).description ?? "")
        }

        struct Resp: Decodable {
            struct Block: Decodable { let type: String; let text: String? }
            let content: [Block]
        }
        guard let parsed = try? JSONDecoder().decode(Resp.self, from: data),
              let text = parsed.content.compactMap(\.text).first
        else { throw Failure.malformed }

        return text
    }
}
