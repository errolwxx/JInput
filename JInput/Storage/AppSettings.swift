import Combine
import Foundation

@MainActor
final class AppSettings: ObservableObject {
    static let defaultModel = "gpt-5.4-mini"

    @Published var connectionMode: ConnectionMode {
        didSet { defaults.set(connectionMode.rawValue, forKey: Keys.connectionMode) }
    }

    @Published var defaultTone: Tone {
        didSet { defaults.set(defaultTone.rawValue, forKey: Keys.defaultTone) }
    }

    @Published var model: String {
        didSet { defaults.set(model, forKey: Keys.model) }
    }

    @Published var autoPasteEnabled: Bool {
        didSet { defaults.set(autoPasteEnabled, forKey: Keys.autoPasteEnabled) }
    }

    @Published var notificationsEnabled: Bool {
        didSet { defaults.set(notificationsEnabled, forKey: Keys.notificationsEnabled) }
    }

    @Published var proxyURL: String {
        didSet { defaults.set(proxyURL, forKey: Keys.proxyURL) }
    }

    @Published var customSceneInstruction: String {
        didSet {
            defaults.set(
                CustomSceneInstruction.normalized(customSceneInstruction),
                forKey: Keys.customSceneInstruction
            )
        }
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.connectionMode = ConnectionMode(
            rawValue: defaults.string(forKey: Keys.connectionMode) ?? ""
        ) ?? .directOpenAI
        self.defaultTone = Tone(
            rawValue: defaults.string(forKey: Keys.defaultTone) ?? ""
        ) ?? .natural
        self.model = defaults.string(forKey: Keys.model) ?? Self.defaultModel
        self.autoPasteEnabled = defaults.bool(forKey: Keys.autoPasteEnabled)
        self.notificationsEnabled = defaults.bool(forKey: Keys.notificationsEnabled)
        self.proxyURL = defaults.string(forKey: Keys.proxyURL) ?? ""
        self.customSceneInstruction = CustomSceneInstruction.normalized(
            defaults.string(forKey: Keys.customSceneInstruction) ?? ""
        )
    }

    func update(
        connectionMode: ConnectionMode,
        tone: Tone,
        model: String,
        autoPasteEnabled: Bool,
        notificationsEnabled: Bool,
        proxyURL: String,
        customSceneInstruction: String
    ) {
        self.connectionMode = connectionMode
        defaultTone = tone
        let trimmedModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
        self.model = trimmedModel.isEmpty ? Self.defaultModel : trimmedModel
        self.autoPasteEnabled = autoPasteEnabled
        self.notificationsEnabled = notificationsEnabled
        self.proxyURL = proxyURL.trimmingCharacters(in: .whitespacesAndNewlines)
        self.customSceneInstruction = CustomSceneInstruction.normalized(customSceneInstruction)
    }
}

private extension AppSettings {
    enum Keys {
        static let connectionMode = "connectionMode"
        static let defaultTone = "defaultTone"
        static let model = "model"
        static let autoPasteEnabled = "autoPasteEnabled"
        static let notificationsEnabled = "notificationsEnabled"
        static let proxyURL = "proxyURL"
        static let customSceneInstruction = "customSceneInstruction"
    }
}

enum ConnectionMode: String, CaseIterable, Identifiable {
    case directOpenAI
    case httpsProxy

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .directOpenAI: "Direct OpenAI"
        case .httpsProxy: "HTTPS Proxy"
        }
    }

    var helpText: String {
        switch self {
        case .directOpenAI:
            "This Mac sends requests directly to OpenAI and stores the OpenAI API key in Keychain."
        case .httpsProxy:
            "This Mac sends requests to your private proxy and stores only a proxy token in Keychain."
        }
    }
}
