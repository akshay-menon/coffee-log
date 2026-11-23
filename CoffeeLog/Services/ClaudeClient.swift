import Foundation

nonisolated enum ClaudeError: LocalizedError {
    case missingKey
    case invalidKey
    case rateLimited
    case overloaded
    case refused
    case truncated
    case offline
    case server(String)

    var errorDescription: String? {
        switch self {
        case .missingKey: "Add your Anthropic API key in Settings first."
        case .invalidKey: "Anthropic rejected the API key. Check it in Settings."
        case .rateLimited: "Too many requests right now. Try again in a minute."
        case .overloaded: "Claude is busy right now. Try again in a minute."
        case .refused: "Claude declined to write this guide."
        case .truncated: "The guide came back incomplete. Try again."
        case .offline: "You're offline. The guide will be written when you're back online."
        case .server(let message): message
        }
    }
}

/// Calls the Claude Messages API directly over HTTPS (there's no official Swift SDK).
/// This is the app's only network access, used to write coffee guides.
nonisolated struct ClaudeClient {
    static let model = "claude-sonnet-5-5"
    private static let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!

    let apiKey: String

    /// Sends one request and returns the JSON text of a structured-output response matching `schema`.
    func structuredResponse(system: String, prompt: String, schema: [String: Any]) async throws -> Data {
        var request = URLRequest(url: Self.endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 180
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
        // If a request is ever declined by a safety classifier, Anthropic retries it on a fallback model.
        request.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")

        let body: [String: Any] = [
            "model": Self.model,
            "max_tokens": 16000,
            "system": system,
            "fallbacks": "default",
            "output_config": [
                "effort": "medium",
                "format": ["type": "json_schema", "schema": schema],
            ],
            "messages": [["role": "user", "content": prompt]],
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch let error as URLError where [.notConnectedToInternet, .networkConnectionLost, .dataNotAllowed].contains(error.code) {
            throw ClaudeError.offline
        }

        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw Self.error(status: status, body: data) }

        let message = try JSONDecoder().decode(MessageResponse.self, from: data)
        switch message.stop_reason {
        case "refusal": throw ClaudeError.refused
        case "max_tokens": throw ClaudeError.truncated
        default: break
        }
        guard let text = message.content.first(where: { $0.type == "text" })?.text else {
            throw ClaudeError.server("Claude's reply didn't include a guide. Try again.")
        }
        return Data(text.utf8)
    }

    private static func error(status: Int, body: Data) -> ClaudeError {
        switch status {
        case 401, 403: return .invalidKey
        case 429: return .rateLimited
        case 529, 503: return .overloaded
        default:
            let message = (try? JSONDecoder().decode(ErrorResponse.self, from: body))?.error.message
            return .server(message ?? "Claude returned an error (\(status)). Try again.")
        }
    }

    private struct MessageResponse: Decodable {
        struct Block: Decodable {
            let type: String
            let text: String?
        }
        let content: [Block]
        let stop_reason: String?
    }

    private struct ErrorResponse: Decodable {
        struct Detail: Decodable { let message: String }
        let error: Detail
    }
}
