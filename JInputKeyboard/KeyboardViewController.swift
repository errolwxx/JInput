import UIKit

final class KeyboardViewController: UIInputViewController {
    private let settingsStore = SharedKeyboardSettings()
    private let client = KeyboardProxyClient()

    private let statusLabel = UILabel()
    private let convertButton = UIButton(type: .system)
    private let deleteButton = UIButton(type: .system)
    private let sendButton = UIButton(type: .system)
    private let toneControl = UISegmentedControl(items: KeyboardTone.allCases.map(\.displayName))
    private let nextKeyboardButton = UIButton(type: .system)
    private var currentTone: KeyboardTone = .business
    private var isConverting = false
    private var deleteRepeatTimer: Timer?
    private var lastStatusLine = ""
    private var lastReadingKana = ""
    private var isReadingExpanded = false

    private let collapsedReadingLimit = 28

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        configureUI()
        reloadSettings()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        reloadSettings()
    }

    override func viewWillLayoutSubviews() {
        nextKeyboardButton.isHidden = !needsInputModeSwitchKey
        super.viewWillLayoutSubviews()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        stopRepeatingDelete()
    }

    private func configureUI() {
        statusLabel.text = "Copy Chinese text, then tap Convert."
        statusLabel.font = .preferredFont(forTextStyle: .footnote)
        statusLabel.textColor = .secondaryLabel
        statusLabel.numberOfLines = 2
        statusLabel.isUserInteractionEnabled = true
        statusLabel.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(toggleReadingExpansion)))

        convertButton.setTitle("剪贴板 → 日语", for: .normal)
        convertButton.titleLabel?.font = .boldSystemFont(ofSize: 20)
        convertButton.backgroundColor = .systemBlue
        convertButton.tintColor = .white
        convertButton.layer.cornerRadius = 14
        convertButton.contentEdgeInsets = UIEdgeInsets(top: 12, left: 16, bottom: 12, right: 16)
        convertButton.addTarget(self, action: #selector(convertPasteboard), for: .touchUpInside)

        deleteButton.setTitle("⌫", for: .normal)
        deleteButton.titleLabel?.font = .boldSystemFont(ofSize: 22)
        deleteButton.backgroundColor = .secondarySystemFill
        deleteButton.tintColor = .label
        deleteButton.layer.cornerRadius = 14
        deleteButton.contentEdgeInsets = UIEdgeInsets(top: 12, left: 16, bottom: 12, right: 16)
        deleteButton.addTarget(self, action: #selector(startRepeatingDelete), for: .touchDown)
        deleteButton.addTarget(self, action: #selector(stopRepeatingDelete), for: [.touchUpInside, .touchUpOutside, .touchCancel])

        sendButton.setTitle("送信", for: .normal)
        sendButton.titleLabel?.font = .boldSystemFont(ofSize: 18)
        sendButton.backgroundColor = .secondarySystemFill
        sendButton.tintColor = .label
        sendButton.layer.cornerRadius = 14
        sendButton.contentEdgeInsets = UIEdgeInsets(top: 12, left: 16, bottom: 12, right: 16)
        sendButton.addTarget(self, action: #selector(sendReturn), for: .touchUpInside)

        toneControl.selectedSegmentIndex = 0
        toneControl.addTarget(self, action: #selector(toneChanged), for: .valueChanged)

        nextKeyboardButton.setTitle("🌐", for: .normal)
        nextKeyboardButton.titleLabel?.font = .systemFont(ofSize: 22)
        nextKeyboardButton.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)

        let topRow = UIStackView(arrangedSubviews: [statusLabel, nextKeyboardButton])
        topRow.axis = .horizontal
        topRow.alignment = .center
        topRow.spacing = 12

        let sideActionColumn = UIStackView(arrangedSubviews: [deleteButton, sendButton])
        sideActionColumn.axis = .vertical
        sideActionColumn.distribution = .fillEqually
        sideActionColumn.spacing = 10

        let actionRow = UIStackView(arrangedSubviews: [convertButton, sideActionColumn])
        actionRow.axis = .horizontal
        actionRow.alignment = .fill
        actionRow.distribution = .fill
        actionRow.spacing = 10

        let stack = UIStackView(arrangedSubviews: [topRow, actionRow, toneControl])
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 14),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -14),
            stack.topAnchor.constraint(equalTo: view.topAnchor, constant: 12),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: view.bottomAnchor, constant: -12),
            nextKeyboardButton.widthAnchor.constraint(equalToConstant: 44),
            actionRow.heightAnchor.constraint(greaterThanOrEqualToConstant: 112),
            sideActionColumn.widthAnchor.constraint(equalToConstant: 104)
        ])
    }

    private func reloadSettings() {
        let settings = settingsStore.load()
        currentTone = settings.tone
        toneControl.selectedSegmentIndex = KeyboardTone.allCases.firstIndex(of: currentTone) ?? 0

        if settings.proxyURL.isEmpty || settings.proxyToken.isEmpty {
            updateStatus("Open J-Input iOS and save proxy settings first.", clearReading: true)
        } else {
            updateStatus("Ready · Tone: \(currentTone.displayName)\(sceneStatusSuffix(settings))")
        }
    }

    @objc private func toneChanged() {
        let selectedIndex = toneControl.selectedSegmentIndex
        guard KeyboardTone.allCases.indices.contains(selectedIndex) else { return }
        currentTone = KeyboardTone.allCases[selectedIndex]
        settingsStore.saveTone(currentTone)
        updateStatus("Tone: \(currentTone.displayName)")
    }

    @objc private func convertPasteboard() {
        guard !isConverting else { return }

        let settings = settingsStore.load()
        guard !settings.proxyURL.isEmpty, !settings.proxyToken.isEmpty else {
            updateStatus("Missing proxy settings.", clearReading: true)
            return
        }

        guard let sourceText = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines),
              !sourceText.isEmpty
        else {
            updateStatus("Clipboard is empty.", clearReading: true)
            return
        }

        isConverting = true
        setControlsEnabled(false)
        updateStatus("Converting · Tone: \(currentTone.displayName)", clearReading: true)

        let request = KeyboardTranslationRequest(
            proxyURL: settings.proxyURL,
            proxyToken: settings.proxyToken,
            text: sourceText,
            tone: currentTone,
            model: settings.model,
            customSceneInstruction: settings.customSceneInstruction
        )

        Task { [weak self] in
            guard let self else { return }
            do {
                let result = try await client.translate(request)
                await MainActor.run {
                    UIPasteboard.general.string = result.text
                    self.textDocumentProxy.insertText(result.text)
                    self.lastReadingKana = result.readingKana
                    self.isReadingExpanded = false
                    self.updateStatus("Inserted · Tone: \(self.currentTone.displayName)\(self.sceneStatusSuffix(settings))")
                    self.isConverting = false
                    self.setControlsEnabled(true)
                }
            } catch {
                await MainActor.run {
                    self.updateStatus(
                        (error as? LocalizedError)?.errorDescription ?? error.localizedDescription,
                        clearReading: true
                    )
                    self.isConverting = false
                    self.setControlsEnabled(true)
                }
            }
        }
    }

    @objc private func startRepeatingDelete() {
        textDocumentProxy.deleteBackward()
        deleteRepeatTimer?.invalidate()

        deleteRepeatTimer = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.deleteRepeatTimer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
                self?.textDocumentProxy.deleteBackward()
            }
        }
    }

    @objc private func stopRepeatingDelete() {
        deleteRepeatTimer?.invalidate()
        deleteRepeatTimer = nil
    }

    @objc private func toggleReadingExpansion() {
        guard !lastReadingKana.isEmpty else { return }
        isReadingExpanded.toggle()
        renderStatus()
    }

    @objc private func sendReturn() {
        textDocumentProxy.insertText("\n")
        updateStatus("Return inserted.")
    }

    private func updateStatus(_ line: String, clearReading: Bool = false) {
        lastStatusLine = line
        if clearReading {
            lastReadingKana = ""
            isReadingExpanded = false
        }
        renderStatus()
    }

    private func sceneStatusSuffix(_ settings: SharedKeyboardSettings.StoredSettings) -> String {
        settings.customSceneInstruction.isEmpty ? "" : " · Scene"
    }

    private func renderStatus() {
        let readingLine = readingDisplayText()
        statusLabel.numberOfLines = isReadingExpanded ? 0 : 2
        if readingLine.isEmpty {
            statusLabel.text = lastStatusLine
        } else {
            statusLabel.text = "\(lastStatusLine)\n読み: \(readingLine)"
        }
    }

    private func readingDisplayText() -> String {
        guard !lastReadingKana.isEmpty else { return "" }
        if isReadingExpanded || lastReadingKana.count <= collapsedReadingLimit {
            return lastReadingKana
        }

        let endIndex = lastReadingKana.index(lastReadingKana.startIndex, offsetBy: collapsedReadingLimit)
        return "\(lastReadingKana[..<endIndex])..."
    }

    private func setControlsEnabled(_ enabled: Bool) {
        convertButton.isEnabled = enabled
        deleteButton.isEnabled = enabled
        sendButton.isEnabled = enabled
        toneControl.isEnabled = enabled
        convertButton.alpha = enabled ? 1 : 0.55
        deleteButton.alpha = enabled ? 1 : 0.55
        sendButton.alpha = enabled ? 1 : 0.55
    }

    override func textDidChange(_ textInput: UITextInput?) {
        let textColor: UIColor = textDocumentProxy.keyboardAppearance == .dark ? .white : .black
        nextKeyboardButton.setTitleColor(textColor, for: [])
    }
}
