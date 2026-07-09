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

    private let defaults: UserDefaults

    init() {
        self.defaults = UserDefaults(suiteName: Self.appGroupIdentifier) ?? .standard
    }

    func load() -> StoredSettings {
        StoredSettings(
            proxyURL: defaults.string(forKey: Keys.proxyURL) ?? "",
            proxyToken: defaults.string(forKey: Keys.proxyToken) ?? "",
            tone: KeyboardTone(rawValue: defaults.string(forKey: Keys.tone) ?? "") ?? .business,
            model: defaults.string(forKey: Keys.model) ?? Self.defaultModel
        )
    }

    func save(proxyURL: String, proxyToken: String, tone: KeyboardTone, model: String) {
        defaults.set(proxyURL.trimmingCharacters(in: .whitespacesAndNewlines), forKey: Keys.proxyURL)
        defaults.set(proxyToken.trimmingCharacters(in: .whitespacesAndNewlines), forKey: Keys.proxyToken)
        defaults.set(tone.rawValue, forKey: Keys.tone)
        defaults.set(model.trimmingCharacters(in: .whitespacesAndNewlines), forKey: Keys.model)
    }

    struct StoredSettings {
        let proxyURL: String
        let proxyToken: String
        let tone: KeyboardTone
        let model: String
    }
}

private extension SharedKeyboardSettings {
    enum Keys {
        static let proxyURL = "ios.proxyURL"
        static let proxyToken = "ios.proxyToken"
        static let tone = "ios.tone"
        static let model = "ios.model"
    }
}
