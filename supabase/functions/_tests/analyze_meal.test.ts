import { test } from "node:test";
import assert from "node:assert/strict";

import { createAnalyzeMealHandler, validateNutritionOutput, type MealProfile } from "../analyze-meal/handler.ts";
import { createMemoryRateLimitStore } from "../_shared/rate_limit.ts";
import {
  anonToken, bytesToBase64, jpegWithExif, jsonRequest, okJson, responsesOutput, scriptedFetch, userToken, verifierFor,
} from "./helpers.ts";

const silent = { info: () => {}, warn: () => {}, error: () => {} };
const goodMeal = { meal_name: "Chicken rice bowl", calories: 620, protein: 40, carbs: 70, fat: 18, detected_foods: ["chicken", "rice"], confidence: 0.7 };
const validBody = () => ({ image_base64: bytesToBase64(jpegWithExif(800, 600)), mime_type: "image/jpeg" });

function setup(options: {
  profile?: MealProfile;
  env?: Record<string, string>;
  script?: Array<{ match: string; respond: () => Response | Promise<Response> }>;
  rateLimit?: Parameters<typeof createAnalyzeMealHandler>[0]["rateLimit"];
} = {}) {
  const env = { OPENAI_API_KEY: "test-key", ...(options.env ?? {}) };
  const scripted = scriptedFetch(options.script ?? [
    { match: "moderations", respond: () => okJson({ results: [{ flagged: false }] }) },
    { match: "responses", respond: () => responsesOutput(goodMeal) },
  ]);
  const handler = createAnalyzeMealHandler({
    env: (n) => (env as Record<string, string>)[n],
    verifyToken: verifierFor(["adult", "teen"]),
    loadProfile: async (id) => (options.profile !== undefined ? options.profile : id === "adult" ? { age: 30, isCompleted: true } : { age: 15, isCompleted: true }),
    rateLimit: options.rateLimit ?? createMemoryRateLimitStore(() => 0),
    fetch: scripted.fetch,
    sleep: async () => {},
    logger: silent,
  });
  return { handler, calls: scripted.calls };
}

test("anonymous and anon-key requests are rejected before any AI call", async () => {
  const { handler, calls } = setup();
  assert.equal((await handler(jsonRequest(validBody(), null))).status, 401);
  assert.equal((await handler(jsonRequest(validBody(), anonToken()))).status, 401);
  assert.equal((await handler(jsonRequest(validBody(), userToken("unknown-user")))).status, 401);
  assert.equal(calls.length, 0);
});

test("minors and unknown age are refused (adult-only feature)", async () => {
  const teen = setup();
  const res = await teen.handler(jsonRequest(validBody(), userToken("teen")));
  assert.equal(res.status, 403);
  assert.equal((await res.json()).code, "adult_only_feature");
  assert.equal(teen.calls.length, 0);

  const unknown = setup({ profile: null });
  const res2 = await unknown.handler(jsonRequest(validBody(), userToken("adult")));
  assert.equal(res2.status, 403);
  assert.equal((await res2.json()).code, "age_unverified");
});

test("successful analysis strips metadata, sends no personal data and sets store:false", async () => {
  const { handler, calls } = setup();
  const res = await handler(jsonRequest(validBody(), userToken("adult")));
  assert.equal(res.status, 200);
  const body = await res.json();
  assert.equal(body.success, true);
  assert.equal(body.analysis.is_estimate, true);
  assert.equal(res.headers.get("Cache-Control"), "no-store, max-age=0");

  const analysisCall = calls.find((c) => c.url.includes("responses"))!;
  assert.equal(analysisCall.body.store, false);
  assert.equal(analysisCall.body.model, "gpt-4o-mini", "production model unchanged by default");
  assert.equal(analysisCall.body.temperature, 0.2);
  const serialized = JSON.stringify(analysisCall.body);
  assert.equal(serialized.includes("adult"), false, "no user id in AI request");
  const dataUrl = (analysisCall.body.input as any[])[1].content[1].image_url as string;
  const forwarded = atob(dataUrl.split(",")[1]);
  assert.equal(forwarded.includes("GPSLatitude"), false, "EXIF/GPS removed");
});

test("model is configurable from the environment", async () => {
  const { handler, calls } = setup({ env: { OPENAI_MEAL_ANALYSIS_MODEL: "gpt-5-mini" } });
  await handler(jsonRequest(validBody(), userToken("adult")));
  const call = calls.find((c) => c.url.includes("responses"))!;
  assert.equal(call.body.model, "gpt-5-mini");
  assert.equal("temperature" in call.body, false);
  assert.deepEqual(call.body.reasoning, { effort: "low" });
});

test("malformed images are rejected without AI calls", async () => {
  const { handler, calls } = setup();
  const cases: Array<[unknown, number]> = [
    [{ image_base64: "not base64!!", mime_type: "image/jpeg" }, 400],
    [{ image_base64: btoa("<svg>hello</svg>"), mime_type: "image/svg+xml" }, 415],
    [{ image_base64: bytesToBase64(jpegWithExif(800, 600)), mime_type: "image/png" }, 400],
    [{ image_base64: bytesToBase64(jpegWithExif(20, 20)), mime_type: "image/jpeg" }, 400],
    [{ mime_type: "image/jpeg" }, 400],
    ["[1,2,3]", 400],
  ];
  for (const [body, status] of cases) {
    const res = await handler(jsonRequest(body, userToken("adult")));
    assert.equal(res.status, status, JSON.stringify(body).slice(0, 60));
  }
  assert.equal(calls.length, 0);
});

test("oversized request bodies are rejected", async () => {
  const { handler } = setup();
  const req = jsonRequest(validBody(), userToken("adult"), { "Content-Length": String(50 * 1024 * 1024) });
  assert.equal((await handler(req)).status, 413);
});

test("rate limit blocks repeated scans and the limiter fails closed", async () => {
  const store = createMemoryRateLimitStore(() => 0);
  for (let i = 0; i < 5; i++) {
    const { handler } = setup({ rateLimit: store });
    assert.equal((await handler(jsonRequest(validBody(), userToken("adult")))).status, 200);
  }
  const { handler, calls } = setup({ rateLimit: store });
  const res = await handler(jsonRequest(validBody(), userToken("adult")));
  assert.equal(res.status, 429);
  assert.equal(calls.length, 0);

  const down = setup({ rateLimit: async () => { throw new Error("db"); } });
  assert.equal((await down.handler(jsonRequest(validBody(), userToken("adult")))).status, 503);
});

test("flagged images and moderation failures stop before analysis", async () => {
  const flagged = setup({ script: [{ match: "moderations", respond: () => okJson({ results: [{ flagged: true }] }) }] });
  const res = await flagged.handler(jsonRequest(validBody(), userToken("adult")));
  assert.equal(res.status, 422);
  assert.equal(flagged.calls.some((c) => c.url.includes("responses")), false);

  const failing = setup({ script: [{ match: "moderations", respond: () => new Response("{}", { status: 500 }) }] });
  assert.equal((await failing.handler(jsonRequest(validBody(), userToken("adult")))).status, 503);
});

test("transient provider failures retry once; refusals and invalid output never retry", async () => {
  const transient = setup({ script: [
    { match: "moderations", respond: () => okJson({ results: [{ flagged: false }] }) },
    { match: "responses", respond: () => new Response("{}", { status: 503 }) },
    { match: "responses", respond: () => new Response("{}", { status: 503 }) },
  ] });
  const r1 = await transient.handler(jsonRequest(validBody(), userToken("adult")));
  assert.equal(r1.status, 503);
  assert.equal(transient.calls.filter((c) => c.url.includes("responses")).length, 2);

  const refusal = setup({ script: [
    { match: "moderations", respond: () => okJson({ results: [{ flagged: false }] }) },
    { match: "responses", respond: () => okJson({ output: [{ type: "message", content: [{ type: "refusal", refusal: "no" }] }] }) },
  ] });
  const r2 = await refusal.handler(jsonRequest(validBody(), userToken("adult")));
  assert.equal(r2.status, 422);
  assert.equal(refusal.calls.filter((c) => c.url.includes("responses")).length, 1);

  const implausible = setup({ script: [
    { match: "moderations", respond: () => okJson({ results: [{ flagged: false }] }) },
    { match: "responses", respond: () => responsesOutput({ ...goodMeal, calories: 100000 }) },
  ] });
  const r3 = await implausible.handler(jsonRequest(validBody(), userToken("adult")));
  assert.equal(r3.status, 422);
  assert.equal(implausible.calls.filter((c) => c.url.includes("responses")).length, 1);
});

test("provider errors are not leaked to the client", async () => {
  const { handler } = setup({ script: [
    { match: "moderations", respond: () => okJson({ results: [{ flagged: false }] }) },
    { match: "responses", respond: () => new Response(JSON.stringify({ error: { message: "Incorrect API key provided: sk-abc" } }), { status: 401 }) },
  ] });
  const res = await handler(jsonRequest(validBody(), userToken("adult")));
  const text = await res.text();
  assert.equal(text.includes("sk-abc"), false);
  assert.equal(text.toLowerCase().includes("api key"), false);
});

test("missing configuration and disabled feature return generic 503", async () => {
  const off = setup({ env: { ANALYZE_MEAL_ENABLED: "false" } });
  assert.equal((await off.handler(jsonRequest(validBody(), userToken("adult")))).status, 503);
  const noKeyHandler = createAnalyzeMealHandler({
    env: () => undefined, verifyToken: verifierFor(["adult"]), loadProfile: async () => ({ age: 30, isCompleted: true }),
    rateLimit: createMemoryRateLimitStore(), fetch: (async () => { throw new Error("no"); }) as unknown as typeof fetch, logger: silent,
  });
  const res = await noKeyHandler(jsonRequest(validBody(), userToken("adult")));
  assert.equal(res.status, 503);
  assert.equal((await res.text()).includes("OPENAI_API_KEY"), false);
});

test("nutrition output validation", () => {
  assert.ok(validateNutritionOutput(goodMeal));
  assert.equal(validateNutritionOutput({ ...goodMeal, calories: -1 }), null);
  assert.equal(validateNutritionOutput({ ...goodMeal, protein: 900 }), null);
  assert.equal(validateNutritionOutput({ ...goodMeal, calories: 3000, protein: 10, carbs: 10, fat: 5 }), null);
  assert.equal(validateNutritionOutput({ ...goodMeal, calories: 0 }), null);
  const notMeal = validateNutritionOutput({ meal_name: "Not a meal", calories: 0, protein: 0, carbs: 0, fat: 0, detected_foods: [], confidence: 0 });
  assert.equal(notMeal?.meal_name, "Not a meal");
  const long = validateNutritionOutput({ ...goodMeal, meal_name: "x".repeat(500), detected_foods: Array(50).fill("rice\u0007") });
  assert.equal(long!.meal_name.length, 80);
  assert.equal(long!.detected_foods.length, 20);
  assert.equal(long!.detected_foods[0], "rice");
});
