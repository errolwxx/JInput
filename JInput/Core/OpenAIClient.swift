import Foundation

struct OpenAIClient {
    private let apiKey: String
    private let model: String
    private let session: URLSession

    init(apiKey: String, model: String, session: URLSession = .shared) {
        self.apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        self.model = model.trimmingCharacters(in: .whitespacesAndNewlines)
        self.session = session
    }

    func generateText(instructions: String, input: String) async throws -> String {
        guard !apiKey.isEmpty else { throw OpenAIClientError.missingAPIKey }
        guard !model.isEmpty else { throw OpenAIClientError.missingModel }

        guard let endpoint = URL(string: "https://api.openai.com/v1/responses") else {
            throw OpenAIClientError.invalidRequest
        }

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 60
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder().encode(
            RequestBody(
                model: model,
                instructions: instructions,
                input: input,
                maxOutputTokens: 2_048,
                store: false
            )
        )

        do {
            let (data, response) = try await session.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else {
                throw OpenAIClientError.invalidResponse
            }

            guard (200..<300).contains(httpResponse.statusCode) else {
                let message = (try? JSONDecoder().decode(APIErrorEnvelope.self, from: data))?.error.message
                throw OpenAIClientError.httpError(
                    statusCode: httpResponse.statusCode,
                    message: message
                )
            }

            let responseBody: ResponseBody
            do {
                responseBody = try JSONDecoder().decode(ResponseBody.self, from: data)
            } catch {
                throw OpenAIClientError.invalidResponse
            }

            if let apiError = responseBody.error {
                throw OpenAIClientError.apiError(message: apiError.message)
            }

            let text = (responseBody.output ?? [])
                .flatMap { $0.content ?? [] }
                .filter { $0.type == "output_text" }
                .compactMap(\.text)
                .joined()
                .trimmingCharacters(in: .whitespacesAndNewlines)

            guard !text.isEmpty else {
                if let reason = responseBody.incompleteDetails?.reason {
                    throw OpenAIClientError.incompleteResponse(reason: reason)
                }
                throw OpenAIClientError.emptyResponse
            }

            return text
        } catch let error as OpenAIClientError {
            throw error
        } catch let error as URLError {
            throw OpenAIClientError.network(message: error.localizedDescription)
        } catch {
            throw OpenAIClientError.network(message: error.localizedDescription)
        }
    }
}

extension OpenAIClient: JapaneseTranslationClient {
    func translateToJapanese(
        text: String,
        tone: Tone,
        glossary: [String: String],
        customSceneInstruction: String
    ) async throws -> String {
        let prompt = PromptBuilder.build(
            text: text,
            tone: tone,
            glossary: glossary,
            customSceneInstruction: customSceneInstruction
        )
        return try await generateText(
            instructions: prompt.instructions,
            input: prompt.input
        )
    }
}

private extension OpenAIClient {
    struct RequestBody: Encodable {
        let model: String
        let instructions: String
        let input: String
        let maxOutputTokens: Int
        let store: Bool

        enum CodingKeys: String, CodingKey {
            case model
            case instructions
            case input
            case maxOutputTokens = "max_output_tokens"
            case store
        }
    }

    struct ResponseBody: Decodable {
        let output: [OutputItem]?
        let error: APIError?
        let incompleteDetails: IncompleteDetails?

        enum CodingKeys: String, CodingKey {
            case output
            case error
            case incompleteDetails = "incomplete_details"
        }
    }

    struct OutputItem: Decodable {
        let content: [OutputContent]?
    }

    struct OutputContent: Decodable {
        let type: String
        let text: String?
    }

    struct IncompleteDetails: Decodable {
        let reason: String?
    }

    struct APIErrorEnvelope: Decodable {
        let error: APIError
    }

    struct APIError: Decodable {
        let message: String
    }
}

enum OpenAIClientError: LocalizedError {
    case missingAPIKey
    case missingModel
    case invalidRequest
    case invalidResponse
    case httpError(statusCode: Int, message: String?)
    case apiError(message: String)
    case incompleteResponse(reason: String)
    case emptyResponse
    case network(message: String)

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            "OpenAI API key is not set."
        case .missingModel:
            "The model name is empty."
        case .invalidRequest:
            "Could not create the OpenAI request."
        case .invalidResponse:
            "OpenAI returned an unreadable response."
        case let .httpError(statusCode, message):
            if let message, !message.isEmpty {
                "OpenAI API error (\(statusCode)): \(message)"
            } else {
                "OpenAI API request failed with status \(statusCode)."
            }
        case let .apiError(message):
            "OpenAI API error: \(message)"
        case let .incompleteResponse(reason):
            "OpenAI returned an incomplete response: \(reason)."
        case .emptyResponse:
            "OpenAI returned an empty translation."
        case let .network(message):
            "Network error: \(message)"
        }
    }
}
