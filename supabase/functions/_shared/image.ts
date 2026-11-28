// Image validation and metadata stripping for meal photos (ADR 0017).
// Supports JPEG, PNG and WebP only. Detection uses file signatures (magic
// bytes), never the client-supplied MIME type alone.

export type ImageFormat = "jpeg" | "png" | "webp";

export const MIME_BY_FORMAT: Record<ImageFormat, string> = {
  jpeg: "image/jpeg",
  png: "image/png",
  webp: "image/webp",
};

export type ImageLimits = {
  maxBytes: number;
  minDimension: number;
  maxDimension: number;
  maxPixels: number;
};

export const DEFAULT_IMAGE_LIMITS: ImageLimits = {
  maxBytes: 8 * 1024 * 1024,
  minDimension: 64,
  maxDimension: 8192,
  maxPixels: 40_000_000,
};

const BASE64_PATTERN = /^[A-Za-z0-9+/]*={0,2}$/;

export type DecodeResult =
  | { ok: true; bytes: Uint8Array }
  | { ok: false; reason: "invalid_base64" | "too_large" | "empty" };

/** Strict standard base64 (no data: prefix, no whitespace, correct padding). */
export function decodeBase64Strict(input: string, maxBytes: number): DecodeResult {
  if (input.length === 0) return { ok: false, reason: "empty" };
  if (input.length % 4 !== 0 || !BASE64_PATTERN.test(input)) {
    return { ok: false, reason: "invalid_base64" };
  }
  const padding = input.endsWith("==") ? 2 : input.endsWith("=") ? 1 : 0;
  const decodedLength = (input.length / 4) * 3 - padding;
  if (decodedLength > maxBytes) return { ok: false, reason: "too_large" };
  try {
    const binary = atob(input);
    const bytes = new Uint8Array(binary.length);
    for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
    return bytes.length === 0 ? { ok: false, reason: "empty" } : { ok: true, bytes };
  } catch (_) {
    return { ok: false, reason: "invalid_base64" };
  }
}

export function encodeBase64(bytes: Uint8Array): string {
  let binary = "";
  for (let i = 0; i < bytes.length; i += 0x8000) {
    binary += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
  }
  return btoa(binary);
}

function ascii(bytes: Uint8Array, offset: number, length: number): string {
  if (offset + length > bytes.length) return "";
  return String.fromCharCode(...bytes.subarray(offset, offset + length));
}

function u16be(b: Uint8Array, o: number): number {
  return (b[o] << 8) | b[o + 1];
}

function u32be(b: Uint8Array, o: number): number {
  return ((b[o] << 24) >>> 0) + (b[o + 1] << 16) + (b[o + 2] << 8) + b[o + 3];
}

function u32le(b: Uint8Array, o: number): number {
  return b[o] + (b[o + 1] << 8) + (b[o + 2] << 16) + ((b[o + 3] << 24) >>> 0);
}

function u24le(b: Uint8Array, o: number): number {
  return b[o] + (b[o + 1] << 8) + (b[o + 2] << 16);
}

export function detectImageFormat(bytes: Uint8Array): ImageFormat | null {
  if (bytes.length >= 3 && bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff) return "jpeg";
  if (
    bytes.length >= 8 && bytes[0] === 0x89 && bytes[1] === 0x50 && bytes[2] === 0x4e &&
    bytes[3] === 0x47 && bytes[4] === 0x0d && bytes[5] === 0x0a && bytes[6] === 0x1a && bytes[7] === 0x0a
  ) return "png";
  if (bytes.length >= 12 && ascii(bytes, 0, 4) === "RIFF" && ascii(bytes, 8, 4) === "WEBP") return "webp";
  return null;
}

export type Dimensions = { width: number; height: number };

export function readDimensions(bytes: Uint8Array, format: ImageFormat): Dimensions | null {
  if (format === "png") {
    if (bytes.length < 24 || ascii(bytes, 12, 4) !== "IHDR") return null;
    return { width: u32be(bytes, 16), height: u32be(bytes, 20) };
  }
  if (format === "jpeg") {
    let o = 2;
    while (o + 4 <= bytes.length) {
      if (bytes[o] !== 0xff) return null;
      const marker = bytes[o + 1];
      if (marker === 0xff) { o += 1; continue; }
      if (marker === 0xd8 || (marker >= 0xd0 && marker <= 0xd7) || marker === 0x01) { o += 2; continue; }
      if (marker === 0xd9 || marker === 0xda) return null;
      const length = u16be(bytes, o + 2);
      if (length < 2 || o + 2 + length > bytes.length) return null;
      const isSof = marker >= 0xc0 && marker <= 0xcf && marker !== 0xc4 && marker !== 0xc8 && marker !== 0xcc;
      if (isSof) {
        if (length < 7) return null;
        return { height: u16be(bytes, o + 5), width: u16be(bytes, o + 7) };
      }
      o += 2 + length;
    }
    return null;
  }
  // WebP
  if (bytes.length < 30) return null;
  const chunk = ascii(bytes, 12, 4);
  if (chunk === "VP8X") {
    return { width: u24le(bytes, 24) + 1, height: u24le(bytes, 27) + 1 };
  }
  if (chunk === "VP8 ") {
    if (bytes[23] !== 0x9d || bytes[24] !== 0x01 || bytes[25] !== 0x2a) return null;
    return {
      width: (bytes[26] | (bytes[27] << 8)) & 0x3fff,
      height: (bytes[28] | (bytes[29] << 8)) & 0x3fff,
    };
  }
  if (chunk === "VP8L") {
    if (bytes[20] !== 0x2f) return null;
    const b = u32le(bytes, 21);
    return { width: (b & 0x3fff) + 1, height: ((b >>> 14) & 0x3fff) + 1 };
  }
  return null;
}

const JPEG_STRIP_MARKERS = new Set([
  0xe1, // APP1: EXIF / XMP (GPS lives here)
  0xe3, 0xe4, 0xe5, 0xe6, 0xe7, 0xe8, 0xe9, 0xea, 0xeb, 0xec,
  0xed, // APP13: IPTC / Photoshop
  0xef,
  0xfe, // COM: comments
]);

const PNG_STRIP_CHUNKS = new Set(["eXIf", "tEXt", "zTXt", "iTXt", "tIME"]);
const WEBP_STRIP_CHUNKS = new Set(["EXIF", "XMP "]);

/**
 * Removes EXIF (including GPS), XMP, IPTC, comments and text chunks while
 * keeping pixel data and colour information. Returns null if the structure
 * cannot be parsed safely (the caller must then reject the image).
 */
export function stripImageMetadata(bytes: Uint8Array, format: ImageFormat): Uint8Array | null {
  if (format === "jpeg") return stripJpeg(bytes);
  if (format === "png") return stripPng(bytes);
  return stripWebp(bytes);
}

function concat(parts: Uint8Array[]): Uint8Array {
  const total = parts.reduce((n, p) => n + p.length, 0);
  const out = new Uint8Array(total);
  let o = 0;
  for (const p of parts) { out.set(p, o); o += p.length; }
  return out;
}

function stripJpeg(bytes: Uint8Array): Uint8Array | null {
  const parts: Uint8Array[] = [bytes.subarray(0, 2)];
  let o = 2;
  while (o + 4 <= bytes.length) {
    if (bytes[o] !== 0xff) return null;
    const marker = bytes[o + 1];
    if (marker === 0xff) { o += 1; continue; }
    if (marker === 0xda) {
      // Start of scan: copy the rest unchanged (entropy-coded data + EOI).
      parts.push(bytes.subarray(o));
      return concat(parts);
    }
    if ((marker >= 0xd0 && marker <= 0xd7) || marker === 0x01) {
      parts.push(bytes.subarray(o, o + 2));
      o += 2;
      continue;
    }
    if (marker === 0xd9) {
      parts.push(bytes.subarray(o, o + 2));
      return concat(parts);
    }
    const length = u16be(bytes, o + 2);
    if (length < 2 || o + 2 + length > bytes.length) return null;
    if (!JPEG_STRIP_MARKERS.has(marker)) parts.push(bytes.subarray(o, o + 2 + length));
    o += 2 + length;
  }
  return null;
}

function stripPng(bytes: Uint8Array): Uint8Array | null {
  const parts: Uint8Array[] = [bytes.subarray(0, 8)];
  let o = 8;
  let sawEnd = false;
  while (o + 12 <= bytes.length) {
    const length = u32be(bytes, o);
    const type = ascii(bytes, o + 4, 4);
    const end = o + 12 + length;
    if (end > bytes.length) return null;
    if (!PNG_STRIP_CHUNKS.has(type)) parts.push(bytes.subarray(o, end));
    o = end;
    if (type === "IEND") { sawEnd = true; break; }
  }
  return sawEnd ? concat(parts) : null;
}

function stripWebp(bytes: Uint8Array): Uint8Array | null {
  if (bytes.length < 12) return null;
  const parts: Uint8Array[] = [];
  let o = 12;
  let vp8xIndex = -1;
  while (o + 8 <= bytes.length) {
    const type = ascii(bytes, o, 4);
    const size = u32le(bytes, o + 4);
    const padded = size + (size % 2);
    const end = o + 8 + padded;
    if (end > bytes.length) return null;
    if (!WEBP_STRIP_CHUNKS.has(type)) {
      const copy = bytes.slice(o, end);
      if (type === "VP8X") vp8xIndex = parts.length;
      parts.push(copy);
    }
    o = end;
  }
  if (o !== bytes.length) return null;
  if (vp8xIndex >= 0) {
    // Clear the EXIF (0x08) and XMP (0x04) presence flags.
    parts[vp8xIndex][8] = parts[vp8xIndex][8] & ~0x0c;
  }
  const body = concat(parts);
  const header = new Uint8Array(12);
  header.set(bytes.subarray(0, 4), 0);
  const riffSize = body.length + 4;
  header[4] = riffSize & 0xff;
  header[5] = (riffSize >>> 8) & 0xff;
  header[6] = (riffSize >>> 16) & 0xff;
  header[7] = (riffSize >>> 24) & 0xff;
  header.set(bytes.subarray(8, 12), 8);
  return concat([header, body]);
}

export type ImageValidation =
  | { ok: true; format: ImageFormat; mimeType: string; bytes: Uint8Array; dimensions: Dimensions }
  | { ok: false; code: string; message: string; status: number };

/** Full validation pipeline: base64 → signature → MIME match → size → dimensions → strip. */
export function validateMealImage(
  imageBase64: unknown,
  declaredMime: unknown,
  limits: ImageLimits = DEFAULT_IMAGE_LIMITS,
): ImageValidation {
  if (typeof imageBase64 !== "string") {
    return { ok: false, status: 400, code: "image_required", message: "A meal photo is required." };
  }
  const decoded = decodeBase64Strict(imageBase64.trim(), limits.maxBytes);
  if (!decoded.ok) {
    return decoded.reason === "too_large"
      ? { ok: false, status: 413, code: "image_too_large", message: "This photo is too large. Please use a smaller photo." }
      : { ok: false, status: 400, code: "invalid_image", message: "This photo could not be read. Please try another photo." };
  }
  const format = detectImageFormat(decoded.bytes);
  if (!format) {
    return { ok: false, status: 415, code: "unsupported_image", message: "Please use a JPEG, PNG or WebP photo." };
  }
  const mime = MIME_BY_FORMAT[format];
  if (declaredMime !== undefined && declaredMime !== null) {
    const declared = typeof declaredMime === "string" ? declaredMime.trim().toLowerCase() : "";
    const accepted = format === "jpeg" ? ["image/jpeg", "image/jpg"] : [mime];
    if (!accepted.includes(declared)) {
      return { ok: false, status: 400, code: "mime_mismatch", message: "The photo type does not match its contents." };
    }
  }
  const dims = readDimensions(decoded.bytes, format);
  if (
    !dims || dims.width < limits.minDimension || dims.height < limits.minDimension ||
    dims.width > limits.maxDimension || dims.height > limits.maxDimension ||
    dims.width * dims.height > limits.maxPixels
  ) {
    return { ok: false, status: 400, code: "invalid_dimensions", message: "This photo's size is not supported. Please try another photo." };
  }
  const stripped = stripImageMetadata(decoded.bytes, format);
  if (!stripped) {
    return { ok: false, status: 400, code: "invalid_image", message: "This photo could not be read. Please try another photo." };
  }
  return { ok: true, format, mimeType: mime, bytes: stripped, dimensions: dims };
}
