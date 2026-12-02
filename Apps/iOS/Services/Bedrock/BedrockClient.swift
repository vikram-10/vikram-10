import Foundation

actor BedrockClient: AIProvider {
    static let shared = BedrockClient()

    private let region = "us-west-2"
    private let accountID = "468695259172"

    /// Must be the cross-region INFERENCE PROFILE id, not the bare model id.
    /// Claude Haiku 4.5 is not offered with on-demand throughput, so invoking
    /// `anthropic.claude-haiku-4-5-...` directly fails with a ValidationException:
    /// "Invocation of model ID ... with on-demand throughput isn't supported."
    private let model = "us.anthropic.claude-haiku-4-5-20251001-v1:0"

    struct Credentials {
        let accessKey: String
        let secretKey: String
        let sessionToken: String?
    }

    nonisolated var displayName: String { "AWS Bedrock" }

    nonisolated var isConfigured: Bool {
        KeychainStore.get(.awsAccessKeyID) != nil && KeychainStore.get(.awsSecretAccessKey) != nil
    }

    private func loadCredentials() -> Credentials? {
        // 1. Keychain (entered in Settings)
        if let key = KeychainStore.get(.awsAccessKeyID),
           let secret = KeychainStore.get(.awsSecretAccessKey) {
            return Credentials(accessKey: key, secretKey: secret,
                               sessionToken: KeychainStore.get(.awsSessionToken))
        }
        // 2. Try ~/.aws/credentials (macOS dev builds / Designed for Mac)
        #if os(macOS)
        let home = FileManager.default.homeDirectoryForCurrentUser
        let path = home.appendingPathComponent(".aws/credentials").path
        if let content = try? String(contentsOfFile: path, encoding: .utf8) {
            var key = "", secret = "", token: String? = nil
            var inDefault = false
            for line in content.components(separatedBy: .newlines) {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("[") { inDefault = trimmed == "[default]"; continue }
                guard inDefault else { continue }
                if trimmed.hasPrefix("aws_access_key_id") {
                    key = trimmed.components(separatedBy: "=").last?.trimmingCharacters(in: .whitespaces) ?? ""
                } else if trimmed.hasPrefix("aws_secret_access_key") {
                    secret = trimmed.components(separatedBy: "=").last?.trimmingCharacters(in: .whitespaces) ?? ""
                } else if trimmed.hasPrefix("aws_session_token") {
                    token = trimmed.components(separatedBy: "=").last?.trimmingCharacters(in: .whitespaces)
                }
            }
            if !key.isEmpty, !secret.isEmpty {
                return Credentials(accessKey: key, secretKey: secret, sessionToken: token)
            }
        }
        #endif
        return nil
    }

    func invoke(prompt: String, systemPrompt: String) async throws -> String {
        guard let creds = loadCredentials() else {
            throw BedrockError.noCredentials
        }

        let endpoint = "https://bedrock-runtime.\(region).amazonaws.com/model/\(model)/invoke"
        guard let url = URL(string: endpoint) else { throw BedrockError.badURL }

        let body: [String: Any] = [
            "anthropic_version": "bedrock-2023-05-31",
            "max_tokens": 512,
            "system": systemPrompt,
            "messages": [["role": "user", "content": prompt]]
        ]
        let bodyData = try JSONSerialization.data(withJSONObject: body)

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = bodyData

        SigV4.sign(
            request: &request,
            body: bodyData,
            credentials: SigV4.Credentials(
                accessKey: creds.accessKey,
                secretKey: creds.secretKey,
                sessionToken: creds.sessionToken,
                region: region,
                service: "bedrock"
            )
        )

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            let msg = String(data: data, encoding: .utf8) ?? "unknown"
            throw BedrockError.httpError(msg)
        }

        let parsed = try JSONDecoder().decode(BedrockResponse.self, from: data)
        return parsed.content.first?.text ?? ""
    }

    enum BedrockError: LocalizedError {
        case noCredentials, badURL, httpError(String)
        var errorDescription: String? {
            switch self {
            case .noCredentials: return "AWS credentials not found in ~/.aws/credentials"
            case .badURL: return "Invalid Bedrock endpoint URL"
            case .httpError(let m): return "Bedrock error: \(m)"
            }
        }
    }
}

private struct BedrockResponse: Decodable {
    struct Content: Decodable { let type: String; let text: String }
    let content: [Content]
}
