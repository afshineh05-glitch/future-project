import { test } from "node:test";
import assert from "node:assert/strict";

import { readJsonBody, jsonResponse } from "../_shared/http.ts";
import { requireUser, isRecentAuthentication, authTimeFromClaims } from "../_shared/auth.ts";
import { ageBandFromProfileAge, requiresParentalConsent, featureEnabled } from "../_shared/policy.ts";
import { enforceRateLimits, createMemoryRateLimitStore, decisionFromRpcRow } from "../_shared/rate_limit.ts";
import { resolveModel, withControlledRetry, fetchWithTimeout, TimeoutError, isReasoningModel } from "../_shared/ai.ts";
import { sanitizeLogFields } from "../_shared/log.ts";
import {
  decodeBase64Strict, detectImageFormat, readDimensions, stripImageMetadata, validateMealImage,
} from "../_shared/image.ts";
import { anonToken, userToken, verifierFor, jsonRequest, pngWithText, jpegWithExif, bytesToBase64 } from "./helpers.ts";

test("jsonResponse sets no-store headers", () => {
  const res = jsonResponse({ ok: true });
  assert.equal(res.headers.get("Cache-Control"), "no-store, max-age=0");
  assert.equal(res.headers.get("X-Content-Type-Options"), "nosniff");
});

test("readJsonBody rejects oversized and invalid bodies", async () => {
  const big = jsonRequest({ x: "a".repeat(2000) }, null);
  const r1 = await readJsonBody(big, 500);
  assert.equal(r1.ok, false);
  if (!r1.ok) assert.equal(r1.response.status, 413);
  const bad = jsonRequest("{not json", null);
  const r2 = await readJsonBody(bad, 500);
  assert.equal(r2.ok, false);
  if (!r2.ok) assert.equal(r2.response.status, 400);
  const good = await readJsonBody(jsonRequest({ a: 1 }, null), 500);
  assert.deepEqual(good.ok && good.value, { a: 1 });
});

test("requireUser rejects missing, anon, invalid and mismatched tokens", async () => {
  const verify = verifierFor(["user-1"]);
  const none = await requireUser(jsonRequest({}, null), verify);
  assert.equal(none.ok, false);
  const anon = await requireUser(jsonRequest({}, anonToken()), verify);
  assert.equal(anon.ok, false);
  if (!anon.ok) assert.equal(anon.response.status, 401);
  const unknown = await requireUser(jsonRequest({}, userToken("someone-else")), verify);
  assert.equal(unknown.ok, false);
  const garbage = await requireUser(jsonRequest({}, "not-a-jwt"), verify);
  assert.equal(garbage.ok, false);
  const throwing = await requireUser(jsonRequest({}, userToken("user-1")), async () => { throw new Error("x"); });
  assert.equal(throwing.ok, false);
  const ok = await requireUser(jsonRequest({}, userToken("user-1", { amr: [{ method: "password", timestamp: 1000 }] })), verify);
  assert.equal(ok.ok, true);
  if (ok.ok) assert.equal(ok.user.authTimeSeconds, 1000);
});

test("recent authentication uses amr, falls back to last sign-in, fails closed", () => {
  assert.equal(authTimeFromClaims({ amr: [{ timestamp: 5 }, { timestamp: 9 }] }), 9);
  assert.equal(isRecentAuthentication({ id: "u", authTimeSeconds: 1000 }, 1500, 1800), true);
  assert.equal(isRecentAuthentication({ id: "u", authTimeSeconds: 1000 }, 5000, 1800), false);
  assert.equal(isRecentAuthentication({ id: "u", authTimeSeconds: null }, 5000, 1800), false);
});

test("age bands fail closed for unknown values", () => {
  assert.equal(ageBandFromProfileAge(undefined), "unknown");
  assert.equal(ageBandFromProfileAge("abc"), "unknown");
  assert.equal(ageBandFromProfileAge(-3), "unknown");
  assert.equal(ageBandFromProfileAge(12), "under13");
  assert.equal(ageBandFromProfileAge(13), "age13");
  assert.equal(ageBandFromProfileAge("16"), "teen14to17");
  assert.equal(ageBandFromProfileAge(18), "adult");
  assert.equal(requiresParentalConsent("age13"), true);
  assert.equal(requiresParentalConsent("teen14to17"), false);
  assert.equal(featureEnabled(() => "off", "X", true), false);
  assert.equal(featureEnabled(() => undefined, "X", true), true);
});

test("rate limits block after the limit, fail closed on store errors, and count concurrent calls", async () => {
  const store = createMemoryRateLimitStore(() => 0);
  const rule = { bucket: "t", limit: 3, windowSeconds: 60 };
  const results = await Promise.all(Array.from({ length: 6 }, () => enforceRateLimits("u", [rule], store)));
  assert.equal(results.filter((r) => r.ok).length, 3);
  const blocked = results.find((r) => !r.ok);
  if (blocked && !blocked.ok) {
    assert.equal(blocked.response.status, 429);
    assert.ok(Number(blocked.response.headers.get("Retry-After")) >= 1);
  }
  const failing = await enforceRateLimits("u", [rule], async () => { throw new Error("db down"); });
  assert.equal(failing.ok, false);
  if (!failing.ok) assert.equal(failing.response.status, 503);
  assert.deepEqual(decisionFromRpcRow([{ allowed: false, retry_after_seconds: 42 }]), { allowed: false, retryAfterSeconds: 42 });
  assert.throws(() => decisionFromRpcRow([{}]));
});

test("model resolution rejects malformed values and defaults to gpt-5-mini", () => {
  assert.equal(resolveModel(() => undefined, "X"), "gpt-5-mini");
  assert.equal(resolveModel((n) => (n === "X" ? "gpt-4o-mini" : undefined), "X"), "gpt-4o-mini");
  assert.equal(resolveModel((n) => (n === "X" ? "bad model; drop" : undefined), "X"), "gpt-5-mini");
  assert.equal(isReasoningModel("gpt-5-mini"), true);
  assert.equal(isReasoningModel("gpt-4o-mini"), false);
});

test("controlled retry only retries retryable outcomes", async () => {
  let calls = 0;
  const fatal = await withControlledRetry(async () => { calls++; return { kind: "fatal" }; }, { maxAttempts: 3, delayMs: 0, sleep: async () => {} });
  assert.equal(fatal.ok, false);
  assert.equal(calls, 1);
  calls = 0;
  const exhausted = await withControlledRetry(async () => { calls++; return { kind: "retryable" }; }, { maxAttempts: 2, delayMs: 0, sleep: async () => {} });
  assert.equal(exhausted.ok, false);
  assert.equal(calls, 2);
  const capped = await withControlledRetry(async () => { calls++; return { kind: "retryable" }; }, { maxAttempts: 99, delayMs: 0, sleep: async () => {} });
  assert.equal(capped.ok, false);
});

test("fetchWithTimeout rejects with TimeoutError", async () => {
  const never = (() => new Promise<Response>(() => {})) as unknown as typeof fetch;
  await assert.rejects(fetchWithTimeout(never, "http://x", {}, 10), TimeoutError);
});

test("log sanitizer drops sensitive fields and truncates", () => {
  const safe = sanitizeLogFields({ userId: "u1", prompt: "p", status: 500, note: "a\nb".repeat(100) });
  assert.equal("userId" in safe, false);
  assert.equal("prompt" in safe, false);
  assert.equal(safe.status, 500);
  assert.ok(String(safe.note).length <= 120);
  assert.equal(String(safe.note).includes("\n"), false);
});

test("strict base64 decoding", () => {
  assert.equal(decodeBase64Strict("", 10).ok, false);
  assert.equal(decodeBase64Strict("abc", 10).ok, false);
  assert.equal(decodeBase64Strict("ab$=", 10).ok, false);
  assert.equal(decodeBase64Strict("data:image/png;base64,AAAA", 10).ok, false);
  const big = decodeBase64Strict("AAAAAAAA", 2);
  assert.equal(big.ok, false);
  if (!big.ok) assert.equal(big.reason, "too_large");
  assert.equal(decodeBase64Strict("AAAA", 10).ok, true);
});

test("format detection, dimensions and metadata stripping", () => {
  const png = pngWithText(640, 480, "GPS:43.6,-79.3");
  assert.equal(detectImageFormat(png), "png");
  assert.deepEqual(readDimensions(png, "png"), { width: 640, height: 480 });
  const strippedPng = stripImageMetadata(png, "png")!;
  assert.equal(new TextDecoder().decode(strippedPng).includes("GPS:43.6"), false);
  assert.equal(detectImageFormat(strippedPng), "png");

  const jpeg = jpegWithExif(800, 600);
  assert.equal(detectImageFormat(jpeg), "jpeg");
  assert.deepEqual(readDimensions(jpeg, "jpeg"), { width: 800, height: 600 });
  const strippedJpeg = stripImageMetadata(jpeg, "jpeg")!;
  assert.equal(new TextDecoder("latin1").decode(strippedJpeg).includes("GPSLatitude"), false);
  assert.deepEqual(readDimensions(strippedJpeg, "jpeg"), { width: 800, height: 600 });

  const svg = new TextEncoder().encode("<svg xmlns='http://www.w3.org/2000/svg'></svg>");
  assert.equal(detectImageFormat(svg), null);
});

test("validateMealImage enforces signature, MIME match, size and dimensions", () => {
  const ok = validateMealImage(bytesToBase64(jpegWithExif(800, 600)), "image/jpeg");
  assert.equal(ok.ok, true);
  const mismatch = validateMealImage(bytesToBase64(jpegWithExif(800, 600)), "image/png");
  assert.equal(mismatch.ok, false);
  const svg = validateMealImage(btoa("<svg></svg>xx"), "image/svg+xml");
  assert.equal(svg.ok, false);
  if (!svg.ok) assert.equal(svg.status, 415);
  const tiny = validateMealImage(bytesToBase64(pngWithText(10, 10, "x")), "image/png");
  assert.equal(tiny.ok, false);
  const huge = validateMealImage(bytesToBase64(pngWithText(9000, 100, "x")), "image/png");
  assert.equal(huge.ok, false);
  const tooBig = validateMealImage(bytesToBase64(jpegWithExif(800, 600)), "image/jpeg", { maxBytes: 20, minDimension: 1, maxDimension: 9000, maxPixels: 1e9 });
  assert.equal(tooBig.ok, false);
  if (!tooBig.ok) assert.equal(tooBig.status, 413);
  const notString = validateMealImage(42, "image/jpeg");
  assert.equal(notString.ok, false);
});
