// Age, consent and feature policy (ADR 0009, 0012, 0013).
// Age currently comes from the self-reported My Foundation profile; there is no
// verified age or consent record yet (see docs/BACKEND_AUDIT). Unknown age is
// always treated as NOT adult, so adult-only features fail closed.

export type AgeBand = "unknown" | "under13" | "age13" | "teen14to17" | "adult";

export function ageBandFromProfileAge(age: unknown): AgeBand {
  const value = typeof age === "string" && age.trim() !== "" ? Number(age) : age;
  if (typeof value !== "number" || !Number.isFinite(value)) return "unknown";
  const years = Math.floor(value);
  if (years < 0 || years > 120) return "unknown";
  if (years < 13) return "under13";
  if (years === 13) return "age13";
  if (years < 18) return "teen14to17";
  return "adult";
}

export function isAdult(band: AgeBand): boolean {
  return band === "adult";
}

export function isMinorOrUnknown(band: AgeBand): boolean {
  return band !== "adult";
}

/** ADR 0009: a 13-year-old needs verified parent/guardian consent. */
export function requiresParentalConsent(band: AgeBand): boolean {
  return band === "age13";
}

/** Reads a boolean feature switch from the environment. */
export function featureEnabled(
  env: (name: string) => string | undefined,
  name: string,
  defaultValue: boolean,
): boolean {
  const raw = env(name)?.trim().toLowerCase();
  if (raw === undefined || raw === "") return defaultValue;
  if (["1", "true", "on", "yes"].includes(raw)) return true;
  if (["0", "false", "off", "no"].includes(raw)) return false;
  return defaultValue;
}

export function positiveIntFromEnv(
  env: (name: string) => string | undefined,
  name: string,
  defaultValue: number,
  max: number,
): number {
  const parsed = Number(env(name));
  if (!Number.isFinite(parsed) || parsed < 1) return defaultValue;
  return Math.min(Math.floor(parsed), max);
}
