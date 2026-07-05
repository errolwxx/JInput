import AppKit
import ApplicationServices

struct SelectedText {
    let text: String
    let sourceProcessIdentifier: pid_t
}

@MainActor
final class AccessibilityTextProvider {
    private let clipboard: ClipboardManager
    private let pasteboardTextProvider: PasteboardTextProvider

    init(clipboard: ClipboardManager) {
        self.clipboard = clipboard
        self.pasteboardTextProvider = PasteboardTextProvider(clipboard: clipboard)
    }

    static var isTrusted: Bool {
        AXIsProcessTrusted()
    }

    @discardableResult
    static func requestAccess() -> Bool {
        let promptKey = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        return AXIsProcessTrustedWithOptions([promptKey: true] as CFDictionary)
    }

    static func openAccessibilitySettings() {
        guard let url = URL(
            string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        ) else { return }
        NSWorkspace.shared.open(url)
    }

    func selectedText() async throws -> SelectedText {
        guard Self.isTrusted else {
            Self.requestAccess()
            throw AccessibilityTextProviderError.permissionDenied
        }
        guard let frontmostApp = NSWorkspace.shared.frontmostApplication else {
            throw AccessibilityTextProviderError.frontmostApplicationUnavailable
        }

        let snapshot = clipboard.snapshot()
        let previousChangeCount = clipboard.changeCount

        do {
            guard postCommandKey(keyCode: 8) else {
                throw AccessibilityTextProviderError.copyEventFailed
            }

            try await Task.sleep(nanoseconds: 160_000_000)

            var copiedText: String?
            for _ in 0..<8 {
                if clipboard.changeCount != previousChangeCount {
                    copiedText = pasteboardTextProvider.readText()
                    break
                }
                try await Task.sleep(nanoseconds: 40_000_000)
            }

            guard clipboard.restore(snapshot) else {
                throw AccessibilityTextProviderError.clipboardRestoreFailed
            }
            guard
                let copiedText,
                !copiedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            else {
                throw AccessibilityTextProviderError.noSelectedText
            }

            return SelectedText(
                text: copiedText,
                sourceProcessIdentifier: frontmostApp.processIdentifier
            )
        } catch {
            _ = clipboard.restore(snapshot)
            throw error
        }
    }

    func pasteIfFocusIsUnchanged(expectedProcessIdentifier: pid_t) async throws {
        guard Self.isTrusted else {
            throw AccessibilityTextProviderError.permissionDenied
        }
        guard
            NSWorkspace.shared.frontmostApplication?.processIdentifier == expectedProcessIdentifier
        else {
            throw AccessibilityTextProviderError.focusChanged
        }

        try await Task.sleep(nanoseconds: 90_000_000)
        guard postCommandKey(keyCode: 9) else {
            throw AccessibilityTextProviderError.pasteEventFailed
        }
    }

    private func postCommandKey(keyCode: CGKeyCode) -> Bool {
        guard
            let source = CGEventSource(stateID: .combinedSessionState),
            let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
            let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false)
        else {
            return false
        }

        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
        return true
    }
}

enum AccessibilityTextProviderError: LocalizedError {
    case permissionDenied
    case frontmostApplicationUnavailable
    case copyEventFailed
    case pasteEventFailed
    case noSelectedText
    case clipboardRestoreFailed
    case focusChanged

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            "Accessibility permission is required. Enable J-Input in System Settings > Privacy & Security > Accessibility."
        case .frontmostApplicationUnavailable:
            "Could not identify the app containing the selected text."
        case .copyEventFailed:
            "Could not copy the selected text."
        case .pasteEventFailed:
            "The translation was copied, but automatic paste failed."
        case .noSelectedText:
            "No selected text was found."
        case .clipboardRestoreFailed:
            "Could not safely restore the previous clipboard contents."
        case .focusChanged:
            "The translation was copied, but was not pasted because the active app changed."
        }
    }
}
