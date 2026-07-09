# J-Input MMVP

A small native macOS menu bar app that rewrites selected Chinese, English, or mixed text as natural Japanese using the OpenAI Responses API.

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
- Tone, model name, and Auto Paste are stored in UserDefaults.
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

## MMVP limitations

- Copy-disabled views, secure text fields, remote desktops, and apps with unusual clipboard behavior may not expose selected text.
- macOS may require the app to be relaunched after Accessibility permission changes.
- The global shortcut is fixed to ⌘⇧J in this version.
- There is no history, glossary UI, account system, backend, or cloud sync.
- Proxy mode still sends selected text through your Cloudflare Worker and then to OpenAI. It avoids putting the OpenAI API key on the Mac, but it is not an offline/private-on-device mode.

## License

MIT License. See [LICENSE](LICENSE).
