// AI call helpers: configurable model (ADR 0021), timeouts and controlled retry.

export const DEFAULT_OPENAI_MODEL = "gpt-5-mini";

const MODEL_PATTERN = /^[a-z0-9][a-z0-9.\-:]{1,63}$/;

/**
 * Resolves the model from the environment. Falls back to the approved default
 * when unset or malformed, so a typo can never inject arbitrary text.
 */
export function resolveModel(
  env: (name: string) => string | undefined,
  specificVar: string,
  fallback: string = DEFAULT_OPENAI_MODEL,
): string {
  for (const name of [specificVar, "OPENAI_DEFAULT_MODEL"]) {
    const value = env(name)?.trim();
    if (value && MODEL_PATTERN.test(value)) return value;
  }
  return fallback;
}

/** Reasoning models (gpt-5*, o*) reject `temperature`; they take `reasoning`. */
export function isReasoningModel(model: string): boolean {
  return /^(gpt-5|o\d)/.test(model);
}

export class TimeoutError extends Error {
  constructor() {
    super("timeout");
    this.name = "TimeoutError";
  }
}

export async function fetchWithTimeout(
  fetchImpl: typeof fetch,
  url: string,
  init: RequestInit,
  timeoutMs: number,
): Promise<Response> {
  const controller = new AbortController();
  let timer: ReturnType<typeof setTimeout> | undefined;
  const timeout = new Promise<never>((_, reject) => {
    timer = setTimeout(() => {
      controller.abort();
      reject(new TimeoutError());
    }, timeoutMs);
  });
  try {
    return await Promise.race([
      fetchImpl(url, { ...init, signal: controller.signal }),
      timeout,
    ]);
  } finally {
    if (timer !== undefined) clearTimeout(timer);
  }
}

export function isTransientStatus(status: number): boolean {
  return status === 429 || status === 500 || status === 502 || status === 503 || status === 504;
}

export type AttemptOutcome<T> =
  | { kind: "done"; value: T }
  | { kind: "retryable" }
  | { kind: "fatal" };

/**
 * Runs `attempt` at most `maxAttempts` times. Only outcomes marked "retryable"
 * (network errors, timeouts, transient HTTP status) are retried; refusals and
 * invalid outputs are "fatal" so they never cost extra calls.
 */
export async function withControlledRetry<T>(
  attempt: (attemptNumber: number) => Promise<AttemptOutcome<T>>,
  options: { maxAttempts: number; delayMs: number; sleep?: (ms: number) => Promise<void> },
): Promise<{ ok: true; value: T } | { ok: false; reason: "exhausted" | "fatal" }> {
  const sleep = options.sleep ?? ((ms: number) => new Promise<void>((r) => setTimeout(r, ms)));
  const max = Math.max(1, Math.min(options.maxAttempts, 3));
  for (let n = 1; n <= max; n++) {
    const outcome = await attempt(n);
    if (outcome.kind === "done") return { ok: true, value: outcome.value };
    if (outcome.kind === "fatal") return { ok: false, reason: "fatal" };
    if (n < max) await sleep(options.delayMs * n);
  }
  return { ok: false, reason: "exhausted" };
}

/** Extracts the first output_text from an OpenAI Responses API body. */
export function extractResponsesText(body: unknown): { text: string | null; refused: boolean } {
  const record = body as Record<string, unknown> | null;
  if (typeof record?.["output_text"] === "string" && (record["output_text"] as string).trim()) {
    return { text: (record["output_text"] as string).trim(), refused: false };
  }
  const output = record?.["output"];
  if (!Array.isArray(output)) return { text: null, refused: false };
  for (const item of output) {
    const content = (item as Record<string, unknown> | null)?.["content"];
    if (!Array.isArray(content)) continue;
    for (const part of content) {
      const p = part as Record<string, unknown> | null;
      if (p?.["type"] === "refusal") return { text: null, refused: true };
      if (p?.["type"] === "output_text" && typeof p["text"] === "string" && (p["text"] as string).trim()) {
        return { text: (p["text"] as string).trim(), refused: false };
      }
    }
  }
  return { text: null, refused: false };
}
