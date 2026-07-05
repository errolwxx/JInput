import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var settings: AppSettings

    @State private var apiKey = ""
    @State private var tone: Tone = .natural
    @State private var modelChoice: ModelChoice = .gpt54Mini
    @State private var customModel = ""
    @State private var autoPasteEnabled = false
    @State private var saveMessage = ""
    @State private var accessibilityTrusted = AccessibilityTextProvider.isTrusted

    private let keychain = KeychainStore.shared

    var body: some View {
        Form {
            Section("OpenAI") {
                SecureField("API key", text: $apiKey)
                    .textContentType(.password)
                Text("Saved in macOS Keychain. It is never written to UserDefaults.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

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

                Toggle("Automatically replace selected text", isOn: $autoPasteEnabled)
                Text("Auto Paste is skipped if the active app changes while the translation is running.")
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
        .frame(width: 500, height: 480)
        .onAppear(perform: load)
    }

    private func load() {
        tone = settings.defaultTone
        if let savedChoice = ModelChoice(rawValue: settings.model) {
            modelChoice = savedChoice
            customModel = ""
        } else {
            modelChoice = .custom
            customModel = settings.model
        }
        autoPasteEnabled = settings.autoPasteEnabled
        accessibilityTrusted = AccessibilityTextProvider.isTrusted

        do {
            apiKey = try keychain.readAPIKey() ?? ""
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

        do {
            try keychain.saveAPIKey(apiKey)
            settings.update(
                tone: tone,
                model: selectedModel,
                autoPasteEnabled: autoPasteEnabled
            )
            saveMessage = "Saved"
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
