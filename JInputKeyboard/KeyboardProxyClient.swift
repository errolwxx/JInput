import Foundation

struct KeyboardTranslationRequest {
    let proxyURL: String
    let proxyToken: String
    let text: String
    let tone: KeyboardTone
    let model: String
    let customSceneInstruction: String
}

struct KeyboardProxyClient {
    func translate(_ translationRequest: KeyboardTranslationRequest) async throws -> KeyboardTranslationResponse {
        let endpoint = try endpoint(from: translationRequest.proxyURL)
        let token = translationRequest.proxyToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty else { throw KeyboardProxyError.missingToken }

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 60
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder().encode(
            RequestBody(
                text: translationRequest.text,
                tone: translationRequest.tone.rawValue,
                model: translationRequest.model,
                customSceneInstruction: SharedKeyboardSettings.normalizedCustomSceneInstruction(
                    translationRequest.customSceneInstruction
                ).nilIfEmpty
            )
        )

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else {
                throw KeyboardProxyError.invalidResponse
            }

            let responseBody = try? JSONDecoder().decode(ResponseBody.self, from: data)
            guard (200..<300).contains(httpResponse.statusCode) else {
                throw KeyboardProxyError.httpError(
                    statusCode: httpResponse.statusCode,
                    message: responseBody?.error
                )
            }

            guard let translatedText = responseBody?.text?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !translatedText.isEmpty
            else {
                throw KeyboardProxyError.emptyResponse
            }

            return KeyboardTranslationResponse(
                text: translatedText,
                readingKana: responseBody?.readingKana?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            )
        } catch let error as KeyboardProxyError {
            throw error
        } catch let error as URLError {
            throw KeyboardProxyError.network(message: error.localizedDescription)
        } catch {
            throw KeyboardProxyError.network(message: error.localizedDescription)
        }
    }

    private func endpoint(from rawURL: String) throws -> URL {
        guard
            var components = URLComponents(string: rawURL.trimmingCharacters(in: .whitespacesAndNewlines)),
            let scheme = components.scheme?.lowercased(),
            let host = components.host,
            !host.isEmpty
        else {
            throw KeyboardProxyError.invalidURL
        }

        guard scheme == "https" || host == "localhost" || host == "127.0.0.1" else {
            throw KeyboardProxyError.insecureURL
        }

        if components.path.isEmpty || components.path == "/" {
            components.path = "/v1/translate"
        }

        guard let url = components.url else {
            throw KeyboardProxyError.invalidURL
        }
        return url
    }
}

struct KeyboardTranslationResponse {
    let text: String
    let readingKana: String
}

private extension KeyboardProxyClient {
    struct RequestBody: Encodable {
        let text: String
        let tone: String
        let model: String
        let customSceneInstruction: String?
    }

    struct ResponseBody: Decodable {
        let text: String?
        let readingKana: String?
        let error: String?
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}

enum KeyboardProxyError: LocalizedError {
    case invalidURL
    case insecureURL
    case missingToken
    case invalidResponse
    case httpError(statusCode: Int, message: String?)
    case emptyResponse
    case network(message: String)

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            "Invalid proxy URL."
        case .insecureURL:
            "Proxy URL must use HTTPS."
        case .missingToken:
            "Missing proxy token."
        case .invalidResponse:
            "Proxy returned an unreadable response."
        case let .httpError(statusCode, message):
            if let message, !message.isEmpty {
                "Proxy error \(statusCode): \(message)"
            } else {
                "Proxy request failed with status \(statusCode)."
            }
        case .emptyResponse:
            "Proxy returned an empty translation."
        case let .network(message):
            "Network error: \(message)"
        }
    }
}
