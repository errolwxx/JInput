import Foundation

enum Tone: String, CaseIterable, Codable, Identifiable {
    case business
    case polite
    case casual
    case short
    case natural

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .business: "Business"
        case .polite: "Polite"
        case .casual: "Casual"
        case .short: "Short"
        case .natural: "Natural"
        }
    }

    var promptGuidance: String {
        switch self {
        case .business:
            "Use natural business Japanese and appropriate, moderate keigo."
        case .polite:
            "Be polite and considerate without sounding stiff or excessively formal."
        case .casual:
            "Use natural conversational Japanese and avoid unnecessary honorific language."
        case .short:
            "Keep the result as concise as possible while remaining natural and complete."
        case .natural:
            "Prioritize fluent, idiomatic Japanese that fits the apparent communication context."
        }
    }
}

enum CustomSceneInstruction {
    static let maxLength = 1_000

    static func normalized(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > maxLength else { return trimmed }
        return String(trimmed.prefix(maxLength))
    }
}
