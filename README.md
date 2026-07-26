# J-Input MMVP

A small native macOS menu bar app that rewrites selected Chinese, English, or mixed text as natural Japanese using the OpenAI Responses API.

J-Input is designed for low-friction “use Japanese here” workflows: Slack replies, work notes, contact forms, Mercari messages, GitHub issues/PRs, and other places where switching to a chat app just to type “translate this to Japanese” feels too heavy.

## Features

- macOS menu bar translation with global shortcut **⌘⇧J**
- iOS companion app plus custom keyboard extension
- Direct OpenAI mode for personal machines
- HTTPS Proxy mode for machines where you do not want to store an OpenAI API key
- Configurable tone: Business, Polite, Casual, Short, Natural
- Custom scene guidance for specialized contexts such as Mercari, technical docs, PR comments, or Slack messages
- Optional kana reading display on iOS keyboard results
- Optional macOS auto paste replacement

## Run

1. Open `J-Input MMVP.xcodeproj` in Xcode.
2. Select the **J-Input MMVP** scheme and run it on **My Mac**.
3. Open the menu bar item, choose **Settings…**, choose a connection mode, and save.
   - **Direct OpenAI**: enter an OpenAI API key.
   - **HTTPS Proxy**: enter your private Worker URL and proxy token.
4. Grant Accessibility access when prompted, or enable J-Input under **System Settings → Privacy & Security → Accessibility**.
5. Select text in another app and press **⌘⇧J**.

The result is always copied to the clipboard. When **Auto Paste** is enabled, J-Input also sends ⌘V if the same app is still active.

## Implementation notes

- Direct OpenAI mode stores the OpenAI API key as a generic password in macOS Keychain.
- HTTPS Proxy mode stores only a proxy token in macOS Keychain. The OpenAI API key lives in your Cloudflare Worker secret instead.
- Tone, model name, custom scene guidance, and Auto Paste are stored in UserDefaults.
- The default model is `gpt-5.4-mini`. Settings provides presets for
  `gpt-5.5`, `gpt-5.4`, `gpt-5.4-mini`, and `gpt-5.4-nano`, plus a custom model ID.
- In Direct OpenAI mode, selected text is sent directly from the Mac app to `https://api.openai.com/v1/responses` with `store: false`.
- In HTTPS Proxy mode, selected text is sent to your private proxy at `/v1/translate`; the proxy then calls the OpenAI Responses API with `store: false`.
- Source text and API keys are not logged or persisted by the app.
- The original clipboard is restored immediately after capturing the selection. Rich clipboard contents are restored on a best-effort basis.
- Auto Paste is skipped if focus moves to another app while the API request is running.

## HTTPS Proxy mode

Proxy mode is intended for machines where you do not want to enter or store your personal OpenAI API key, such as a managed work computer.

The repo includes a Cloudflare Worker template in [`worker/`](worker/). Deploy it from a personal machine:

```bash
cd worker
npm install
npx wrangler login
npm run deploy
npx wrangler secret put OPENAI_API_KEY
npx wrangler secret put PROXY_TOKEN
```

Generate a proxy token with:

```bash
openssl rand -base64 32
```

Then open J-Input settings on the target Mac, choose **HTTPS Proxy**, and enter:

- Proxy URL: `https://jinput-proxy.<your-subdomain>.workers.dev`
- Proxy token: the value you generated and saved as `PROXY_TOKEN`

The Worker is deliberately not a general OpenAI passthrough. It only accepts `POST /v1/translate`, checks a bearer token, limits text length, uses a tone/model allowlist, builds the prompt server-side, and does not log user text.

## Custom scene guidance

Use **Custom scene guidance** when tone alone is not enough. It is not a full prompt editor; it is a short context instruction that helps J-Input choose wording, format, and terminology while the app keeps the core safety/output rules stable.

Examples:

```text
用于 Mercari（メルカリ）的买卖沟通和商品说明。
请写成日本用户在メルカリ上会自然使用的日语：礼貌、简短、友好，不过度商务，也不要像客服模板。
自然处理议价、感谢、道歉、拒绝、发货确认、商品状态说明和留言回复。
保留价格、品牌、型号、尺寸、日期、配送方式等关键信息。
```

```text
用于软件工程工作沟通。
保留 API 名、错误信息、文件路径、PR/issue 编号、代码标识符和常见英文技术词。
日语要清楚、简洁，适合 GitHub issue、PR comment、技术文档或 Slack。
不要过度敬语；如果原文包含多个要点，可以自然使用项目符号。
```

Custom scene guidance is capped at 1000 characters.

## iOS keyboard MMVP

The repo also contains an early iOS companion app plus a custom keyboard extension:

- `J-Input  iOS`: stores the proxy URL, proxy token, default tone, model, and custom scene guidance.
- `JInputKeyboard`: a small keyboard panel with a **剪贴板 → 日语** button.

The iOS flow is intentionally clipboard-based:

1. Type Chinese in Slack, a contact form, chat, or another text field.
2. Select the text and copy it.
3. Switch to the `JInputKeyboard` keyboard.
4. Tap **剪贴板 → 日语**.
5. The keyboard calls your Worker, inserts the Japanese result, also copies the result to the clipboard, and shows kana reading when available.

The keyboard requires iOS **Allow Full Access** because third-party keyboards need open access for network requests and shared settings.

To run on an iPhone:

1. Open the project in Xcode.
2. Select the **J-Input  iOS** scheme.
3. Confirm Signing & Capabilities for both the iOS app and `JInputKeyboard`.
4. Ensure both targets use the App Group:

   ```text
   group.io.github.errolwxx.JInput
   ```

5. Run the iOS app on your iPhone.
6. In the iOS app, save your Worker URL and proxy token.
7. On iPhone: **Settings → General → Keyboard → Keyboards → Add New Keyboard → JInputKeyboard**.
8. Open `JInputKeyboard` in the keyboard list and enable **Allow Full Access**.

The iOS app stores only the proxy token in the App Group UserDefaults for this MMVP. It does not store an OpenAI API key.

## MMVP limitations

- Copy-disabled views, secure text fields, remote desktops, and apps with unusual clipboard behavior may not expose selected text.
- macOS may require the app to be relaunched after Accessibility permission changes.
- The global shortcut is fixed to ⌘⇧J in this version.
- There is no history, glossary UI, account system, backend, or cloud sync.
- Proxy mode still sends selected text through your Cloudflare Worker and then to OpenAI. It avoids putting the OpenAI API key on the Mac, but it is not an offline/private-on-device mode.
- iOS cannot provide a global “selected text → replace with Japanese” menu item across all apps. The keyboard extension uses the clipboard as the most practical MMVP trigger.
- iOS clipboard access may show system paste permission prompts depending on iOS settings.
- The iOS keyboard cannot press a host app's Send button directly; its **送信** button inserts a newline/return.

## License

MIT License. See [LICENSE](LICENSE).
