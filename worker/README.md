# J-Input Proxy Worker

This Cloudflare Worker keeps your OpenAI API key out of the macOS app. The app calls:

```text
POST /v1/translate
Authorization: Bearer <PROXY_TOKEN>
```

The Worker validates the request, applies a small model/tone allowlist, builds the Japanese conversion prompt server-side, and calls the OpenAI Responses API with `store: false`.

## Deploy from your personal computer

Do not run these commands on a managed company computer if your goal is to keep the OpenAI API key away from that machine.

```bash
cd worker
npm install
npx wrangler login
npm run deploy
npx wrangler secret put OPENAI_API_KEY
npx wrangler secret put PROXY_TOKEN
```

Generate a random proxy token with something like:

```bash
openssl rand -base64 32
```

After deploy, copy the Worker URL, for example:

```text
https://jinput-proxy.<your-subdomain>.workers.dev
```

Then in the macOS app:

1. Open **Settings…**
2. Set **Connection → Mode** to **HTTPS Proxy**
3. Paste the Worker URL
4. Paste the proxy token
5. Save

## Local development

```bash
cd worker
npx wrangler dev
```

For local testing, create `worker/.dev.vars` with:

```text
OPENAI_API_KEY=sk-...
PROXY_TOKEN=your-local-test-token
```

`worker/.dev.vars` is ignored by git.
