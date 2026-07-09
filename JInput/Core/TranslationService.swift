import Foundation

protocol JapaneseTranslationClient {
    func translateToJapanese(
        text: String,
        tone: Tone,
        glossary: [String: String]
    ) async throws -> String
}

struct TranslationService {
    let client: any JapaneseTranslationClient

    func translateToJapanese(
        text: String,
        tone: Tone,
        glossary: [String: String] = [:]
    ) async throws -> String {
        let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedText.isEmpty else {
            throw TranslationServiceError.emptyInput
        }

        return try await client.translateToJapanese(
            text: trimmedText,
            tone: tone,
            glossary: glossary
        )
    }
}

enum TranslationServiceError: LocalizedError {
    case emptyInput

    var errorDescription: String? {
        "No text was selected."
    }
}
