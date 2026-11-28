// Atomic per-user rate limiting backed by the `consume_edge_rate_limit` RPC
// (supabase/migrations/202611260001_create_edge_function_rate_limits.sql).
// Fails closed: if the limiter cannot be reached, the request is refused.

import { errorResponse } from "./http.ts";

export type RateLimitRule = {
  bucket: string;
  limit: number;
  windowSeconds: number;
};

export type RateLimitDecision = {
  allowed: boolean;
  retryAfterSeconds: number;
};

export type RateLimitStore = (
  userId: string,
  rule: RateLimitRule,
) => Promise<RateLimitDecision>;

export type EnforceResult =
  | { ok: true }
  | { ok: false; response: Response };

export async function enforceRateLimits(
  userId: string,
  rules: RateLimitRule[],
  store: RateLimitStore,
): Promise<EnforceResult> {
  for (const rule of rules) {
    let decision: RateLimitDecision;
    try {
      decision = await store(userId, rule);
    } catch (_) {
      return {
        ok: false,
        response: errorResponse(503, "rate_limit_unavailable", "This feature is temporarily unavailable. Please try again shortly."),
      };
    }
    if (!decision.allowed) {
      const retry = Math.max(1, Math.ceil(decision.retryAfterSeconds));
      return {
        ok: false,
        response: errorResponse(
          429,
          "rate_limited",
          "You've reached the limit for now. Please try again later.",
          { "Retry-After": String(retry) },
        ),
      };
    }
  }
  return { ok: true };
}

/** Shape returned by the SQL function. */
export function decisionFromRpcRow(row: unknown): RateLimitDecision {
  const first = Array.isArray(row) ? row[0] : row;
  const record = (first ?? {}) as Record<string, unknown>;
  if (typeof record["allowed"] !== "boolean") {
    throw new Error("invalid_rate_limit_response");
  }
  const retry = Number(record["retry_after_seconds"] ?? 0);
  return {
    allowed: record["allowed"] === true,
    retryAfterSeconds: Number.isFinite(retry) ? retry : 60,
  };
}

/** In-memory store for tests and local development only. */
export function createMemoryRateLimitStore(now: () => number = () => Date.now()): RateLimitStore {
  const counts = new Map<string, number>();
  return (userId, rule) => {
    const windowStart = Math.floor(now() / 1000 / rule.windowSeconds) * rule.windowSeconds;
    const key = `${userId}|${rule.bucket}|${windowStart}`;
    const count = (counts.get(key) ?? 0) + 1;
    counts.set(key, count);
    const allowed = count <= rule.limit;
    const retry = allowed ? 0 : windowStart + rule.windowSeconds - Math.floor(now() / 1000);
    return Promise.resolve({ allowed, retryAfterSeconds: retry });
  };
}
