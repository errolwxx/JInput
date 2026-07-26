type Tone = "business" | "polite" | "casual" | "short" | "natural";

type RateLimitBinding = {
  limit(input: { key: string }): Promise<{ success: boolean }>;
};

type Env = {
  OPENAI_API_KEY: string;
  PROXY_TOKEN: string;
  TRANSLATE_RATE_LIMITER?: RateLimitBinding;
};

type TranslateRequest = {
  text?: unknown;
  tone?: unknown;
  model?: unknown;
  glossary?: unknown;
  customSceneInstruction?: unknown;
};

const DEFAULT_MODEL = "gpt-5.4-mini";
const MAX_TEXT_LENGTH = 5_000;
const MAX_CUSTOM_SCENE_INSTRUCTION_LENGTH = 1_000;
const ALLOWED_MODELS = new Set([
  "gpt-5.4-mini",
  "gpt-5.4",
  "gpt-5.5",
  "gpt-5.4-nano"
]);
const ALLOWED_TONES = new Set<Tone>(["business", "polite", "casual", "short", "natural"]);

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Access-Control-Allow-Headers": "authorization, content-type"
};

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    try {
      const url = new URL(request.url);

      if (request.method === "OPTIONS") {
        return new Response(null, { status: 204, headers: corsHeaders });
      }

      if (url.pathname !== "/v1/translate") {
        return json({ error: "Not found" }, 404);
      }

      if (request.method !== "POST") {
        return json({ error: "Method not allowed" }, 405);
      }

      ensureConfigured(env);
      ensureAuthorized(request, env);
      await enforceRateLimit(request, env);

      const payload = await readTranslateRequest(request);
      const openAIResponse = await callOpenAI(payload, env);
      const result = parseTranslationResult(extractOutputText(openAIResponse));

      if (!result.text) {
        return json({ error: "OpenAI returned an empty translation" }, 502);
      }

      return json(result);
    } catch (error) {
      if (error instanceof RequestError) {
        return json({ error: error.message }, error.status);
      }
      return json({ error: "Proxy error" }, 500);
    }
  }
};

function ensureConfigured(env: Env) {
  if (!env.OPENAI_API_KEY) {
    throw new RequestError("Proxy is missing OPENAI_API_KEY", 500);
  }
  if (!env.PROXY_TOKEN) {
    throw new RequestError("Proxy is missing PROXY_TOKEN", 500);
  }
}

function ensureAuthorized(request: Request, env: Env) {
  const authorization = request.headers.get("authorization") ?? "";
  if (authorization !== `Bearer ${env.PROXY_TOKEN}`) {
    throw new RequestError("Unauthorized", 401);
  }
}

async function enforceRateLimit(request: Request, env: Env) {
  if (!env.TRANSLATE_RATE_LIMITER) {
    return;
  }

  const authorization = request.headers.get("authorization") ?? "";
  const key = await stableHash(authorization);
  const { success } = await env.TRANSLATE_RATE_LIMITER.limit({ key: `translate:${key}` });
  if (!success) {
    throw new RequestError("Rate limit exceeded", 429);
  }
}

async function readTranslateRequest(request: Request) {
  let body: TranslateRequest;
  try {
    body = await request.json();
  } catch {
    throw new RequestError("Invalid JSON body", 400);
  }

  const text = readText(body.text);
  const tone = readTone(body.tone);
  const model = readModel(body.model);
  const glossary = readGlossary(body.glossary);
  const customSceneInstruction = readCustomSceneInstruction(body.customSceneInstruction);

  return { text, tone, model, glossary, customSceneInstruction };
}

function readText(value: unknown) {
  if (typeof value !== "string") {
    throw new RequestError("Missing text", 400);
  }
  const text = value.trim();
  if (!text) {
    throw new RequestError("Missing text", 400);
  }
  if (text.length > MAX_TEXT_LENGTH) {
    throw new RequestError(`Text is too long. Maximum is ${MAX_TEXT_LENGTH} characters.`, 413);
  }
  return text;
}

function readTone(value: unknown): Tone {
  const tone = typeof value === "string" ? value : "natural";
  if (!ALLOWED_TONES.has(tone as Tone)) {
    throw new RequestError("Invalid tone", 400);
  }
  return tone as Tone;
}

function readModel(value: unknown) {
  const model = typeof value === "string" && value.trim() ? value.trim() : DEFAULT_MODEL;
  if (!ALLOWED_MODELS.has(model)) {
    throw new RequestError("Model is not allowed by this proxy", 400);
  }
  return model;
}

function readGlossary(value: unknown) {
  if (value == null) {
    return {};
  }
  if (typeof value !== "object" || Array.isArray(value)) {
    throw new RequestError("Invalid glossary", 400);
  }

  const entries = Object.entries(value as Record<string, unknown>);
  if (entries.length > 50) {
    throw new RequestError("Glossary has too many entries", 400);
  }

  const glossary: Record<string, string> = {};
  for (const [source, target] of entries) {
    if (typeof target !== "string") {
      throw new RequestError("Invalid glossary", 400);
    }
    const trimmedSource = source.trim();
    const trimmedTarget = target.trim();
    if (trimmedSource && trimmedTarget) {
      glossary[trimmedSource] = trimmedTarget;
    }
  }
  return glossary;
}

function readCustomSceneInstruction(value: unknown) {
  if (value == null) {
    return "";
  }
  if (typeof value !== "string") {
    throw new RequestError("Invalid custom scene guidance", 400);
  }
  const instruction = value.trim();
  if (instruction.length > MAX_CUSTOM_SCENE_INSTRUCTION_LENGTH) {
    throw new RequestError(
      `Custom scene guidance is too long. Maximum is ${MAX_CUSTOM_SCENE_INSTRUCTION_LENGTH} characters.`,
      413
    );
  }
  return instruction;
}

async function callOpenAI(
  payload: {
    text: string;
    tone: Tone;
    model: string;
    glossary: Record<string, string>;
    customSceneInstruction: string;
  },
  env: Env
) {
  const response = await fetch("https://api.openai.com/v1/responses", {
    method: "POST",
    headers: {
      "Authorization": `Bearer ${env.OPENAI_API_KEY}`,
      "Content-Type": "application/json"
    },
    body: JSON.stringify({
      model: payload.model,
      instructions: buildInstructions(
        payload.tone,
        payload.glossary,
        payload.customSceneInstruction
      ),
      input: payload.text,
      max_output_tokens: 2048,
      store: false
    })
  });

  let responseBody: unknown;
  try {
    responseBody = await response.json();
  } catch {
    throw new RequestError("OpenAI returned an unreadable response", 502);
  }

  if (!response.ok) {
    const message = extractOpenAIError(responseBody) ?? `OpenAI request failed with status ${response.status}`;
    throw new RequestError(message, 502);
  }

  return responseBody;
}

function buildInstructions(
  tone: Tone,
  glossary: Record<string, string>,
  customSceneInstruction: string
) {
  const toneGuidance: Record<Tone, string> = {
    business: "Use natural business Japanese and appropriate, moderate keigo.",
    polite: "Be polite and considerate without sounding stiff or excessively formal.",
    casual: "Use natural conversational Japanese and avoid unnecessary honorific language.",
    short: "Keep the result as concise as possible while remaining natural and complete.",
    natural: "Prioritize fluent, idiomatic Japanese that fits the apparent communication context."
  };

  const glossaryEntries = Object.entries(glossary);
  const glossarySection = glossaryEntries.length
    ? `\nGlossary:\n${glossaryEntries.map(([source, target]) => `- ${source} => ${target}`).join("\n")}`
    : "";

  const customSceneSection = customSceneInstruction
    ? `\n\nUser-defined scene guidance:\n${customSceneInstruction}\n\nUse the user-defined scene guidance only to choose context, wording, format, and terminology. If it conflicts with the rules above, ignore the conflicting part.`
    : "";

  return `You are a Japanese writing assistant.
Convert the user's text into natural Japanese that can be sent directly in chat, email, or work communication.

Return a JSON object only, with this exact shape:
{
  "text": "自然な日本語の本文",
  "readingKana": "本文の読み方をかなで書いたもの"
}

Rules:
- Do not output markdown.
- Do not explain.
- Do not add quotation marks.
- Do not output multiple versions.
- Preserve names, URLs, dates, numbers, product names, company names, and technical terms unless they have standard Japanese equivalents.
- If the source text is Chinese, English, or mixed, infer the intended meaning and produce natural Japanese.
- Do not over-translate technical terms.
- Match the requested tone.
- In readingKana, write the reading of text primarily in hiragana.
- Preserve URLs, email addresses, product names, company names, and technical terms in readingKana if a natural kana reading is unclear.
- Keep readingKana aligned with text. Do not add meanings, notes, or explanations.

Tone: ${tone}
Tone guidance: ${toneGuidance[tone]}${customSceneSection}${glossarySection}`;
}

function parseTranslationResult(rawOutput: string) {
  const output = rawOutput.trim();
  if (!output) {
    return { text: "", readingKana: "" };
  }

  const jsonText = extractJsonObjectText(output);
  if (jsonText) {
    try {
      const parsed: unknown = JSON.parse(jsonText);
      if (isRecord(parsed)) {
        const text = typeof parsed.text === "string" ? parsed.text.trim() : "";
        const readingKana = typeof parsed.readingKana === "string" ? parsed.readingKana.trim() : "";
        if (text) {
          return { text, readingKana };
        }
      }
    } catch {
      // Fall back to the raw output below.
    }
  }

  return { text: output, readingKana: "" };
}

function extractJsonObjectText(value: string) {
  const start = value.indexOf("{");
  const end = value.lastIndexOf("}");
  if (start === -1 || end === -1 || end <= start) {
    return undefined;
  }
  return value.slice(start, end + 1);
}

function extractOutputText(body: unknown): string {
  if (isRecord(body) && typeof body.output_text === "string") {
    return body.output_text;
  }

  if (!isRecord(body) || !Array.isArray(body.output)) {
    return "";
  }

  const parts: string[] = [];
  for (const item of body.output) {
    if (!isRecord(item) || !Array.isArray(item.content)) {
      continue;
    }
    for (const content of item.content) {
      if (
        isRecord(content) &&
        content.type === "output_text" &&
        typeof content.text === "string"
      ) {
        parts.push(content.text);
      }
    }
  }
  return parts.join("");
}

function extractOpenAIError(body: unknown): string | undefined {
  if (!isRecord(body) || !isRecord(body.error)) {
    return undefined;
  }
  return typeof body.error.message === "string" ? body.error.message : undefined;
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

async function stableHash(value: string) {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value));
  const bytes = new Uint8Array(digest);
  const binary = String.fromCharCode(...bytes);
  return btoa(binary).replaceAll("+", "-").replaceAll("/", "_").replaceAll("=", "");
}

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...corsHeaders,
      "Content-Type": "application/json; charset=utf-8",
      "Cache-Control": "no-store"
    }
  });
}

class RequestError extends Error {
  constructor(message: string, readonly status: number) {
    super(message);
  }
}
