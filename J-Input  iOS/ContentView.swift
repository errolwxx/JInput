import SwiftUI

struct ContentView: View {
    @State private var proxyURL = ""
    @State private var proxyToken = ""
    @State private var tone: KeyboardTone = .business
    @State private var modelChoice: IOSModelChoice = .gpt54Mini
    @State private var customModel = ""
    @State private var customSceneInstruction = ""
    @State private var statusMessage = ""

    private let settings = SharedKeyboardSettings()

    var body: some View {
        NavigationStack {
            Form {
                Section("Proxy") {
                    TextField("Proxy URL", text: $proxyURL)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                        .autocorrectionDisabled()

                    SecureField("Proxy token", text: $proxyToken)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    Text("The iOS keyboard calls your Cloudflare Worker. Do not enter an OpenAI API key here.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("Translation") {
                    Picker("Tone", selection: $tone) {
                        ForEach(KeyboardTone.allCases) { tone in
                            Text(tone.displayName).tag(tone)
                        }
                    }

                    Picker("Model", selection: $modelChoice) {
                        ForEach(IOSModelChoice.allCases) { choice in
                            Text(choice.displayName).tag(choice)
                        }
                    }

                    if modelChoice == .custom {
                        TextField("Custom model ID", text: $customModel)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }
                }

                Section("Custom Scene") {
                    TextEditor(text: $customSceneInstruction)
                        .frame(minHeight: 96)
                        .textInputAutocapitalization(.sentences)
                        .autocorrectionDisabled()

                    Text("Optional. Describe the context you want J-Input to adapt to, such as Mercari replies, technical docs, PR comments, or Slack messages. Max \(SharedKeyboardSettings.maxCustomSceneInstructionLength) characters.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("Enable Keyboard") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("1. Open iOS Settings")
                        Text("2. General → Keyboard → Keyboards")
                        Text("3. Add New Keyboard → JInputKeyboard")
                        Text("4. Open JInputKeyboard and enable Allow Full Access")
                    }
                    .font(.subheadline)

                    Button("Open Settings") {
                        openSettings()
                    }
                }

                Section {
                    Button("Save") {
                        save()
                    }
                    .fontWeight(.semibold)

                    if !statusMessage.isEmpty {
                        Text(statusMessage)
                            .font(.caption)
                            .foregroundStyle(statusMessage == "Saved" ? Color.secondary : Color.red)
                    }
                }
            }
            .navigationTitle("J-Input iOS")
        }
        .onAppear(perform: load)
    }

    private func load() {
        let stored = settings.load()
        proxyURL = stored.proxyURL
        proxyToken = stored.proxyToken
        tone = stored.tone
        customSceneInstruction = stored.customSceneInstruction

        if let choice = IOSModelChoice(rawValue: stored.model) {
            modelChoice = choice
            customModel = ""
        } else {
            modelChoice = .custom
            customModel = stored.model
        }
    }

    private func save() {
        let selectedModel = modelChoice.modelID ?? customModel
        let trimmedURL = proxyURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedToken = proxyToken.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedModel = selectedModel.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmedURL.isEmpty else {
            statusMessage = "Enter a proxy URL"
            return
        }
        guard !trimmedToken.isEmpty else {
            statusMessage = "Enter a proxy token"
            return
        }
        guard !trimmedModel.isEmpty else {
            statusMessage = "Enter a model"
            return
        }

        settings.save(
            proxyURL: trimmedURL,
            proxyToken: trimmedToken,
            tone: tone,
            model: trimmedModel,
            customSceneInstruction: customSceneInstruction
        )
        statusMessage = "Saved"
    }

    private func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}

private enum IOSModelChoice: String, CaseIterable, Identifiable {
    case gpt54Mini = "gpt-5.4-mini"
    case gpt54 = "gpt-5.4"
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
        case .gpt54Nano: "GPT-5.4 nano — Lowest cost"
        case .custom: "Custom…"
        }
    }
}
