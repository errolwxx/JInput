import Foundation

enum KeyboardTone: String, CaseIterable, Codable, Identifiable {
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
}

struct SharedKeyboardSettings {
    static let appGroupIdentifier = "group.io.github.errolwxx.JInput"
    static let defaultModel = "gpt-5.4-mini"
    static let maxCustomSceneInstructionLength = 1_000

    private let defaults: UserDefaults

    init() {
        self.defaults = UserDefaults(suiteName: Self.appGroupIdentifier) ?? .standard
    }

    func load() -> StoredSettings {
        StoredSettings(
            proxyURL: defaults.string(forKey: Keys.proxyURL) ?? "",
            proxyToken: defaults.string(forKey: Keys.proxyToken) ?? "",
            tone: KeyboardTone(rawValue: defaults.string(forKey: Keys.tone) ?? "") ?? .business,
            model: defaults.string(forKey: Keys.model) ?? Self.defaultModel,
            customSceneInstruction: Self.normalizedCustomSceneInstruction(
                defaults.string(forKey: Keys.customSceneInstruction) ?? ""
            )
        )
    }

    func save(
        proxyURL: String,
        proxyToken: String,
        tone: KeyboardTone,
        model: String,
        customSceneInstruction: String
    ) {
        defaults.set(proxyURL.trimmingCharacters(in: .whitespacesAndNewlines), forKey: Keys.proxyURL)
        defaults.set(proxyToken.trimmingCharacters(in: .whitespacesAndNewlines), forKey: Keys.proxyToken)
        defaults.set(tone.rawValue, forKey: Keys.tone)
        defaults.set(model.trimmingCharacters(in: .whitespacesAndNewlines), forKey: Keys.model)
        defaults.set(Self.normalizedCustomSceneInstruction(customSceneInstruction), forKey: Keys.customSceneInstruction)
    }

    static func normalizedCustomSceneInstruction(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > maxCustomSceneInstructionLength else { return trimmed }
        return String(trimmed.prefix(maxCustomSceneInstructionLength))
    }

    struct StoredSettings {
        let proxyURL: String
        let proxyToken: String
        let tone: KeyboardTone
        let model: String
        let customSceneInstruction: String
    }
}

private extension SharedKeyboardSettings {
    enum Keys {
        static let proxyURL = "ios.proxyURL"
        static let proxyToken = "ios.proxyToken"
        static let tone = "ios.tone"
        static let model = "ios.model"
        static let customSceneInstruction = "ios.customSceneInstruction"
    }
}
