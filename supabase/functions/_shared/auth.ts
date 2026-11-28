// Authentication helpers. The legacy gateway JWT check accepts the public anon
// key, so every function must verify a real user session itself.

import { errorResponse } from "./http.ts";

export type VerifiedUser = {
  id: string;
  /** Seconds since epoch of the most recent interactive sign-in, if known. */
  authTimeSeconds: number | null;
};

/** Verifies an access token with Supabase Auth. Returns null when invalid. */
export type TokenVerifier = (accessToken: string) => Promise<
  { id: string; lastSignInAt?: string | null } | null
>;

export function extractBearerToken(req: Request): string | null {
  const header = req.headers.get("Authorization") ?? "";
  const match = header.match(/^Bearer\s+([A-Za-z0-9\-_=]+\.[A-Za-z0-9\-_=]+\.[A-Za-z0-9\-_.+/=]*)$/);
  return match ? match[1] : null;
}

function base64UrlDecode(segment: string): string | null {
  try {
    const normalized = segment.replace(/-/g, "+").replace(/_/g, "/");
    const padded = normalized + "=".repeat((4 - (normalized.length % 4)) % 4);
    const binary = atob(padded);
    const bytes = new Uint8Array(binary.length);
    for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
    return new TextDecoder().decode(bytes);
  } catch (_) {
    return null;
  }
}

/**
 * Decodes JWT claims WITHOUT verifying the signature. Only use the result after
 * the token has been verified by Supabase Auth (TokenVerifier).
 */
export function decodeJwtClaims(token: string): Record<string, unknown> | null {
  const parts = token.split(".");
  if (parts.length !== 3) return null;
  const json = base64UrlDecode(parts[1]);
  if (!json) return null;
  try {
    const value = JSON.parse(json);
    return typeof value === "object" && value !== null && !Array.isArray(value)
      ? value as Record<string, unknown>
      : null;
  } catch (_) {
    return null;
  }
}

/** Latest `amr` timestamp (interactive authentication time) in the claims. */
export function authTimeFromClaims(claims: Record<string, unknown>): number | null {
  const amr = claims["amr"];
  if (!Array.isArray(amr)) return null;
  let latest: number | null = null;
  for (const item of amr) {
    const ts = (item as Record<string, unknown> | null)?.["timestamp"];
    if (typeof ts === "number" && Number.isFinite(ts)) {
      latest = latest === null ? ts : Math.max(latest, ts);
    }
  }
  return latest;
}

export type RequireUserResult =
  | { ok: true; user: VerifiedUser }
  | { ok: false; response: Response };

/**
 * Requires a valid signed-in user session. Rejects missing tokens, anon/service
 * role keys and tokens that Supabase Auth does not accept.
 */
export async function requireUser(
  req: Request,
  verify: TokenVerifier,
): Promise<RequireUserResult> {
  const token = extractBearerToken(req);
  if (!token) {
    return { ok: false, response: errorResponse(401, "unauthenticated", "Please sign in to continue.") };
  }

  const claims = decodeJwtClaims(token);
  const role = claims?.["role"];
  if (!claims || role !== "authenticated" || typeof claims["sub"] !== "string") {
    return { ok: false, response: errorResponse(401, "unauthenticated", "Please sign in to continue.") };
  }

  let verified: { id: string; lastSignInAt?: string | null } | null = null;
  try {
    verified = await verify(token);
  } catch (_) {
    verified = null;
  }
  if (!verified || verified.id !== claims["sub"]) {
    return {
      ok: false,
      response: errorResponse(401, "invalid_session", "Your session is no longer valid. Please sign in again."),
    };
  }

  let authTime = authTimeFromClaims(claims);
  if (authTime === null && verified.lastSignInAt) {
    const parsed = Date.parse(verified.lastSignInAt);
    if (Number.isFinite(parsed)) authTime = Math.floor(parsed / 1000);
  }

  return { ok: true, user: { id: verified.id, authTimeSeconds: authTime } };
}

/** True when the user signed in interactively within `maxAgeSeconds`. */
export function isRecentAuthentication(
  user: VerifiedUser,
  nowSeconds: number,
  maxAgeSeconds: number,
): boolean {
  if (user.authTimeSeconds === null) return false;
  const age = nowSeconds - user.authTimeSeconds;
  return age >= -60 && age <= maxAgeSeconds;
}
