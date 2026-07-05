import Foundation

@MainActor
struct PasteboardTextProvider {
    let clipboard: ClipboardManager

    func readText() -> String? {
        clipboard.currentString()
    }
}
