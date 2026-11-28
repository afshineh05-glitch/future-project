// Safe structured logging. Only short primitive fields are written; objects,
// model payloads, prompts, images, keys and user identifiers are never logged.

export type LogValue = string | number | boolean | null | undefined;

const MAX_FIELD_LENGTH = 120;
const BLOCKED_FIELD = /user|email|token|key|secret|prompt|image|payload|answer|question|content/i;

export function sanitizeLogFields(
  fields: Record<string, LogValue>,
): Record<string, string | number | boolean | null> {
  const safe: Record<string, string | number | boolean | null> = {};
  for (const [name, value] of Object.entries(fields)) {
    if (BLOCKED_FIELD.test(name)) continue;
    if (value === undefined) continue;
    if (typeof value === "string") {
      safe[name] = value.replace(/[\r\n\t]+/g, " ").slice(0, MAX_FIELD_LENGTH);
    } else {
      safe[name] = value;
    }
  }
  return safe;
}

export type Logger = {
  info: (event: string, fields?: Record<string, LogValue>) => void;
  warn: (event: string, fields?: Record<string, LogValue>) => void;
  error: (event: string, fields?: Record<string, LogValue>) => void;
};

export function createLogger(
  scope: string,
  sink: (level: string, line: string) => void = (level, line) => {
    if (level === "error") console.error(line);
    else if (level === "warn") console.warn(line);
    else console.info(line);
  },
): Logger {
  const write = (level: string, event: string, fields: Record<string, LogValue> = {}) => {
    sink(level, JSON.stringify({ scope, event, ...sanitizeLogFields(fields) }));
  };
  return {
    info: (event, fields) => write("info", event, fields),
    warn: (event, fields) => write("warn", event, fields),
    error: (event, fields) => write("error", event, fields),
  };
}

/** Error class name only: messages can contain provider or personal text. */
export function errorKind(error: unknown): string {
  if (error instanceof Error) return error.name || "Error";
  return typeof error;
}
