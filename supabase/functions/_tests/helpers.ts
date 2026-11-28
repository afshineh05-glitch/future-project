// Test helpers (Node test runner). No network, no real credentials.

export function base64Url(value: string): string {
  return btoa(value).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

/** Unsigned fake JWT; tests pair it with a fake verifier. */
export function fakeJwt(claims: Record<string, unknown>): string {
  return `${base64Url(JSON.stringify({ alg: "HS256", typ: "JWT" }))}.${base64Url(JSON.stringify(claims))}.c2ln`;
}

export function userToken(sub: string, extra: Record<string, unknown> = {}): string {
  return fakeJwt({ sub, role: "authenticated", ...extra });
}

export function anonToken(): string {
  return fakeJwt({ role: "anon", iss: "supabase" });
}

export function jsonRequest(
  body: unknown,
  token: string | null,
  extraHeaders: Record<string, string> = {},
): Request {
  const headers: Record<string, string> = { "Content-Type": "application/json", ...extraHeaders };
  if (token) headers["Authorization"] = `Bearer ${token}`;
  return new Request("http://localhost/fn", {
    method: "POST",
    headers,
    body: typeof body === "string" ? body : JSON.stringify(body),
  });
}

/** Verifier that accepts only the listed user ids. */
export function verifierFor(validIds: string[], lastSignInAt: string | null = null) {
  return async (token: string) => {
    const payload = JSON.parse(atob(token.split(".")[1].replace(/-/g, "+").replace(/_/g, "/")));
    return validIds.includes(payload.sub) ? { id: payload.sub as string, lastSignInAt } : null;
  };
}

export function bytesToBase64(bytes: Uint8Array): string {
  let s = "";
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s);
}

/** Minimal valid PNG header + IHDR + IDAT + IEND with a tEXt chunk. */
export function pngWithText(width: number, height: number, text: string): Uint8Array {
  const chunk = (type: string, data: Uint8Array) => {
    const out = new Uint8Array(12 + data.length);
    const len = data.length;
    out[0] = (len >>> 24) & 255; out[1] = (len >>> 16) & 255; out[2] = (len >>> 8) & 255; out[3] = len & 255;
    for (let i = 0; i < 4; i++) out[4 + i] = type.charCodeAt(i);
    out.set(data, 8);
    return out;
  };
  const ihdr = new Uint8Array(13);
  ihdr[0] = (width >>> 24) & 255; ihdr[1] = (width >>> 16) & 255; ihdr[2] = (width >>> 8) & 255; ihdr[3] = width & 255;
  ihdr[4] = (height >>> 24) & 255; ihdr[5] = (height >>> 16) & 255; ihdr[6] = (height >>> 8) & 255; ihdr[7] = height & 255;
  ihdr[8] = 8; ihdr[9] = 2;
  const parts = [
    new Uint8Array([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    chunk("IHDR", ihdr),
    chunk("tEXt", new TextEncoder().encode(text)),
    chunk("IDAT", new Uint8Array([1, 2, 3, 4])),
    chunk("IEND", new Uint8Array(0)),
  ];
  const total = parts.reduce((n, p) => n + p.length, 0);
  const out = new Uint8Array(total);
  let o = 0;
  for (const p of parts) { out.set(p, o); o += p.length; }
  return out;
}

/** Minimal JPEG: SOI, APP0, APP1(EXIF with GPS marker text), SOF0, SOS, data, EOI. */
export function jpegWithExif(width: number, height: number, exifText = "Exif\u0000\u0000GPSLatitude=43.65"): Uint8Array {
  const seg = (marker: number, data: number[]) => [0xff, marker, ((data.length + 2) >> 8) & 255, (data.length + 2) & 255, ...data];
  const app0 = seg(0xe0, [0x4a, 0x46, 0x49, 0x46, 0x00, 1, 1, 0, 0, 1, 0, 1, 0, 0]);
  const app1 = seg(0xe1, Array.from(new TextEncoder().encode(exifText)));
  const sof0 = seg(0xc0, [8, (height >> 8) & 255, height & 255, (width >> 8) & 255, width & 255, 1, 1, 0x11, 0]);
  const sos = seg(0xda, [1, 1, 0, 0, 0x3f, 0]);
  return new Uint8Array([0xff, 0xd8, ...app0, ...app1, ...sof0, ...sos, 0x12, 0x34, 0x56, 0xff, 0xd9]);
}

export type RecordedCall = { url: string; body: Record<string, unknown> };

/** Fake fetch that records calls and returns scripted responses per URL substring. */
export function scriptedFetch(script: Array<{ match: string; respond: () => Response | Promise<Response> }>) {
  const calls: RecordedCall[] = [];
  const impl = async (input: string | URL | Request, init?: RequestInit) => {
    const url = String(input);
    const body = init?.body ? JSON.parse(String(init.body)) : {};
    calls.push({ url, body });
    const index = script.findIndex((s) => url.includes(s.match));
    if (index < 0) throw new Error(`unexpected fetch ${url}`);
    const [entry] = script.splice(index, 1);
    return entry.respond();
  };
  return { fetch: impl as unknown as typeof fetch, calls };
}

export function okJson(body: unknown): Response {
  return new Response(JSON.stringify(body), { status: 200, headers: { "Content-Type": "application/json" } });
}

export function responsesOutput(obj: unknown): Response {
  return okJson({ output: [{ type: "message", content: [{ type: "output_text", text: JSON.stringify(obj) }] }] });
}
