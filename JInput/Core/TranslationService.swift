import Foundation

struct TranslationService {
    let client: OpenAIClient

    func translateToJapanese(
        text: String,
        tone: Tone,
        glossary: [String: String] = [:]
    ) async throws -> String {
        let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedText.isEmpty else {
            throw TranslationServiceError.emptyInput
        }

        let prompt = PromptBuilder.build(text: trimmedText, tone: tone, glossary: glossary)
        return try await client.generateText(
            instructions: prompt.instructions,
            input: prompt.input
        )
    }
}

enum TranslationServiceError: LocalizedError {
    case emptyInput

    var errorDescription: String? {
        "No text was selected."
    }
}
