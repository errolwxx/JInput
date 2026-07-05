# J-Input MMVP

A small native macOS menu bar app that rewrites selected Chinese, English, or mixed text as natural Japanese using the OpenAI Responses API.

## Run

1. Open `J-Input MMVP.xcodeproj` in Xcode.
2. Select the **J-Input MMVP** scheme and run it on **My Mac**.
3. Open the menu bar item, choose **Settings…**, enter an OpenAI API key, and save.
4. Grant Accessibility access when prompted, or enable J-Input under **System Settings → Privacy & Security → Accessibility**.
5. Select text in another app and press **⌘⇧J**.

The result is always copied to the clipboard. When **Auto Paste** is enabled, J-Input also sends ⌘V if the same app is still active.

## Implementation notes

- The API key is stored as a generic password in macOS Keychain.
- Tone, model name, and Auto Paste are stored in UserDefaults.
- The default model is `gpt-5.4-mini`. Settings provides presets for
  `gpt-5.5`, `gpt-5.4`, `gpt-5.4-mini`, and `gpt-5.4-nano`, plus a custom model ID.
- Selected text is sent directly from the Mac app to `https://api.openai.com/v1/responses` with `store: false`.
- Source text and API keys are not logged or persisted by the app.
- The original clipboard is restored immediately after capturing the selection. Rich clipboard contents are restored on a best-effort basis.
- Auto Paste is skipped if focus moves to another app while the API request is running.

## MMVP limitations

- Copy-disabled views, secure text fields, remote desktops, and apps with unusual clipboard behavior may not expose selected text.
- macOS may require the app to be relaunched after Accessibility permission changes.
- The global shortcut is fixed to ⌘⇧J in this version.
- There is no history, glossary UI, account system, backend, or cloud sync.

## License

MIT License. See [LICENSE](LICENSE).
