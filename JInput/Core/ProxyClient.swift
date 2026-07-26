import Foundation

struct ProxyClient: JapaneseTranslationClient {
    private let endpoint: URL
    private let token: String
    private let model: String
    private let session: URLSession

    init(
        proxyURL: String,
        token: String,
        model: String,
        session: URLSession = .shared
    ) throws {
        self.endpoint = try Self.endpoint(from: proxyURL)
        self.token = token.trimmingCharacters(in: .whitespacesAndNewlines)
        self.model = model.trimmingCharacters(in: .whitespacesAndNewlines)
        self.session = session
    }

    func translateToJapanese(
        text: String,
        tone: Tone,
        glossary: [String: String] = [:],
        customSceneInstruction: String = ""
    ) async throws -> String {
        guard !token.isEmpty else { throw ProxyClientError.missingToken }
        guard !model.isEmpty else { throw ProxyClientError.missingModel }

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 60
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder().encode(
            RequestBody(
                text: text,
                tone: tone.rawValue,
                model: model,
                glossary: glossary.isEmpty ? nil : glossary,
                customSceneInstruction: CustomSceneInstruction.normalized(customSceneInstruction).nilIfEmpty
            )
        )

        do {
            let (data, response) = try await session.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else {
                throw ProxyClientError.invalidResponse
            }

            let responseBody = try? JSONDecoder().decode(ResponseBody.self, from: data)
            guard (200..<300).contains(httpResponse.statusCode) else {
                throw ProxyClientError.httpError(
                    statusCode: httpResponse.statusCode,
                    message: responseBody?.error
                )
            }

            guard let text = responseBody?.text?.trimmingCharacters(in: .whitespacesAndNewlines) else {
                throw ProxyClientError.invalidResponse
            }
            guard !text.isEmpty else {
                throw ProxyClientError.emptyResponse
            }

            return text
        } catch let error as ProxyClientError {
            throw error
        } catch let error as URLError {
            throw ProxyClientError.network(message: error.localizedDescription)
        } catch {
            throw ProxyClientError.network(message: error.localizedDescription)
        }
    }
}

private extension ProxyClient {
    struct RequestBody: Encodable {
        let text: String
        let tone: String
        let model: String
        let glossary: [String: String]?
        let customSceneInstruction: String?
    }

    struct ResponseBody: Decodable {
        let text: String?
        let error: String?
    }

    static func endpoint(from rawURL: String) throws -> URL {
        let trimmedURL = rawURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedURL.isEmpty else { throw ProxyClientError.missingURL }
        guard
            var components = URLComponents(string: trimmedURL),
            let scheme = components.scheme?.lowercased(),
            let host = components.host,
            !host.isEmpty
        else {
            throw ProxyClientError.invalidURL
        }

        let isLocalDevelopmentHost = host == "localhost" || host == "127.0.0.1" || host == "::1"
        guard scheme == "https" || (scheme == "http" && isLocalDevelopmentHost) else {
            throw ProxyClientError.insecureURL
        }

        if components.path.isEmpty || components.path == "/" {
            components.path = "/v1/translate"
        }

        guard let url = components.url else {
            throw ProxyClientError.invalidURL
        }
        return url
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}

enum ProxyClientError: LocalizedError {
    case missingURL
    case invalidURL
    case insecureURL
    case missingToken
    case missingModel
    case invalidResponse
    case httpError(statusCode: Int, message: String?)
    case emptyResponse
    case network(message: String)

    var errorDescription: String? {
        switch self {
        case .missingURL:
            "Proxy URL is not set."
        case .invalidURL:
            "Proxy URL is invalid."
        case .insecureURL:
            "Proxy URL must use HTTPS, except for local development on localhost."
        case .missingToken:
            "Proxy token is not set."
        case .missingModel:
            "The model name is empty."
        case .invalidResponse:
            "Proxy returned an unreadable response."
        case let .httpError(statusCode, message):
            if let message, !message.isEmpty {
                "Proxy error (\(statusCode)): \(message)"
            } else {
                "Proxy request failed with status \(statusCode)."
            }
        case .emptyResponse:
            "Proxy returned an empty translation."
        case let .network(message):
            "Proxy network error: \(message)"
        }
    }
}
