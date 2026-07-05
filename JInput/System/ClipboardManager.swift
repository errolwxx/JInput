import AppKit

struct ClipboardSnapshot {
    fileprivate let items: [[NSPasteboard.PasteboardType: Data]]
}

@MainActor
final class ClipboardManager {
    private let pasteboard: NSPasteboard

    init(pasteboard: NSPasteboard = .general) {
        self.pasteboard = pasteboard
    }

    var changeCount: Int { pasteboard.changeCount }

    func currentString() -> String? {
        pasteboard.string(forType: .string)
    }

    func snapshot() -> ClipboardSnapshot {
        let serializedItems = (pasteboard.pasteboardItems ?? []).map { item in
            Dictionary(uniqueKeysWithValues: item.types.compactMap { type in
                item.data(forType: type).map { (type, $0) }
            })
        }
        return ClipboardSnapshot(items: serializedItems)
    }

    @discardableResult
    func restore(_ snapshot: ClipboardSnapshot) -> Bool {
        pasteboard.clearContents()
        guard !snapshot.items.isEmpty else { return true }

        let items: [NSPasteboardItem] = snapshot.items.map { serializedItem in
            let item = NSPasteboardItem()
            for (type, data) in serializedItem {
                item.setData(data, forType: type)
            }
            return item
        }
        return pasteboard.writeObjects(items)
    }

    @discardableResult
    func write(_ text: String) -> Bool {
        pasteboard.clearContents()
        return pasteboard.setString(text, forType: .string)
    }
}
