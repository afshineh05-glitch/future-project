import { test } from "node:test";
import assert from "node:assert/strict";

import {
  createRecoveryHandler, DELETE_CONFIRMATION, loadKeks, unwrapKey, wrapKey,
  type ContentState, type EnvelopeRow, type RecoveryStore,
} from "../my-why-recovery-key/handler.ts";
import { createMemoryRateLimitStore } from "../_shared/rate_limit.ts";
import { anonToken, bytesToBase64, jsonRequest, userToken, verifierFor } from "./helpers.ts";

const silent = { info: () => {}, warn: () => {}, error: () => {} };
const KEK1 = bytesToBase64(new Uint8Array(32).fill(7));
const KEK2 = bytesToBase64(new Uint8Array(32).fill(9));
const NOW = 1_800_000_000;

/** Exact copy of the deployed (pre-fix) wrap logic, to prove compatibility. */
async function legacyWrap(key: Uint8Array, userId: string, kekB64: string): Promise<EnvelopeRow> {
  const raw = Uint8Array.from(atob(kekB64), (c) => c.charCodeAt(0));
  const kek = await crypto.subtle.importKey("raw", raw, { name: "AES-GCM" }, false, ["encrypt", "decrypt"]);
  const nonce = crypto.getRandomValues(new Uint8Array(12));
  const encrypted = new Uint8Array(await crypto.subtle.encrypt(
    { name: "AES-GCM", iv: nonce, additionalData: new TextEncoder().encode(`my-why:recovery:v1:${userId}`), tagLength: 128 },
    kek, key,
  ));
  return {
    wrapped_key_ciphertext: bytesToBase64(encrypted.slice(0, -16)),
    wrapped_key_nonce: bytesToBase64(nonce),
    wrapped_key_mac: bytesToBase64(encrypted.slice(-16)),
    wrapping_version: 1,
  };
}

function memoryStore(initial: Record<string, EnvelopeRow> = {}, content: Record<string, ContentState> = {}) {
  const envelopes = new Map(Object.entries(initial));
  const ops: string[] = [];
  const store: RecoveryStore = {
    getEnvelope: async (u) => { ops.push("get"); return envelopes.get(u) ?? null; },
    insertEnvelope: async (u, row) => { ops.push("insert"); if (envelopes.has(u)) return "conflict"; envelopes.set(u, row); return "inserted"; },
    deleteEnvelope: async (u) => { ops.push("delete"); envelopes.delete(u); },
    contentState: async (u) => content[u] ?? { hasAnyContent: false, hasV2Content: false },
  };
  return { store, envelopes, ops };
}

function handlerWith(store: RecoveryStore, env: Record<string, string> = { MY_WHY_RECOVERY_KEK_BASE64: KEK1 }) {
  return createRecoveryHandler({
    env: (n) => env[n],
    verifyToken: verifierFor(["u1", "u2"]),
    store,
    rateLimit: createMemoryRateLimitStore(() => 0),
    nowSeconds: () => NOW,
    randomKey: () => new Uint8Array(32).fill(1),
    logger: silent,
  });
}

const recent = (sub: string) => userToken(sub, { amr: [{ method: "password", timestamp: NOW - 60 }] });
const stale = (sub: string) => userToken(sub, { amr: [{ method: "password", timestamp: NOW - 86_000 }] });

test("existing production envelopes (old code) unwrap unchanged", async () => {
  const key = crypto.getRandomValues(new Uint8Array(32));
  const row = await legacyWrap(key, "u1", KEK1);
  const keks = loadKeks((n) => (n === "MY_WHY_RECOVERY_KEK_BASE64" ? KEK1 : undefined))!;
  assert.deepEqual(await unwrapKey(row, "u1", keks), key);
  await assert.rejects(unwrapKey(row, "u2", keks), "bound to its user");
});

test("versioned KEKs: new envelopes use the active version, old ones still open", async () => {
  const key = crypto.getRandomValues(new Uint8Array(32));
  const v1Row = await legacyWrap(key, "u1", KEK1);
  const env: Record<string, string> = { MY_WHY_RECOVERY_KEKS_JSON: JSON.stringify({ "1": KEK1, "2": KEK2 }), MY_WHY_RECOVERY_KEK_ACTIVE_VERSION: "2" };
  const keks = loadKeks((n) => env[n])!;
  const v2Row = await wrapKey(key, "u1", keks);
  assert.equal(v2Row.wrapping_version, 2);
  assert.deepEqual(await unwrapKey(v2Row, "u1", keks), key);
  assert.deepEqual(await unwrapKey(v1Row, "u1", keks), key);
  assert.equal(loadKeks(() => undefined), null);
  assert.equal(loadKeks((n) => (n === "MY_WHY_RECOVERY_KEK_BASE64" ? "short" : undefined)), null);
  assert.equal(loadKeks((n) => (n === "MY_WHY_RECOVERY_KEKS_JSON" ? '{"1":"' + KEK1 + '"}' : n === "MY_WHY_RECOVERY_KEK_ACTIVE_VERSION" ? "3" : undefined)), null);
});

test("anonymous, anon-key and invalid tokens are rejected", async () => {
  const { store, ops } = memoryStore();
  const h = handlerWith(store);
  assert.equal((await h(jsonRequest({ operation: "recover_or_create" }, null))).status, 401);
  assert.equal((await h(jsonRequest({ operation: "recover_or_create" }, anonToken()))).status, 401);
  assert.equal((await h(jsonRequest({ operation: "recover_or_create" }, userToken("intruder")))).status, 401);
  assert.equal(ops.length, 0);
});

test("missing or unknown operations never return a key or touch the store", async () => {
  const row = await legacyWrap(new Uint8Array(32).fill(3), "u1", KEK1);
  const { store, ops } = memoryStore({ u1: row });
  const h = handlerWith(store);
  for (const body of [{}, { operation: "" }, { operation: "give_me_key" }, { operation: 5 }, []]) {
    const res = await h(jsonRequest(body, recent("u1")));
    assert.equal(res.status, 400);
    assert.equal((await res.text()).includes("key_base64"), false);
  }
  assert.equal(ops.length, 0);
});

test("recovering an existing key requires a recent sign-in", async () => {
  const key = new Uint8Array(32).fill(4);
  const { store } = memoryStore({ u1: await legacyWrap(key, "u1", KEK1) });
  const h = handlerWith(store);
  const denied = await h(jsonRequest({ operation: "recover_or_create" }, stale("u1")));
  assert.equal(denied.status, 401);
  assert.equal((await denied.json()).code, "reauthentication_required");
  const noAmr = await h(jsonRequest({ operation: "recover_or_create" }, userToken("u1")));
  assert.equal(noAmr.status, 401);
  const ok = await h(jsonRequest({ operation: "recover_or_create" }, recent("u1")));
  assert.equal(ok.status, 200);
  assert.equal(ok.headers.get("Cache-Control"), "no-store, max-age=0");
  const body = await ok.json();
  assert.equal(body.envelope_status, "existing");
  assert.deepEqual(Uint8Array.from(atob(body.key_base64), (c) => c.charCodeAt(0)), key);
});

test("users cannot reach each other's envelopes", async () => {
  const { store } = memoryStore({ u1: await legacyWrap(new Uint8Array(32).fill(4), "u1", KEK1) });
  const h = handlerWith(store);
  const res = await h(jsonRequest({ operation: "recover_or_create" }, recent("u2")));
  const body = await res.json();
  assert.equal(body.envelope_status, "created");
  assert.notDeepEqual(Uint8Array.from(atob(body.key_base64), (c) => c.charCodeAt(0)), new Uint8Array(32).fill(4));
});

test("a new key is never silently created when v2 journal content exists", async () => {
  const { store, ops } = memoryStore({}, { u1: { hasAnyContent: true, hasV2Content: true } });
  const h = handlerWith(store);
  const res = await h(jsonRequest({ operation: "recover_or_create" }, recent("u1")));
  assert.equal(res.status, 409);
  assert.equal((await res.json()).code, "recovery_envelope_missing");
  assert.equal(ops.includes("insert"), false);
});

test("first key creation works for new users and for empty start-fresh rows", async () => {
  const { store, envelopes } = memoryStore({}, { u1: { hasAnyContent: true, hasV2Content: false } });
  const h = handlerWith(store);
  const res = await h(jsonRequest({ operation: "recover_or_create" }, stale("u1")));
  assert.equal(res.status, 200);
  assert.equal((await res.json()).envelope_status, "created");
  assert.ok(envelopes.has("u1"));
});

test("legacy key registration: validates input, registers, or returns the existing envelope key", async () => {
  const { store, envelopes } = memoryStore();
  const h = handlerWith(store);
  for (const bad of ["", "%%%", bytesToBase64(new Uint8Array(16))]) {
    const res = await h(jsonRequest({ operation: "register_legacy_key", legacy_key_base64: bad }, recent("u1")));
    assert.equal(res.status, 400);
  }
  const legacy = new Uint8Array(32).fill(8);
  const res = await h(jsonRequest({ operation: "register_legacy_key", legacy_key_base64: bytesToBase64(legacy) }, stale("u1")));
  assert.equal(res.status, 200);
  assert.equal((await res.json()).envelope_status, "registered");
  assert.ok(envelopes.has("u1"));

  // Envelope exists with a different key: the app needs that key to re-encrypt
  // v1 content (my_why_service.dart), so it is returned — but only after step-up.
  const other = new Uint8Array(32).fill(2);
  const stepUp = await h(jsonRequest({ operation: "register_legacy_key", legacy_key_base64: bytesToBase64(other) }, stale("u1")));
  assert.equal(stepUp.status, 401);
  const existing = await h(jsonRequest({ operation: "register_legacy_key", legacy_key_base64: bytesToBase64(other) }, recent("u1")));
  const body = await existing.json();
  assert.equal(body.envelope_status, "existing");
  assert.deepEqual(Uint8Array.from(atob(body.key_base64), (c) => c.charCodeAt(0)), legacy);
});

test("envelope deletion needs confirmation and is refused while content remains", async () => {
  const row = await legacyWrap(new Uint8Array(32).fill(5), "u1", KEK1);
  const withContent = memoryStore({ u1: row }, { u1: { hasAnyContent: true, hasV2Content: true } });
  const h1 = handlerWith(withContent.store);
  assert.equal((await h1(jsonRequest({ operation: "delete_envelope" }, recent("u1")))).status, 400);
  const refused = await h1(jsonRequest({ operation: "delete_envelope", confirm: DELETE_CONFIRMATION }, recent("u1")));
  assert.equal(refused.status, 409);
  assert.ok(withContent.envelopes.has("u1"));

  const empty = memoryStore({ u1: row });
  const h2 = handlerWith(empty.store);
  const ok = await h2(jsonRequest({ operation: "delete_envelope", confirm: DELETE_CONFIRMATION }, stale("u1")));
  assert.equal(ok.status, 200);
  assert.equal(empty.envelopes.has("u1"), false);
});

test("rate limiting and fail-closed limiter", async () => {
  const { store } = memoryStore();
  const limiter = createMemoryRateLimitStore(() => 0);
  const h = createRecoveryHandler({
    env: (n) => (n === "MY_WHY_RECOVERY_KEK_BASE64" ? KEK1 : n === "MY_WHY_RECOVERY_HOURLY_LIMIT" ? "2" : undefined),
    verifyToken: verifierFor(["u1"]), store, rateLimit: limiter, nowSeconds: () => NOW, logger: silent,
  });
  assert.equal((await h(jsonRequest({ operation: "recover_or_create" }, recent("u1")))).status, 200);
  assert.equal((await h(jsonRequest({ operation: "recover_or_create" }, recent("u1")))).status, 200);
  assert.equal((await h(jsonRequest({ operation: "recover_or_create" }, recent("u1")))).status, 429);

  const down = createRecoveryHandler({
    env: (n) => (n === "MY_WHY_RECOVERY_KEK_BASE64" ? KEK1 : undefined),
    verifyToken: verifierFor(["u1"]), store, rateLimit: async () => { throw new Error("db"); }, nowSeconds: () => NOW, logger: silent,
  });
  assert.equal((await down(jsonRequest({ operation: "recover_or_create" }, recent("u1")))).status, 503);
});

test("errors and logs never contain key material", async () => {
  const lines: string[] = [];
  const corrupt: EnvelopeRow = { wrapped_key_ciphertext: "AAAA", wrapped_key_nonce: "AAAA", wrapped_key_mac: "AAAA", wrapping_version: 1 };
  const { store } = memoryStore({ u1: corrupt });
  const h = createRecoveryHandler({
    env: (n) => (n === "MY_WHY_RECOVERY_KEK_BASE64" ? KEK1 : undefined),
    verifyToken: verifierFor(["u1"]), store, rateLimit: createMemoryRateLimitStore(), nowSeconds: () => NOW,
    logger: { info: (e) => lines.push(e), warn: (e) => lines.push(e), error: (e, f) => lines.push(e + JSON.stringify(f ?? {})) },
  });
  const res = await h(jsonRequest({ operation: "recover_or_create" }, recent("u1")));
  assert.equal(res.status, 500);
  const text = await res.text();
  assert.equal(text.includes(KEK1), false);
  assert.equal(lines.join(" ").includes(KEK1), false);
  assert.equal(lines.join(" ").includes("u1"), false);
});

test("missing KEK configuration fails closed", async () => {
  const { store } = memoryStore();
  const h = handlerWith(store, {});
  assert.equal((await h(jsonRequest({ operation: "recover_or_create" }, recent("u1")))).status, 503);
});
