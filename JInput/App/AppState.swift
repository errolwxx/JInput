import AppKit
import Combine
import Foundation
import OSLog

@MainActor
final class AppState: ObservableObject {
    static let shared = AppState(settings: AppSettings())

    @Published private(set) var isTranslating = false
    @Published private(set) var statusMessage = "Ready"
    @Published private(set) var lastResult: TranslationResult?
    @Published private(set) var operationState: OperationState = .idle

    let settings: AppSettings

    private let keychain: KeychainStore
    private let clipboard: ClipboardManager
    private let textProvider: AccessibilityTextProvider
    private let hotkeyManager: GlobalHotkeyManager
    private let notifications: NotificationManager
    private var hasStarted = false
    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "JInput.MMVP",
        category: "Translation"
    )

    init(
        settings: AppSettings,
        keychain: KeychainStore? = nil,
        notifications: NotificationManager = .shared
    ) {
        let clipboard = ClipboardManager()
        self.settings = settings
        self.keychain = keychain ?? .shared
        self.clipboard = clipboard
        self.textProvider = AccessibilityTextProvider(clipboard: clipboard)
        self.hotkeyManager = GlobalHotkeyManager()
        self.notifications = notifications
    }

    func start() {
        guard !hasStarted else { return }
        hasStarted = true

        let accessibilityTrusted = AccessibilityTextProvider.isTrusted
        logger.notice("Accessibility trusted: \(accessibilityTrusted, privacy: .public)")
        if !accessibilityTrusted {
            statusMessage = "Accessibility permission is required for copy and paste"
            operationState = .failure
        }

        do {
            try hotkeyManager.register { [weak self] in
                self?.translateSelection()
            }
            logger.notice("Global hotkey registered")
        } catch {
            statusMessage = error.localizedDescription
            operationState = .failure
            logger.error("Global hotkey registration failed")
        }

        if settings.notificationsEnabled {
            Task { await notifications.requestAuthorization() }
        }
    }

    func translateSelection() {
        guard !isTranslating else { return }
        isTranslating = true
        operationState = .translating
        statusMessage = "Reading selected text…"
        logger.notice("Translation requested")

        Task { [weak self] in
            await self?.performTranslation()
        }
    }

    func copyLastResult() {
        guard let lastResult else { return }
        if clipboard.write(lastResult.text) {
            statusMessage = "Last result copied"
        } else {
            reportError(ClipboardError.writeFailed)
        }
    }

    var lastResultPreview: String? {
        guard let text = lastResult?.text else { return nil }
        let singleLine = text.replacingOccurrences(of: "\n", with: " ")
        return singleLine.count > 80 ? "\(singleLine.prefix(80))…" : singleLine
    }

    private func performTranslation() async {
        defer { isTranslating = false }

        do {
            guard AccessibilityTextProvider.isTrusted else {
                AccessibilityTextProvider.requestAccess()
                throw AccessibilityTextProviderError.permissionDenied
            }

            let client = try makeTranslationClient()

            let selectedText = try await textProvider.selectedText()
            statusMessage = "Translating…"

            let service = TranslationService(client: client)
            let translatedText = try await service.translateToJapanese(
                text: selectedText.text,
                tone: settings.defaultTone,
                customSceneInstruction: settings.customSceneInstruction
            )

            guard clipboard.write(translatedText) else {
                throw ClipboardError.writeFailed
            }

            lastResult = TranslationResult(text: translatedText, createdAt: Date())

            if settings.autoPasteEnabled {
                do {
                    try await textProvider.pasteIfFocusIsUnchanged(
                        expectedProcessIdentifier: selectedText.sourceProcessIdentifier
                    )
                    statusMessage = "Translated and replaced selection"
                    operationState = .success
                    showNotification(
                        title: "Translated to Japanese",
                        body: "The selected text was replaced."
                    )
                } catch {
                    statusMessage = error.localizedDescription
                    operationState = .success
                    showNotification(
                        title: "Translated and copied",
                        body: error.localizedDescription
                    )
                }
            } else {
                statusMessage = "Translated and copied"
                operationState = .success
                showNotification(
                    title: "Translated to Japanese",
                    body: "The result was copied to the clipboard."
                )
            }
        } catch {
            reportError(error)
        }
    }

    private func makeTranslationClient() throws -> any JapaneseTranslationClient {
        switch settings.connectionMode {
        case .directOpenAI:
            guard let apiKey = try keychain.readAPIKey(), !apiKey.isEmpty else {
                throw OpenAIClientError.missingAPIKey
            }
            return OpenAIClient(apiKey: apiKey, model: settings.model)
        case .httpsProxy:
            let proxyToken = try keychain.readProxyToken() ?? ""
            return try ProxyClient(
                proxyURL: settings.proxyURL,
                token: proxyToken,
                model: settings.model
            )
        }
    }

    private func reportError(_ error: Error) {
        let message = (error as? LocalizedError)?.errorDescription
            ?? error.localizedDescription
        statusMessage = message
        operationState = .failure
        logger.error("Translation failed: \(String(reflecting: type(of: error)), privacy: .public)")
        showNotification(title: "J-Input error", body: message)
    }

    private func showNotification(title: String, body: String) {
        guard settings.notificationsEnabled else { return }
        notifications.show(title: title, body: body)
    }
}

enum OperationState {
    case idle
    case translating
    case success
    case failure

    var systemImage: String {
        switch self {
        case .idle: "character.ja"
        case .translating: "ellipsis.circle"
        case .success: "checkmark.circle"
        case .failure: "exclamationmark.triangle"
        }
    }
}

enum ClipboardError: LocalizedError {
    case writeFailed

    var errorDescription: String? {
        "Could not write the translation to the clipboard."
    }
}
