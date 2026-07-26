import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var settings: AppSettings

    @State private var connectionMode: ConnectionMode = .directOpenAI
    @State private var apiKey = ""
    @State private var proxyURL = ""
    @State private var proxyToken = ""
    @State private var tone: Tone = .natural
    @State private var modelChoice: ModelChoice = .gpt54Mini
    @State private var customModel = ""
    @State private var customSceneInstruction = ""
    @State private var autoPasteEnabled = false
    @State private var notificationsEnabled = false
    @State private var saveMessage = ""
    @State private var accessibilityTrusted = AccessibilityTextProvider.isTrusted

    private let keychain = KeychainStore.shared

    var body: some View {
        Form {
            Section("Connection") {
                Picker("Mode", selection: $connectionMode) {
                    ForEach(ConnectionMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }

                Text(connectionMode.helpText)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if connectionMode == .directOpenAI {
                    SecureField("OpenAI API key", text: $apiKey)
                        .textContentType(.password)
                    Text("Saved in macOS Keychain. It is never written to UserDefaults.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    TextField("Proxy URL", text: $proxyURL)
                        .textContentType(.URL)
                    SecureField("Proxy token", text: $proxyToken)
                        .textContentType(.password)
                    Text("In proxy mode, this Mac does not need your OpenAI API key.")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Button("Remove saved direct OpenAI API key from this Mac") {
                        removeDirectAPIKey()
                    }
                }
            }

            Section("Model") {
                Picker("Model", selection: $modelChoice) {
                    ForEach(ModelChoice.allCases) { choice in
                        Text(choice.displayName).tag(choice)
                    }
                }

                if modelChoice == .custom {
                    TextField("Custom model ID", text: $customModel)
                        .textContentType(.none)
                }

                Text(modelChoice.helpText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Translation") {
                Picker("Default tone", selection: $tone) {
                    ForEach(Tone.allCases) { tone in
                        Text(tone.displayName).tag(tone)
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Custom scene guidance")
                    TextEditor(text: $customSceneInstruction)
                        .font(.body)
                        .frame(minHeight: 88)
                    Text("Optional. Describe your context, e.g. Mercari replies, engineering docs, PR comments, or Slack messages. This is capped at \(CustomSceneInstruction.maxLength) characters and cannot override the core output rules.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Toggle("Automatically replace selected text", isOn: $autoPasteEnabled)
                Text("Auto Paste is skipped if the active app changes while the translation is running.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Toggle("Show notifications", isOn: $notificationsEnabled)
                Text("Notifications are silent. When disabled, status is only shown in the menu.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Accessibility") {
                HStack {
                    Image(systemName: accessibilityTrusted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(accessibilityTrusted ? Color.green : Color.orange)
                    Text(accessibilityTrusted ? "Permission granted" : "Permission required for simulated copy and paste")
                }

                HStack {
                    Button("Request Access") {
                        accessibilityTrusted = AccessibilityTextProvider.requestAccess()
                    }
                    Button("Open System Settings") {
                        AccessibilityTextProvider.openAccessibilitySettings()
                    }
                }
            }

            HStack {
                if !saveMessage.isEmpty {
                    Text(saveMessage)
                        .font(.caption)
                        .foregroundStyle(saveMessage == "Saved" ? Color.secondary : Color.red)
                }
                Spacer()
                Button("Save") {
                    save()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .formStyle(.grouped)
        .frame(width: 540, height: 660)
        .onAppear(perform: load)
        .onChange(of: connectionMode) { _, newMode in
            loadSecret(for: newMode)
        }
    }

    private func load() {
        connectionMode = settings.connectionMode
        proxyURL = settings.proxyURL
        customSceneInstruction = settings.customSceneInstruction
        tone = settings.defaultTone
        if let savedChoice = ModelChoice(rawValue: settings.model) {
            modelChoice = savedChoice
            customModel = ""
        } else {
            modelChoice = .custom
            customModel = settings.model
        }
        autoPasteEnabled = settings.autoPasteEnabled
        notificationsEnabled = settings.notificationsEnabled
        accessibilityTrusted = AccessibilityTextProvider.isTrusted

        loadSecret(for: connectionMode)
    }

    private func loadSecret(for mode: ConnectionMode) {
        do {
            switch mode {
            case .directOpenAI:
                apiKey = try keychain.readAPIKey() ?? ""
            case .httpsProxy:
                proxyToken = try keychain.readProxyToken() ?? ""
            }
            saveMessage = ""
        } catch {
            saveMessage = error.localizedDescription
        }
    }

    private func save() {
        let selectedModel = modelChoice.modelID ?? customModel
        guard !selectedModel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            saveMessage = "Enter a custom model ID"
            return
        }

        if connectionMode == .httpsProxy,
           proxyURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            saveMessage = "Enter a proxy URL"
            return
        }
        if connectionMode == .httpsProxy,
           proxyToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            saveMessage = "Enter a proxy token"
            return
        }

        do {
            switch connectionMode {
            case .directOpenAI:
                try keychain.saveAPIKey(apiKey)
            case .httpsProxy:
                try keychain.saveProxyToken(proxyToken)
            }
            settings.update(
                connectionMode: connectionMode,
                tone: tone,
                model: selectedModel,
                autoPasteEnabled: autoPasteEnabled,
                notificationsEnabled: notificationsEnabled,
                proxyURL: proxyURL,
                customSceneInstruction: customSceneInstruction
            )
            saveMessage = "Saved"
        } catch {
            saveMessage = error.localizedDescription
        }
    }

    private func removeDirectAPIKey() {
        do {
            try keychain.deleteAPIKey()
            apiKey = ""
            saveMessage = "Removed direct API key"
        } catch {
            saveMessage = error.localizedDescription
        }
    }
}

private enum ModelChoice: String, CaseIterable, Identifiable {
    case gpt54Mini = "gpt-5.4-mini"
    case gpt54 = "gpt-5.4"
    case gpt55 = "gpt-5.5"
    case gpt54Nano = "gpt-5.4-nano"
    case custom = "__custom__"

    var id: String { rawValue }

    var modelID: String? {
        self == .custom ? nil : rawValue
    }

    var displayName: String {
        switch self {
        case .gpt54Mini: "GPT-5.4 mini — Recommended"
        case .gpt54: "GPT-5.4 — Higher quality"
        case .gpt55: "GPT-5.5 — Best quality"
        case .gpt54Nano: "GPT-5.4 nano — Lowest cost"
        case .custom: "Custom…"
        }
    }

    var helpText: String {
        switch self {
        case .gpt54Mini:
            "Recommended balance of natural wording, speed, and cost."
        case .gpt54:
            "Better for nuanced business Japanese, with higher cost."
        case .gpt55:
            "Highest quality option in this list, with the highest cost."
        case .gpt54Nano:
            "Fast and inexpensive, but less reliable for nuanced rewriting."
        case .custom:
            "Enter any Responses API-compatible model ID."
        }
    }
}
