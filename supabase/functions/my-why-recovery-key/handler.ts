// my-why-recovery-key request handler (pure, dependency-injected).
// Hardened per docs/BACKEND_AUDIT_2026-11-26.md §6c while staying compatible
// with every existing envelope (AES-GCM, v1 associated data unchanged).

import { errorResponse, isPlainObject, jsonResponse, preflightResponse, readJsonBody } from "../_shared/http.ts";
import { isRecentAuthentication, requireUser, type TokenVerifier, type VerifiedUser } from "../_shared/auth.ts";
import { enforceRateLimits, type RateLimitStore } from "../_shared/rate_limit.ts";
import { positiveIntFromEnv } from "../_shared/policy.ts";
import { decodeBase64Strict, encodeBase64 } from "../_shared/image.ts";
import { createLogger, errorKind, type Logger } from "../_shared/log.ts";

export const OPERATIONS = ["recover_or_create", "register_legacy_key", "delete_envelope"] as const;
export type Operation = typeof OPERATIONS[number];

export const DELETE_CONFIRMATION = "DELETE_MY_WHY_RECOVERY_ENVELOPE";

export type EnvelopeRow = {
  wrapped_key_ciphertext: string;
  wrapped_key_nonce: string;
  wrapped_key_mac: string;
  wrapping_version: number;
};

export type ContentState = {
  /** Any My Why entry or voice recording exists (any encryption version). */
  hasAnyContent: boolean;
  /** Content encrypted with a recovery (v2) key exists. */
  hasV2Content: boolean;
};

export type RecoveryStore = {
  getEnvelope: (userId: string) => Promise<EnvelopeRow | null>;
  /** Returns "conflict" when an envelope already exists (unique user_id). */
  insertEnvelope: (userId: string, row: EnvelopeRow) => Promise<"inserted" | "conflict">;
  deleteEnvelope: (userId: string) => Promise<void>;
  contentState: (userId: string) => Promise<ContentState>;
};

export type RecoveryDeps = {
  env: (name: string) => string | undefined;
  verifyToken: TokenVerifier;
  store: RecoveryStore;
  rateLimit: RateLimitStore;
  nowSeconds?: () => number;
  randomKey?: () => Uint8Array;
  logger?: Logger;
};

// ---------- Key-encryption keys (versioned, backward compatible) ----------

export type KekSet = { active: number; keys: Map<number, Uint8Array> };

export function loadKeks(env: (name: string) => string | undefined): KekSet | null {
  const keys = new Map<number, Uint8Array>();
  const json = env("MY_WHY_RECOVERY_KEKS_JSON")?.trim();
  if (json) {
    let parsed: unknown;
    try {
      parsed = JSON.parse(json);
    } catch (_) {
      return null;
    }
    if (!isPlainObject(parsed)) return null;
    for (const [version, value] of Object.entries(parsed)) {
      const n = Number(version);
      if (!Number.isInteger(n) || n < 1 || n > 100 || typeof value !== "string") return null;
      const decoded = decodeBase64Strict(value.trim(), 64);
      if (!decoded.ok || decoded.bytes.length !== 32) return null;
      keys.set(n, decoded.bytes);
    }
  }
  const legacy = env("MY_WHY_RECOVERY_KEK_BASE64")?.trim();
  if (legacy && !keys.has(1)) {
    const decoded = decodeBase64Strict(legacy, 64);
    if (!decoded.ok || decoded.bytes.length !== 32) return null;
    keys.set(1, decoded.bytes);
  }
  if (keys.size === 0) return null;
  const activeRaw = env("MY_WHY_RECOVERY_KEK_ACTIVE_VERSION")?.trim();
  const active = activeRaw ? Number(activeRaw) : 1;
  if (!Number.isInteger(active) || !keys.has(active)) return null;
  return { active, keys };
}

/** Associated data binds an envelope to its user and KEK version. v1 is unchanged. */
export function associatedData(userId: string, version: number): Uint8Array {
  return new TextEncoder().encode(`my-why:recovery:v${version}:${userId}`);
}

async function importKek(raw: Uint8Array): Promise<CryptoKey> {
  return crypto.subtle.importKey("raw", raw, { name: "AES-GCM" }, false, ["encrypt", "decrypt"]);
}

export async function wrapKey(key: Uint8Array, userId: string, keks: KekSet): Promise<EnvelopeRow> {
  const nonce = crypto.getRandomValues(new Uint8Array(12));
  const encrypted = new Uint8Array(await crypto.subtle.encrypt(
    { name: "AES-GCM", iv: nonce, additionalData: associatedData(userId, keks.active), tagLength: 128 },
    await importKek(keks.keys.get(keks.active)!),
    key,
  ));
  return {
    wrapped_key_ciphertext: encodeBase64(encrypted.slice(0, -16)),
    wrapped_key_nonce: encodeBase64(nonce),
    wrapped_key_mac: encodeBase64(encrypted.slice(-16)),
    wrapping_version: keks.active,
  };
}

export async function unwrapKey(row: EnvelopeRow, userId: string, keks: KekSet): Promise<Uint8Array> {
  const version = Number(row.wrapping_version ?? 1);
  const kek = keks.keys.get(version);
  if (!kek) throw new Error("kek_version_unavailable");
  const cipher = decodeBase64Strict(String(row.wrapped_key_ciphertext), 1024);
  const mac = decodeBase64Strict(String(row.wrapped_key_mac), 64);
  const nonce = decodeBase64Strict(String(row.wrapped_key_nonce), 64);
  if (!cipher.ok || !mac.ok || !nonce.ok) throw new Error("envelope_corrupt");
  const combined = new Uint8Array(cipher.bytes.length + mac.bytes.length);
  combined.set(cipher.bytes);
  combined.set(mac.bytes, cipher.bytes.length);
  const key = new Uint8Array(await crypto.subtle.decrypt(
    { name: "AES-GCM", iv: nonce.bytes, additionalData: associatedData(userId, version), tagLength: 128 },
    await importKek(kek),
    combined,
  ));
  if (key.length !== 32) throw new Error("invalid_recovered_key");
  return key;
}

function constantTimeEqual(a: Uint8Array, b: Uint8Array): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a[i] ^ b[i];
  return diff === 0;
}

// ---------- Handler ----------

const REAUTH_MESSAGE = "For your privacy, please sign in again to unlock My Why on this device.";

export function createRecoveryHandler(deps: RecoveryDeps): (req: Request) => Promise<Response> {
  const log = deps.logger ?? createLogger("my-why-recovery-key");
  const nowSeconds = deps.nowSeconds ?? (() => Math.floor(Date.now() / 1000));
  const randomKey = deps.randomKey ?? (() => crypto.getRandomValues(new Uint8Array(32)));

  const keyResponse = (key: Uint8Array, envelopeStatus: "existing" | "created" | "registered") =>
    jsonResponse({ key_base64: encodeBase64(key), envelope_status: envelopeStatus });

  return async (req: Request): Promise<Response> => {
    if (req.method === "OPTIONS") return preflightResponse();
    if (req.method !== "POST") return errorResponse(405, "method_not_allowed", "Method not allowed.");

    try {
      // 1. Authenticate the user session (anon key rejected).
      const auth = await requireUser(req, deps.verifyToken);
      if (!auth.ok) return auth.response;
      const user: VerifiedUser = auth.user;

      // 2. Validate the operation BEFORE any key is read, created or returned.
      const body = await readJsonBody(req, 4096);
      if (!body.ok) return body.response;
      if (!isPlainObject(body.value)) return errorResponse(400, "invalid_request", "Invalid request.");
      const operation = body.value["operation"];
      if (typeof operation !== "string" || !(OPERATIONS as readonly string[]).includes(operation)) {
        return errorResponse(400, "unsupported_operation", "Unsupported recovery operation.");
      }

      let legacyKey: Uint8Array | null = null;
      if (operation === "register_legacy_key") {
        const raw = body.value["legacy_key_base64"];
        const decoded = typeof raw === "string" ? decodeBase64Strict(raw.trim(), 64) : null;
        if (!decoded || !decoded.ok || decoded.bytes.length !== 32) {
          return errorResponse(400, "invalid_legacy_key", "Invalid legacy key.");
        }
        legacyKey = decoded.bytes;
      }
      if (operation === "delete_envelope" && body.value["confirm"] !== DELETE_CONFIRMATION) {
        return errorResponse(400, "confirmation_required", "Deleting My Why recovery requires confirmation.");
      }

      // 3. Rate limits (atomic, fail closed).
      const rules = operation === "delete_envelope"
        ? [{ bucket: "my_why_recovery_delete", limit: positiveIntFromEnv(deps.env, "MY_WHY_RECOVERY_DELETE_DAILY_LIMIT", 5, 50), windowSeconds: 86_400 }]
        : [{ bucket: "my_why_recovery", limit: positiveIntFromEnv(deps.env, "MY_WHY_RECOVERY_HOURLY_LIMIT", 10, 100), windowSeconds: 3_600 }];
      const limited = await enforceRateLimits(user.id, rules, deps.rateLimit);
      if (!limited.ok) return limited.response;

      const keks = loadKeks(deps.env);
      if (!keks) {
        log.error("not_configured");
        return errorResponse(503, "not_configured", "Recovery service is not configured.");
      }

      const reauthWindow = positiveIntFromEnv(deps.env, "MY_WHY_RECOVERY_REAUTH_SECONDS", 1800, 86_400);
      const recentlyAuthenticated = isRecentAuthentication(user, nowSeconds(), reauthWindow);
      const requireRecentAuth = () => errorResponse(401, "reauthentication_required", REAUTH_MESSAGE);

      // 4. Delete: explicit confirmation + no remaining My Why content, so the
      //    deletion can never make encrypted journal data unreadable.
      if (operation === "delete_envelope") {
        const content = await deps.store.contentState(user.id);
        if (content.hasAnyContent) {
          return errorResponse(409, "content_remaining", "Delete your My Why content before removing its recovery key.");
        }
        await deps.store.deleteEnvelope(user.id);
        return jsonResponse({ deleted: true });
      }

      const existing = await deps.store.getEnvelope(user.id);

      // 5. Returning an existing key requires a recent sign-in (step-up).
      if (existing) {
        if (!recentlyAuthenticated) return requireRecentAuth();
        const key = await unwrapKey(existing, user.id, keks);
        // register_legacy_key with an existing envelope returns the envelope key
        // on purpose: the app re-encrypts v1 content with it (my_why_service.dart).
        return keyResponse(key, "existing");
      }

      // 6. No envelope: never silently create a new key when v2 content exists.
      const content = await deps.store.contentState(user.id);
      if (content.hasV2Content) {
        log.warn("envelope_missing_with_content");
        return errorResponse(409, "recovery_envelope_missing", "My Why recovery data is missing. Your journal has not been changed. Please contact support.");
      }

      const newKey = operation === "register_legacy_key" ? legacyKey! : randomKey();
      if (newKey.length !== 32) throw new Error("invalid_new_key");
      const inserted = await deps.store.insertEnvelope(user.id, await wrapKey(newKey, user.id, keks));
      if (inserted === "inserted") {
        return keyResponse(newKey, operation === "register_legacy_key" ? "registered" : "created");
      }

      // Race: another device created the envelope first.
      const raced = await deps.store.getEnvelope(user.id);
      if (!raced) throw new Error("envelope_race_unresolved");
      const racedKey = await unwrapKey(raced, user.id, keks);
      if (legacyKey && constantTimeEqual(racedKey, legacyKey)) return keyResponse(racedKey, "registered");
      if (!recentlyAuthenticated) return requireRecentAuth();
      return keyResponse(racedKey, "existing");
    } catch (error) {
      log.error("recovery_failed", { kind: errorKind(error) });
      return errorResponse(500, "recovery_failed", "My Why key recovery failed.");
    }
  };
}
