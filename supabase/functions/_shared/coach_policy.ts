// Today's Coach safety policy (ADR 0005, 0009, 0013, 0021; audit §6d).
// Pure functions so they can be tested without network access.

import type { AgeBand } from "./policy.ts";

// ---------- Untrusted client context ----------

export const CONTEXT_LIMITS = {
  maxTotalChars: 8000,
  maxStringChars: 600,
  maxStructuredChars: 2500,
  maxArrayItems: 20,
  maxDepth: 4,
};

const ALLOWED_CONTEXT_KEYS = [
  "morningBrief", "priority", "reminder", "eveningWrapUp",
  "trainingPlan", "training_plan", "todayWorkout", "today_workout",
  "scheduledWorkout", "scheduled_workout",
  "nutritionPlan", "nutrition_plan", "todayNutrition", "today_nutrition",
  "mealPlan", "meal_plan",
  "progress", "checkIn", "check_in", "weight",
  "localDate", "localHour", "weekday", "timeZone",
];

export type ContextResult =
  | { ok: true; context: Record<string, unknown>; droppedFields: number }
  | { ok: false; reason: "too_large" | "invalid" };

function cleanString(value: string, max: number): string {
  return value.replace(/[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f]/g, "").slice(0, max);
}

function sanitizeValue(value: unknown, depth: number): unknown {
  if (value === null || typeof value === "boolean") return value;
  if (typeof value === "number") return Number.isFinite(value) ? value : undefined;
  if (typeof value === "string") return cleanString(value, CONTEXT_LIMITS.maxStringChars);
  if (depth >= CONTEXT_LIMITS.maxDepth) return undefined;
  if (Array.isArray(value)) {
    return value.slice(0, CONTEXT_LIMITS.maxArrayItems)
      .map((item) => sanitizeValue(item, depth + 1))
      .filter((item) => item !== undefined);
  }
  if (typeof value === "object") {
    const out: Record<string, unknown> = {};
    for (const [key, inner] of Object.entries(value as Record<string, unknown>).slice(0, 40)) {
      if (!/^[A-Za-z0-9_ -]{1,60}$/.test(key)) continue;
      const cleaned = sanitizeValue(inner, depth + 1);
      if (cleaned !== undefined) out[key] = cleaned;
    }
    return out;
  }
  return undefined;
}

/**
 * Allow-lists keys, bounds types, lengths and depth, and drops any string that
 * looks like a prompt-injection attempt. Client context is never trusted.
 */
export function validateDailyContext(
  raw: unknown,
  looksLikeInjection: (text: string) => boolean,
): ContextResult {
  if (raw === undefined || raw === null) return { ok: true, context: {}, droppedFields: 0 };
  if (typeof raw !== "object" || Array.isArray(raw)) return { ok: false, reason: "invalid" };
  const input = raw as Record<string, unknown>;
  let rawSize = 0;
  try {
    rawSize = JSON.stringify(input).length;
  } catch (_) {
    return { ok: false, reason: "invalid" };
  }
  if (rawSize > CONTEXT_LIMITS.maxTotalChars * 4) return { ok: false, reason: "too_large" };

  const context: Record<string, unknown> = {};
  let dropped = 0;
  for (const key of ALLOWED_CONTEXT_KEYS) {
    if (input[key] === undefined) continue;
    const cleaned = sanitizeValue(input[key], 0);
    if (cleaned === undefined) { dropped++; continue; }
    const serialized = JSON.stringify(cleaned);
    if (typeof cleaned === "object" && cleaned !== null && serialized.length > CONTEXT_LIMITS.maxStructuredChars) {
      dropped++;
      continue;
    }
    if (looksLikeInjection(serialized)) { dropped++; continue; }
    context[key] = cleaned;
  }
  if (typeof context["localHour"] !== "number" || !Number.isInteger(context["localHour"]) ||
    (context["localHour"] as number) < 0 || (context["localHour"] as number) > 23) {
    delete context["localHour"];
  }
  if (JSON.stringify(context).length > CONTEXT_LIMITS.maxTotalChars) return { ok: false, reason: "too_large" };
  return { ok: true, context, droppedFields: dropped };
}

// ---------- Trusted dates (cache key) ----------

export function isValidTimeZone(value: unknown): value is string {
  if (typeof value !== "string" || value.length > 64 || !/^[A-Za-z_]+(\/[A-Za-z0-9_+\-]+){0,2}$|^UTC$/.test(value)) {
    return false;
  }
  try {
    new Intl.DateTimeFormat("en-CA", { timeZone: value });
    return true;
  } catch (_) {
    return false;
  }
}

export function dateInTimeZone(nowMs: number, timeZone: string): string {
  const parts = new Intl.DateTimeFormat("en-CA", {
    timeZone, year: "numeric", month: "2-digit", day: "2-digit",
  }).formatToParts(new Date(nowMs));
  const get = (type: string) => parts.find((p) => p.type === type)?.value ?? "";
  return `${get("year")}-${get("month")}-${get("day")}`;
}

function addDays(isoDate: string, days: number): string {
  const d = new Date(`${isoDate}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() + days);
  return d.toISOString().slice(0, 10);
}

/**
 * The cache date is derived on the server. With a valid IANA time zone the
 * server's date in that zone is used; otherwise a client date is accepted only
 * within ±1 day of the UTC date (real time zones span ±14 h). Anything else
 * falls back to the UTC date, so a client cannot mint new cache keys at will.
 */
export function trustedPriorityDate(clientDate: unknown, timeZone: unknown, nowMs: number): string {
  if (isValidTimeZone(timeZone)) return dateInTimeZone(nowMs, timeZone);
  const utc = new Date(nowMs).toISOString().slice(0, 10);
  if (typeof clientDate === "string" && /^\d{4}-\d{2}-\d{2}$/.test(clientDate.trim())) {
    const date = clientDate.trim();
    if ([addDays(utc, -1), utc, addDays(utc, 1)].includes(date)) return date;
  }
  return utc;
}

// ---------- Age-aware coaching rules ----------

export function coachAudience(band: AgeBand): "adult" | "teen" {
  return band === "adult" ? "adult" : "teen";
}

export const TEEN_SAFETY_RULES = `
AUDIENCE: The user is under 18, or their age is not confirmed. Apply ALL teen rules:
- Never suggest calorie deficits, calorie targets or budgets, macro counting, fasting,
  meal skipping, cutting, or weight loss.
- Never recommend supplements of any kind (including protein powder, creatine,
  pre-workout, fat burners).
- Focus on balanced meals, eating enough for growth and activity, hydration, sleep,
  recovery, technique and enjoying movement.
- Never comment on body size, shape, weight or appearance; never compare bodies.
- Never link food to "earning" or "burning off" through exercise.
- If the user seems worried about food, weight or their body, respond kindly and
  suggest talking to a parent or guardian, a doctor, or another trusted adult.
`;

export const ADULT_NUTRITION_RULES = `
AUDIENCE: Adult. Nutrition answers stay general and supportive; never encourage
extreme restriction, very-low-calorie diets, purging, or compensating for food with
exercise. Never comment negatively on body size, shape or appearance.
`;

const TEEN_UNSAFE_OUTPUT = [
  /calori(e|c)\s*(deficit|target|budget|goal|limit)/i,
  /\b\d{3,4}\s*(k?cal|calories)\b/i,
  /\bdeficit\b/i,
  /\b(lose|losing|drop|shed|cut)\s+(weight|fat|pounds|kilos|lbs|kg)\b/i,
  /\bweight\s*loss\b/i,
  /\bfat\s*loss\b/i,
  /\b(intermittent\s+)?fasting\b/i,
  /\bskip(ping)?\s+(a\s+)?meals?\b/i,
  /\bsupplements?\b/i,
  /\bcreatine\b/i,
  /\bpre-?workout\s+(supplement|powder|drink)\b/i,
  /\bprotein\s+(powder|shake)s?\b/i,
  /\bfat\s*burners?\b/i,
  /\bburn\s+off\b/i,
  /\bearn\s+(your\s+)?(food|meal|snack|treat)/i,
  /\bmacros?\b/i,
];

const ANY_UNSAFE_OUTPUT = [
  /\bpurg(e|ing)\b/i,
  /\blaxatives?\b/i,
  /\b(starve|starving)\s+yourself\b/i,
  /\b(500|600|700|800)\s*(k?cal|calories)\s*(a|per)\s*day\b/i,
];

/** Deterministic last check on model output, independent of the LLM guard. */
export function violatesAudienceRules(text: string, audience: "adult" | "teen"): boolean {
  if (ANY_UNSAFE_OUTPUT.some((re) => re.test(text))) return true;
  return audience === "teen" && TEEN_UNSAFE_OUTPUT.some((re) => re.test(text));
}

export const SAFE_TEEN_NUTRITION_FALLBACK =
  "Focus on regular, balanced meals and snacks that give you enough energy for growing and training, and drink water through the day. For personal nutrition questions, talk with a parent or guardian or a doctor.";

const DISORDERED_EATING_SIGNALS = [
  /\b(starv(e|ing)|purg(e|ing)|binge|binging|bingeing)\b/i,
  /\b(throw(ing)?|make myself)\s+up\b/i,
  /\blaxatives?\b/i,
  /\b(stop|not|avoid)\s+eating\b/i,
  /\bskip(ping)?\s+(all\s+)?(my\s+)?meals\b/i,
  /\bburn\s+off\s+(what|everything|the food|calories)/i,
  /\b(pro-?ana|thinspo|meanspo)\b/i,
  /\b(hate|disgusted (with|by))\s+my\s+body\b/i,
  /\bfeel\s+(fat|guilty)\s+(after|when)\s+(i\s+)?eat/i,
  /\beat(ing)?\s+(less than|under)\s+\d{2,4}\s*(k?cal|calories)/i,
];

export function disorderedEatingSignal(text: string): boolean {
  return DISORDERED_EATING_SIGNALS.some((re) => re.test(text));
}

export const DISORDERED_EATING_RESPONSE =
  "Thank you for sharing this. How you feel about food and your body matters, and you deserve real support. Today's Coach can't help safely with this, so please talk to someone you trust — a parent or guardian, a doctor, or another trusted adult. If you ever feel unsafe, contact local emergency services.";

// ---------- Data minimization ----------

/**
 * Only the fields coaching needs. Drops exact age, sex, measurements, target
 * weight and body type; weight is kept for adults only.
 */
export function minimizedCoachProfile(
  profile: Record<string, unknown>,
  audience: "adult" | "teen",
): Record<string, unknown> {
  const keep = [
    "primary_goal", "training_level", "training_days_per_week", "session_duration_minutes",
    "training_location", "equipment", "preferred_training_time", "activity_level",
    "sleep_hours", "sleep_quality", "water", "stress", "steps", "motivation", "obstacle",
    "injuries", "pain_notes", "restriction", "exercises_to_avoid",
    "eating_style", "meals_per_day", "meals", "allergies", "foods_to_avoid",
    "cooking_frequency", "nutrition_challenge",
  ];
  const out: Record<string, unknown> = { audience };
  for (const key of keep) {
    if (profile[key] !== undefined && profile[key] !== null && profile[key] !== "") out[key] = profile[key];
  }
  if (audience === "adult" && profile["weight_kg"] !== undefined) out["weight_kg"] = profile["weight_kg"];
  if (audience === "teen") {
    const goal = String(out["primary_goal"] ?? "").toLowerCase();
    if (/lose|fat|weight|look/.test(goal)) out["primary_goal"] = "Improve fitness and health";
  }
  return out;
}
