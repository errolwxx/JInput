import Combine
import Foundation

@MainActor
final class AppSettings: ObservableObject {
    static let defaultModel = "gpt-5.4-mini"

    @Published var defaultTone: Tone {
        didSet { defaults.set(defaultTone.rawValue, forKey: Keys.defaultTone) }
    }

    @Published var model: String {
        didSet { defaults.set(model, forKey: Keys.model) }
    }

    @Published var autoPasteEnabled: Bool {
        didSet { defaults.set(autoPasteEnabled, forKey: Keys.autoPasteEnabled) }
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.defaultTone = Tone(
            rawValue: defaults.string(forKey: Keys.defaultTone) ?? ""
        ) ?? .natural
        self.model = defaults.string(forKey: Keys.model) ?? Self.defaultModel
        self.autoPasteEnabled = defaults.bool(forKey: Keys.autoPasteEnabled)
    }

    func update(tone: Tone, model: String, autoPasteEnabled: Bool) {
        defaultTone = tone
        let trimmedModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
        self.model = trimmedModel.isEmpty ? Self.defaultModel : trimmedModel
        self.autoPasteEnabled = autoPasteEnabled
    }
}

private extension AppSettings {
    enum Keys {
        static let defaultTone = "defaultTone"
        static let model = "model"
        static let autoPasteEnabled = "autoPasteEnabled"
    }
}
