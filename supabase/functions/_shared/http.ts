// Shared HTTP helpers for MuscleUp Edge Functions.
// Pure TypeScript (no Deno-only APIs) so it runs under Deno and under the
// Node test runner used for local tests.

export const CORS_HEADERS: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

/** Headers that stop proxies and browsers from caching sensitive responses. */
export const NO_STORE_HEADERS: Record<string, string> = {
  "Cache-Control": "no-store, max-age=0",
  "Pragma": "no-cache",
  "X-Content-Type-Options": "nosniff",
};

export function jsonResponse(
  body: Record<string, unknown>,
  status = 200,
  extraHeaders: Record<string, string> = {},
): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...CORS_HEADERS,
      ...NO_STORE_HEADERS,
      "Content-Type": "application/json",
      ...extraHeaders,
    },
  });
}

/** Generic client-facing error. Never include provider or internal details. */
export function errorResponse(
  status: number,
  code: string,
  message: string,
  extraHeaders: Record<string, string> = {},
): Response {
  return jsonResponse(
    { success: false, error: message, code },
    status,
    extraHeaders,
  );
}

export function preflightResponse(): Response {
  return new Response("ok", { headers: { ...CORS_HEADERS } });
}

export type JsonBodyResult =
  | { ok: true; value: unknown }
  | { ok: false; response: Response };

/**
 * Reads a JSON request body with a hard byte limit. The limit is enforced
 * while streaming, so an oversized body is rejected without buffering all of it.
 */
export async function readJsonBody(
  req: Request,
  maxBytes: number,
): Promise<JsonBodyResult> {
  const declared = Number(req.headers.get("content-length") ?? "");
  if (Number.isFinite(declared) && declared > maxBytes) {
    return {
      ok: false,
      response: errorResponse(413, "payload_too_large", "The request is too large."),
    };
  }

  const reader = req.body?.getReader();
  if (!reader) {
    return {
      ok: false,
      response: errorResponse(400, "invalid_json", "Invalid JSON body."),
    };
  }

  const chunks: Uint8Array[] = [];
  let total = 0;
  while (true) {
    const { done, value } = await reader.read();
    if (done) break;
    if (!value) continue;
    total += value.byteLength;
    if (total > maxBytes) {
      try {
        await reader.cancel();
      } catch (_) {
        // ignore
      }
      return {
        ok: false,
        response: errorResponse(413, "payload_too_large", "The request is too large."),
      };
    }
    chunks.push(value);
  }

  const bytes = new Uint8Array(total);
  let offset = 0;
  for (const chunk of chunks) {
    bytes.set(chunk, offset);
    offset += chunk.byteLength;
  }

  try {
    const text = new TextDecoder().decode(bytes);
    return { ok: true, value: JSON.parse(text) };
  } catch (_) {
    return {
      ok: false,
      response: errorResponse(400, "invalid_json", "Invalid JSON body."),
    };
  }
}

export function isPlainObject(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}
