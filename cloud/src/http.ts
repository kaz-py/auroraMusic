/**
 * HTTP plumbing shared by every route: JSON responses, error mapping and
 * bounded request-body parsing. Keeping this in one place ensures that parse
 * errors never leak internals and that every response declares JSON.
 */

export class HttpError extends Error {
  readonly status: number;
  readonly code: string;
  readonly headers: Record<string, string>;
  readonly details: Record<string, unknown>;

  constructor(
    status: number,
    code: string,
    options: {
      headers?: Record<string, string>;
      details?: Record<string, unknown>;
    } = {},
  ) {
    super(code);
    this.name = "HttpError";
    this.status = status;
    this.code = code;
    this.headers = options.headers ?? {};
    this.details = options.details ?? {};
  }
}

const BASE_HEADERS: Record<string, string> = {
  "Content-Type": "application/json; charset=utf-8",
  "Cache-Control": "no-store",
  "X-Content-Type-Options": "nosniff",
};

export function json(
  data: unknown,
  options: { status?: number; headers?: Record<string, string> } = {},
): Response {
  return new Response(JSON.stringify(data), {
    status: options.status ?? 200,
    headers: { ...BASE_HEADERS, ...(options.headers ?? {}) },
  });
}

export function noContent(): Response {
  return new Response(null, { status: 204 });
}

export function badRequest(code = "bad_request"): HttpError {
  return new HttpError(400, code);
}

export function unauthorized(): HttpError {
  return new HttpError(401, "unauthorized");
}

export function forbidden(code = "forbidden"): HttpError {
  return new HttpError(403, code);
}

export function notFound(code = "not_found"): HttpError {
  return new HttpError(404, code);
}

export function conflict(code = "conflict"): HttpError {
  return new HttpError(409, code);
}

export function tooManyRequests(
  limit: string,
  retryAfterSeconds: number,
): HttpError {
  return new HttpError(429, "limit", {
    headers: { "Retry-After": String(Math.max(1, Math.ceil(retryAfterSeconds))) },
    details: { limit },
  });
}

export function toResponse(error: unknown): Response {
  if (error instanceof HttpError) {
    return json(
      { error: error.code, ...error.details },
      { status: error.status, headers: error.headers },
    );
  }
  return json({ error: "internal" }, { status: 500 });
}

function isJsonContentType(value: string | null): boolean {
  if (value === null) return false;
  const type = value.split(";", 1)[0]?.trim().toLowerCase();
  return type === "application/json";
}

/**
 * Reads a JSON body, enforcing a byte cap and rejecting invalid JSON. The cap
 * is checked twice: the declared Content-Length and the real payload size.
 */
export async function readJson(
  request: Request,
  maxBytes: number,
): Promise<unknown> {
  if (!isJsonContentType(request.headers.get("Content-Type"))) {
    throw new HttpError(415, "unsupported_media_type");
  }
  const declared = request.headers.get("Content-Length");
  if (declared !== null) {
    const parsed = Number(declared);
    if (!Number.isFinite(parsed) || parsed < 0) {
      throw badRequest("invalid_content_length");
    }
    if (parsed > maxBytes) {
      throw new HttpError(413, "body_too_large");
    }
  }
  let bytes: ArrayBuffer;
  try {
    bytes = await request.arrayBuffer();
  } catch {
    throw badRequest("invalid_body");
  }
  if (bytes.byteLength > maxBytes) {
    throw new HttpError(413, "body_too_large");
  }
  let text: string;
  try {
    text = new TextDecoder("utf-8", { fatal: true, ignoreBOM: false }).decode(
      bytes,
    );
  } catch {
    throw badRequest("invalid_encoding");
  }
  try {
    return JSON.parse(text) as unknown;
  } catch {
    throw badRequest("invalid_json");
  }
}

/**
 * Reads a binary body while enforcing a hard byte cap. The cap is checked
 * against `Content-Length` and again while streaming, so a chunked upload is
 * stopped before the whole payload reaches memory.
 */
export async function readBinary(
  request: Request,
  maxBytes: number,
): Promise<Uint8Array> {
  const declared = request.headers.get("Content-Length");
  if (declared !== null) {
    const parsed = Number(declared);
    if (!Number.isFinite(parsed) || parsed < 0) {
      throw badRequest("invalid_content_length");
    }
    if (parsed > maxBytes) {
      throw new HttpError(413, "body_too_large");
    }
  }
  if (request.body === null) return new Uint8Array();
  const reader = request.body.getReader();
  const chunks: Uint8Array[] = [];
  let total = 0;
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      if (value === undefined) continue;
      total += value.byteLength;
      if (total > maxBytes) {
        await reader.cancel();
        throw new HttpError(413, "body_too_large");
      }
      chunks.push(value);
    }
  } catch (error) {
    if (error instanceof HttpError) throw error;
    throw badRequest("invalid_body");
  }
  const out = new Uint8Array(total);
  let offset = 0;
  for (const chunk of chunks) {
    out.set(chunk, offset);
    offset += chunk.byteLength;
  }
  return out;
}

/** Accepts an omitted body for routes whose payload is optional ({}). */
export async function readOptionalJson(
  request: Request,
  maxBytes: number,
): Promise<unknown> {
  // Over HTTP a bodyless POST arrives as an empty stream, not as a null body,
  // and the client sends no Content-Type with it.
  if (request.headers.get("Content-Type") === null) {
    const bytes = await readBinary(request, maxBytes);
    if (bytes.byteLength === 0) return {};
    throw new HttpError(415, "unsupported_media_type");
  }
  return readJson(request, maxBytes);
}

/** Best-effort client IP for failed-auth throttling; never stored or logged. */
export function clientIp(request: Request): string {
  const cf = request.headers.get("CF-Connecting-IP")?.trim();
  if (cf) return cf;
  const forwarded = request.headers.get("X-Forwarded-For");
  if (forwarded) {
    const first = forwarded.split(",", 1)[0]?.trim();
    if (first) return first;
  }
  return "unknown";
}

/** Compares two short strings without an early exit on the first difference. */
export function constantTimeEqual(a: string, b: string): boolean {
  const left = new TextEncoder().encode(a);
  const right = new TextEncoder().encode(b);
  const length = Math.max(left.byteLength, right.byteLength);
  let diff = left.byteLength ^ right.byteLength;
  for (let index = 0; index < length; index += 1) {
    diff |= (left[index] ?? 0) ^ (right[index] ?? 0);
  }
  return diff === 0;
}
